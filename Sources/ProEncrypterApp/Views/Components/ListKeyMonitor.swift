import AppKit
import SwiftUI

/// Keys the file list responds to when nothing else wants them.
enum ListKey: Equatable {
    case space, up, down, delete

    init?(keyCode: UInt16) {
        switch keyCode {
        case 49: self = .space
        case 126: self = .up
        case 125: self = .down
        case 51, 117: self = .delete   // ⌫ and ⌦
        default: return nil
        }
    }
}

/// Reports unmodified list keys pressed in the window that hosts it (or a sheet on that window) —
/// but never while the user is typing in a text field, so ⌫ in the password field stays ⌫.
///
/// `handler` gets the key and whether it came from a sheet, and returns `true` if it used the
/// key; unused keys continue to the focused control as usual.
struct ListKeyMonitor: NSViewRepresentable {
    let handler: @MainActor (_ key: ListKey, _ fromSheet: Bool) -> Bool

    func makeNSView(context: Context) -> MonitorView {
        MonitorView()
    }

    func updateNSView(_ view: MonitorView, context: Context) {
        view.handler = handler
    }

    static func dismantleNSView(_ view: MonitorView, coordinator: ()) {
        view.stopMonitoring()
    }

    final class MonitorView: NSView {
        var handler: (@MainActor (ListKey, Bool) -> Bool)?
        private var monitor: Any?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            stopMonitoring()
            guard window != nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                guard let self, let handler = self.handler, let host = self.window,
                      let source = event.window,
                      let key = ListKey(keyCode: event.keyCode),
                      event.modifierFlags.intersection([.command, .option, .control, .shift]).isEmpty,
                      !(source.firstResponder is NSText) else { return event }
                let fromSheet = source.sheetParent === host
                guard source === host || fromSheet else { return event }
                return handler(key, fromSheet) ? nil : event
            }
        }

        func stopMonitoring() {
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
        }
    }
}
