import SwiftUI

let sounds = ["Digital", "Woodblock", "Rimshot"]
extension Song {
  var compound: Bool { ["6/8", "9/8", "12/8"].contains(meter) }
  var unit: String { dotted ? "Negra con puntillo" : meter.hasSuffix("8") ? "Corchea" : "Negra" }
}
struct LibraryPanel: View {
  @ObservedObject var h: LiveHost
  @State private var over: String?
  @State private var search = ""
  @State private var draft: Song?
  var current: Song { h.state.current }
  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack {
        Text("Canciones").font(.title2.bold())
        Text("\(h.state.queue.count)").foregroundStyle(.secondary)
        Spacer()
        ArchiveMenu(h: h)
        Button {
          var copy = current
          copy.id = ""
          copy.name = ""
          draft = copy
        } label: {
          Label("Nueva", systemImage: "plus")
        }.buttonStyle(.borderedProminent).tint(.mint).disabled(h.state.protectedLibrary)
      }
      Events(h: h).onChange(of: h.state.active) { search = "" }
      TextField("Buscar canción", text: $search).textFieldStyle(.roundedBorder).controlSize(.large)
      let songs = h.state.queue.filter {
        search.isEmpty || $0.name.localizedCaseInsensitiveContains(search)
      }
      if songs.isEmpty {
        ContentUnavailableView(
          search.isEmpty ? "Tu lista está vacía" : "Sin resultados", systemImage: "music.note.list",
          description: Text(
            search.isEmpty
              ? h.state.protectedLibrary ? "Biblioteca protegida en vivo." : "Usá Editar para agregar canciones al evento o Nueva para crear una canción."
              : "Probá con otro nombre."))
      } else {
        ScrollView {
          LazyVStack(spacing: 6) {
            ForEach(songs) { song in
              let selected = song.id == current.id
              HStack(spacing: 8) {
                if !h.state.protectedLibrary { Image(systemName: "line.3.horizontal").foregroundStyle(.secondary).frame(
                  width: 22, height: 32
                ).contentShape(Rectangle()).draggable(song.id).help("Arrastrar para ordenar") }
                Button {
                  h.perform(Command(type: "select", id: song.id))
                } label: {
                  HStack {
                    Image(systemName: selected ? "checkmark.circle.fill" : "music.note")
                      .foregroundStyle(selected ? Color.mint : .secondary).frame(width: 20)
                    VStack(alignment: .leading, spacing: 4) {
                      Text(song.name).font(.headline).lineLimit(1)
                      Text("\(song.meter) · \(song.unit) · \(sounds[song.sound])").font(.caption)
                        .foregroundStyle(.secondary)
                    }
                    Spacer()
                    VStack(spacing: 0) {
                      Text("\(song.bpm)").font(.title3.monospacedDigit().bold())
                      Text("BPM").font(.system(size: 9, weight: .medium)).foregroundStyle(
                        .secondary)
                    }
                  }.contentShape(Rectangle())
                }.buttonStyle(.plain).help("Cargar y detener el click")
                if !h.state.protectedLibrary {
                Button {
                  draft = selected ? current : song
                } label: {
                  Image(systemName: "pencil").frame(width: 22, height: 24)
                }.help("Editar canción")
                Menu {
                  Button("Subir") { h.perform(Command(type: "move", value: -1, id: song.id)) }
                    .disabled(song.id == h.state.queue.first?.id)
                  Button("Bajar") { h.perform(Command(type: "move", value: 1, id: song.id)) }
                    .disabled(song.id == h.state.queue.last?.id)
                } label: {
                  Image(systemName: "ellipsis")
                }.menuStyle(.borderlessButton).frame(width: 30)
                }
              }.padding(11).background(
                selected
                  ? Color(red: 0.08, green: 0.21, blue: 0.18)
                  : Color(red: 0.115, green: 0.135, blue: 0.155),
                in: RoundedRectangle(cornerRadius: 10)
              )
              .overlay(
                RoundedRectangle(cornerRadius: 10).stroke(
                  over == song.id ? Color.mint : .clear, lineWidth: 2)
              )
              .dropDestination(for: String.self) { ids, _ in
                guard !h.state.protectedLibrary, let id = ids.first, id != song.id,
                  h.state.songs.contains(where: { $0.id == id })
                else { return false }
                h.perform(Command(type: "reorder", target: song.id, id: id))
                return true
              } isTargeted: { active in
                if active { over = song.id } else if over == song.id { over = nil }
              }
            }
          }
        }
      }
      if !h.state.protectedLibrary, let saved = h.state.songs.first(where: { $0.id == current.id }), saved != current {
        Button("Guardar cambios de la canción activa") { draft = current }.tint(.mint)
      }
    }.sheet(item: $draft) { song in SongEditor(h: h, song: song) }
  }
}
struct SongEditor: View {
  @ObservedObject var h: LiveHost
  @State var song: Song
  @State private var confirm = false
  @Environment(\.dismiss) var dismiss
  var body: some View {
    VStack(alignment: .leading, spacing: 16) {
      Text(song.id.isEmpty ? "Nueva canción" : "Editar canción").font(.title2.bold())
      Form {
        TextField("Nombre", text: $song.name)
        HStack {
          TextField(song.dotted ? "BPM de corchea" : "BPM", value: $song.bpm, format: .number)
          Stepper("BPM", value: $song.bpm, in: 20...300).labelsHidden()
        }
        Picker("Compás", selection: $song.meter) { ForEach(meters, id: \.self) { Text($0) } }
          .onChange(of: song.meter) { song.dotted = false }
        if song.compound {
          Picker("Pulso", selection: $song.dotted) {
            Text("Corchea").tag(false)
            Text("Negra con puntillo").tag(true)
          }
        }
        Picker("Sonido", selection: $song.sound) {
          ForEach(sounds.indices, id: \.self) { i in Text(sounds[i]).tag(i) }
        }
      }.controlSize(.large)
      HStack {
        if !h.state.protectedLibrary && !song.id.isEmpty {
          Button("Eliminar", role: .destructive) { confirm = true }.alert(
            "¿Eliminar la canción de la biblioteca y de todos los repertorios?",
            isPresented: $confirm
          ) {
            Button("Eliminar", role: .destructive) {
              h.perform(Command(type: "delete", id: song.id))
              dismiss()
            }
            Button("Cancelar", role: .cancel) {}
          }
        }
        Spacer()
        Button("Cancelar") { dismiss() }.keyboardShortcut(.cancelAction)
        Button("Guardar") {
          h.perform(Command(type: "save", song: song, id: song.id, name: song.name))
          dismiss()
        }.keyboardShortcut(.defaultAction).disabled(
          h.state.protectedLibrary || !song.valid || song.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || song.name.utf8.count > 160)
      }
    }.padding(24).frame(width: 410)
  }
}
