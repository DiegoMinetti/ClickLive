import XCTest

@testable import ClickLive

final class Core: XCTestCase {
  func testOffline() throws {
    let root = URL(filePath: #filePath).deletingLastPathComponent().appending(
      path: "../../../shared/test-fixtures/meters.json")
    let meters = try JSONDecoder().decode([String: Int].self, from: Data(contentsOf: root))
    for (m, count) in meters {
      let t = Transport(48000)
      t.set(true, 137, count, 0, 100)
      for i in 0..<32 {
        let pos = (i * 2_880_000 + 136) / 137
        let next = ((i + 1) * 2_880_000 + 136) / 137
        var peak: Float = 0
        t.render(next - pos) { n, v in
          if n == 1 { XCTAssertNotEqual(v, 0) }
          peak = max(peak, abs(v))
        }
        XCTAssertEqual(t.position.load(ordering: .relaxed) % 16, i % count + 1)
        XCTAssertEqual(peak > 0.64, i % count == 0)
      }
      t.set(false, 120, 4, 0, 50)
      t.render(128) { _, _ in }
      XCTAssertEqual(t.position.load(ordering: .relaxed) % 16, 0)
      t.set(true, 120, 4, 0, 50)
      t.render(12000) { _, _ in }
      t.set(true, 240, 3, 0, 50)
      t.render(6001) { _, _ in }
      XCTAssertEqual(t.position.load(ordering: .relaxed) % 16, 2)
      XCTAssertEqual(t.count, 4)
      t.render(36000) { _, _ in }
      XCTAssertEqual(t.count, 3)
      if [6, 9, 12].contains(count) {
        XCTAssertEqual(Song(meter: m, dotted: true).beats, count / 3)
      }
    }
  }
  func testStorage() throws {
    var c = Settings()
    c.state.ready = true
    try c.state.apply(Command(type: "save", id: "", name: "Demo"))
    try c.state.apply(Command(type: "start"))
    let file = URL.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: file) }
    try c.save(to: file)
    let loaded = try Settings.load(file)
    XCTAssertFalse(loaded.state.playing)
    XCTAssertEqual(loaded.state.songs.first?.name, "Demo")
    XCTAssertThrowsError(try c.state.apply(Command(type: "bpm", value: 301)))
    try c.state.apply(Command(type: "select", id: c.state.current.id))
    XCTAssertFalse(c.state.playing)
  }
}

extension Core {
  @MainActor func testRemote() async throws {
    let h = LiveHost()
    h.storage = URL.temporaryDirectory.appending(path: UUID().uuidString)
    h.config.pin = "1234"
    h.config.port = 18438
    let web = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../../web")
      .standardizedFileURL
    h.serve(ip: "127.0.0.1", root: web.appending(path: "dist").path)
    for _ in 0..<100 where h.address.isEmpty { try await Task.sleep(for: .milliseconds(50)) }
    XCTAssertFalse(h.address.isEmpty)
    let p = Process()
    p.executableURL = URL(filePath: "/usr/bin/env")
    p.arguments = ["node", web.appending(path: "check.mjs").path]
    try p.run()
    while p.isRunning { try await Task.sleep(for: .milliseconds(100)) }
    XCTAssertEqual(p.terminationStatus, 0)
    try await h.server?.asyncShutdown()
    h.saveJob?.cancel()
    try? FileManager.default.removeItem(at: h.storage)
    for ext in ["songs.json", "before-import.json"] {
      try? FileManager.default.removeItem(at: h.storage.appendingPathExtension(ext))
    }
  }
}

