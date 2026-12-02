import AppKit
import SwiftUI

/// Keeps a binding in sync with the Caps Lock key while the view is on screen.
private struct CapsLockTracking: ViewModifier {
    @Binding var isOn: Bool
    @State private var monitor: Any?

    func body(content: Content) -> some View {
        content
            .onAppear {
                isOn = NSEvent.modifierFlags.contains(.capsLock)
                monitor = NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) { event in
                    isOn = event.modifierFlags.contains(.capsLock)
                    return event
                }
            }
            .onDisappear {
                if let monitor { NSEvent.removeMonitor(monitor) }
                monitor = nil
            }
    }
}

extension View {
    /// Updates `isOn` whenever Caps Lock is toggled — a common cause of "wrong password".
    func trackingCapsLock(_ isOn: Binding<Bool>) -> some View {
        modifier(CapsLockTracking(isOn: isOn))
    }
}
