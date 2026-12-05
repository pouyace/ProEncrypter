import Foundation

/// A single self-overwriting progress line ("photo.jpg  42%") for a terminal's standard error.
/// Redraws only when the whole percentage changes, so huge files do not flood the terminal.
/// Not shown when standard error is a file or pipe; `main` decides that.
public final class ProgressDisplay: @unchecked Sendable {
    private let write: (String) -> Void
    private let lock = NSLock()
    private var lastPercent: Int?

    public init(write: @escaping (String) -> Void) {
        self.write = write
    }

    func update(label: String, fraction: Double) {
        let percent = Int((min(max(fraction, 0), 1) * 100).rounded(.down))
        lock.lock()
        defer { lock.unlock() }
        guard percent != lastPercent else { return }
        lastPercent = percent
        // \r returns to the start of the line, \u{1B}[K erases what a longer label left behind.
        write("\r" + label + "  " + String(percent) + "%\u{1B}[K")
    }

    /// Clears the line, so the result message that follows starts clean.
    func finish() {
        lock.lock()
        defer { lock.unlock() }
        guard lastPercent != nil else { return }
        lastPercent = nil
        write("\r\u{1B}[K")
    }
}
