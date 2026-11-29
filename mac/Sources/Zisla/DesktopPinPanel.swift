import AppKit
import ZislaKit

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
    weak var resizeRegion: NSView?
    var isEditing = false
    var onFocus: (() -> Void)?
    var onClose: (() -> Void)?
    var onSave: (() -> Void)?
    var onResize: ((CGRect, CGSize) -> Void)?
    var onInteractionChanged: ((Interaction) -> Void)?
    private(set) var interaction: Interaction = .idle {
        didSet {
            if interaction != oldValue { onInteractionChanged?(interaction) }
        }
    }
    private var dragStart: (pointer: CGPoint, frame: CGRect, resizing: Bool)?

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    // Keep native glass refractive on the non-key panel, as IslandPanel does.
    @objc(_hasActiveAppearance)
    private func desktopPinHasActiveAppearance() -> Bool { true }

    override func sendEvent(_ event: NSEvent) {
        switch event.type {
        case .leftMouseDown:
            onFocus?()
            if !contains(headerRegion, at: event.locationInWindow) { takeKeyboardFocus() }
        case .leftMouseUp where interaction == .pressed:
            takeKeyboardFocus()
        case .rightMouseDown:
            onFocus?()
            if contentView?.hitTest(event.locationInWindow)?.needsPanelToBecomeKey == true { takeKeyboardFocus() }
        default: break
        }
        if !handlePointerEvent(event) { super.sendEvent(event) }
    }

    override func performClose(_ sender: Any?) {
        onClose?()
    }

    override func validateUserInterfaceItem(_ item: any NSValidatedUserInterfaceItem) -> Bool {
        if item.action == #selector(performClose(_:)) { return onClose != nil }
        return super.validateUserInterfaceItem(item)
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let modifiers = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            .subtracting([.capsLock, .numericPad, .function])
        if modifiers == .command {
            switch event.charactersIgnoringModifiers?.lowercased() {
            case "s" where isEditing && onSave != nil:
                onSave?()
                return true
            case "w" where onClose != nil:
                performClose(nil)
                return true
            default: break
            }
        }
        return TextEditingCommands.performKeyEquivalent(with: event, in: self) || super.performKeyEquivalent(with: event)
    }

    func handlePointerEvent(_ event: NSEvent, pointerOnScreen: () -> CGPoint = { NSEvent.mouseLocation }) -> Bool {
        switch event.type {
        case .leftMouseDown:
            cancelInteraction()
            let resizing = contains(resizeRegion, at: event.locationInWindow)
            guard resizing || contains(headerRegion, at: event.locationInWindow) else { return false }
            dragStart = (pointerOnScreen(), frame, resizing)
            if !resizing { interaction = .pressed }
            if isVisible { orderFrontRegardless() }
        case .leftMouseDragged:
            guard let dragStart else { return false }
            // A queued window-relative sample can be stale after the window moves.
            let pointer = pointerOnScreen()
            let delta = CGPoint(x: pointer.x - dragStart.pointer.x, y: pointer.y - dragStart.pointer.y)
            if dragStart.resizing {
                onResize?(dragStart.frame, CGSize(width: delta.x, height: -delta.y))
            } else if interaction == .dragging || hypot(delta.x, delta.y) >= 4 {
                interaction = .dragging
                setFrameOrigin(CGPoint(x: dragStart.frame.minX + delta.x, y: dragStart.frame.minY + delta.y))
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

    private func takeKeyboardFocus() {
        if isVisible, !isKeyWindow { makeKey() }
    }

    private func contains(_ region: NSView?, at point: CGPoint) -> Bool {
        guard let region, region.window === self else { return false }
        return region.bounds.contains(region.convert(point, from: nil))
    }
}
