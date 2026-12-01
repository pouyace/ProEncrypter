import AppKit
import SwiftUI

/// Output location picker and the primary Start / Cancel button.
struct ActionBar: View {
    @ObservedObject var viewModel: EncryptionViewModel

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "folder.fill")
                    .foregroundStyle(.secondary)
                Text("Save to:")
                    .foregroundStyle(.secondary)
                Text(viewModel.outputDirectory?.lastPathComponent ?? "Same folder as original")
                    .fontWeight(.medium)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer()
                if viewModel.outputDirectory != nil {
                    Button("Reset") { viewModel.outputDirectory = nil }
                        .buttonStyle(.borderless)
                }
                Button("Choose…", action: chooseOutputDirectory)
                    .buttonStyle(.borderless)
            }
            .font(.callout)
            .disabled(viewModel.isProcessing)

            HStack {
                Toggle(isOn: $viewModel.hidesFileNames) {
                    Label("Hide file names", systemImage: "eye.slash")
                }
                .toggleStyle(.switch)
                .controlSize(.small)
                .help("Encrypted files get a random name. The real name is restored when decrypting.")
                Spacer()
            }
            .font(.callout)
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

    private func chooseOutputDirectory() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = "Choose"
        if panel.runModal() == .OK {
            viewModel.outputDirectory = panel.url
        }
    }
}
