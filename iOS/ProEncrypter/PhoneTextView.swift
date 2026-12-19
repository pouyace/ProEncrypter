import UIKit
import SwiftUI

/// Encrypts a message into a text block to paste anywhere, or decrypts a pasted block.
struct PhoneTextView: View {
    @ObservedObject var model: TextEncryptionModel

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
                Section("Password") {
                    SecureField("Password", text: $model.password)
                        .textContentType(.password)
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
                        Text(result)
                            .font(.system(.footnote, design: .monospaced))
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
