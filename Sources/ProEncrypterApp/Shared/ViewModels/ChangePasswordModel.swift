import EncryptionCore
import Foundation

/// State of the "Change Password…" / "Upgrade Security…" sheet for one or more encrypted files.
///
/// Both re-encrypt at the current security level; upgrading just keeps the password. The sheet can
/// also add or remove a keyfile. With several files, the typed current password (or each file's
/// saved one) unlocks them all, and all of them get the same new password.
@MainActor
final class ChangePasswordModel: ObservableObject {
    /// The files being changed; the sheet is shown while this is non-empty.
    @Published private(set) var targets: [FileItem] = []
    @Published var currentPassword = ""
    @Published var newPassword = ""
    @Published var confirmation = ""
    /// Re-encrypt with the same password (an upgrade of the security level only).
    @Published var keepsPassword = false
    /// Whether the files gain or lose the keyfile requirement; only offered choices are valid.
    @Published var keyfileChange: KeyfileChange = .keep
    @Published private(set) var isWorking = false
    @Published private(set) var errorMessage: String?

    /// Called after a successful change, so the queue can refresh the row.
    var onPasswordChanged: (@MainActor (URL) -> Void)?

    /// The main window's keyfile when the sheet opened; needed for files that require one.
    private(set) var keyfile: Keyfile?

    private let changer: PasswordChanging
    private let preferencesModel: PreferencesModel

    init(changer: PasswordChanging = PasswordChangeService(), preferencesModel: PreferencesModel) {
        self.changer = changer
        self.preferencesModel = preferencesModel
    }

    // MARK: - Derived state

    var isPresented: Bool { !targets.isEmpty }

    /// "photo.jpg.pxenc", or "3 files" for a group.
    var subject: String {
        targets.count == 1 ? targets[0].name : String(localized: "\(targets.count) files")
    }

    /// Some files need a keyfile and none is selected: they cannot be opened.
    var isMissingKeyfile: Bool { keyfile == nil && targets.contains(where: \.requiresKeyfile) }

    /// `.add` needs a chosen keyfile and a file without one; `.remove` a file that has one.
    var availableKeyfileChanges: [KeyfileChange] {
        var changes: [KeyfileChange] = [.keep]
        if keyfile != nil, targets.contains(where: { !$0.requiresKeyfile }) { changes.append(.add) }
        if targets.contains(where: \.requiresKeyfile) { changes.append(.remove) }
        return changes
    }


    /// The current password may be left empty only if every file has a saved one.
    var needsCurrentPassword: Bool { targets.contains { !$0.hasRememberedPassword } }
    var newPasswordStrength: PasswordStrength { PasswordStrength.evaluate(newPassword) }
    var showsMismatchWarning: Bool { !confirmation.isEmpty && newPassword != confirmation }

    /// The level the file will have afterwards.
    var targetLevel: SecurityLevel { preferencesModel.preferences.securityLevel }

    /// What the sheet does with the current choices: a new password, the same one at a stronger
    /// level, or only the keyfile requirement changes.
    var title: String {
        guard keepsPassword else { return String(localized: "Change Password") }
        return keyfileChange == .keep ? String(localized: "Upgrade Security") : String(localized: "Change Keyfile")
    }

    var submitTitle: String {
        guard keepsPassword else { return String(localized: "Change Password") }
        return keyfileChange == .keep ? String(localized: "Upgrade") : String(localized: "Change Keyfile")
    }

    var canSubmit: Bool {
        guard isPresented, !isWorking, !isMissingKeyfile, !needsCurrentPassword || !currentPassword.isEmpty else { return false }
        guard availableKeyfileChanges.contains(keyfileChange) else { return false }
        if keepsPassword { return true }
        return !newPassword.isEmpty && newPassword == confirmation && newPassword != currentPassword
    }

    // MARK: - Actions

    func begin(_ item: FileItem, keepingPassword: Bool = false, keyfile: Keyfile? = nil) {
        begin([item], keepingPassword: keepingPassword, keyfile: keyfile)
    }

    /// Opens the sheet for the encrypted files among `items`; does nothing if there are none.
    func begin(_ items: [FileItem], keepingPassword: Bool = false, keyfile: Keyfile? = nil) {
        let encrypted = items.filter { $0.operation == .decrypt }
        guard !encrypted.isEmpty, !isWorking else { return }
        clearFields()
        self.keyfile = keyfile
        keepsPassword = keepingPassword
        targets = encrypted
    }

    func dismiss() {
        guard !isWorking else { return }
        targets = []
        keyfile = nil
        clearFields()
    }

    @discardableResult
    func generatePassword() -> String {
        let generated = PasswordGenerator.generate()
        newPassword = generated
        confirmation = generated
        return generated
    }

    /// Changes the files one after another. One failure does not stop the rest; afterwards the
    /// sheet closes if all succeeded, or stays open with only the files that failed.
    @discardableResult
    func submit() -> Task<Void, Never>? {
        guard canSubmit else { return nil }
        let targets = targets
        let keyfile = keyfile
        let preferences = preferencesModel.preferences
        let old = currentPassword
        let new: String? = keepsPassword ? nil : newPassword
        let keyfileChange = keyfileChange
        isWorking = true
        errorMessage = nil

        return Task {
            var failures: [(item: FileItem, error: Error)] = []
            for target in targets {
                do {
                    let change = PasswordChange(
                        oldPassword: old,
                        newPassword: new,
                        securityLevel: preferences.securityLevel,
                        remembersPassword: preferences.remembersPasswords,
                        keyfile: keyfile,
                        keyfileChange: keyfileChange
                    )
                    try await changer.changePassword(of: target.url, change, progress: nil)
                    onPasswordChanged?(target.url)
                } catch {
                    failures.append((target, error))
                }
            }
            isWorking = false
            guard let first = failures.first else { return dismiss() }
            self.targets = failures.map(\.item)
            if !availableKeyfileChanges.contains(self.keyfileChange) { self.keyfileChange = .keep }
            errorMessage = failures.count == 1 && targets.count == 1
                ? first.error.localizedDescription
                : Self.groupFailureMessage(failed: failures.count, of: targets.count, first: first)
        }
    }

    private static func groupFailureMessage(failed: Int, of total: Int, first: (item: FileItem, error: Error)) -> String {
        String(localized: "\(failed) of \(total) files were not changed.") + " "
            + first.item.name + ": " + first.error.localizedDescription
    }

    private func clearFields() {
        currentPassword = ""
        newPassword = ""
        confirmation = ""
        keepsPassword = false
        keyfileChange = .keep
        errorMessage = nil
    }
}
