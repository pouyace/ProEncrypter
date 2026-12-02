import Foundation

/// Information about the original file, stored *encrypted* in the first record
/// so the `.pxenc` file reveals nothing about what it contains.
struct FileMetadata: Codable, Equatable {
    let originalFileName: String
    let originalByteCount: UInt64

    func encoded() throws -> Data {
        try JSONEncoder().encode(self)
    }

    static func decode(from data: Data) throws -> FileMetadata {
        do {
            return try JSONDecoder().decode(FileMetadata.self, from: data)
        } catch {
            throw EncryptionError.corruptedFile
        }
    }

    /// The original name reduced to a single, safe path component.
    func sanitizedFileName() throws -> String {
        try FileNameSanitizer.sanitize(originalFileName)
    }
}
