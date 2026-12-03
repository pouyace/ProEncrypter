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
    @StateObject private var textModel: TextEncryptionModel

    /// Composition root: the one place where shared objects are created and wired together.
    init() {
        let preferences = PreferencesModel()
        let passwords = RememberedPasswords(vault: KeychainPasswordVault())
        let passwordChanger = PasswordChangeService(passwords: passwords)
        _preferences = StateObject(wrappedValue: preferences)
        let viewModel = EncryptionViewModel(
            processor: FileProcessingService(passwords: passwords),
            preferencesModel: preferences,
            passwordChanger: passwordChanger
        )
        _viewModel = StateObject(wrappedValue: viewModel)
        _previewModel = StateObject(wrappedValue: PreviewModel(previewer: FilePreviewService(passwords: passwords)))

        let changePasswordModel = ChangePasswordModel(
            changer: passwordChanger,
            preferencesModel: preferences
        )
        changePasswordModel.onPasswordChanged = { [weak viewModel] url in
            viewModel?.refreshInspection(for: url)
        }
        _changePasswordModel = StateObject(wrappedValue: changePasswordModel)
        _textModel = StateObject(wrappedValue: TextEncryptionModel(preferencesModel: preferences))
    }

    var body: some Scene {
        WindowGroup {
            ContentView(
                viewModel: viewModel,
                previewModel: previewModel,
                changePasswordModel: changePasswordModel,
                textModel: textModel
            )
                .environmentObject(preferences)
                .frame(minWidth: 580, minHeight: 680)
                .onAppear {
                    // Files opened from Finder / the Dock join the queue, even those that
                    // arrived while the app was still launching.
                    appDelegate.fileOpenQueue.attach { [viewModel] urls in viewModel.add(urls) }
                    appDelegate.startActivityMonitor(
                        onTick: { [viewModel] in viewModel.clearPasswordIfIdle() },
                        onLock: { [viewModel, changePasswordModel, textModel] in
                            // Every password field follows the same auto-clear choice; the text
                            // sheet also forgets the message it shows.
                            guard viewModel.systemDidLock() else { return }
                            changePasswordModel.dismiss()
                            textModel.dismiss()
                        }
                    )
                }
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentMinSize)
        .commands { AppCommands(viewModel: viewModel, previewModel: previewModel, textModel: textModel) }

        Settings {
            SettingsView()
                .environmentObject(preferences)
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    let fileOpenQueue = FileOpenQueue()
    private var activityMonitor: SystemActivityMonitor?

    /// Starts watching for idle time and screen locks (once, however often the window appears).
    @MainActor
    func startActivityMonitor(onTick: @escaping SystemActivityMonitor.Handler, onLock: @escaping SystemActivityMonitor.Handler) {
        guard activityMonitor == nil else { return }
        let monitor = SystemActivityMonitor(onTick: onTick, onLock: onLock)
        monitor.start()
        activityMonitor = monitor
    }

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
