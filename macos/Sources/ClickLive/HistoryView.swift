import SwiftUI

struct HistoryView: View {
  @ObservedObject var host: LiveHost
  @Environment(\.dismiss) private var dismiss
  @State private var trash = false
  @State private var search = ""
  @State private var selected: HistoryRow?
  @State private var feedback = ""

  var body: some View {
    let rows = (host.config.history ?? []).map(\.row).filter {
      (!trash || ($0.trash && !$0.done)) && (search.isEmpty || $0.title.localizedCaseInsensitiveContains(search))
    }
    VStack(spacing: 12) {
      Picker("Vista", selection: $trash) {
        Text("Historial").tag(false)
        Text("Papelera").tag(true)
      }.pickerStyle(.segmented).labelsHidden()
      TextField("Buscar canción o repertorio", text: $search)
      Text(host.state.protectedLibrary ? "Biblioteca protegida en vivo." : host.state.playing ? "Detené el click para restaurar." : "Últimos 50 cambios de la biblioteca.")
        .font(.caption)
      if rows.isEmpty {
        Spacer()
        Text(search.isEmpty ? (trash ? "Papelera vacía" : "Todavía no hay cambios") : "Sin resultados")
        Spacer()
      } else {
        List(rows) { row in
          HStack {
            VStack(alignment: .leading) {
              Text(row.title).fixedSize(horizontal: false, vertical: true)
              Text(Date(timeIntervalSince1970: Double(row.time)).formatted(date: .abbreviated, time: .shortened) + " · " + row.author)
                .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if !row.done {
              Button(row.trash ? "Restaurar" : "Deshacer") { selected = row }
                .buttonStyle(.bordered).disabled(host.state.playing || host.state.protectedLibrary)
            }
          }.padding(.vertical, 4)
        }
      }
      if !feedback.isEmpty { Text(feedback).font(.caption) }
      Button("Cerrar") { dismiss() }.keyboardShortcut(.cancelAction)
    }
    .padding().frame(width: 480, height: 445)
    .alert(item: $selected) { row in
      Alert(title: Text(row.trash ? "¿Restaurar este elemento?" : "¿Deshacer este cambio?"),
        message: Text(row.title), primaryButton: .default(Text("Confirmar")) {
          host.perform(Command(type: "undo", id: row.id))
          feedback = host.config.history?.contains(where: { $0.row.id == row.id && $0.row.done }) == true
            ? "Biblioteca actualizada." : host.message
        }, secondaryButton: .cancel(Text("Cancelar")))
    }
  }
}
