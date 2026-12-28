import { useState, useEffect, useRef } from "react";
import { createRoot } from "react-dom/client";
import "./style.css";
type Song = {
  name: string;
  id: string;
  bpm: number;
  meter: string;
  dotted: boolean;
  sound: number;
};
type State = {
  sets?: EventList[];
  active?: string;
  current: Song;
  songs: Song[];
  playing: boolean;
  ready: boolean;
  volume: number;
  beat: number;
  activeBeats?: number;
};
const es = {
  offline: "Sin conexión · Reconectando…",
  online: "Conectado",
  audio: "Elegí una salida en la computadora",
  songs: "Canciones",
  settings: "Configuración",
  free: "Sin canción",
  search: "Buscar canción",
  save: "Actualizar",
  add: "Guardar como nueva",
  remove: "Eliminar",
  volume: "Volumen",
  pulse: "Pulso",
  tap: "Tap tempo",
  start: "Iniciar",
  stop: "Detener",
};
const quick = ["4/4", "3/4", "6/8"],
  compound = ["6/8", "9/8", "12/8"];
let socket: WebSocket,
  taps: number[] = [];
function send(type: string, data: object = {}) {
  if (socket.readyState === 1)
    socket.send(JSON.stringify({ v: 1, type, ...data }));
}
function tap() {
  const now = performance.now();
  if (now - taps.at(-1)! > 3100) taps = [];
  taps = [...taps.slice(-5), now];
  if (taps.length > 1)
    send("bpm", {
      value: Math.min(
        300,
        Math.max(20, Math.round((60000 * (taps.length - 1)) / (now - taps[0]))),
      ),
    });
}
const sounds = ["Digital", "Woodblock", "Rimshot"];
type EventList = { id: string; name: string; ids: string[] };
function activeEvent(state: State) {
  return state.sets?.find((x) => x.id === state.active);
}
function queue(state: State) {
  const list = activeEvent(state);
  if (!list) return state.songs;
  const byId = new Map(state.songs.map((x) => [x.id, x]));
  return list.ids.map((id) => byId.get(id)).filter((v): v is Song => !!v);
}
function Events({ state }: { state: State }) {
  const [list, setList] = useState<EventList>(),
    [query, search] = useState("");
  const current = activeEvent(state);
  return (
    <>
      <section className="events">
        <select
          aria-label="Repertorio"
          value={state.active ?? ""}
          onChange={(e) => {
            send("chooseSet", { id: e.target.value });
            e.target.blur();
          }}
        >
          <option value="">Todas las canciones</option>
          {state.sets?.map((x) => (
            <option key={x.id} value={x.id}>
              {x.name}
            </option>
          ))}
        </select>
        {current && (
          <button
            aria-label="Editar repertorio"
            onClick={() => {
              setList(current);
              search("");
            }}
          >
            Editar
          </button>
        )}
        <button
          className="new"
          onClick={() => {
            setList({ id: "", name: "", ids: [] });
            search("");
          }}
        >
          + Repertorio
        </button>
      </section>
      {list && (
        <dialog
          className="setEditor"
          ref={(d) => {
            if (d && !d.open) d.showModal();
          }}
          onCancel={() => setList(undefined)}
        >
          <form
            onSubmit={(e) => {
              e.preventDefault();
              send("saveSet", list);
              setList(undefined);
            }}
          >
            <h3>{list.id ? "Editar repertorio" : "Nuevo repertorio"}</h3>
            <input
              placeholder="Nombre del evento"
              required
              value={list.name}
              onChange={(e) => setList({ ...list, name: e.target.value })}
            />
            <small>
              Elegí las canciones en orden. Quitarlas de este evento conserva
              los originales.
            </small>
            <input
              type="search"
              placeholder="Buscar en la biblioteca"
              value={query}
              onChange={(e) => search(e.target.value)}
            />
            <div className="choices">
              {state.songs.length === 0 && (
                <p>Primero guardá una canción con Nueva.</p>
              )}
              {state.songs
                .filter((x) =>
                  x.name.toLowerCase().includes(query.toLowerCase()),
                )
                .map((x) => {
                  const i = list.ids.indexOf(x.id);
                  return (
                    <button
                      type="button"
                      key={x.id}
                      aria-pressed={i >= 0}
                      onClick={() =>
                        setList({
                          ...list,
                          ids:
                            i >= 0
                              ? list.ids.filter((y) => y !== x.id)
                              : [...list.ids, x.id],
                        })
                      }
                    >
                      <b>{i < 0 ? "+" : i + 1}</b>
                      <span>{x.name}</span>
                      <small>
                        {x.bpm} · {x.meter}
                      </small>
                    </button>
                  );
                })}
            </div>
            <section>
              <button type="button" onClick={() => setList(undefined)}>
                Cancelar
              </button>
              <button
                className="start"
                disabled={
                  !list.name.trim() ||
                  new TextEncoder().encode(list.name).length > 160
                }
              >
                Guardar ({list.ids.length})
              </button>
            </section>
            {list.id && (
              <button
                className="remove"
                type="button"
                onClick={() => {
                  if (
                    confirm(
                      "¿Eliminar este repertorio? Se conservarán las canciones.",
                    )
                  ) {
                    send("deleteSet", { id: list.id });
                    setList(undefined);
                  }
                }}
              >
                Eliminar repertorio
              </button>
            )}
          </form>
        </dialog>
      )}
    </>
  );
}

