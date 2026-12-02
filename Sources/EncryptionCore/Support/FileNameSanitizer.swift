import Foundation

/// Reduces an untrusted name (from inside an encrypted file) to one safe path component,
/// so a crafted file can never write outside the chosen folder.
enum FileNameSanitizer {
    static func sanitize(_ name: String) throws -> String {
        let candidate = (name as NSString).lastPathComponent
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !candidate.isEmpty, candidate != ".", candidate != "..", !candidate.contains("/") else {
            throw EncryptionError.invalidFileName
        }
        return candidate
    }
}
