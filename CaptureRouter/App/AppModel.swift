import Foundation
import AppKit
import Observation
import OSLog
import ServiceManagement

@MainActor @Observable
final class AppModel {
    static let shared = AppModel()
    var settings: AppSettings { didSet { save(); finder?.retryDeferred() } }
    var history: [MoveRecord] = []
    var lastError: String?
    var watchStatus: [String: Bool] = [:]
    var watchedDirs: [URL] = []
    /// Carpetas vigiladas cuyo permiso (bookmark) ya no se puede resolver.
    var unresolvedWatched: [String] = []

    @ObservationIgnored private let tracker = AppTracker()
    @ObservationIgnored private var finder: CaptureFinder?
    @ObservationIgnored private let log = Logger(subsystem: "com.polidisio.CaptureRouter", category: "pipeline")

    private static var supportDir: URL {
        let d = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appending(path: "CaptureRouter")
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }
    private static var storeURL: URL { supportDir.appending(path: "settings.json") }
    /// Capturas detectadas y aún sin mover: sobreviven a cerrar la app.
    private static var pendingURL: URL { supportDir.appending(path: "pending.json") }

    private static func loadPending() -> Set<String> {
        guard let data = try? Data(contentsOf: pendingURL), let a = try? JSONDecoder().decode([String].self, from: data) else { return [] }
        return Set(a)
    }
    private func savePending(_ p: Set<String>) {
        if let data = try? JSONEncoder().encode(p.sorted()) { try? data.write(to: Self.pendingURL, options: .atomic) }
    }

    #if DEBUG
    /// Solo Debug: datos de ejemplo para las capturas de la ficha (no se guarda nada).
    static var isDemo: Bool { ProcessInfo.processInfo.environment["CAPTUREROUTER_DEMO"] == "1" }
    #endif

    init() {
        #if DEBUG
        if Self.isDemo {
            let home = "~/Pictures/Capturas"
            let en = Bundle.main.preferredLocalizations.first == "en"
            let rec = Destination(name: en ? "Meetings" : "Reuniones", path: "\(home)/Reuniones", bookmark: Data())
            let dev = Destination(name: en ? "Development" : "Desarrollo", path: "\(home)/\(en ? "Development" : "Desarrollo")", bookmark: Data())
            let sec = Destination(name: en ? "Security" : "Seguridad", path: "\(home)/\(en ? "Security" : "Seguridad")", bookmark: Data())
            let sin = Destination(name: en ? "Unsorted" : "Sin clasificar", path: "\(home)/\(en ? "Unsorted" : "Sin clasificar")", bookmark: Data())
            settings = AppSettings(destinations: [sin, rec, dev, sec],
                                   rules: [Rule(kind: .app, match: "Microsoft Teams", destinationID: rec.id),
                                           Rule(kind: .app, match: "Xcode", destinationID: dev.id),
                                           Rule(kind: .keyword, match: "firewall", destinationID: sec.id),
                                           Rule(kind: .keyword, match: "ISO 27001", destinationID: sec.id)],
                                   defaultDestinationID: sin.id, monthlySubfolder: true, paused: false,
                                   watched: [WatchedFolder(path: "~/Desktop", bookmark: Data()), WatchedFolder(path: "~/Downloads", bookmark: Data())])
            let names = en
                ? ["2026-12-18_Teams_firewall-migration-plan.png", "2026-12-18_Xcode_swift6-build-error.png",
                   "2026-12-17_Safari_corporate-it-members-panel.png", "2026-12-17_Teams_iso-27001-meeting-minutes.png", "2026-12-16_Numbers_2027-budget.png"]
                : ["2026-12-18_Teams_plan-migracion-firewall.png", "2026-12-18_Xcode_error-compilacion-swift6.png",
                   "2026-12-17_Safari_panel-miembros-corporate-it.png", "2026-12-17_Teams_acta-reunion-iso-27001.png", "2026-12-16_Numbers_presupuesto-2027.png"]
            history = names.map { MoveRecord(from: URL(fileURLWithPath: "/tmp/\($0)"), to: URL(fileURLWithPath: "/tmp/\($0)"), date: Date()) }
            watchedDirs = [URL(fileURLWithPath: NSHomeDirectory() + "/Desktop"), URL(fileURLWithPath: NSHomeDirectory() + "/Downloads")]
            watchStatus = Dictionary(uniqueKeysWithValues: watchedDirs.map { ($0.path, true) })
            return
        }
        #endif
        if let data = try? Data(contentsOf: Self.storeURL), let s = try? JSONDecoder().decode(AppSettings.self, from: data) {
            settings = s
        } else { settings = .makeDefault() }
    }

