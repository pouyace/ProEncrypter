import EncryptionCore
import AppKit
import SwiftUI

/// Type or paste a message: plain text is encrypted into a block to paste anywhere,
/// a pasted block is decrypted back to the message.
struct TextEncryptionSheet: View {
    @ObservedObject var model: TextEncryptionModel
    @EnvironmentObject private var contacts: ContactsModel
    @State private var isRevealed = false
    @State private var didCopy = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            header

            TextEditor(text: $model.input)
                .font(model.mode == .decrypt ? .system(.caption, design: .monospaced) : .body)
                .frame(minHeight: 110)
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(.quaternary))
                .accessibilityLabel("Message")

            if model.mode == .encrypt && !contacts.contacts.isEmpty {
                RecipientsMenu(selection: $model.recipients, contacts: contacts.contacts)
            }

            if model.needsPassword {
                PasswordField(title: "Password", text: $model.password, isRevealed: $isRevealed)
            } else if model.mode == .decrypt {
                Label("Sent to your key — no password needed.", systemImage: "person.crop.circle.badge.checkmark")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }

            if model.mode == .encrypt {
                stylePicker
            }

            if let keyfile = model.keyfile {
                // The name is appended, not interpolated, so it carries no invisible bidi marks.
                Label(
                    String(localized: "Using the keyfile from the main window — the other side needs it too:")
                        + " " + keyfile.name,
                    systemImage: "key.horizontal.fill"
                )
                .font(.caption)
                .foregroundStyle(.purple)
            }

            if let error = model.errorMessage {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundStyle(.red)
            }
            if let sender = model.sender {
                SenderLabel(sender: sender)
            }
            if let result = model.result {
                resultView(result)
            }
            if !model.blocksForPeople.isEmpty {
                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(model.blocksForPeople) { person in
                            PersonBlockRow(person: person, isMonospaced: model.style == .block)
                        }
                    }
                }
                .frame(maxHeight: 260)
            }

            footer
        }
        .padding(22)
        .frame(width: 520)
        .interactiveDismissDisabled(model.isWorking)
        .onChange(of: model.result) { _ in didCopy = false }
    }

    private var header: some View {
        HStack(spacing: 10) {
            Image(systemName: model.mode == .decrypt ? "lock.open.fill" : "text.bubble.fill")
                .foregroundStyle(Theme.accentGradient)
            VStack(alignment: .leading, spacing: 2) {
                Text(model.mode == .decrypt ? "Decrypt Text" : "Encrypt Text")
                    .font(.headline)
                Text(model.mode == .decrypt
                     ? "A ProEncrypter block was found — enter its password."
                     : "Type a message, or paste a ProEncrypter block to decrypt it.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    /// Every style is equally strong; the disguised ones just do not look encrypted.
    private var stylePicker: some View {
        VStack(alignment: .leading, spacing: 4) {
            Picker("Style", selection: $model.style) {
                ForEach(BlockStyle.allCases) { style in
                    Text(style.title).tag(style)
                }
            }
            .pickerStyle(.segmented)
            Text(model.style.explanation)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private func resultView(_ result: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            ScrollView {
                Text(result)
                    .font(model.mode == .encrypt && model.style == .block ? .system(.caption, design: .monospaced) : .body)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(8)
            }
            .frame(maxHeight: 160)
            .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 6))

            Button {
                // A decrypted message is cleared from the clipboard after a minute; a block is not secret.
                SensitiveClipboard.shared.copy(result, sensitive: model.mode == .decrypt)
                didCopy = true
            } label: {
                Label(didCopy ? "Copied" : "Copy", systemImage: didCopy ? "checkmark" : "doc.on.doc")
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
            if model.mode == .decrypt {
                // A file copied as a block becomes a .pxenc file in the queue again.
                Button("Save as File") { model.saveBlockAsFile() }
                    .disabled(model.isWorking)
                    .help("Save the block as an encrypted file and add it to the list")
            }
            Button("Done") { model.dismiss() }
                .keyboardShortcut(.cancelAction)
                .disabled(model.isWorking)
            Button(model.mode == .decrypt ? "Decrypt" : "Encrypt") { model.run() }
                .keyboardShortcut(.defaultAction)
                .disabled(!model.canRun)
        }
    }
}

/// One person's block when a message is encrypted for several: their name, the block, Copy.
private struct PersonBlockRow: View {
    let person: TextEncryptionModel.PersonBlock
    let isMonospaced: Bool
    @State private var didCopy = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                // Appended, not interpolated, so the name carries no invisible bidi marks.
                Text(String(localized: "For") + " " + person.name)
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Button {
                    SensitiveClipboard.shared.copy(person.block, sensitive: false)
                    didCopy = true
                } label: {
                    Label(didCopy ? "Copied" : "Copy", systemImage: didCopy ? "checkmark" : "doc.on.doc")
                }
                .buttonStyle(.borderless)
            }
            Text(person.block)
                .font(isMonospaced ? .system(.caption, design: .monospaced) : .caption)
                .lineLimit(3)
                .textSelection(.enabled)
                .padding(6)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 6))
        }
    }
}
