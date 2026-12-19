import Foundation

struct Destination: Codable, Identifiable, Hashable, Sendable {
    var id = UUID()
    var name: String
    var path: String
    var bookmark: Data? = nil      // permiso de App Sandbox para escribir aquí
    var url: URL { URL(fileURLWithPath: path, isDirectory: true) }
}

struct WatchedFolder: Codable, Hashable, Sendable {
    var path: String
    var bookmark: Data
}

struct Rule: Codable, Identifiable, Hashable, Sendable {
    enum Kind: String, Codable, CaseIterable, Sendable {
        case app      // coincide con nombre o bundle id de la app frontal
        case keyword  // coincide con texto OCR
    }
    var id = UUID()
    var kind: Kind
    var match: String
    var destinationID: UUID
}

struct AppSettings: Codable, Sendable {
    var destinations: [Destination] = []
    var rules: [Rule] = []
    var defaultDestinationID: UUID? = nil
    var monthlySubfolder = true
    var paused = false
    var watched: [WatchedFolder] = []

    /// Hace falta elegir al menos una carpeta a vigilar y un destino.
    var needsSetup: Bool { destinations.isEmpty || watched.isEmpty }

    static func makeDefault() -> AppSettings { AppSettings() }
}

struct MoveRecord: Identifiable, Sendable {
    let id = UUID()
    let from: URL   // ubicación original
    let to: URL
    let date: Date
}
