import AppKit

/// What `SensitiveClipboard` needs from a pasteboard: `NSPasteboard` in the app, a fake in tests.
/// As with `NSPasteboard`, `changeCount` moves on `clearContents()` (a new owner), not on writes.
protocol PasteboardWriting: AnyObject {
    var changeCount: Int { get }
    @discardableResult func clearContents() -> Int
    @discardableResult func setString(_ string: String, forType dataType: NSPasteboard.PasteboardType) -> Bool
}

extension NSPasteboard: PasteboardWriting {}

/// Copies passwords and decrypted text so they do not linger: the item is marked concealed
/// (clipboard managers that follow the nspasteboard.org convention skip it) and removed after
/// `clearDelay`, unless something else was copied in the meantime.
@MainActor
final class SensitiveClipboard {
    static let shared = SensitiveClipboard()

    static let clearDelay: TimeInterval = 60
    static let concealedType = NSPasteboard.PasteboardType("org.nspasteboard.ConcealedType")

    typealias Scheduler = (TimeInterval, @escaping @MainActor () -> Void) -> Void

    private let pasteboard: PasteboardWriting
    private let schedule: Scheduler

    init(pasteboard: PasteboardWriting = NSPasteboard.general, schedule: @escaping Scheduler = SensitiveClipboard.afterDelay) {
        self.pasteboard = pasteboard
        self.schedule = schedule
    }

    /// Replaces the clipboard with `string`. Encrypted blocks are not secret and pass
    /// `sensitive: false`, so they stay until the user pastes them somewhere.
    func copy(_ string: String, sensitive: Bool = true) {
        pasteboard.clearContents()
        pasteboard.setString(string, forType: .string)
        if sensitive { protectCurrentContents() }
    }

    /// Protects what was just copied by someone else (a text view's ⌘C).
    func protectCurrentContents() {
        pasteboard.setString("", forType: Self.concealedType)
        let ownChange = pasteboard.changeCount
        schedule(Self.clearDelay) { [weak self] in self?.clear(ifStillAt: ownChange) }
    }

    /// Clears the clipboard only if it still holds our item.
    func clear(ifStillAt changeCount: Int) {
        guard pasteboard.changeCount == changeCount else { return }
        pasteboard.clearContents()
    }

    nonisolated static func afterDelay(_ delay: TimeInterval, _ work: @escaping @MainActor () -> Void) {
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
            work()
        }
    }
}
