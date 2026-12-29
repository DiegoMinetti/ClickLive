import SwiftUI

struct Events: View {
  @ObservedObject var h: LiveHost
  @State private var draft: Setlist?
  var body: some View {
    HStack {
      Picker(
        "Repertorio",
        selection: Binding(
          get: { h.state.active ?? "" }, set: { h.perform(Command(type: "chooseSet", id: $0)) })
      ) {
        Text("Todas las canciones").tag("")
        ForEach(h.state.sets ?? []) { list in Text(list.name).tag(list.id) }
      }.labelsHidden().controlSize(.large)
      if !h.state.protectedLibrary, let event = h.state.event { Button("Editar") { draft = event } }
      Button("+ Repertorio") { draft = Setlist(id: "", name: "", ids: []) }.disabled(h.state.protectedLibrary)
    }.sheet(item: $draft) { item in EventEditor(h: h, list: item) }
  }
}
struct EventEditor: View {
  @ObservedObject var h: LiveHost
  @State var list: Setlist
  @State private var query = ""
  @State private var confirm = false
  @Environment(\.dismiss) var dismiss
  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      Text(list.id.isEmpty ? "Nuevo repertorio" : "Editar repertorio").font(.title2.bold())
      TextField("Nombre del evento", text: $list.name).controlSize(.large)
      Text(
        "Elegí canciones en el orden en que van a sonar. Quitar una de este evento conserva el original."
      ).foregroundStyle(.secondary)
      TextField("Buscar en la biblioteca", text: $query)
      List(
        h.state.songs.filter { query.isEmpty || $0.name.localizedCaseInsensitiveContains(query) }
      ) { song in
        Button {
          if let i = list.ids.firstIndex(of: song.id) {
            list.ids.remove(at: i)
          } else {
            list.ids.append(song.id)
          }
        } label: {
          HStack {
            if let i = list.ids.firstIndex(of: song.id) {
              Text("\(i+1)").foregroundStyle(.mint).frame(width: 24)
            } else {
              Image(systemName: "plus.circle").frame(width: 24)
            }
            Text(song.name).lineLimit(1)
            Spacer()
            Text("\(song.bpm) · \(song.meter)").foregroundStyle(.secondary)
          }.padding(.vertical, 5).contentShape(Rectangle())
        }.buttonStyle(.plain)
      }.frame(height: 280)
      HStack {
        if !h.state.protectedLibrary && !list.id.isEmpty {
          Button("Eliminar repertorio", role: .destructive) { confirm = true }
            .alert(
              "¿Eliminar este repertorio? Se conservarán las canciones.", isPresented: $confirm
            ) {
              Button("Eliminar", role: .destructive) {
                h.perform(Command(type: "deleteSet", id: list.id))
                dismiss()
              }
              Button("Cancelar", role: .cancel) {}
            }
        }
        Spacer()
        Button("Cancelar") { dismiss() }.keyboardShortcut(.cancelAction)
        Button("Guardar (\(list.ids.count))") {
          h.perform(Command(type: "saveSet", ids: list.ids, id: list.id, name: list.name))
          dismiss()
        }.keyboardShortcut(.defaultAction).disabled(
          h.state.protectedLibrary || list.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || list.name.utf8.count > 160)
      }
    }.padding(24).frame(width: 510)
  }
}

struct ShortcutMonitor: ViewModifier {
  @ObservedObject var h: LiveHost
  @Binding var stage: Bool
  @State var token: Any?
  @Binding var last: Date?
  func body(content: Content) -> some View {
    content.onAppear {
      guard token == nil else { return }
      token = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { e in
        guard let w = e.window, w.isMainWindow, w.attachedSheet == nil, NSApp.modalWindow == nil,
          w.sheetParent == nil,
          e.modifierFlags.intersection([.command, .control, .option]).isEmpty
        else { return e }
        if w.firstResponder is NSTextView {
          if e.keyCode == 53 {
            w.makeFirstResponder(nil)
            return nil
          }
          return e
        }
        let key = e.charactersIgnoringModifiers?.lowercased()
        if e.isARepeat && ![125, 126].contains(e.keyCode) { return e.keyCode == 49 ? nil : e }
        switch e.keyCode {
        case 49: h.perform(Command(type: h.state.playing ? "stop" : "start"))
        case 125, 126:
          h.perform(
            Command(
              type: "step",
              value: (e.keyCode == 126 ? 1 : -1) * (e.modifierFlags.contains(.shift) ? 5 : 1)))
        case 123, 124:
          let queue = h.state.queue
          let i =
            (queue.firstIndex { $0.id == h.state.current.id } ?? -1) + (e.keyCode == 124 ? 1 : -1)
          if queue.indices.contains(i) { h.perform(Command(type: "select", id: queue[i].id)) }
        default:
          if key == "e" {
            stage.toggle()
          } else if key == "t" {
            let now = Date()
            if let last {
              let dt = now.timeIntervalSince(last)
              if (0.2...3).contains(dt) {
                h.perform(Command(type: "bpm", value: Int((60 / dt).rounded())))
              }
            }
            last = now
          } else {
            return e
          }
        }
        return nil
      }
    }.onDisappear {
      if let token { NSEvent.removeMonitor(token) }
      token = nil
    }
  }
}
