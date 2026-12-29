package com.clicklive.personal;

// Only the audio writer calls render. Publish all controls in one volatile write.
final class Transport {
    private final int period;
    private final float[][] bank;
    private volatile long control;
    volatile int position;
    private int phase, interval, count = 4, index, sample = Integer.MAX_VALUE, voice;
    private float gain;

    Transport(int rate) {
        period = 60 * rate;
        phase = interval = period;
        bank = new float[6][rate / 16];
        for (int i = 0; i < bank.length; i++) {
            int seed = 123;
            for (int n = 0; n < bank[i].length; n++) {
                seed = seed * 1664525 + 1013904223;
                double t = (double)n / rate;
                double x = 2 * Math.PI * t * (i % 2 == 1 ? 1.45 : 1);
                double noise = Integer.toUnsignedLong(seed) / 2147483648.0 - 1;
                double tone = i < 2 ? Math.sin(1100*x) : i < 4 ?
                    .7*Math.sin(760*x) + .3*Math.sin(1860*x) : .55*noise + .45*Math.sin(1730*x);
                bank[i][n] = (float)(tone * Math.exp(-120*t) * Math.min(1, t*5000) * (i%2==1 ? .9 : .65));
            }
        }
    }
    void set(int bpm, int beats, int sound, int volume, boolean dotted) {
        if (bpm < 20 || bpm > 300 || beats < 1 || beats > 12 || sound < 0 || sound > 2 ||
            volume < 0 || volume > 100) throw new IllegalArgumentException();
        control = bpm | (beats << 9) | (sound << 13) | (volume << 15) | (dotted ? 1 << 22 : 0);
    }
    void render(float[] out) {
        int word = (int)control;
        int bpm = word & 511;
        float level = ((word >> 15) & 127) / 100f;
        for (int n = 0; n < out.length; n++) {
            if (phase >= interval) {
                phase -= interval;
                if (index == 0) {
                    count = (word >> 9) & 15;
                    interval = period * ((word & (1<<22)) != 0 ? 3 : 1);
                }
                voice = ((word >> 13) & 3)*2 + (index == 0 ? 1 : 0);
                sample = 0;
                position = count*16 + index + 1;
                index = (index+1) % count;
            }
            phase += bpm;
            gain += Math.max(-.01f, Math.min(.01f, level-gain));
            out[n] = sample < bank[voice].length ? bank[voice][sample++]*gain : 0;
        }
    }
}
