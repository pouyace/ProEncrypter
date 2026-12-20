import EncryptionCore
import UIKit
import SwiftUI

/// Encrypts a message into a text block to paste anywhere, or decrypts a pasted block.
struct PhoneTextView: View {
    @ObservedObject var model: TextEncryptionModel
    @EnvironmentObject private var contacts: ContactsModel

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextEditor(text: $model.input)
                        .frame(minHeight: 140)
                        .font(.system(.body, design: model.mode == .decrypt ? .monospaced : .default))
                    Button {
                        model.input = UIPasteboard.general.string ?? model.input
                    } label: {
                        Label("Paste", systemImage: "doc.on.clipboard")
                    }
                    .disabled(!UIPasteboard.general.hasStrings)
                } header: {
                    model.mode == .decrypt ? Text("Encrypted Block") : Text("Message")
                } footer: {
                    Text("Paste a ProEncrypter block to decrypt it; anything else is encrypted.")
                }
                if model.mode == .encrypt {
                    Section {
                        if !contacts.contacts.isEmpty {
                            RecipientPicker(selection: $model.recipient, contacts: contacts.contacts)
                        }
                        Picker("Style", selection: $model.style) {
                            ForEach(BlockStyle.allCases) { style in
                                Text(style.title).tag(style)
                            }
                        }
                    } footer: {
                        // Every style is equally strong; the disguised ones just do not look encrypted.
                        Text(model.style.explanation)
                    }
                }
                Section("Password") {
                    if model.needsPassword {
                        SecureField("Password", text: $model.password)
                            .textContentType(.password)
                    } else if model.mode == .decrypt {
                        Label("Sent to your key — no password needed.", systemImage: "person.crop.circle.badge.checkmark")
                            .foregroundStyle(.secondary)
                    }
                    Button {
                        model.run()
                    } label: {
                        HStack {
                            Label(model.mode == .decrypt ? LocalizedStringKey("Decrypt Text") : "Encrypt Text",
                                  systemImage: model.mode == .decrypt ? "lock.open" : "lock")
                            Spacer()
                            if model.isWorking { ProgressView() }
                        }
                    }
                    .disabled(!model.canRun)
                    if model.mode == .decrypt {
                        // A file copied as a block goes back to the Files tab as a .pxenc file.
                        Button { model.saveBlockAsFile() } label: {
                            Label("Save as File", systemImage: "doc.badge.plus")
                        }
                        .disabled(model.isWorking)
                    }
                }
                if let message = model.errorMessage {
                    Section {
                        Label(message, systemImage: "exclamationmark.triangle").foregroundStyle(.red)
                    }
                }
                if let result = model.result {
                    Section("Result") {
                        if let sender = model.sender {
                            SenderLabel(sender: sender)
                        }
                        Text(result)
                            .font(model.mode == .encrypt && model.style == .block ? .system(.footnote, design: .monospaced) : .body)
                            .textSelection(.enabled)
                        Button { copyPrivately(result) } label: { Label("Copy", systemImage: "doc.on.doc") }
                        if model.mode == .encrypt {
                            // The block is safe to send; decrypted text stays on this device.
                            Button { ShareSheet.present([result]) } label: {
                                Label("Share", systemImage: "square.and.arrow.up")
                            }
                        }
                    }
                }
            }
            .navigationTitle("Text")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Clear") { model.dismiss() }
                        .disabled(model.input.isEmpty && model.password.isEmpty)
                }
            }
        }
    }
}
