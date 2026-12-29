using System.Windows;
using System.Windows.Input;
using System.Windows.Controls;
using System.Windows.Threading;
using System.Windows.Media.Imaging;
using System.IO;
using NAudio.CoreAudioApi;
using QRCoder;

partial class MainWindow : Window
{
    readonly Settings cfg;
    Snapshot S => cfg.state;
    readonly Server server;
    Audio? audio;
    readonly Lazy<MMDeviceEnumerator> devices = new();
    bool updating, dirty;
    long tap;
    string address = "";
    [STAThread]
    static int Main(string[] args)
    {
        try
        {
#pragma warning disable WPF0001
            var app = new Application { ThemeMode = ThemeMode.Dark };
#pragma warning restore WPF0001
            if (args.Contains("--test"))
            {
                app.ShutdownMode = ShutdownMode.OnExplicitShutdown;
                return Checks.Run();
            }
            return app.Run(new MainWindow());
        }
        catch (Exception e) { MessageBox.Show(e.Message, "ClickLive"); return 1; }
    }
    static Button Btn(string label, Action action)
    {
        var b = new Button { Content = label, Padding = new Thickness(10, 6, 10, 6), Margin = new Thickness(3) };
        b.Click += (_, _) => action(); return b;
    }
    static StackPanel Row(params UIElement[] items)
    {
        var row = new StackPanel { Orientation = Orientation.Horizontal, HorizontalAlignment = HorizontalAlignment.Center };
        foreach (var item in items) row.Children.Add(item); return row;
    }
    static StackPanel Column(params UIElement[] items)
    {
        var col = new StackPanel { Width = 325, Margin = new Thickness(15) };
        foreach (FrameworkElement item in items) { item.Margin = new Thickness(4); col.Children.Add(item); }
        return col;
    }
    bool stage;
    void Navigate(int delta)
    {
        int j = S.Queue().FindIndex(s => s.id == S.current.id) + delta;
        if (j >= 0 && j < S.Queue().Count) Apply(new("select", id: S.Queue()[j].id));
    }
    void Files()
    {
        var w = new Window { Title = "Copias de seguridad", Owner = this, WindowStartupLocation = WindowStartupLocation.CenterOwner, SizeToContent = SizeToContent.WidthAndHeight };
        void Restore(string path)
        {
            try
            {
                if (new FileInfo(path).Length > 1048576) throw new InvalidDataException();
                var archive = System.Text.Json.JsonSerializer.Deserialize<SongArchive>(File.ReadAllBytes(path));
                if (archive?.Valid() != true || S.playing) throw new InvalidDataException();
                if (MessageBox.Show($"¿Reemplazar biblioteca y repertorios por {archive.songs.Count} canciones? Se guardará una copia de la anterior.", "ClickLive", MessageBoxButton.YesNo) == MessageBoxResult.Yes)
                {
                    if (!Apply(new("import", archive: archive))) throw new InvalidDataException();
                    w.Close();
                }
            }
            catch { MessageBox.Show("No se pudo importar. Revisá el archivo y detené el click."); }
        }
        var export = Btn("Exportar canciones…", () =>
        {
            var p = new Microsoft.Win32.SaveFileDialog { FileName = "ClickLive.json", Filter = "ClickLive|*.json" };
            if (p.ShowDialog(w) == true) try { S.Archive().Write(p.FileName); } catch { MessageBox.Show("No se pudo exportar."); }
        });
        var import = Btn("Importar canciones…", () =>
        {
            var p = new Microsoft.Win32.OpenFileDialog { Filter = "ClickLive|*.json" };
            if (p.ShowDialog(w) == true) Restore(p.FileName);
        });
        import.IsEnabled = !S.playing && !S.live;
        Button Copy(string label, string suffix)
        {
            var path = Settings.FileName + suffix;
            var b = Btn(label, () => Restore(path)); b.IsEnabled = !S.live && !S.playing && File.Exists(path); return b;
        }
        w.Content = Column(export, import, Copy("Restaurar última copia", ".songs.json"), Copy("Restaurar copia previa al vivo", ".before-live.json"), Copy("Restaurar lista previa a importar", ".before-import.json"), new TextBlock { Text = "Detené el click para restaurar canciones.", TextWrapping = TextWrapping.Wrap });
        w.ShowDialog();
    }
    public MainWindow(Settings? fixture = null)
    {
        cfg = fixture ?? Settings.Load();
        server = new(cfg, Dispatcher, (c, author) => Apply(c, author));
        InitializeComponent();
        server.LiveChanged += () =>
        {
            RefreshNavigation();
            Filter();
            LibraryChanged?.Invoke();
        };
        Width = Math.Min(Width, SystemParameters.WorkArea.Width);
        Height = Math.Min(Height, SystemParameters.WorkArea.Height);
        bpm.LostFocus += (_, _) => { if (int.TryParse(bpm.Text, out var n)) Apply(new("bpm", n)); bpm.Text = S.current.bpm.ToString(); };
        bpm.KeyDown += (_, e) => { if (e.Key == System.Windows.Input.Key.Enter) toggle.Focus(); };
        sound.ItemsSource = new[] { "Digital", "Woodblock", "Rimshot" };
        dotted.Click += (_, _) => Apply(new("meter", meter: S.current.meter, dotted: dotted.IsChecked));
        sound.SelectionChanged += (_, _) => { if (!updating) Apply(new("sound", sound.SelectedIndex)); };
        volume.ValueChanged += (_, _) => { if (!updating) Apply(new("volume", (int)volume.Value)); };
        device.DisplayMemberPath = "FriendlyName";
        device.SelectionChanged += (_, _) => { if (!updating && device.SelectedItem is Output d) { cfg.device = d.ID; cfg.channel = 0; ActivateOutput(d); } };
        channel.SelectionChanged += (_, _) => { if (!updating && channel.SelectedIndex >= 0) { cfg.channel = channel.SelectedIndex; ActivateOutput(device.SelectedItem as Output, refreshChannels: false); } };
        toggle.Click += (_, _) => Apply(new(S.playing ? "stop" : "start"));
        search.TextChanged += (_, _) => Filter();
        WireLayout();
        editEvent.Click += (_, _) => EditEvent(S.Event());
        events.SelectionChanged += (_, _) => { if (!updating && events.SelectedValue is string id) Apply(new("chooseSet", id: id)); };
        mode.ToolTip = "Espacio: iniciar o detener. ↑ ↓: BPM (Mayús para 5). ← →: canciones. T: Tap. E: escenario.";
        PreviewKeyDown += Shortcut;
        SetStage(false);
        if (fixture != null) return;
        retryServer.Click += async (_, _) => await StartRemote();
        Loaded += async (_, _) =>
        {
            Open();
            await StartRemote();
        };
        Closing += (_, e) =>
        {
            if (S.playing && MessageBox.Show("¿Detener y salir?", "ClickLive", MessageBoxButton.YesNo) != MessageBoxResult.Yes) { e.Cancel = true; return; }
            Save(); var old = audio; audio = null; old?.Dispose();
        };
        int ticks = 0;
        var timer = new DispatcherTimer { Interval = TimeSpan.FromMilliseconds(33) };
        timer.Tick += (_, _) =>
        {
            int pos = S.playing ? audio?.clock.Position ?? 0 : 0;
            int n = pos % 16, count = pos > 0 ? pos / 16 : S.current.Beats();
            if (n != S.beat || (pos > 0 && count != S.activeBeats)) { S.beat = n; S.activeBeats = count; server.Publish(new { v = 1, type = "beat", beat = n, activeBeats = count }); }
            DrawBeats(n, count);
            clients.Text = (S.live ? "En vivo" : "Control remoto") + $" · {server.Count} conectados";
            if (++ticks % 15 == 0)
            {
                if (audio is { } engine)
                {
                    var reason = engine.Poll(out var active);
                    if (reason != null) Lost(reason + " Pulsá Reconectar.");
                    else audioStatus.Text = engine.Info + (active ? " · Motor activo" : " · Esperando audio…");
                }
                if (dirty) Save();
            }
        };
        timer.Start();
    }
    async Task StartRemote()
    {
        retryServer.Visibility = Visibility.Collapsed;
        status.Text = "Iniciando servidor…";
        status.ToolTip = null;
        try
        {
            address = await server.Start();
        }
        catch (Exception ex)
        {
            status.Text = Server.PortUnavailable(ex)
                ? "Windows rechazó el puerto configurado y el alternativo. Revisá la red o elegí otro puerto."
                : "Servidor inactivo · " + ex.GetBaseException().Message;
            status.ToolTip = ex.GetBaseException().Message;
            retryServer.Visibility = Visibility.Visible;
            return;
        }
        var endpoint = new Uri(address);
        status.Text = address;
        if (endpoint.IsLoopback)
        {
            status.Text = "Sin red local. Conectá la computadora a la red del celular y reiniciá ClickLive.";
            return;
        }
        if (endpoint.Port != cfg.port) status.Text += $"\nPuerto alternativo · {cfg.port} no disponible";
        var qrAddress = address;
        try
        {
            DisplayQr(address);
            var host = cfg.localName;
            if (cfg.Mode() != "pem" && await LocalName.Register(host, endpoint, server.InterfaceIndex))
            {
                qrAddress = new UriBuilder(endpoint) { Host = host }.Uri.GetLeftPart(UriPartial.Authority);
                status.Text = qrAddress + "\n" + status.Text;
                status.ToolTip = status.Text;
                DisplayQr(qrAddress);
            }
        }
        catch (Exception) when (qr.Source != null)
        {
            status.Text = address;
            status.ToolTip = "No se pudo anunciar el nombre local. Usá la IP.";
        }
        catch (Exception ex) { status.Text = address + "\nNo se pudo crear el QR."; status.ToolTip = ex.Message; }
    }
    void DisplayQr(string address)
    {
        using var code = QRCodeGenerator.GenerateQrCode(address, QRCodeGenerator.ECCLevel.M);
        using var png = new PngByteQRCode(code);
        qr.Source = BitmapFrame.Create(new MemoryStream(png.GetGraphic(6)), BitmapCreateOptions.None, BitmapCacheOption.OnLoad); qr.Visibility = Visibility.Visible;
    }
    void Save() { try { cfg.Save(); dirty = false; } catch { error.Text = "No se pudo guardar"; } }
    void Open()
    {
        var list = new List<Output>();
        var warnings = new List<string>();
        try { foreach (var name in NAudio.Wave.AsioOut.GetDriverNames()) list.Add(new Output(name)); }
        catch (Exception ex) { warnings.Add("ASIO · " + ex.Message); }
        try
        {
            foreach (var d in devices.Value.EnumerateAudioEndPoints(DataFlow.Render, DeviceState.Active))
                list.Add(new Output(d.FriendlyName, d));
        }
        catch (Exception ex) { warnings.Add("WASAPI · " + ex.Message); }
        updating = true;
        device.ItemsSource = list;
        var selected = list.FirstOrDefault(d => d.ID == cfg.device);
        device.SelectedItem = selected;
        device.Tag = list.Count == 0 ? "Sin salidas activas" : "Elegir salida…";
        updating = false;
        ActivateOutput(selected);
        if (warnings.Count > 0) error.Text = (error.Text + " " + string.Join(" · ", warnings)).Trim();
    }
    void ActivateOutput(Output? output, bool refreshChannels = true)
    {
        var old = audio; audio = null; old?.Dispose();
        updating = true;
        try
        {
            if (refreshChannels)
            {
                channel.ItemsSource = null;
                channel.IsEnabled = false;
                channel.Tag = "Primero elegí una salida";
            }
            if (output == null)
            {
                Lost(cfg.device.StartsWith("asio:") ? "Controlador ASIO ausente. Revisá el driver x64 y pulsá Reconectar." :
                     cfg.device == "" ? "Elegí una salida ASIO o WASAPI." : "Salida guardada no disponible. Reconectala o elegí otra.");
                return;
            }
            audio = new Audio(output, cfg.channel, count =>
            {
                if (refreshChannels || channel.Items.Count != count) channel.ItemsSource = Enumerable.Range(1, count);
                channel.IsEnabled = count > 0;
                channel.Tag = "Elegir canal…";
                if (cfg.channel < 0 || cfg.channel >= count)
                    throw new InvalidOperationException("Canal no disponible. Elegí otro canal.");
                channel.SelectedIndex = cfg.channel;
            }, (a, ex) => Dispatcher.BeginInvoke(() => { if (a == audio) Lost("Salida detenida. Pulsá Reconectar.", ex); }));
        }
        catch (Exception ex) { Lost($"No se pudo abrir {output?.FriendlyName}", ex); return; }
        finally { updating = false; }
        audioStatus.Text = audio.Info + " · Esperando audio…";
        error.Text = ""; error.ToolTip = null; S.ready = true; Apply(new("stop"));
    }
    void Lost(string message, Exception? ex = null)
    {
        var old = audio; audio = null; old?.Dispose();
        audioStatus.Text = ""; S.ready = false; Apply(new("stop"));
        error.Text = ex == null ? message : $"{message} · {ex.GetBaseException().Message}";
        error.ToolTip = ex == null ? message : $"{error.Text} (0x{ex.GetBaseException().HResult:X8})";
    }
    void Shortcut(object sender, KeyEventArgs e)
    {
        if (e.Key == Key.Escape && Keyboard.FocusedElement is TextBox) { toggle.Focus(); e.Handled = true; return; }
        if (Keyboard.FocusedElement is TextBox or PasswordBox or ComboBox || (Keyboard.Modifiers & ~ModifierKeys.Shift) != 0) return;
        if (e.IsRepeat && e.Key is not (Key.Up or Key.Down)) { if (e.Key == Key.Space) e.Handled = true; return; }
        switch (e.Key)
        {
            case Key.Space: Apply(new(S.playing ? "stop" : "start")); break;
            case Key.Left: Navigate(-1); break;
            case Key.Right: Navigate(1); break;
            case Key.Up: case Key.Down: Apply(new("step", (e.Key == Key.Up ? 1 : -1) * (Keyboard.Modifiers == ModifierKeys.Shift ? 5 : 1))); break;
            case Key.T: Tap(); break;
            case Key.E: SetStage(!stage); break;
            default: return;
        }
        e.Handled = true;
    }
    void EditEvent(Setlist? list)
    {
        var w = new Window { Title = list == null ? "Nuevo repertorio" : "Editar repertorio", Owner = this, WindowStartupLocation = WindowStartupLocation.CenterOwner, SizeToContent = SizeToContent.WidthAndHeight };
        var name = new TextBox { Text = list?.name ?? "" };
        var ids = new List<string>(list?.ids ?? []);
        var choices = new StackPanel();
        foreach (var song in S.songs)
        {
            var check = new CheckBox { Content = song.name + " · " + song.bpm + " BPM", IsChecked = ids.Contains(song.id), Padding = new Thickness(6) };
            check.Click += (_, _) => { if (check.IsChecked == true) ids.Add(song.id); else ids.Remove(song.id); };
            choices.Children.Add(check);
        }
        var remove = Btn("Eliminar", () =>
        {
            if (list != null && MessageBox.Show("¿Eliminar el repertorio? Se conservarán las canciones.", "ClickLive", MessageBoxButton.YesNo) == MessageBoxResult.Yes && Apply(new("deleteSet", id: list.id))) w.Close();
        });
        if (list == null) remove.Visibility = Visibility.Collapsed;
        w.Content = Column(new TextBlock { Text = "Nombre del evento" }, name, new TextBlock { Text = "Elegí canciones en orden. Quitar una conserva el original.", TextWrapping = TextWrapping.Wrap }, new ScrollViewer { Content = choices, Height = 270 }, Row(remove, Btn("Cancelar", w.Close), Btn("Guardar", () =>
        {
            if (Apply(new("saveSet", id: list?.id ?? "", name: name.Text, ids: ids))) w.Close();
            else MessageBox.Show("Revisá el nombre y las canciones seleccionadas.");
        })));
        w.ShowDialog();
    }

