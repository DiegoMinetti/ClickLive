import AVFoundation
import Combine
import NIOSSL
import Vapor

// Vapor does not infer a MIME type for the web app manifest.
private struct ManifestHeaders: AsyncMiddleware {
  func respond(to request: Request, chainingTo next: AsyncResponder) async throws -> Response {
    let response = try await next.respond(to: request)
    if request.url.path == "/manifest.webmanifest", response.status == .ok {
      response.headers.contentType = HTTPMediaType(type: "application", subType: "manifest+json")
    }
    return response
  }
}

struct NetworkChoice: Identifiable {
  let name: String
  let ip: String
  var id: String { "\(name) · \(ip)" }

  static func resolve(_ selection: String?, in choices: [NetworkChoice]) -> String? {
    guard let selection, !selection.isEmpty else {
      return choices.first { $0.name.hasPrefix("en") }?.ip ?? "127.0.0.1"
    }
    return choices.first { $0.id == selection }?.ip
  }
}

func networkChoices() -> [NetworkChoice] {
  var choices = [NetworkChoice]()
  var head: UnsafeMutablePointer<ifaddrs>?
  guard getifaddrs(&head) == 0 else { return [] }
  defer { freeifaddrs(head) }
  var p = head
  while let i = p?.pointee {
    p = i.ifa_next
    guard let a = i.ifa_addr, a.pointee.sa_family == AF_INET,
      i.ifa_flags & UInt32(IFF_UP | IFF_LOOPBACK) == UInt32(IFF_UP)
    else { continue }
    var buf = [CChar](repeating: 0, count: 128)
    if getnameinfo(a, socklen_t(a.pointee.sa_len), &buf, 128, nil, 0, NI_NUMERICHOST) == 0 {
      let ip = String(cString: buf)
      if ip.hasPrefix("10.") || ip.hasPrefix("192.168.")
        || (ip.hasPrefix("172.") && (16...31).contains(Int(ip.split(separator: ".")[1]) ?? 0))
      {
        choices.append(NetworkChoice(name: String(cString: i.ifa_name), ip: ip))
      }
    }
  }
  return choices
}
final class LiveHost: ObservableObject {
  @Published var config = Settings()
  @Published var devices = Device.list()
  @Published var message = ""
  @Published var networkError = ""
  @Published var address = ""
  @Published var namedAddress = ""
  @Published var publicRoot: Data?
  var advertisement: LocalName?
  @Published var clients = 0
  var audio: Audio?
  var server: Application?
  @Published var proposals = [Proposal]()
  @Published var peers: [ObjectIdentifier: (id: String, ws: WebSocket, mobile: Bool)] = [:]
  var sessions: [ObjectIdentifier: WebSocket] = [:]
  var attempts: [String: [Date]] = [:]
  var monitor: AnyCancellable?
  var storage = Settings.file
  var saveJob: DispatchWorkItem?
  var state: Snapshot { config.state }
  func boot() {
    do { config = try Settings.load() } catch {
      message = "Configuración inválida. Revisá settings.json"
      return
    }
    if !config.device.isEmpty { open(config.device, config.channel) }
    let choices = networkChoices()
    if let ip = NetworkChoice.resolve(config.network, in: choices) {
      let selected = choices.first { item in
        if let id = config.network, !id.isEmpty { return item.id == id }
        return item.name.hasPrefix("en") && item.ip == ip
      }
      serve(ip: ip, interface: selected?.name)
    } else {
      networkError = "Red no disponible. Elegí otra en Configuración."
    }
    var ticks = 0
    monitor = Timer.publish(every: 0.033, on: .main, in: .common).autoconnect().sink {
      [weak self] _ in
      guard let self else { return }
      ticks += 1
      if ticks % 30 == 0 {
        devices = Device.list()
        if let audio {
          if devices.contains(where: { $0.raw == audio.device.raw && $0.id == audio.device.id }) {
            do { try audio.validate() } catch {
              lost(error.localizedDescription + ". Reconectá la salida.")
            }
          } else {
            lost("Salida desconectada. Reconectá " + audio.device.name)
          }
        }
      }
      if state.playing, let pos = audio?.clock.position.load(ordering: .acquiring), pos > 0 {
        let n = pos % 16
        let count = pos / 16
        guard n != state.beat || count != state.activeBeats else { return }
        config.state.activeBeats = count
        config.state.beat = n
        broadcast("{\"v\":1,\"type\":\"beat\",\"beat\":\(n),\"activeBeats\":\(count)}")
      }
    }
  }
  func lost(_ reason: String) {
    audio = nil
    config.state.ready = false
    perform(Command(type: "stop"))
    message = reason
  }
  func open(_ id: String, _ channel: Int) {
    audio = nil
    config.device = id
    config.channel = channel
    devices = Device.list()
    guard let d = devices.first(where: { $0.id == id }) else {
      lost("Salida no disponible. Seleccioná un dispositivo.")
      return
    }
    do { audio = try Audio(d, channel) } catch {
      lost("\(d.name) · Canal \(channel + 1) · \(error.localizedDescription)")
      return
    }
    config.state.ready = true
    message = ""
    perform(Command(type: "stop"))
  }
  func persist() {
    do { try config.save(to: storage) } catch { message = "Error guardando configuración" }
  }
  // Session-only protection. Changing it must never reconfigure the audio clock.
  @discardableResult func setLive(_ enabled: Bool, hostOnly: Bool = false) -> Bool {
    guard state.protectedLibrary != enabled else { return false }
    if enabled {
      do {
        try FileManager.default.createDirectory(at: storage.deletingLastPathComponent(),
          withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        try state.archive.write(storage.appendingPathExtension("before-live.json"))
      } catch {
        message = "No se pudo guardar la copia previa. En vivo sigue desactivado."
        return false
      }
    }
    var next = config
    next.state.live = enabled
    next.state.hostOnly = enabled && (hostOnly || config.managed != true)
    config = next
    broadcast(json())
    return true
  }
  func perform(_ c: Command, _ ws: WebSocket? = nil) {
    if state.protectedLibrary && c.editsLibrary {
      message = "Biblioteca protegida en vivo."
      return
    }
    do {
      var next = config
      if c.editsLibrary {
        let author = ws.map { peers[ObjectIdentifier($0)].map { String($0.id.prefix(10)) } ?? "Control remoto" } ?? "Computadora"
        try next.editLibrary(c, author)
      } else { try next.state.apply(c) }
      if c.editsLibrary {
        do {
          if !state.songs.isEmpty || !(state.sets ?? []).isEmpty {
            let archive = state.archive
            try archive.write(storage.appendingPathExtension("songs.json"))
            if c.type == "import" || c.type == "review" {
              try archive.write(storage.appendingPathExtension("before-import.json"))
            }
          }
          try next.save(to: storage)
        } catch {
          message = "No se pudo guardar. La lista no cambió."
          ws?.send(#"{"v":1,"type":"error","message":"No se pudo guardar la lista"}"#)
          return
        }
      }
      config = next
      let s = state.current
      audio?.clock.set(state.playing, s.bpm, s.beats, s.sound, state.volume, dotted: s.dotted)
      broadcast(json())
      saveJob?.cancel()
      if c.editsLibrary { return }
      let job = DispatchWorkItem { [weak self] in self?.persist() }
      saveJob = job
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.2, execute: job)
    } catch {
      if c.type == "undo" {
        message = "Detené el click y verificá que no haya cambios posteriores o referencias faltantes."
        ws?.send(#"{"v":1,"type":"error","message":"No se pudo restaurar. Revisá la reproducción y los cambios posteriores."}"#)
      } else if let ws { reject(ws) } else { message = "Verificá los valores y la salida de audio" }
    }
  }
  func json() -> String {
    String(decoding: (try? JSONEncoder().encode(state)) ?? Data(), as: UTF8.self)
  }
  func broadcast(_ text: String) { for ws in sessions.values { ws.send(text) } }
  func revoke() {
    for (key, peer) in peers where sessions[key] == nil { _ = peer.ws.close() }
    proposals.removeAll()
    peers.removeAll()
    for ws in sessions.values { _ = ws.close() }
    sessions.removeAll()
    clients = 0
  }
  func reject(_ ws: WebSocket) {
    ws.send(#"{"v":1,"type":"error","message":"Comando o PIN inválido"}"#)
  }
  func receive(_ ws: WebSocket, _ text: String, _ ip: String) {
    if text == #"{"v":1,"type":"ping"}"# {
      ws.send(#"{"v":1,"type":"pong"}"#)
      return
    }
    guard text.utf8.count <= (sessions[ObjectIdentifier(ws)] == nil ? 2048 : 1_048_576),
      let c = try? JSONDecoder().decode(Command.self, from: Data(text.utf8)), c.v == 1
    else {
      reject(ws)
      return
    }
    let id = ObjectIdentifier(ws)
    if peers[id] != nil && sessions[id] == nil { reject(ws); return }
    if sessions[id] == nil {
      if state.protectedLibrary && config.managed != true {
        ws.send(#"{"v":1,"type":"liveLocked"}"#)
        return
      }
      if !config.pin.isEmpty {
        guard c.type == "auth" else {
          ws.send(#"{"v":1,"type":"auth"}"#)
          return
        }
        attempts[ip] = attempts[ip, default: []].filter { $0.timeIntervalSinceNow > -60 }
        guard attempts[ip]!.count < 5, c.pin == config.pin else {
          if attempts[ip]!.count < 5 { attempts[ip]?.append(Date()) }
          reject(ws)
          return
        }
      } else if c.type != "state" {
        reject(ws)
        return
      }
      if config.managed == true {
        guard address.hasPrefix("https://"), let identity = RemoteDevice.identity(c.token) else {
          ws.send(#"{"v":1,"type":"error","message":"Usá HTTPS y actualizá el navegador"}"#)
          return
        }
        peers[id] = (identity, ws, c.mobile == true)
        refreshAccess(id)
        notifyAdmins()
        return
      }
      sessions[id] = ws
      clients = sessions.count
    } else if c.type != "state" {
      guard state.readOnly != true else {
        ws.send(#"{"v":1,"type":"error","message":"Solo lectura"}"#)
        return
      }
      if state.protectedLibrary && (c.editsLibrary || state.hostOnly == true || config.managed != true) {
        ws.send(#"{"v":1,"type":"error","message":"Control protegido en vivo"}"#)
        return
      }
      if ["live", "history", "undo", "propose", "review", "invite"].contains(c.type) && config.managed != true { reject(ws); return }
      if config.managed == true {
        guard let peer = peers[id], let role = config.roles?[peer.id],
          role.permits(c.type) else { reject(ws); return }
        if c.type == "invite" {
          guard let list = c.id, let targets = c.ids, invite(list, targets, from: peer.id) else {
            ws.send(#"{"v":1,"type":"error","message":"Revisá el repertorio y los celulares conectados."}"#)
            return
          }
          ws.send(#"{"v":1,"type":"invited"}"#)
          return
        }
        if c.type == "propose" || c.type == "review" {
          if !(c.type == "propose" ? submit(c, peer.id) : review(c.id, c.value, ws)) {
            ws.send(#"{"v":1,"type":"error","message":"Revisá si hay cambios nuevos, otro envío pendiente, permisos o cambios en la biblioteca."}"#)
          }
          return
        }
        if c.type == "live" {
          guard let value = c.value, (0...1).contains(value), setLive(value == 1) else {
            ws.send(#"{"v":1,"type":"error","message":"No se pudo cambiar el modo En vivo. Revisá el estado y la copia previa."}"#)
            return
          }
          return
        }
        if c.type == "history" {
          struct Response: Encodable {
            let v = 1, type = "history"
            let entries: [HistoryRow]
          }
          let response = Response(entries: (config.history ?? []).map(\.row))
          if let data = try? JSONEncoder().encode(response) { ws.send(String(decoding: data, as: UTF8.self)) }
          return
        }
        if c.type == "assign" {
          guard let target = c.id, target != peer.id, let value = c.role, assign(target, value, edit: c.edit ?? true, order: c.order ?? true, canLive: c.canLive == true)
          else { reject(ws); return }
          return
        }
      }
      perform(c, ws)
      return
    }
    ws.send(json())
  }
  func serve(ip: String, interface: String? = nil, root: String? = nil) {
    let port = config.port
    let cert = config.cert
    let key = config.key
    let mode = config.mode
    let host = config.hostname
    let directory = storage.deletingLastPathComponent()
    guard ["http", "auto", "pem"].contains(mode), Settings.validHost(host) else {
      networkError = "Revisá el modo y el nombre local."
      return
    }
    let scheme = mode == "http" ? "http" : "https"
    let suffix = port == (scheme == "http" ? 80 : 443) ? "" : ":\(port)"
    let url = "\(scheme)://\(ip)\(suffix)"
    let named = "\(scheme)://\(host)\(suffix)"
    let origins = mode == "pem" ? [url] : [url, named]
    let path = root ?? Bundle.main.resourceURL!.appending(path: "web").path
    Task.detached { [self] in
      do {
        var env = Environment.production
        env.arguments = ["ClickLive", "serve"]
        let app = try await Application.make(env)
        do {
          app.http.server.configuration.hostname = ip
          app.http.server.configuration.port = port
          let automatic = mode == "auto" ? try LocalTLS(directory: directory, host: host, ip: ip) : nil
          if let automatic {
            app.http.server.configuration.tlsConfiguration = try automatic.configuration()
          } else if mode == "pem" {
            let chain = try NIOSSLCertificate.fromPEMFile(cert)
            let pk = try NIOSSLPrivateKey(file: key, format: .pem)
            app.http.server.configuration.tlsConfiguration = .makeServerConfiguration(
              certificateChain: chain.map { .certificate($0) }, privateKey: .privateKey(pk))
          }
          app.middleware.use(ManifestHeaders())
          app.middleware.use(FileMiddleware(publicDirectory: path, defaultFile: "index.html"))
          app.webSocket("ws", maxFrameSize: 1_048_576) { req, ws in
            guard let origin = req.headers.first(name: .origin), origins.contains(origin),
              let authority = req.headers.first(name: .host), origin == "\(scheme)://\(authority.lowercased())"
            else {
              _ = ws.close()
              return
            }
            let peer = req.remoteAddress?.ipAddress ?? "unknown"
            ws.pingInterval = .seconds(10)
            ws.onText { socket, text in
              DispatchQueue.main.async { self.receive(socket, text, peer) }
            }
            ws.onClose.whenComplete { _ in
              DispatchQueue.main.async {
                self.sessions.removeValue(forKey: ObjectIdentifier(ws))
                if self.peers.removeValue(forKey: ObjectIdentifier(ws)) != nil { self.notifyAdmins() }
                self.clients = self.sessions.count
              }
            }
          }
          try await app.startup()
          await MainActor.run {
            self.server = app
            self.address = url
            self.publicRoot = automatic?.root
            if let interface, mode != "pem" {
              self.advertisement = LocalName(name: host, interface: interface, ip: ip) { [weak self] ok in
                self?.namedAddress = ok ? named : ""
              }
            }
          }
        } catch {
          try? await app.asyncShutdown()
          throw error
        }
      } catch {
        await MainActor.run {
          self.message = "Servidor no disponible. Revisá puerto y certificado."
        }
      }
    }
  }
}
