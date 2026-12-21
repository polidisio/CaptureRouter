import Testing
import Foundation
@testable import CaptureRouter

/// Carpeta temporal con utilidades para simular capturas.
private final class Sandbox {
    /// Resuelta (/var -> /private/var): el listado de macOS devuelve la ruta real y los tests comparan rutas.
    let root: URL = {
        let tmp = FileManager.default.temporaryDirectory.path
        let real = realpath(tmp, nil).map { String(cString: $0) } ?? tmp
        return URL(fileURLWithPath: real, isDirectory: true).appending(path: UUID().uuidString, directoryHint: .isDirectory)
    }()
    init() { try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true) }
    deinit { try? FileManager.default.removeItem(at: root) }
    func dir(_ name: String) throws -> URL {
        let d = root.appending(path: name, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }
    @discardableResult
    func capture(_ name: String, in dir: URL) throws -> URL {
        let f = dir.appending(path: name); try Data([1, 2, 3]).write(to: f); return f
    }
}

@MainActor
private final class Probe {
    var seen: [String] = []
    func finder(_ folders: [URL], excluded: [URL] = [], pending: Set<String> = []) -> CaptureFinder {
        CaptureFinder(folders: folders, excluded: { excluded }, pending: pending) { [self] in seen.append($0.lastPathComponent) }
    }
}

@MainActor
struct RobustnessTests {
    // MARK: 1. Pausa / error y reintento

    @Test func pausedCaptureIsRetriedAfterDeferralExpires() throws {
        let sb = Sandbox(), watch = try sb.dir("watch"), probe = Probe()
        let f = probe.finder([watch]); f.start(schedule: false)
        let shot = try sb.capture("Captura de pantalla 1.png", in: watch)
        let t0 = Date()

        f.scan(now: t0)
        #expect(probe.seen == ["Captura de pantalla 1.png"])
        f.complete(shot, .retry(after: 60), now: t0)       // pausa: no se pudo procesar

        f.scan(now: t0.addingTimeInterval(10))             // aún en espera
        #expect(probe.seen.count == 1)
        f.scan(now: t0.addingTimeInterval(61))             // vencido el plazo
        #expect(probe.seen.count == 2)

        f.complete(shot, .finished)
        f.scan(now: t0.addingTimeInterval(500))
        #expect(probe.seen.count == 2)                     // terminada: no se vuelve a procesar
    }

    @Test func retryDeferredRetriesRightAway() throws {   // despausar / cambiar ajustes
        let sb = Sandbox(), watch = try sb.dir("watch"), probe = Probe()
        let f = probe.finder([watch]); f.start(schedule: false)
        let shot = try sb.capture("Screenshot a.png", in: watch)
        f.scan(); f.complete(shot, .retry(after: 3600))
        f.scan(); #expect(probe.seen.count == 1)
        f.retryDeferred()
        f.scan(); #expect(probe.seen.count == 2)
    }

    @Test func inFlightCaptureIsNotDispatchedTwice() throws {
        let sb = Sandbox(), watch = try sb.dir("watch"), probe = Probe()
        let f = probe.finder([watch]); f.start(schedule: false)
        try sb.capture("Screenshot b.png", in: watch)
        f.scan(); f.scan(); f.scan()
        #expect(probe.seen.count == 1)
    }

    // MARK: 2. Fallo de Mover y reintento

    @Test func failedMoveKeepsFileAndSucceedsOnRetry() throws {
        let sb = Sandbox(), watch = try sb.dir("watch")
        let blocker = sb.root.appending(path: "dest")
        try Data().write(to: blocker)                      // "dest" es un archivo: Mover no puede crear la carpeta
        let dest = Destination(name: "t", path: blocker.path)
        var outcomes: [CaptureFinder.Outcome] = []
        var f: CaptureFinder!
        f = CaptureFinder(folders: [watch], excluded: { [] }) { url in
            do { _ = try Mover.move(url, to: dest, name: "x.png", monthly: false, date: Date()); outcomes.append(.finished) }
            catch { outcomes.append(.retry(after: 30)) }
            f.complete(url, outcomes.last!, now: Date(timeIntervalSince1970: 1_000))
        }
        f.start(schedule: false)
        let shot = try sb.capture("Captura de pantalla 2.png", in: watch)

        f.scan(now: Date(timeIntervalSince1970: 1_000))
        #expect(outcomes == [.retry(after: 30)])
        #expect(FileManager.default.fileExists(atPath: shot.path))           // el original sigue intacto

        try FileManager.default.removeItem(at: blocker)                       // el usuario arregla el destino
        f.scan(now: Date(timeIntervalSince1970: 1_031))
        #expect(outcomes == [.retry(after: 30), .finished])
        #expect(!FileManager.default.fileExists(atPath: shot.path))
        #expect(FileManager.default.fileExists(atPath: blocker.appending(path: "x.png").path))
    }

    // MARK: Cierre de la app durante el proceso

