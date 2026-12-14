import Foundation

/// Decrypted copies handed to other apps ("Open in Default App").
///
/// Another app can only open a file, so this is the one place plaintext is written without the
/// person choosing where. The copies live in one owner-only folder inside the per-user temporary
/// folder, each in its own subfolder so names never clash, and are deleted together when the
/// Mac locks (with auto-clear on), when the app quits, and at the next launch after a crash.
final class OpenedCopyStore {
    static let defaultDirectory = FileManager.default.temporaryDirectory
        .appendingPathComponent("ProEncrypter-Opened", isDirectory: true)

    let directory: URL
    private let fileManager: FileManager

    init(directory: URL = OpenedCopyStore.defaultDirectory, fileManager: FileManager = .default) {
        self.directory = directory
        self.fileManager = fileManager
    }

    /// Writes `data` as `fileName` (already a single safe name from the decryptor) and returns its URL.
    func write(_ data: Data, named fileName: String) throws -> URL {
        let folder = directory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try fileManager.createDirectory(at: folder, withIntermediateDirectories: true, attributes: Self.ownerOnly(0o700))
        try fileManager.setAttributes(Self.ownerOnly(0o700), ofItemAtPath: directory.path)
        let url = folder.appendingPathComponent(fileName)
        guard fileManager.createFile(atPath: url.path, contents: data, attributes: Self.ownerOnly(0o600)) else {
            throw CocoaError(.fileWriteUnknown, userInfo: [NSFilePathErrorKey: url.path])
        }
        return url
    }

    var hasCopies: Bool {
        ((try? fileManager.contentsOfDirectory(atPath: directory.path)) ?? []).isEmpty == false
    }

    func removeAll() {
        try? fileManager.removeItem(at: directory)
    }

    private static func ownerOnly(_ permissions: Int) -> [FileAttributeKey: Any] {
        [.posixPermissions: permissions]
    }
}
