import Foundation

/// Permisos persistentes de App Sandbox: el usuario elige una carpeta una vez y la app la recuerda.
enum Bookmarks {
    static func make(_ url: URL) -> Data? {
        try? url.bookmarkData(options: .withSecurityScope, includingResourceValuesForKeys: nil, relativeTo: nil)
    }

    /// Resuelve y abre el acceso (se mantiene abierto mientras la app vive).
    static func resolve(_ data: Data) -> URL? {
        var stale = false
        guard let url = try? URL(resolvingBookmarkData: data, options: .withSecurityScope, relativeTo: nil, bookmarkDataIsStale: &stale) else { return nil }
        _ = url.startAccessingSecurityScopedResource()
        return url
    }

    /// Resuelve las carpetas vigiladas; las que no se pueden resolver se devuelven aparte (no se pierden en silencio).
    static func resolve(_ folders: [WatchedFolder]) -> (urls: [URL], broken: [String]) {
        var urls: [URL] = [], broken: [String] = []
        for f in folders { if let u = resolve(f.bookmark) { urls.append(u) } else { broken.append(f.path) } }
        return (urls, broken)
    }
}
