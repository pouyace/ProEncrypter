import EncryptionCore
import SwiftUI

@main
struct ProEncrypterPhoneApp: App {
    @UIApplicationDelegateAdaptor(PhoneAppDelegate.self) private var appDelegate
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var preferences: PreferencesModel
    @StateObject private var viewModel: EncryptionViewModel
    @StateObject private var previewModel: PreviewModel
    @StateObject private var textModel: TextEncryptionModel
    @StateObject private var changePasswordModel: ChangePasswordModel
    @StateObject private var identity: IdentityModel
    @StateObject private var contacts: ContactsModel
    private let imports = ImportedFileStore()

    /// Composition root: the same shared models as the Mac app, wired to iPhone services.
    init() {
        // Copies left by a previous run (the app may have been killed) are never reused.
        ImportedFileStore().removeAll()
        OpenedCopyStore().removeAll()

        let preferences = PreferencesModel()
        // Picked files are private copies, so results go to the app's Documents folder.
        // Set at every launch: the folder's path changes when the app is updated.
        preferences.preferences.outputDirectory = PhoneFolders.documents
        _preferences = StateObject(wrappedValue: preferences)

        // Saved passwords are handed out only after Face ID / Touch ID or the passcode.
        let passwords = RememberedPasswords(vault: KeychainPasswordVault(requiresUserPresence: true))
        let passwordChanger = PasswordChangeService(passwords: passwords)
        let viewModel = EncryptionViewModel(
            processor: FileProcessingService(passwords: passwords),
            preferencesModel: preferences,
            notifier: PhoneBatchNotifier(),
            passwordChanger: passwordChanger
        )
        _viewModel = StateObject(wrappedValue: viewModel)

        let changePasswordModel = ChangePasswordModel(changer: passwordChanger, preferencesModel: preferences)
        changePasswordModel.onPasswordChanged = { [weak viewModel] url in
            viewModel?.refreshInspection(for: url)
            viewModel?.noteOpened(url)
            // The queue holds a private copy; the re-encrypted file must also reach the user.
            try? PhoneFolders.keepCopy(of: url)
        }
        _changePasswordModel = StateObject(wrappedValue: changePasswordModel)

        // "Open in…" on the iPhone is the share sheet, fed by the same short-lived private copy.
        _previewModel = StateObject(wrappedValue: PreviewModel(
            previewer: FilePreviewService(passwords: passwords),
            openFile: { url in Task { @MainActor in ShareSheet.present([url]) } },
            // Apps receiving a shared file copy it first, so the private copy can go with the preview.
            removesCopiesOnClose: { true }
        ))
        let identity = IdentityModel()
        _identity = StateObject(wrappedValue: identity)
        let contacts = ContactsModel { [weak identity] in identity?.card }
        _contacts = StateObject(wrappedValue: contacts)
        let textModel = TextEncryptionModel(
            preferencesModel: preferences,
            keyfileProvider: { [weak viewModel] in viewModel?.keyfile }
        )
        // Senders of files and messages sent to My Key are named from Contacts.
        viewModel.contactName = { [weak contacts] in contacts?.name(of: $0) }
        textModel.contactName = { [weak contacts] in contacts?.name(of: $0) }
        _textModel = StateObject(wrappedValue: textModel)
    }

    var body: some Scene {
        WindowGroup {
            PhoneRootView(
                viewModel: viewModel,
                previewModel: previewModel,
                textModel: textModel,
                changePasswordModel: changePasswordModel,
                imports: imports,
                quickActions: .shared
            )
            .environmentObject(preferences)
            .environmentObject(identity)
            .environmentObject(contacts)
            .addingSenders(to: contacts) { [viewModel, textModel] in
                viewModel.refreshSenders()
                textModel.refreshSender()
            }
            .onReceive(Timer.publish(every: 15, on: .main, in: .common).autoconnect()) { _ in
                viewModel.clearPasswordIfIdle()
            }
        }
        .onChange(of: scenePhase) { phase in
            // Leaving the app counts as locking the Mac: with auto-clear on, passwords and
            // anything decrypted on screen are wiped before the app-switcher snapshot.
            guard phase == .background, viewModel.systemDidLock() else { return }
            textModel.dismiss()
            changePasswordModel.dismiss()
            previewModel.dismiss()
            previewModel.removeOpenedCopies()
        }
    }
}
