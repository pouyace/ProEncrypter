import Foundation

/// Turns an encrypted container into plain text that survives chat apps and email, and back.
///
/// ```
/// -----BEGIN PROENCRYPTER MESSAGE-----
/// UFhFTkMCAQAJJ8D…   (base64, 64 characters per line)
/// -----END PROENCRYPTER MESSAGE-----
/// ```
/// Unwrapping tolerates text around the block, indentation, CRLF line breaks and lines that a
/// mail client re-wrapped, because only the characters between the markers are decoded.
public enum TextArmor {
    public static let beginMarker = "-----BEGIN PROENCRYPTER MESSAGE-----"
    public static let endMarker = "-----END PROENCRYPTER MESSAGE-----"
    static let lineLength = 64

    public static func wrap(_ data: Data) -> String {
        let encoded = Array(data.base64EncodedString())
        let lines = stride(from: 0, to: encoded.count, by: lineLength).map {
            String(encoded[$0..<min($0 + lineLength, encoded.count)])
        }
        return ([beginMarker] + lines + [endMarker]).joined(separator: "\n")
    }

    /// The bytes of the first complete block in `text`.
    public static func unwrap(_ text: String) throws -> Data {
        guard let begin = text.range(of: beginMarker),
              let end = text.range(of: endMarker, range: begin.upperBound..<text.endIndex) else {
            throw EncryptionError.noEncryptedText
        }
        let body = text[begin.upperBound..<end.lowerBound].filter { !$0.isWhitespace }
        guard !body.isEmpty, let data = Data(base64Encoded: String(body)) else {
            throw EncryptionError.noEncryptedText
        }
        return data
    }

    /// Whether `text` looks like it holds a block, e.g. to decide between encrypting and decrypting.
    public static func containsBlock(_ text: String) -> Bool {
        text.contains(beginMarker)
    }
}

// MARK: - Files as text blocks

extension TextArmor {
    /// Largest encrypted file that becomes a text block (about 1.4 MB of text): enough for a
    /// document or a photo, small enough for chat apps and email to carry.
    public static let maximumFileByteCount: UInt64 = 1 << 20

    /// Whether the file at `url` exists and is small enough for `block(forEncryptedFileAt:)`.
    public static func fitsInBlock(fileAt url: URL) -> Bool {
        guard let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize else { return false }
        return UInt64(size) <= maximumFileByteCount
    }

    /// The `.pxenc` file at `url` as a text block, decrypted by pasting it into the text window
    /// (a message) or saving it as a file again (`saveBlock`). Its bytes are copied unchanged, so
    /// the block keeps the file's password, keyfile and hidden name.
    public static func block(forEncryptedFileAt url: URL, style: BlockStyle = .block) throws -> String {
        guard fitsInBlock(fileAt: url) else {
            guard FileManager.default.fileExists(atPath: url.path) else { throw CocoaError(.fileNoSuchFile) }
            throw EncryptionError.tooLargeForTextBlock(limit: maximumFileByteCount)
        }
        return try block(forEncryptedData: try Data(contentsOf: url), style: style)
    }

    /// `block(forEncryptedFileAt:)` for bytes already read, e.g. from a pipe.
    public static func block(forEncryptedData data: Data, style: BlockStyle = .block) throws -> String {
        guard UInt64(data.count) <= maximumFileByteCount else {
            throw EncryptionError.tooLargeForTextBlock(limit: maximumFileByteCount)
        }
        guard (try? EncryptedFileHeader(parsing: data)) != nil else { throw EncryptionError.notAnEncryptedFile }
        return style.encode(data)
    }

    /// Writes the block in `text`, in any `BlockStyle`, as a `.pxenc` file in `directory`, under `preferredName`
    /// or a numbered variant if taken. The original name is encrypted, so it cannot be used here.
    @discardableResult
    public static func saveBlock(_ text: String, into directory: URL, preferredName: String = "Text Block.pxenc") throws -> URL {
        guard let data = BlockStyle.container(in: text) else { throw EncryptionError.noEncryptedText }
        let url = UniqueFileNamer.availableURL(in: directory, preferredName: preferredName)
        try data.write(to: url, options: .withoutOverwriting)
        guard EncryptedFileInspector.header(at: url) != nil else {
            try? FileManager.default.removeItem(at: url)
            throw EncryptionError.notAnEncryptedFile
        }
        return url
    }
}

/// Plaintext held in memory, fed to the encryptor like a file.
final class DataByteSource: ByteSource {
    private let data: Data
    private var offset = 0

    init(_ data: Data) {
        self.data = data
    }

    var totalByteCount: UInt64 { UInt64(data.count) }

    func read(upTo count: Int) throws -> Data {
        let end = min(offset + count, data.count)
        defer { offset = end }
        return data.subdata(in: data.startIndex + offset..<data.startIndex + end)
    }

    func close() {}
}
