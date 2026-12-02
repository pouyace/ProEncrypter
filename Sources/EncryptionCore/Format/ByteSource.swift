import Foundation

/// A sequential stream of plaintext to encrypt: a single file, or many files bundled on the fly.
protocol ByteSource: AnyObject {
    /// Exact number of bytes the source will produce.
    var totalByteCount: UInt64 { get }
    /// Returns up to `count` bytes; an empty result means the end was reached.
    func read(upTo count: Int) throws -> Data
    func close()
}

extension ByteSource {
    /// Reads until `count` bytes are collected or the source is exhausted.
    func readChunk(_ count: Int) throws -> Data {
        var chunk = Data()
        while chunk.count < count {
            let piece = try read(upTo: count - chunk.count)
            if piece.isEmpty { break }
            chunk.append(piece)
        }
        return chunk
    }
}

/// Streams one file from disk. Reads exactly the size measured up front, so a file that keeps
/// growing while it is encrypted still produces a consistent container.
final class FileByteSource: ByteSource {
    let totalByteCount: UInt64
    private let handle: FileHandle
    private var remaining: UInt64

    init(url: URL) throws {
        let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
        totalByteCount = (attributes[.size] as? NSNumber)?.uint64Value ?? 0
        remaining = totalByteCount
        handle = try FileHandle(forReadingFrom: url)
    }

    func read(upTo count: Int) throws -> Data {
        guard remaining > 0 else { return Data() }
        let piece = try handle.read(upToCount: Int(min(UInt64(count), remaining))) ?? Data()
        remaining -= UInt64(piece.count)
        return piece
    }

    func close() {
        try? handle.close()
    }
}