    @Test func pendingCaptureSurvivesRestart() throws {
        let sb = Sandbox(), watch = try sb.dir("watch")
        let first = Probe(); var saved: Set<String> = []
        let f1 = first.finder([watch]); f1.onPendingChange = { saved = $0 }
        f1.start(schedule: false)
        let shot = try sb.capture("Captura de pantalla 3.png", in: watch)   // aparece con la app ya en marcha
        f1.scan()                                           // detectada; la app "se cierra" antes de moverla
        #expect(saved == [shot.path])

        let afterRestart = Probe()
        let f2 = afterRestart.finder([watch], pending: saved); f2.start(schedule: false); f2.scan()
        #expect(afterRestart.seen == ["Captura de pantalla 3.png"])

        let withoutPending = Probe()                       // sin lista de pendientes sería un archivo "antiguo"
        let f3 = withoutPending.finder([watch]); f3.start(schedule: false); f3.scan()
        #expect(withoutPending.seen.isEmpty)
    }

    @Test func pendingForgetsFilesTheUserRemoved() throws {
        let sb = Sandbox(), watch = try sb.dir("watch"), probe = Probe()
        let f = probe.finder([watch]); f.start(schedule: false)
        let shot = try sb.capture("Screenshot c.png", in: watch)
        f.scan(); #expect(f.pending == [shot.path])
        try FileManager.default.removeItem(at: shot)
        f.scan(); #expect(f.pending.isEmpty)
    }

    // MARK: 3. Baseline inaccesible y recuperación

    @Test func inaccessibleBaselineDoesNotMoveHistoryOnRecovery() throws {
        let sb = Sandbox(), probe = Probe()
        let watch = sb.root.appending(path: "later", directoryHint: .isDirectory)   // aún no existe / sin permiso
        var statuses: [[String: Bool]] = []
        let f = probe.finder([watch]); f.onStatus = { statuses.append($0) }
        f.start(schedule: false)                            // baseline imposible
        f.scan(); #expect(statuses.last?[watch.path] == false)

        try FileManager.default.createDirectory(at: watch, withIntermediateDirectories: true)   // vuelve el acceso
        try sb.capture("Captura de pantalla vieja.png", in: watch)
        f.scan()
        #expect(probe.seen.isEmpty)                         // lo antiguo no se toca
        #expect(statuses.last?[watch.path] == true)

        try sb.capture("Captura de pantalla nueva.png", in: watch)
        f.scan()
        #expect(probe.seen == ["Captura de pantalla nueva.png"])
    }

    // MARK: 4. Bookmark roto

    @Test func brokenBookmarkIsReportedNotDropped() {
        let ok = WatchedFolder(path: FileManager.default.temporaryDirectory.path,
                               bookmark: Bookmarks.make(FileManager.default.temporaryDirectory) ?? Data())
        let broken = WatchedFolder(path: "/Users/x/Capturas", bookmark: Data([0, 1, 2]))
        #expect(Bookmarks.resolve(broken.bookmark) == nil)
        let r = Bookmarks.resolve([broken, ok])
        #expect(r.broken == ["/Users/x/Capturas"])
        #expect(r.urls.count <= 1)                          // la válida (si el entorno permite bookmarks) se conserva
    }

    // MARK: 5. Solape origen / destino

    @Test func overlapDetection() {
        let desktop = URL(fileURLWithPath: "/Users/x/Desktop", isDirectory: true)
        func covers(_ d: String) -> Bool { FolderOverlap.destinationCovers(URL(fileURLWithPath: d, isDirectory: true), watched: desktop) }
        #expect(covers("/Users/x/Desktop"))                 // igual
        #expect(covers("/Users/x/Desktop/"))                // igual con barra final
        #expect(covers("/Users/x"))                         // padre
        #expect(covers("/"))                                // raíz
        #expect(!covers("/Users/x/Desktop/Capturas"))       // hijo: válido
        #expect(!covers("/Users/x/DesktopOld"))             // prefijo de texto, no de ruta
        #expect(!covers("/Users/x/Pictures"))
    }

    @Test func settingsRejectOverlapsAndFlagLegacyConflicts() {
        var s = AppSettings.makeDefault()
        s.watched = [WatchedFolder(path: "/Users/x/Desktop", bookmark: Data())]
        #expect(s.watchedFolderCovered(byDestination: URL(fileURLWithPath: "/Users/x")))
        #expect(s.watchedFolderCovered(byDestination: URL(fileURLWithPath: "/Users/x/Desktop")))
        #expect(!s.watchedFolderCovered(byDestination: URL(fileURLWithPath: "/Users/x/Pictures/Capturas")))
        #expect(s.conflictingWatched.isEmpty)

        s.destinations = [Destination(name: "d", path: "/Users/x/Desktop")]   // configuración heredada incoherente
        #expect(s.conflictingWatched.map(\.path) == ["/Users/x/Desktop"])
        #expect(s.destinationCovers(watched: URL(fileURLWithPath: "/Users/x/Desktop")))
        #expect(!s.destinationCovers(watched: URL(fileURLWithPath: "/Users/x/Downloads")))
    }

    @Test func finderSkipsWatchedFolderCoveredByDestination() throws {
        let sb = Sandbox(), watch = try sb.dir("watch"), probe = Probe()
        let f = probe.finder([watch], excluded: [sb.root])   // el destino contiene la carpeta vigilada
        f.start(schedule: false)
        try sb.capture("Captura de pantalla 9.png", in: watch)
        f.scan()
        #expect(probe.seen.isEmpty)
    }
}
