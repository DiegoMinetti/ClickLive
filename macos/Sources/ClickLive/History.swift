import Foundation

struct HistoryRow: Codable, Identifiable {
  var id = UUID().uuidString
  var time = Int(Date().timeIntervalSince1970)
  var author: String
  var title: String
  var trash = false
  var done = false
}

// Only imports need the whole library. Song removals remember membership positions.
struct Change: Codable {
  var row: HistoryRow
  var oldSong: Song?, newSong: Song?
  var oldSet: Setlist?, newSet: Setlist?
  var position = 0
  var places: [String: Int] = [:]
  var beforeOrder: [String]?, afterOrder: [String]?
  var beforeImport: SongArchive?, afterImport: SongArchive?

  init?(_ c: Command, _ a: Snapshot, _ b: Snapshot, _ author: String) {
    row = HistoryRow(author: author, title: "")
    switch c.type {
    case "save", "delete":
      let id = c.id == "" ? b.songs.last?.id : c.id
      oldSong = a.songs.first { $0.id == id }
      newSong = b.songs.first { $0.id == id }
      guard oldSong != newSong, let song = newSong ?? oldSong else { return nil }
      row.trash = newSong == nil
      let action = row.trash ? "Eliminada" : oldSong == nil ? "Creada" : "Editada"
      row.title = "\(action) · \(song.name) · \(song.bpm) BPM · \(song.meter)"
      if let oldSong, newSong != nil {
        let sounds = ["Digital", "Woodblock", "Rimshot"]
        if oldSong.sound != song.sound { row.title += " · " + sounds[oldSong.sound] + " → " + sounds[song.sound] }
        if oldSong.dotted != song.dotted { row.title += song.dotted ? " · Con puntillo" : " · Sin puntillo" }
        row.title += " (antes: \(oldSong.name) · \(oldSong.bpm) BPM · \(oldSong.meter))"
      }
      if oldSong == nil || newSong == nil {
        let source = row.trash ? a : b
        position = source.songs.firstIndex { $0.id == id } ?? 0
        for list in source.sets ?? [] { places[list.id] = list.ids.firstIndex(of: song.id) }
      }
    case "saveSet", "deleteSet":
      let id = c.id == "" ? b.active : c.id
      oldSet = a.sets?.first { $0.id == id }
      newSet = b.sets?.first { $0.id == id }
      guard oldSet != newSet, let list = newSet ?? oldSet else { return nil }
      position = a.sets?.firstIndex { $0.id == id } ?? 0
      row.trash = newSet == nil
      let action = row.trash ? "eliminado" : oldSet == nil ? "creado" : "editado"
      row.title = "Repertorio \(action) · \(list.name)"
      if let oldSet, oldSet.name != list.name { row.title += " (antes: " + oldSet.name + ")" }
    case "move", "reorder":
      row.title = "Orden · " + (a.event?.name ?? "Todas las canciones")
      if let moved = a.songs.first(where: { $0.id == c.id }) { row.title += " · " + moved.name }
      if let event = a.event {
        oldSet = event
        newSet = b.event
        if oldSet == newSet { return nil }
      } else {
        beforeOrder = a.songs.map(\.id)
        afterOrder = b.songs.map(\.id)
        if beforeOrder == afterOrder { return nil }
      }
    case "import", "review":
      guard a.archive != b.archive else { return nil }
      let action = c.type == "review" ? "Propuesta aprobada" : "Importación"
      row.title = "\(action) · \(a.songs.count) → \(b.songs.count) canciones"
      beforeImport = a.archive
      afterImport = b.archive
    default: return nil
    }
  }

  func restoring(_ current: Snapshot) throws -> Snapshot {
    guard !current.playing, !row.done else { throw Invalid.command }
    var s = current
    if let beforeImport {
      guard s.archive == afterImport else { throw Invalid.command }
      try s.apply(Command(type: "import", archive: beforeImport))
    } else if let beforeOrder {
      guard s.songs.map(\.id) == afterOrder else { throw Invalid.command }
      let lookup = Dictionary(uniqueKeysWithValues: s.songs.map { ($0.id, $0) })
      s.songs = beforeOrder.compactMap { lookup[$0] }
      guard s.songs.count == current.songs.count else { throw Invalid.command }
    } else if let song = oldSong ?? newSong {
      let i = s.songs.firstIndex { $0.id == song.id }
      guard i.map({ s.songs[$0] }) == newSong else { throw Invalid.command }
      if let i, let oldSong {
        s.songs[i] = oldSong
        if s.current.id == song.id { s.current = oldSong }
      } else if let oldSong {
        s.songs.insert(oldSong, at: min(position, s.songs.count))
        var lists = s.sets ?? []
        for j in lists.indices {
          if let p = places[lists[j].id] {
            let index = min(p, lists[j].ids.count)
            lists[j].ids.insert(oldSong.id, at: index)
          }
        }
        s.sets = lists
      } else {
        guard !(s.sets ?? []).contains(where: { $0.ids.contains(song.id) && places[$0.id] == nil })
        else { throw Invalid.command }
        try s.apply(Command(type: "delete", id: song.id))
      }
    } else if let list = oldSet ?? newSet {
      var lists = s.sets ?? []
      let i = lists.firstIndex { $0.id == list.id }
      guard i.map({ lists[$0] }) == newSet else { throw Invalid.command }
      if let i { lists.remove(at: i) }
      if let oldSet { lists.insert(oldSet, at: i ?? min(position, lists.count)) }
      else if s.active == list.id { s.active = nil }
      s.sets = lists
    } else { throw Invalid.command }
    guard s.archive.valid else { throw Invalid.command }
    return s
  }
}

extension Settings {
  mutating func editLibrary(_ c: Command, _ author: String) throws {
    guard !state.protectedLibrary else { throw Invalid.command }
    var entries = history ?? []
    if c.type == "undo" {
      guard let i = entries.firstIndex(where: { $0.row.id == c.id }) else { throw Invalid.command }
      let original = state
      let entry = entries[i]
      state = try entry.restoring(state)
      entries[i].row.done = true
      if entry.oldSong == nil, let song = entry.newSong,
        let removed = Change(Command(type: "delete", id: song.id), original, state, author) {
        entries.insert(removed, at: 0)
      } else if entry.oldSet == nil, let list = entry.newSet,
        let removed = Change(Command(type: "deleteSet", id: list.id), original, state, author) {
        entries.insert(removed, at: 0)
      } else {
        let action = entry.row.trash ? "Restaurado" : "Deshecho"
        entries.insert(Change(audit: HistoryRow(author: author, title: action + " · " + entry.row.title, done: true)), at: 0)
      }
    } else {
      let previous = state
      try state.apply(c)
      guard let entry = Change(c, previous, state, author) else { return }
      entries.insert(entry, at: 0)
    }
    history = Array(entries.prefix(50))
  }
}
extension Change {
  init(audit: HistoryRow) { row = audit }
}