extension Core {
  func testLiveMeterSequence() throws {
    let t = Transport(48000)
    var s = Snapshot()
    s.ready = true
    try s.apply(Command(type: "start"))
    func pulse(_ count: Int, _ beat: Int) {
      t.set(
        s.playing, s.current.bpm, s.current.beats, s.current.sound, s.volume,
        dotted: s.current.dotted)
      t.render(count == 2 ? 72000 : 24000) { _, _ in }
      XCTAssertEqual(t.position.load(ordering: .relaxed), count * 16 + beat)
      XCTAssertEqual(t.voice, beat == 1 ? 1 : 0)
      XCTAssertEqual(t.generation, 1)
    }
    pulse(4, 1)
    pulse(4, 2)
    try s.apply(Command(type: "meter", meter: "3/4", dotted: false))
    pulse(4, 3)
    pulse(4, 4)
    pulse(3, 1)
    pulse(3, 2)
    try s.apply(Command(type: "meter", meter: "6/8", dotted: true))
    pulse(3, 3)
    pulse(2, 1)
    pulse(2, 2)
    pulse(2, 1)
  }
  func testIndependentEdit() throws {
    var c = Settings()
    c.state.ready = true
    try c.state.apply(Command(type: "save", id: "", name: "A"))
    var edit = c.state.current
    try c.state.apply(Command(type: "save", id: "", name: "B"))
    try c.state.apply(Command(type: "start"))
    edit.bpm = 145
    edit.meter = "9/8"
    edit.dotted = true
    edit.sound = 2
    try c.state.apply(Command(type: "save", song: edit, id: edit.id, name: "A"))
    XCTAssertEqual(c.state.current.name, "B")
    XCTAssertTrue(c.state.playing)
    let file = URL.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: file) }
    try c.save(to: file)
    let copy = try Settings.load(file)
    XCTAssertEqual(copy.state.songs.first, edit)
    XCTAssertFalse(copy.state.playing)
  }
}
extension Core {
  func testDottedDuration() {
    for beats in [6, 9, 12] {
      for dotted in [false, true] {
        let t = Transport(48000)
        t.set(true, 120, dotted ? beats / 3 : beats, 0, 100, dotted: dotted)
        var attacks: [Int] = []
        t.render(24000 * beats + 2) { n, v in if v != 0 && t.sample == 2 { attacks.append(n - 1) } }
        XCTAssertEqual(
          attacks, Array(stride(from: 0, through: 24000 * beats, by: dotted ? 72000 : 24000)))
      }
    }
  }
}

extension Core {
  @MainActor func testBackupsAndReorder() throws {
    let h = LiveHost()
    let dir = URL.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: dir) }
    h.storage = dir.appending(path: "settings.json")
    for name in ["A", "B", "C"] { h.perform(Command(type: "save", id: "", name: name)) }
    let songs = h.state.songs
    h.config.state.playing = true
    h.perform(Command(type: "reorder", target: songs[2].id, id: songs[0].id))
    XCTAssertEqual(h.state.songs.map(\.name), ["B", "C", "A"])
    XCTAssertTrue(h.state.playing)
    XCTAssertEqual(h.state.current, songs.last)
    let replace = Command(type: "import", archive: SongArchive(songs: [songs[1]]))
    XCTAssertThrowsError(try h.config.state.apply(replace))
    h.config.state.playing = false
    h.perform(replace)
    XCTAssertEqual(try Settings.load(h.storage).state.songs, [songs[1]])
    let copy = try Data(contentsOf: h.storage.appendingPathExtension("before-import.json"))
    let archive = try JSONDecoder().decode(SongArchive.self, from: copy)
    XCTAssertEqual(archive.songs.map(\.name), ["B", "C", "A"])
    h.perform(Command(type: "import", archive: archive))
    XCTAssertEqual(h.state.songs, archive.songs)
  }
}
extension Core {
  func testEvents() throws {
    var settings = Settings()
    for name in ["A", "B", "C"] {
      try settings.state.apply(Command(type: "save", id: "", name: name))
    }
    let file = URL.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: file) }
    try settings.save(to: file)
    var s = try Settings.load(file).state
    let ids = s.songs.map(\.id)
    try s.apply(Command(type: "saveSet", ids: [ids[2], ids[0]], id: "", name: "Viernes"))
    let friday = s.active
    try s.apply(Command(type: "saveSet", ids: [ids[0], ids[1]], id: "", name: "Sábado"))
    let saturday = s.active
    try s.apply(Command(type: "reorder", target: ids[0], id: ids[1]))
    XCTAssertEqual(s.queue.map(\.name), ["B", "A"])
    XCTAssertEqual(s.songs.map(\.id), ids)
    try s.apply(Command(type: "saveSet", ids: [ids[0]], id: saturday, name: "Sábado tarde"))
    XCTAssertEqual(s.songs.count, 3)
    try s.apply(Command(type: "save", id: ids[0], name: "Actualizada"))
    try s.apply(Command(type: "chooseSet", id: friday))
    XCTAssertEqual(s.queue.map(\.name), ["C", "Actualizada"])
    XCTAssertThrowsError(
      try s.apply(Command(type: "saveSet", ids: ["missing"], id: "", name: "Inválido")))
    try s.archive.write(file)
    let archive = try JSONDecoder().decode(SongArchive.self, from: Data(contentsOf: file))
    var restored = Snapshot()
    try restored.apply(Command(type: "import", archive: archive))
    XCTAssertEqual(restored.queue, s.queue)
    settings.state = restored
    try settings.save(to: file)
    XCTAssertEqual(try Settings.load(file).state.active, friday)
    try restored.apply(Command(type: "deleteSet", id: friday))
    XCTAssertEqual(restored.queue.count, 3)
    try restored.apply(Command(type: "delete", id: ids[0]))
    XCTAssertEqual(restored.sets?.first?.ids, [])
  }
}
