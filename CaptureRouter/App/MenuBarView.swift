import SwiftUI
import AppKit

struct MenuBarView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        @Bindable var m = model
        if model.settings.needsSetup {
            Button("Terminar configuración…") { OnboardingWindow.show() }
        } else {
            Picker("Destino por defecto", selection: $m.settings.defaultDestinationID) {
                ForEach(model.settings.destinations) { Text($0.name).tag(Optional($0.id)) }
            }
        }
        Toggle("Pausar", isOn: $m.settings.paused)
        if let e = model.lastError { Text(e).foregroundStyle(.red) }
        ForEach(model.blockedDirs, id: \.self) { d in
            Button("⚠︎ Sin acceso a \((d as NSString).lastPathComponent) — pulsa para ajustar") { NSApp.activate(); openSettings() }
        }
        ForEach(model.conflictDirs, id: \.self) { d in
            Button("⚠︎ «\((d as NSString).lastPathComponent)» coincide con un destino — pulsa para ajustar") { NSApp.activate(); openSettings() }
        }
        Divider()
        if model.history.isEmpty {
            Text("Sin capturas recientes")
        } else {
            ForEach(model.history.prefix(5)) { rec in
                Menu(rec.to.lastPathComponent) {
                    Button("Mostrar en Finder") { NSWorkspace.shared.activateFileViewerSelecting([rec.to]) }
                    Button("Deshacer (volver a su sitio)") { model.undo(rec) }
                }
            }
        }
        Divider()
        Button("Ajustes…") { NSApp.activate(); openSettings() }.keyboardShortcut(",")
        Button("Salir de CaptureRouter") { NSApp.terminate(nil) }.keyboardShortcut("q")
    }
}
