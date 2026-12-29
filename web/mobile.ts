import {
  apply,
  archive,
  initial,
  loadLibrary,
  type Library,
} from "./personal.mjs";

import { personalAudio } from "./personalAudio";
let webAudio: ReturnType<typeof personalAudio> | undefined;
type Bridge = { postMessage: (message: string) => void };
type Status = {
  playing: boolean;
  ready: boolean;
  beat: number;
  activeBeats?: number;
};
type NativeWindow = Window & {
  ClickLive?: Bridge;
  webkit?: { messageHandlers?: { clicklive?: Bridge } };
  clickLiveReceive?: (event: any) => void;
};
const host = window as NativeWindow;
const bridge =
  location.protocol === "file:"
    ? (host.ClickLive ?? host.webkit?.messageHandlers?.clicklive)
    : undefined;
export const personal = !!bridge;
const personalKey = "clicklive.personal.v2";
let previous: string | null = null;
export function readPersonal() {
  previous = localStorage.getItem(personalKey);
  library = previous === null ? initial() : loadLibrary(JSON.parse(previous));
  loaded = true;
}
function writePersonal(next: Library, backup: boolean) {
  if (!loaded || localStorage.getItem(personalKey) !== previous)
    throw Error(
      "Cambió la biblioteca en otra pestaña. Volvé a abrir Personal.",
    );
  const json = JSON.stringify(next);
  if (backup && previous !== null)
    localStorage.setItem(personalKey + ".backup", previous);
  localStorage.setItem(personalKey, json);
  previous = json;
  library = next;
}
export function scanQR() {
  post("scan");
}
function post(type: string, fields: object = {}) {
  if (!bridge) {
    if (type === "start") void webAudio?.start();
    if (type === "stop") webAudio?.stop();
    if (type === "output") void webAudio?.output();
    return;
  }
  bridge!.postMessage(JSON.stringify({ v: 1, type, ...fields }));
}
let library = initial(),
  status: Status = { playing: false, ready: true, beat: 0 };
let loaded = false,
  writing = false;
