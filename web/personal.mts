// Personal library reducer. Only a native host can start or render the click.
export type Song = {
  id: string;
  name: string;
  bpm: number;
  meter: string;
  sound: number;
  dotted: boolean;
};
export type EventList = { id: string; name: string; ids: string[] };
export type Library = {
  version: 2;
  songs: Song[];
  sets: EventList[];
  active?: string;
  current: Song;
  volume: number;
};
export const initial = (): Library => ({
  version: 2,
  songs: [],
  sets: [],
  current: {
    id: "",
    name: "",
    meter: "4/4",
    dotted: false,
    bpm: 120,
    sound: 0,
  },
  volume: 50,
});
const uuid = /^[a-f0-9]{8}-(?:[a-f0-9]{4}-){3}[a-f0-9]{12}$/i;
const meters = ["2/4", "3/4", "4/4", "5/4", "6/8", "7/8", "9/8", "12/8"];
function check(ok: unknown): asserts ok {
  if (!ok) throw Error("Revisá los datos de la canción o el repertorio.");
}
function name(value: string) {
  check(
    typeof value === "string" &&
      value.trim() &&
      new TextEncoder().encode(value).length <= 160,
  );
  return value.trim();
}
function song(s: Song): Song {
  check(
    s &&
      typeof s.id === "string" &&
      (!s.id || uuid.test(s.id)) &&
      Number.isInteger(s.bpm) &&
      s.bpm >= 20 &&
      s.bpm <= 300 &&
      meters.includes(s.meter) &&
      [0, 1, 2].includes(s.sound) &&
      typeof s.dotted === "boolean" &&
      (!s.dotted || ["6/8", "9/8", "12/8"].includes(s.meter)),
  );
  return {
    id: s.id,
    name: s.id ? name(s.name) : "",
    meter: s.meter,
    dotted: s.dotted,
    bpm: s.bpm,
    sound: s.sound,
  };
}
export function archive(raw: any) {
  check(
    raw &&
      (raw.version === 2 ||
        (raw.version === 1 && raw.sets == null && raw.active == null)) &&
      Array.isArray(raw.songs) &&
      raw.songs.length <= 500,
  );
  const songs: Song[] = raw.songs.map(song);
  const ids = new Set(songs.map((s) => s.id));
  check(!ids.has("") && ids.size === songs.length);
  const lists = raw.sets ?? [];
  check(Array.isArray(lists) && lists.length <= 32);
  const sets: EventList[] = lists.map((l: EventList) => {
    check(
      l &&
        typeof l.id === "string" &&
        uuid.test(l.id) &&
        Array.isArray(l.ids) &&
        l.ids.every((id) => ids.has(id)) &&
        new Set(l.ids).size === l.ids.length,
    );
    return { id: l.id, name: name(l.name), ids: [...l.ids] };
  });
  const active: string | undefined = raw.active ?? undefined;
  check(
    new Set(sets.map((s) => s.id)).size === sets.length &&
      (active === undefined || sets.some((s) => s.id === active)),
  );
  return { version: 2 as const, songs, sets, active };
}
export function loadLibrary(raw: Library): Library {
  const saved = archive(raw),
    current = song(raw.current);
  check(
    (!current.id || saved.songs.some((s) => s.id === current.id)) &&
      Number.isInteger(raw.volume) &&
      raw.volume >= 0 &&
      raw.volume <= 100,
  );
  return { ...saved, current, volume: raw.volume };
}
function newID() {
  const bytes = crypto.getRandomValues(new Uint8Array(16));
  bytes[6] = (bytes[6] & 15) | 64;
  bytes[8] = (bytes[8] & 63) | 128;
  return Array.from(
    bytes,
    (n, i) =>
      ([4, 6, 8, 10].includes(i) ? "-" : "") + n.toString(16).padStart(2, "0"),
  ).join("");
}
export function apply(
  l: Library,
  type: string,
  c: any,
  playing = false,
): Library {
  const next = { ...l },
    s = l.current,
    i = l.songs.findIndex((x) => x.id === c.id);
  const j = l.sets.findIndex((x) => x.id === c.id),
    event = l.sets.find((x) => x.id === l.active);
  switch (type) {
    case "bpm":
      next.current = song({ ...s, bpm: c.value });
      break;
    case "step":
      check([-5, -1, 1, 5].includes(c.value));
      next.current = {
        ...s,
        bpm: Math.min(300, Math.max(20, s.bpm + c.value)),
      };
      break;
    case "sound":
      next.current = song({ ...s, sound: c.value });
      break;
    case "meter":
      next.current = song({ ...s, meter: c.meter, dotted: c.dotted });
      break;
    case "volume":
      check(Number.isInteger(c.value) && c.value >= 0 && c.value <= 100);
      next.volume = c.value;
      break;
    case "select":
      check(i >= 0);
      next.current = l.songs[i];
      break;
    case "chooseSet":
      check(c.id === "" || j >= 0);
      next.active = c.id || undefined;
      break;
    case "save": {
      check((i >= 0 || c.id === "") && c.song?.id === c.id);
      const item = song({ ...c.song, id: c.id || newID(), name: c.name });
      if (i < 0) {
        check(l.songs.length < 500);
        next.songs = [...l.songs, item];
        if (event)
          next.sets = l.sets.map((x) =>
            x === event ? { ...x, ids: [...x.ids, item.id] } : x,
          );
      } else next.songs = l.songs.map((x, k) => (k === i ? item : x));
      if (item.id === s.id || (i < 0 && !playing)) next.current = item;
      break;
    }
    case "delete":
      check(i >= 0);
      next.songs = l.songs.filter((x) => x.id !== c.id);
      next.sets = l.sets.map((x) => ({
        ...x,
        ids: x.ids.filter((id) => id !== c.id),
      }));
      if (s.id === c.id) next.current = { ...s, id: "", name: "" };
      break;
    case "saveSet": {
      check(j >= 0 || c.id === "");
      const item = { id: c.id || newID(), name: c.name, ids: c.ids };
      next.active = item.id;
      next.sets =
        j < 0 ? [...l.sets, item] : l.sets.map((x, k) => (k === j ? item : x));
      return loadLibrary(next);
    }
    case "deleteSet":
      check(j >= 0);
      next.sets = l.sets.filter((x) => x.id !== c.id);
      if (l.active === c.id) next.active = undefined;
      break;
    case "move":
    case "reorder": {
      const ids = event ? [...event.ids] : l.songs.map((x) => x.id);
      const from = ids.indexOf(c.id),
        to = type === "move" ? from + c.value : ids.indexOf(c.target);
      check(
        from >= 0 &&
          to >= 0 &&
          to < ids.length &&
          (type !== "move" || Math.abs(c.value) === 1),
      );
      ids.splice(from, 1);
      ids.splice(to, 0, c.id);
      if (event)
        next.sets = l.sets.map((x) => (x === event ? { ...event, ids } : x));
      else {
        const map = new Map(l.songs.map((x) => [x.id, x]));
        next.songs = ids.map((id) => map.get(id)!);
      }
      break;
    }
    case "import": {
      check(!playing);
      const data = archive(c.archive);
      return {
        ...l,
        ...data,
        current: data.songs.find((x) => x.id === s.id) ?? {
          ...s,
          id: "",
          name: "",
        },
      };
    }
    default:
      throw Error("Comando desconocido.");
  }
  return next;
}

