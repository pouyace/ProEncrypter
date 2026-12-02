import Foundation

/// Owns the "preview an encrypted file in memory" flow, separate from the processing queue.
@MainActor
final class PreviewModel: ObservableObject {
    /// The decrypted file currently shown in the preview sheet, if any.
    @Published var preview: FilePreview?
    /// Item being decrypted for preview (drives a spinner on its row).
    @Published private(set) var loadingItemID: FileItem.ID?
    @Published var errorMessage: String?

    private let previewer: FilePreviewing

    init(previewer: FilePreviewing = FilePreviewService()) {
        self.previewer = previewer
    }

    /// Only encrypted files can be previewed, one at a time, and only once a password is typed.
    func canPreview(_ item: FileItem, password: String) -> Bool {
        item.operation == .decrypt && !password.isEmpty && loadingItemID == nil
    }

    /// Decrypts `item` into memory and presents it. Nothing is written to disk.
    @discardableResult
    func show(_ item: FileItem, password: String) -> Task<Void, Never>? {
        guard canPreview(item, password: password) else { return nil }
        loadingItemID = item.id
        return Task {
            defer { loadingItemID = nil }
            do {
                preview = FilePreview(try await previewer.preview(item.url, password: password))
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}
