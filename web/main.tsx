import { useState, useEffect, useRef } from "react";
import { createRoot } from "react-dom/client";
import "./style.css";
import {
  Offline,
  installed,
  OfflineError,
  prepareOffline,
  preferRemote,
  rememberMode,
} from "./Offline";
import { Connection, Share, Invite, Inbox, type Proposal } from "./Sharing";
import {
  personal as mobile,
  MobileSocket,
  mobileSend,
  readPersonal,
  openPersonal,
} from "./mobile";
import type { Song, EventList } from "./personal.mjs";
const webApp = !mobile && isSecureContext && "serviceWorker" in navigator;
const query = new URLSearchParams(location.search);
const offlineWeb =
  webApp &&
  (query.has("personal") ||
    (!query.has("control") &&
      (!navigator.onLine ||
        ((installed || query.has("app")) && !preferRemote()))));
let address = "",
  personal = mobile || offlineWeb,
  notice = "";
const roles = {
  pending: "Pendiente",
  viewer: "Espectador",
  musician: "Músico",
  director: "Director",
  admin: "Administrador",
  blocked: "Bloqueado",
};
type Access = {
  id: string;
  role: keyof typeof roles;
  online?: boolean;
  mobile?: boolean;
  edit: boolean;
  order: boolean;
  canLive?: boolean;
};
type HistoryRow = {
  id: string;
  time: number;
  author: string;
  title: string;
  trash: boolean;
  done: boolean;
};
type State = {
  proposals: Proposal[];
  receipt: string;
  history?: HistoryRow[];
  access?: Access;
  devices?: Access[];

  readOnly?: boolean;
  live?: boolean;
  hostOnly?: boolean;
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
  offline: personal ? "Personal" : "Sin conexión · Reconectando…",
  online: personal ? "Personal" : "Conectado",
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
let socket: WebSocket | MobileSocket,
  taps: number[] = [];
function browserToken() {
  if (!address && location.protocol !== "https:") return;
  const key = "clicklive.device.v1" + address;
  const fresh = Array.from(crypto.getRandomValues(new Uint8Array(32)), (b) =>
    b.toString(16).padStart(2, "0"),
  ).join("");
  try {
    const saved = localStorage.getItem(key);
    if (saved && /^[a-f0-9]{64}$/.test(saved)) return saved;
    localStorage.setItem(key, fresh);
  } catch {
    /* La credencial dura hasta cerrar esta página. */
  }
  return fresh;
}
let token = browserToken();
function send(type: string, data: object = {}) {
  if (personal) return mobileSend(type, data);
  if (socket.readyState === 1)
    socket.send(
      JSON.stringify({
        v: 1,
        type,
        mobile:
          (address || (webApp && installed)) &&
          (type === "state" || type === "auth")
            ? true
            : undefined,
        token: type === "state" || type === "auth" ? token : undefined,
        ...data,
      }),
    );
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
        {!state.live &&
          state.access?.edit !== false &&
          state.access?.order !== false && (
            <>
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
            </>
          )}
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
                      aria-label={(i < 0 ? "Incluir " : "Quitar ") + x.name}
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
                  state.live ||
                  !list.name.trim() ||
                  new TextEncoder().encode(list.name).length > 160
                }
              >
                Guardar ({list.ids.length})
              </button>
            </section>
            {!state.live && list.id && state.access?.role !== "director" && (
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
    if (personal && mobile) return mobileSend("export");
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
            (offlineWeb
              ? " canciones en Personal?"
              : " canciones? Quedará una copia de la lista anterior en la computadora."),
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
        <button
          hidden={!!state.access && state.access.role !== "admin"}
          disabled={state.live || state.playing}
          onClick={() =>
            personal && mobile ? mobileSend("pick") : file.current?.click()
          }
        >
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
        {state.live
          ? "Biblioteca protegida en vivo."
          : state.playing && (!state.access || state.access.role === "admin")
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
          hidden={state.live || state.access?.edit === false}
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
            : state.live
              ? "Biblioteca protegida en vivo."
              : "Usá Editar para elegir canciones del evento o Nueva para crear una."}
        </div>
      )}
      {visible.map((x) => (
        <div
          className="track"
          data-fixed={state.live || state.access?.order === false}
          key={x.id}
          data-id={x.id}
        >
          <button
            hidden={state.live || state.access?.order === false}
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
            hidden={state.live || state.access?.edit === false}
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
            {!state.live && song.id && state.access?.order !== false && (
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
                  hidden={state.access?.role === "director"}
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
                  state.live ||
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

function LibraryHistory({ state }: { state: State }) {
  const [open, expand] = useState(false),
    [trash, showTrash] = useState(false),
    [query, search] = useState("");
  useEffect(() => {
    if (open) send("history");
  }, [open, state.songs]);
  const rows = state.history?.filter(
    (row) =>
      (!trash || (row.trash && !row.done)) &&
      row.title.toLocaleLowerCase().includes(query.toLocaleLowerCase()),
  );
  return (
    <details
      className="block history"
      onToggle={(e) => expand(e.currentTarget.open)}
    >
      <summary>Historial y papelera</summary>
      {open && (
        <>
          <section>
            <button aria-pressed={!trash} onClick={() => showTrash(false)}>
              Historial
            </button>
            <button aria-pressed={trash} onClick={() => showTrash(true)}>
              Papelera
            </button>
          </section>
          <input
            type="search"
            placeholder="Buscar canción o repertorio"
            value={query}
            onChange={(e) => search(e.target.value)}
          />
          <small>
            {state.live
              ? "Biblioteca protegida en vivo."
              : state.playing
                ? "Detené el click para restaurar."
                : "Últimos 50 cambios de la biblioteca."}
          </small>
          {!rows
            ? "Cargando…"
            : !rows.length
              ? query
                ? "Sin resultados"
                : trash
                  ? "Papelera vacía"
                  : "Todavía no hay cambios"
              : rows.map((row) => (
                  <article key={row.id}>
                    {row.title}
                    <small>
                      {new Date(row.time * 1000).toLocaleString("es", {
                        dateStyle: "short",
                        timeStyle: "short",
                      })}{" "}
                      · {row.author}
                    </small>
                    {!row.done && (
                      <button
                        disabled={state.live || state.playing}
                        onClick={() => {
                          if (
                            confirm(
                              (row.trash
                                ? "¿Restaurar este elemento?"
                                : "¿Deshacer este cambio?") +
                                "\n" +
                                row.title,
                            )
                          )
                            send("undo", { id: row.id });
                        }}
                      >
                        {row.trash ? "Restaurar" : "Deshacer"}
                      </button>
                    )}
                  </article>
                ))}
        </>
      )}
    </details>
  );
}
function SettingsScreen({
  invitations,
  dismissInvite,
  sent,
  state,
  back,
  error,
}: {
  state: State;
  back: () => void;
  error: string;
  invitations: string[];
  dismissInvite: (id: string) => void;
  sent: number;
}) {
  const [savedInvite, showSaved] = useState("");
  const [, refreshPersonal] = useState(0);
  const s = state.current;
  const adjustable = compound.includes(s.meter);
  return (
    <main className="preferences">
      <header>
        <button className="back" onClick={back}>
          ‹ Volver
        </button>
        <small className="ok">● {state.live ? "En vivo" : es.online}</small>
      </header>
      <h1>{es.settings}</h1>
      {notice && <p role="alert">{notice}</p>}
      {personal && mobile && <Connection connect={switchMode} />}
      {webApp && <Offline personal={offlineWeb} playing={state.playing} />}
      {address && (
        <div className="block">
          <small>{address}</small>
          <button onClick={() => switchMode("")}>Volver a Personal</button>
          {!state.access && (
            <p>
              Activá los permisos por dispositivo en la computadora para enviar
              propuestas.
            </p>
          )}
        </div>
      )}
      {(address || webApp) && state.access && !state.live && (
        <>
          {savedInvite && <p role="status">{savedInvite}</p>}
          {state.sets
            ?.filter((l) => invitations.includes(l.id))
            .map((l) => (
              <Share
                key={l.id}
                source={{ songs: state.songs, sets: [l] }}
                invitation={l}
                dismiss={() => dismissInvite(l.id)}
                onSaved={() => {
                  dismissInvite(l.id);
                  showSaved("Guardado en Personal · " + l.name);
                }}
              />
            ))}
        </>
      )}
      {state.access?.role === "admin" && !state.live && !state.readOnly && (
        <Invite
          lists={state.sets ?? []}
          sent={sent}
          send={send}
          targets={(state.devices ?? [])
            .filter(
              (d) =>
                d.mobile &&
                d.online &&
                d.id !== state.access?.id &&
                ["musician", "director", "admin"].includes(d.role),
            )
            .map((d) => d.id)}
        />
      )}
      {(address || webApp) && state.access && !state.live && (
        <Share send={send} status={state.receipt} />
      )}
      {(address || webApp) && state.access && !state.live && (
        <Share
          onSaved={() => refreshPersonal((n) => n + 1)}
          source={{ songs: state.songs, sets: state.sets ?? [] }}
        />
      )}
      {state.access?.role === "admin" && !state.readOnly && !state.live && (
        <Inbox
          items={state.proposals}
          playing={state.playing}
          own={state.access.id.slice(0, 10)}
          send={send}
        />
      )}
      {personal && mobile && (
        <div className="block">
          <h3>Biblioteca personal</h3>
          <small>
            Las canciones y los repertorios se guardan en este dispositivo.
            Mantené la app abierta para escuchar el click.
          </small>
          <button disabled={state.playing} onClick={() => mobileSend("output")}>
            Elegir salida de audio
          </button>
        </div>
      )}
      {error && <p role="alert">{error}</p>}
      {!state.readOnly &&
        (state.access?.role === "admin" ||
          (state.access?.role === "director" && state.access.canLive)) && (
          <div className="block">
            <button
              aria-pressed={!!state.live}
              onClick={() => {
                if (
                  confirm(
                    state.live
                      ? "¿Salir del modo En vivo y volver a permitir cambios?"
                      : "¿Activar el modo En vivo? Se guardará una copia y se bloquearán las ediciones. Administradores y directores podrán controlar el click.",
                  )
                )
                  send("live", { value: state.live ? 0 : 1 });
              }}
            >
              {state.live ? "Salir del modo En vivo" : "Activar modo En vivo"}
            </button>
          </div>
        )}
      {state.access && (
        <div className="block">
          <h3>
            {roles[state.access.role]} · {state.access.id.slice(0, 10)}
          </h3>
          {state.access.role === "admin" && (
            <details>
              <summary>
                Dispositivos y permisos (
                {state.devices?.filter((d) => d.role === "pending").length ?? 0}{" "}
                pendientes)
              </summary>
              <p>
                Verificá el código antes de dar acceso. Los cambios son
                inmediatos.
              </p>
              {state.devices
                ?.filter((d) => d.id !== state.access?.id)
                .map((d) => (
                  <div key={d.id}>
                    <label>
                      {d.online ? "●" : "○"} {d.id.slice(0, 10)}
                      <select
                        value={d.role}
                        onChange={(e) => {
                          const role = e.target.value;
                          if (
                            role === "admin" &&
                            !confirm("¿Dar control total a este dispositivo?")
                          )
                            return;
                          send("assign", { id: d.id, role });
                        }}
                      >
                        {Object.entries(roles).map(([key, name]) => (
                          <option key={key} value={key}>
                            {name}
                          </option>
                        ))}
                      </select>
                    </label>
                    {d.role === "director" && (
                      <section className="rights">
                        {(["edit", "order", "canLive"] as const).map((key) => (
                          <label key={key}>
                            <input
                              type="checkbox"
                              checked={d[key]}
                              onChange={(e) =>
                                send("assign", {
                                  id: d.id,
                                  role: d.role,
                                  edit: d.edit,
                                  order: d.order,
                                  canLive: d.canLive,
                                  [key]: e.target.checked,
                                })
                              }
                            />
                            {key === "edit"
                              ? "Editar"
                              : key === "order"
                                ? "Ordenar"
                                : "En vivo"}
                          </label>
                        ))}
                      </section>
                    )}
                  </div>
                ))}
            </details>
          )}
        </div>
      )}
      {!state.readOnly && (
        <>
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
        </>
      )}
      {state.access?.role === "admin" && !state.readOnly && (
        <LibraryHistory state={state} />
      )}
      {!address && <Files state={state} />}
    </main>
  );
}

function App() {
  const [invitations, offer] = useState<string[]>([]);
  const [sent, acknowledge] = useState(0);
  const dismissInvite = (id: string) =>
    offer((prev) => prev.filter((x) => x !== id));
  const [proposals, listProposals] = useState<Proposal[]>([]),
    [receipt, report] = useState("");
  const [locked, setLocked] = useState(false);
  const [entries, showEntries] = useState<HistoryRow[]>();
  const [access, identify] = useState<Access>();
  const [devices, listDevices] = useState<Access[]>([]);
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
  const [snapshot, set] = useState<Omit<State, "proposals" | "receipt">>(),
    [auth, ask] = useState(false),
    [error, warn] = useState(""),
    [draft, edit] = useState<string>();
  const state = snapshot && {
    ...snapshot,
    proposals,
    receipt,
    history: entries,
    access,
    devices,
    readOnly:
      snapshot.readOnly ||
      (snapshot.live && (snapshot.hostOnly || !access)) ||
      access?.role === "viewer" ||
      access?.role === "musician",
  };
  const canConfigure =
    state &&
    (!state.readOnly || (!snapshot?.readOnly && access?.role === "musician"));
  useEffect(() => {
    if (personal) return openPersonal(set, warn);
    if (webApp) {
      try {
        readPersonal();
      } catch {
        warn("No se pudo abrir la biblioteca personal.");
      }
    }
    let heartbeat: number,
      retry: number,
      seen = Date.now();
    let connected = false;
    function connect() {
      socket = address
        ? new MobileSocket(address)
        : new WebSocket(
            (location.protocol === "https:" ? "wss://" : "ws://") +
              location.host +
              "/ws",
          );
      seen = Date.now();
      let waiting = false;
      heartbeat = window.setInterval(() => {
        if (Date.now() - seen > 12000) {
          socket.close();
          set(undefined);
        } else send(waiting ? "state" : "ping");
      }, 4000);
      socket.onopen = () => send("state");
      socket.onmessage = (e: { data: string }) => {
        seen = Date.now();
        const m = JSON.parse(e.data);
        if (m.v !== 1) return;
        if (m.type === "liveLocked") {
          waiting = true;
          setLocked(true);
          ask(false);
          warn("");
          return;
        }
        if (waiting && ["state", "auth", "access"].includes(m.type)) {
          waiting = false;
          setLocked(false);
        }
        if (m.type === "invited") {
          warn("");
          acknowledge((n) => n + 1);
        }
        if (
          (address || webApp) &&
          m.type === "invitation" &&
          typeof m.id === "string"
        ) {
          offer((prev) =>
            prev.includes(m.id) ? prev : [...prev, m.id].slice(-32),
          );
        }
        if (m.type === "inbox") listProposals(m.proposals);
        if (m.type === "proposalResult") {
          warn("");
          report(m.status);
        }
        if (m.type === "access") {
          offer([]);
          listProposals([]);
          report("");
          showEntries(undefined);
          identify(m);
          listDevices([]);
          set(undefined);
          ask(false);
          warn("");
          edit(undefined);
          taps = [];
        }
        if (m.type === "history") showEntries(m.entries);
        if (m.type === "devices") listDevices(m.devices);
        if (m.type === "auth") ask(true);
        if (m.type === "state") {
          if (
            webApp &&
            !connected &&
            (installed || query.has("control") || query.has("app"))
          )
            rememberMode("control");
          connected = true;
          if (address || webApp)
            offer((prev) =>
              prev.filter((id) => m.sets?.some((s: EventList) => s.id === id)),
            );
          if (m.live && m.hostOnly) {
            edit(undefined);
            taps = [];
          }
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
        setLocked(false);
        identify(undefined);
        showEntries(undefined);
        listDevices([]);

        set(undefined);
        ask(false);
        edit(undefined);
        taps = [];
        listProposals([]);
        if (mobile)
          switchMode(
            "",
            "Se cerró la conexión. Revisá la red, la dirección HTTPS y la confianza del certificado.",
          );
        else if (webApp && !navigator.onLine && !query.has("control"))
          location.replace("/?personal");
        else {
          if (
            webApp &&
            !connected &&
            (installed || query.has("app")) &&
            !query.has("control")
          ) {
            location.replace("/?personal");
            return;
          }
          warn(
            navigator.onLine
              ? "No se pudo conectar a " +
                  location.host +
                  ". Revisá la red y el certificado."
              : "Sin red. Podés usar Personal.",
          );
          retry = window.setTimeout(connect, 1500);
        }
      };
    }
    connect();
    const wake = () => {
      if (document.hidden) return;
      navigator.wakeLock?.request("screen").catch(() => {});
      if (mobile) return;
      if (socket.readyState === 3) {
        window.clearTimeout(retry);
        connect();
      } else if (Date.now() - seen > 12000) socket.close();
    };
    window.addEventListener("online", wake);
    window.addEventListener("pageshow", wake);
    wake();
    document.addEventListener("visibilitychange", wake);
    return () => {
      document.removeEventListener("visibilitychange", wake);
      window.removeEventListener("online", wake);
      window.removeEventListener("pageshow", wake);
      window.clearTimeout(retry);
      clearInterval(heartbeat);
      socket.onclose = () => {};
      socket.close();
    };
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
      if (state.readOnly && key !== "e" && key !== "escape") return;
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
      {settings && state && canConfigure && (
        <SettingsScreen
          invitations={invitations}
          dismissInvite={dismissInvite}
          sent={sent}
          state={state}
          back={closeSettings}
          error={error}
        />
      )}
      <main
        hidden={settings && !!canConfigure}
        className={stage ? "stage" : ""}
      >
        <header>
          <img
            className="logo"
            src={mobile ? "./logo.svg" : "/logo.svg"}
            alt="ClickLive"
          />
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
            ●{" "}
            {locked
              ? "En vivo"
              : state?.live
                ? state.readOnly
                  ? "En vivo · Solo lectura"
                  : "En vivo"
                : state
                  ? state.readOnly
                    ? "Solo lectura"
                    : es.online
                  : access
                    ? roles[access.role]
                    : auth
                      ? "PIN"
                      : es.offline}
          </small>
          {canConfigure && !stage && (
            <button
              className="gear"
              aria-label={es.settings}
              onClick={openSettings}
            >
              {((!state?.live && invitations.length > 0) ||
                proposals.length > 0 ||
                devices.some((d) => d.role === "pending")) && (
                <sup>
                  {(state?.live ? 0 : invitations.length) +
                    proposals.length +
                    devices.filter((d) => d.role === "pending").length}
                </sup>
              )}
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
        {webApp && !personal && !canConfigure && !stage && (
          <button
            onClick={() => {
              rememberMode("personal");
              location.assign("/?personal");
            }}
          >
            Abrir Personal
          </button>
        )}
        {webApp&&!personal&&!state&&!access&&!auth&&!stage&&error&&<button onClick={()=>location.assign("/actualizar.html")}>Actualizar ClickLive</button>}
        {address && !stage && (
          <button onClick={() => switchMode("")}>Volver a Personal</button>
        )}
        {error && <p role="alert">{error}</p>}
        {locked && (
          <p role="status">
            Sesión en vivo. El control se conectará al finalizar.
          </p>
        )}
        {!state && access && (
          <div className="block">
            <h2>
              {access.role === "blocked"
                ? "Acceso bloqueado"
                : "Esperando autorización"}
            </h2>
            <p>
              Código del dispositivo · <strong>{access.id.slice(0, 10)}</strong>
            </p>
          </div>
        )}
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
              readOnly={stage || state.readOnly}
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
            {!state.readOnly && (
              <section>
                {[-5, -1, 1, 5].map((value) => (
                  <button key={value} onClick={() => send("step", { value })}>
                    {value > 0 ? "+" : ""}
                    {value}
                  </button>
                ))}
              </section>
            )}
            {stage || state.readOnly ? (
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
            {!state.ready &&
              (offlineWeb && typeof AudioWorkletNode === "undefined" ? (
                <small>Este navegador no admite el click local.</small>
              ) : personal ? (
                <button onClick={() => mobileSend("output")}>
                  Elegir salida de audio
                </button>
              ) : (
                <p>{es.audio}</p>
              ))}
            {!state.readOnly && (
              <>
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
                {!stage && (
                  <Library
                    key={JSON.stringify(access)}
                    state={state}
                    current={s}
                  />
                )}
              </>
            )}
            {state.readOnly && !stage && (
              <ol id="songs" className="spectator">
                {queue(state).map((song) => (
                  <li
                    key={song.id}
                    aria-current={song.id === s.id ? "true" : undefined}
                  >
                    {song.name} · {song.bpm} BPM · {song.meter}
                  </li>
                ))}
              </ol>
            )}
          </>
        )}
      </main>
    </>
  );
}
const root = createRoot(document.getElementById("root")!);
function switchMode(origin: string, message = "") {
  address = origin;
  personal = !origin;
  notice = message;
  token = browserToken();
  taps = [];
  es.online = personal ? "Personal" : "Conectado";
  es.offline = personal ? "Personal" : "Conectando…";
  history.replaceState(null, "", "#configuracion");
  root.render(<App key={origin} />);
}
root.render(
  <>
    {webApp && <OfflineError />}
    <App />
  </>,
);
if (webApp) prepareOffline();
