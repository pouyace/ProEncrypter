import SwiftUI

/// Menu bar items and keyboard shortcuts. Every command delegates to the view model,
/// so menus, buttons and shortcuts always behave identically.
struct AppCommands: Commands {
    @ObservedObject var viewModel: EncryptionViewModel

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

            Divider()

            Button("Clear Finished", action: viewModel.clearFinished)
                .keyboardShortcut("k")
                .disabled(!viewModel.hasFinishedItems)
        }
    }
}
