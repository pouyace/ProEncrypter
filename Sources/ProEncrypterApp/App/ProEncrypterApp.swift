import AppKit
import EncryptionCore
import SwiftUI

@main
struct ProEncrypterApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var preferences: PreferencesModel
    @StateObject private var viewModel: EncryptionViewModel
    @StateObject private var previewModel: PreviewModel
    @StateObject private var changePasswordModel: ChangePasswordModel

    /// Composition root: the one place where shared objects are created and wired together.
    init() {
        let preferences = PreferencesModel()
        let passwords = RememberedPasswords(vault: KeychainPasswordVault())
        _preferences = StateObject(wrappedValue: preferences)
        let viewModel = EncryptionViewModel(
            processor: FileProcessingService(passwords: passwords),
            preferencesModel: preferences
        )
        _viewModel = StateObject(wrappedValue: viewModel)
        _previewModel = StateObject(wrappedValue: PreviewModel(previewer: FilePreviewService(passwords: passwords)))

        let changePasswordModel = ChangePasswordModel(
            changer: PasswordChangeService(passwords: passwords),
            preferencesModel: preferences
        )
        changePasswordModel.onPasswordChanged = { [weak viewModel] url in
            viewModel?.refreshInspection(for: url)
        }
        _changePasswordModel = StateObject(wrappedValue: changePasswordModel)
    }

    var body: some Scene {
        WindowGroup {
            ContentView(viewModel: viewModel, previewModel: previewModel, changePasswordModel: changePasswordModel)
                .environmentObject(preferences)
                .frame(minWidth: 580, minHeight: 680)
                .onAppear {
                    // Files opened from Finder / the Dock join the queue, even those that
                    // arrived while the app was still launching.
                    appDelegate.fileOpenQueue.attach { [viewModel] urls in viewModel.add(urls) }
                }
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentMinSize)
        .commands { AppCommands(viewModel: viewModel, previewModel: previewModel) }

        Settings {
            SettingsView()
                .environmentObject(preferences)
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    let fileOpenQueue = FileOpenQueue()

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Needed when launched via `swift run` (no app bundle) to get a Dock icon and focus.
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }

    /// Double-clicked `.pxenc` files, "Open With", and files dropped on the Dock icon.
    func application(_ application: NSApplication, open urls: [URL]) {
        fileOpenQueue.enqueue(urls)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }
}

/// Holds URLs the system asked us to open until the UI is ready to receive them.
final class FileOpenQueue {
    private var pending: [URL] = []
    private var handler: (([URL]) -> Void)?

    func attach(_ handler: @escaping ([URL]) -> Void) {
        self.handler = handler
        flush()
    }

    func enqueue(_ urls: [URL]) {
        pending.append(contentsOf: urls)
        flush()
    }

    private func flush() {
        guard let handler, !pending.isEmpty else { return }
        let urls = pending
        pending.removeAll()
        handler(urls)
    }
}
