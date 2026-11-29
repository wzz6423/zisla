import AppKit

@MainActor
final class DesktopPinPanel: NSPanel {
    enum Interaction: Equatable {
        case idle
        case pressed
        case dragging

        var scale: CGFloat {
            switch self {
            case .idle: 1
            case .pressed: 0.96
            case .dragging: 0.985
            }
        }
    }

    static let desktopLevel = NSWindow.Level(rawValue: NSWindow.Level.normal.rawValue - 1)

    weak var headerRegion: NSView?
    weak var actionRegion: NSView?
    var isEditing = false
    var onFocus: (() -> Void)?
    var onInteractionChanged: ((Interaction) -> Void)?
    private(set) var interaction: Interaction = .idle {
        didSet {
            if interaction != oldValue { onInteractionChanged?(interaction) }
        }
    }
    private var dragStart: (pointer: CGPoint, window: CGPoint)?

    override var canBecomeKey: Bool { isEditing }
    override var canBecomeMain: Bool { false }

    // Keep native glass refractive on the non-key panel, as IslandPanel does.
    @objc(_hasActiveAppearance)
    private func desktopPinHasActiveAppearance() -> Bool { true }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .leftMouseDown || event.type == .rightMouseDown { onFocus?() }
        if !handlePointerEvent(event) { super.sendEvent(event) }
    }

    func handlePointerEvent(_ event: NSEvent, pointerOnScreen: () -> CGPoint = { NSEvent.mouseLocation }) -> Bool {
        switch event.type {
        case .leftMouseDown:
            cancelInteraction()
            guard canDrag(at: event.locationInWindow) else { return false }
            dragStart = (pointerOnScreen(), frame.origin)
            interaction = .pressed
            if isVisible { orderFrontRegardless() }
        case .leftMouseDragged:
            guard let dragStart else { return false }
            // A queued window-relative sample can be stale after the window moves.
            let pointer = pointerOnScreen()
            let delta = CGPoint(x: pointer.x - dragStart.pointer.x, y: pointer.y - dragStart.pointer.y)
            if interaction == .dragging || hypot(delta.x, delta.y) >= 4 {
                interaction = .dragging
                setFrameOrigin(CGPoint(x: dragStart.window.x + delta.x, y: dragStart.window.y + delta.y))
            }
        case .leftMouseUp:
            guard dragStart != nil else { return false }
            cancelInteraction()
        default:
            return false
        }
        return true
    }

    func cancelInteraction() {
        dragStart = nil
        interaction = .idle
    }

    private func canDrag(at point: CGPoint) -> Bool {
        if isEditing {
            guard let headerRegion, headerRegion.window === self else { return false }
            return headerRegion.bounds.contains(headerRegion.convert(point, from: nil))
        }
        guard let contentView, contentView.bounds.contains(contentView.convert(point, from: nil)),
              !(contentView.hitTest(point) is NSScroller),
              let actionRegion, actionRegion.window === self else { return false }
        return !actionRegion.bounds.contains(actionRegion.convert(point, from: nil))
    }
}
