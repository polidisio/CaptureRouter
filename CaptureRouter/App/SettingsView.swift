import SwiftUI
import AppKit

struct SettingsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var m = model
        TabView {
            Form {
                Picker("Destino por defecto", selection: $m.settings.defaultDestinationID) {
                    ForEach(model.settings.destinations) { Text($0.name).tag(Optional($0.id)) }
                }
                Toggle("Subcarpeta por mes (AAAA-MM)", isOn: $m.settings.monthlySubfolder)
                Toggle("Abrir al iniciar sesión", isOn: Binding(get: { model.launchAtLogin }, set: { model.launchAtLogin = $0 }))
                Section("Nombres") { Text(Namer.aiStatus).font(.caption) }
                Section("Detección") {
                    Text("CaptureRouter vigila las carpetas de la pestaña «Vigilar» y mueve cada captura nueva a su destino. No modifica ningún ajuste de macOS.").font(.caption)
                }
            }.formStyle(.grouped).tabItem { Label("General", systemImage: "gear") }

            WatchTab().tabItem { Label("Vigilar", systemImage: "eye") }
            DestinationsTab().tabItem { Label("Destinos", systemImage: "folder") }
            RulesTab().tabItem { Label("Reglas", systemImage: "list.bullet") }
        }
        .frame(width: 560, height: 420)
    }
}

struct DestinationsTab: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        @Bindable var m = model
        VStack(alignment: .leading) {
            List {
                ForEach($m.settings.destinations) { $d in
                    HStack {
                        TextField("Nombre", text: $d.name).frame(width: 150)
                        Text(d.path).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                        Spacer()
                        Button("Cambiar…") {
                            if let u = FolderPicker.choose(message: "Nueva carpeta para «\(d.name)»", create: true) { model.changeDestinationFolder(d.id, to: u) }
                        }
                        Button(role: .destructive) { model.removeDestination(d.id) } label: { Image(systemName: "trash") }
                    }
                }
            }
            Button("Añadir carpeta…") {
                if let u = FolderPicker.choose(message: "Elige una carpeta destino", create: true) { model.addDestination(u) }
            }.padding(8)
        }
    }
}

struct RulesTab: View {
    @Environment(AppModel.self) private var model
    @State private var apps = InstalledApps.list()
    var body: some View {
        @Bindable var m = model
        VStack(alignment: .leading) {
            Text("Se aplica la primera regla que coincida; si ninguna, el destino por defecto.").font(.caption).padding(.horizontal)
            List {
                ForEach($m.settings.rules) { $r in
                    HStack {
                        Picker("", selection: $r.kind) {
                            Text("App").tag(Rule.Kind.app); Text("Texto").tag(Rule.Kind.keyword)
                        }.labelsHidden().frame(width: 80)
                        TextField(r.kind == .app ? LocalizedStringKey("Nombre o bundle id") : LocalizedStringKey("Palabra clave"), text: $r.match)
                        if r.kind == .app {
                            Menu {
                                ForEach(apps, id: \.self) { name in Button(name) { r.match = name } }
                            } label: { Image(systemName: "app.badge") }
                            .menuStyle(.borderlessButton).frame(width: 34).help("Elegir entre las apps instaladas")
                        }
                        Picker("", selection: $r.destinationID) {
                            ForEach(model.settings.destinations) { Text($0.name).tag(Optional($0.id)) }
                        }.labelsHidden().frame(width: 140)
                        Button(role: .destructive) { model.settings.rules.removeAll { $0.id == r.id } } label: { Image(systemName: "trash") }
                    }
                }
                .onMove { model.settings.rules.move(fromOffsets: $0, toOffset: $1) }
            }
            Button("Añadir regla") {
                if let dest = model.settings.defaultDestinationID ?? model.settings.destinations.first?.id { model.settings.rules.append(Rule(kind: .app, match: "", destinationID: dest)) }
            }.padding(8)
        }
    }
}

struct WatchTab: View {
    @Environment(AppModel.self) private var model

    private enum Problem { case noAccess, conflict }

    private func problem(_ path: String) -> Problem? {
        if model.conflictDirs.contains(path) { return .conflict }
        if model.watchStatus[path] == false || model.unresolvedWatched.contains(path) { return .noAccess }
        return nil
    }

    var body: some View {
        let rows = (model.watchedDirs.map(\.path) + model.unresolvedWatched).reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }
        VStack(alignment: .leading) {
            Text("Carpetas donde macOS guarda tus capturas. Si una aparece sin acceso, pulsa «Añadir carpeta…» y elígela: así macOS concede el permiso.").font(.caption).padding([.horizontal, .top])
            List(rows, id: \.self) { path in
                HStack {
                    Image(systemName: problem(path) == nil ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                        .foregroundStyle(problem(path) == nil ? .green : .orange)
                    Text(path).lineLimit(1).truncationMode(.middle)
                    Spacer()
                    switch problem(path) {
                    case .noAccess: Text("sin acceso").font(.caption).foregroundStyle(.orange)
                    case .conflict: Text("coincide con un destino").font(.caption).foregroundStyle(.orange)
                    case nil: EmptyView()
                    }
                    Button(role: .destructive) { model.removeWatched(URL(fileURLWithPath: path)) } label: { Image(systemName: "trash") }
                }
            }
            Button("Añadir carpeta…") {
                if let u = FolderPicker.choose(message: "Elige una carpeta donde macOS guarde capturas", start: FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first) { model.addWatched(u) }
            }.padding(8)
        }
    }
}
