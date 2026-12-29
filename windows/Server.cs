using Microsoft.AspNetCore.Builder;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Http;
using Microsoft.Extensions.Logging;
using System.Net;
using System.Net.NetworkInformation;
using System.Net.WebSockets;
using System.Net.Sockets;
using System.Text.Json;
using System.Windows.Threading;
using System.Threading.Channels;
using System.Security.Cryptography.X509Certificates;
using System.IO;

partial class Server(Settings config, Dispatcher dispatcher, Func<Cmd, string, bool> apply)
{
    readonly Dictionary<WebSocket, Channel<byte[]>> sessions = [];
    readonly Dictionary<string, List<DateTime>> failures = [];
    public int Count => sessions.Count;
    public event Action? LiveChanged;
    public bool SetLive(bool enabled, bool hostOnly = false)
    {
        if (!config.SetLive(enabled, hostOnly)) return false;
        Publish(config.state);
        LiveChanged?.Invoke();
        return true;
    }
    public void Revoke()
    {
        Proposals.Clear();
        InboxChanged?.Invoke();
        foreach (var ws in peers.Keys) if (!sessions.ContainsKey(ws)) ws.Abort();
        peers.Clear();
        DevicesChanged?.Invoke();
        foreach (var ws in sessions.Keys) ws.Abort();
        sessions.Clear();
    }
    public void Publish(object state)
    {
        var bytes = JsonSerializer.SerializeToUtf8Bytes(state);
        foreach (var (ws, q) in sessions) if (!q.Writer.TryWrite(bytes)) ws.Abort();
    }
    static bool Private(IPAddress ip)
    {
        var b = ip.GetAddressBytes();
        return b.Length == 4 && (b[0] == 10 || b[0] == 192 && b[1] == 168 || b[0] == 172 && b[1] is >= 16 and <= 31);
    }
    internal record NetworkChoice(string Id, string Label, IPAddress Address, int Index = 0);
    public int InterfaceIndex { get; private set; }
    public byte[]? PublicRoot { get; private set; }
    internal static IPAddress? Resolve(string? selection, List<NetworkChoice> choices) =>
        string.IsNullOrEmpty(selection) ? choices.FirstOrDefault()?.Address ?? IPAddress.Loopback
            : choices.Find(c => c.Id == selection)?.Address;

