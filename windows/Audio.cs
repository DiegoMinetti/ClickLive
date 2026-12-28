using NAudio.Wave.Asio;
using System.Runtime.InteropServices;
using NAudio.CoreAudioApi;
using NAudio.Wave;
record Control(bool Run, int Bpm, int Count, int Sound, int Volume, int Generation, bool Dotted = false);
class Transport : IWaveProvider
{
    public WaveFormat WaveFormat { get; }
    readonly float[][] bank = new float[6][];
    readonly int channel;
    Control control = new(false, 120, 4, 0, 50, 0);
    public int Preview;
    public int Blocks;
    bool testing;
    public volatile int Position;
    public int Beat => Position % 16;
    int generation, interval, phase, index, count, voice, sample = int.MaxValue;
    float gain;
    public Transport(int rate, int channels, int output)
    {
        if (output < 0 || output >= channels) throw new ArgumentException();
        channel = output;
        WaveFormat = WaveFormat.CreateIeeeFloatWaveFormat(rate, channels);
        for (int i = 0; i < 6; i++)
        {
            uint seed = 123;
            bank[i] = new float[rate / 16];
            for (int n = 0; n < bank[i].Length; n++)
            {
                seed = unchecked(seed * 1664525 + 1013904223);
                double t = (double)n / rate, x = t * 2 * Math.PI * (i % 2 == 1 ? 1.45 : 1);
                double tone = (i / 2) switch { 0 => Math.Sin(1100 * x), 1 => .7 * Math.Sin(760 * x) + .3 * Math.Sin(1860 * x), _ => .55 * (seed / 2147483648.0 - 1) + .45 * Math.Sin(1730 * x) };
                bank[i][n] = (float)(tone * Math.Exp(-120 * t) * Math.Min(1, t * 5000) * (i % 2 == 1 ? .9 : .65));
            }
        }
    }
    public void Set(Snapshot s)
    {
        var old = control;
        Volatile.Write(ref control, new(s.playing, s.current.bpm, s.current.Beats(), s.current.sound, s.volume, old.Generation + (s.playing && !old.Run ? 1 : 0), s.current.dotted));
    }
    public int Read(byte[] buffer, int offset, int bytes)
    {
        var data = System.Runtime.InteropServices.MemoryMarshal.Cast<byte, float>(buffer.AsSpan(offset, bytes));
        data.Clear();
        var c = Volatile.Read(ref control);
        int period = WaveFormat.SampleRate * 60;
        if (generation != c.Generation) { generation = c.Generation; interval = phase = period; index = 0; }
        if (!c.Run) Position = 0;
        if (Interlocked.Exchange(ref Preview, 0) == 1 && !c.Run) { testing = true; voice = c.Sound * 2 + 1; sample = 0; }
        if (c.Run) testing = false;
        for (int n = channel; n < data.Length; n += WaveFormat.Channels)
        {
            if (c.Run)
            {
                if (phase >= interval)
                {
                    phase -= interval;
                    if (index == 0) { count = c.Count; interval = period * (c.Dotted ? 3 : 1); }
                    voice = c.Sound * 2 + (index == 0 ? 1 : 0);
                    sample = 0; Position = count * 16 + index + 1; index = (index + 1) % count;
                }
                phase += c.Bpm;
            }
            gain += Math.Clamp((c.Run || testing ? c.Volume / 100f : 0) - gain, -.01f, .01f);
            if (sample < bank[voice].Length) data[n] = bank[voice][sample++] * gain;
            if (sample == bank[voice].Length) testing = false;
        }
        Interlocked.Increment(ref Blocks);
        return bytes;
    }
}

record Output(string Name, MMDevice? Endpoint = null)
{
    public string ID => Endpoint?.ID ?? "asio:" + Name;
    public string FriendlyName => (Endpoint == null ? "ASIO · " : "WASAPI · ") + Name;
}

