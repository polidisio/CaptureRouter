import Foundation

enum Router {
    /// Reglas en orden; primera que coincide gana. Si ninguna, destino por defecto (o el primero). nil si no hay destinos.
    static func route(appName: String?, bundleID: String?, text: String, settings: AppSettings) -> Destination? {
        let byID = Dictionary(uniqueKeysWithValues: settings.destinations.map { ($0.id, $0) })
        for rule in settings.rules {
            guard let dest = byID[rule.destinationID], !rule.match.isEmpty else { continue }
            switch rule.kind {
            case .app:
                let m = rule.match.lowercased()
                if appName?.lowercased() == m || bundleID?.lowercased() == m { return dest }
            case .keyword:
                if text.range(of: rule.match, options: [.caseInsensitive, .diacriticInsensitive]) != nil { return dest }
            }
        }
        return settings.defaultDestinationID.flatMap { byID[$0] } ?? settings.destinations.first
    }
}
