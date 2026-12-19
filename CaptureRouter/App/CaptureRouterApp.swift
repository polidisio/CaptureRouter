import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // Bajo XCTest no se arranca nada.
        guard ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil else { return }
        MainActor.assumeIsolated {
            AppModel.shared.start()
            if AppModel.shared.settings.needsSetup { OnboardingWindow.show() }
        }
    }
}

@main
struct CaptureRouterApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var model = AppModel.shared

    var body: some Scene {
        MenuBarExtra {
            MenuBarView().environment(model)
        } label: {
            if model.settings.paused { Image(systemName: "pause.circle") } else { Image("MenuBarIcon") }
        }
        Settings { SettingsView().environment(model) }
    }
}
