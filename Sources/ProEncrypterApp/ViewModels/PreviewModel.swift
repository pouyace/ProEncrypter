import EncryptionCore
import Foundation

/// Owns the "preview an encrypted file in memory" flow, separate from the processing queue.
@MainActor
final class PreviewModel: ObservableObject {
    /// The decrypted file currently shown in the preview sheet, if any. Closing the sheet
    /// (setting `nil`) also forgets what is needed to restore from the archive it showed.
    @Published var preview: FilePreview? {
        didSet { if preview == nil { forgetArchive() } }
    }
    /// Restoring chosen archive entries is under way.
    @Published private(set) var isExtracting = false
    /// Where the last "Decrypt Selected" put its files, to offer "Show in Finder".
    @Published private(set) var extractedFolder: URL?
    /// Item being decrypted for preview (drives a spinner on its row).
    @Published private(set) var loadingItemID: FileItem.ID?
    @Published var errorMessage: String?

    /// Called after a file was decrypted for preview, so the queue can note what opened it.
    var onPreviewed: (@MainActor (URL) -> Void)?

    private let previewer: FilePreviewing
    /// What opened the archive on screen, kept only while it is shown.
    private var archiveSource: (url: URL, password: String, keyfile: Keyfile?)?

    init(previewer: FilePreviewing = FilePreviewService()) {
        self.previewer = previewer
    }

    /// Only encrypted files can be previewed, one at a time, with a typed or saved password.
    func canPreview(_ item: FileItem, password: String) -> Bool {
        item.operation == .decrypt
            && (!password.isEmpty || item.hasRememberedPassword)
            && loadingItemID == nil
    }

    /// Decrypts `item` into memory and presents it. Nothing is written to disk.
    @discardableResult
    func show(_ item: FileItem, password: String, keyfile: Keyfile? = nil) -> Task<Void, Never>? {
        guard canPreview(item, password: password) else { return nil }
        loadingItemID = item.id
        return Task {
            defer { loadingItemID = nil }
            do {
                let content = try await previewer.preview(item.url, password: password, keyfile: keyfile)
                forgetArchive()
                if case .archive = content { archiveSource = (item.url, password, keyfile) }
                preview = FilePreview(content)
                onPreviewed?(item.url)
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }

    var canExtract: Bool { archiveSource != nil && !isExtracting }

    /// Restores the chosen entries (or folders) of the archive on screen into `directory`.
    @discardableResult
    func extract(_ selection: Set<String>, into directory: URL) -> Task<Void, Never>? {
        guard let source = archiveSource, !selection.isEmpty, !isExtracting else { return nil }
        isExtracting = true
        extractedFolder = nil
        return Task {
            defer { isExtracting = false }
            do {
                extractedFolder = try await previewer.extract(
                    source.url, selection: selection, into: directory, password: source.password, keyfile: source.keyfile
                )
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }

    /// Closes the sheet; also used by the idle/lock auto-clear, since it shows decrypted content.
    func dismiss() {
        preview = nil
    }

    private func forgetArchive() {
        archiveSource = nil
        extractedFolder = nil
    }
}
