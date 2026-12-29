import AVFoundation
import UIKit
import UniformTypeIdentifiers
import WebKit

@main
final class App: UIResponder, UIApplicationDelegate {
  func application(_ application: UIApplication, configurationForConnecting session: UISceneSession,
                   options: UIScene.ConnectionOptions) -> UISceneConfiguration {
    let config = UISceneConfiguration(name: nil, sessionRole: session.role)
    config.delegateClass = Scene.self
    return config
  }
}

final class Scene: UIResponder, UIWindowSceneDelegate {
  var window: UIWindow?
  func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options: UIScene.ConnectionOptions) {
    guard let scene = scene as? UIWindowScene else { return }
    let window = UIWindow(windowScene: scene)
    window.rootViewController = PersonalController()
    self.window = window
    window.makeKeyAndVisible()
  }
  func sceneWillResignActive(_ scene: UIScene) {
    (window?.rootViewController as? PersonalController)?.stop()
  }
}

final class PersonalController: UIViewController, WKScriptMessageHandler, WKUIDelegate,
                                WKNavigationDelegate, UIDocumentPickerDelegate {
  private var remote: URLSessionWebSocketTask?
  private var connection = ""
  private func disconnect() {
    remote?.cancel(with: .goingAway, reason: nil)
    remote = nil
  }
  private func connect(_ origin: String, _ id: String) {
    stop()
    disconnect()
    connection = id
    guard origin.hasPrefix("https://"), let url = URL(string: "wss://" + origin.dropFirst(8) + "/ws") else {
      emit("remote", ["session": id, "event": "close"])
      return
    }
    var request = URLRequest(url: url, timeoutInterval: 10)
    request.setValue(origin, forHTTPHeaderField: "Origin")
    let task = URLSession.shared.webSocketTask(with: request)
    remote = task
    task.resume()
    Task { [weak self] in
      do {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
          task.sendPing { error in
            if let error { continuation.resume(throwing: error) } else { continuation.resume() }
          }
        }
        guard self?.remote === task else { return }
        self?.emit("remote", ["session": id, "event": "open"])
        while self?.remote === task {
          let frame = try await task.receive()
          guard self?.remote === task, case .string(let text) = frame else { break }
          self?.emit("remote", ["session": id, "event": "message", "text": text])
        }
      } catch {}
      if self?.remote === task {
        self?.disconnect()
        self?.emit("remote", ["session": id, "event": "close"])
      }
    }
  }

  private var web: WKWebView!
  private let session = AVAudioSession.sharedInstance()
  private var engine: AVAudioEngine?
  private var clock: Transport?
  private var timer: Timer?
  private var previous = 0
  private var selected: String?
  private var needsOutput = false
  private var importing = false
  private let storage = URL.applicationSupportDirectory.appending(path: "personal.json")
  private let page = Bundle.main.url(forResource: "index", withExtension: "html", subdirectory: "web")!

  override func viewDidLoad() {
    super.viewDidLoad()
    let config = WKWebViewConfiguration()
    config.userContentController.add(self, name: "clicklive")
    web = WKWebView(frame: .zero, configuration: config)
    web.uiDelegate = self
    web.navigationDelegate = self
    web.isOpaque = false
    view.backgroundColor = UIColor(red: 0.063, green: 0.071, blue: 0.078, alpha: 1)
    web.translatesAutoresizingMaskIntoConstraints = false
    view.addSubview(web)
    let safe = view.safeAreaLayoutGuide
    NSLayoutConstraint.activate([
      web.topAnchor.constraint(equalTo: safe.topAnchor), web.bottomAnchor.constraint(equalTo: safe.bottomAnchor),
      web.leadingAnchor.constraint(equalTo: safe.leadingAnchor), web.trailingAnchor.constraint(equalTo: safe.trailingAnchor)
    ])
    NotificationCenter.default.addObserver(self, selector: #selector(routeChanged),
      name: AVAudioSession.routeChangeNotification, object: session)
    NotificationCenter.default.addObserver(self, selector: #selector(interrupted),
      name: AVAudioSession.interruptionNotification, object: session)
    NotificationCenter.default.addObserver(self, selector: #selector(interrupted),
      name: AVAudioSession.mediaServicesWereResetNotification, object: session)
    load()
  }
  private func load() {
    web.loadFileURL(page, allowingReadAccessTo: page.deletingLastPathComponent())
  }
  func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { stop(); load() }
  func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
               decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
    let url = action.request.url
    decisionHandler(url?.isFileURL == true && url?.path == page.path ? .allow : .cancel)
  }
  func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String,
               initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (Bool) -> Void) {
    let alert = UIAlertController(title: "ClickLive", message: message, preferredStyle: .alert)
    alert.addAction(UIAlertAction(title: "Cancelar", style: .cancel) { _ in completionHandler(false) })
    alert.addAction(UIAlertAction(title: "Confirmar", style: .default) { _ in completionHandler(true) })
    present(alert, animated: true)
  }
  private func emit(_ type: String, _ fields: [String: Any] = [:]) {
    var event = fields
    event["type"] = type
    web.callAsyncJavaScript("window.clickLiveReceive?.(event)", arguments: ["event": event],
      in: nil, in: .page, completionHandler: nil)
  }
  private func status(_ message: String = "") {
    emit("status", ["playing": engine != nil, "ready": !needsOutput, "message": message])
  }
  func stop(_ message: String = "") {
    timer?.invalidate()
    timer = nil
    previous = 0
    if let engine {
      engine.stop()
      self.engine = nil
      clock = nil
      try? session.setActive(false, options: .notifyOthersOnDeactivation)
    }
    UIApplication.shared.isIdleTimerDisabled = false
    status(message)
  }
  private func lost() {
    needsOutput = true
    selected = nil
    stop("Cambió la salida. Elegí dónde escuchar el click.")
  }
  @objc private func interrupted() {
    DispatchQueue.main.async { if self.engine != nil { self.lost() } }
  }
  @objc private func routeChanged(_ note: Notification) {
    let reason = (note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? NSNumber)?.uintValue
    DispatchQueue.main.async {
      if reason == AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue ||
        (self.selected != nil && self.selected != self.session.currentRoute.outputs.first?.uid) {
        self.lost()
      }
    }
  }
  private func output() {
    guard engine == nil, let port = session.currentRoute.outputs.first else { return lost() }
    let alert = UIAlertController(title: "Salida de audio", message: "Para cambiarla usá el Centro de control de iOS.", preferredStyle: .alert)
    alert.addAction(UIAlertAction(title: "Usar " + port.portName, style: .default) { _ in
      guard self.session.currentRoute.outputs.first?.uid == port.uid else { return self.lost() }
      self.selected = port.uid
      self.needsOutput = false
      self.status()
    })
    alert.addAction(UIAlertAction(title: "Cancelar", style: .cancel))
    present(alert, animated: true)
  }
  private func audio(_ data: [String: Any], start: Bool) {
    guard let bpm = data["bpm"] as? Int, (20...300).contains(bpm),
          let beats = data["beats"] as? Int, (1...12).contains(beats),
          let sound = data["sound"] as? Int, (0...2).contains(sound),
          let volume = data["volume"] as? Int, (0...100).contains(volume),
          let dotted = data["dotted"] as? Bool else { return }
    if let clock { clock.set(true, bpm, beats, sound, volume, dotted: dotted); return }
    guard start, !needsOutput, view.window?.windowScene?.activationState == .foregroundActive else { return }
    do {
      try session.setCategory(.playback, mode: .default)
      try session.setActive(true)
      guard let port = session.currentRoute.outputs.first, selected == nil || selected == port.uid,
            session.sampleRate > 0, let format = AVAudioFormat(standardFormatWithSampleRate: session.sampleRate, channels: 1)
      else { try? session.setActive(false); return lost() }
      selected = port.uid
      let transport = Transport(Int(format.sampleRate))
      transport.set(true, bpm, beats, sound, volume, dotted: dotted)
      let source = AVAudioSourceNode(format: format) { _, _, frames, output in
        let samples = output.pointee.mBuffers.mData!.assumingMemoryBound(to: Float.self)
        transport.render(Int(frames)) { samples[$0] = $1 }
        return noErr
      }
      let engine = AVAudioEngine()
      engine.attach(source)
      engine.connect(source, to: engine.mainMixerNode, format: format)
      self.engine = engine
      self.clock = transport
      try engine.start()
      UIApplication.shared.isIdleTimerDisabled = true
      status()
      timer = Timer.scheduledTimer(withTimeInterval: 1.0/30, repeats: true) { [weak self] _ in
        DispatchQueue.main.async { self?.poll() }
      }
    } catch { try? session.setActive(false); lost() }
  }
  private func poll() {
    guard let clock else { return }
    guard engine?.isRunning == true else { return lost() }
    let pos = clock.position.load(ordering: .acquiring)
    if pos != previous {
      previous = pos
      emit("beat", ["beat": pos % 16, "activeBeats": pos / 16])
    }
  }

  func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
    guard message.frameInfo.isMainFrame, message.webView === web,
          let text = message.body as? String,
          let data = try? JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any],
          data["v"] as? Int == 1, let type = data["type"] as? String else { return }
    do {
      switch type {
      case "scan":
        guard presentedViewController == nil else { return }
        let scanner = QRScanner()
        scanner.modalPresentationStyle = .fullScreen
        scanner.complete = { [weak self] value, error in
          self?.emit("qr", ["url":value, "message":error])
        }
        present(scanner, animated:true)
      case "connect":
        if let origin = data["origin"] as? String, let id = data["session"] as? String { connect(origin, id) }
      case "network":
        if data["session"] as? String == connection, let text = data["text"] as? String, let task = remote {
          task.send(.string(text)) { error in
            if error != nil { task.cancel() }
          }
        }
      case "disconnect": disconnect()
      case "open":
        disconnect()
        stop()
        let json = FileManager.default.fileExists(atPath: storage.path) ? try String(contentsOf: storage, encoding: .utf8) : ""
        emit("loaded", ["json": json])
      case "save", "export":
        guard let json = data["json"] as? String else { return }
        if type == "export" {
          let url = URL.temporaryDirectory.appending(path: "ClickLive.json")
          try Data(json.utf8).write(to: url, options: .atomic)
          importing = false
          present(UIDocumentPickerViewController(forExporting: [url], asCopy: true), animated: true)
        } else {
          try FileManager.default.createDirectory(at: storage.deletingLastPathComponent(), withIntermediateDirectories: true)
          if data["backup"] as? Bool == true && FileManager.default.fileExists(atPath: storage.path) {
            try Data(contentsOf: storage).write(to: storage.appendingPathExtension("bak"), options: .atomic)
          }
          try Data(json.utf8).write(to: storage, options: .atomic)
          emit("saved", ["ok": true])
        }
      case "pick":
        guard engine == nil else { return }
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.json], asCopy: true)
        importing = true
        picker.delegate = self
        present(picker, animated: true)
      case "start", "update": audio(data, start: type == "start")
      case "stop": stop()
      case "output": output()
      default: break
      }
    } catch {
      if type == "save" { emit("saved", ["ok": false]) }
      else { emit("error", ["message": "No se pudo abrir o guardar la biblioteca."]) }
    }
  }
  func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
    guard importing, let url = urls.first else { return }
    if let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size <= 1_048_576,
       let json = try? String(contentsOf: url, encoding: .utf8) {
      emit("incoming", ["json": json])
    } else { emit("error", ["message":"Elegí un JSON válido de hasta 1 MB."]) }
  }
}

