using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Shapes;

partial class MainWindow
{
    static SolidColorBrush Paint(byte r, byte g, byte b)
    {
        var brush = new SolidColorBrush(Color.FromRgb(r, g, b));
        brush.Freeze();
        return brush;
    }
    static readonly Brush Mint = Paint(24, 197, 191), Ink = Paint(8, 40, 42), Muted = Paint(170, 176, 182),
        Tile = Paint(30, 35, 41), ActiveTile = Paint(20, 55, 47), Grey = Paint(67, 69, 73), Red = Paint(255, 112, 103);
    static Visibility ShowIf(bool visible) => visible ? Visibility.Visible : Visibility.Collapsed;
    static TextBlock Caption(string text, double size, Brush? color = null, bool bold = false) => new()
    {
        Text = text,
        FontSize = size,
        Foreground = color ?? Brushes.WhiteSmoke,
        FontWeight = bold ? FontWeights.SemiBold : FontWeights.Normal,
        TextTrimming = TextTrimming.CharacterEllipsis,
        VerticalAlignment = VerticalAlignment.Center
    };
    static Button Compact(string text, Action action)
    {
        var b = Btn(text, action);
        b.Padding = new Thickness(7, 1, 7, 1);
        b.Margin = new Thickness(3, 0, 3, 0);
        return b;
    }
    void WireLayout()
    {
        foreach (var delta in new[] { -5, -1, 1, 5 })
            steps.Children.Add(Compact(delta > 0 ? "+" + delta : delta.ToString(), () => Apply(new("step", delta))));
        steps.Children.Add(Compact("Tap", Tap));
        foreach (var m in Song.Meters)
            meters.Children.Add(Compact(m, () => Apply(new("meter", meter: m, dotted: false))));
        previous.Click += (_, _) => Navigate(-1);
        next.Click += (_, _) => Navigate(1);
        mode.Click += (_, _) => SetStage(!stage);
        reconnect.Click += (_, _) => Open();
        preview.Click += (_, _) => Test();
        preferences.Click += (_, _) => Preferences();
        backups.Click += (_, _) => Files();
        createSong.Click += (_, _) => EditSong(S.current with { id = "", name = "" });
        createEvent.Click += (_, _) => EditEvent(null);
        saveActive.Click += (_, _) => EditSong(S.current);
        keyboard.Click += (_, _) => MessageBox.Show(this, "Espacio     Iniciar o detener\n↑   ↓           Ajustar 1 BPM\nMayús + ↑ ↓    Ajustar 5 BPM\n←   →         Canción anterior o siguiente\nT                Tap tempo\nE                Modo escenario\nEsc            Salir de escenario", "Atajos de teclado");
        KeyDown += (_, e) => { if (e.Key == Key.Escape && stage) SetStage(false); };
    }
    void RefreshNavigation()
    {
        var queue = S.Queue();
        int index = queue.FindIndex(x => x.id == S.current.id);
        void Update(Button button, int j, string label)
        {
            button.IsEnabled = j >= 0 && j < queue.Count;
            var text = new StackPanel();
            text.Children.Add(Caption(label, stage ? 15 : 11, Muted, true));
            text.Children.Add(Caption(button.IsEnabled ? queue[j].name : "—", stage ? 23 : 14, null, true));
            button.Content = text;
            button.Height = stage ? 80 : 48;
        }
        Update(previous, index - 1, "◀  Anterior");
        Update(next, index + 1, "▶  Siguiente");
        var s = S.current;
        string unit = s.dotted ? $"Negra con puntillo a {s.bpm / 3.0:0.#}" : s.meter.EndsWith("8") ? "Corchea" : "Negra";
        signature.Text = (stage && S.live ? "En vivo · " : "") + (stage ? s.meter + " · " : "") + "BPM · " + unit;
        dotted.Visibility = ShowIf(!stage && s.meter is "6/8" or "9/8" or "12/8");
        foreach (Button b in meters.Children)
        {
            bool selected = (string)b.Content == s.meter;
            b.Background = selected ? Mint : Grey;
            b.Foreground = selected ? Ink : Brushes.WhiteSmoke;
        }
        total.Text = queue.Count.ToString();
        createSong.IsEnabled = createEvent.IsEnabled = !S.live;
        editEvent.IsEnabled = !S.live && S.active != null;
        saveActive.Visibility = ShowIf(!S.live && S.songs.Any(x => x.id == s.id && x != s));
        preview.IsEnabled = S.ready && !S.playing;
    }
    void SetStage(bool enabled)
    {
        stage = enabled;
        mode.Content = stage ? "Salir de escenario" : "⛶   Escenario";
        setup.Visibility = library.Visibility = divider.Visibility = meters.Visibility = ShowIf(!stage);
        Grid.SetColumnSpan(controls, stage ? 3 : 1);
        controls.VerticalAlignment = stage ? VerticalAlignment.Center : VerticalAlignment.Top;
        bpm.FontSize = stage ? 136 : 76;
        bpm.IsReadOnly = stage;
        toggle.Height = stage ? 96 : 32;
        toggle.FontSize = stage ? 36 : 15;
        title.FontSize = stage ? 34 : 22;
        signature.FontSize = stage ? 20 : 14;
        RefreshNavigation();
        DrawBeats(0, S.current.Beats());
    }
    int lastBeat = -1, lastCount = -1;
    bool wasPending, wasStage;
    void DrawBeats(int beat, int count)
    {
        bool pending = count != S.current.Beats();
        if (lastCount == count && lastBeat == beat && wasPending == pending && wasStage == stage) return;
        if (lastCount != count || wasPending != pending || wasStage != stage)
        {
            pulse.Children.Clear();
            for (int i = 0; i < count; i++)
                pulse.Children.Add(new Rectangle { Width = stage ? Math.Min(120, 720 / count) : 14, Height = stage ? 22 : 14, RadiusX = 7, RadiusY = 7, Margin = new Thickness(4, 0, 4, 0) });
            if (pending) pulse.Children.Add(Caption(" Próximo compás", 12, Brushes.Orange));
        }
        for (int i = 0; i < count; i++) ((Rectangle)pulse.Children[i]).Fill = i + 1 == beat ? Mint : Muted;
        lastCount = count; lastBeat = beat; wasPending = pending; wasStage = stage;
    }
    void Filter()
    {
        songs.Children.Clear();
        hint.Visibility = ShowIf(search.Text.Length == 0);
        var queue = S.Queue();
        for (int i = 0; i < queue.Count; i++)
        {
            var item = queue[i];
            if (!item.name.Contains(search.Text, StringComparison.CurrentCultureIgnoreCase)) continue;
            songs.Children.Add(SongRow(item, i, queue.Count));
        }
        empty.Text = songs.Children.Count > 0 ? "" : search.Text.Length > 0 ? "Sin resultados" : S.live ? "Biblioteca protegida en vivo." : S.active != null ? "Usá Editar para agregar canciones al repertorio." : "Usá Nueva para guardar tu primera canción.";
        empty.IsHitTestVisible = false;
    }
    Border SongRow(Song item, int index, int count)
    {
        bool current = item.id == S.current.id;
        var background = current ? ActiveTile : Tile;
        var line = new DockPanel();
        var card = new Border { Background = background, CornerRadius = new CornerRadius(10), Margin = new Thickness(0, 0, 0, 6), Padding = new Thickness(9, 7, 8, 7), Child = line, Height = 56 };
        var handle = Caption("☰", 14, Muted);
        handle.Width = 26;
        handle.Cursor = Cursors.SizeAll;
        handle.ToolTip = "Arrastrá para cambiar el orden";
        handle.MouseMove += (_, e) => { if (e.LeftButton == MouseButtonState.Pressed) DragDrop.DoDragDrop(handle, new DataObject("ClickLive.Song", item.id), DragDropEffects.Move); };
        card.AllowDrop = !S.live;
        card.DragEnter += (_, _) => card.Background = Grey;
        card.DragLeave += (_, _) => card.Background = background;
        card.Drop += (_, e) =>
        {
            card.Background = background;
            if (e.Data.GetData("ClickLive.Song") is string id && id != item.id) Apply(new("reorder", id: id, target: item.id));
        };
        if (!S.live) line.Children.Add(handle);
        var menu = new ContextMenu();
        foreach (var delta in new[] { -1, 1 })
        {
            var move = new MenuItem { Header = delta < 0 ? "Subir" : "Bajar", IsEnabled = index + delta >= 0 && index + delta < count };
            move.Click += (_, _) => Apply(new("move", delta, id: item.id));
            menu.Items.Add(move);
        }
        var more = Compact("•••", () => menu.IsOpen = true);
        more.Background = Brushes.Transparent;
        more.ToolTip = "Cambiar posición";
        menu.PlacementTarget = more;
        var edit = Compact("\uE70F", () => EditSong(item.id == S.current.id ? S.current : item));
        edit.FontFamily = new FontFamily("Segoe MDL2 Assets");
        edit.ToolTip = "Editar canción";
        foreach (var b in new[] { more, edit })
        {
            b.VerticalAlignment = VerticalAlignment.Center;
            b.Height = 27;
            DockPanel.SetDock(b, Dock.Right);
            if (!S.live) line.Children.Add(b);
        }
        var load = Compact("", () => Apply(new("select", id: item.id)));
        load.Margin = new Thickness(0); load.Padding = new Thickness(0);
        load.Background = Brushes.Transparent;
        load.HorizontalContentAlignment = HorizontalAlignment.Stretch;
        var body = new DockPanel();
        var icon = Caption(current ? "✔" : "♫", 15, current ? Mint : Muted);
        icon.Width = 25; body.Children.Add(icon);
        var speed = new StackPanel { Width = 42, VerticalAlignment = VerticalAlignment.Center };
        speed.Children.Add(Caption(item.bpm.ToString(), 16, null, true));
        speed.Children.Add(Caption("BPM", 10, Muted, true));
        DockPanel.SetDock(speed, Dock.Right); body.Children.Add(speed);
        string unit = item.dotted ? "Negra con puntillo" : item.meter.EndsWith("8") ? "Corchea" : "Negra";
        string info = $"{item.meter} · {unit} · {sound.Items[item.sound]}";
        var labels = new StackPanel { VerticalAlignment = VerticalAlignment.Center };
        labels.Children.Add(Caption(item.name, 14, null, true));
        labels.Children.Add(Caption(info, 11, Muted));
        body.Children.Add(labels); load.Content = body; load.ToolTip = item.name + " · " + info;
        line.Children.Add(load);
        return card;
    }
}
