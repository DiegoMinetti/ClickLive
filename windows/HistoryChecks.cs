using System.IO;
static class HistoryChecks
{
    public static void Run()
    {
        var tmp = Directory.CreateTempSubdirectory();
        var file = Settings.FileName;
        try
        {
            Settings.FileName = Path.Combine(tmp.FullName, "settings.json");
            var cfg = new Settings();
            void Check(bool ok) { if (!ok) throw new InvalidOperationException("History check failed"); }
            bool Edit(Cmd c) => cfg.EditLibrary(c, "Computadora");
            for (int i = 0; i < 52; i++) Check(Edit(new("save", id: "", name: $"Tema {i}")));
            Check(cfg.history.Count == 50);
            var song = cfg.state.songs[1];
            Check(Edit(new("saveSet", id: "", name: "Evento", ids: [song.id])));
            Check(Edit(new("delete", id: song.id)));
            cfg = Settings.Load();
            var restore = new Cmd("undo", id: cfg.history[0].row.id);
            cfg.state.playing = true;
            Check(!Edit(restore) && cfg.state.songs.Count == 51);
            cfg.state.playing = false;
            Check(Edit(restore) && cfg.state.songs[1] == song && cfg.state.sets[0].ids.Single() == song.id);
            Check(!Edit(restore));
            Check(Edit(new("import", archive: new(1, []))));
            cfg = Settings.Load();
            Check(Edit(new("undo", id: cfg.history[0].row.id)) && cfg.state.songs[1] == song);
            Check(Edit(new("save", id: song.id, name: "Cambio")));
            var undo = new Cmd("undo", id: cfg.history[0].row.id);
            Check(Edit(new("save", id: song.id, name: "Otro")));
            Check(!Edit(undo) && cfg.state.songs[1].name == "Otro");
            cfg.managed = true;
            cfg.state.playing = true;
            cfg.state.beat = 3;
            var current = cfg.state.current;
            Check(cfg.SetLive(true, true) && cfg.state.hostOnly && cfg.state.playing && cfg.state.beat == 3);
            var backup = System.Text.Json.JsonSerializer.Deserialize<SongArchive>(File.ReadAllText(Settings.FileName + ".before-live.json"))!;
            Check(backup.Valid() && backup.songs.SequenceEqual(cfg.state.songs) && backup.active == cfg.state.active);
            Check(!Edit(new("delete", id: song.id)) && !cfg.SetLive(true));
            cfg.Save();
            Check(!Settings.Load().state.live);
            Check(cfg.SetLive(false) && cfg.state.playing && cfg.state.current == current);
            Settings.FileName = Path.Combine(Settings.FileName, "invalid");
            Check(!cfg.SetLive(true) && !cfg.state.live && cfg.state.playing);
        }
        finally { Settings.FileName = file; tmp.Delete(true); }
    }
}
