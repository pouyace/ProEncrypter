import CryptoKit
import Foundation

/// Any file used as a second secret next to the password. Only its SHA-256 digest is kept;
/// the file itself is never modified or copied.
public struct Keyfile: Equatable, Sendable {
    /// Keyfiles made by the app: 64 random bytes, far beyond what can be guessed.
    public static let generatedByteCount = 64

    public let digest: Data

    public init(digest: Data) {
        self.digest = digest
    }

    /// Hashes the file in chunks, so even a large photo or video can serve as a keyfile.
    public init(contentsOf url: URL) throws {
        let handle: FileHandle
        do {
            handle = try FileHandle(forReadingFrom: url)
        } catch {
            throw EncryptionError.invalidKeyfile
        }
        defer { try? handle.close() }

        var hasher = SHA256()
        var byteCount = 0
        while let chunk = try handle.read(upToCount: 1 << 20), !chunk.isEmpty {
            hasher.update(data: chunk)
            byteCount += chunk.count
        }
        // An empty file has a well-known digest and would add no secret at all.
        guard byteCount > 0 else { throw EncryptionError.invalidKeyfile }
        digest = Data(hasher.finalize())
    }

    /// Contents for a new keyfile; write them anywhere the user chooses and keep a backup.
    public static func generateContents() -> Data {
        SecureRandom.bytes(count: generatedByteCount)
    }
}
