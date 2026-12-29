import SwiftUI
import UniformTypeIdentifiers

struct NavigationStrip: View {
  @ObservedObject var h: LiveHost
  var large = false
  var body: some View {
    let songs = h.state.queue
    let i = songs.firstIndex { $0.id == h.state.current.id } ?? -1
    HStack(spacing: 12) {
      ForEach([-1, 1], id: \.self) { step in
        let j = i + step
        let available = songs.indices.contains(j)
        Button {
          if available { h.perform(Command(type: "select", id: songs[j].id)) }
        } label: {
          VStack(alignment: .leading, spacing: 5) {
            Label(
              step < 0 ? "Anterior" : "Siguiente",
              systemImage: step < 0 ? "backward.end.fill" : "forward.end.fill"
            ).font(.caption).foregroundStyle(.secondary)
            Text(available ? songs[j].name : "—").lineLimit(1).font(
              large ? .title2.bold() : .headline)
          }.frame(maxWidth: .infinity, alignment: .leading).padding(large ? 14 : 5)
        }.disabled(!available).help("Cargar canción y detener el click")
      }
    }
  }
}
struct Stage: View {
  @ObservedObject var h: LiveHost
  @Binding var stage: Bool
  var body: some View {
    let s = h.state.current
    let count = h.state.activeBeats ?? s.beats
    VStack(spacing: 18) {
      HStack {
        Label(h.state.playing ? "En reproducción" : "En pausa", systemImage: "circle.fill")
          .foregroundStyle(h.state.playing ? Color.mint : .secondary)
        Spacer()
        if h.state.protectedLibrary { Text("En vivo").foregroundStyle(.mint) }
        Button("Salir de escenario") { stage = false }.keyboardShortcut(.escape, modifiers: [])
      }
      if let event = h.state.event { Text(event.name).foregroundStyle(.mint).lineLimit(1) }
      Text(s.name.isEmpty ? "Sin canción" : s.name).font(.system(size: 38, weight: .bold))
        .lineLimit(1).minimumScaleFactor(0.6)
      Text("\(s.bpm)").font(.system(size: 140, weight: .bold, design: .rounded).monospacedDigit())
      Text(
        "BPM · \(s.meter) · \(s.dotted ? "Negra con puntillo a "+String(format:"%.1f",Double(s.bpm)/3):s.unit)\(count==s.beats ? "":" · Cambio pendiente")"
      ).font(.title2)
      HStack(spacing: 12) {
        ForEach(1...count, id: \.self) { i in
          Capsule().fill(i == h.state.beat ? Color.mint : .white.opacity(i == 1 ? 0.4 : 0.15))
            .frame(height: 22)
        }
      }
      HStack(spacing: 12) {
        Button("−1") { h.perform(Command(type: "step", value: -1)) }
        Button {
          h.perform(Command(type: h.state.playing ? "stop" : "start"))
        } label: {
          Label(
            h.state.playing ? "Detener" : "Iniciar",
            systemImage: h.state.playing ? "stop.fill" : "play.fill"
          ).font(.largeTitle.bold()).frame(maxWidth: .infinity, minHeight: 72)
        }.buttonStyle(.borderedProminent).tint(h.state.playing ? .red : .mint).disabled(
          !h.state.ready)
        Button("+1") { h.perform(Command(type: "step", value: 1)) }
      }.controlSize(.extraLarge)
      if !h.state.ready {
        Text("Verificá la salida de audio en la pantalla principal").foregroundStyle(.orange)
      }
      NavigationStrip(h: h, large: true)
    }.padding(32).frame(width: 890, height: 670).background(Color.black)
  }
}

struct ArchiveMenu: View {
  @ObservedObject var h: LiveHost
  @State private var pending: SongArchive?
  @State private var error = false
  func read(_ file: URL) {
    do {
      guard let size = try file.resourceValues(forKeys: [.fileSizeKey]).fileSize, size <= 1_048_576
      else { throw Invalid.command }
      let archive = try JSONDecoder().decode(SongArchive.self, from: Data(contentsOf: file))
      guard archive.valid else { throw Invalid.command }
      pending = archive
    } catch { self.error = true }
  }
  var body: some View {
    Menu {
      Button("Exportar canciones…") {
        let p = NSSavePanel()
        p.allowedContentTypes = [.json]
        p.nameFieldStringValue = "ClickLive.json"
        if p.runModal() == .OK, let url = p.url {
          do { try h.state.archive.write(url) } catch { self.error = true }
        }
      }
      Button("Importar canciones…") {
        let p = NSOpenPanel()
        p.allowedContentTypes = [.json]
        p.allowsMultipleSelection = false
        if p.runModal() == .OK, let file = p.url { read(file) }
      }.disabled(h.state.playing || h.state.protectedLibrary)
      ForEach(["songs.json", "before-import.json", "before-live.json"], id: \.self) { ext in
        let file = h.storage.appendingPathExtension(ext)
        Button(
          ext == "before-live.json" ? "Restaurar copia previa al vivo…" : ext == "songs.json" ? "Restaurar última copia…" : "Restaurar lista previa a importar…"
        ) { read(file) }
        .disabled(h.state.playing || h.state.protectedLibrary || !FileManager.default.fileExists(atPath: file.path))
      }
    } label: {
      Image(systemName: "tray.and.arrow.down")
    }.menuStyle(.borderlessButton).frame(width: 38).help("Importar, exportar y restaurar canciones")
      .alert(
        "¿Reemplazar biblioteca y repertorios con \(pending?.songs.count ?? 0) canciones?",
        isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } }),
        presenting: pending
      ) { archive in
        Button("Reemplazar", role: .destructive) {
          h.perform(Command(type: "import", archive: archive))
        }
        Button("Cancelar", role: .cancel) {}
      } message: { _ in
        Text("Se conservará una copia de la lista actual en esta computadora.")
      }
      .alert("No se pudo leer o guardar el archivo de canciones.", isPresented: $error) {
        Button("Aceptar") {}
      }
  }
}