// Downloads only append. A changed song gets a new identity so existing
// personal setlists keep their original tempo and references.
export function downloadPlan(
  local: Library,
  selection: Pick<Library, "songs" | "sets">,
) {
  const input = archive({ ...selection, version: 2 });
  const songs = [...local.songs],
    sets = [...local.sets];
  const references = new Map<string, string>();
  let copies = 0;
  function copyName(original: string) {
    const chars = Array.from(original);
    const suffix = " (copia)";
    const encoder = new TextEncoder();
    while (encoder.encode(chars.join("") + suffix).length > 160) chars.pop();
    return chars.join("").trimEnd() + suffix;
  }
  function append<T extends Song | EventList>(
    items: T[],
    incoming: T,
    reserved: Set<string>,
    same: (a: T, b: T) => boolean,
  ) {
    const existing = items.find((x) => x.id === incoming.id);
    if (!existing) {
      items.push(incoming);
      return incoming.id;
    }
    if (existing.name === incoming.name && same(existing, incoming))
      return existing.id;
    const label = copyName(incoming.name);
    const prior = items.find(
      (x) => !reserved.has(x.id) && x.name === label && same(x, incoming),
    );
    if (prior) return prior.id;
    copies++;
    const id = newID();
    items.push({ ...incoming, id, name: label });
    return id;
  }
  const reservedSongs = new Set(input.songs.map((x) => x.id));
  for (const s of input.songs) {
    const id = append(
      songs,
      s,
      reservedSongs,
      (a, b) =>
        a.bpm === b.bpm &&
        a.meter === b.meter &&
        a.dotted === b.dotted &&
        a.sound === b.sound,
    );
    references.set(s.id, id);
    reservedSongs.add(id);
  }
  const reservedSets = new Set(input.sets.map((x) => x.id));
  for (const list of input.sets) {
    const next = { ...list, ids: list.ids.map((id) => references.get(id)!) };
    const id = append(
      sets,
      next,
      reservedSets,
      (a, b) =>
        a.ids.length === b.ids.length && a.ids.every((x, i) => x === b.ids[i]),
    );
    reservedSets.add(id);
  }
  if (songs.length > 500 || sets.length > 32)
    throw Error(
      "No hay espacio en Personal. El límite es de 500 canciones y 32 repertorios.",
    );
  return {
    library: loadLibrary({ ...local, songs, sets }),
    copies,
    songCount: songs.length - local.songs.length,
    setCount: sets.length - local.sets.length,
  };
}
