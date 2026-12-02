import SwiftUI

/// Output location, encryption options and the primary Start / Cancel button.
struct ActionBar: View {
    @ObservedObject var viewModel: EncryptionViewModel
    @EnvironmentObject private var preferencesModel: PreferencesModel

    var body: some View {
        VStack(spacing: 12) {
            VStack(spacing: 10) {
                OutputFolderRow(directory: $preferencesModel.preferences.outputDirectory)
                HStack(spacing: 18) {
                    EncryptionOptionToggles(preferences: $preferencesModel.preferences)
                    Spacer()
                }
                .toggleStyle(.switch)
                .controlSize(.small)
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
                Button { viewModel.start() } label: {
                    Label(viewModel.actionTitle, systemImage: "bolt.shield.fill")
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(!viewModel.canStart)
                .keyboardShortcut(.defaultAction)
            }
        }
    }
}
