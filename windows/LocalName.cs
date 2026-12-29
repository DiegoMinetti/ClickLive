using System.Net;
using System.Runtime.InteropServices;

// One server per process. Windows withdraws the DNS-SD registration when ClickLive exits.
static class LocalName
{
    delegate void Completion(uint status, IntPtr context, IntPtr instance);
    [StructLayout(LayoutKind.Sequential)]
    struct Request
    {
        public uint version, index;
        public IntPtr instance;
        public Completion callback;
        public IntPtr context, credentials;
        public int unicast;
    }

    [DllImport("dnsapi.dll", CharSet = CharSet.Unicode, ExactSpelling = true)]
    static extern IntPtr DnsServiceConstructInstance(string service, string host, ref uint ip,
        IntPtr ipv6, ushort port, ushort priority, ushort weight, uint count, IntPtr keys, IntPtr values);
    [DllImport("dnsapi.dll")]
    static extern uint DnsServiceRegister(ref Request request, IntPtr cancel);
    [DllImport("dnsapi.dll")]
    static extern void DnsServiceFreeInstance(IntPtr instance);

    static readonly TaskCompletionSource<bool> result = new(TaskCreationOptions.RunContinuationsAsynchronously);
    static readonly Completion complete = (status, _, instance) =>
    {
        if (instance != IntPtr.Zero) DnsServiceFreeInstance(instance);
        result.TrySetResult(status == 0);
    };

    public static async Task<bool> Register(string host, Uri endpoint, int index)
    {
        if (index <= 0) return false;
        var address = BitConverter.ToUInt32(IPAddress.Parse(endpoint.Host).GetAddressBytes());
        var instance = DnsServiceConstructInstance($"{host.Split('.')[0]}._{endpoint.Scheme}._tcp.local",
            host, ref address, IntPtr.Zero, (ushort)endpoint.Port, 0, 0, 0, IntPtr.Zero, IntPtr.Zero);
        if (instance == IntPtr.Zero) return false;
        try
        {
            var request = new Request { version = 1, index = (uint)index, instance = instance, callback = complete };
            const uint DnsRequestPending = 9506;
            if (DnsServiceRegister(ref request, IntPtr.Zero) != DnsRequestPending) return false;
            return await result.Task;
        }
        finally { DnsServiceFreeInstance(instance); }
    }
}
