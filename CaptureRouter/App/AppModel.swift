import Foundation
import AppKit
import Observation
import OSLog
import ServiceManagement

@MainActor @Observable
final class AppModel {
    static let shared = AppModel()
    var settings: AppSettings { didSet { save() } }
    var history: [MoveRecord] = []
    var lastError: String?
    var watchStatus: [String: Bool] = [:]
    var watchedDirs: [URL] = []

    @ObservationIgnored private let tracker = AppTracker()
    @ObservationIgnored private var finder: CaptureFinder?
    @ObservationIgnored private let log = Logger(subsystem: "com.polidisio.CaptureRouter", category: "pipeline")

    private static var storeURL: URL {
        let d = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appending(path: "CaptureRouter")
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d.appending(path: "settings.json")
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
        let folders = settings.watched.compactMap { Bookmarks.resolve($0.bookmark) }
        let f = CaptureFinder(folders: folders, excluded: { [weak self] in self?.settings.destinations.map(\.url) ?? [] }) { [weak self] url in
            Task { @MainActor in await self?.process(url) }
        }
        f.onStatus = { [weak self] st in Task { @MainActor in self?.watchStatus = st } }
        f.start(); finder = f; watchedDirs = f.watched
    }

    // MARK: Carpetas (elegidas por el usuario)

    func addWatched(_ dir: URL) {
        guard let b = Bookmarks.make(dir) else { lastError = String(localized: "No se pudo guardar el permiso de \(dir.lastPathComponent)"); return }
        _ = dir.startAccessingSecurityScopedResource()
        if finder == nil { start() }
        finder?.add(dir)
        if !settings.watched.contains(where: { $0.path == dir.path }) { settings.watched.append(WatchedFolder(path: dir.path, bookmark: b)) }
        watchedDirs = finder?.watched ?? []
    }

    func removeWatched(_ dir: URL) {
        finder?.remove(dir)
        settings.watched.removeAll { $0.path == dir.path }
        watchedDirs = finder?.watched ?? []
    }

    @discardableResult
    func addDestination(_ dir: URL, name: String? = nil) -> Destination? {
        guard let b = Bookmarks.make(dir) else { lastError = String(localized: "No se pudo guardar el permiso de \(dir.lastPathComponent)"); return nil }
        _ = dir.startAccessingSecurityScopedResource()
        let d = Destination(name: name ?? dir.lastPathComponent, path: dir.path, bookmark: b)
        settings.destinations.append(d)
        if settings.defaultDestinationID == nil { settings.defaultDestinationID = d.id }
        return d
    }

    func changeDestinationFolder(_ id: UUID, to dir: URL) {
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

    var blockedDirs: [String] { watchStatus.filter { !$0.value }.keys.sorted() }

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

    func process(_ url: URL) async {
        let ok = await waitStable(url)
        if !ok { log.error("no estable/accesible: \(url.path, privacy: .public)") }
        guard !settings.paused, !isInsideDestination(url), ok else { return }
        let isVideo = ["mov", "mp4"].contains(url.pathExtension.lowercased())
        let text = isVideo ? "" : await Namer.ocr(url)
        let appName = tracker.name, bundle = tracker.bundleID
        guard let dest = Router.route(appName: appName, bundleID: bundle, text: text, settings: settings) else {
            lastError = String(localized: "Elige una carpeta destino en Ajustes"); return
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
        } catch {
            lastError = String(localized: "No se pudo mover \(url.lastPathComponent): \(error.localizedDescription)")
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
