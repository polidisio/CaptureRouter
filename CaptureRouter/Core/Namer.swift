import Foundation
import Vision
import FoundationModels
import OSLog

private let log = Logger(subsystem: "com.polidisio.CaptureRouter", category: "namer")

@Generable
struct NombreCaptura {
    @Guide(description: "Short title, 3 to 6 words, describing the screenshot content. No file extension or date.")
    var titulo: String
}

enum Namer {
    // MARK: Puro (testeable)

    /// Convierte texto libre en slug ASCII con guiones, máx `limit` caracteres.
    static func sanitize(_ text: String, limit: Int = 60) -> String {
        let folded = text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .init(identifier: "es"))
        var out = ""
        var lastDash = true
        for ch in folded.unicodeScalars {
            if ch.isASCII, CharacterSet.alphanumerics.contains(ch) {
                out.unicodeScalars.append(ch); lastDash = false
            } else if !lastDash {
                out.append("-"); lastDash = true
            }
        }
        while out.hasSuffix("-") { out.removeLast() }
        if out.count > limit {
            out = String(out.prefix(limit))
            if let i = out.lastIndex(of: "-"), out.distance(from: out.startIndex, to: i) > limit / 2 { out = String(out[..<i]) }
            while out.hasSuffix("-") { out.removeLast() }
        }
        return out
    }

    /// Respaldo sin IA: primeras líneas con texto "de título" del OCR (orden de arriba a abajo).
    static func heuristicSlug(_ text: String, maxWords: Int = 6) -> String? {
        var words: [String] = []
        for raw in text.split(whereSeparator: \.isNewline).prefix(12) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            guard line.filter(\.isLetter).count >= 4, !line.contains("@"), !line.lowercased().hasPrefix("http") else { continue }
            words += line.split(separator: " ").map(String.init)
            if words.count >= 3 { break }
        }
        let slug = sanitize(words.prefix(maxWords).joined(separator: " "))
        return slug.isEmpty ? nil : slug
    }

    /// Texto para Ajustes: estado del modelo local.
    static var aiStatus: String {
        switch SystemLanguageModel.default.availability {
        case .available: return String(localized: "IA local disponible")
        case .unavailable(let reason):
            let why = String(describing: reason)
            return String(localized: "IA local no disponible (\(why)); se nombra con el texto de la captura")
        }
    }

    static func fileName(date: Date, app: String?, slug: String?, ext: String) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        let appPart = app.map { sanitize($0, limit: 20) }.flatMap { $0.isEmpty ? nil : $0 }
        if let slug, !slug.isEmpty {
            f.dateFormat = "yyyy-MM-dd"
            return [f.string(from: date), appPart, slug].compactMap { $0 }.joined(separator: "_") + "." + ext
        }
        f.dateFormat = "yyyy-MM-dd_HH-mm-ss"
        return [f.string(from: date), appPart].compactMap { $0 }.joined(separator: "_") + "." + ext
    }

    // MARK: OCR + IA on-device

    static func ocr(_ url: URL) async -> String {
        await Task.detached(priority: .utility) {
            let req = VNRecognizeTextRequest()
            req.recognitionLevel = .fast   // .accurate tardaba ~40 s por captura; para nombrar basta .fast
            req.usesLanguageCorrection = false
            req.recognitionLanguages = ["es-ES", "en-US"]
            let handler = VNImageRequestHandler(url: url)
            guard (try? handler.perform([req])) != nil else { return "" }
            return (req.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n")
        }.value
    }

    /// Idioma de los títulos: el de la interfaz (es/en), en inglés para el modelo.
    static var titleLanguage: String {
        let code = Bundle.main.preferredLocalizations.first ?? "en"
        return Locale(identifier: "en").localizedString(forLanguageCode: code) ?? "English"
    }

    /// Slug sugerido por el modelo local; nil si no hay modelo/texto útil.
    static func suggestSlug(text: String, app: String?) async -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 12 else { return heuristicSlug(trimmed) }
        guard case .available = SystemLanguageModel.default.availability else { return heuristicSlug(trimmed) }
        let session = LanguageModelSession(instructions: "You name screenshots. Reply only with a short, descriptive title written in \(titleLanguage).")
        let prompt = "App: \(app ?? "unknown")\nText visible in the screenshot:\n\(String(trimmed.prefix(800)))"
        do {
            let r = try await withTimeout(seconds: 20) { try await session.respond(to: prompt, generating: NombreCaptura.self) }
            let s = sanitize(r.content.titulo)
            return s.isEmpty ? nil : s
        } catch {
            log.error("suggestSlug falló: \(String(describing: error), privacy: .public)")
            return heuristicSlug(trimmed)
        }
    }

    /// Ejecuta `op`; lanza CancellationError si supera `seconds`.
    static func withTimeout<T: Sendable>(seconds: Double, _ op: @escaping @Sendable () async throws -> T) async throws -> T {
        try await withThrowingTaskGroup(of: T.self) { group in
            group.addTask { try await op() }
            group.addTask { try await Task.sleep(for: .seconds(seconds)); throw CancellationError() }
            defer { group.cancelAll() }
            return try await group.next()!
        }
    }
}
