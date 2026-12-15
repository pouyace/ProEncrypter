import EncryptionCore
import SwiftUI

@main
struct ProEncrypterPhoneApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var preferences: PreferencesModel
    @StateObject private var viewModel: EncryptionViewModel
    @StateObject private var previewModel: PreviewModel
    @StateObject private var textModel: TextEncryptionModel
    private let imports = ImportedFileStore()

    /// Composition root: the same shared models as the Mac app, wired to iPhone services.
    init() {
        // Copies left by a previous run (the app may have been killed) are never reused.
        ImportedFileStore().removeAll()
        OpenedCopyStore().removeAll()

        let preferences = PreferencesModel()
        // Picked files are private copies, so results go to the app's Documents folder, which the
        // Files app shows under "On My iPhone › ProEncrypter". Set at every launch: the folder's
        // path changes when the app is updated.
        preferences.preferences.outputDirectory = Self.documentsFolder
        _preferences = StateObject(wrappedValue: preferences)

        let passwords = RememberedPasswords(vault: KeychainPasswordVault())
        let viewModel = EncryptionViewModel(
            processor: FileProcessingService(passwords: passwords),
            preferencesModel: preferences,
            notifier: PhoneBatchNotifier(),
            passwordChanger: PasswordChangeService(passwords: passwords)
        )
        _viewModel = StateObject(wrappedValue: viewModel)

        // "Open in…" on the iPhone is the share sheet, fed by the same short-lived private copy.
        _previewModel = StateObject(wrappedValue: PreviewModel(
            previewer: FilePreviewService(passwords: passwords),
            openFile: { url in Task { @MainActor in ShareSheet.present([url]) } }
        ))
        _textModel = StateObject(wrappedValue: TextEncryptionModel(
            preferencesModel: preferences,
            keyfileProvider: { [weak viewModel] in viewModel?.keyfile }
        ))
    }

    var body: some Scene {
        WindowGroup {
            PhoneRootView(
                viewModel: viewModel,
                previewModel: previewModel,
                textModel: textModel,
                imports: imports
            )
            .environmentObject(preferences)
            .onReceive(Timer.publish(every: 15, on: .main, in: .common).autoconnect()) { _ in
                viewModel.clearPasswordIfIdle()
            }
        }
        .onChange(of: scenePhase) { phase in
            // Leaving the app counts as locking the Mac: with auto-clear on, passwords and
            // anything decrypted on screen are wiped before the app-switcher snapshot.
            guard phase == .background, viewModel.systemDidLock() else { return }
            textModel.dismiss()
            previewModel.dismiss()
            previewModel.removeOpenedCopies()
        }
    }

    private static var documentsFolder: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }
}
