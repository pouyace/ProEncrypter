import SwiftUI

/// Menu bar items and keyboard shortcuts. Every command delegates to the view model,
/// so menus, buttons and shortcuts always behave identically.
struct AppCommands: Commands {
    @ObservedObject var viewModel: EncryptionViewModel
    @ObservedObject var previewModel: PreviewModel
    @ObservedObject var textModel: TextEncryptionModel

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("Add Files…", action: viewModel.requestFileImport)
                .keyboardShortcut("o")
                .disabled(viewModel.isProcessing)
        }

        CommandMenu("Encryption") {
            Button(viewModel.actionTitle) { viewModel.start() }
                .keyboardShortcut(.return, modifiers: .command)
                .disabled(!viewModel.canStart)

            Button("Cancel") { viewModel.cancel() }
                .keyboardShortcut(".", modifiers: .command)
                .disabled(!viewModel.isProcessing)

            if !viewModel.weakerItems.isEmpty {
                Button(viewModel.upgradeTitle) { viewModel.upgradeWeakerFiles() }
                    .disabled(!viewModel.canUpgradeWeakerFiles)
            }

            Divider()

            Button("Preview Selected File") {
                PreviewCoordinator.previewSelection(viewModel: viewModel, previewModel: previewModel)
            }
            .keyboardShortcut("y")
            .disabled(!PreviewCoordinator.canPreviewSelection(viewModel: viewModel, previewModel: previewModel))

            Button("Encrypt or Decrypt Text…", action: textModel.present)
                .keyboardShortcut("t")

            Button("Clear Finished", action: viewModel.clearFinished)
                .keyboardShortcut("k")
                .disabled(!viewModel.hasFinishedItems)
        }
    }
}
