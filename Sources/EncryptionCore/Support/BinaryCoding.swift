import Foundation

/// Appends fixed-width integers (big-endian) and raw bytes to a buffer.
struct BinaryWriter {
    private(set) var data = Data()

    mutating func write(_ bytes: Data) {
        data.append(bytes)
    }

    mutating func write<T: FixedWidthInteger>(_ value: T) {
        withUnsafeBytes(of: value.bigEndian) { data.append(contentsOf: $0) }
    }
}

/// Sequentially reads values written by `BinaryWriter`.
/// Any out-of-bounds read is reported as `EncryptionError.corruptedFile`.
struct BinaryReader {
    private let data: Data
    private(set) var offset = 0

    init(_ data: Data) {
        // Re-base so indices always start at zero, even for slices.
        self.data = Data(data)
    }

    var remainingCount: Int { data.count - offset }

    mutating func readBytes(_ count: Int) throws -> Data {
        guard count >= 0, remainingCount >= count else { throw EncryptionError.corruptedFile }
        defer { offset += count }
        return data.subdata(in: offset..<(offset + count))
    }

    mutating func read<T: FixedWidthInteger>(_ type: T.Type) throws -> T {
        let bytes = try readBytes(MemoryLayout<T>.size)
        return bytes.reduce(T.zero) { ($0 << 8) | T($1) }
    }
}

extension FixedWidthInteger {
    /// Big-endian byte representation.
    var bigEndianBytes: Data {
        withUnsafeBytes(of: bigEndian) { Data($0) }
    }
}
