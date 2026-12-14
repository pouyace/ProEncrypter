import Foundation

/// Cheap checks on a file without needing the password.
public enum EncryptedFileInspector {
    /// `true` when the file starts with the ProEncrypter magic bytes.
    public static func isEncryptedFile(at url: URL) -> Bool {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return false }
        defer { try? handle.close() }
        let prefix = (try? handle.readExactly(EncryptedFileHeader.magic.count)) ?? Data()
        return prefix == EncryptedFileHeader.magic
    }

    /// The clear header of an encrypted file, or `nil` for anything else (including damaged headers).
    public static func header(at url: URL) -> EncryptedFileHeader? {
        header(in: .file(url))
    }

    /// The clear header from any source; only the header's bytes are read, and a handle is
    /// closed afterwards like every other reader of an `EncryptedSource`.
    public static func header(in source: EncryptedSource) -> EncryptedFileHeader? {
        let handle: FileHandle
        switch source {
        case .file(let url):
            guard let opened = try? FileHandle(forReadingFrom: url) else { return nil }
            handle = opened
        case .handle(let input):
            handle = input
        }
        defer { try? handle.close() }
        guard let bytes = try? handle.readExactly(EncryptedFileHeader.serializedLength) else { return nil }
        return try? EncryptedFileHeader(parsing: bytes)
    }

    /// The security level a file was encrypted with, read from its header without the password.
    /// `nil` for other files, or for iteration counts below `.standard` (e.g. very old files).
    public static func securityLevel(at url: URL) -> SecurityLevel? {
        header(at: url).flatMap { SecurityLevel(iterations: $0.keyDerivation.iterations) }
    }

    /// Whether opening the file needs a keyfile besides the password.
    public static func requiresKeyfile(at url: URL) -> Bool {
        header(at: url)?.requiresKeyfile ?? false
    }

    /// A stable identifier for one encrypted file: its random salt and nonce prefix, in hex.
    ///
    /// Both are fresh for every encryption and sit in the clear header, so the identifier follows
    /// the file through renames, moves and copies, and needs no password. `nil` for other files.
    public static func fileIdentifier(at url: URL) -> String? {
        guard let header = header(at: url) else { return nil }
        return (header.keyDerivation.salt + header.noncePrefix)
            .map { String(format: "%02x", $0) }
            .joined()
    }
}
