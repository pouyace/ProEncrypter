import EncryptionCore
import Foundation

/// State of the "Change Password…" sheet for one encrypted file.
@MainActor
final class ChangePasswordModel: ObservableObject {
    /// The file being changed; non-nil while the sheet is shown.
    @Published private(set) var target: FileItem?
    @Published var currentPassword = ""
    @Published var newPassword = ""
    @Published var confirmation = ""
    @Published private(set) var isWorking = false
    @Published private(set) var errorMessage: String?

    /// Called after a successful change, so the queue can refresh the row.
    var onPasswordChanged: (@MainActor (URL) -> Void)?

    private let changer: PasswordChanging
    private let preferencesModel: PreferencesModel

    init(changer: PasswordChanging = PasswordChangeService(), preferencesModel: PreferencesModel) {
        self.changer = changer
        self.preferencesModel = preferencesModel
    }

    // MARK: - Derived state

    /// With a saved password the current one may be left empty.
    var needsCurrentPassword: Bool { !(target?.hasRememberedPassword ?? false) }
    var newPasswordStrength: PasswordStrength { PasswordStrength.evaluate(newPassword) }
    var showsMismatchWarning: Bool { !confirmation.isEmpty && newPassword != confirmation }

    var canSubmit: Bool {
        target != nil
            && !isWorking
            && (!needsCurrentPassword || !currentPassword.isEmpty)
            && !newPassword.isEmpty
            && newPassword == confirmation
            && newPassword != currentPassword
    }

    // MARK: - Actions

    func begin(_ item: FileItem) {
        guard item.operation == .decrypt, !isWorking else { return }
        clearFields()
        target = item
    }

    func dismiss() {
        guard !isWorking else { return }
        target = nil
        clearFields()
    }

    @discardableResult
    func generatePassword() -> String {
        let generated = PasswordGenerator.generate()
        newPassword = generated
        confirmation = generated
        return generated
    }

    @discardableResult
    func submit() -> Task<Void, Never>? {
        guard canSubmit, let target else { return nil }
        let preferences = preferencesModel.preferences
        let (old, new) = (currentPassword, newPassword)
        isWorking = true
        errorMessage = nil

        return Task {
            do {
                try await changer.changePassword(
                    of: target.url,
                    from: old,
                    to: new,
                    securityLevel: preferences.securityLevel,
                    remembersPassword: preferences.remembersPasswords
                )
                isWorking = false
                onPasswordChanged?(target.url)
                dismiss()
            } catch {
                isWorking = false
                errorMessage = error.localizedDescription
            }
        }
    }

    private func clearFields() {
        currentPassword = ""
        newPassword = ""
        confirmation = ""
        errorMessage = nil
    }
}
