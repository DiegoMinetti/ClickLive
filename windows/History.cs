using System.IO;

record HistoryRow(string id, long time, string author, string title, bool trash = false, bool done = false)
{
    public static HistoryRow Create(string author, string title, bool trash = false, bool done = false) =>
        new(Guid.NewGuid().ToString(), DateTimeOffset.UtcNow.ToUnixTimeSeconds(), author, title, trash, done);
}

record Change(HistoryRow row, Song? oldSong = null, Song? newSong = null, Setlist? oldSet = null,
    Setlist? newSet = null, int position = 0, Dictionary<string, int>? places = null,
    List<string>? beforeOrder = null, List<string>? afterOrder = null,
    SongArchive? beforeImport = null, SongArchive? afterImport = null)
{
    static bool Same(Setlist? a, Setlist? b) => a == b ||
        (a != null && b != null && a.id == b.id && a.name == b.name && a.ids.SequenceEqual(b.ids));
    public static bool Same(SongArchive a, SongArchive? b) => b != null && a.active == b.active &&
        a.songs.SequenceEqual(b.songs) && a.sets!.Count == b.sets!.Count &&
        a.sets.Zip(b.sets).All(pair => Same(pair.First, pair.Second));

    public static Change? Capture(Cmd c, Snapshot a, Snapshot b, string author)
    {
        HistoryRow Row(string title, bool trash = false) => HistoryRow.Create(author, title, trash);
        if (c.type is "save" or "delete")
        {
            var id = c.id == "" ? b.songs.Last().id : c.id!;
            var old = a.songs.Find(x => x.id == id);
            var next = b.songs.Find(x => x.id == id);
            if (old == next) return null;
            var song = next ?? old!;
            var action = next == null ? "Eliminada" : old == null ? "Creada" : "Editada";
            var title = $"{action} · {song.name} · {song.bpm} BPM · {song.meter}";
            if (next != null && old != null)
            {
                string[] sounds = ["Digital", "Woodblock", "Rimshot"];
                if (old.sound != next.sound) title += $" · {sounds[old.sound]} → {sounds[next.sound]}";
                if (old.dotted != next.dotted) title += next.dotted ? " · Con puntillo" : " · Sin puntillo";
                return new(Row(title + $" (antes: {old.name} · {old.bpm} BPM · {old.meter})"), old, next);
            }
            var source = next == null ? a : b;
            var places = source.sets.Where(x => x.ids.Contains(id)).ToDictionary(x => x.id, x => x.ids.IndexOf(id));
            return new(Row(title, next == null), old, next, position: source.songs.IndexOf(song), places: places);
        }
        if (c.type is "saveSet" or "deleteSet")
        {
            var id = c.id == "" ? b.active : c.id;
            var old = a.sets.Find(x => x.id == id);
            var next = b.sets.Find(x => x.id == id);
            if (Same(old, next)) return null;
            var action = next == null ? "eliminado" : old == null ? "creado" : "editado";
            var title = $"Repertorio {action} · {(next ?? old!).name}";
            if (old != null && next != null && old.name != next.name) title += $" (antes: {old.name})";
            return new(Row(title, next == null),
                oldSet: old, newSet: next, position: a.sets.FindIndex(x => x.id == id));
        }
        if (c.type is "move" or "reorder")
        {
            var row = Row("Orden · " + (a.Event()?.name ?? "Todas las canciones") + " · " + a.songs.Find(x => x.id == c.id)?.name);
            if (a.Event() is Setlist ev)
                return Same(ev, b.Event()) ? null : new(row, oldSet: ev, newSet: b.Event());
            if (a.songs.SequenceEqual(b.songs)) return null;
            return new(row, beforeOrder: a.songs.Select(x => x.id).ToList(), afterOrder: b.songs.Select(x => x.id).ToList());
        }
        if (c.type is not ("import" or "review") || Same(a.Archive(), b.Archive())) return null;
        var batchTitle = c.type == "review" ? "Propuesta aprobada" : "Importación";
        return new(Row($"{batchTitle} · {a.songs.Count} → {b.songs.Count} canciones"),
            beforeImport: a.Archive(), afterImport: b.Archive());
    }

    // The caller supplies a private copy. Reject conflicts before committing it.
    public bool Restore(Snapshot s)
    {
        if (s.playing || row.done) return false;
        if (beforeImport != null)
            return Same(s.Archive(), afterImport) && s.Apply(new("import", archive: beforeImport));
        if (beforeOrder != null)
        {
            if (!s.songs.Select(x => x.id).SequenceEqual(afterOrder!)) return false;
            var lookup = s.songs.ToDictionary(x => x.id);
            s.songs = beforeOrder.Select(id => lookup[id]).ToList();
        }
        else if ((oldSong ?? newSong) is Song song)
        {
            int i = s.songs.FindIndex(x => x.id == song.id);
            if ((i < 0 ? null : s.songs[i]) != newSong) return false;
            if (i >= 0 && oldSong != null)
            {
                s.songs[i] = oldSong;
                if (s.current.id == song.id) s.current = oldSong;
            }
            else if (oldSong != null)
            {
                s.songs.Insert(Math.Min(position, s.songs.Count), oldSong);
                foreach (var list in s.sets)
                    if (places!.TryGetValue(list.id, out int p)) list.ids.Insert(Math.Min(p, list.ids.Count), song.id);
            }
            else
            {
                if (s.sets.Any(x => x.ids.Contains(song.id) && !places!.ContainsKey(x.id))) return false;
                if (!s.Apply(new("delete", id: song.id))) return false;
            }
        }
        else if ((oldSet ?? newSet) is Setlist list)
        {
            int i = s.sets.FindIndex(x => x.id == list.id);
            if (!Same(i < 0 ? null : s.sets[i], newSet)) return false;
            if (i >= 0) s.sets.RemoveAt(i);
            if (oldSet != null) s.sets.Insert(i >= 0 ? i : Math.Min(position, s.sets.Count), oldSet);
            else if (s.active == list.id) s.active = null;
        }
        else return false;
        return s.Archive().Valid();
    }
}

