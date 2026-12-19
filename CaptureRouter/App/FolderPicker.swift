import AppKit

enum FolderPicker {
    /// Selector de carpeta; elegirla concede el permiso de App Sandbox.
    @MainActor
    static func choose(message: LocalizedStringResource, start: URL? = nil, create: Bool = false) -> URL? {
        let p = NSOpenPanel()
        p.canChooseDirectories = true; p.canChooseFiles = false; p.canCreateDirectories = create
        p.prompt = String(localized: "Elegir"); p.message = String(localized: message)
        p.directoryURL = start
        NSApp.activate()
        return p.runModal() == .OK ? p.url : nil
    }
}
