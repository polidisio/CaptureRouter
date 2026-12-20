import Foundation

/// Un destino no puede ser la carpeta vigilada ni contenerla: el buscador la excluye y la app quedaría inoperativa.
enum FolderOverlap {
    /// true si `dest` es la misma carpeta que `watched` o es una carpeta padre suya.
    static func destinationCovers(_ dest: URL, watched: URL) -> Bool {
        let d = normalized(dest), w = normalized(watched)
        return w == d || w.hasPrefix(d.hasSuffix("/") ? d : d + "/")
    }

    private static func normalized(_ url: URL) -> String {
        url.standardizedFileURL.resolvingSymlinksInPath().path
    }
}

extension AppSettings {
    /// Carpetas vigiladas que algún destino iguala o contiene (configuración que no puede operar).
    var conflictingWatched: [WatchedFolder] {
        watched.filter { w in destinations.contains { FolderOverlap.destinationCovers($0.url, watched: URL(fileURLWithPath: w.path)) } }
    }

    /// ¿Alguna carpeta destino igualaría o contendría `dir` si se vigilara?
    func destinationCovers(watched dir: URL) -> Bool {
        destinations.contains { FolderOverlap.destinationCovers($0.url, watched: dir) }
    }

    /// ¿Alguna carpeta vigilada quedaría igualada o contenida por un destino `dir`?
    func watchedFolderCovered(byDestination dir: URL) -> Bool {
        watched.contains { FolderOverlap.destinationCovers(dir, watched: URL(fileURLWithPath: $0.path)) }
    }
}
