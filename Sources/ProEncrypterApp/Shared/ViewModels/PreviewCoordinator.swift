import Foundation

/// The one rule for "may this row be previewed right now?", shared by the row's eye button,
/// the Space key and the ⌘Y menu command. Keeps `PreviewModel` and `EncryptionViewModel`
/// independent of each other.
@MainActor
enum PreviewCoordinator {
    static func canPreview(_ item: FileItem, viewModel: EncryptionViewModel, previewModel: PreviewModel) -> Bool {
        item.status == .pending
            && !viewModel.isProcessing
            && previewModel.canPreview(item, password: viewModel.password)
    }

    static func canPreviewSelection(viewModel: EncryptionViewModel, previewModel: PreviewModel) -> Bool {
        viewModel.selectedItem.map { canPreview($0, viewModel: viewModel, previewModel: previewModel) } ?? false
    }

    /// Previews the selected row. Returns `false` (and does nothing) when that is not possible.
    @discardableResult
    static func previewSelection(viewModel: EncryptionViewModel, previewModel: PreviewModel) -> Bool {
        guard let item = viewModel.selectedItem,
              canPreview(item, viewModel: viewModel, previewModel: previewModel) else { return false }
        previewModel.show(item, password: viewModel.password, keyfile: viewModel.keyfile?.keyfile)
        return true
    }
}
