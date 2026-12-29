type Params = {
  bpm: number;
  beats: number;
  dotted: boolean;
  sound: number;
  volume: number;
};
type Status = {
  playing: boolean;
  ready: boolean;
  beat: number;
  activeBeats?: number;
};
type OutputContext = AudioContext & {
  setSinkId?: (id: string) => Promise<void>;
};
type OutputPicker = MediaDevices & {
  selectAudioOutput?: () => Promise<MediaDeviceInfo>;
};

export function personalAudio(
  params: () => Params,
  publish: (status: Status, message?: string) => void,
) {
  let context: OutputContext | undefined, node: AudioWorkletNode | undefined;
  let sink: string | undefined,
    needsOutput = false,
    disposed = false;
  let release: (() => void) | undefined;
  const available =
    typeof AudioContext !== "undefined" &&
    typeof AudioWorkletNode !== "undefined";
  const devices = navigator.mediaDevices as OutputPicker | undefined;
  function stop(message = "") {
    const old = context;
    context = undefined;
    if (node) {
      node.port.onmessage = null;
      node.disconnect();
      node.port.close();
      node = undefined;
    }
    release?.();
    release = undefined;
    if (old) {
      old.onstatechange = null;
      old.removeEventListener("sinkchange", lost);
      void old.close().catch(() => {});
    }
    if (!disposed)
      publish(
        { ready: available && !needsOutput, playing: false, beat: 0 },
        message,
      );
  }
  function lost() {
    if (!context && !sink) return;
    sink = undefined;
    needsOutput = true;
    stop("Cambió la salida. Elegí dónde escuchar el click.");
  }
  async function output() {
    if (!available) return;
    try {
      if (devices?.selectAudioOutput && "setSinkId" in AudioContext.prototype) {
        sink = (await devices.selectAudioOutput()).deviceId;
      } else if (
        !confirm(
          "Elegí la salida en el sistema y confirmá para usar esa salida.",
        )
      )
        return;
      needsOutput = false;
      stop();
    } catch {
      stop("No se seleccionó una salida.");
    }
  }
  function update() {
    node?.port.postMessage(params());
  }
  async function start() {
    if (context || disposed || needsOutput || !available || document.hidden)
      return;
    let current: OutputContext | undefined;
    try {
      current = context = new AudioContext({ latencyHint: "interactive" });
      publish({ ready: true, playing: true, beat: 0 });
      // Resume within the user gesture, before waiting for the cached module.
      const resumed = current.resume();
      const locked = navigator.locks
        ? new Promise<boolean>((resolve, reject) => {
            navigator.locks
              .request(
                "clicklive-personal-audio",
                { ifAvailable: true },
                (lock) => {
                  if (!lock || context !== current) {
                    resolve(false);
                    return;
                  }
                  return new Promise<void>((unlock) => {
                    release = unlock;
                    resolve(true);
                  });
                },
              )
              .catch(reject);
          })
        : true;
      const [, , owns] = await Promise.all([
        resumed,
        current.audioWorklet.addModule("/personal-click.js"),
        locked,
      ]);
      if (current !== context) return;
      if (!owns) return stop("El click ya está abierto en otra pestaña.");
      if (sink !== undefined) {
        try {
          await current.setSinkId!(sink);
        } catch {
          if (current === context) lost();
          return;
        }
      }
      if (current !== context) return;
      if (current.state !== "running") return lost();
      current.addEventListener("sinkchange", lost);
      current.onstatechange = () => {
        if (current === context && current?.state !== "running") lost();
      };
      node = new AudioWorkletNode(current, "personal-click", {
        numberOfInputs: 0,
        numberOfOutputs: 1,
        outputChannelCount: [1],
      });
      node.onprocessorerror = () => {
        if (current === context)
          stop("Se interrumpió el click. Volvé a iniciar.");
      };
      node.port.onmessage = ({ data }) => {
        if (current === context)
          publish({
            playing: true,
            ready: true,
            beat: data % 16,
            activeBeats: Math.floor(data / 16),
          });
      };
      update();
      node.connect(current.destination);
    } catch {
      if (current === context)
        stop(
          "No se pudo iniciar el click. Abrí Personal con conexión una vez y revisá la salida de audio.",
        );
    }
  }
  function hide() {
    if (document.hidden && context) stop();
  }
  function leave() {
    if (context) stop();
  }
  devices?.addEventListener("devicechange", lost);
  document.addEventListener("visibilitychange", hide);
  window.addEventListener("pagehide", leave);
  return {
    start,
    stop,
    update,
    output,
    available,
    dispose() {
      disposed = true;
      stop();
      devices?.removeEventListener("devicechange", lost);
      document.removeEventListener("visibilitychange", hide);
      window.removeEventListener("pagehide", leave);
    },
  };
}