final class QRScanner: UIViewController, AVCaptureMetadataOutputObjectsDelegate {
  var complete: ((String,String) -> Void)?
  private let capture = AVCaptureSession()
  private let queue = DispatchQueue(label: "ClickLive.QR")
  private lazy var preview = AVCaptureVideoPreviewLayer(session: capture)
  private var done = false

  override func viewDidLoad() {
    super.viewDidLoad()
    view.backgroundColor = .black
    preview.videoGravity = .resizeAspectFill
    view.layer.addSublayer(preview)
    let cancel = UIButton(configuration: .filled())
    cancel.setTitle("Apuntá al QR de ClickLive · Cancelar", for: .normal)
    cancel.addAction(UIAction { [weak self] _ in self?.finish() }, for: .touchUpInside)
    cancel.translatesAutoresizingMaskIntoConstraints = false
    view.addSubview(cancel)
    NSLayoutConstraint.activate([
      cancel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
      cancel.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -24),
      cancel.widthAnchor.constraint(lessThanOrEqualTo: view.widthAnchor, constant: -24)
    ])
  }
  override func viewDidLayoutSubviews() {
    super.viewDidLayoutSubviews()
    preview.frame = view.bounds
  }
  override func viewDidAppear(_ animated: Bool) {
    super.viewDidAppear(animated)
    AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
      DispatchQueue.main.async { self?.start(granted) }
    }
  }
  private func start(_ granted: Bool) {
    guard !done else { return }
    let output = AVCaptureMetadataOutput()
    guard granted, let camera = AVCaptureDevice.default(for: .video),
      let input = try? AVCaptureDeviceInput(device: camera), capture.canAddInput(input),
      capture.canAddOutput(output) else {
      finish(error:"No se pudo usar la cámara. Revisá el permiso o ingresá la dirección.")
      return
    }
    capture.addInput(input)
    capture.addOutput(output)
    output.setMetadataObjectsDelegate(self, queue: .main)
    guard output.availableMetadataObjectTypes.contains(.qr) else {
      finish(error:"Ingresá la dirección de ClickLive.")
      return
    }
    output.metadataObjectTypes = [.qr]
    queue.async { [capture] in capture.startRunning() }
  }
  func metadataOutput(_ output: AVCaptureMetadataOutput, didOutput objects: [AVMetadataObject], from connection: AVCaptureConnection) {
    if let code = objects.first as? AVMetadataMachineReadableCodeObject, let url = code.stringValue {
      finish(url)
    }
  }
  private func finish(_ url:String = "", error:String = "") {
    guard !done else { return }
    done = true
    queue.async { [capture] in capture.stopRunning() }
    dismiss(animated:true) { [complete] in complete?(url,error) }
  }
}
