import Foundation

/// How much padding hides a file's size: the Padmé scheme (Nikitin et al., PETS 2019).
///
/// Lengths are rounded up so that only the top few significant bits remain — the number of
/// distinct sizes an observer can tell apart drops to O(log log n) per order of magnitude, while
/// the overhead stays below 12% (and shrinks for large files). Tiny files share a 1 KB minimum.
enum SizePadding {
    static let minimumLength: UInt64 = 1024

    static func paddedLength(for length: UInt64, minimum: UInt64 = minimumLength) -> UInt64 {
        let length = max(length, minimum)
        let exponent = UInt64(63 - length.leadingZeroBitCount)                 // ⌊log₂ L⌋
        let exponentBits = UInt64(64 - exponent.leadingZeroBitCount)           // ⌊log₂ E⌋ + 1
        let mask = (UInt64(1) << (exponent - exponentBits)) - 1
        let (rounded, overflow) = length.addingReportingOverflow(mask)
        return overflow ? length : rounded & ~mask
    }
}

/// Appends zero bytes after another source until the padded length is reached.
/// The zeros are encrypted like the content, so they are indistinguishable from it.
final class PaddedByteSource: ByteSource {
    let totalByteCount: UInt64
    private let content: ByteSource
    private var remainingPadding: UInt64
    private var contentFinished = false

    init(padding content: ByteSource, minimumLength: UInt64 = SizePadding.minimumLength) {
        self.content = content
        totalByteCount = SizePadding.paddedLength(for: content.totalByteCount, minimum: minimumLength)
        remainingPadding = totalByteCount - content.totalByteCount
    }

    func read(upTo count: Int) throws -> Data {
        if !contentFinished {
            let piece = try content.read(upTo: count)
            if !piece.isEmpty { return piece }
            contentFinished = true
        }
        let zeros = Int(min(UInt64(count), remainingPadding))
        remainingPadding -= UInt64(zeros)
        return Data(count: zeros)
    }

    func close() {
        content.close()
    }
}
