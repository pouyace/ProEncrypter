import AppKit
import SwiftUI

/// Re-locks one encrypted file with a new password, in place.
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
            if let error = model.errorMessage {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundStyle(.red)
            }

            Text("The file is re-encrypted in place; its contents are never written to disk unencrypted.")
                .font(.caption)
                .foregroundStyle(.secondary)

            footer
        }
        .padding(22)
        .frame(width: 440)
        .interactiveDismissDisabled(model.isWorking)
    }

    private var header: some View {
        HStack(spacing: 10) {
            Image(systemName: "key.horizontal.fill")
                .foregroundStyle(Theme.accentGradient)
            VStack(alignment: .leading, spacing: 2) {
                Text("Change Password")
                    .font(.headline)
                Text(model.target?.name ?? "")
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
            Button("Change Password") { model.submit() }
                .keyboardShortcut(.defaultAction)
                .disabled(!model.canSubmit)
        }
    }
}
