using System.Runtime.InteropServices;
using NAudio.Wave.Asio;

static class AudioChecks
{
    public static void Run()
    {
        const int frames = 128;
        foreach (var (format, width) in new[] {
            (AsioSampleType.Float32LSB, 4), (AsioSampleType.Int32LSB, 4),
            (AsioSampleType.Int24LSB, 3), (AsioSampleType.Int16LSB, 2),
            (AsioSampleType.Int32LSB24, 4) })
        {
            var bus = new AsioBus(48000, frames, 7, format);
            bus.Clock.Set(new Snapshot { playing = true, volume = 75 });
            var bytes = new byte[frames * width];
            var outputs = new IntPtr[8];
            try
            {
                Array.Fill(bytes, (byte)255);
                for (int i = 0; i < outputs.Length; i++)
                {
                    outputs[i] = Marshal.AllocHGlobal(bytes.Length);
                    Marshal.Copy(bytes, 0, outputs[i], bytes.Length);
                }
                foreach (bool muted in new[] { false, true })
                {
                    bus.Render(outputs, muted);
                    for (int i = 0; i < outputs.Length; i++)
                    {
                        Marshal.Copy(outputs[i], bytes, 0, bytes.Length);
                        if (bytes.Any(b => b != 0) != (!muted && i == 7) || bytes[0] != 0)
                            throw new InvalidOperationException($"ASIO {format} canal {i+1}");
                    }
                }
                long before = GC.GetAllocatedBytesForCurrentThread();
                for (int j = 0; j < 100; j++) bus.Render(outputs, false);
                if (GC.GetAllocatedBytesForCurrentThread() != before)
                    throw new InvalidOperationException("Asignaciones en el render ASIO");
            }
            finally { foreach (var p in outputs) Marshal.FreeHGlobal(p); }
        }
    }
}
