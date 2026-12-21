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
    @StateObject private var identity: IdentityModel
    @StateObject private var contacts: ContactsModel

    /// Composition root: the one place where shared objects are created and wired together.
    init() {
        let preferences = PreferencesModel()
        let passwords = RememberedPasswords(vault: KeychainPasswordVault())
        let passwordChanger = PasswordChangeService(passwords: passwords)
        _preferences = StateObject(wrappedValue: preferences)
        let viewModel = EncryptionViewModel(
            processor: FileProcessingService(passwords: passwords),
            preferencesModel: preferences,
            notifier: SystemBatchNotifier(),
            passwordChanger: passwordChanger
        )
        _viewModel = StateObject(wrappedValue: viewModel)
        let previewModel = PreviewModel(
            previewer: FilePreviewService(passwords: passwords),
            openFile: { NSWorkspace.shared.open($0) },
            removesCopiesOnClose: { [preferences] in preferences.preferences.removesOpenedCopiesOnClose }
        )
        previewModel.onPreviewed = { [weak viewModel] url in viewModel?.noteOpened(url) }
        _previewModel = StateObject(wrappedValue: previewModel)

        let changePasswordModel = ChangePasswordModel(
            changer: passwordChanger,
            preferencesModel: preferences
        )
        changePasswordModel.onPasswordChanged = { [weak viewModel] url in
            viewModel?.refreshInspection(for: url)
            viewModel?.noteOpened(url)
        }
        _changePasswordModel = StateObject(wrappedValue: changePasswordModel)
        let textModel = TextEncryptionModel(
            preferencesModel: preferences,
            keyfileProvider: { [weak viewModel] in viewModel?.keyfile }
        )
        textModel.onBlockSaved = { [weak viewModel] url in viewModel?.add([url]) }
        _textModel = StateObject(wrappedValue: textModel)
        let identity = IdentityModel()
        _identity = StateObject(wrappedValue: identity)
        let contacts = ContactsModel { [weak identity] in identity?.card }
        _contacts = StateObject(wrappedValue: contacts)
        // Senders of files and messages sent to My Key are named from Contacts.
        viewModel.contactName = { [weak contacts] in contacts?.name(of: $0) }
        textModel.contactName = { [weak contacts] in contacts?.name(of: $0) }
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
                // The "Encrypt for" pickers in the main window and the text sheet read Contacts.
                .environmentObject(identity)
                .environmentObject(contacts)
                .addingSenders(to: contacts) { [viewModel, textModel] in
                    viewModel.refreshSenders()
                    textModel.refreshSender()
                }
                .frame(minWidth: 580, minHeight: 680)
                .onAppear {
                    // Files opened from Finder / the Dock join the queue, even those that
                    // arrived while the app was still launching.
                    appDelegate.fileOpenQueue.attach { [viewModel] urls in viewModel.add(urls) }
                    appDelegate.textQueue.attach { [textModel] texts in
                        if let text = texts.last { textModel.receive(text) }
                    }
                    appDelegate.startActivityMonitor(
                        onTick: { [viewModel] in viewModel.clearPasswordIfIdle() },
                        onLock: { [viewModel, changePasswordModel, textModel, previewModel] in
                            // Every password field follows the same auto-clear choice; the text
                            // sheet and the preview also stop showing decrypted content.
                            guard viewModel.systemDidLock() else { return }
                            changePasswordModel.dismiss()
                            textModel.dismiss()
                            previewModel.dismiss()
                            previewModel.removeOpenedCopies()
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
                .environmentObject(identity)
                .environmentObject(contacts)
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    let fileOpenQueue = FileOpenQueue()
    /// Text sent from another app's Services menu, waiting for the text sheet.
    let textQueue = DeliveryQueue<String>()
    private lazy var servicesProvider = ServicesProvider(files: fileOpenQueue, texts: textQueue)
    private var activityMonitor: SystemActivityMonitor?

    /// Starts watching for idle time and screen locks (once, however often the window appears).
    @MainActor
    func startActivityMonitor(onTick: @escaping SystemActivityMonitor.Handler, onLock: @escaping SystemActivityMonitor.Handler) {
        guard activityMonitor == nil else { return }
        let monitor = SystemActivityMonitor(onTick: onTick, onLock: onLock)
        monitor.start()
        activityMonitor = monitor
    }

    func applicationWillTerminate(_ notification: Notification) {
        // Decrypted copies opened in other apps never outlive the app.
        OpenedCopyStore().removeAll()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Left over if the app crashed or was force-quit last time.
        OpenedCopyStore().removeAll()
        // Needed when launched via `swift run` (no app bundle) to get a Dock icon and focus.
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        // Right-click → Services in Finder and in any app with selected text.
        NSApp.servicesProvider = servicesProvider
        NSUpdateDynamicServices()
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
