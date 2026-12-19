import Foundation

/// Information about the original file, stored *encrypted* in the first record
/// so the `.pxenc` file reveals nothing about what it contains.
struct FileMetadata: Codable, Equatable {
    let originalFileName: String
    let originalByteCount: UInt64
    /// Zero bytes appended after the content to hide its exact size; absent in unpadded files,
    /// so their metadata is byte-for-byte what v1 wrote.
    var paddingByteCount: UInt64?

    init(originalFileName: String, originalByteCount: UInt64, paddingByteCount: UInt64? = nil) {
        self.originalFileName = originalFileName
        self.originalByteCount = originalByteCount
        self.paddingByteCount = paddingByteCount
    }

    /// Everything the encrypted records hold: the content plus any padding;
    /// `nil` for nonsense sizes that would overflow (only a forged file could have them).
    var storedByteCount: UInt64? {
        let (sum, overflow) = originalByteCount.addingReportingOverflow(paddingByteCount ?? 0)
        return overflow ? nil : sum
    }

    /// Padded metadata is rounded up to this many bytes.
    static let paddedBlockLength = 128

    /// JSON. When the content is padded, trailing spaces (valid JSON, ignored by every reader)
    /// round it up to `paddedBlockLength`, so the record's length reveals neither the number of
    /// digits in the sizes nor the length of the name.
    func encoded() throws -> Data {
        var json = try JSONEncoder().encode(self)
        if paddingByteCount != nil {
            let remainder = json.count % Self.paddedBlockLength
            if remainder != 0 { json.append(Data(repeating: 0x20, count: Self.paddedBlockLength - remainder)) }
        }
        return json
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
