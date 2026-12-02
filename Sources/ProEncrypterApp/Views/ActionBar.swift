import AppKit
import SwiftUI

/// Output location, encryption options and the primary Start / Cancel button.
struct ActionBar: View {
    @ObservedObject var viewModel: EncryptionViewModel

    var body: some View {
        VStack(spacing: 12) {
            OptionsRow(preferences: $viewModel.preferences)
                .disabled(viewModel.isProcessing)

            if viewModel.isProcessing {
                HStack(spacing: 12) {
                    ProgressView(value: viewModel.overallProgress)
                        .progressViewStyle(.linear)
                    Button("Cancel", role: .cancel, action: viewModel.cancel)
                }
            } else {
                Button(action: viewModel.start) {
                    Label(viewModel.actionTitle, systemImage: "bolt.shield.fill")
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(!viewModel.canStart)
                .keyboardShortcut(.defaultAction)
            }
        }
    }
}

/// Where to save, plus the per-run encryption switches. Bound to persisted preferences.
private struct OptionsRow: View {
    @Binding var preferences: Preferences

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "folder.fill")
                    .foregroundStyle(.secondary)
                Text("Save to:")
                    .foregroundStyle(.secondary)
                Text(preferences.outputDirectory?.lastPathComponent ?? "Same folder as original")
                    .fontWeight(.medium)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .help(preferences.outputDirectory?.path ?? "")
                Spacer()
                if preferences.outputDirectory != nil {
                    Button("Reset") { preferences.outputDirectory = nil }
                        .buttonStyle(.borderless)
                }
                Button("Choose…", action: chooseOutputDirectory)
                    .buttonStyle(.borderless)
            }

            HStack(spacing: 18) {
                Toggle(isOn: $preferences.hidesFileNames) {
                    Label("Hide file names", systemImage: "eye.slash")
                }
                .help("Encrypted files get a random name. The real name is restored when decrypting.")

                Toggle(isOn: $preferences.removesOriginals) {
                    Label("Move originals to Trash", systemImage: "trash")
                }
                .help("After encrypting, the new file is verified with your password; only then is the original moved to the Trash.")

                Spacer()
            }
            .toggleStyle(.switch)
            .controlSize(.small)
        }
        .font(.callout)
    }

    private func chooseOutputDirectory() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = "Choose"
        if panel.runModal() == .OK {
            preferences.outputDirectory = panel.url
        }
    }
}
