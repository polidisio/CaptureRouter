import Foundation

/// Apps instaladas (nombre tal como lo muestra Finder, que coincide con `localizedName` de la app en ejecución).
enum InstalledApps {
    static func list() -> [String] {
        let fm = FileManager.default
        let home = fm.homeDirectoryForCurrentUser.path
        let roots = ["/Applications", "/Applications/Utilities", "/System/Applications", "/System/Applications/Utilities", "\(home)/Applications"]
        var names = Set<String>()
        for root in roots {
            guard let items = try? fm.contentsOfDirectory(atPath: root) else { continue }
            for item in items where item.hasSuffix(".app") {
                names.insert(fm.displayName(atPath: root + "/" + item).replacingOccurrences(of: ".app", with: ""))
            }
            // Carpetas de suites (p. ej. /Applications/Microsoft Office/…): un nivel más.
            for item in items where !item.hasSuffix(".app") && root == "/Applications" {
                var isDir: ObjCBool = false
                guard fm.fileExists(atPath: root + "/" + item, isDirectory: &isDir), isDir.boolValue,
                      let sub = try? fm.contentsOfDirectory(atPath: root + "/" + item) else { continue }
                for s in sub where s.hasSuffix(".app") {
                    names.insert(fm.displayName(atPath: root + "/" + item + "/" + s).replacingOccurrences(of: ".app", with: ""))
                }
            }
        }
        return names.sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
    }
}
