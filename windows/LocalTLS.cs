using System.IO;
using System.Net;
using System.Security.Cryptography;
using System.Security.Cryptography.X509Certificates;

static class LocalTLS
{
    static X509Certificate2 Authority(string directory)
    {
        Directory.CreateDirectory(directory);
        var path = Path.Combine(directory, "local-ca.dpapi");
        if (!File.Exists(path))
        {
            using var key = ECDsa.Create(ECCurve.NamedCurves.nistP256);
            var request = new CertificateRequest("CN=ClickLive Local " + Guid.NewGuid().ToString("N")[..8], key, HashAlgorithmName.SHA256);
            request.CertificateExtensions.Add(new X509BasicConstraintsExtension(true, true, 0, true));
            request.CertificateExtensions.Add(new X509KeyUsageExtension(X509KeyUsageFlags.KeyCertSign | X509KeyUsageFlags.CrlSign, true));
            request.CertificateExtensions.Add(new X509SubjectKeyIdentifierExtension(request.PublicKey, false));
            using var root = request.CreateSelfSigned(DateTimeOffset.UtcNow.AddMinutes(-5), DateTimeOffset.UtcNow.AddDays(3650));
            var temp = path + "." + Guid.NewGuid();
            try
            {
                File.WriteAllBytes(temp, ProtectedData.Protect(root.Export(X509ContentType.Pfx), null, DataProtectionScope.CurrentUser));
                File.Move(temp, path);
            }
            finally { File.Delete(temp); }
        }
        var pfx = ProtectedData.Unprotect(File.ReadAllBytes(path), null, DataProtectionScope.CurrentUser);
        try { return X509CertificateLoader.LoadPkcs12(pfx, null, X509KeyStorageFlags.EphemeralKeySet); }
        finally { CryptographicOperations.ZeroMemory(pfx); }
    }

    public static X509Certificate2 Issue(string directory, string host, IPAddress ip, out byte[] publicRoot)
    {
        using var ca = Authority(directory);
        publicRoot = ca.RawData;
        using var key = ECDsa.Create(ECCurve.NamedCurves.nistP256);
        var request = new CertificateRequest("CN=" + host, key, HashAlgorithmName.SHA256);
        var names = new SubjectAlternativeNameBuilder();
        names.AddDnsName(host);
        names.AddIpAddress(ip);
        request.CertificateExtensions.Add(names.Build());
        request.CertificateExtensions.Add(X509AuthorityKeyIdentifierExtension.CreateFromCertificate(ca, true, false));
        request.CertificateExtensions.Add(new X509BasicConstraintsExtension(false, false, 0, true));
        request.CertificateExtensions.Add(new X509KeyUsageExtension(X509KeyUsageFlags.DigitalSignature, true));
        request.CertificateExtensions.Add(new X509EnhancedKeyUsageExtension(new OidCollection { new("1.3.6.1.5.5.7.3.1") }, false));
        var now = DateTimeOffset.UtcNow;
        var end = new DateTimeOffset(ca.NotAfter);
        if (end <= now || ca.NotBefore > DateTime.Now) throw new InvalidDataException("Revisá la fecha y la raíz local.");
        using var leaf = request.Create(ca, now.AddMinutes(-5), end < now.AddDays(90) ? end : now.AddDays(90), RandomNumberGenerator.GetBytes(16));
        using var signed = leaf.CopyWithPrivateKey(key);
        // Schannel needs a persisted key container for the server credential.
        return X509CertificateLoader.LoadPkcs12(signed.Export(X509ContentType.Pfx), null);
    }
}
