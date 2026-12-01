import CryptoKit
import Foundation

/// What a sealed record contains. Stored in clear *and* authenticated,
/// so records cannot be re-labelled, reordered, or have the end cut off.
enum RecordKind: UInt8 {
    case metadata = 0
    case data = 1
    case finalData = 2
}

/// Seals and opens individual records with AES-256-GCM.
///
/// Each record gets a unique nonce (`noncePrefix || index`) and is bound to the
/// file header and its own position through the additional authenticated data.
struct RecordCipher {
    static let tagLength = 16

    private let key: SymmetricKey
    private let headerBytes: Data
    private let noncePrefix: Data

    init(key: SymmetricKey, header: EncryptedFileHeader) {
        self.key = key
        self.headerBytes = header.serialized()
        self.noncePrefix = header.noncePrefix
    }

    func seal(_ plaintext: Data, kind: RecordKind, index: UInt64) throws -> Data {
        let box = try AES.GCM.seal(
            plaintext,
            using: key,
            nonce: try nonce(for: index),
            authenticating: associatedData(kind: kind, index: index)
        )
        return box.ciphertext + box.tag
    }

    func open(_ sealed: Data, kind: RecordKind, index: UInt64) throws -> Data {
        guard sealed.count >= Self.tagLength else { throw EncryptionError.corruptedFile }
        do {
            let box = try AES.GCM.SealedBox(
                nonce: try nonce(for: index),
                ciphertext: sealed.dropLast(Self.tagLength),
                tag: sealed.suffix(Self.tagLength)
            )
            return try AES.GCM.open(box, using: key, authenticating: associatedData(kind: kind, index: index))
        } catch {
            throw kind == .metadata ? EncryptionError.wrongPassword : EncryptionError.corruptedFile
        }
    }

    private func nonce(for index: UInt64) throws -> AES.GCM.Nonce {
        try AES.GCM.Nonce(data: noncePrefix + index.bigEndianBytes)
    }

    private func associatedData(kind: RecordKind, index: UInt64) -> Data {
        var writer = BinaryWriter()
        writer.write(headerBytes)
        writer.write(kind.rawValue)
        writer.write(index)
        return writer.data
    }
}
