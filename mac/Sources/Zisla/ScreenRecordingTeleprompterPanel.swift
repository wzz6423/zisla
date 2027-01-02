import AppKit
import SwiftUI
import ZislaCore
import ZislaKit

@MainActor
final class ScreenRecordingTeleprompterPanel: NSPanel {
    struct ResizeEdges: OptionSet, Hashable {
        let rawValue: Int
        static let left = ResizeEdges(rawValue: 1 << 0)
        static let right = ResizeEdges(rawValue: 1 << 1)
        static let bottom = ResizeEdges(rawValue: 1 << 2)
        static let top = ResizeEdges(rawValue: 1 << 3)
    }

    static let resizeEdgeThickness: CGFloat = 8
    static let resizeCornerBand: CGFloat = 16
    static let resizeCornerSquare: CGFloat = 11
    static let topDragHeight: CGFloat = 44

    weak var closeButtonRegion: NSView?
    weak var toggleRegion: NSView?
    private var activeResize: (edges: ResizeEdges, pointer: CGPoint, frame: CGRect)?
    private(set) var activeCursor: NSCursor?
    private var trackingArea: NSTrackingArea?

    override var canBecomeKey: Bool { true }

    init(screen: NSScreen?) {
        let size = CGSize(width: 640, height: 300)
        let bounds = (screen ?? NSScreen.main)?.visibleFrame ?? CGRect(origin: .zero, size: size)
        let frame = ScreenRecordingCaptureBarGeometry.panelFrame(size: size, in: bounds,
                                                                 center: CGPoint(x: bounds.midX, y: bounds.maxY - size.height / 2 - 24))
        super.init(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel, .resizable],
                   backing: .buffered, defer: false)
        minSize = NSSize(width: 400, height: 180)
        level = .screenSaver
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        acceptsMouseMovedEvents = true
        setAccessibilityIdentifier("screenRecording.teleprompterPanel")
    }

    func installContent(model: ScreenRecordingStudioModel, languageStore: AppLanguageStore) {
        title = AppLocalization.text("提词器")
        let header = ScreenRecordingTeleprompterHeader(model: model, windowID: CGWindowID(windowNumber))
        let view = TeleprompterView(
            recordingHeader: header,
            lipReading: model.lipReading,
            settingsStore: model.settingsStore
        ) { model.showsTeleprompter = false }
        let host = NSHostingView(rootView: AppLanguageEnvironment(languageStore: languageStore, content: view))
        host.sizingOptions = []
        if let trackingArea, let previous = contentView { previous.removeTrackingArea(trackingArea) }
        let area = NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                  owner: self, userInfo: nil)
        host.addTrackingArea(area)
        trackingArea = area
        contentView = host
    }

    override func orderOut(_ sender: Any?) {
        activeResize = nil
        clearPointerCursor()
        super.orderOut(sender)
    }

    override func sendEvent(_ event: NSEvent) {
        if handlePointerEvent(event) { return }
        if event.type == .cursorUpdate, let cursor = pointerCursor(at: event.locationInWindow) {
            activeCursor = cursor
            cursor.set()
            return
        }
        super.sendEvent(event)
        if event.type == .mouseMoved {
            updatePointerCursor(at: event.locationInWindow)
        }
    }

    override func mouseEntered(with event: NSEvent) {
        updatePointerCursor(at: event.locationInWindow)
    }

    override func mouseMoved(with event: NSEvent) {
        updatePointerCursor(at: event.locationInWindow)
    }

    override func mouseExited(with event: NSEvent) {
        if activeResize == nil { clearPointerCursor() }
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        TextEditingCommands.performKeyEquivalent(with: event, in: self) || super.performKeyEquivalent(with: event)
    }

    func handlePointerEvent(
        _ event: NSEvent,
        pointerOnScreen: () -> CGPoint = { NSEvent.mouseLocation },
        performDrag: ((NSEvent) -> Void)? = nil
    ) -> Bool {
        switch event.type {
        case .leftMouseDown:
            let point = event.locationInWindow
            let edges = Self.resizeEdges(at: point, in: frame.size)
            if !edges.isEmpty {
                activeResize = (edges: edges, pointer: pointerOnScreen(), frame: frame)
                if let cursor = Self.resizeCursor(for: edges) {
                    activeCursor = cursor
                    cursor.set()
                }
                return true
            }
            if shouldDragWindow(at: point) {
                activeCursor = .closedHand
                NSCursor.closedHand.push()
                defer {
                    NSCursor.pop()
                    updatePointerCursor(at: convertPoint(fromScreen: pointerOnScreen()))
                }
                (performDrag ?? { self.performDrag(with: $0) })(event)
                return true
            }
            return false
        case .leftMouseDragged:
            guard let activeResize else { return false }
            let pointer = pointerOnScreen()
            let delta = CGSize(width: pointer.x - activeResize.pointer.x, height: pointer.y - activeResize.pointer.y)
            let next = Self.resizedFrame(from: activeResize.frame, edges: activeResize.edges, delta: delta, minSize: minSize)
            if next != frame { setFrame(next, display: isVisible) }
            activeCursor?.set()
            return true
        case .leftMouseUp:
            guard activeResize != nil else { return false }
            activeResize = nil
            updatePointerCursor(at: event.locationInWindow)
            return true
        default:
            return false
        }
    }

    func pointerCursor(at point: CGPoint) -> NSCursor? {
        if let activeResize { return Self.resizeCursor(for: activeResize.edges) }
        if let resize = Self.resizeCursor(for: Self.resizeEdges(at: point, in: frame.size)) { return resize }
        if shouldDragWindow(at: point) { return .openHand }
        return nil
    }

    func shouldDragWindow(at point: CGPoint) -> Bool {
        guard point.x >= 0, point.x <= frame.width,
              point.y >= frame.height - Self.topDragHeight, point.y <= frame.height else { return false }
        return !contains(closeButtonRegion, at: point) && !contains(toggleRegion, at: point)
    }

    static func resizeEdges(at point: CGPoint, in size: CGSize) -> ResizeEdges {
        guard size.width >= resizeEdgeThickness * 2, size.height >= resizeEdgeThickness * 2,
              point.x >= 0, point.x <= size.width, point.y >= 0, point.y <= size.height else { return [] }
        let onLeft = point.x <= resizeEdgeThickness
        let onRight = point.x >= size.width - resizeEdgeThickness
        let onBottom = point.y <= resizeEdgeThickness
        let onTop = point.y >= size.height - resizeEdgeThickness
        var result: ResizeEdges = []
        if onLeft || onRight || onBottom || onTop {
            if onLeft || (point.x <= resizeCornerBand && (onBottom || onTop)) { result.insert(.left) }
            if onRight || (point.x >= size.width - resizeCornerBand && (onBottom || onTop)) { result.insert(.right) }
            if onBottom || (point.y <= resizeCornerBand && (onLeft || onRight)) { result.insert(.bottom) }
            if onTop || (point.y >= size.height - resizeCornerBand && (onLeft || onRight)) { result.insert(.top) }
            return result
        }
        let nearLeft = point.x <= resizeCornerSquare
        let nearRight = point.x >= size.width - resizeCornerSquare
        let nearBottom = point.y <= resizeCornerSquare
        let nearTop = point.y >= size.height - resizeCornerSquare
        if (nearLeft || nearRight) && (nearBottom || nearTop) {
            if nearLeft { result.insert(.left) }
            if nearRight { result.insert(.right) }
            if nearBottom { result.insert(.bottom) }
            if nearTop { result.insert(.top) }
        }
        return result
    }

    static func resizedFrame(from start: CGRect, edges: ResizeEdges, delta: CGSize, minSize: CGSize) -> CGRect {
        var minX = start.minX
        var maxX = start.maxX
        var minY = start.minY
        var maxY = start.maxY
        if edges.contains(.left) { minX = min(start.maxX - minSize.width, start.minX + delta.width) }
        if edges.contains(.right) { maxX = max(start.minX + minSize.width, start.maxX + delta.width) }
        if edges.contains(.bottom) { minY = min(start.maxY - minSize.height, start.minY + delta.height) }
        if edges.contains(.top) { maxY = max(start.minY + minSize.height, start.maxY + delta.height) }
        return CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
    }

    static func resizeCursor(for edges: ResizeEdges) -> NSCursor? {
        guard !edges.isEmpty else { return nil }
        if #available(macOS 15.0, *) {
            switch edges {
            case .left: return .frameResize(position: .left, directions: .all)
            case .right: return .frameResize(position: .right, directions: .all)
            case .top: return .frameResize(position: .top, directions: .all)
            case .bottom: return .frameResize(position: .bottom, directions: .all)
            case [.top, .left]: return .frameResize(position: .topLeft, directions: .all)
            case [.top, .right]: return .frameResize(position: .topRight, directions: .all)
            case [.bottom, .left]: return .frameResize(position: .bottomLeft, directions: .all)
            case [.bottom, .right]: return .frameResize(position: .bottomRight, directions: .all)
            default: return nil
            }
        }
        if edges == .left || edges == .right { return .resizeLeftRight }
        if edges == .top || edges == .bottom { return .resizeUpDown }
        return .crosshair
    }

    private func updatePointerCursor(at point: CGPoint) {
        if let cursor = pointerCursor(at: point) {
            activeCursor = cursor
            cursor.set()
        } else {
            clearPointerCursor()
        }
    }

    private func clearPointerCursor() {
        guard let cursor = activeCursor else { return }
        activeCursor = nil
        if NSCursor.current == cursor { NSCursor.arrow.set() }
        if let contentView { invalidateCursorRects(for: contentView) }
    }

    private func contains(_ region: NSView?, at point: CGPoint) -> Bool {
        guard let region, region.window === self else { return false }
        return region.bounds.contains(region.convert(point, from: nil))
    }
}

