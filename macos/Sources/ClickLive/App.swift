import CoreImage.CIFilterBuiltins
import SwiftUI
import SystemConfiguration

final class Delegate: NSObject, NSApplicationDelegate {
  let host = LiveHost()
  func applicationDidFinishLaunching(_ notification: Notification) { host.boot() }
  func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
  func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
    if host.state.playing {
      let alert = NSAlert()
      alert.messageText = "¿Detener el click y salir?"
      alert.addButton(withTitle: "Cancelar")
      alert.addButton(withTitle: "Salir")
      if alert.runModal() != .alertSecondButtonReturn { return .terminateCancel }
    }
    host.persist()
    return .terminateNow
  }
}
@main struct ClickLive: App {
  @NSApplicationDelegateAdaptor(Delegate.self) var delegate
  var body: some Scene {
    Window("ClickLive", id: "main") {
      Panel(h: delegate.host).preferredColorScheme(.dark)
    }.windowResizability(.contentSize)
  }
}
struct Panel: View {
  @ObservedObject var h: LiveHost
  @State private var stage = false
  @State private var shortcuts = false
  @State var advanced = false
  @State var last: Date?
  var s: Song { h.state.current }
  var body: some View {
    Group {
      if stage {
        Stage(h: h, stage: $stage)
      } else {
        HStack(alignment: .top, spacing: 24) {
          VStack(spacing: 13) {
            HStack {
              if let image = Brand.logo {
                Image(nsImage: image).resizable().scaledToFit().frame(width: 116)
              } else {
                Text("ClickLive")
              }
              Button {
                shortcuts.toggle()
              } label: {
                Image(systemName: "keyboard")
              }.popover(isPresented: $shortcuts) {
                Text(
                  "Atajos de teclado\n\nEspacio     Iniciar o detener\n↑  ↓             Ajustar 1 BPM\n⇧ ↑  ⇧ ↓      Ajustar 5 BPM\n←  →           Canción anterior o siguiente\nT                Tap tempo\nE                Escenario"
                ).padding(20)
              }
              Spacer()
              Button {
                stage = true
              } label: {
                Label("Escenario", systemImage: "rectangle.expand.vertical")
              }
            }
            NavigationStrip(h: h)
            Text(s.name.isEmpty ? "Sin canción" : s.name).font(.title).lineLimit(1)
            TextField(
              "BPM",
              value: Binding(get: { s.bpm }, set: { h.perform(Command(type: "bpm", value: $0)) }),
              format: .number
            )
            .multilineTextAlignment(.center).font(
              .system(size: 76, weight: .bold, design: .rounded)
            )
            .textFieldStyle(
              .plain)
            HStack {
              ForEach([-5, -1, 1, 5], id: \.self) { n in
                Button(n > 0 ? "+\(n)" : "\(n)") { h.perform(Command(type: "step", value: n)) }
              }
              Button("Tap") {
                let now = Date()
                if let last {
                  let dt = now.timeIntervalSince(last)
                  if dt >= 0.2 && dt <= 3 {
                    h.perform(Command(type: "bpm", value: Int((60 / dt).rounded())))
                  }
                }
                last = now
              }
            }
            HStack(spacing: 4) {
              ForEach(meters, id: \.self) { m in
                Button(m) { h.perform(Command(type: "meter", meter: m, dotted: false)) }
                  .buttonStyle(.borderedProminent).tint(
                    s.meter == m ? Color.mint : Color.gray.opacity(0.3))
              }
            }
            .controlSize(.regular)
            let count = h.state.activeBeats ?? s.beats
            Text(
              count == s.beats
                ? s.dotted
                  ? "Corchea = \(s.bpm) BPM · Negra con puntillo = \(String(format:"%.1f",Double(s.bpm)/3))"
                  : "BPM · " + s.unit
                : "En curso: \(count) pulsos  →  \(s.meter) en el próximo compás"
            )
            .foregroundStyle(count == s.beats ? Color.secondary : .orange)
            if ["6/8", "9/8", "12/8"].contains(s.meter) {
              Toggle(
                "Negra con puntillo",
                isOn: Binding(
                  get: { s.dotted },
                  set: { h.perform(Command(type: "meter", meter: s.meter, dotted: $0)) }))
            }
            HStack {
              ForEach(1...count, id: \.self) { n in
                Circle().fill(h.state.beat == n ? Color.mint : Color.gray).frame(
                  width: 14, height: 14)
              }
            }
            Button {
              h.perform(Command(type: h.state.playing ? "stop" : "start"))
            } label: {
              Label(
                h.state.playing ? "Detener" : "Iniciar",
                systemImage: h.state.playing ? "stop.fill" : "play.fill"
              ).frame(maxWidth: .infinity)
            }
            .controlSize(.extraLarge).buttonStyle(.borderedProminent).tint(
              h.state.playing ? .red : .mint
            ).disabled(!h.state.ready)
            GroupBox { outputs.padding(8) }
            Text(h.message).foregroundStyle(.orange).textSelection(.enabled).fixedSize(
              horizontal: false, vertical: true)
          }.frame(width: 420)
          Divider()
          VStack(spacing: 14) {
            LibraryPanel(h: h)
            Divider()
            HStack(spacing: 16) {
              if !h.address.isEmpty { QR(url: h.namedAddress.isEmpty ? h.address : h.namedAddress) }
              VStack(alignment: .leading, spacing: 7) {
                Text(
                  h.state.protectedLibrary ? "En vivo · \(h.clients) conectados" : h.address.isEmpty
                    ? "Servidor inactivo" : "Control remoto · \(h.clients) conectados"
                ).font(.headline)
                if !h.namedAddress.isEmpty { Text(h.namedAddress).textSelection(.enabled) }
                Text(h.networkError.isEmpty ? h.address : h.networkError).textSelection(.enabled)
                Button("Configuración") { advanced = true }.sheet(isPresented: $advanced) {
                  Preferences(h: h, settings: h.config)
                }
              }
              Spacer()
            }
          }.frame(width: 390)
        }.padding(24).frame(height: 700).background(Color(red: 0.065, green: 0.075, blue: 0.085))
      }
    }.modifier(ShortcutMonitor(h: h, stage: $stage, last: $last))
  }
  var outputs: some View {
    VStack {
      Picker("Salida", selection: Binding(get: { h.config.device }, set: { h.open($0, 0) })) {
        Text("Seleccionar").tag("")
        ForEach(h.devices) { Text($0.name).tag($0.id) }
      }
      HStack {
        Picker(
          "Canal",
          selection: Binding(get: { h.config.channel }, set: { h.open(h.config.device, $0) })
        ) {
          ForEach(0..<(h.devices.first { $0.id == h.config.device }?.channels ?? 1), id: \.self) {
            Text("\($0+1)")
          }
        }
        Button("Reconectar") { h.open(h.config.device, h.config.channel) }
      }
      Picker(
        "Sonido",
        selection: Binding(get: { s.sound }, set: { h.perform(Command(type: "sound", value: $0)) })
      ) {
        Text("Digital").tag(0)
        Text("Woodblock").tag(1)
        Text("Rimshot").tag(2)
      }
      HStack {
        Slider(
          value: Binding(
            get: { Double(h.state.volume) },
            set: { h.perform(Command(type: "volume", value: Int($0))) }), in: 0...100
        ) { Text("Volumen") }
        Button("Probar") {
          h.audio?.clock.preview.store(true, ordering: .relaxed)
        }.disabled(!h.state.ready || h.state.playing)
      }
    }
  }
}
struct QR: View {
  let image: NSImage
  init(url: String) {
    let f = CIFilter.qrCodeGenerator()
    f.message = Data(url.utf8)
    let rep = NSCIImageRep(ciImage: f.outputImage!.transformed(by: .init(scaleX: 5, y: 5)))
    image = NSImage(size: rep.size)
    image.addRepresentation(rep)
  }
  var body: some View {
    Image(nsImage: image).interpolation(.none).resizable().frame(width: 90, height: 90).padding(
      12
    ).background(.white)
  }
}
struct Preferences: View {
  @ObservedObject var h: LiveHost
  @State var settings: Settings
  @State private var inviteOpen = false
  @State private var proposalsOpen = false
  @State private var historyOpen = false
  @State private var networks = networkChoices()
  @State private var interfaceNames: [String: String] = {
    var names = [String: String]()
    for item in SCNetworkInterfaceCopyAll() as? [SCNetworkInterface] ?? [] {
      if let name = SCNetworkInterfaceGetBSDName(item) as String? {
        names[name] = SCNetworkInterfaceGetLocalizedDisplayName(item) as String?
      }
    }
    return names
  }()
  @Environment(\.dismiss) var dismiss
  var body: some View {
    Form {
      Button(h.state.protectedLibrary ? "Salir del modo En vivo" : "Activar modo En vivo") {
        let enable = !h.state.protectedLibrary
        let prompt = NSAlert()
        prompt.messageText = enable ? "¿Activar el modo En vivo?" : "¿Volver a permitir cambios?"
        prompt.informativeText = enable
          ? "Se guardará una copia y se bloquearán las ediciones. " +
            (h.config.managed == true && h.state.readOnly != true
              ? "Administradores y directores podrán controlar el click."
              : "Solo esta computadora podrá controlar el click.")
          : "Se habilitará la edición según los permisos de cada dispositivo."
        let exclusive = NSButton(checkboxWithTitle: "Control solo desde esta computadora", target: nil, action: nil)
        if enable && h.config.managed == true && h.state.readOnly != true { prompt.accessoryView = exclusive }
        prompt.addButton(withTitle: enable ? "Activar" : "Salir del modo En vivo")
        prompt.addButton(withTitle: "Cancelar")
        if prompt.runModal() == .alertFirstButtonReturn, h.state.protectedLibrary != enable {
          if h.setLive(enable, hostOnly: exclusive.state == .on) { dismiss() }
          else {
            let failure = NSAlert()
            failure.messageText = h.message
            failure.runModal()
          }
        }
      }
      if h.config.managed == true {
        Button("Compartir repertorio") { inviteOpen = true }
          .disabled(h.state.protectedLibrary || h.state.readOnly == true)
          .sheet(isPresented: $inviteOpen) { InviteView(host: h) }
        Button("Propuestas (\(h.proposals.count))") { proposalsOpen = true }
          .sheet(isPresented: $proposalsOpen) { ProposalView(host: h) }
      }
      Button("Historial y papelera") { historyOpen = true }
        .sheet(isPresented: $historyOpen) { HistoryView(host: h) }
      Text("HTTP transmite el PIN sin cifrar. Usá HTTPS en redes compartidas.")
      SecureField("PIN · vacío para desactivar", text: $settings.pin)
      Toggle("Controles remotos en solo lectura", isOn: Binding(
        get: { settings.state.readOnly == true }, set: { settings.state.readOnly = $0 }))
      Toggle("Permisos por dispositivo · HTTPS", isOn: Binding(
        get: { settings.managed == true }, set: { settings.managed = $0 }))
      if settings.managed == true {
        Text("Verificá el código en el celular. Los permisos se aplican al elegirlos.")
        if settings.mode == "http" { Text("Elegí HTTPS y reiniciá ClickLive.") }
        if h.config.managed == true {
          ScrollView {
            VStack {
              ForEach(h.remotes) { remote in
                Picker((remote.online ? "● " : "○ ") + String(remote.id.prefix(10)), selection: Binding(
                  get: { remote.role }, set: { _ = h.assign(remote.id, $0) })) {
                  ForEach(RemoteDevice.roles.indices, id: \.self) { i in
                    Text(RemoteDevice.titles[i]).tag(RemoteDevice.roles[i])
                  }
                }
                if remote.role == "director" {
                  HStack {
                    Toggle("Editar", isOn: Binding(get: { remote.edit }, set: {
                      _ = h.assign(remote.id, remote.role, edit: $0, order: remote.order, canLive: remote.canLive)
                    }))
                    Toggle("Ordenar", isOn: Binding(get: { remote.order }, set: {
                      _ = h.assign(remote.id, remote.role, edit: remote.edit, order: $0, canLive: remote.canLive)
                    }))
                    Toggle("En vivo", isOn: Binding(get: { remote.canLive }, set: {
                      _ = h.assign(remote.id, remote.role, edit: remote.edit, order: remote.order, canLive: $0)
                    }))
                  }
                }
              }
              if h.remotes.isEmpty { Text("Esperando dispositivos…") }
            }
          }.frame(height: 105)
        }
      }
      Button("Revocar sesiones") { h.revoke() }
      Text("Reiniciá ClickLive para aplicar cambios de red, puerto o TLS.")
      Picker("Red del control remoto", selection: $settings.network) {
        Text("Automática").tag(nil as String?)
        ForEach(networks) { item in
          Text((interfaceNames[item.name].map { $0 + " · " } ?? "") + item.id).tag(Optional(item.id))
        }
        if let saved = settings.network, !networks.contains(where: { $0.id == saved }) {
          Text("No disponible · " + saved).tag(Optional(saved))
        }
      }
      Picker("Conexión", selection: Binding(get: { settings.mode }, set: { settings.remoteMode = $0 })) {
        Text("HTTPS automático").tag("auto")
        Text("HTTP sin cifrar").tag("http")
        Text("HTTPS con PEM").tag("pem")
      }
      TextField("Puerto", value: $settings.port, format: .number.grouping(.never))
      if settings.mode == "pem" {
        TextField("Certificado PEM", text: $settings.cert)
        TextField("Clave PEM", text: $settings.key)
      } else {
        TextField("Nombre local", text: Binding(get: { settings.hostname },
          set: { settings.localName = $0.lowercased() }))
        if !Settings.validHost(settings.hostname) { Text("Usá un nombre como clicklive.local.") }
      }
      if settings.mode == "auto" {
        Text("Instalá la raíz de esta computadora en cada celular de confianza. Disponible al iniciar HTTPS automático.")
          .font(.caption)
        Button("Exportar certificado raíz…") {
          guard let data = h.publicRoot else { return }
          let panel = NSSavePanel()
          panel.nameFieldStringValue = "ClickLive-CA.cer"
          if panel.runModal() == .OK, let url = panel.url {
            do { try data.write(to: url, options: .atomic) }
            catch { NSAlert(error: error).runModal() }
          }
        }.disabled(h.publicRoot == nil)
      }
      HStack {
        Button("Cancelar") { dismiss() }
        Button("Guardar") {
          if settings.mode == "pem" { settings.localName = h.config.localName }
          let readOnly = settings.state.readOnly
          settings.state = h.state
          settings.state.readOnly = readOnly
          settings.device = h.config.device
          settings.channel = h.config.channel
          settings.history = h.config.history
          settings.roles = h.config.roles
          h.config = settings
          h.revoke()
          h.persist()
          dismiss()
        }.disabled(
          (settings.managed == true && settings.mode == "http") || !(1...65535).contains(settings.port) || (settings.mode != "pem" && !Settings.validHost(settings.hostname))
            || (settings.mode == "pem" && (settings.cert.isEmpty || settings.key.isEmpty)))
      }
    }.padding().frame(width: 450)
  }
}

enum Brand {
  static let logo = Bundle.main.url(forResource: "logo", withExtension: "png").flatMap {
    NSImage(contentsOf: $0)
  }
}
