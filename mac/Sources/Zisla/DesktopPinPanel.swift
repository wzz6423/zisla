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
    var isEditing = false
    var onFocus: (() -> Void)?
    var onClose: (() -> Void)?
    var onSave: (() -> Void)?
    var onInteractionChanged: ((Interaction) -> Void)?
    private(set) var interaction: Interaction = .idle {
        didSet {
            if interaction != oldValue { onInteractionChanged?(interaction) }
        }
    }
    private var dragStart: (pointer: CGPoint, window: CGPoint)?

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    // Keep native glass refractive on the non-key panel, as IslandPanel does.
    @objc(_hasActiveAppearance)
    private func desktopPinHasActiveAppearance() -> Bool { true }

    override func sendEvent(_ event: NSEvent) {
        switch event.type {
        case .leftMouseDown:
            onFocus?()
            if !canDrag(at: event.locationInWindow) { takeKeyboardFocus() }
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

    private func takeKeyboardFocus() {
        if isVisible, !isKeyWindow { makeKey() }
    }

    private func canDrag(at point: CGPoint) -> Bool {
        guard let headerRegion, headerRegion.window === self else { return false }
        return headerRegion.bounds.contains(headerRegion.convert(point, from: nil))
    }
}
