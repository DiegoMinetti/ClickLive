using System.Text.Json;
using System.Windows;
using System.Windows.Controls;

record Proposal(string id, string sender, SongArchive before, SongArchive after, List<string> lines);
partial class Server
{
    public List<Proposal> Proposals { get; } = [];
    public event Action? InboxChanged;
    void Inbox()
    {
        InboxChanged?.Invoke();
        if (config.state.readOnly) return;
        var proposals = Proposals.Select(p => new { p.id, author = p.sender[..10], p.lines });
        var data = JsonSerializer.SerializeToUtf8Bytes(new { v = 1, type = "inbox", proposals });
        foreach (var (ws, peer) in peers)
            if (Permissions(peer.id).role == "admin" && !peer.queue.Writer.TryWrite(data)) ws.Abort();
    }
    void Result(string sender, string status)
    {
        var data = JsonSerializer.SerializeToUtf8Bytes(new { v = 1, type = "proposalResult", status });
        foreach (var (ws, peer) in peers)
            if (peer.id == sender && !peer.queue.Writer.TryWrite(data)) ws.Abort();
    }
    bool Submit(Cmd c, string sender)
    {
        if (config.state.live || Proposals.Count >= 8 || Proposals.Any(p => p.sender == sender) ||
            c.archive is not { version: 2, active: null } input || !input.Valid()) return false;
        var before = config.state.Archive();
        var songs = before.songs.ToList();
        var sets = before.sets!.ToList();
        List<string> lines = [];
        static string Describe(Song s) => $"{s.name} · {s.bpm} BPM · {s.meter}{(s.dotted ? " con puntillo" : "")} · sonido {s.sound + 1}";
        foreach (var s in input.songs)
        {
            int i = songs.FindIndex(x => x.id == s.id);
            if (i >= 0 && songs[i] == s) continue;
            lines.Add((i < 0 ? "+ " : Describe(songs[i]) + " → ") + Describe(s));
            if (i < 0) songs.Add(s); else songs[i] = s;
        }
        var names = songs.ToDictionary(s => s.id, s => s.name);
        foreach (var list in input.sets ?? [])
        {
            int i = sets.FindIndex(x => x.id == list.id);
            if (i >= 0 && sets[i].name == list.name && sets[i].ids.SequenceEqual(list.ids)) continue;
            lines.Add((i < 0 ? "+ Repertorio " : "Reemplazar repertorio " + sets[i].name + " → ") +
                list.name + " · " + string.Join(" / ", list.ids.Select(id => names[id])));
            if (i < 0) sets.Add(list); else sets[i] = list;
        }
        var after = new SongArchive(2, songs, sets, before.active);
        if (lines.Count == 0 || !after.Valid()) return false;
        Proposals.Add(new(Guid.NewGuid().ToString(), sender, before, after, lines));
        Result(sender, "pending");
        Inbox();
        return true;
    }
    public bool Review(string? id, int? value, string? reviewer = null)
    {
        if (config.state.live || !config.managed || value is not (0 or 1) ||
            Proposals.Find(p => p.id == id) is not Proposal p) return false;
        if (value == 1 && (config.state.playing || reviewer == p.sender || !Permissions(p.sender).Permits("propose") ||
            !Change.Same(config.state.Archive(), p.before) ||
            !apply(new("review", archive: p.after), reviewer?[..10] ?? "Computadora"))) return false;
        Proposals.Remove(p);
        Result(p.sender, value == 1 ? "approved" : "rejected");
        Inbox();
        return true;
    }
}
partial class MainWindow
{
    void ShowProposals(Window owner)
    {
        var dialog = new Window { Owner = owner, Title = "Propuestas", Width = 510, Height = 440 };
        var rows = new StackPanel { Margin = new Thickness(12) };
        void Refresh()
        {
            rows.Children.Clear();
            if (server.Proposals.Count == 0) rows.Children.Add(new TextBlock { Text = "Sin propuestas pendientes." });
            foreach (var p in server.Proposals)
            {
                rows.Children.Add(new TextBlock { Text = "Dispositivo " + p.sender[..10] + "\n" + string.Join("\n", p.lines), TextWrapping = TextWrapping.Wrap });
                rows.Children.Add(Row(Btn("Rechazar", () => Decide(0)), Btn("Aprobar envío", () => Decide(1))));
                void Decide(int value)
                {
                    if (!server.Review(p.id, value)) MessageBox.Show(dialog, S.live ? "Biblioteca protegida en vivo." :
                        S.playing ? "Detené el click para aprobar." : "Revisá los permisos y la biblioteca. Si cambiaron, pedí otro envío.");
                }
            }
        }
        server.InboxChanged += Refresh;
        dialog.Closed += (_, _) => server.InboxChanged -= Refresh;
        Refresh();
        dialog.Content = new ScrollViewer { Content = rows };
        dialog.ShowDialog();
    }
}
