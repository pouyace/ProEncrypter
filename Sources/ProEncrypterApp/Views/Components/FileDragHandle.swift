import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// The file's icon; drag it into Finder or Mail to drop a decrypted copy there.
struct FileDragHandle: NSViewRepresentable {
    let fileName: String
    let data: Data

    func makeNSView(context: Context) -> DragHandleView {
        DragHandleView(promise: PreviewFilePromise(fileName: fileName, data: data))
    }

    func updateNSView(_ view: DragHandleView, context: Context) {
        if view.promise.fileName != fileName {
            view.promise = PreviewFilePromise(fileName: fileName, data: data)
        }
    }
}

final class DragHandleView: NSView, NSDraggingSource {
    var promise: PreviewFilePromise {
        didSet { needsDisplay = true }
    }

    init(promise: PreviewFilePromise) {
        self.promise = promise
        super.init(frame: NSRect(x: 0, y: 0, width: 24, height: 24))
        toolTip = String(localized: "Drag to Finder or Mail to save a decrypted copy")
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    override var intrinsicContentSize: NSSize { NSSize(width: 24, height: 24) }

    private var icon: NSImage {
        NSWorkspace.shared.icon(for: UTType(promise.fileType) ?? .data)
    }

    override func draw(_ dirtyRect: NSRect) {
        icon.draw(in: bounds)
    }

    override func mouseDown(with event: NSEvent) {
        // Swallow the click so the sheet does not start a window drag.
    }

    override func mouseDragged(with event: NSEvent) {
        let item = NSDraggingItem(pasteboardWriter: promise.makeProvider())
        item.setDraggingFrame(bounds, contents: icon)
        beginDraggingSession(with: [item], event: event, source: self)
    }

    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        .copy
    }
}
