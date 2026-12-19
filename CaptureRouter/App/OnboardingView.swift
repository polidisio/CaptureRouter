import SwiftUI
import AppKit

/// Primera ejecución: App Sandbox exige que el usuario elija las carpetas.
struct OnboardingView: View {
    @Environment(AppModel.self) private var model
    var close: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Bienvenido a CaptureRouter").font(.title2.bold())
            Text("Sigues capturando con ⇧⌘4, ⇧⌘5 o ⇧⌘6. CaptureRouter mueve cada captura a tu carpeta y la renombra según su contenido, todo en tu Mac. Necesita permiso para dos carpetas:")
                .fixedSize(horizontal: false, vertical: true)

            step(1, "Carpeta donde macOS guarda tus capturas",
                 "Mira ⇧⌘5 → Opciones → «Guardar en». Suele ser Escritorio o Descargas.",
                 done: !model.settings.watched.isEmpty,
                 detail: model.settings.watched.map(\.path).joined(separator: ", "),
                 button: "Elegir carpeta…") {
                if let u = FolderPicker.choose(message: "Elige la carpeta donde macOS guarda tus capturas",
                                               start: FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask).first) { model.addWatched(u) }
            }
            step(2, "Carpeta destino",
                 "Aquí se guardarán las capturas ya renombradas (puedes añadir más destinos y reglas luego).",
                 done: !model.settings.destinations.isEmpty,
                 detail: model.settings.destinations.map(\.path).joined(separator: ", "),
                 button: "Elegir carpeta…") {
                if let u = FolderPicker.choose(message: "Elige dónde guardar las capturas clasificadas",
                                               start: FileManager.default.urls(for: .picturesDirectory, in: .userDomainMask).first, create: true) {
                    model.addDestination(u, name: String(localized: "Capturas"))
                }
            }
            HStack { Spacer(); Button("Empezar") { close() }.keyboardShortcut(.defaultAction).disabled(model.settings.needsSetup) }
        }
        .padding(24).frame(width: 520)
    }

    private func step(_ n: Int, _ title: LocalizedStringKey, _ help: LocalizedStringKey, done: Bool, detail: String, button: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: done ? "checkmark.circle.fill" : "\(n).circle").font(.title2).foregroundStyle(done ? .green : .secondary)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.headline)
                Text(help).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                if done { Text(detail).font(.caption).lineLimit(2).truncationMode(.middle) }
                Button(done ? "Añadir otra…" : button, action: action)
            }
        }
    }
}

@MainActor
enum OnboardingWindow {
    private static var window: NSWindow?
    static func show() {
        if let w = window { w.makeKeyAndOrderFront(nil); NSApp.activate(); return }
        let w = NSWindow(contentViewController: NSHostingController(rootView: OnboardingView { close() }.environment(AppModel.shared)))
        w.title = "CaptureRouter"; w.styleMask = [.titled, .closable]; w.center()
        window = w
        w.makeKeyAndOrderFront(nil); NSApp.activate()
    }
    static func close() { window?.close(); window = nil }
}
