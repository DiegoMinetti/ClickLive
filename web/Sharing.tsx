import { useState, useEffect } from "react";
import { serverOrigin } from "./connection.mjs";
import { scanQR, canConnect, localLibrary, saveDownload } from "./mobile";

import { downloadPlan, type Song, type EventList } from "./personal.mjs";
export type Proposal = { id: string; author: string; lines: string[] };
type Send = (type: string, data: object) => void;

export function Connection({ connect }: { connect: (origin: string) => void }) {
  const [address, setAddress] = useState(() => {
    try {
      return localStorage.getItem("clicklive.address") ?? "";
    } catch {
      return "";
    }
  });
  const [error, warn] = useState("");
  function join(input = address, scan = false) {
    if (!canConnect()) return warn("Esperá a que termine el guardado.");
    try {
      const origin = serverOrigin(input, scan);
      setAddress(origin);
      warn("");
      if (
        scan &&
        !confirm("¿Conectar a " + origin + "? Se detendrá el click personal.")
      )
        return;
      try {
        localStorage.setItem("clicklive.address", origin);
      } catch {}
      connect(origin);
    } catch (e) {
      warn(
        e instanceof Error && e.message.startsWith("Activá")
          ? e.message
          : "Ingresá la dirección HTTPS o escaneá el QR local de ClickLive.",
      );
    }
  }
  useEffect(() => {
    function receive(event: Event) {
      const { url, message } = (event as CustomEvent).detail;
      if (message) warn(message);
      else if (url) join(url, true);
    }
    window.addEventListener("clicklive-qr", receive);
    return () => window.removeEventListener("clicklive-qr", receive);
  }, [connect]);
  return (
    <details className="block">
      <summary>Conectar a ClickLive</summary>
      <p>
        Usá la misma red y la dirección segura de la computadora. Al conectar se
        detiene el click personal. Vos elegís qué enviar.
      </p>
      <button
        onClick={() => {
          warn("");
          scanQR();
        }}
      >
        Escanear QR
      </button>
      <input
        aria-label="Dirección de ClickLive"
        type="url"
        autoCapitalize="none"
        placeholder="https://clicklive.local:8080"
        value={address}
        onChange={(e) => setAddress(e.target.value)}
      />
      <button disabled={!address.trim()} onClick={() => join()}>
        Conectar
      </button>
      {error && <p role="alert">{error}</p>}
    </details>
  );
}

type Transfer =
  | { send: Send; status: string }
  | {
      source: { songs: Song[]; sets: EventList[] };
      onSaved: () => void;
      invitation?: EventList;
      dismiss?: () => void;
    };
