import Foundation
import OSLog

private let log = Logger(subsystem: "com.polidisio.CaptureRouter", category: "finder")

/// Detecta capturas nuevas sondeando las carpetas que el usuario ha autorizado (App Sandbox).
/// Detecta por el atributo que escribe macOS al capturar o por el nombre del archivo.
@MainActor
final class CaptureFinder {
    private let onFile: (URL) -> Void
    private let excluded: () -> [URL]          // carpetas destino: nunca se vigilan
    private var dirs = Set<URL>()
    private var seen = Set<String>()
    private var timer: Timer?
    /// Estado de acceso por carpeta (true = se puede leer). Se notifica solo cuando cambia.
    var onStatus: (([String: Bool]) -> Void)?
    private var status: [String: Bool] = [:]

    static let exts: Set<String> = ["png", "jpg", "jpeg", "heic", "tiff", "mov", "mp4"]
    static let namePrefixes = ["captura de pantalla", "screenshot", "screen shot", "grabación de pantalla", "screen recording", "bildschirmfoto", "capture d’écran"]
    private static let xattrName = "com.apple.metadata:kMDItemIsScreenCapture"

    init(folders: [URL], excluded: @escaping () -> [URL], onFile: @escaping (URL) -> Void) {
        self.excluded = excluded; self.onFile = onFile
        dirs = Set(folders)
    }

    func start() {
        baseline()
        timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.scan() }
        }
    }

    /// Para ignorar archivos que la propia app acaba de mover.
    func markSeen(_ url: URL) { seen.insert(url.path) }

    private func isExcluded(_ dir: URL) -> Bool {
        let p = dir.standardizedFileURL.path
        return excluded().contains { p == $0.standardizedFileURL.path || p.hasPrefix($0.standardizedFileURL.path + "/") }
    }

    /// nil si no se puede leer (permiso revocado, carpeta movida…).
    private func listing(_ dir: URL) -> [URL]? {
        do { return try FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) }
        catch {
            if status[dir.path] != false { log.error("sin acceso a \(dir.path, privacy: .public): \(error.localizedDescription, privacy: .public)") }
            return nil
        }
    }

    /// Añade una carpeta a vigilar (lo existente se ignora).
    func add(_ dir: URL) {
        guard !isExcluded(dir), dirs.insert(dir).inserted else { return }
        baseline(dir); scan()
    }

    func remove(_ dir: URL) { dirs.remove(dir); status[dir.path] = nil; onStatus?(status) }

    var watched: [URL] { dirs.sorted { $0.path < $1.path } }

    /// Lo que ya existe no se toca.
    private func baseline(_ only: URL? = nil) {
        for d in (only.map { [$0] } ?? Array(dirs)) { for f in listing(d) ?? [] { seen.insert(f.path) } }
    }

    private func isCapture(_ f: URL) -> Bool {
        guard Self.exts.contains(f.pathExtension.lowercased()) else { return false }
        let name = f.lastPathComponent.lowercased()
        if Self.namePrefixes.contains(where: { name.hasPrefix($0) }) { return true }
        return getxattr(f.path, Self.xattrName, nil, 0, 0, XATTR_NOFOLLOW) >= 0
    }

    private func scan() {
        var newStatus: [String: Bool] = [:]
        defer { if newStatus != status { status = newStatus; onStatus?(newStatus) } }
        for d in dirs where !isExcluded(d) {
            let files = listing(d)
            newStatus[d.path] = files != nil
            for f in files ?? [] where !seen.contains(f.path) && isCapture(f) {
                seen.insert(f.path)
                log.info("captura nueva: \(f.path, privacy: .public)")
                onFile(f)
            }
        }
    }
}
