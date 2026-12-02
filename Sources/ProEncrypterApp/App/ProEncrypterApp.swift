import AppKit
import SwiftUI

@main
struct ProEncrypterApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var preferences: PreferencesModel
    @StateObject private var viewModel: EncryptionViewModel

    /// Composition root: the one place where shared objects are created and wired together.
    init() {
        let preferences = PreferencesModel()
        _preferences = StateObject(wrappedValue: preferences)
        _viewModel = StateObject(wrappedValue: EncryptionViewModel(preferencesModel: preferences))
    }

    var body: some Scene {
        WindowGroup {
            ContentView(viewModel: viewModel)
                .environmentObject(preferences)
                .frame(minWidth: 580, minHeight: 680)
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentMinSize)

        Settings {
            SettingsView()
                .environmentObject(preferences)
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // Needed when launched via `swift run` (no app bundle) to get a Dock icon and focus.
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }
}