let publish: (value: Library & Status) => void, warn: (message: string) => void;
const queue: { type: string; data: object }[] = [];
let pending: Library | undefined;
function refresh() {
  publish({ ...library, ...status });
}
function params() {
  const { bpm, meter, dotted, sound } = library.current;
  return {
    bpm,
    beats: parseInt(meter) / (dotted ? 3 : 1),
    dotted,
    sound,
    volume: library.volume,
  };
}
function drain() {
  while (loaded && !writing && queue.length) {
    const { type, data } = queue.shift()!;
    try {
      warn("");
      if (type === "start") {
        if (status.ready) post("start", params());
        continue;
      }
      if (type === "output" || type === "pick") {
        post(type);
        continue;
      }
      if (type === "export") {
        post(type, { json: JSON.stringify(archive(library)) });
        continue;
      }
      pending = apply(library, type, data, status.playing);
      if (!bridge) {
        writePersonal(pending, type === "import");
        webAudio?.update();
        pending = undefined;
        refresh();
        continue;
      }
      writing = true;
      post("save", {
        json: JSON.stringify(pending),
        backup: type === "import",
      });
    } catch (e) {
      warn(e instanceof Error ? e.message : "No se pudo guardar.");
    }
  }
}
function cancelStarts() {
  for (let i = queue.length - 1; i >= 0; i--)
    if (queue[i].type === "start") queue.splice(i, 1);
}
export function mobileSend(type: string, data: object = {}) {
  if (type === "stop" || type === "select") {
    cancelStarts();
    post("stop");
    if (type === "stop") return;
  }
  if (type === "volume" && queue.at(-1)?.type === "volume") queue.pop();
  queue.push({ type, data });
  drain();
}
export function openPersonal(update: typeof publish, error: typeof warn) {
  publish = update;
  warn = error;
  if (!bridge) {
    webAudio = personalAudio(params, (next, message) => {
      status = next;
      if (message !== undefined) warn(message);
      refresh();
    });
    status = { playing: false, ready: webAudio.available, beat: 0 };
    try {
      readPersonal();
      refresh();
    } catch {
      warn(
        "No se pudo abrir Personal. Revisá el almacenamiento del navegador.",
      );
    }
    function reload(e: StorageEvent) {
      if (e.key === personalKey || e.key === null) {
        try {
          webAudio?.stop();
          readPersonal();
          refresh();
        } catch {
          warn("No se pudo actualizar Personal.");
        }
      }
    }
    window.addEventListener("storage", reload);
    return () => {
      webAudio?.dispose();
      webAudio = undefined;
      window.removeEventListener("storage", reload);
    };
  }
  host.clickLiveReceive = (event) => {
    switch (event.type) {
      case "qr":
        window.dispatchEvent(
          new CustomEvent("clicklive-qr", { detail: event }),
        );
        break;
      case "loaded":
        try {
          library = event.json
            ? loadLibrary(JSON.parse(event.json))
            : initial();
          loaded = true;
          refresh();
          drain();
        } catch {
          warn(
            "No se pudo leer la biblioteca personal. Se conserva la copia guardada.",
          );
        }
        break;
      case "saved":
        writing = false;
        if (event.ok && pending) {
          library = pending;
          refresh();
          post("update", params());
        } else {
          warn("No se pudo guardar en el celular.");
          queue.length = 0;
        }
        pending = undefined;
        drain();
        break;
      case "status":
        if (!event.playing) cancelStarts();
        status = { ready: event.ready, playing: event.playing, beat: 0 };
        if (loaded) refresh();
        warn(event.message ?? "");
        break;
      case "beat":
        if (status.playing) {
          status = {
            ...status,
            beat: event.beat,
            activeBeats: event.activeBeats,
          };
          refresh();
        }
        break;
      case "incoming":
        try {
          const data = archive(JSON.parse(event.json));
          if (
            confirm(
              "¿Reemplazar la biblioteca personal por " +
                data.songs.length +
                " canciones y " +
                data.sets.length +
                " repertorios?",
            )
          )
            mobileSend("import", { archive: data });
        } catch {
          warn("Elegí una copia válida de ClickLive.");
        }
        break;
      case "error":
        warn(event.message);
        break;
    }
  };
  post("open");
  return () => {
    delete host.clickLiveReceive;
  };
}

export function localLibrary() {
  return library;
}
export function canConnect() {
  return loaded && !writing && !queue.length;
}
let download: { next: Library; finish: (ok: boolean) => void } | undefined;
export function saveDownload(next: Library, finish: (ok: boolean) => void) {
  if (download || !canConnect()) return finish(false);
  if (!bridge) {
    try {
      writePersonal(next, true);
    } catch {
      return finish(false);
    }
    return finish(true);
  }
  download = { next, finish };
  try {
    post("save", { json: JSON.stringify(next), backup: true });
  } catch {
    download = undefined;
    finish(false);
  }
}

export class MobileSocket {
  readyState = 0;
  onopen?: () => void;
  onmessage?: (event: { data: string }) => void;
  onclose?: () => void;
  private session = Array.from(crypto.getRandomValues(new Uint32Array(4))).join(
    "-",
  );
  constructor(origin: string) {
    host.clickLiveReceive = (m) => {
      if (m.type === "saved" && download) {
        const { next, finish } = download;
        download = undefined;
        if (m.ok) library = next;
        finish(!!m.ok);
        return;
      }
      if (m.type !== "remote" || m.session !== this.session) return;
      if (m.event === "open") {
        this.readyState = 1;
        this.onopen?.();
      } else if (m.event === "message") {
        try {
          this.onmessage?.({ data: m.text });
        } catch {
          this.close();
        }
      } else this.close();
    };
    post("connect", { origin, session: this.session });
  }
  send(text: string) {
    post("network", { session: this.session, text });
  }
  close() {
    if (this.readyState === 3) return;
    this.readyState = 3;
    // Personal reopens the native file after any in-flight atomic write.
    download = undefined;
    delete host.clickLiveReceive;
    post("disconnect");
    this.onclose?.();
  }
}
