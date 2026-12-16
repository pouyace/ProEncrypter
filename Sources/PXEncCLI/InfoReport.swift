import EncryptionCore
import Foundation

/// What `pxenc info` reports about one file: only what the clear header says, no password needed.
/// The text line and the JSON object are both built from it, so they always agree.
struct InfoReport: Equatable, Encodable {
    let file: String
    let format: Int
    /// "standard", "high" or "maximum"; `nil` for files below every level (very old ones).
    let securityLevel: String?
    let iterations: Int
    let requiresKeyfile: Bool
    /// `nil` when the header does not say (format 3 records it in the encrypted metadata).
    let padded: Bool?

    init(file: String, header: EncryptedFileHeader) {
        self.file = file
        format = Int(header.version)
        iterations = Int(header.keyDerivation.iterations)
        securityLevel = SecurityLevel(iterations: header.keyDerivation.iterations)?.rawValue
        requiresKeyfile = header.requiresKeyfile
        padded = header.paddingFromHeader
    }

    init(file: String, source: EncryptedSource) throws {
        guard let header = EncryptedFileInspector.header(in: source) else { throw EncryptionError.notAnEncryptedFile }
        self.init(file: file, header: header)
    }

    /// "format v3, high security (1500000 PBKDF2 iterations), needs a keyfile"
    var summary: String {
        "format v\(format), \(securityLevel ?? "below standard") security (\(iterations) PBKDF2 iterations), "
            + (requiresKeyfile ? "needs a keyfile" : "password only")
    }

    /// Stable for scripts: sorted keys, and `null` (not a missing key) for what is unknown.
    static func json(_ reports: [InfoReport]) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        // Encoding plain values cannot fail.
        return (try? String(decoding: encoder.encode(reports), as: UTF8.self)) ?? "[]"
    }

    private enum CodingKeys: String, CodingKey {
        case file, format, securityLevel, iterations, requiresKeyfile, padded
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(file, forKey: .file)
        try container.encode(format, forKey: .format)
        try container.encode(securityLevel, forKey: .securityLevel)
        try container.encode(iterations, forKey: .iterations)
        try container.encode(requiresKeyfile, forKey: .requiresKeyfile)
        try container.encode(padded, forKey: .padded)
    }
}