// Allocate once before Start. ASIO supplies one native buffer per channel.
sealed class AsioBus
{
    readonly int channel, bits, width;
    readonly byte[] mono, encoded, silence;
    public readonly Transport Clock;
    public AsioBus(int rate, int frames, int channel, AsioSampleType type)
    {
        this.channel = channel;
        bits = type switch {
            AsioSampleType.Float32LSB => 0, AsioSampleType.Int16LSB or AsioSampleType.Int32LSB16 => 16,
            AsioSampleType.Int24LSB or AsioSampleType.Int32LSB24 => 24, AsioSampleType.Int32LSB => 32,
            AsioSampleType.Int32LSB18 => 18, AsioSampleType.Int32LSB20 => 20,
            _ => throw new NotSupportedException($"Formato ASIO no admitido · {type}")
        };
        width = type == AsioSampleType.Int16LSB ? 2 : type == AsioSampleType.Int24LSB ? 3 : 4;
        Clock = new(rate, 1, 0);
        mono = new byte[checked(frames * 4)];
        encoded = bits == 0 ? mono : new byte[frames * width];
        silence = new byte[encoded.Length];
    }
    public void Render(IntPtr[] outputs, bool muted)
    {
        if (!muted)
        {
            Clock.Read(mono, 0, mono.Length);
            if (bits != 0)
            {
                int offset = 0;
                double scale = (1L << (bits - 1)) - 1;
                foreach (float sample in MemoryMarshal.Cast<byte, float>(mono))
                {
                    int value = (int)(Math.Clamp(sample, -1f, 1f) * scale);
                    for (int b = 0; b < width; b++) encoded[offset++] = (byte)(value >> (8 * b));
                }
            }
        }
        for (int i = 0; i < outputs.Length; i++)
            Marshal.Copy(!muted && i == channel ? encoded : silence, 0, outputs[i], silence.Length);
    }
}

sealed class Audio : IDisposable
{
    readonly WasapiOut? player;
    readonly AsioDriverExt? asio;
    readonly bool started;
    volatile bool reset;
    int previous, missed;
    public readonly Transport clock;
    public string Info => $"{(asio == null ? "WASAPI" : "ASIO")} · {clock.WaveFormat.SampleRate} Hz";
    public Audio(Output output, int channel, Action<int> showChannels, Action<Audio, Exception?> lost)
    {
        try
        {
            if (output.Endpoint is MMDevice device)
            {
                var format = device.AudioClient.MixFormat;
                showChannels(format.Channels);
                clock = new(format.SampleRate, format.Channels, channel);
                player = new(device, AudioClientShareMode.Shared, true, 30);
                player.Init(clock);
                player.PlaybackStopped += (_, e) => lost(this, e.Exception);
                player.Play();
                return;
            }
            var raw = AsioDriver.GetAsioDriverByName(output.Name);
            try { asio = new AsioDriverExt(raw); }
            catch { raw.ReleaseComAsioDriver(); throw; }
            var caps = asio.Capabilities;
            showChannels(caps.NbOutputChannels);
            var rate = caps.SampleRate;
            if (!(rate >= 8000 && rate <= 768000 && rate == Math.Truncate(rate)))
                throw new InvalidOperationException($"Frecuencia ASIO inválida · {rate} Hz");
            var type = caps.OutputChannelInfos[channel].type;
            if (caps.OutputChannelInfos.Any(c => c.type != type))
                throw new NotSupportedException("ASIO con formatos de salida mixtos");
            int frames = asio.CreateBuffers(caps.NbOutputChannels, 0, false);
            var bus = new AsioBus((int)rate, frames, channel, type);
            clock = bus.Clock;
            asio.FillBufferCallback = (_, outputs) => bus.Render(outputs, reset || caps.SampleRate != rate);
            asio.Start();
            started = true;
            asio.ResetRequestCallback = () => reset = true;
        }
        catch { Dispose(); throw; }
    }
    public string? Poll(out bool active)
    {
        var current = Volatile.Read(ref clock.Blocks);
        active = current != previous;
        previous = current;
        missed = active ? 0 : missed + 1;
        if (reset) return "ASIO pidió reiniciar la salida.";
        if (asio != null && asio.Capabilities.SampleRate != clock.WaveFormat.SampleRate)
            return "Cambió la frecuencia ASIO.";
        return missed >= 6 ? "El controlador dejó de solicitar audio." : null;
    }
    public void Dispose()
    {
        reset = true;
        player?.Dispose();
        if (asio == null) return;
        try { if (started) asio.Stop(); }
        catch (Exception e) { System.Diagnostics.Trace.TraceWarning(e.Message); }
        finally { asio.ReleaseDriver(); }
    }
}
