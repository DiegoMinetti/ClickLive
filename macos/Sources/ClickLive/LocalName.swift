import Foundation
import dnssd

// Bonjour owns conflict detection and withdrawal. Never advertise on interface zero (all).
final class LocalName {
  private var connection: DNSServiceRef?
  private let update: (Bool) -> Void

  init?(name: String, interface: String, ip: String, update: @escaping (Bool) -> Void) {
    self.update = update
    let index = if_nametoindex(interface)
    var address = in_addr()
    guard index != 0, inet_pton(AF_INET, ip, &address) == 1,
      DNSServiceCreateConnection(&connection) == 0, let connection,
      DNSServiceSetDispatchQueue(connection, .main) == 0 else { return nil }
    var record: DNSRecordRef?
    let result = DNSServiceRegisterRecord(
      connection, &record, UInt32(kDNSServiceFlagsUnique), index, name + ".",
      UInt16(kDNSServiceType_A), UInt16(kDNSServiceClass_IN), 4, &address, 0,
      { _, _, _, error, context in
        guard let context else { return }
        Unmanaged<LocalName>.fromOpaque(context).takeUnretainedValue().update(error == 0)
      }, Unmanaged.passUnretained(self).toOpaque())
    if result != 0 { return nil }
  }

  deinit {
    if let connection { DNSServiceRefDeallocate(connection) }
  }
}