function Navigation({ state }: { state: State }) {
  const songs = queue(state);
  const i = songs.findIndex((x) => x.id === state.current.id);
  return (
    <nav aria-label="Cambiar de canción">
      {[-1, 1].map((d) => {
        const song = songs[i + d];
        return (
          <button
            key={d}
            disabled={!song}
            onClick={() => send("select", { id: song.id })}
          >
            <small>{d < 0 ? "‹ Anterior" : "Siguiente ›"}</small>
            <b>{song?.name ?? "—"}</b>
          </button>
        );
      })}
    </nav>
  );
}
function Files({ state }: { state: State }) {
  const file = useRef<HTMLInputElement>(null);
  function download() {
    const a = document.createElement("a");
    a.href = URL.createObjectURL(
      new Blob(
        [
          JSON.stringify({
            version: 2,
            songs: state.songs,
            sets: state.sets,
            active: state.active,
          }),
        ],
        {
          type: "application/json",
        },
      ),
    );
    a.download = "ClickLive-" + new Date().toISOString().slice(0, 10) + ".json";
    a.click();
    setTimeout(() => URL.revokeObjectURL(a.href), 30000);
  }
  async function read(f: File) {
    try {
      if (f.size > 1048576) throw Error();
      const archive = JSON.parse(await f.text());
      if (
        ![1, 2].includes(archive.version) ||
        !Array.isArray(archive.songs) ||
        archive.songs.length > 500
      )
        throw Error();
      if (
        confirm(
          "¿Reemplazar la biblioteca y los repertorios por " +
            archive.songs.length +
            " canciones? Quedará una copia de la lista anterior en la computadora.",
        )
      )
        send("import", { archive });
    } catch {
      alert("Elegí un archivo JSON de canciones de ClickLive.");
    }
  }
  return (
    <div className="block files">
      <h3>Copias de seguridad</h3>
      <section>
        <button onClick={download}>Exportar</button>
        <button disabled={state.playing} onClick={() => file.current?.click()}>
          Importar
        </button>
      </section>
      <input
        hidden
        type="file"
        accept=".json,application/json"
        ref={file}
        onChange={(e) => {
          const f = e.target.files?.[0];
          e.target.value = "";
          if (f) void read(f);
        }}
      />
      <small>
        {state.playing
          ? "Detené el click para importar."
          : "La copia incluye canciones y repertorios."}
      </small>
    </div>
  );
}
function beginDrag(e: React.PointerEvent<HTMLButtonElement>, id: string) {
  if (!e.isPrimary || e.button !== 0) return;
  const handle = e.currentTarget;
  handle.setPointerCapture(e.pointerId);
  const row = handle.closest<HTMLElement>(".track")!;
  const pane = document.getElementById("songs")!;
  row.classList.add("dragging");
  let x = e.clientX,
    y = e.clientY,
    target: HTMLElement | null = null,
    frame = 0;
  function update() {
    if (!handle.isConnected) {
      finish();
      return;
    }
    const scroller =
      pane.scrollHeight > pane.clientHeight ? pane : document.scrollingElement!;
    const bounds =
      scroller === pane
        ? pane.getBoundingClientRect()
        : { top: 0, bottom: innerHeight };
    if (y < bounds.top + 50) scroller.scrollTop -= 9;
    if (y > bounds.bottom - 50) scroller.scrollTop += 9;
    const next =
      document.elementFromPoint(x, y)?.closest<HTMLElement>(".track") ?? null;
    if (target !== next) {
      target?.classList.remove("destination");
      target = next;
      if (target !== row) target?.classList.add("destination");
    }
    frame = requestAnimationFrame(update);
  }
  function finish() {
    cancelAnimationFrame(frame);
    row.classList.remove("dragging");
    target?.classList.remove("destination");
    handle.onpointermove =
      handle.onpointerup =
      handle.onlostpointercapture =
        null;
  }
  handle.onpointermove = (p) => {
    x = p.clientX;
    y = p.clientY;
  };
  handle.onpointerup = (p) => {
    const dest = document
      .elementFromPoint(p.clientX, p.clientY)
      ?.closest<HTMLElement>(".track")?.dataset.id;
    finish();
    if (dest && dest !== id) send("reorder", { id, target: dest });
  };
  handle.onlostpointercapture = finish;
  update();
}

