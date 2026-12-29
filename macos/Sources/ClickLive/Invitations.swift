import SwiftUI
import class Vapor.WebSocket

extension LiveHost {
  var recipients: [RemoteDevice] {
    remotes.filter { $0.mobile && config.roles?[$0.id]?.permits("propose") == true }
  }

  func invite(_ list: String, _ ids: [String], from sender: String? = nil) -> Bool {
    let targets = Set(ids)
    guard config.managed == true, !state.protectedLibrary, state.readOnly != true,
      state.sets?.contains(where: { $0.id == list }) == true,
      !targets.isEmpty, targets.count == ids.count,
      targets.isSubset(of: recipients.filter { $0.id != sender }.map(\.id)) else { return false }
    struct Invitation: Encodable { let v = 1, type = "invitation"; let id: String }
    guard let data = try? JSONEncoder().encode(Invitation(id: list)) else { return false }
    for peer in peers.values where peer.mobile && targets.contains(peer.id) {
      peer.ws.send(String(decoding: data, as: UTF8.self))
    }
    return true
  }
}

struct InviteView: View {
  @ObservedObject var host: LiveHost
  @Environment(\.dismiss) var dismiss
  @State private var list = ""
  @State private var selected = Set<String>()
  @State private var message = ""
  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      Picker("Repertorio", selection: $list) {
        Text("Elegí un repertorio").tag("")
        ForEach(host.state.sets ?? []) { Text($0.name).tag($0.id) }
      }
      Text("Cada persona decide si lo guarda en Personal.")
      if host.recipients.isEmpty { Text("Sin celulares autorizados conectados.") }
      ScrollView {
        ForEach(host.recipients) { d in
          Toggle(String(d.id.prefix(10)), isOn: Binding(
            get: { selected.contains(d.id) },
            set: { if $0 { selected.insert(d.id) } else { selected.remove(d.id) } }
          )).frame(maxWidth: .infinity, alignment: .leading)
        }
      }
      Text(message)
      HStack {
        Button("Cerrar") { dismiss() }
        Button("Enviar invitación") {
          if host.invite(list, Array(selected)) {
            message = "Invitación enviada."
            selected.removeAll()
          } else { message = "Revisá el repertorio y los celulares conectados." }
        }.disabled(list.isEmpty || selected.isEmpty || host.state.protectedLibrary)
      }
    }.padding().frame(width: 410, height: 330)
    .onChange(of: host.recipients.map(\.id)) { _, ids in selected.formIntersection(ids) }
  }
}