    void EditSong(Song song)
    {
        var w = new Window { Title = song.id == "" ? "Nueva canción" : "Editar canción", Owner = this, SizeToContent = SizeToContent.WidthAndHeight, WindowStartupLocation = WindowStartupLocation.CenterOwner };
        var label = new TextBox { Text = song.name };
        var tempo = new TextBox { Text = song.bpm.ToString() };
        var signature = new ComboBox { ItemsSource = Song.Meters, SelectedItem = song.meter };
        var tone = new ComboBox { ItemsSource = new[] { "Digital", "Woodblock", "Rimshot" }, SelectedIndex = song.sound };
        var unit = new CheckBox { Content = "Negra con puntillo (3 corcheas)", IsChecked = song.dotted, IsEnabled = song.meter is "6/8" or "9/8" or "12/8" };
        signature.SelectionChanged += (_, _) => { unit.IsChecked = false; unit.IsEnabled = signature.SelectedItem is "6/8" or "9/8" or "12/8"; };
        var remove = Btn("Eliminar", () =>
        {
            if (MessageBox.Show("¿Eliminar la canción de todos los repertorios y de la biblioteca?", "ClickLive", MessageBoxButton.YesNo) == MessageBoxResult.Yes && Apply(new("delete", id: song.id))) w.Close();
        });
        remove.Visibility = song.id == "" ? Visibility.Collapsed : Visibility.Visible;
        w.Content = Column(new TextBlock { Text = "Nombre" }, label, new TextBlock { Text = "BPM de la figura del denominador" }, tempo, new TextBlock { Text = "Compás" }, signature, unit, new TextBlock { Text = "Sonido" }, tone,
        Row(remove, Btn("Cancelar", w.Close), Btn("Guardar", () =>
        {
            if (int.TryParse(tempo.Text, out var n))
            {
                var draft = new Song(song.id, label.Text, n, (string)signature.SelectedItem, unit.IsChecked == true, tone.SelectedIndex);
                if (Apply(new("save", id: draft.id, name: draft.name, song: draft))) { w.Close(); return; }
            }
            MessageBox.Show("Revisá el nombre y el tempo (20 a 300 BPM).");
        })));
        w.ShowDialog();
    }
    bool Apply(Cmd c, string author = "Computadora")
    {
        var prior = S.current;
        if (c.EditsLibrary && S.live) { error.Text = "Biblioteca protegida en vivo."; return false; }
        if (c.EditsLibrary)
        {
            if (!cfg.EditLibrary(c, author))
            {
                error.Text = c.type == "undo" ? "Revisá la reproducción y los cambios posteriores." : "No se pudo guardar la lista";
                return false;
            }
        }
        else if (!S.Apply(c)) return false;
        audio?.clock.Set(S);
        dirty = !c.EditsLibrary; server.Publish(S);
        updating = true;
        var s = S.current;
        title.Text = s.name == "" ? "Sin canción" : s.name;
        if (!bpm.IsKeyboardFocused) bpm.Text = s.bpm.ToString();
        sound.SelectedIndex = s.sound; volume.Value = S.volume;
        dotted.IsChecked = s.dotted;
        toggle.Content = S.playing ? "■  Detener" : "▶  Iniciar"; toggle.IsEnabled = S.ready;
        toggle.Background = S.playing ? Red : Mint;
        RefreshNavigation();
        if (c.EditsLibrary || c.type == "chooseSet" || events.Items.Count == 0)
        {
            events.ItemsSource = new[] { new Setlist("", "Todas las canciones", []) }.Concat(S.sets).ToList();
            events.SelectedValue = S.active ?? ""; editEvent.IsEnabled = !S.live && S.active != null;
            search.Text = "";
        }
        if (c.EditsLibrary || c.type == "chooseSet" || prior.id != s.id || songs.Children.Count == 0) Filter();
        if (c.type == "select")
        {
            int index = S.Queue().Where(x => x.name.Contains(search.Text, StringComparison.CurrentCultureIgnoreCase)).ToList().FindIndex(x => x.id == s.id);
            if (index >= 0 && index < songs.Children.Count) ((FrameworkElement)songs.Children[index]).BringIntoView();
        }
        if (c.EditsLibrary || c.type is "stop" or "start" or "select") LibraryChanged?.Invoke();
        updating = false; return true;
    }
    void Tap()
    {
        long now = Environment.TickCount64, delta = now - tap; tap = now;
        if (delta is >= 200 and <= 3000) Apply(new("bpm", (int)Math.Round(60000.0 / delta)));
    }
    void Test()
    {
        if (audio != null && !S.playing) Interlocked.Exchange(ref audio.clock.Preview, 1);
    }
    void Preferences()
    {
        var w = new Window { Title = "Configuración", Owner = this, SizeToContent = SizeToContent.WidthAndHeight };
        var network = new ComboBox { SelectedValuePath = "Tag" };
        network.Items.Add(new ComboBoxItem { Content = "Automática", Tag = "" });
        foreach (var choice in Server.Networks())
            network.Items.Add(new ComboBoxItem { Content = choice.Label, Tag = choice.Id });
        network.SelectedValue = cfg.network ?? "";
        if (network.SelectedIndex < 0)
            network.SelectedIndex = network.Items.Add(new ComboBoxItem { Content = "No disponible · " + cfg.network?.Split('|').Last(), Tag = cfg.network });
        var readOnly = new CheckBox { Content = "Controles remotos en solo lectura", IsChecked = cfg.state.readOnly };
        var managed = new CheckBox { Content = "Permisos por dispositivo · HTTPS", IsChecked = cfg.managed };
        var remotes = Column();
        void ShowDevices()
        {
            remotes.Children.Clear();
            if (managed.IsChecked != true) return;
            remotes.Children.Add(new TextBlock { Text = cfg.managed ? "Verificá el código en el celular. Los permisos se aplican al elegirlos." : "Guardá para recibir solicitudes.", TextWrapping = TextWrapping.Wrap });
            if (!cfg.managed) return;
            foreach (var remote in server.Remotes())
            {
                var role = new ComboBox { ItemsSource = RemoteDevice.Titles, SelectedIndex = Array.IndexOf(RemoteDevice.Roles, remote.role) };
                role.SelectionChanged += (_, _) =>
                {
                    if (role.SelectedIndex >= 0 && !server.Assign(remote.id, RemoteDevice.Roles[role.SelectedIndex]))
                    { ShowDevices(); MessageBox.Show(w, "No se pudo guardar el permiso."); }
                };
                remotes.Children.Add(Row(new TextBlock { Text = (remote.online ? "● " : "○ ") + remote.id[..10] }, role));
                if (remote.role == "director")
                {
                    var edit = new CheckBox { Content = "Editar", IsChecked = remote.edit, Margin = new Thickness(5) };
                    var order = new CheckBox { Content = "Ordenar", IsChecked = remote.order, Margin = new Thickness(5) };
                    var canLive = new CheckBox { Content = "En vivo", IsChecked = remote.canLive, Margin = new Thickness(5) };
                    void UpdateGrant(object sender, RoutedEventArgs args)
                    {
                        if (!server.Assign(remote.id, remote.role, edit.IsChecked == true, order.IsChecked == true, canLive.IsChecked == true))
                        { ShowDevices(); MessageBox.Show(w, "No se pudo guardar el permiso."); }
                    }
                    edit.Click += UpdateGrant;
                    order.Click += UpdateGrant;
                    canLive.Click += UpdateGrant;
                    remotes.Children.Add(Row(edit, order, canLive));
                }
            }
            if (server.Remotes().Length == 0) remotes.Children.Add(new TextBlock { Text = "Esperando dispositivos…" });
        }
        managed.Click += (_, _) => ShowDevices();
        var inviteButton = Btn("Compartir repertorio", () => ShowInvite(w));
        inviteButton.Visibility = ShowIf(cfg.managed && !S.readOnly);
        var proposalsButton = Btn("Propuestas", () => ShowProposals(w));
        void CountProposals() {
            proposalsButton.Visibility = cfg.managed ? Visibility.Visible : Visibility.Collapsed;
            proposalsButton.Content = $"Propuestas ({server.Proposals.Count})";
        }
        CountProposals();
        server.InboxChanged += CountProposals;
        w.Closed += (_, _) => server.InboxChanged -= CountProposals;
        server.DevicesChanged += ShowDevices;
        w.Closed += (_, _) => server.DevicesChanged -= ShowDevices;
        ShowDevices();
        var pin = new PasswordBox { Password = cfg.pin };
        var port = new TextBox { Text = cfg.port.ToString() };
        var cert = new TextBox { Text = cfg.cert }; var key = new TextBox { Text = cfg.key };
        var mode = new ComboBox { ItemsSource = new[] { "HTTPS automático", "HTTP sin cifrar", "HTTPS con PEM" },
            SelectedIndex = cfg.Mode() switch { "auto" => 0, "http" => 1, _ => 2 } };
        var host = new TextBox { Text = cfg.localName };
        var export = Btn("Exportar certificado raíz…", () =>
        {
            var dialog = new Microsoft.Win32.SaveFileDialog { FileName = "ClickLive-CA.cer", Filter = "Certificado público|*.cer" };
            if (server.PublicRoot is not { } data || dialog.ShowDialog(w) != true) return;
            try { File.WriteAllBytes(dialog.FileName, data); }
            catch (Exception ex) { MessageBox.Show(w, ex.Message, "ClickLive"); }
        });
        export.IsEnabled = server.PublicRoot != null;
        var help = new TextBlock { Text = "Instalá la raíz de esta computadora en cada celular de confianza. Disponible al iniciar HTTPS automático.", TextWrapping = TextWrapping.Wrap };
        var pem = new StackPanel();
        foreach (var item in new UIElement[] { new TextBlock { Text = "Certificado PEM" }, cert, new TextBlock { Text = "Clave PEM" }, key })
            pem.Children.Add(item);
        var label = new TextBlock { Text = "Nombre local" };
        void RefreshMode()
        {
            pem.Visibility = mode.SelectedIndex == 2 ? Visibility.Visible : Visibility.Collapsed;
            label.Visibility = host.Visibility = mode.SelectedIndex != 2 ? Visibility.Visible : Visibility.Collapsed;
            help.Visibility = export.Visibility = mode.SelectedIndex == 0 ? Visibility.Visible : Visibility.Collapsed;
        }
        mode.SelectionChanged += (_, _) => RefreshMode();
        RefreshMode();
        var exclusive = new CheckBox { Content = "Control solo desde esta computadora" };
        var live = Btn("", () =>
        {
            bool enable = !S.live;
            var prompt = enable ? "Se guardará una copia y se bloquearán las ediciones. " +
                (exclusive.IsChecked == true || !cfg.managed || S.readOnly ? "Solo esta computadora podrá controlar el click." :
                "Administradores y directores podrán controlar el click.") : "¿Volver a permitir cambios según los permisos de cada dispositivo?";
            if (MessageBox.Show(w, prompt, "Modo En vivo", MessageBoxButton.OKCancel) != MessageBoxResult.OK || enable == S.live) return;
            if (server.SetLive(enable, exclusive.IsChecked == true)) w.Close();
            else MessageBox.Show(w, "No se pudo guardar la copia previa. En vivo sigue desactivado.");
        });
        void RefreshLive()
        {
            live.Content = S.live ? "Salir del modo En vivo" : "Activar modo En vivo";
            exclusive.Visibility = ShowIf(!S.live && cfg.managed && !S.readOnly);
        }
        RefreshLive();
        server.LiveChanged += RefreshLive;
        w.Closed += (_, _) => server.LiveChanged -= RefreshLive;
        w.MaxHeight = SystemParameters.WorkArea.Height;
        w.Content = new ScrollViewer { VerticalScrollBarVisibility = ScrollBarVisibility.Auto, Content = Column(
            live, exclusive,
            new TextBlock { Text = "HTTP no cifra el PIN. Un PIN vacío desactiva la protección.", TextWrapping = TextWrapping.Wrap },
            inviteButton, proposalsButton, Btn("Historial y papelera", () => ShowHistory(w)),
            pin, readOnly, managed, remotes, Btn("Revocar sesiones", server.Revoke),
            new TextBlock { Text = "Reiniciá ClickLive para aplicar cambios de red, puerto o TLS.", TextWrapping = TextWrapping.Wrap },
            new TextBlock { Text = "Red del control remoto" }, network,
            new TextBlock { Text = "Conexión" }, mode, new TextBlock { Text = "Puerto preferido" }, port,
            label, host, help, export, pem,
            Btn("Guardar", () =>
            {
                var name = host.Text.Trim().ToLowerInvariant();
                if (!int.TryParse(port.Text, out int p) || p is < 1 or > 65535)
                { MessageBox.Show(w, "Elegí un puerto entre 1 y 65535."); return; }
                if (mode.SelectedIndex == 2 && (cert.Text == "" || key.Text == ""))
                { MessageBox.Show(w, "Indicá el certificado y la clave PEM."); return; }
                if (mode.SelectedIndex != 2 && !Settings.ValidHost(name))
                { MessageBox.Show(w, "Usá un nombre como clicklive.local."); return; }
                if (managed.IsChecked == true && mode.SelectedIndex == 1)
                { MessageBox.Show(w, "Elegí HTTPS y reiniciá ClickLive."); return; }
                cfg.managed = managed.IsChecked == true;
                if (mode.SelectedIndex != 2) cfg.localName = name;
                cfg.remoteMode = mode.SelectedIndex switch { 0 => "auto", 1 => "http", _ => "pem" };
                cfg.network = network.SelectedValue as string;
                cfg.state.readOnly = readOnly.IsChecked == true;
                cfg.pin = pin.Password; cfg.port = p; cfg.cert = cert.Text; cfg.key = key.Text; server.Revoke(); Save(); w.Close();
            })) };
        w.ShowDialog();
    }
}