    internal static List<NetworkChoice> Networks()
    {
        // Prefer a LAN with an IPv4 gateway over disconnected and host-only adapters.
        return NetworkInterface.GetAllNetworkInterfaces()
            .Where(n => n.OperationalStatus == OperationalStatus.Up && n.NetworkInterfaceType != NetworkInterfaceType.Loopback)
            .Select(n => (Adapter: n, Properties: n.GetIPProperties()))
            .OrderByDescending(p => p.Properties.GatewayAddresses.Any(g => g.Address.AddressFamily == AddressFamily.InterNetwork))
            .SelectMany(p => p.Properties.UnicastAddresses.Where(a => Private(a.Address))
                .Select(a => new NetworkChoice($"{p.Adapter.Id}|{a.Address}", $"{p.Adapter.Name} · {a.Address}", a.Address, p.Properties.GetIPv4Properties().Index)))
            .ToList();
    }
    internal static bool PortUnavailable(Exception ex) =>
        ex.GetBaseException() is SocketException { SocketErrorCode: SocketError.AccessDenied or SocketError.AddressAlreadyInUse };
    public async Task<string> Start(bool test = false)
    {
        if (config.Mode() is not ("auto" or "pem" or "http") || !Settings.ValidHost(config.localName))
            throw new InvalidDataException("Revisá el modo y el nombre local.");
        var choices = test ? new List<NetworkChoice>() : Networks();
        InterfaceIndex = choices.FirstOrDefault(c => string.IsNullOrEmpty(config.network) || c.Id == config.network)?.Index ?? 0;
        var ip = test ? IPAddress.Loopback : Resolve(config.network, choices)
            ?? throw new InvalidOperationException("Red no disponible. Elegí otra en Configuración.");
        try { return await Listen(ip, config.port); }
        catch (Exception ex) when (PortUnavailable(ex))
        {
            // Let the OS choose a free port atomically, on the same interface and with the same TLS settings.
            return await Listen(ip, 0);
        }
    }
    async Task<string> Listen(IPAddress ip, int port)
    {
        var mode = config.Mode();
        var host = config.localName;
        var scheme = mode == "http" ? "http" : "https";
        string named = "";
        string url = "";
        var b = WebApplication.CreateBuilder(new WebApplicationOptions { WebRootPath = Path.Combine(AppContext.BaseDirectory, "web"), Args = [] });
        b.Logging.ClearProviders();
        b.WebHost.ConfigureKestrel(o => o.Listen(ip, port, l =>
        {
            if (mode == "auto")
            {
                var leaf = LocalTLS.Issue(Path.GetDirectoryName(Settings.FileName)!, host, ip, out var root);
                PublicRoot = root;
                l.UseHttps(leaf);
            }
            else if (mode == "pem")
            {
                using var cert = X509Certificate2.CreateFromPemFile(config.cert, config.key);
                l.UseHttps(X509CertificateLoader.LoadPkcs12(cert.Export(X509ContentType.Pfx), null));
            }
        }));
        var app = b.Build();
        var types = new Microsoft.AspNetCore.StaticFiles.FileExtensionContentTypeProvider();
        types.Mappings[".webmanifest"] = "application/manifest+json";
        app.UseDefaultFiles();
        app.UseStaticFiles(new StaticFileOptions { ContentTypeProvider = types });
        app.UseWebSockets();
        app.Map("/ws", async (HttpContext ctx) =>
        {
            var origin = ctx.Request.Headers.Origin.ToString();
            if (!ctx.WebSockets.IsWebSocketRequest || (origin != url && origin != named)
                || origin != $"{scheme}://{ctx.Request.Host.Value?.ToLowerInvariant()}") { ctx.Response.StatusCode = 403; return; }
            using var ws = await ctx.WebSockets.AcceptWebSocketAsync();
            var ipKey = ctx.Connection.RemoteIpAddress?.ToString() ?? "";
            var q = Channel.CreateBounded<byte[]>(32);
            var writer = Task.Run(async () =>
            {
                try { await foreach (var msg in q.Reader.ReadAllAsync()) await ws.SendAsync(msg, WebSocketMessageType.Text, true, ctx.RequestAborted); }
                catch { ws.Abort(); }
            });
            var buffer = new byte[2048];
            try
            {
                while (ws.State == WebSocketState.Open)
                {
                    int used = 0;
                    WebSocketReceiveResult r;
                    do
                    {
                        if (used == buffer.Length)
                        {
                            if (used >= 1048576) return;
                            Array.Resize(ref buffer, buffer.Length * 2);
                        }
                        r = await ws.ReceiveAsync(new ArraySegment<byte>(buffer, used, buffer.Length - used), ctx.RequestAborted);
                        if (r.MessageType != WebSocketMessageType.Text) return;
                        used += r.Count;
                    } while (!r.EndOfMessage);
                    Cmd? c = null;
                    try { c = JsonSerializer.Deserialize<Cmd>(buffer.AsSpan(0, used)); } catch (JsonException) { }
                    await dispatcher.InvokeAsync(() =>
                    {
                        void Reply(object obj) { if (!q.Writer.TryWrite(JsonSerializer.SerializeToUtf8Bytes(obj))) ws.Abort(); }
                        void Reject() => Reply(new { v = 1, type = "error", message = "Comando o PIN inválido" });
                        if (c?.v != 1 || (used > 2048 && !sessions.ContainsKey(ws))) { Reject(); return; }
                        if (c.type == "ping") { Reply(new { v = 1, type = "pong" }); return; }
                        if (!sessions.ContainsKey(ws))
                        {
                            if (peers.ContainsKey(ws)) { Reject(); return; }
                            if (config.state.live && !config.managed) { Reply(new { v = 1, type = "liveLocked" }); return; }
                            if (config.pin != "")
                            {
                                if (c.type != "auth") { Reply(new { v = 1, type = "auth" }); return; }
                                if (!failures.TryGetValue(ipKey, out var times)) failures[ipKey] = times = [];
                                times.RemoveAll(t => t < DateTime.UtcNow.AddMinutes(-1));
                                if (times.Count >= 5 || c.pin != config.pin) { if (times.Count < 5) times.Add(DateTime.UtcNow); Reject(); return; }
                            }
                            else if (c.type != "state") { Reject(); return; }
                            if (config.managed)
                            {
                                if (scheme != "https" || RemoteDevice.Identity(c.token) is not string identity)
                                { Reply(new { v = 1, type = "error", message = "Usá HTTPS y actualizá el navegador" }); return; }
                                peers[ws] = (identity, q, c.mobile == true);
                                RefreshAccess(ws);
                                NotifyAdmins();
                                return;
                            }
                            sessions[ws] = q; Reply(config.state);
                        }
                        else if (c.type == "state") Reply(config.state);
                        else if (config.state.readOnly) Reply(new { v = 1, type = "error", message = "Solo lectura" });
                        else if (config.state.live && (c.EditsLibrary || config.state.hostOnly || !config.managed))
                            Reply(new { v = 1, type = "error", message = "Control protegido en vivo" });
                        else if (config.managed && (!peers.TryGetValue(ws, out var peer) || !Permissions(peer.id).Permits(c.type))) Reject();
                        else if (config.managed && c.type == "assign")
                        {
                            if (c.id == peers[ws].id || !Assign(c.id, c.role, c.edit ?? true, c.order ?? true, c.canLive == true)) Reject();
                        }
                        else if (!config.managed && c.type is "live" or "history" or "undo" or "propose" or "review" or "invite") Reject();
                        else if (c.type == "invite")
                        {
                            if (Invite(c.id, c.ids, peers[ws].id)) Reply(new { v = 1, type = "invited" });
                            else Reply(new { v = 1, type = "error", message = "Revisá el repertorio y los celulares conectados." });
                        }
                        else if (c.type is "propose" or "review")
                        {
                            if (!(c.type == "propose" ? Submit(c, peers[ws].id) : Review(c.id, c.value, peers[ws].id)))
                                Reply(new { v = 1, type = "error", message = "Revisá si hay cambios nuevos, otro envío pendiente, permisos o cambios en la biblioteca." });
                        }
                        else if (c.type == "live")
                        {
                            if (c.value is not (0 or 1) || !SetLive(c.value == 1))
                                Reply(new { v = 1, type = "error", message = "No se pudo cambiar el modo En vivo. Revisá el estado y la copia previa." });
                        }
                        else if (c.type == "history") Reply(new { v = 1, type = "history", entries = config.history.Select(x => x.row) });
                        else if (!apply(c, config.managed ? peers[ws].id[..10] : "Control remoto"))
                        {
                            if (c.type == "undo") Reply(new { v = 1, type = "error", message = "No se pudo restaurar. Revisá la reproducción y los cambios posteriores." });
                            else Reject();
                        }
                    });
                }
            }
            catch (WebSocketException) { }
            finally
            {
                await dispatcher.InvokeAsync(() => { sessions.Remove(ws); if (peers.Remove(ws)) NotifyAdmins(); });
                q.Writer.Complete(); ws.Abort(); await writer;
            }
        });
        try
        {
            await app.StartAsync();
            var bound = new Uri(app.Urls.Single());
            url = bound.GetLeftPart(UriPartial.Authority);
            if (mode != "pem") named = new UriBuilder(bound) { Host = host }.Uri.GetLeftPart(UriPartial.Authority);
        }
        catch
        {
            await app.DisposeAsync();
            throw;
        }
        return url;
    }
}
