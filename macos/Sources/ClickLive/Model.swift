import Foundation

let meters = ["2/4", "3/4", "4/4", "5/4", "6/8", "7/8", "9/8", "12/8"]
struct Song: Codable, Identifiable, Equatable {
  var id = "", name = "", bpm = 120, meter = "4/4", dotted = false, sound = 0
  var beats: Int { (Int(meter.split(separator: "/").first ?? "") ?? 4) / (dotted ? 3 : 1) }
  var valid: Bool {
    meters.contains(meter) && (20...300).contains(bpm) && (0...2).contains(sound)
      && (!dotted || ["6/8", "9/8", "12/8"].contains(meter))
  }
}
struct Setlist: Codable, Equatable, Identifiable {
  var id: String
  var name: String
  var ids: [String]
  func valid(_ library: Set<String>) -> Bool {
    UUID(uuidString: id) != nil && !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
      && name.utf8.count <= 160 && Set(ids).count == ids.count && Set(ids).isSubset(of: library)
  }
}
struct SongArchive: Codable, Equatable {
  var version = 1
  var songs: [Song]
  var sets: [Setlist]?
  var active: String?
  var validSets: Bool {
    let lists = sets ?? []
    let ids = Set(songs.map(\.id))
    return lists.count <= 32 && Set(lists.map(\.id)).count == lists.count
      && lists.allSatisfy { $0.valid(ids) } && (active == nil || lists.contains { $0.id == active })
  }
  var valid: Bool {
    ((version == 1 && sets == nil && active == nil) || version == 2) && validSets
      && songs.count <= 500 && Set(songs.map(\.id)).count == songs.count
      && songs.allSatisfy {
        UUID(uuidString: $0.id) != nil && $0.valid
          && !$0.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
          && $0.name.utf8.count <= 160
      }
  }
  func write(_ file: URL) throws {
    try JSONEncoder().encode(self).write(to: file, options: .atomic)
  }
}
struct Snapshot: Codable {
  var v = 1, type = "state", current = Song(), songs: [Song] = [], volume = 50
  var sets: [Setlist]?
  var active: String?
  var event: Setlist? { sets?.first { $0.id == active } }
  var queue: [Song] {
    guard let event else { return songs }
    let lookup = Dictionary(uniqueKeysWithValues: songs.map { ($0.id, $0) })
    return event.ids.compactMap { lookup[$0] }
  }
  var archive: SongArchive { SongArchive(version: 2, songs: songs, sets: sets, active: active) }
  var activeBeats: Int?
  var readOnly: Bool?
  var live: Bool?, hostOnly: Bool?
  var protectedLibrary: Bool { live == true }
  var playing = false, beat = 0, ready = false
  mutating func apply(_ c: Command) throws {
    guard c.v == 1, !(protectedLibrary && c.editsLibrary) else { throw Invalid.command }
    var s = current
    let i = songs.firstIndex { $0.id == c.id }
    switch c.type {
    case "chooseSet":
      guard let id = c.id, id.isEmpty || sets?.contains(where: { $0.id == id }) == true else {
        throw Invalid.command
      }
      active = id.isEmpty ? nil : id
    case "saveSet":
      guard let id = c.id, let name = c.name, let ids = c.ids else { throw Invalid.command }
      let list = Setlist(
        id: id.isEmpty ? UUID().uuidString : id,
        name: name.trimmingCharacters(in: .whitespacesAndNewlines), ids: ids)
      guard list.valid(Set(songs.map(\.id))) else { throw Invalid.command }
      var lists = sets ?? []
      if id.isEmpty && lists.count < 32 {
        lists.append(list)
      } else if let j = lists.firstIndex(where: { $0.id == id }) {
        lists[j] = list
      } else {
        throw Invalid.command
      }
      sets = lists
      active = list.id
    case "deleteSet":
      guard let j = sets?.firstIndex(where: { $0.id == c.id }) else { throw Invalid.command }
      sets?.remove(at: j)
      if active == c.id { active = nil }
    case "move", "reorder":
      if let j = sets?.firstIndex(where: { $0.id == active }), var list = event {
        guard let from = list.ids.firstIndex(where: { $0 == c.id }) else { throw Invalid.command }
        let to: Int
        if c.type == "move", let d = c.value, [-1, 1].contains(d) {
          to = from + d
        } else if c.type == "reorder", let k = list.ids.firstIndex(where: { $0 == c.target }) {
          to = k
        } else {
          throw Invalid.command
        }
        guard list.ids.indices.contains(to) else { throw Invalid.command }
        let moved = list.ids.remove(at: from)
        list.ids.insert(moved, at: to)
        sets?[j] = list
      } else {
        guard let i else { throw Invalid.command }
        let to: Int
        if c.type == "move", let d = c.value, [-1, 1].contains(d) {
          to = i + d
        } else if c.type == "reorder", let k = songs.firstIndex(where: { $0.id == c.target }) {
          to = k
        } else {
          throw Invalid.command
        }
        guard songs.indices.contains(to) else { throw Invalid.command }
        let moved = songs.remove(at: i)
        songs.insert(moved, at: to)
      }
    case "state": return
    case "start":
      guard ready else { throw Invalid.audio }
      playing = true
    case "stop":
      playing = false
      beat = 0
    case "bpm":
      guard let n = c.value else { throw Invalid.command }
      s.bpm = n
    case "step":
      guard let n = c.value, [-5, -1, 1, 5].contains(n) else { throw Invalid.command }
      s.bpm = min(300, max(20, s.bpm + n))
    case "meter":
      guard let m = c.meter, let d = c.dotted else { throw Invalid.command }
      s.meter = m
      s.dotted = d
    case "sound":
      guard let n = c.value else { throw Invalid.command }
      s.sound = n
    case "volume":
      guard let n = c.value, (0...100).contains(n) else { throw Invalid.command }
      volume = n
    case "select":
      guard let i else { throw Invalid.command }
      playing = false
      beat = 0
      s = songs[i]
    case "save":
      guard let name = c.name?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty,
        name.utf8.count <= 160
      else { throw Invalid.command }
      if let draft = c.song {
        guard draft.valid, draft.id == c.id else { throw Invalid.command }
        s = draft
      }
      s.name = name
      if let i {
        s.id = songs[i].id
        songs[i] = s
      } else if c.id == "", songs.count < 500 {
        s.id = UUID().uuidString
        songs.append(s)
        if let j = sets?.firstIndex(where: { $0.id == active }) { sets?[j].ids.append(s.id) }
      } else {
        throw Invalid.command
      }
      if c.song != nil && s.id != current.id && (playing || i != nil) { return }
    case "delete":
      guard let i else { throw Invalid.command }
      songs.remove(at: i)
      for j in 0..<(sets?.count ?? 0) { sets?[j].ids.removeAll { $0 == c.id } }
      if s.id == c.id {
        s.id = ""
        s.name = ""
      }
    case "import", "review":
      guard !playing, let archive = c.archive, archive.valid else { throw Invalid.command }
      songs = archive.songs
      sets = archive.sets
      active = archive.active
      if c.type == "review" { return }
      if let match = songs.first(where: { $0.id == s.id }) {
        s = match
      } else {
        s.id = ""
        s.name = ""
      }
    default: throw Invalid.command
    }
    guard s.valid else { throw Invalid.command }
    current = s
    if !playing { activeBeats = nil }
  }
}
enum Invalid: Error { case command, audio }
struct Command: Codable {
  var v: Int? = 1
  var type: String
  var mobile: Bool?
  var token: String?, role: String?, edit: Bool?, order: Bool?, canLive: Bool?
  var ids: [String]?
  var archive: SongArchive?
  var target: String?
  var song: Song?
  var editsLibrary: Bool {
    ["review", "undo", "save", "move", "delete", "reorder", "import", "saveSet", "deleteSet"].contains(type)
  }
  var value: Int?, meter: String?, dotted: Bool?, id: String?, name: String?, pin: String?
}
struct Settings: Codable {
  var history: [Change]?
  var managed: Bool?, roles: [String: Grant]?
  var network: String?
  var remoteMode: String?, localName: String?
  var version = 1, device = "", channel = 0, port = 8080, pin = "", cert = "", key = "",
    state = Snapshot()
  static var file: URL {
    URL.applicationSupportDirectory.appending(path: "ClickLive/settings.json")
  }
  func save(to url: URL = file) throws {
    try FileManager.default.createDirectory(
      at: url.deletingLastPathComponent(), withIntermediateDirectories: true,
      attributes: [.posixPermissions: 0o700])
    var copy = self
    copy.state.live = nil
    copy.state.hostOnly = nil
    copy.state.playing = false
    copy.state.ready = false
    copy.state.activeBeats = nil
    copy.state.beat = 0
    try JSONEncoder().encode(copy).write(to: url, options: .atomic)
  }
  static func load(_ url: URL = file) throws -> Settings {
    guard FileManager.default.fileExists(atPath: url.path) else { return Settings(remoteMode: "auto") }
    let x = try JSONDecoder().decode(Self.self, from: Data(contentsOf: url))
    guard x.version == 1, x.state.archive.valid, x.state.current.valid,
      x.state.songs.allSatisfy({ $0.valid }),
      (0...100).contains(x.state.volume), (1...65535).contains(x.port)
    else { throw Invalid.command }
    return x
  }
}
