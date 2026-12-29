// Run the actual worklet at common device rates with a minimal Web Audio host.
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { runInNewContext } from "node:vm";
const source = readFileSync(
  new URL("../../web/public/personal-click.js", import.meta.url),
  "utf8",
);
for (const sampleRate of [44100, 48000]) {
  let Processor;
  runInNewContext(source, {
    sampleRate,
    AudioWorkletProcessor: class {
      port = {};
    },
    registerProcessor(name, ctor) {
      assert.equal(name, "personal-click");
      Processor = ctor;
    },
  });
  const tones = [];
  for (const sound of [0, 1, 2]) {
    const clock = new Processor();
    const positions = [];
    let offset = 0;
    clock.port.postMessage = (n) => positions.push([offset, n]);
    const config = { bpm: 137, beats: 4, dotted: false, volume: 50, sound };
    clock.port.onmessage({ data: config });
    const buffer = new Float32Array(128);
    const render = () => {
      clock.process([], [[buffer]]);
      offset += 128;
    };
    render();
    assert(buffer.some((x) => Math.abs(x) > 0.05));
    assert(buffer.every((x) => Number.isFinite(x) && Math.abs(x) <= 0.5));
    tones.push([...buffer]);
    while (positions.length < 2) render();
    clock.port.onmessage({ data: { ...config, beats: 2, dotted: true } });
    while (positions.length < 8 && offset < sampleRate * 10) render();
    assert.deepEqual(
      positions.map((p) => p[1]),
      [65, 66, 67, 68, 33, 34, 33, 34],
    );
    const times = [0, 1, 2, 3, 4, 7, 10, 13];
    for (const [i, [start]] of positions.entries()) {
      const exact = Math.ceil((times[i] * sampleRate * 60) / 137);
      assert(start <= exact && exact < start + 128);
    }
    clock.port.onmessage({ data: { ...config, volume: 0, bpm: 240 } });
    render();
    render();
    for (let i = 0; i < sampleRate / 128; i++) {
      render();
      assert(buffer.every((x) => x === 0));
    }
  }
  assert.notDeepEqual(tones[0], tones[1]);
  assert.notDeepEqual(tones[1], tones[2]);
}
console.log("Reloj y sonidos de Personal en la PWA OK");