function Library({ state, current }: { state: State; current: Song }) {
  const [query, search] = useState(""),
    [song, change] = useState<Song>();
  const songs = queue(state);
  useEffect(() => search(""), [state.active]);
  const visible = songs.filter((x) =>
    x.name.toLowerCase().includes(query.toLowerCase()),
  );
  const index = songs.findIndex((x) => x.id === song?.id);
  return (
    <div id="songs">
      <header>
        <h3>Canciones · {songs.length}</h3>
        <button
          className="new"
          onClick={() => change({ ...current, id: "", name: "" })}
        >
          ＋ Nueva
        </button>
      </header>
      <Events state={state} />
      {songs.length > 0 && (
        <input
          type="search"
          value={query}
          placeholder={es.search}
          onChange={(e) => search(e.target.value)}
        />
      )}
      {!visible.length && (
        <div className="empty">
          {query
            ? "Sin resultados"
            : "Usá Editar para elegir canciones del evento o Nueva para crear una."}
        </div>
      )}
      {visible.map((x) => (
        <div className="track" key={x.id} data-id={x.id}>
          <button
            className="grip"
            aria-label={"Mover " + x.name}
            onPointerDown={(e) => beginDrag(e, x.id)}
            onKeyDown={(e) => {
              if (["ArrowUp", "ArrowDown"].includes(e.key)) {
                e.preventDefault();
                send("move", { id: x.id, value: e.key === "ArrowUp" ? -1 : 1 });
              }
            }}
          >
            ⠿
          </button>
          <button
            className="song"
            aria-pressed={x.id === current.id}
            onClick={() => {
              send("select", { id: x.id });
              window.scrollTo(0, 0);
            }}
          >
            <div>
              {x.name}
              <small>
                {x.meter} · {x.dotted ? "Negra con puntillo · " : ""}
                {sounds[x.sound]}
              </small>
            </div>
            <b>{x.bpm}</b>
          </button>
          <button
            aria-label={"Editar " + x.name}
            onClick={() => change(x.id === current.id ? current : x)}
          >
            Editar
          </button>
        </div>
      ))}

      {song && (
        <dialog
          ref={(d) => {
            if (d && !d.open) d.showModal();
          }}
          onCancel={() => change(undefined)}
        >
          <form
            onSubmit={(e) => {
              e.preventDefault();
              send("save", { song, id: song.id, name: song.name });
              change(undefined);
              search("");
            }}
          >
            <h3>{song.id ? "Editar canción" : "Nueva canción"}</h3>
            <input
              required
              placeholder="Nombre de canción"
              value={song.name}
              onChange={(e) => change({ ...song, name: e.target.value })}
            />
            <section>
              <label>
                {song.dotted ? "BPM de corchea" : "BPM"}
                <input
                  type="number"
                  required
                  min={20}
                  max={300}
                  value={song.bpm || ""}
                  onChange={(e) => change({ ...song, bpm: +e.target.value })}
                />
              </label>
              <label>
                Compás
                <select
                  value={song.meter}
                  onChange={(e) =>
                    change({ ...song, meter: e.target.value, dotted: false })
                  }
                >
                  {[
                    "2/4",
                    "3/4",
                    "4/4",
                    "5/4",
                    "6/8",
                    "7/8",
                    "9/8",
                    "12/8",
                  ].map((m) => (
                    <option key={m}>{m}</option>
                  ))}
                </select>
              </label>
            </section>
            {compound.includes(song.meter) && (
              <label>
                Pulso
                <select
                  value={+song.dotted}
                  onChange={(e) =>
                    change({ ...song, dotted: !!+e.target.value })
                  }
                >
                  <option value="0">Corchea</option>
                  <option value="1">Negra con puntillo</option>
                </select>
              </label>
            )}
            <label>
              Sonido
              <select
                value={song.sound}
                onChange={(e) => change({ ...song, sound: +e.target.value })}
              >
                {sounds.map((x, i) => (
                  <option key={x} value={i}>
                    {x}
                  </option>
                ))}
              </select>
            </label>
            {song.id && (
              <section>
                {[-1, 1].map((value) => (
                  <button
                    key={value}
                    type="button"
                    disabled={!songs[index + value]}
                    onClick={() => send("move", { id: song.id, value })}
                  >
                    {value === 1 ? "↓" : "↑"}
                  </button>
                ))}
                <button
                  type="button"
                  className="remove"
                  onClick={() => {
                    if (
                      confirm(
                        "¿Eliminar " +
                          song.name +
                          " de la biblioteca y de todos los repertorios?",
                      )
                    ) {
                      send("delete", { id: song.id });
                      change(undefined);
                    }
                  }}
                >
                  Eliminar
                </button>
              </section>
            )}
            <section>
              <button type="button" onClick={() => change(undefined)}>
                Cancelar
              </button>
              <button
                className="start"
                disabled={
                  !song.name.trim() ||
                  new TextEncoder().encode(song.name).length > 160
                }
              >
                Guardar
              </button>
            </section>
          </form>
        </dialog>
      )}
    </div>
  );
}

