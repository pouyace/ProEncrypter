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
