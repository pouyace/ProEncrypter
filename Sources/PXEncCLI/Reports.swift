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

    private enum CodingKeys: String, CodingKey {
        case file, format, securityLevel, iterations, requiresKeyfile, padded
    }

    /// Unknown values are written as `null`, not left out, so every object has every key.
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

/// What `pxenc list --json` reports about one archive.
struct ListReport: Equatable, Encodable {
    struct Entry: Equatable, Encodable {
        /// Relative path with "/" separators, as stored in the archive.
        let path: String
        let byteCount: UInt64
    }

    let file: String
    let entries: [Entry]

    init(file: String, entries: [ArchiveEntry]) {
        self.file = file
        self.entries = entries.map { Entry(path: $0.path, byteCount: $0.byteCount) }
    }
}

/// What `pxenc verify --json` reports for each file that opened and proved intact.
struct VerifyReport: Equatable, Encodable {
    let file: String
    /// The name restored on decryption, from the authenticated metadata.
    let originalName: String
    let byteCount: UInt64
}

/// What `pxenc armor --json` prints for each file.
struct ArmorReport: Equatable, Encodable {
    let file: String
    /// "block", "words", "emoji" or "persian".
    let style: String
    let text: String
}

/// What `pxenc encrypt --json` and `decrypt --json` report for each result written.
struct OutputReport: Equatable, Encodable {
    /// Absolute paths of what went in: one file, every root of an archive, or "-" for piped data.
    let inputs: [String]
    /// Absolute path of the file or folder written.
    let output: String
}

/// Collects results: a line each as they finish, or with `--json` one array at the end, so a
/// script reads a single document whatever failed (failures still go to standard error).
final class OutputLog {
    private let writesJSON: Bool
    private let print: (String) -> Void
    private var reports: [OutputReport] = []

    init(writesJSON: Bool, print: @escaping (String) -> Void) {
        self.writesJSON = writesJSON
        self.print = print
    }

    /// `line` is the text form, such as "note.txt → /Users/me/note.txt.pxenc".
    func record(inputs: [URL?], output: URL, line: String) {
        if writesJSON {
            reports.append(OutputReport(inputs: inputs.map { $0?.path ?? "-" }, output: output.path))
        } else {
            print(line)
        }
    }

    /// Passes `status` through, after printing the array in JSON mode.
    func finish(_ status: Int32) -> Int32 {
        if writesJSON { print(JSONOutput.string(reports)) }
        return status
    }
}

/// The one JSON style of `pxenc`: pretty, sorted keys, slashes unescaped, so output is stable
/// between runs and readable in a terminal. Always an array, one element per file.
enum JSONOutput {
    static func string<Report: Encodable>(_ reports: [Report]) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        // Encoding plain values cannot fail.
        return (try? String(decoding: encoder.encode(reports), as: UTF8.self)) ?? "[]"
    }
}
