import { mobileSend } from "./mobile";
import { useEffect, useState } from "react";

let problem = "";
let waiting: ServiceWorker | undefined;
function changed() {
  window.dispatchEvent(new Event("clicklive-offline-change"));
}
function useOfflineStatus() {
  const [, refresh] = useState(0);
  useEffect(() => {
    const update = () => refresh((n) => n + 1);
    window.addEventListener("clicklive-offline-change", update);
    update();
    return () => window.removeEventListener("clicklive-offline-change", update);
  }, []);
  return { problem, waiting };
}
export function prepareOffline() {
  function fail(reason: string) {
    if (navigator.serviceWorker.controller) return;
    problem = reason;
    changed();
  }
  navigator.serviceWorker
    .register("/sw.js", { updateViaCache: "none" })
    .then((registration) => {
      function check() {
        waiting = registration.waiting ?? undefined;
        changed();
      }
      function installing() {
        const worker = registration.installing;
        worker?.addEventListener("statechange", () => {
          if (worker.state === "redundant" && !registration.active)
            fail(
              "No se pudo guardar Personal sin conexión. Revisá la red y el espacio disponible y volvé a abrir ClickLive.",
            );
          check();
        });
        check();
      }
      installing();
      registration.addEventListener("updatefound", installing);
      const refresh = () => {
        if (
          !document.hidden &&
          navigator.onLine &&
          !registration.installing &&
          !registration.waiting
        )
          void registration.update().catch(() => {});
      };
      window.addEventListener("online", refresh);
      document.addEventListener("visibilitychange", refresh);
      navigator.serviceWorker.addEventListener("controllerchange", check);
    })
    .catch((error) =>
      fail(
        /ssl|certificate|cert_authority|tls/i.test(String(error))
          ? "Este dispositivo no confía en el certificado de ClickLive. Verificá la raíz de la computadora y activá su confianza para usar Personal sin conexión."
          : "No se pudo instalar Personal sin conexión. Revisá el certificado y los permisos del sitio.",
      ),
    );
}
export function OfflineError() {
  const { problem } = useOfflineStatus();
  return problem ? <p role="alert">{problem}</p> : null;
}
export function preferRemote() {
  try {
    return localStorage.getItem("clicklive.mode") === "control";
  } catch {
    return false;
  }
}
export function rememberMode(mode: "personal" | "control") {
  try {
    localStorage.setItem("clicklive.mode", mode);
  } catch {}
}
type InstallEvent = Event & { prompt: () => Promise<void> };
let prompt: InstallEvent | undefined;
window.addEventListener("beforeinstallprompt", (event) => {
  prompt = event as InstallEvent;
  window.dispatchEvent(new Event("clicklive-install"));
});
export const installed =
  matchMedia("(display-mode: standalone)").matches ||
  (navigator as Navigator & { standalone?: boolean }).standalone === true;

export function Offline({
  personal,
  playing,
}: {
  personal: boolean;
  playing: boolean;
}) {
  const { problem, waiting } = useOfflineStatus();
  const [otherTabs, showTabs] = useState(false);
  function updateApp() {
    if (!waiting || playing) return;
    const reply = new MessageChannel();
    const reload = () => location.reload();
    navigator.serviceWorker.addEventListener("controllerchange", reload, {
      once: true,
    });
    reply.port1.onmessage = ({ data }) => {
      reply.port1.close();
      if (data === "busy") {
        navigator.serviceWorker.removeEventListener("controllerchange", reload);
        showTabs(true);
      }
    };
    waiting.postMessage("activate", [reply.port2]);
  }
  const [ready, markReady] = useState(false);
  const [canInstall, showInstall] = useState(!!prompt);
  useEffect(() => {
    let active = true;
    const update = () => showInstall(!!prompt);
    navigator.serviceWorker.ready.then(() => {
      if (active) markReady(true);
    });
    window.addEventListener("clicklive-install", update);
    return () => {
      active = false;
      window.removeEventListener("clicklive-install", update);
    };
  }, []);
  return (
    <div className="block">
      <button
        onClick={() => {
          if (personal) mobileSend("stop");
          if (!personal) rememberMode("personal");
          location.assign(personal ? "/?control" : "/?personal");
        }}
      >
        {personal ? "Conectar a ClickLive" : "Abrir Personal"}
      </button>
      {waiting && (
        <>
          <button disabled={playing} onClick={updateApp}>
            Actualizar ClickLive
          </button>
          {otherTabs && (
            <small>
              Cerrá las demás pestañas de ClickLive y volvé a intentar.
            </small>
          )}
          {playing && <small>Detené el click para actualizar.</small>}
        </>
      )}
      {!problem && (
        <small role="status">
          {ready
            ? "Personal listo para usar sin conexión."
            : "Preparando el acceso sin conexión…"}
        </small>
      )}
      <small>
        {personal
          ? "El click suena en este dispositivo, incluso sin conexión. Mantené Personal en primer plano."
          : "Prepará tus canciones y repertorios sin depender de la computadora."}
      </small>
      {!installed &&
        ready &&
        (canInstall ? (
          <button
            onClick={async () => {
              const event = prompt;
              prompt = undefined;
              showInstall(false);
              await event?.prompt();
            }}
          >
            Instalar ClickLive
          </button>
        ) : (
          <details>
            <summary>Agregar a la pantalla de inicio</summary>
            <p>
              En iPhone, usá Compartir en Safari. En Android, abrí el menú del
              navegador. Elegí Agregar a la pantalla de inicio o Instalar.
            </p>
          </details>
        ))}
    </div>
  );
}
