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

class Server(Settings config, Dispatcher dispatcher, Func<Cmd, bool> apply)
{
    readonly Dictionary<WebSocket, Channel<byte[]>> sessions = [];
    readonly Dictionary<string, List<DateTime>> failures = [];
    public int Count => sessions.Count;
    public void Revoke()
    {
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
    static IPAddress LocalAddress()
    {
        // Prefer a LAN with an IPv4 gateway over disconnected and host-only adapters.
        return NetworkInterface.GetAllNetworkInterfaces()
            .Where(n => n.OperationalStatus == OperationalStatus.Up && n.NetworkInterfaceType != NetworkInterfaceType.Loopback)
            .Select(n => n.GetIPProperties())
            .OrderByDescending(p => p.GatewayAddresses.Any(g => g.Address.AddressFamily == AddressFamily.InterNetwork))
            .SelectMany(p => p.UnicastAddresses).Select(a => a.Address)
            .FirstOrDefault(Private) ?? IPAddress.Loopback;
    }
    internal static bool PortUnavailable(Exception ex) =>
        ex.GetBaseException() is SocketException { SocketErrorCode: SocketError.AccessDenied or SocketError.AddressAlreadyInUse };
    public async Task<string> Start(bool test = false)
    {
        var ip = test ? IPAddress.Loopback : LocalAddress();
        try { return await Listen(ip, config.port); }
        catch (Exception ex) when (PortUnavailable(ex))
        {
            // Let the OS choose a free port atomically, on the same interface and with the same TLS settings.
            return await Listen(ip, 0);
        }
    }
    async Task<string> Listen(IPAddress ip, int port)
    {
        var tls = config.cert != "" || config.key != "";
        string url = "";
        var b = WebApplication.CreateBuilder(new WebApplicationOptions { WebRootPath = Path.Combine(AppContext.BaseDirectory, "web"), Args = [] });
        b.Logging.ClearProviders();
        b.WebHost.ConfigureKestrel(o => o.Listen(ip, port, l =>
        {
            if (tls)
            {
                using var cert = X509Certificate2.CreateFromPemFile(config.cert, config.key);
                l.UseHttps(X509CertificateLoader.LoadPkcs12(cert.Export(X509ContentType.Pfx), null));
            }
        }));
        var app = b.Build();
        app.UseDefaultFiles(); app.UseStaticFiles();
        app.UseWebSockets();
        app.Map("/ws", async (HttpContext ctx) =>
        {
            if (!ctx.WebSockets.IsWebSocketRequest || ctx.Request.Headers.Origin != url) { ctx.Response.StatusCode = 403; return; }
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
                            if (config.pin != "")
                            {
                                if (c.type != "auth") { Reply(new { v = 1, type = "auth" }); return; }
                                if (!failures.TryGetValue(ipKey, out var times)) failures[ipKey] = times = [];
                                times.RemoveAll(t => t < DateTime.UtcNow.AddMinutes(-1));
                                if (times.Count >= 5 || c.pin != config.pin) { if (times.Count < 5) times.Add(DateTime.UtcNow); Reject(); return; }
                            }
                            else if (c.type != "state") { Reject(); return; }
                            sessions[ws] = q; Reply(config.state);
                        }
                        else if (c.type == "state") Reply(config.state);
                        else if (!apply(c)) Reject();
                    });
                }
            }
            catch (WebSocketException) { }
            finally
            {
                await dispatcher.InvokeAsync(() => sessions.Remove(ws));
                q.Writer.Complete(); ws.Abort(); await writer;
            }
        });
        try
        {
            await app.StartAsync();
            url = new Uri(app.Urls.Single()).GetLeftPart(UriPartial.Authority);
        }
        catch
        {
            await app.DisposeAsync();
            throw;
        }
        return url;
    }
}
