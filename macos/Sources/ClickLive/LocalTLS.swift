import Crypto
import Foundation
import NIOSSL
import X509

extension Settings {
  var mode: String { remoteMode ?? (cert.isEmpty && key.isEmpty ? "http" : "pem") }
  var hostname: String { localName ?? "clicklive.local" }

  static func validHost(_ name: String) -> Bool {
    name.wholeMatch(of: #/[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.local/#) != nil
  }
}

// Store the signing key separately from settings and song backups. Leaf keys live only in memory.
struct LocalTLS {
  private struct Authority: Codable {
    let key: Data
    let certificate: Data
  }
  let root: Data
  let leaf: Data
  private let key: P256.Signing.PrivateKey

  init(directory: URL, host: String, ip: String) throws {
    let file = directory.appending(path: "local-ca.json")
    let now = Date()
    let start = now.addingTimeInterval(-300)
    let signer: P256.Signing.PrivateKey
    let ca: Certificate
    if FileManager.default.fileExists(atPath: file.path) {
      let saved = try JSONDecoder().decode(Authority.self, from: Data(contentsOf: file))
      signer = try P256.Signing.PrivateKey(rawRepresentation: saved.key)
      ca = try Certificate(derEncoded: Array(saved.certificate))
      guard ca.publicKey == Certificate.PublicKey(signer.publicKey) else { throw Invalid.command }
      root = saved.certificate
    } else {
      signer = P256.Signing.PrivateKey()
      let name = try DistinguishedName { CommonName("ClickLive Local " + UUID().uuidString.prefix(8)) }
      ca = try Certificate(
        version: .v3, serialNumber: .init(), publicKey: .init(signer.publicKey),
        notValidBefore: start, notValidAfter: now.addingTimeInterval(3650 * 86400),
        issuer: name, subject: name, signatureAlgorithm: .ecdsaWithSHA256,
        extensions: Certificate.Extensions {
          Critical(BasicConstraints.isCertificateAuthority(maxPathLength: 0))
          Critical(KeyUsage(keyCertSign: true, cRLSign: true))
          SubjectKeyIdentifier(hash: .init(signer.publicKey))
        }, issuerPrivateKey: .init(signer))
      root = Data(try ca.serializeAsPEM().derBytes)
      try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true,
        attributes: [.posixPermissions: 0o700])
      let data = try JSONEncoder().encode(Authority(key: signer.rawRepresentation, certificate: root))
      let temp = directory.appending(path: UUID().uuidString)
      defer { try? FileManager.default.removeItem(at: temp) }
      guard FileManager.default.createFile(atPath: temp.path, contents: nil,
        attributes: [.posixPermissions: 0o600]) else { throw Invalid.command }
      try data.write(to: temp)
      try FileManager.default.moveItem(at: temp, to: file)
    }
    guard ca.notValidAfter > now, ca.notValidBefore <= now else { throw Invalid.command }
    key = P256.Signing.PrivateKey()
    let octets = ip.split(separator: ".").compactMap { UInt8($0) }
    guard octets.count == 4 else { throw Invalid.command }
    let server = try Certificate(
      version: .v3, serialNumber: .init(), publicKey: .init(key.publicKey),
      notValidBefore: start, notValidAfter: min(ca.notValidAfter, now.addingTimeInterval(90 * 86400)),
      issuer: ca.subject, subject: DistinguishedName { CommonName(host) },
      signatureAlgorithm: .ecdsaWithSHA256,
      extensions: Certificate.Extensions {
        Critical(BasicConstraints.notCertificateAuthority)
        Critical(KeyUsage(digitalSignature: true))
        AuthorityKeyIdentifier(keyIdentifier: SubjectKeyIdentifier(hash: ca.publicKey).keyIdentifier)
        try ExtendedKeyUsage([.serverAuth])
        SubjectAlternativeNames([.dnsName(host), .ipAddress(.init(contentBytes: octets[...]))])
      }, issuerPrivateKey: .init(signer))
    leaf = Data(try server.serializeAsPEM().derBytes)
  }

  func configuration() throws -> TLSConfiguration {
    let cert = try NIOSSLCertificate(bytes: Array(leaf), format: .der)
    let privateKey = try NIOSSLPrivateKey(bytes: Array(key.pemRepresentation.utf8), format: .pem)
    return .makeServerConfiguration(certificateChain: [.certificate(cert)], privateKey: .privateKey(privateKey))
  }
}
