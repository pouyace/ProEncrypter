import Foundation

/// Holds what the system hands the app (files to open, text from the Services menu) until the
/// UI is ready to receive it, then delivers each batch exactly once.
final class DeliveryQueue<Element> {
    private var pending: [Element] = []
    private var handler: (([Element]) -> Void)?

    func attach(_ handler: @escaping ([Element]) -> Void) {
        self.handler = handler
        flush()
    }

    func enqueue(_ elements: [Element]) {
        pending.append(contentsOf: elements)
        flush()
    }

    private func flush() {
        guard let handler, !pending.isEmpty else { return }
        let elements = pending
        pending.removeAll()
        handler(elements)
    }
}

/// Double-clicked `.pxenc` files, "Open With", the Dock icon and the Finder Services menu.
typealias FileOpenQueue = DeliveryQueue<URL>
