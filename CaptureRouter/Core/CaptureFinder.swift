import Foundation
import OSLog

private let log = Logger(subsystem: "com.polidisio.CaptureRouter", category: "finder")

/// Detecta capturas nuevas sondeando las carpetas que el usuario ha autorizado (App Sandbox).
/// Detecta por el atributo que escribe macOS al capturar o por el nombre del archivo.
///
/// Una captura detectada queda *pendiente* hasta que quien la procesa llama a `complete`:
/// solo entonces se marca como vista. Si el proceso falla, está en pausa o la app se cierra,
/// sigue pendiente y se reintenta (la lista de pendientes se persiste con `onPendingChange`).
@MainActor
final class CaptureFinder {
    enum Outcome: Equatable {
        case finished                 // movida, o descartada de forma explícita: no volver a tocarla
        case retry(after: TimeInterval) // sigue pendiente; no se reintenta antes de ese plazo
    }

    private let onFile: (URL) -> Void
    private let excluded: () -> [URL]          // carpetas destino: nunca se vigilan
    private var dirs = Set<URL>()
    private var seen = Set<String>()           // terminadas: nunca se procesan
    private var inFlight = Set<String>()       // en proceso ahora mismo
    private var retryAt: [String: Date] = [:]  // no reintentar antes de esta fecha
    private var baselineMissing = Set<URL>()   // carpetas cuyo baseline no se pudo leer al arrancar
    private(set) var pending: Set<String> {    // detectadas y no terminadas (se persisten)
        didSet { if pending != oldValue { onPendingChange?(pending) } }
    }
    private var timer: Timer?
    /// Estado de acceso por carpeta (true = se puede leer). Se notifica solo cuando cambia.
    var onStatus: (([String: Bool]) -> Void)?
    var onPendingChange: ((Set<String>) -> Void)?
    private var status: [String: Bool] = [:]

    static let exts: Set<String> = ["png", "jpg", "jpeg", "heic", "tiff", "mov", "mp4"]
    static let namePrefixes = ["captura de pantalla", "screenshot", "screen shot", "grabación de pantalla", "screen recording", "bildschirmfoto", "capture d’écran"]
    private static let xattrName = "com.apple.metadata:kMDItemIsScreenCapture"

    /// `pending`: capturas que quedaron sin procesar en una ejecución anterior.
    init(folders: [URL], excluded: @escaping () -> [URL], pending: Set<String> = [], onFile: @escaping (URL) -> Void) {
        self.excluded = excluded; self.onFile = onFile; self.pending = pending
        dirs = Set(folders)
    }

    func start(schedule: Bool = true) {
        for d in dirs { baseline(d) }
        guard schedule else { return }
        timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.scan() }
        }
    }

    /// Para ignorar archivos que la propia app acaba de mover.
    func markSeen(_ url: URL) { seen.insert(url.path) }

    /// Resultado del proceso de una captura detectada.
    func complete(_ url: URL, _ outcome: Outcome, now: Date = Date()) {
        let p = url.path
        inFlight.remove(p)
        switch outcome {
        case .finished: seen.insert(p); retryAt[p] = nil; pending.remove(p)
        case .retry(let s): retryAt[p] = now.addingTimeInterval(s)
        }
    }

    /// Cambió la configuración (pausa, destinos, reglas…): reintenta ya lo pendiente.
    func retryDeferred() { retryAt.removeAll() }

    private func isExcluded(_ dir: URL) -> Bool {
        excluded().contains { FolderOverlap.destinationCovers($0, watched: dir) }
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

    func remove(_ dir: URL) { dirs.remove(dir); baselineMissing.remove(dir); status[dir.path] = nil; onStatus?(status) }

    var watched: [URL] { dirs.sorted { $0.path < $1.path } }

    /// Lo que ya existe no se toca (salvo lo que quedó pendiente). Si la carpeta no se puede leer,
    /// el baseline se hace cuando vuelva el acceso: las capturas antiguas nunca se procesan.
    private func baseline(_ dir: URL) {
        guard let files = listing(dir) else { baselineMissing.insert(dir); return }
        for f in files where !pending.contains(f.path) { seen.insert(f.path) }
        baselineMissing.remove(dir)
    }

    private func isCapture(_ f: URL) -> Bool {
        guard Self.exts.contains(f.pathExtension.lowercased()) else { return false }
        let name = f.lastPathComponent.lowercased()
        if Self.namePrefixes.contains(where: { name.hasPrefix($0) }) { return true }
        return getxattr(f.path, Self.xattrName, nil, 0, 0, XATTR_NOFOLLOW) >= 0
    }

    func scan(now: Date = Date()) {
        var newStatus: [String: Bool] = [:]
        defer { if newStatus != status { status = newStatus; onStatus?(newStatus) } }
        for d in dirs where !isExcluded(d) {
            let files = listing(d)
            newStatus[d.path] = files != nil
            guard let files else { continue }
            if baselineMissing.contains(d) { baseline(d); continue }   // primera lectura con éxito: es el baseline
            // Pendientes de esta carpeta que ya no existen (borradas o movidas por el usuario).
            let present = Set(files.map(\.path))
            pending = pending.filter { p in
                URL(fileURLWithPath: p).deletingLastPathComponent().path != d.path || present.contains(p)
            }
            for f in files where !seen.contains(f.path) && !inFlight.contains(f.path) && isCapture(f) {
                if let t = retryAt[f.path], t > now { continue }
                retryAt[f.path] = nil
                inFlight.insert(f.path); pending.insert(f.path)
                log.info("captura pendiente: \(f.path, privacy: .public)")
                onFile(f)
            }
        }
    }
}
