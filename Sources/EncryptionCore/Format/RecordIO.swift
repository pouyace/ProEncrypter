import Foundation

/// On-disk framing of a record: `kind (1) | length (4, big-endian) | sealed bytes`.
enum RecordIO {
    static let prefixLength = 1 + 4

    static func write(_ sealed: Data, kind: RecordKind, to handle: FileHandle) throws {
        var writer = BinaryWriter()
        writer.write(kind.rawValue)
        writer.write(UInt32(sealed.count))
        writer.write(sealed)
        try handle.write(contentsOf: writer.data)
    }

    /// Reads the next record, or returns `nil` at a clean end of file.
    static func read(from handle: FileHandle, maximumLength: Int) throws -> (kind: RecordKind, sealed: Data)? {
        let prefix = try handle.readExactly(prefixLength)
        if prefix.isEmpty { return nil }
        guard prefix.count == prefixLength else { throw EncryptionError.corruptedFile }

        var reader = BinaryReader(prefix)
        guard let kind = RecordKind(rawValue: try reader.read(UInt8.self)) else {
            throw EncryptionError.corruptedFile
        }
        let length = Int(try reader.read(UInt32.self))
        guard length <= maximumLength else { throw EncryptionError.corruptedFile }

        let sealed = try handle.readExactly(length)
        guard sealed.count == length else { throw EncryptionError.corruptedFile }
        return (kind, sealed)
    }
}

extension FileHandle {
    /// Reads up to `count` bytes, looping over short reads. Returns fewer bytes only at end of file.
    func readExactly(_ count: Int) throws -> Data {
        var result = Data()
        while result.count < count {
            guard let chunk = try read(upToCount: count - result.count), !chunk.isEmpty else { break }
            result.append(chunk)
        }
        return result
    }
}
