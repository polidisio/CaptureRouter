import AppKit

/// Recuerda la última app frontal distinta de la UI de captura.
@MainActor
final class AppTracker {
    private(set) var name: String?
    private(set) var bundleID: String?
    private var token: NSObjectProtocol?

    init() {
        record(NSWorkspace.shared.frontmostApplication)
        token = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { [weak self] note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            MainActor.assumeIsolated { self?.record(app) }
        }
    }

    private func record(_ app: NSRunningApplication?) {
        guard let app, app.bundleIdentifier != "com.apple.screencaptureui",
              app.bundleIdentifier != Bundle.main.bundleIdentifier else { return }
        name = app.localizedName; bundleID = app.bundleIdentifier
    }
}
