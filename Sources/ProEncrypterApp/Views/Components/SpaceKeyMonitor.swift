import AppKit
import SwiftUI

/// Reports unmodified Space presses in the window that hosts it (or a sheet on that window),
/// Quick Look style — except while the user is typing in a text field.
///
/// `handler` receives whether the key came from a sheet and returns `true` if it used the key;
/// unused keys continue to the focused control as usual.
struct SpaceKeyMonitor: NSViewRepresentable {
    let handler: @MainActor (_ fromSheet: Bool) -> Bool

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
        private static let spaceKeyCode: UInt16 = 49

        var handler: (@MainActor (Bool) -> Bool)?
        private var monitor: Any?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            stopMonitoring()
            guard window != nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                guard let self, let handler = self.handler, let host = self.window,
                      let source = event.window,
                      event.keyCode == Self.spaceKeyCode,
                      event.modifierFlags.intersection([.command, .option, .control, .shift]).isEmpty,
                      !(source.firstResponder is NSText) else { return event }
                let fromSheet = source.sheetParent === host
                guard source === host || fromSheet else { return event }
                return handler(fromSheet) ? nil : event
            }
        }

        func stopMonitoring() {
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
        }
    }
}