export function Share(props: Transfer) {
  const receiving = "source" in props;
  const library = receiving ? props.source : localLibrary();
  const [message, report] = useState("");
  const [saving, busy] = useState(false);
  const status = receiving ? "" : props.status;
  const [selected, choose] = useState<string[]>([]);
  const invitation = receiving ? props.invitation : undefined;
  const sets = invitation
    ? [invitation]
    : library.sets.filter((s) => selected.includes("set" + s.id));
  const included = new Set(sets.flatMap((s) => s.ids));
  const songs = library.songs.filter(
    (s) => included.has(s.id) || selected.includes("song" + s.id),
  );
  function option(id: string, label: string, required = false) {
    return (
      <label className="share-item" key={id}>
        {label}
        <input
          type="checkbox"
          checked={required || selected.includes(id)}
          disabled={required || saving}
          onChange={(e) => {
            report("");
            choose(
              e.target.checked
                ? [...selected, id]
                : selected.filter((x) => x !== id),
            );
          }}
        />
      </label>
    );
  }
  const describe = (songs: number, sets: number) =>
    [
      songs === 1 ? "1 canción" : songs + " canciones",
      sets === 1 ? "1 repertorio" : sets + " repertorios",
    ].join(" y ");
  const count = describe(songs.length, sets.length);
  function accept() {
    try {
      const plan = downloadPlan(localLibrary(), { songs, sets });
      if (!plan.songCount && !plan.setCount)
        return report("La selección ya está en Personal.");
      const added = describe(plan.songCount, plan.setCount);
      const note = plan.copies
        ? " Se conservarán ambas versiones de los elementos distintos (" +
          plan.copies +
          ")."
        : "";
      if (!confirm("¿Agregar " + added + " a Personal?" + note)) return;
      busy(true);
      saveDownload(plan.library, (ok) => {
        busy(false);
        if (ok && receiving) {
          choose([]);
          props.onSaved();
        }
        report(
          ok
            ? "Guardado en Personal · " + added
            : "No se pudo guardar en Personal. Volvé a intentarlo.",
        );
      });
    } catch (e) {
      report(e instanceof Error ? e.message : "Revisá la selección.");
    }
  }
  if (invitation && receiving) {
    const names = new Map(
      songs.map((s) => [s.id, s.name + " · " + s.bpm + " BPM"]),
    );
    return (
      <div className="block">
        <small>Repertorio compartido</small>
        <h3>{invitation.name}</h3>
        <details>
          <summary>Ver canciones ({songs.length})</summary>
          <ol>
            {invitation.ids.map((id) => (
              <li key={id}>{names.get(id)}</li>
            ))}
          </ol>
        </details>
        <button disabled={saving} onClick={props.dismiss}>
          Descartar
        </button>
        <button disabled={saving} onClick={accept}>
          Guardar en Personal
        </button>
        {message && <p role="status">{message}</p>}
      </div>
    );
  }
  return (
    <div className="block">
      {message && <p role="status">{message}</p>}
      {status && (
        <p role="status">
          {status === "approved"
            ? "Envío aprobado."
            : status === "rejected"
              ? "Envío rechazado."
              : "Enviado · Pendiente de aprobación"}
        </p>
      )}
      <details>
        <summary>
          {receiving ? "Guardar en Personal" : "Enviar desde Personal"}
        </summary>
        <p>
          Los repertorios incluyen sus canciones.{" "}
          {receiving
            ? "Se conservan tus versiones y se omiten las copias idénticas."
            : "El administrador revisará el envío completo."}
        </p>
        {library.sets.map((s) =>
          option("set" + s.id, "Repertorio · " + s.name),
        )}
        {library.songs.map((s) =>
          option(
            "song" + s.id,
            s.name + " · " + s.bpm + " BPM",
            included.has(s.id),
          ),
        )}
        <button
          disabled={
            saving || (!songs.length && !sets.length) || status === "pending"
          }
          onClick={() => {
            if (receiving) return accept();
            if (confirm("¿Enviar " + count + " para aprobación?")) {
              props.send("propose", { archive: { version: 2, songs, sets } });
              choose([]);
            }
          }}
        >
          {receiving ? "Guardar" : "Enviar"} · {count}
        </button>
      </details>
    </div>
  );
}
export function Inbox({
  items,
  send,
  playing,
  own,
}: {
  items: Proposal[];
  send: Send;
  playing: boolean;
  own: string;
}) {
  if (!items.length) return null;
  return (
    <details className="block" style={{ overflowWrap: "anywhere" }}>
      <summary>Propuestas ({items.length})</summary>
      {items.map((p) => (
        <section key={p.id}>
          <h3>Dispositivo {p.author}</h3>
          {p.lines.map((line, i) => (
            <p key={i}>{line}</p>
          ))}
          {own === p.author ? (
            <small>Debe aprobar otro administrador o la computadora.</small>
          ) : (
            playing && <small>Detené el click para aprobar.</small>
          )}
          <button onClick={() => send("review", { id: p.id, value: 0 })}>
            Rechazar
          </button>
          <button
            disabled={playing || own === p.author}
            onClick={() => {
              if (
                confirm(
                  "¿Aplicar todos estos cambios a la biblioteca compartida?",
                )
              )
                send("review", { id: p.id, value: 1 });
            }}
          >
            Aprobar envío
          </button>
        </section>
      ))}
    </details>
  );
}

export function Invite({
  lists,
  targets,
  send,
  sent,
}: {
  lists: EventList[];
  targets: string[];
  send: Send;
  sent: number;
}) {
  const [list, pick] = useState("");
  const [checked, select] = useState<string[]>([]);
  const [last, mark] = useState(sent);
  const ids = checked.filter((id) => targets.includes(id));
  return (
    <details className="block">
      <summary>Compartir repertorio</summary>
      <label>
        Repertorio
        <select
          value={list}
          onChange={(e) => {
            pick(e.target.value);
            mark(sent);
          }}
        >
          <option value="">Elegí un repertorio</option>
          {lists.map((l) => (
            <option key={l.id} value={l.id}>
              {l.name}
            </option>
          ))}
        </select>
      </label>
      <small>
        {targets.length
          ? "Cada persona decide si lo guarda en Personal."
          : "Sin celulares autorizados conectados."}
      </small>
      {targets.map((id) => (
        <label className="share-item" key={id}>
          {id.slice(0, 10)}
          <input
            type="checkbox"
            checked={ids.includes(id)}
            onChange={(e) => {
              mark(sent);
              select(
                e.target.checked ? [...ids, id] : ids.filter((x) => x !== id),
              );
            }}
          />
        </label>
      ))}
      <button
        disabled={!ids.length || !lists.some((l) => l.id === list)}
        onClick={() => {
          mark(sent);
          send("invite", { id: list, ids });
          select([]);
        }}
      >
        Enviar invitación
      </button>
      {sent > last && <p role="status">Invitación enviada.</p>}
    </details>
  );
}
