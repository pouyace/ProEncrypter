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
}
