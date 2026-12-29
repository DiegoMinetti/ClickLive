using System.Net.WebSockets;
using System.Security.Cryptography;
using System.Text;
using System.Text.Json;
using System.Threading.Channels;

record Grant(string role, bool edit = true, bool order = true, bool canLive = false)
{
    public bool Permits(string type) => role == "admin" || type == "propose" && role is ("musician" or "director") || role == "director" && (type switch
    {
        "save" => edit,
        "saveSet" => edit && order,
        "move" or "reorder" => order,
        "live" => canLive,
        "start" or "stop" or "bpm" or "step" or "meter" or "sound" or "volume" or "select" or "chooseSet" => true,
        _ => false
    });
}

record RemoteDevice(string id, string role, bool online, bool mobile, bool edit, bool order, bool canLive)
{
    public static readonly string[] Roles = ["pending", "viewer", "musician", "director", "admin", "blocked"];
    public static readonly string[] Titles = ["Pendiente", "Espectador", "Músico", "Director", "Administrador", "Bloqueado"];
    public static string? Identity(string? token) =>
        token is { Length: 64 } && token.All(c => c is >= '0' and <= '9' or >= 'a' and <= 'f')
            ? Convert.ToHexStringLower(SHA256.HashData(Encoding.UTF8.GetBytes(token))) : null;

}

partial class Server
{
    readonly Dictionary<WebSocket, (string id, Channel<byte[]> queue, bool mobile)> peers = [];
    public event Action? DevicesChanged;
    Grant Permissions(string id) => config.roles.GetValueOrDefault(id, new Grant("pending"));
    public RemoteDevice[] Remotes()
    {
        var mobile = peers.Values.Where(p => p.mobile).Select(p => p.id).ToHashSet();
        var online = peers.Values.Select(p => p.id).ToHashSet();
        return online.Union(config.roles.Keys).Order().Select(id => new RemoteDevice(id, Permissions(id).role, online.Contains(id), mobile.Contains(id), Permissions(id).edit, Permissions(id).order, Permissions(id).canLive)).ToArray();
    }
    void NotifyAdmins()
    {
        DevicesChanged?.Invoke();
        if (config.state.readOnly) return;
        if (Proposals.Count > 0) Inbox();
        var data = JsonSerializer.SerializeToUtf8Bytes(new { v = 1, type = "devices", devices = Remotes() });
        foreach (var (ws, peer) in peers)
            if (Permissions(peer.id).role == "admin" && !peer.queue.Writer.TryWrite(data)) ws.Abort();
    }
    void RefreshAccess(WebSocket ws)
    {
        var (id, queue, _) = peers[ws];
        var (role, edit, order, canLive) = Permissions(id);
        sessions.Remove(ws);
        if (!queue.Writer.TryWrite(JsonSerializer.SerializeToUtf8Bytes(new { v = 1, type = "access", id, role, edit, order, canLive }))) { ws.Abort(); return; }
        if (role is "viewer" or "musician" or "director" or "admin")
        {
            sessions[ws] = queue;
            if (!queue.Writer.TryWrite(JsonSerializer.SerializeToUtf8Bytes(config.state))) ws.Abort();
            if (Permissions(id).Permits("propose") && Proposals.Any(p => p.sender == id) &&
                !queue.Writer.TryWrite(JsonSerializer.SerializeToUtf8Bytes(new { v = 1, type = "proposalResult", status = "pending" }))) ws.Abort();
        }
    }
    public bool Assign(string? id, string? role, bool edit = true, bool order = true, bool canLive = false)
    {
        if (!config.managed || id == null || role == null || !RemoteDevice.Roles.Contains(role) || !Remotes().Any(d => d.id == id)) return false;
        var previous = new Dictionary<string, Grant>(config.roles);
        if (role == "pending") config.roles.Remove(id); else config.roles[id] = role == "director" ? new(role, edit, order, canLive) : new(role);
        try { config.Save(); } catch { config.roles = previous; return false; }
        foreach (var (ws, peer) in peers) if (peer.id == id) RefreshAccess(ws);
        NotifyAdmins();
        return true;
    }
}
