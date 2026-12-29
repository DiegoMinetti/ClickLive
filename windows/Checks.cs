using System.Diagnostics;
using System.IO;
using System.Text.Json;
using System.Windows.Threading;

static class Checks
{
    static void Check(bool ok) { if (!ok) throw new InvalidOperationException("Check failed"); }
    public static int Run()
    {
        var d = Dispatcher.CurrentDispatcher;
        var result = 1;
        d.BeginInvoke(async () =>
        {
            try
            {
                MainWindow.CheckLayout();
                AudioChecks.Run();
                HistoryChecks.Run();
                var wifi = new Server.NetworkChoice("wifi|192.168.1.2", "Wi-Fi", System.Net.IPAddress.Parse("192.168.1.2"));
                var alias = new Server.NetworkChoice("wifi|10.0.0.2", "Wi-Fi", System.Net.IPAddress.Parse("10.0.0.2"));
                var lan = new Server.NetworkChoice("lan|10.0.0.2", "Ethernet", alias.Address);
                Check(Server.Resolve(null, [wifi, alias]) == wifi.Address);
                Check(Server.Resolve("", [])!.Equals(System.Net.IPAddress.Loopback));
                Check(Server.Resolve(alias.Id, [wifi, alias]) == alias.Address);
                Check(Server.Resolve(alias.Id, [wifi, lan]) == null);
                var meters = JsonSerializer.Deserialize<Dictionary<string, int>>(File.ReadAllText("shared/test-fixtures/meters.json"))!;
                foreach (var (m, count) in meters)
                {
                    var t = new Transport(48000, 1, 0);
                    var s = new Snapshot { playing = true, current = new Song(bpm: 137, meter: m), volume = 100 };
                    t.Set(s);
                    var bytes = new byte[24000 * 4];
                    for (int i = 0; i < 64; i++)
                    {
                        var size = 4 * (((i + 1) * 2880000 + 136) / 137 - (i * 2880000 + 136) / 137);
                        t.Read(bytes, 0, size);
                        Check(BitConverter.ToSingle(bytes, 4) != 0 && t.Beat == 1 + i % count);
                        float peak = 0;
                        for (int k = 0; k < size; k += 4) peak = Math.Max(peak, Math.Abs(BitConverter.ToSingle(bytes, k)));
                        Check((peak > .64) == (i % count == 0));
                    }
                    s.playing = false; t.Set(s); t.Read(bytes, 0, 128); Check(t.Beat == 0);
                    s.playing = true; s.current = new(); t.Set(s); t.Read(bytes, 0, 12000 * 4);
                    s.current = new(bpm: 240); t.Set(s); t.Read(bytes, 0, 6001 * 4); Check(t.Beat == 2);
                    if (count is 6 or 9 or 12)
                    {
                        var compound = new Transport(48000, 1, 0);
                        s.current = new(meter: m);
                        compound.Set(s);
                        for (int n = 0; n < count * 2; n++)
                        {
                            if (n == 1) { s.current = s.current with { dotted = true }; compound.Set(s); }
                            compound.Read(bytes, 0, bytes.Length);
                            bool attack = BitConverter.ToSingle(bytes, 4) != 0;
                            Check(attack == (n < count || n % 3 == 0));
                            Check(compound.Beat == (n < count ? n + 1 : (n - count) / 3 + 1));
                        }
                    }
                }
                var cfg = new Settings { pin = "1234", port = 18438 };
                Settings.FileName = Path.GetTempFileName();
                Check(cfg.state.Apply(new("save", id: "", name: "Test")));
                cfg.state.playing = true; cfg.Save(); cfg = Settings.Load(); File.Delete(Settings.FileName);
                Check(!cfg.state.playing && cfg.state.songs.Count == 1);
                var old = cfg.state.current;
                var draft = cfg.state.CloneForEdit();
                Check(draft.Apply(new("save", id: "", name: "B")));
                Check(draft.Apply(new("save", id: "", name: "C")));
                var active = draft.current;
                draft.playing = true;
                Check(draft.Apply(new("reorder", id: old.id, target: active.id)));
                Check(draft.songs[2] == old && draft.current == active && draft.playing);
                Check(!draft.Apply(new("import", archive: new(1, [old]))));
                draft.playing = false;
                Check(!draft.Apply(new("import", archive: new(1, [old, old]))));
                Check(draft.Apply(new("import", archive: new(1, [old]))));
                Check(draft.songs.Count == 1 && draft.current.id == "");
                Check(cfg.state.songs.Count == 1 && cfg.state.current == old);
                var events = cfg.state.CloneForEdit();
                Check(events.Apply(new("save", id: "", name: "Second")));
                var second = events.current;
                Check(events.Apply(new("saveSet", id: "", name: "A", ids: [old.id, second.id])));
                var firstID = events.active;
                Check(events.Apply(new("saveSet", id: "", name: "B", ids: [second.id, old.id])));
                Check(events.Apply(new("move", id: old.id, value: -1)));
                Check(events.Queue()[0] == old && events.songs.Count == 2);
                Check(events.Apply(new("save", id: old.id, name: "Shared")));
                Check(events.Apply(new("chooseSet", id: firstID)));
                Check(events.Queue()[0].name == "Shared");
                Check(!events.Apply(new("saveSet", id: "", name: "Bad", ids: ["invalid"])));
                var restored = new Snapshot();
                Check(restored.Apply(new("import", archive: JsonSerializer.Deserialize<SongArchive>(JsonSerializer.Serialize(events.Archive())))));
                Check(restored.active == firstID && restored.Queue().Count == 2);
                Check(restored.Apply(new("deleteSet", id: firstID)) && restored.songs.Count == 2);
                Check(restored.Apply(new("delete", id: old.id)) && restored.sets[0].ids.Count == 1);
                Server? server = null;
                server = new(cfg, d, (c, _) =>
                {
                    if (!cfg.state.Apply(c)) return false;
                    server!.Publish(cfg.state); return true;
                });
                using var reserved = new System.Net.Sockets.TcpListener(System.Net.IPAddress.Loopback, 0);
                reserved.ExclusiveAddressUse = true;
                reserved.Start();
                cfg.port = ((System.Net.IPEndPoint)reserved.LocalEndpoint).Port;
                Check(Server.PortUnavailable(new System.Net.Sockets.SocketException(10013)));
                var bound = new Uri(await server.Start(true));
                Check(bound.Port != cfg.port && bound.IsLoopback);
                Check(server.SetLive(true) && cfg.state.hostOnly);
                using var locked = Process.Start("node", $"web/check.mjs {bound.Port} live")!;
                await locked.WaitForExitAsync();
                Check(locked.ExitCode == 0 && server.SetLive(false));
                File.Delete(Settings.FileName + ".before-live.json");
                cfg.state.readOnly = true;
                using var viewer = Process.Start("node", $"web/check.mjs {bound.Port} viewer")!;
                await viewer.WaitForExitAsync();
                Check(viewer.ExitCode == 0);
                cfg.state.readOnly = false;
                using var p = Process.Start("node", $"web/check.mjs {bound.Port}")!;
                await p.WaitForExitAsync();
                Check(p.ExitCode == 0);
                Check(!Settings.ValidHost("bad.name.local") && Settings.ValidHost("clicklive-2.local"));
                var folder = Directory.CreateTempSubdirectory();
                try
                {
                    Settings.FileName = Path.Combine(folder.FullName, "settings.json");
                    var secure = Settings.Load();
                    secure.port = 0;
                    using var previous = LocalTLS.Issue(folder.FullName, "old.local", System.Net.IPAddress.Parse("10.0.0.1"), out var root);
                    Server? tls = null;
                    tls = new Server(secure, d, (c, author) =>
                    {
                        if (!(c.EditsLibrary ? secure.EditLibrary(c, author) : secure.state.Apply(c))) return false;
                        tls!.Publish(secure.state);
                        return true;
                    });
                    var endpoint = new Uri(await tls.Start(true));
                    Check(endpoint.Scheme == "https" && root.SequenceEqual(tls.PublicRoot!));
                    var file = Path.Combine(folder.FullName, "root.cer");
                    File.WriteAllBytes(file, root);
                    using var child = Process.Start(new ProcessStartInfo("node") {
                        UseShellExecute = false, ArgumentList = { "web/check-tls.mjs", endpoint.Port.ToString(), file }
                    })!;
                    await child.WaitForExitAsync();
                    Check(child.ExitCode == 0);
                    secure.managed = true;
                    secure.roles[RemoteDevice.Identity(new string('a', 64))!] = new Grant("admin");
                    Check(tls.SetLive(true, true));
                    using var exclusive = Process.Start(new ProcessStartInfo("node") {
                        UseShellExecute = false, ArgumentList = { "web/check-roles.mjs", endpoint.Port.ToString(), file, "exclusive" }
                    })!;
                    await exclusive.WaitForExitAsync();
                    Check(exclusive.ExitCode == 0 && tls.SetLive(false));
                    using var roles = Process.Start(new ProcessStartInfo("node") {
                        UseShellExecute = false, ArgumentList = { "web/check-roles.mjs", endpoint.Port.ToString(), file }
                    })!;
                    await roles.WaitForExitAsync();
                    Check(roles.ExitCode == 0 && Settings.Load().roles.Values.Any(g => g.role == "blocked"));
                    result = 0;
                }
                finally { folder.Delete(true); }
            }
            catch (Exception e) { File.WriteAllText("checks-error.txt", e.ToString()); }
            finally { d.InvokeShutdown(); }
        });
        Dispatcher.Run(); return result;
    }
}

