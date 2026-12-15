import Foundation

/// Private copies of files picked from other apps (the iPhone's Files app, iCloud Drive, Photos).
///
/// On iOS a picked file lives in another app's storage and may only be readable for a moment,
/// so it is copied into the app's own owner-only folder before it joins the queue; results are
/// then written to the app's Documents folder, never next to the original. The copies are
/// deleted once the queue is cleared, and at every launch in case the app was killed.
final class ImportedFileStore {
    static let defaultDirectory = FileManager.default.temporaryDirectory
        .appendingPathComponent("ProEncrypter-Imported", isDirectory: true)

    struct Result: Equatable {
        var copies: [URL] = []
        /// Names of the files that could not be read.
        var failures: [String] = []
    }

    let directory: URL
    private let fileManager: FileManager

    init(directory: URL = ImportedFileStore.defaultDirectory, fileManager: FileManager = .default) {
        self.directory = directory
        self.fileManager = fileManager
    }

    /// Copies each file (a folder is copied whole), keeping its name; each copy gets its own
    /// subfolder so two picks of "IMG_0001.jpg" never clash.
    func importCopies(of urls: [URL]) -> Result {
        var result = Result()
        for url in urls {
            do {
                result.copies.append(try importCopy(of: url))
            } catch {
                result.failures.append(url.lastPathComponent)
            }
        }
        return result
    }

    func importCopy(of url: URL) throws -> URL {
        // Picked files are security-scoped; files already inside the app are not, and that is fine.
        let isScoped = url.startAccessingSecurityScopedResource()
        defer { if isScoped { url.stopAccessingSecurityScopedResource() } }

        let folder = directory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try fileManager.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        try fileManager.setAttributes([.posixPermissions: 0o700], ofItemAtPath: directory.path)
        let copy = folder.appendingPathComponent(url.lastPathComponent)
        do {
            try fileManager.copyItem(at: url, to: copy)
        } catch {
            try? fileManager.removeItem(at: folder)
            throw error
        }
        return copy
    }

    /// Whether `url` is one of this store's copies (so it may be deleted when it leaves the queue).
    func contains(_ url: URL) -> Bool {
        url.standardizedFileURL.path.hasPrefix(directory.standardizedFileURL.path + "/")
    }

    var hasCopies: Bool {
        ((try? fileManager.contentsOfDirectory(atPath: directory.path)) ?? []).isEmpty == false
    }

    func removeAll() {
        try? fileManager.removeItem(at: directory)
    }
}
