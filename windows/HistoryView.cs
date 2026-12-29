using System.Windows;
using System.Windows.Controls;

partial class MainWindow
{
    event Action? LibraryChanged;
    void ShowHistory(Window owner)
    {
        var dialog = new Window { Owner = owner, Title = "Historial y papelera", SizeToContent = SizeToContent.WidthAndHeight };
        var tabs = new ComboBox { ItemsSource = new[] { "Historial", "Papelera" }, SelectedIndex = 0 };
        var searchBox = new TextBox();
        var rows = new StackPanel();
        var status = new TextBlock { TextWrapping = TextWrapping.Wrap };
        void Refresh()
        {
            rows.Children.Clear();
            status.Text = S.live ? "Biblioteca protegida en vivo." : S.playing ? "Detené el click para restaurar." : "Últimos 50 cambios de la biblioteca.";
            foreach (var entry in cfg.history)
            {
                var row = entry.row;
                if (tabs.SelectedIndex == 1 && (!row.trash || row.done)) continue;
                if (!row.title.Contains(searchBox.Text, StringComparison.CurrentCultureIgnoreCase)) continue;
                var date = DateTimeOffset.FromUnixTimeSeconds(row.time).LocalDateTime;
                rows.Children.Add(new TextBlock { Text = row.title, TextWrapping = TextWrapping.Wrap, Margin = new Thickness(0,10,0,2) });
                rows.Children.Add(new TextBlock { Text = $"{date:g} · {row.author}", FontSize = 12 });
                if (row.done) continue;
                var action = row.trash ? "Restaurar" : "Deshacer";
                var button = Btn(action, () =>
                {
                    if (MessageBox.Show(dialog, $"¿{action} este cambio?\n{row.title}", "ClickLive", MessageBoxButton.YesNo) != MessageBoxResult.Yes) return;
                    if (!Apply(new("undo", id: row.id)))
                        MessageBox.Show(dialog, "No se pudo restaurar. Revisá la reproducción y los cambios posteriores.");
                });
                button.IsEnabled = !S.playing && !S.live;
                rows.Children.Add(button);
            }
            if (rows.Children.Count == 0) rows.Children.Add(new TextBlock { Text = searchBox.Text != "" ? "Sin resultados" :
                tabs.SelectedIndex == 1 ? "Papelera vacía" : "Todavía no hay cambios" });
        }
        tabs.SelectionChanged += (_, _) => Refresh();
        searchBox.TextChanged += (_, _) => Refresh();
        dialog.Content = Column(tabs, new TextBlock { Text = "Buscar canción o repertorio" }, searchBox, status,
            new ScrollViewer { Content = rows, Height = 300, VerticalScrollBarVisibility = ScrollBarVisibility.Auto },
            Btn("Cerrar", dialog.Close));
        LibraryChanged += Refresh;
        dialog.Closed += (_, _) => LibraryChanged -= Refresh;
        Refresh();
        dialog.ShowDialog();
    }
}