partial class Settings
{
    public List<Change> history { get; set; } = [];
    public bool EditLibrary(Cmd c, string author)
    {
        if (state.live) return false;
        var original = state;
        var prior = history;
        try
        {
            var copy = original.CloneForEdit();
            var entries = new List<Change>(prior);
            if (c.type == "undo")
            {
                int i = entries.FindIndex(x => x.row.id == c.id);
                if (i < 0 || !entries[i].Restore(copy)) return false;
                var entry = entries[i];
                var row = entry.row;
                entries[i] = entry with { row = row with { done = true } };
                Cmd? removal = entry switch
                {
                    { oldSong: null, newSong: Song song } => new("delete", id: song.id),
                    { oldSet: null, newSet: Setlist list } => new("deleteSet", id: list.id),
                    _ => null
                };
                var audit = HistoryRow.Create(author, (row.trash ? "Restaurado" : "Deshecho") + " · " + row.title, done: true);
                entries.Insert(0, removal == null ? new Change(audit) : Change.Capture(removal, original, copy, author) ?? new Change(audit));
            }
            else
            {
                if (!copy.Apply(c)) return false;
                if (Change.Capture(c, original, copy, author) is Change change) entries.Insert(0, change);
            }
            if (original.songs.Count > 0 || original.sets.Count > 0)
            {
                var backup = original.Archive();
                backup.Write(FileName + ".songs.json");
                if (c.type is "import" or "review") backup.Write(FileName + ".before-import.json");
            }
            state = copy;
            history = entries.Take(50).ToList();
            Save();
            return true;
        }
        catch { state = original; history = prior; return false; }
    }
}
