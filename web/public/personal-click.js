// Personal mode only. Keep timing and sounds aligned with Transport.swift.
class PersonalClick extends AudioWorkletProcessor {
  constructor() {
    super();
    this.period = sampleRate * 60;
    this.interval = this.phase = this.period;
    this.index = this.gain = this.voice = 0;
    this.sample = Infinity;
    this.bank = Array.from({ length: 6 }, (_, i) => {
      const wave = new Float32Array(Math.floor(sampleRate / 16));
      let seed = 123;
      for (let n = 0; n < wave.length; n++) {
        seed = (Math.imul(seed, 1664525) + 1013904223) >>> 0;
        const t = n / sampleRate;
        const x = t * 2 * Math.PI * (i % 2 ? 1.45 : 1);
        const tone =
          i < 2
            ? Math.sin(1100 * x)
            : i < 4
              ? 0.7 * Math.sin(760 * x) + 0.3 * Math.sin(1860 * x)
              : 0.55 * (seed / 2147483648 - 1) + 0.45 * Math.sin(1730 * x);
        wave[n] =
          tone *
          Math.exp(-120 * t) *
          Math.min(1, t * 5000) *
          (i % 2 ? 0.9 : 0.65);
      }
      return wave;
    });
    this.port.onmessage = ({ data }) => {
      this.params = data;
    };
  }
  process(_, outputs) {
    const p = this.params;
    const out = outputs[0][0];
    if (!p || !out) return true;
    const level = p.volume / 100;
    for (let n = 0; n < out.length; n++) {
      if (this.phase >= this.interval) {
        this.phase -= this.interval;
        if (this.index === 0) {
          this.count = p.beats;
          this.interval = this.period * (p.dotted ? 3 : 1);
        }
        this.voice = p.sound * 2 + (this.index === 0 ? 1 : 0);
        this.sample = 0;
        this.port.postMessage(this.count * 16 + this.index + 1);
        this.index = (this.index + 1) % this.count;
      }
      this.phase += p.bpm;
      this.gain += Math.max(-0.01, Math.min(0.01, level - this.gain));
      const wave = this.bank[this.voice];
      out[n] = this.sample < wave.length ? wave[this.sample++] * this.gain : 0;
    }
    return true;
  }
}
registerProcessor("personal-click", PersonalClick);
