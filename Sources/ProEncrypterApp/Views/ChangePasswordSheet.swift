import AppKit
import EncryptionCore
import SwiftUI

/// Re-locks one or more encrypted files in place: with a new password, or the same one at a stronger level.
struct ChangePasswordSheet: View {
    @ObservedObject var model: ChangePasswordModel
    @State private var isRevealed = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            header

            if model.needsCurrentPassword {
                PasswordField(title: "Current password", text: $model.currentPassword, isRevealed: $isRevealed)
            } else {
                Label("The password saved in Keychain will be used.", systemImage: "key.fill")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }

            Divider()

            Toggle("Keep the current password", isOn: $model.keepsPassword)
                .disabled(model.isWorking)

            if !model.keepsPassword {
                newPasswordFields
            }
            if model.availableKeyfileChanges.count > 1 {
                keyfilePicker
            }
            if model.isMissingKeyfile {
                Label("These files need a keyfile. Choose it in the main window first.", systemImage: "key.horizontal.fill")
                    .font(.caption)
                    .foregroundStyle(.purple)
            }
            if let error = model.errorMessage {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundStyle(.red)
            }

            Label("Re-encrypted at \(model.targetLevel.title) security, in place — the contents are never written to disk unencrypted.", systemImage: "shield.lefthalf.filled")
                .font(.caption)
                .foregroundStyle(.secondary)

            footer
        }
        .padding(22)
        .frame(width: 440)
        .interactiveDismissDisabled(model.isWorking)
    }

    @ViewBuilder
    private var newPasswordFields: some View {
        HStack {
            StrengthMeter(strength: model.newPasswordStrength)
            Spacer()
            Button {
                let generated = model.generatePassword()
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(generated, forType: .string)
                isRevealed = true
            } label: {
                Label("Generate", systemImage: "wand.and.stars")
            }
            .buttonStyle(.borderless)
            .help("Create a strong random password and copy it to the clipboard")
        }
        PasswordField(title: "New password", text: $model.newPassword, isRevealed: $isRevealed)
        PasswordField(title: "Confirm new password", text: $model.confirmation, isRevealed: $isRevealed)

        if model.showsMismatchWarning {
            Label("Passwords don't match", systemImage: "exclamationmark.circle.fill")
                .font(.caption)
                .foregroundStyle(.red)
        }
    }

    @ViewBuilder
    private var keyfilePicker: some View {
        Picker("Keyfile", selection: $model.keyfileChange) {
            ForEach(model.availableKeyfileChanges, id: \.self) { change in
                Text(change.title).tag(change)
            }
        }
        .disabled(model.isWorking)
        if let explanation = model.keyfileChange.explanation {
            Label(explanation, systemImage: "key.horizontal.fill")
                .font(.caption)
                .foregroundStyle(.purple)
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            Image(systemName: "key.horizontal.fill")
                .foregroundStyle(Theme.accentGradient)
            VStack(alignment: .leading, spacing: 2) {
                Text(headerTitle)
                    .font(.headline)
                Text(model.subject)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
        }
    }

    private var footer: some View {
        HStack {
            if model.isWorking {
                ProgressView()
                    .controlSize(.small)
            }
            Spacer()
            Button("Cancel") { model.dismiss() }
                .keyboardShortcut(.cancelAction)
                .disabled(model.isWorking)
            Button(submitTitle) { model.submit() }
                .keyboardShortcut(.defaultAction)
                .disabled(!model.canSubmit)
        }
    }

    private var headerTitle: LocalizedStringKey {
        guard model.keepsPassword else { return "Change Password" }
        return model.keyfileChange == .keep ? "Upgrade Security" : "Change Keyfile"
    }

    private var submitTitle: LocalizedStringKey {
        guard model.keepsPassword else { return "Change Password" }
        return model.keyfileChange == .keep ? "Upgrade" : "Change Keyfile"
    }
}

private extension KeyfileChange {
    var title: String {
        switch self {
        case .keep: String(localized: "Keep as it is")
        case .add: String(localized: "Add the chosen keyfile")
        case .remove: String(localized: "Remove the keyfile")
        }
    }

    var explanation: String? {
        switch self {
        case .keep: nil
        case .add: String(localized: "Afterwards these files open only with the password and the keyfile.")
        case .remove: String(localized: "Afterwards the password alone opens these files.")
        }
    }
}
