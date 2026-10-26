import AppKit
import SwiftUI

/// Laid over a shelf tile to handle its mouse interaction in AppKit: dragging the file out (an NSDraggingSource,
/// so we learn whether the drop landed), double-click to open, the context menu, and hover.
struct ShelfDragSource: NSViewRepresentable {
    let item: ShelfItem
    let icon: NSImage
    var onHover: (Bool) -> Void
    var onOpen: () -> Void
    var onShowInFinder: () -> Void
    var onRemove: () -> Void
    /// Called when the file was dropped somewhere that accepted it.
    var onDraggedOut: () -> Void

    func makeNSView(context: Context) -> SourceView {
        SourceView()
    }

    func updateNSView(_ view: SourceView, context: Context) {
        view.source = self
    }

    final class SourceView: NSView, NSDraggingSource {
        var source: ShelfDragSource?
        private var mouseDownEvent: NSEvent?
        private var trackingArea: NSTrackingArea?
        /// Keeps this view alive until the drag ends, even if the island collapses and SwiftUI drops it.
        private var activeDragRetainer: SourceView?

        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

        override func updateTrackingAreas() {
            super.updateTrackingAreas()
            if let trackingArea { removeTrackingArea(trackingArea) }
            let area = NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                      owner: self)
            addTrackingArea(area)
            trackingArea = area
        }

        override func mouseEntered(with event: NSEvent) { source?.onHover(true) }
        override func mouseExited(with event: NSEvent) { source?.onHover(false) }

        override func mouseDown(with event: NSEvent) {
            mouseDownEvent = event
            if event.clickCount == 2 { source?.onOpen() }
        }

        override func mouseDragged(with event: NSEvent) {
            guard let source, let mouseDownEvent else { return }
            let start = mouseDownEvent.locationInWindow, current = event.locationInWindow
            guard hypot(current.x - start.x, current.y - start.y) > 3 else { return }
            self.mouseDownEvent = nil

            let item = NSDraggingItem(pasteboardWriter: source.item.url as NSURL)
            let iconSize = CGSize(width: 48, height: 48)
            let origin = convert(mouseDownEvent.locationInWindow, from: nil)
            item.setDraggingFrame(CGRect(x: origin.x - iconSize.width / 2, y: origin.y - iconSize.height / 2,
                                         width: iconSize.width, height: iconSize.height),
                                  contents: source.icon)
            activeDragRetainer = self
            beginDraggingSession(with: [item], event: mouseDownEvent, source: self)
        }

        override func menu(for event: NSEvent) -> NSMenu? {
            let menu = NSMenu()
            menu.addItem(MenuAction(title: "Open") { [weak self] in self?.source?.onOpen() })
            menu.addItem(MenuAction(title: "Show in Finder") { [weak self] in self?.source?.onShowInFinder() })
            menu.addItem(.separator())
            menu.addItem(MenuAction(title: "Remove") { [weak self] in self?.source?.onRemove() })
            return menu
        }

        // MARK: NSDraggingSource

        func draggingSession(_ session: NSDraggingSession,
                             sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
            // Copy only: Finder treats .move/.generic as a move on the same volume, taking the original away.
            context == .outsideApplication ? .copy : []
        }

        func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
            if !operation.isEmpty { source?.onDraggedOut() }
            activeDragRetainer = nil
        }
    }
}

/// A menu item that runs a closure.
private final class MenuAction: NSMenuItem {
    private let handler: () -> Void

    init(title: String, handler: @escaping () -> Void) {
        self.handler = handler
        super.init(title: title, action: #selector(run), keyEquivalent: "")
        target = self
    }

    required init(coder: NSCoder) { fatalError("init(coder:) is not used") }

    @objc private func run() { handler() }
}
