import Foundation
import SwiftUI
import class Vapor.WebSocket

struct Proposal: Identifiable {
  let id = UUID().uuidString
  let sender: String
  let before: SongArchive
  let after: SongArchive
  let lines: [String]

  init?(_ sender: String, _ input: SongArchive, _ base: SongArchive) {
    guard input.version == 2, input.active == nil, input.valid else { return nil }
    var result = base
    var changes = [String]()
    func describe(_ s: Song) -> String {
      "\(s.name) · \(s.bpm) BPM · \(s.meter)\(s.dotted ? " con puntillo" : "") · sonido \(s.sound + 1)"
    }
    for s in input.songs {
      if let i = result.songs.firstIndex(where: { $0.id == s.id }) {
        if result.songs[i] == s { continue }
        changes.append(describe(result.songs[i]) + " → " + describe(s))
        result.songs[i] = s
      } else {
        changes.append("+ " + describe(s))
        result.songs.append(s)
      }
    }
    let names = Dictionary(uniqueKeysWithValues: result.songs.map { ($0.id, $0.name) })
    for list in input.sets ?? [] {
      let old = base.sets?.first { $0.id == list.id }
      if old == list { continue }
      var lists = result.sets ?? []
      if let i = lists.firstIndex(where: { $0.id == list.id }) { lists[i] = list } else { lists.append(list) }
      result.sets = lists
      changes.append((old.map { "Reemplazar repertorio " + $0.name + " → " } ?? "+ Repertorio ") + list.name + " · " + list.ids.compactMap { names[$0] }.joined(separator: " / "))
    }
    guard !changes.isEmpty, result.valid else { return nil }
    self.sender = sender
    before = base
    after = result
    lines = changes
  }
}

extension LiveHost {
  func inbox() {
    struct Item: Encodable { let id, author: String; let lines: [String] }
    struct Inbox: Encodable { let v = 1, type = "inbox"; let proposals: [Item] }
    guard state.readOnly != true else { return }
    let items = proposals.map { Item(id: $0.id, author: String($0.sender.prefix(10)), lines: $0.lines) }
    guard let data = try? JSONEncoder().encode(Inbox(proposals: items)) else { return }
    for peer in peers.values where config.roles?[peer.id]?.role == "admin" {
      peer.ws.send(String(decoding: data, as: UTF8.self))
    }
  }
  func result(_ sender: String, _ status: String) {
    for peer in peers.values where peer.id == sender {
      peer.ws.send(#"{"v":1,"type":"proposalResult","status":"\#(status)"}"#)
    }
  }
  func submit(_ c: Command, _ sender: String) -> Bool {
    guard !state.protectedLibrary, proposals.count < 8, !proposals.contains(where: { $0.sender == sender }),
      let input = c.archive, let p = Proposal(sender, input, state.archive) else { return false }
    proposals.append(p)
    result(sender, "pending")
    inbox()
    return true
  }
  func review(_ id: String?, _ value: Int?, _ ws: WebSocket? = nil) -> Bool {
    guard !state.protectedLibrary, config.managed == true, let value, (0...1).contains(value),
      let p = proposals.first(where: { $0.id == id }) else { return false }
    if value == 1 {
      guard !state.playing, config.roles?[p.sender]?.permits("propose") == true,
        ws.map({ peers[ObjectIdentifier($0)]?.id }) != p.sender, p.before == state.archive else { return false }
      perform(Command(type: "review", archive: p.after), ws)
      guard state.archive == p.after else { return false }
    }
    proposals.removeAll { $0.id == p.id }
    result(p.sender, value == 1 ? "approved" : "rejected")
    inbox()
    return true
  }
}

struct ProposalView: View {
  @ObservedObject var host: LiveHost
  @Environment(\.dismiss) var dismiss
  @State private var error = ""
  var body: some View {
    VStack(alignment: .leading) {
      Text("Propuestas").font(.headline)
      if host.proposals.isEmpty { Text("Sin propuestas pendientes.") }
      ScrollView {
        ForEach(host.proposals) { p in
          VStack(alignment: .leading) {
            Text("Dispositivo " + p.sender.prefix(10)).bold()
            Text(p.lines.joined(separator: "\n")).textSelection(.enabled)
            HStack {
              Button("Rechazar") { _ = host.review(p.id, 0); error = "" }
              Button("Aprobar envío") {
                error = host.review(p.id, 1) ? "" : "Revisá los permisos y la biblioteca. Si cambiaron, pedí otro envío."
              }.disabled(host.state.playing)
            }.disabled(host.state.protectedLibrary)
            Divider()
          }.frame(maxWidth: .infinity, alignment: .leading)
        }
      }
      Text(host.state.protectedLibrary ? "Biblioteca protegida en vivo." : host.state.playing ? "Detené el click para aprobar." : error)
      Button("Cerrar") { dismiss() }
    }.padding().frame(width: 510, height: 440)
  }
}
