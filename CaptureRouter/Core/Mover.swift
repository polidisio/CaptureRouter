import Foundation

enum Mover {
    /// URL libre en `dir` para `name`; añade -2, -3… si existe.
    static func uniqueURL(in dir: URL, name: String, fm: FileManager = .default) -> URL {
        let base = (name as NSString).deletingPathExtension
        let ext = (name as NSString).pathExtension
        var url = dir.appending(path: name)
        var n = 2
        while fm.fileExists(atPath: url.path) {
            url = dir.appending(path: ext.isEmpty ? "\(base)-\(n)" : "\(base)-\(n).\(ext)")
            n += 1
        }
        return url
    }

    /// Mueve (nunca borra). Lanza si falla; el original queda intacto.
    static func move(_ src: URL, to dest: Destination, name: String, monthly: Bool, date: Date, fm: FileManager = .default) throws -> URL {
        var dir = dest.url
        if monthly {
            let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM"
            dir.append(path: f.string(from: date), directoryHint: .isDirectory)
        }
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        let target = uniqueURL(in: dir, name: name, fm: fm)
        try fm.moveItem(at: src, to: target)
        return target
    }
}