function SettingsScreen({
  state,
  back,
  error,
}: {
  state: State;
  back: () => void;
  error: string;
}) {
  const s = state.current;
  const adjustable = compound.includes(s.meter);
  return (
    <main className="preferences">
      <header>
        <button className="back" onClick={back}>
          ‹ Volver
        </button>
        <small className="ok">● {es.online}</small>
      </header>
      <h1>{es.settings}</h1>
      {error && <p role="alert">{error}</p>}
      {state.playing && (
        <section className="running">
          <div>
            En reproducción
            <small>
              {s.bpm} BPM · {s.meter}
            </small>
          </div>
          <button onClick={() => send("stop")}>Detener</button>
        </section>
      )}
      <div className="block">
        <h3>Metrónomo</h3>
        <label>
          Sonido
          <select
            value={s.sound}
            onChange={(e) => send("sound", { value: +e.target.value })}
          >
            {sounds.map((name, i) => (
              <option value={i} key={name}>
                {name}
              </option>
            ))}
          </select>
        </label>
        <label>
          {es.pulse} · {s.meter}
          {adjustable ? (
            <select
              value={+s.dotted}
              onChange={(e) =>
                send("meter", { meter: s.meter, dotted: !!+e.target.value })
              }
            >
              <option value="0">Corchea</option>
              <option value="1">Negra con puntillo</option>
            </select>
          ) : (
            <b>{s.meter.endsWith("8") ? "Corchea" : "Negra"}</b>
          )}
        </label>
        <small>
          {adjustable
            ? "Una negra con puntillo equivale a tres corcheas."
            : "Podés elegir la figura en 6/8, 9/8 y 12/8."}
        </small>
        <label className="level">
          {es.volume}
          <output>{state.volume}%</output>
          <input
            type="range"
            aria-label={es.volume}
            min="0"
            max="100"
            value={state.volume}
            onChange={(e) => send("volume", { value: +e.target.value })}
          />
        </label>
      </div>
      <Files state={state} />
    </main>
  );
}