    private func save() {
        #if DEBUG
        if Self.isDemo { return }
        #endif
        if let data = try? JSONEncoder().encode(settings) { try? data.write(to: Self.storeURL, options: .atomic) }
    }

    // MARK: Ciclo de vida

    func start() {
        #if DEBUG
        if Self.isDemo { return }
        #endif
        // Reabre los permisos guardados (App Sandbox).
        for d in settings.destinations { if let b = d.bookmark { _ = Bookmarks.resolve(b) } }
        let (folders, broken) = Bookmarks.resolve(settings.watched)
        unresolvedWatched = broken
        let f = CaptureFinder(folders: folders, excluded: { [weak self] in self?.settings.destinations.map(\.url) ?? [] },
                              pending: Self.loadPending()) { [weak self] url in
            Task { @MainActor in
                guard let self else { return }
                let outcome = await self.process(url)
                self.finder?.complete(url, outcome)
            }
        }
        f.onStatus = { [weak self] st in Task { @MainActor in self?.watchStatus = st } }
        f.onPendingChange = { [weak self] p in self?.savePending(p) }
        f.start(); finder = f; watchedDirs = f.watched
    }

    // MARK: Carpetas (elegidas por el usuario)

    /// Muestra el motivo del rechazo (barra de menús y aviso) sin tocar la configuración.
    private func reject(_ message: String) {
        lastError = message
        let a = NSAlert(); a.alertStyle = .warning; a.messageText = message
        NSApp.activate(); a.runModal()
    }

    @discardableResult
    func addWatched(_ dir: URL) -> Bool {
        if settings.destinationCovers(watched: dir) {
            reject(String(localized: "«\(dir.lastPathComponent)» es (o está dentro de) una carpeta destino. Elige otra carpeta para vigilar o cambia el destino.")); return false
        }
        guard let b = Bookmarks.make(dir) else { lastError = String(localized: "No se pudo guardar el permiso de \(dir.lastPathComponent)"); return false }
        _ = dir.startAccessingSecurityScopedResource()
        if finder == nil { start() }
        finder?.add(dir)
        if let i = settings.watched.firstIndex(where: { $0.path == dir.path }) { settings.watched[i].bookmark = b }   // renueva un permiso roto
        else { settings.watched.append(WatchedFolder(path: dir.path, bookmark: b)) }
        unresolvedWatched.removeAll { $0 == dir.path }
        watchedDirs = finder?.watched ?? []
        lastError = nil
        return true
    }

    func removeWatched(_ dir: URL) {
        finder?.remove(dir)
        settings.watched.removeAll { $0.path == dir.path }
        unresolvedWatched.removeAll { $0 == dir.path }
        watchedDirs = finder?.watched ?? []
    }

    @discardableResult
    func addDestination(_ dir: URL, name: String? = nil) -> Destination? {
        if settings.watchedFolderCovered(byDestination: dir) {
            reject(String(localized: "«\(dir.lastPathComponent)» es (o contiene) una carpeta vigilada. Elige un destino distinto de la carpeta donde macOS guarda las capturas.")); return nil
        }
        guard let b = Bookmarks.make(dir) else { lastError = String(localized: "No se pudo guardar el permiso de \(dir.lastPathComponent)"); return nil }
        _ = dir.startAccessingSecurityScopedResource()
        let d = Destination(name: name ?? dir.lastPathComponent, path: dir.path, bookmark: b)
        settings.destinations.append(d)
        if settings.defaultDestinationID == nil { settings.defaultDestinationID = d.id }
        return d
    }

