import AppKit
import EncryptionCore
import SwiftUI

/// Password entry with reveal toggle, strength meter and confirmation.
struct PasswordPanel: View {
    @ObservedObject var viewModel: EncryptionViewModel
    @EnvironmentObject private var contacts: ContactsModel
    @State private var isRevealed = false
    @State private var showsCopiedNotice = false
    @State private var isCapsLockOn = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Text("Password")
                    .font(.headline)
                if viewModel.requiresConfirmation {
                    Button(action: generatePassword) {
                        Label("Generate", systemImage: "wand.and.stars")
                    }
                    .buttonStyle(.borderless)
                    .help("Create a strong random password and copy it to the clipboard")
                }
                if showsCopiedNotice {
                    Label("Copied for one minute — store it safely", systemImage: "doc.on.clipboard")
                        .font(.caption)
                        .foregroundStyle(.green)
                        .transition(.opacity)
                }
                Spacer()
                if !viewModel.password.isEmpty {
                    StrengthMeter(strength: viewModel.passwordStrength)
                }
            }

            if !contacts.contacts.isEmpty {
                RecipientsMenu(selection: $viewModel.recipients, contacts: contacts.contacts)
                    .help("Encrypt new files for a contact's key: only they can open them, no password needed")
                if viewModel.recipients.count == 1 {
                    Label("New files open only on this person's device, with their key.", systemImage: "person.crop.circle.badge.checkmark")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else if viewModel.recipients.count > 1 {
                    Label("Each person gets their own copy, in a folder named after them.", systemImage: "person.2.crop.square.stack")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            PasswordField(title: "Password", text: $viewModel.password, isRevealed: $isRevealed)

            if isCapsLockOn {
                Label("Caps Lock is on", systemImage: "capslock.fill")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.orange)
                    .transition(.opacity)
            }

            if viewModel.requiresConfirmation {
                PasswordField(title: "Confirm password", text: $viewModel.confirmation, isRevealed: $isRevealed)
                if viewModel.showsMismatchWarning {
                    Label("Passwords don't match", systemImage: "exclamationmark.circle.fill")
                        .font(.caption)
                        .foregroundStyle(.red)
                }
            }

            KeyfileRow(viewModel: viewModel)

            Label(
                "There is no way to recover a forgotten password. Keep it somewhere safe.",
                systemImage: "info.circle"
            )
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .card()
        .animation(.easeOut(duration: 0.2), value: viewModel.requiresConfirmation)
        .animation(.easeOut(duration: 0.2), value: showsCopiedNotice)
        .animation(.easeOut(duration: 0.15), value: isCapsLockOn)
        .trackingCapsLock($isCapsLockOn)
    }

    private func generatePassword() {
        let password = viewModel.generatePassword()
        SensitiveClipboard.shared.copy(password)
        isRevealed = true
        showsCopiedNotice = true
        Task {
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            showsCopiedNotice = false
        }
    }
}

/// Optional second secret: choose any file, or create a random one, to use with the password.
private struct KeyfileRow: View {
    @ObservedObject var viewModel: EncryptionViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                Image(systemName: "key.horizontal")
                    .foregroundStyle(.secondary)
                if let keyfile = viewModel.keyfile {
                    Text(keyfile.name)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Button {
                        viewModel.clearKeyfile()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                    }
                    .buttonStyle(.borderless)
                    .help("Stop using this keyfile")
                    .accessibilityLabel("Remove keyfile")
                } else if let name = viewModel.lastKeyfileName {
                    // The name is appended, not interpolated, so it carries no invisible bidi marks.
                    Button(String(localized: "Use") + " " + name, action: viewModel.useLastKeyfile)
                        .help("Use the keyfile you chose last time again")
                } else {
                    Text("No keyfile")
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("Choose Keyfile…", action: chooseKeyfile)
                    .help("Use any file as a second secret: files then need both the password and this file")
                Button("Create…", action: createKeyfile)
                    .help("Make a new random keyfile. Keep a backup: without it, the files cannot be opened.")
            }
            .font(.callout)

            if let error = viewModel.keyfileError {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundStyle(.red)
            } else if !viewModel.itemsNeedingKeyfile.isEmpty {
                Label("Some files need a keyfile — choose it to open them.", systemImage: "key.horizontal.fill")
                    .font(.caption)
                    .foregroundStyle(.purple)
            }
        }
    }

    private func chooseKeyfile() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.prompt = String(localized: "Use as Keyfile")
        if panel.runModal() == .OK, let url = panel.url {
            viewModel.useKeyfile(at: url)
        }
    }

    private func createKeyfile() {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "ProEncrypter.key"
        panel.prompt = String(localized: "Create")
        panel.message = String(localized: "Store the keyfile somewhere safe, like a USB stick, and keep a backup.")
        if panel.runModal() == .OK, let url = panel.url {
            viewModel.createKeyfile(at: url)
        }
    }
}
