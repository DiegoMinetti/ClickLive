using System.IO;
using System.Text.Json;

record Song(string id = "", string name = "", int bpm = 120, string meter = "4/4", bool dotted = false, int sound = 0)
{
    public static readonly string[] Meters = ["2/4", "3/4", "4/4", "5/4", "6/8", "7/8", "9/8", "12/8"];
    public int Beats() => int.Parse(meter.Split('/')[0]) / (dotted ? 3 : 1);
    public bool Valid() => Meters.Contains(meter) && bpm is >= 20 and <= 300 && sound is >= 0 and <= 2 && (!dotted || meter is "6/8" or "9/8" or "12/8");
}
record Setlist(string id, string name, List<string> ids)
{
    public bool Valid(HashSet<string> library) => Guid.TryParseExact(id, "D", out _) && !string.IsNullOrWhiteSpace(name) && System.Text.Encoding.UTF8.GetByteCount(name) <= 160 && ids != null && ids.Distinct().Count() == ids.Count && ids.All(library.Contains);
}
record SongArchive(int version, List<Song> songs, List<Setlist>? sets = null, string? active = null)
{
    public bool Valid() => ((version == 1 && sets == null && active == null) || version == 2) && songs is { Count: <= 500 } && songs.All(s => s != null && Guid.TryParseExact(s.id, "D", out _) && s.Valid() && !string.IsNullOrWhiteSpace(s.name) && System.Text.Encoding.UTF8.GetByteCount(s.name) <= 160) && songs.Select(s => s.id).Distinct().Count() == songs.Count && ValidSets();
    bool ValidSets()
    {
        var lists = sets ?? [];
        var library = songs.Select(x => x.id).ToHashSet();
        return lists.Count <= 32 && lists.All(x => x != null && x.Valid(library)) && lists.Select(x => x.id).Distinct().Count() == lists.Count && (active == null || lists.Any(x => x.id == active));
    }
    public void Write(string path)
    {
        var temp = path + Guid.NewGuid().ToString("N") + ".tmp";
        try { File.WriteAllText(temp, JsonSerializer.Serialize(this)); File.Move(temp, path, true); }
        finally { File.Delete(temp); }
    }
}
record Cmd(string type, int? value = null, string? meter = null, bool? dotted = null, string? id = null, string? name = null, string? pin = null, int v = 0, Song? song = null, string? target = null, SongArchive? archive = null, List<string>? ids = null, string? token = null, string? role = null, bool? edit = null, bool? order = null, bool? canLive = null, bool? mobile = null)
{
    public bool EditsLibrary => type is "review" or "undo" or "import" or "save" or "delete" or "move" or "reorder" or "saveSet" or "deleteSet";
}
class Snapshot
{
    public int v => 1;
    public string type => "state";
    public Song current { get; set; } = new();
    public List<Song> songs { get; set; } = [];
    public List<Setlist> sets { get; set; } = [];
    public string? active { get; set; }
    public Setlist? Event() => sets.FirstOrDefault(x => x.id == active);
    public SongArchive Archive() => new(2, songs, sets, active);
    public List<Song> Queue()
    {
        var list = Event();
        if (list == null) return songs;
        var lookup = songs.ToDictionary(x => x.id);
        return list.ids.Select(id => lookup[id]).ToList();
    }
    public int volume { get; set; } = 50;
    public bool playing { get; set; }
    public bool live { get; set; }
    public bool hostOnly { get; set; }
    public bool readOnly { get; set; }
    public bool ready { get; set; }
    public int? activeBeats { get; set; }
    public int beat { get; set; }
    public Snapshot CloneForEdit() { var copy = (Snapshot)MemberwiseClone(); copy.songs = [.. songs]; copy.sets = sets.Select(x => x with { ids = [.. x.ids] }).ToList(); return copy; }
    public bool Apply(Cmd c)
    {
        if (live && c.EditsLibrary) return false;
        var s = current;
        int i = songs.FindIndex(x => x.id == c.id);
        int n = c.value ?? int.MinValue;
        switch (c.type)
        {
            case "chooseSet" when c.id == "" || sets.Any(x => x.id == c.id): active = c.id == "" ? null : c.id; break;
            case "saveSet" when c.id != null && c.name != null && c.ids != null:
                var list = new Setlist(c.id == "" ? Guid.NewGuid().ToString() : c.id, c.name.Trim(), c.ids);
                if (!list.Valid(songs.Select(x => x.id).ToHashSet())) return false;
                int j = sets.FindIndex(x => x.id == c.id);
                if (j >= 0) sets[j] = list; else if (c.id == "" && sets.Count < 32) sets.Add(list); else return false;
                active = list.id; break;
            case "deleteSet":
                if (sets.RemoveAll(x => x.id == c.id) == 0) return false;
                if (active == c.id) active = null; break;
            case "move" or "reorder" when Event() is Setlist ev:
                int from = ev.ids.IndexOf(c.id ?? "");
                int dest = c.type == "move" ? (n is -1 or 1 ? from + n : -1) : ev.ids.IndexOf(c.target ?? "");
                if (from < 0 || dest < 0 || dest >= ev.ids.Count) return false;
                ev.ids.RemoveAt(from); ev.ids.Insert(dest, c.id!); break;
            case "start" when ready: playing = true; break;
            case "stop": playing = false; beat = 0; break;
            case "volume" when n is >= 0 and <= 100: volume = n; break;
            case "bpm": s = s with { bpm = n }; break;
            case "step" when n is -1 or 1 or -5 or 5: s = s with { bpm = Math.Clamp(s.bpm + n, 20, 300) }; break;
            case "sound": s = s with { sound = n }; break;
            case "meter" when c.meter != null && c.dotted != null: s = s with { meter = c.meter, dotted = c.dotted.Value }; break;
            case "select" when i >= 0: playing = false; beat = 0; s = songs[i]; break;
            case "save" when !string.IsNullOrWhiteSpace(c.name) && System.Text.Encoding.UTF8.GetByteCount(c.name.Trim()) <= 160:
                if (i < 0 && (c.id != "" || songs.Count >= 500)) return false;
                if (c.song != null)
                {
                    if (!c.song.Valid() || c.song.id != c.id) return false;
                    s = c.song;
                }
                s = s with { name = c.name.Trim(), id = i < 0 ? Guid.NewGuid().ToString() : songs[i].id };
                if (i < 0) { songs.Add(s); Event()?.ids.Add(s.id); } else songs[i] = s;
                if (c.song != null && s.id != current.id && (playing || i >= 0)) return true;
                break;
            case "delete" when i >= 0: songs.RemoveAt(i); foreach (var evList in sets) evList.ids.Remove(c.id!); if (s.id == c.id) s = s with { id = "", name = "" }; break;
            case "import" or "review" when !playing && c.archive?.Valid() == true:
                songs = c.archive.songs; sets = c.archive.sets ?? []; active = c.archive.active;
                if (c.type == "review") return true;
                s = songs.Find(x => x.id == s.id) ?? (s with { id = "", name = "" });
                break;
            case "reorder" when i >= 0:
                int target = songs.FindIndex(x => x.id == c.target);
                if (target < 0) return false;
                var item = songs[i]; songs.RemoveAt(i); songs.Insert(target, item); break;
            case "move" when i >= 0 && n is -1 or 1 && i + n >= 0 && i + n < songs.Count:
                (songs[i], songs[i + n]) = (songs[i + n], songs[i]); break;
            default: return false;
        }
        if (!s.Valid()) return false;
        current = s; if (!playing) activeBeats = null; return true;
    }
}
partial class Settings
{
    public int version { get; set; } = 1;
    public string device { get; set; } = "";
    public int channel { get; set; }
    public string? remoteMode { get; set; }
    public string localName { get; set; } = "clicklive.local";
    public string Mode() => remoteMode ?? (cert == "" && key == "" ? "http" : "pem");
    public static bool ValidHost(string host) => System.Text.RegularExpressions.Regex.IsMatch(host,
        @"\A[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.local\z");
    public string? network { get; set; }
    public int port { get; set; } = 8080;
    public bool managed { get; set; }
    public Dictionary<string, Grant> roles { get; set; } = [];
    public string pin { get; set; } = "";
    public string cert { get; set; } = "";
    public string key { get; set; } = "";
    public Snapshot state { get; set; } = new();
    public static string FileName = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "ClickLive", "settings.json");
    public static Settings Load()
    {
        if (!File.Exists(FileName)) return new() { remoteMode = "auto" };
        var s = JsonSerializer.Deserialize<Settings>(File.ReadAllText(FileName))!;
        if (s.version != 1 || !s.state.Archive().Valid() || !s.state.current.Valid() || s.state.volume is < 0 or > 100 || s.state.songs.Any(x => !x.Valid())) throw new InvalidDataException();
        s.state.live = s.state.hostOnly = false;
        s.state.ready = s.state.playing = false; s.state.beat = 0; s.state.activeBeats = null; return s;
    }
    public bool SetLive(bool enabled, bool hostOnly = false)
    {
        if (state.live == enabled) return false;
        if (enabled)
        {
            try
            {
                Directory.CreateDirectory(Path.GetDirectoryName(FileName)!);
                state.Archive().Write(FileName + ".before-live.json");
            }
            catch { return false; }
        }
        state.live = enabled;
        state.hostOnly = enabled && (hostOnly || !managed);
        return true;
    }
    public void Save()
    {
        Directory.CreateDirectory(Path.GetDirectoryName(FileName)!);
        File.WriteAllText(FileName + ".tmp", JsonSerializer.Serialize(this));
        File.Move(FileName + ".tmp", FileName, true);
    }
}