    func changeDestinationFolder(_ id: UUID, to dir: URL) {
        if settings.watchedFolderCovered(byDestination: dir) {
            reject(String(localized: "«\(dir.lastPathComponent)» es (o contiene) una carpeta vigilada. Elige un destino distinto de la carpeta donde macOS guarda las capturas.")); return
        }
        guard let i = settings.destinations.firstIndex(where: { $0.id == id }), let b = Bookmarks.make(dir) else { return }
        _ = dir.startAccessingSecurityScopedResource()
        settings.destinations[i].path = dir.path
        settings.destinations[i].bookmark = b
    }

    func removeDestination(_ id: UUID) {
        settings.destinations.removeAll { $0.id == id }
        settings.rules.removeAll { $0.destinationID == id }
        if settings.defaultDestinationID == id { settings.defaultDestinationID = settings.destinations.first?.id }
    }

    /// Carpetas que no se pueden vigilar: sin acceso o con el permiso roto.
    var blockedDirs: [String] { Array(Set(watchStatus.filter { !$0.value }.keys).union(unresolvedWatched)).sorted() }
    /// Carpetas vigiladas que un destino iguala o contiene: la app no las vigila.
    var conflictDirs: [String] { settings.conflictingWatched.map(\.path).sorted() }

    /// Espera a que el archivo deje de crecer (captura/vídeo terminado).
    private func waitStable(_ url: URL) async -> Bool {
        var last = -1
        for _ in 0..<120 {
            try? await Task.sleep(for: .milliseconds(500))
            guard let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize else { return false }
            if size == last && size > 0 { return true }
            last = size
        }
        return false
    }

    private func isInsideDestination(_ url: URL) -> Bool {
        settings.destinations.contains { url.path.hasPrefix($0.url.standardizedFileURL.path + "/") }
    }

    // MARK: Pipeline

    /// Nunca marca la captura como vista por su cuenta: devuelve `.retry` si no pudo terminar
    /// (pausa, sin destino, archivo inestable, fallo al mover) y el buscador la reintenta.
    func process(_ url: URL) async -> CaptureFinder.Outcome {
        if settings.paused { return .retry(after: 3600) }      // un cambio de ajustes (despausar) la reintenta antes
        let ok = await waitStable(url)
        if !ok {
            if !FileManager.default.fileExists(atPath: url.path) { return .finished }   // ya no existe: nada que hacer
            log.error("no estable/accesible: \(url.path, privacy: .public)")
            return .retry(after: 30)
        }
        if settings.paused { return .retry(after: 3600) }
        if isInsideDestination(url) { return .finished }
        let isVideo = ["mov", "mp4"].contains(url.pathExtension.lowercased())
        let text = isVideo ? "" : await Namer.ocr(url)
        let appName = tracker.name, bundle = tracker.bundleID
        guard let dest = Router.route(appName: appName, bundleID: bundle, text: text, settings: settings) else {
            lastError = String(localized: "Elige una carpeta destino en Ajustes"); return .retry(after: 3600)
        }
        let slug = isVideo ? nil : await Namer.suggestSlug(text: text, app: appName)
        let now = Date()
        let name = Namer.fileName(date: now, app: appName, slug: slug, ext: url.pathExtension.lowercased())
        do {
            let target = try Mover.move(url, to: dest, name: name, monthly: settings.monthlySubfolder, date: now)
            finder?.markSeen(target)
            history.insert(MoveRecord(from: url, to: target, date: now), at: 0)
            history = Array(history.prefix(10))
            lastError = nil
            return .finished
        } catch {
            lastError = String(localized: "No se pudo mover \(url.lastPathComponent): \(error.localizedDescription)")
            log.error("mover falló, se reintenta: \(url.path, privacy: .public)")
            return .retry(after: 30)
        }
    }

    func undo(_ rec: MoveRecord) {
        do {
            let back = Mover.uniqueURL(in: rec.from.deletingLastPathComponent(), name: rec.from.lastPathComponent)
            try FileManager.default.moveItem(at: rec.to, to: back)
            finder?.markSeen(back)
            history.removeAll { $0.id == rec.id }
        } catch { lastError = error.localizedDescription }
    }

    var launchAtLogin: Bool {
        get { SMAppService.mainApp.status == .enabled }
        set { try? newValue ? SMAppService.mainApp.register() : SMAppService.mainApp.unregister() }
    }
}
