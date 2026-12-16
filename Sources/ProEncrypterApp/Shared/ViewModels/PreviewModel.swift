import EncryptionCore
import Foundation

/// Owns the "preview an encrypted file in memory" flow, separate from the processing queue.
@MainActor
final class PreviewModel: ObservableObject {
    /// The decrypted file currently shown in the preview sheet, if any. Closing the sheet
    /// (setting `nil`) also forgets what is needed to restore from the archive it showed.
    @Published var preview: FilePreview? {
        didSet {
            guard preview == nil else { return }
            forgetArchive()
            if removesCopiesOnClose() { openedCopies.removeAll() }
        }
    }
    /// Restoring chosen archive entries is under way.
    @Published private(set) var isExtracting = false
    /// Where the last "Decrypt Selected" put its files, to offer "Show in Finder".
    @Published private(set) var extractedFolder: URL?
    /// One file of the archive on screen, shown in place of the listing until "Back".
    @Published private(set) var entryPreview: FilePreview?
    /// Archive entry being decrypted for preview (drives a spinner).
    @Published private(set) var loadingEntryPath: String?
    /// Item being decrypted for preview (drives a spinner on its row).
    @Published private(set) var loadingItemID: FileItem.ID?
    @Published var errorMessage: String?

    /// Called after a file was decrypted for preview, so the queue can note what opened it.
    var onPreviewed: (@MainActor (URL) -> Void)?

    private let previewer: FilePreviewing
    private let openedCopies: OpenedCopyStore
    private let openFile: (URL) -> Void
    /// Read when the preview closes, so a change in Settings applies at once.
    private let removesCopiesOnClose: @MainActor () -> Bool
    /// What opened the archive on screen, kept only while it is shown.
    private var archiveSource: (url: URL, password: String, keyfile: Keyfile?)?

    init(
        previewer: FilePreviewing = FilePreviewService(),
        openedCopies: OpenedCopyStore = OpenedCopyStore(),
        openFile: @escaping (URL) -> Void,
        removesCopiesOnClose: @escaping @MainActor () -> Bool = { false }
    ) {
        self.previewer = previewer
        self.openedCopies = openedCopies
        self.openFile = openFile
        self.removesCopiesOnClose = removesCopiesOnClose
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
    var canPreviewEntry: Bool { canExtract && loadingEntryPath == nil }

    /// Decrypts one file of the archive on screen into memory and shows it instead of the list.
    @discardableResult
    func previewEntry(_ path: String) -> Task<Void, Never>? {
        guard let source = archiveSource, canPreviewEntry else { return nil }
        loadingEntryPath = path
        return Task {
            defer { loadingEntryPath = nil }
            do {
                let content = try await previewer.previewEntry(path, of: source.url, password: source.password, keyfile: source.keyfile)
                // The sheet may have closed (or locked) while this was decrypting.
                guard archiveSource?.url == source.url else { return }
                entryPreview = FilePreview(content)
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }

    /// Writes the file on screen to `url`, chosen by the person in a save panel. The bytes come
    /// from memory, so nothing is decrypted again; the write is atomic.
    @discardableResult
    func save(_ shown: FilePreview, to url: URL) -> Bool {
        guard let data = shown.data else { return false }
        do {
            try data.write(to: url, options: .atomic)
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    /// Hands the file on screen to the app macOS opens it with (Preview, QuickTime, …), through a
    /// short-lived private copy; see `OpenedCopyStore` for when copies are deleted.
    @discardableResult
    func openInDefaultApp(_ shown: FilePreview) -> Bool {
        guard let data = shown.data else { return false }
        do {
            openFile(try openedCopies.write(data, named: shown.fileName))
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    /// Deletes every copy opened in another app (the Mac locked, or the app is quitting).
    func removeOpenedCopies() {
        openedCopies.removeAll()
    }

    /// Back from one file to the archive's list.
    func closeEntryPreview() {
        entryPreview = nil
    }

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
        entryPreview = nil
    }
}
