import Foundation

/// Overwrites secret byte buffers we own before they are released.
///
/// Uses `memset_s`, which — unlike a plain loop or `memset` — the optimiser is not allowed to
/// drop as a "dead store" just because the buffer is never read again.
enum SecureWipe {
    static func wipe(_ bytes: inout [UInt8]) {
        bytes.withUnsafeMutableBytes { buffer in
            guard let base = buffer.baseAddress, buffer.count > 0 else { return }
            _ = memset_s(base, buffer.count, 0, buffer.count)
        }
    }
}
