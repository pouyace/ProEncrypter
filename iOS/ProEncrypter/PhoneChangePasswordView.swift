import EncryptionCore
import SwiftUI

/// Re-locks encrypted files with a new password, or the same one at the current security level,
/// through the same `ChangePasswordModel` as the Mac sheet.
struct PhoneChangePasswordView: View {
    @ObservedObject var model: ChangePasswordModel

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if model.needsCurrentPassword {
                        SecureField("Current Password", text: $model.currentPassword)
                            .textContentType(.password)
                    } else {
                        Label("The password saved in Keychain will be used.", systemImage: "key.fill")
                            .foregroundStyle(.secondary)
                    }
                } header: {
                    Text(verbatim: model.subject)
                }

                Section {
                    Toggle("Keep the current password", isOn: $model.keepsPassword)
                    if !model.keepsPassword {
                        SecureField("New Password", text: $model.newPassword)
                            .textContentType(.newPassword)
                        SecureField("Confirm New Password", text: $model.confirmation)
                            .textContentType(.newPassword)
                        if model.showsMismatchWarning {
                            Label("Passwords don't match", systemImage: "exclamationmark.circle.fill")
                                .foregroundStyle(.red)
                                .font(.footnote)
                        }
                        Button {
                            copyPrivately(model.generatePassword())
                        } label: {
                            Label("Generate Strong Password (Copies It)", systemImage: "wand.and.stars")
                        }
                    }
                    if model.availableKeyfileChanges.count > 1 {
                        Picker("Keyfile", selection: $model.keyfileChange) {
                            ForEach(model.availableKeyfileChanges, id: \.self) { change in
                                Text(verbatim: change.title).tag(change)
                            }
                        }
                        if let explanation = model.keyfileChange.explanation {
                            Label(explanation, systemImage: "key.horizontal.fill")
                                .font(.footnote)
                                .foregroundStyle(.purple)
                        }
                    }
                } footer: {
                    Text("Re-encrypted at \(model.targetLevel.title) security, in place — the contents are never written to disk unencrypted.")
                        + Text(verbatim: " ")
                        + Text("The new file is also saved in Files › On My iPhone › ProEncrypter.")
                }

                if model.isMissingKeyfile {
                    Label("These files need a keyfile. Add it on the Files screen first.", systemImage: "key.horizontal.fill")
                        .foregroundStyle(.purple)
                }
                if let error = model.errorMessage {
                    Label(error, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.red)
                }
            }
            .disabled(model.isWorking)
            .navigationTitle(Text(verbatim: model.title))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { model.dismiss() }
                        .disabled(model.isWorking)
                }
                ToolbarItem(placement: .confirmationAction) {
                    if model.isWorking {
                        ProgressView()
                    } else {
                        Button(model.submitTitle) { model.submit() }
                            .disabled(!model.canSubmit)
                    }
                }
            }
        }
        .interactiveDismissDisabled(model.isWorking)
    }
}
