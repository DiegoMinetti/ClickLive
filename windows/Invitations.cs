using System.Text.Json;
using System.Windows;
using System.Windows.Controls;

partial class Server
{
    public RemoteDevice[] Recipients() => Remotes().Where(d => d.mobile && Permissions(d.id).Permits("propose")).ToArray();

    public bool Invite(string? id, List<string>? ids, string? sender = null)
    {
        if (!config.managed || config.state.live || config.state.readOnly ||
            !config.state.sets.Any(s => s.id == id) || ids is not { Count: > 0 }) return false;
        var targets = ids.ToHashSet();
        if (targets.Count != ids.Count || !targets.IsSubsetOf(Recipients().Where(d => d.id != sender).Select(d => d.id))) return false;
        var data = JsonSerializer.SerializeToUtf8Bytes(new { v = 1, type = "invitation", id });
        bool sent = true;
        foreach (var (ws, peer) in peers)
            if (peer.mobile && targets.Contains(peer.id) && !peer.queue.Writer.TryWrite(data)) { ws.Abort(); sent = false; }
        return sent;
    }
}

partial class MainWindow
{
    void ShowInvite(Window owner)
    {
        var dialog = new Window { Owner = owner, Title = "Compartir repertorio", Width = 410, Height = 360 };
        var lists = new ComboBox { ItemsSource = S.sets, DisplayMemberPath = "name", SelectedValuePath = "id" };
        var devices = new StackPanel();
        var status = new TextBlock { TextWrapping = TextWrapping.Wrap };
        HashSet<string> selected = [];
        void Refresh()
        {
            devices.Children.Clear();
            var recipients = server.Recipients();
            selected.IntersectWith(recipients.Select(x => x.id));
            if (recipients.Length == 0) devices.Children.Add(new TextBlock { Text = "Sin celulares autorizados conectados." });
            foreach (var d in recipients)
            {
                var check = new CheckBox { Content = d.id[..10], IsChecked = selected.Contains(d.id), Margin = new Thickness(3) };
                check.Click += (_, _) => { if (check.IsChecked == true) selected.Add(d.id); else selected.Remove(d.id); };
                devices.Children.Add(check);
            }
        }
        server.DevicesChanged += Refresh;
        dialog.Closed += (_, _) => server.DevicesChanged -= Refresh;
        Refresh();
        dialog.Content = new ScrollViewer { Content = Column(new TextBlock { Text = "Elegí un repertorio" }, lists,
            new TextBlock { Text = "Cada persona decide si lo guarda en Personal.", TextWrapping = TextWrapping.Wrap }, devices, status,
            Row(Btn("Cerrar", dialog.Close), Btn("Enviar invitación", () =>
            {
                if (!server.Invite(lists.SelectedValue as string, [.. selected]))
                {
                    status.Text = S.live ? "Biblioteca protegida en vivo." : "Revisá el repertorio y los celulares conectados.";
                    return;
                }
                status.Text = "Invitación enviada.";
                selected.Clear();
                Refresh();
            }))) };
        dialog.ShowDialog();
    }
}
