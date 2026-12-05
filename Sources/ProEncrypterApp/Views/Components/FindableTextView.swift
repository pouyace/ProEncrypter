import AppKit
import SwiftUI

/// Read-only text with the system find bar (⌘F, ⌘G) and selection. Copies go through
/// `SensitiveClipboard`, so decrypted text does not stay on the clipboard.
struct FindableTextView: NSViewRepresentable {
    let text: String

    func makeNSView(context: Context) -> NSScrollView {
        let textView = GuardedTextView(frame: .zero)
        textView.isEditable = false
        textView.isSelectable = true
        textView.usesFindBar = true
        textView.isIncrementalSearchingEnabled = true
        textView.drawsBackground = false
        textView.font = .monospacedSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)
        textView.textContainerInset = NSSize(width: 12, height: 12)
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.textContainer?.widthTracksTextView = true
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        textView.string = text

        let scrollView = NSScrollView()
        scrollView.hasVerticalScroller = true
        scrollView.drawsBackground = false
        scrollView.documentView = textView
        // Focus the text so ⌘F and ⌘A work without clicking first.
        DispatchQueue.main.async { textView.window?.makeFirstResponder(textView) }
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        guard let textView = scrollView.documentView as? NSTextView, textView.string != text else { return }
        textView.string = text
    }
}

/// Marks copied text as sensitive and handles ⌘F itself, so the find bar opens even where
/// the menu bar has no Find item.
private final class GuardedTextView: NSTextView {
    override func copy(_ sender: Any?) {
        super.copy(sender)
        SensitiveClipboard.shared.protectCurrentContents()
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        if flags == .command, event.charactersIgnoringModifiers == "f" {
            let showFindBar = NSMenuItem()
            showFindBar.tag = NSTextFinder.Action.showFindInterface.rawValue
            performTextFinderAction(showFindBar)
            return true
        }
        return super.performKeyEquivalent(with: event)
    }
}