// Render the real WPF controls on Windows without opening a sound device or starting a server.
partial class MainWindow
{
    internal static void CheckLayout()
    {
        var fixture = new Settings();
        var songs = fixture.state.songs;
        foreach (var (name, bpm) in new[] { ("Gloria", 59), ("Gracia Sublime (E)", 101), ("Jesucristo Basta (G)", 138), ("Jesús es Suficiente (G)", 140) })
            songs.Add(new Song(Guid.NewGuid().ToString(), name, bpm, sound: 2));
        fixture.state.current = songs[0] with { bpm = 160 };
        fixture.state.ready = true;
        fixture.state.sets.Add(new Setlist(Guid.NewGuid().ToString(), "Domingo", songs.Select(x => x.id).ToList()));
        fixture.state.active = fixture.state.sets[0].id;
        var window = new MainWindow(fixture);
        window.updating = true;
        window.device.ItemsSource = new[] { new { FriendlyName = "Altavoces (Realtek Audio)" } };
        window.device.SelectedIndex = 0;
        window.channel.ItemsSource = new[] { 1, 2 };
        window.channel.SelectedIndex = 0;
        window.updating = false;
        window.Apply(new("stop"));
        window.status.Text = "http://192.168.1.20:8080";
        window.clients.Text = "Control remoto · 0 conectados";
        window.DisplayQr(window.status.Text);
        var root = (System.Windows.FrameworkElement)window.Content;
        root.Measure(new System.Windows.Size(910, 700));
        root.Arrange(new System.Windows.Rect(0, 0, 910, 700));
        root.UpdateLayout();
        if (window.meters.Children.Count != 8 || window.songs.Children.Count != 4 || window.controls.ActualHeight > 653 || window.saveActive.Visibility != System.Windows.Visibility.Visible)
            throw new InvalidOperationException($"Unexpected layout height {window.controls.ActualHeight} or missing controls");
        foreach (var combo in new[] { window.device, window.channel, window.events, window.sound })
        {
            if (combo.Template.FindName("drop", combo) is not System.Windows.Controls.Primitives.ToggleButton drop ||
                drop.ActualWidth < combo.ActualWidth - 2 || drop.ActualWidth < 80 ||
                drop.Template.FindName("arrow", drop) is not System.Windows.FrameworkElement arrow ||
                arrow.TranslatePoint(new System.Windows.Point(), drop).X < drop.ActualWidth - 28)
                throw new InvalidOperationException("Selector no ocupa su ancho: " + combo.Name);
        }
        var frame = new System.Windows.Media.Imaging.RenderTargetBitmap(1820, 1400, 192, 192, System.Windows.Media.PixelFormats.Pbgra32);
        frame.Render(root);
        var encoder = new System.Windows.Media.Imaging.PngBitmapEncoder();
        encoder.Frames.Add(System.Windows.Media.Imaging.BitmapFrame.Create(frame));
        Directory.CreateDirectory("dist");
        using (var output = File.Create("dist/ClickLive-WPF.png")) encoder.Save(output);
        window.search.Text = "Gracia";
        if (window.songs.Children.Count != 1) throw new InvalidOperationException("Song filter");
        window.search.Clear();
        window.SetStage(true);
        window.Navigate(1);
        if (window.S.current.id != songs[1].id || window.library.Visibility != System.Windows.Visibility.Collapsed)
            throw new InvalidOperationException("Stage navigation");
        window.SetStage(false);
        window.Close();
    }
}