function App() {
  const [settings, configure] = useState(location.hash === "#configuracion");
  useEffect(() => {
    const sync = () => configure(location.hash === "#configuracion");
    window.addEventListener("popstate", sync);
    return () => window.removeEventListener("popstate", sync);
  }, []);
  function openSettings() {
    history.pushState({ fromControl: true }, "", "#configuracion");
    configure(true);
    window.scrollTo(0, 0);
  }
  function closeSettings() {
    if (history.state?.fromControl) history.back();
    else {
      history.replaceState(null, "", location.pathname);
      configure(false);
    }
  }

  const [stage, showStage] = useState(false);
  const [state, set] = useState<State>(),
    [auth, ask] = useState(false),
    [error, warn] = useState(""),
    [draft, edit] = useState<string>();
  useEffect(() => {
    function connect() {
      socket = new WebSocket(
        (location.protocol === "https:" ? "wss://" : "ws://") +
          location.host +
          "/ws",
      );
      let seen = Date.now();
      const heartbeat = window.setInterval(() => {
        if (Date.now() - seen > 12000) {
          socket.close();
          set(undefined);
        } else send("ping");
      }, 4000);
      socket.onopen = () => send("state");
      socket.onmessage = (e) => {
        seen = Date.now();
        const m = JSON.parse(e.data);
        if (m.v !== 1) return;
        if (m.type === "auth") ask(true);
        if (m.type === "state") {
          set(m);
          ask(false);
          warn("");
        }
        if (m.type === "beat")
          set((s) => s && { ...s, beat: m.beat, activeBeats: m.activeBeats });
        if (m.type === "error") warn(m.message);
      };
      socket.onclose = () => {
        clearInterval(heartbeat);

        set(undefined);
        ask(false);
        edit(undefined);
        taps = [];
        setTimeout(connect, 1500);
      };
    }
    connect();
    const wake = () => {
      if (!document.hidden)
        navigator.wakeLock?.request("screen").catch(() => {});
    };
    wake();
    document.addEventListener("visibilitychange", wake);
  }, []);
  useEffect(() => {
    if (
      settings ||
      !window.matchMedia("(hover: hover) and (pointer: fine)").matches
    )
      return;
    function shortcut(e: KeyboardEvent) {
      if (
        !state ||
        e.defaultPrevented ||
        e.isComposing ||
        e.metaKey ||
        e.ctrlKey ||
        e.altKey ||
        document.querySelector("dialog[open]") ||
        (e.target instanceof HTMLElement &&
          e.target.closest(
            "input,textarea,select,[contenteditable=true],.grip",
          ))
      )
        return;
      const key = e.key.toLowerCase();
      if (
        ![
          " ",
          "arrowup",
          "arrowdown",
          "arrowleft",
          "arrowright",
          "t",
          "e",
          "escape",
        ].includes(key)
      )
        return;
      e.preventDefault();
      if (e.repeat && !["arrowup", "arrowdown"].includes(key)) return;
      if (key === " ") send(state.playing ? "stop" : "start");
      if (key === "t") tap();
      if (key === "e" || key === "escape") {
        showStage(key === "e" && !stage);
        window.scrollTo(0, 0);
      }
      if (key === "arrowup" || key === "arrowdown")
        send("step", {
          value: (key === "arrowup" ? 1 : -1) * (e.shiftKey ? 5 : 1),
        });
      if (key === "arrowleft" || key === "arrowright") {
        const songs = queue(state);
        const next =
          songs[
            songs.findIndex((x) => x.id === state.current.id) +
              (key === "arrowleft" ? -1 : 1)
          ];
        if (next) send("select", { id: next.id });
      }
    }
    window.addEventListener("keydown", shortcut);
    return () => window.removeEventListener("keydown", shortcut);
  }, [state, stage, settings]);
  const s = state?.current;
  const meter = (meter: string, dotted = false) =>
    send("meter", { meter, dotted });
  return (
    <>
      {settings && state && (
        <SettingsScreen state={state} back={closeSettings} error={error} />
      )}
      <main hidden={settings && !!state} className={stage ? "stage" : ""}>
        <header>
          <img className="logo" src="/logo.svg" alt="ClickLive" />
          {state && (
            <button
              className="mode"
              aria-pressed={stage}
              onClick={() => {
                showStage(!stage);
                window.scrollTo(0, 0);
              }}
            >
              {stage ? "Salir" : "Escenario"}
            </button>
          )}
          <small className={state ? "ok" : ""}>
            ● {state ? es.online : auth ? "PIN" : es.offline}
          </small>
          {state && !stage && (
            <button
              className="gear"
              aria-label={es.settings}
              onClick={openSettings}
            >
              <svg
                width="23"
                height="23"
                viewBox="0 0 24 24"
                fill="none"
                stroke="currentColor"
                strokeWidth="1.8"
                strokeLinejoin="round"
                aria-hidden="true"
              >
                <path d="M10 2h4l.7 2.6 2.1 1.2 2.6-.7 2 3.5-1.9 2v2.8l1.9 2-2 3.5-2.6-.7-2.1 1.2L14 22h-4l-.7-2.6-2.1-1.2-2.6.7-2-3.5 1.9-2v-2.8l-1.9-2 2-3.5 2.6.7 2.1-1.2z" />
                <circle cx="12" cy="12" r="3.4" />
              </svg>
            </button>
          )}
        </header>
        {error && <p role="alert">{error}</p>}
        {auth && (
          <form
            onSubmit={(e) => {
              e.preventDefault();
              send("auth", { pin: new FormData(e.currentTarget).get("pin") });
              e.currentTarget.reset();
            }}
          >
            <input
              type="password"
              name="pin"
              placeholder="PIN"
              inputMode="numeric"
            />
            <button>Conectar</button>
          </form>
        )}
        {state && s && (
          <>
            {activeEvent(state) && (
              <div className="eventName">{activeEvent(state)?.name}</div>
            )}
            <h2>
              {stage ? (
                s.name || es.free
              ) : (
                <a href="#songs">{s.name || es.free} ⌄</a>
              )}
            </h2>
            <input
              className="tempo"
              readOnly={stage}
              aria-label="BPM"
              inputMode="numeric"
              value={draft ?? s.bpm}
              onChange={(e) => edit(e.target.value)}
              onFocus={(e) => e.target.select()}
              onKeyDown={(e) => {
                if (e.key === "Enter") e.currentTarget.blur();
              }}
              onBlur={() => {
                if (draft !== undefined) send("bpm", { value: Number(draft) });
                edit(undefined);
              }}
            />
            <div className="unit">
              {s.dotted
                ? `Corchea = ${s.bpm} BPM · Negra con puntillo = ${+(s.bpm / 3).toFixed(1)}`
                : s.meter.endsWith("8")
                  ? "BPM · Corchea"
                  : "BPM · Negra"}
            </div>
            <section>
              {[-5, -1, 1, 5].map((value) => (
                <button key={value} onClick={() => send("step", { value })}>
                  {value > 0 ? "+" : ""}
                  {value}
                </button>
              ))}
            </section>
            {stage ? (
              <div className="signature">
                {s.meter} · {state.playing ? "En reproducción" : "En pausa"}
              </div>
            ) : (
              <section>
                {quick.map((m) => (
                  <button
                    key={m}
                    aria-pressed={m === s.meter}
                    onClick={() => meter(m)}
                  >
                    {m}
                  </button>
                ))}
                <select
                  aria-label="Compás"
                  value={quick.includes(s.meter) ? "" : s.meter}
                  onChange={(e) => meter(e.target.value)}
                >
                  <option disabled value="">
                    Más
                  </option>
                  {["2/4", "5/4", "7/8", "9/8", "12/8"].map((m) => (
                    <option key={m}>{m}</option>
                  ))}
                </select>
              </section>
            )}
            {state.activeBeats &&
              state.activeBeats !== parseInt(s.meter) / (s.dotted ? 3 : 1) && (
                <div className="unit">Próximo compás · {s.meter}</div>
              )}
            <div className="beats">
              {Array.from(
                {
                  length:
                    state.activeBeats ?? parseInt(s.meter) / (s.dotted ? 3 : 1),
                },
                (_, i) => (
                  <i
                    key={i}
                    className={
                      state.playing && state.beat === i + 1 ? "on" : ""
                    }
                  />
                ),
              )}
            </div>
            {!state.ready && <p>{es.audio}</p>}
            <section className="transport">
              <button onClick={tap}>{es.tap}</button>
              <button
                disabled={!state.ready}
                className={state.playing ? "stop" : "start"}
                onClick={() => send(state.playing ? "stop" : "start")}
              >
                {state.playing ? es.stop : es.start}
              </button>
            </section>
            <Navigation state={state} />
            {!stage && <Library state={state} current={s} />}
          </>
        )}
      </main>
    </>
  );
}
createRoot(document.getElementById("root")!).render(<App />);
if (isSecureContext && "serviceWorker" in navigator)
  navigator.serviceWorker.register("/sw.js");
