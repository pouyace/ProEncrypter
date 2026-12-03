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

    /// A stable identifier for one encrypted file: its random salt and nonce prefix, in hex.
    ///
    /// Both are fresh for every encryption and sit in the clear header, so the identifier follows
    /// the file through renames, moves and copies, and needs no password. `nil` for other files.
    public static func fileIdentifier(at url: URL) -> String? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        guard let bytes = try? handle.readExactly(EncryptedFileHeader.serializedLength),
              let header = try? EncryptedFileHeader(parsing: bytes) else { return nil }
        return (header.keyDerivation.salt + header.noncePrefix)
            .map { String(format: "%02x", $0) }
            .joined()
    }
}
