import AVFoundation
import Combine
import NIOSSL
import Vapor

func localIP() -> String {
  var head: UnsafeMutablePointer<ifaddrs>?
  guard getifaddrs(&head) == 0 else { return "127.0.0.1" }
  defer { freeifaddrs(head) }
  var p = head
  while let i = p?.pointee {
    p = i.ifa_next
    guard let a = i.ifa_addr, a.pointee.sa_family == AF_INET,
      String(cString: i.ifa_name).hasPrefix("en")
    else { continue }
    var buf = [CChar](repeating: 0, count: 128)
    if getnameinfo(a, socklen_t(a.pointee.sa_len), &buf, 128, nil, 0, NI_NUMERICHOST) == 0 {
      let ip = String(cString: buf)
      if ip.hasPrefix("10.") || ip.hasPrefix("192.168.")
        || (ip.hasPrefix("172.") && (16...31).contains(Int(ip.split(separator: ".")[1]) ?? 0))
      {
        return ip
      }
    }
  }
  return "127.0.0.1"
}
final class LiveHost: ObservableObject {
  @Published var config = Settings()
  @Published var devices = Device.list()
  @Published var message = ""
  @Published var address = ""
  @Published var clients = 0
  var audio: Audio?
  var server: Application?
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
    serve()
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
  func perform(_ c: Command, _ ws: WebSocket? = nil) {
    do {
      var next = config
      try next.state.apply(c)
      if c.editsLibrary {
        do {
          if !state.songs.isEmpty || !(state.sets ?? []).isEmpty {
            let archive = state.archive
            try archive.write(storage.appendingPathExtension("songs.json"))
            if c.type == "import" {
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
      if let ws { reject(ws) } else { message = "Verificá los valores y la salida de audio" }
    }
  }
  func json() -> String {
    String(decoding: (try? JSONEncoder().encode(state)) ?? Data(), as: UTF8.self)
  }
  func broadcast(_ text: String) { for ws in sessions.values { ws.send(text) } }
  func revoke() {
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
    if sessions[id] == nil {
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
      sessions[id] = ws
      clients = sessions.count
    } else if c.type != "state" {
      perform(c, ws)
      return
    }
    ws.send(json())
  }
  func serve(ip: String = localIP(), root: String? = nil) {
    let port = config.port
    let cert = config.cert
    let key = config.key
    let url = "\(cert.isEmpty ? "http":"https")://\(ip):\(port)"
    let path = root ?? Bundle.main.resourceURL!.appending(path: "web").path
    Task.detached { [self] in
      do {
        var env = Environment.production
        env.arguments = ["ClickLive", "serve"]
        let app = try await Application.make(env)
        do {
          app.http.server.configuration.hostname = ip
          app.http.server.configuration.port = port
          if !cert.isEmpty || !key.isEmpty {
            let chain = try NIOSSLCertificate.fromPEMFile(cert)
            let pk = try NIOSSLPrivateKey(file: key, format: .pem)
            app.http.server.configuration.tlsConfiguration = .makeServerConfiguration(
              certificateChain: chain.map { .certificate($0) }, privateKey: .privateKey(pk))
          }
          app.middleware.use(FileMiddleware(publicDirectory: path, defaultFile: "index.html"))
          app.webSocket("ws", maxFrameSize: 1_048_576) { req, ws in
            guard req.headers.first(name: .origin) == url else {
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
                self.clients = self.sessions.count
              }
            }
          }
          try await app.startup()
          await MainActor.run {
            self.server = app
            self.address = url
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