struct TeleprompterPanelRegionTracker: NSViewRepresentable {
    enum Kind { case closeButton, toggle }
    let kind: Kind

    final class RegionView: NSView {
        var kind: Kind = .closeButton

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            attach(to: window as? ScreenRecordingTeleprompterPanel)
        }

        private func attach(to panel: ScreenRecordingTeleprompterPanel?) {
            guard let panel else { return }
            switch kind {
            case .closeButton: panel.closeButtonRegion = self
            case .toggle: panel.toggleRegion = self
            }
        }

        // Keep hit testing transparent so the underlying SwiftUI control handles clicks.
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
    }

    func makeNSView(context: Context) -> RegionView {
        let view = RegionView()
        view.kind = kind
        return view
    }

    func updateNSView(_ view: RegionView, context: Context) {}
}

struct ScreenRecordingTeleprompterHeader: View {
    @ObservedObject var model: ScreenRecordingStudioModel
    let windowID: CGWindowID

    var body: some View {
        HStack(spacing: 8) {
            ScreenRecordingCaptureBarDragHandle()
                .frame(width: 28, height: 28)
                .help(AppLocalization.text("拖动工具栏"))
            if model.configuration.mode != .window {
                Toggle(AppLocalization.text("录制提词器"), isOn: Binding(
                    get: { model.configuration.teleprompterWindowID == windowID },
                    set: { model.configuration.teleprompterWindowID = $0 ? windowID : nil }
                ))
                .disabled(model.isRecording)
                .accessibilityIdentifier("screenRecording.includesTeleprompter")
                .background { TeleprompterPanelRegionTracker(kind: .toggle) }
                .padding(.trailing, 10)
            }
        }
        .font(.callout)
        .environment(\.colorScheme, .dark)
        .padding(.horizontal, 6)
        .background(.black.opacity(0.75), in: Capsule())
        .padding(.top, 8)
    }
}
