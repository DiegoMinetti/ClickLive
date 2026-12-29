import CryptoKit
import Foundation
import Vapor

struct Grant: Codable {
  var role: String
  var edit = true
  var order = true
  var canLive: Bool?
  func permits(_ type: String) -> Bool {
    if role == "admin" { return true }
    if type == "propose" { return role == "musician" || role == "director" }
    guard role == "director" else { return false }
    switch type {
    case "save": return edit
    case "saveSet": return edit && order
    case "move", "reorder": return order
    case "live": return canLive == true
    case "start", "stop", "bpm", "step", "meter", "sound", "volume", "select", "chooseSet": return true
    default: return false
    }
  }
}

struct RemoteDevice: Codable, Identifiable {
  let id: String
  var role: String
  var mobile: Bool
  var online: Bool
  var edit: Bool, order: Bool, canLive: Bool
  static let roles = ["pending", "viewer", "musician", "director", "admin", "blocked"]
  static let titles = ["Pendiente", "Espectador", "Músico", "Director", "Administrador", "Bloqueado"]
  static func identity(_ token: String?) -> String? {
    guard let token, token.utf8.count == 64,
      token.utf8.allSatisfy({ (48...57).contains($0) || (97...102).contains($0) })
    else { return nil }
    return SHA256.hash(data: Data(token.utf8)).map { String(format: "%02x", $0) }.joined()
  }

}

extension LiveHost {
  var remotes: [RemoteDevice] {
    let mobile = Set(peers.values.filter(\.mobile).map(\.id))
    let connected = Set(peers.values.map { $0.id })
    return connected.union((config.roles ?? [:]).keys).sorted().map {
      let grant = config.roles?[$0] ?? Grant(role: "pending")
      return RemoteDevice(id: $0, role: grant.role, mobile: mobile.contains($0), online: connected.contains($0), edit: grant.edit, order: grant.order, canLive: grant.canLive == true)
    }
  }
  func notifyAdmins() {
    guard state.readOnly != true else { return }
    if !proposals.isEmpty { inbox() }
    struct ListMessage: Encodable {
      let v = 1, type = "devices"
      let devices: [RemoteDevice]
    }
    guard let data = try? JSONEncoder().encode(ListMessage(devices: remotes)) else { return }
    for peer in peers.values where config.roles?[peer.id]?.role == "admin" {
      peer.ws.send(String(decoding: data, as: UTF8.self))
    }
  }
  func refreshAccess(_ key: ObjectIdentifier) {
    guard let peer = peers[key] else { return }
    let grant = config.roles?[peer.id] ?? Grant(role: "pending")
    let role = grant.role
    sessions[key] = nil
    struct AccessMessage: Encodable {
      let v = 1, type = "access"
      let id: String, role: String, edit: Bool, order: Bool, canLive: Bool
    }
    let message = AccessMessage(id: peer.id, role: role, edit: grant.edit, order: grant.order, canLive: grant.canLive == true)
    guard let data = try? JSONEncoder().encode(message) else { return }
    peer.ws.send(String(decoding: data, as: UTF8.self))
    if ["viewer","musician","director","admin"].contains(role) {
      sessions[key] = peer.ws
      peer.ws.send(json())
      if grant.permits("propose"), proposals.contains(where: { $0.sender == peer.id }) {
        peer.ws.send(#"{"v":1,"type":"proposalResult","status":"pending"}"#)
      }
    }
    clients = sessions.count
  }
  @discardableResult func assign(_ id: String, _ role: String, edit: Bool = true, order: Bool = true, canLive: Bool = false) -> Bool {
    guard config.managed == true, RemoteDevice.roles.contains(role),
      remotes.contains(where: { $0.id == id }) else { return false }
    var next = config
    var roles = next.roles ?? [:]
    roles[id] = role == "pending" ? nil : Grant(role: role, edit: role != "director" || edit, order: role != "director" || order, canLive: role == "director" && canLive)
    next.roles = roles
    do { try next.save(to: storage) } catch { message = "No se pudo guardar el permiso"; return false }
    config = next
    for (key, peer) in peers where peer.id == id { refreshAccess(key) }
    notifyAdmins()
    return true
  }
}
