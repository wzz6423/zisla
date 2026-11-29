import AppKit
import CoreText
import SwiftUI
import UniformTypeIdentifiers
import ZislaCore
import ZislaKit

enum DesktopPinPreview {
    case loading
    case unavailable
    case text(String, editable: Bool)
    case file(String?, image: NSImage?)
    case image(String?, image: NSImage?)
    case note(NotesAppBridge.NoteSummary, text: String?)
    case agenda(CalendarEventSnapshot)

    var canEdit: Bool {
        switch self {
        case .text(_, let editable): editable
        case .note: true
        case .agenda(let item): item.allowsContentModifications && !item.isProjectedOccurrence
        case .loading, .unavailable, .file, .image: false
        }
    }

    fileprivate var imageLayout: DesktopPinImageLayout? {
        guard case .image(let name, let image?) = self,
              image.size.width > 0, image.size.height > 0 else { return nil }
        let aspectRatio = image.size.width / image.size.height
        guard aspectRatio.isFinite, aspectRatio > 0 else { return nil }
        return DesktopPinImageLayout(aspectRatio: aspectRatio, showsName: name != nil)
    }
}

private enum DesktopPinCardLayout {
    static let inset: CGFloat = 12
    static let spacing: CGFloat = 8
    static let headerHeight: CGFloat = 24
    static let fileNameHeight: CGFloat = 18
    static let fileSpacing: CGFloat = 6
}

fileprivate struct DesktopPinImageLayout: Equatable {
    enum Axis { case width, height }

    private static let horizontalChrome = DesktopPinCardLayout.inset * 2
    let aspectRatio: CGFloat
    let showsName: Bool

    private var verticalChrome: CGFloat {
        let header = Self.horizontalChrome + DesktopPinCardLayout.headerHeight + DesktopPinCardLayout.spacing
        return header + (showsName ? DesktopPinCardLayout.fileNameHeight + DesktopPinCardLayout.fileSpacing : 0)
    }

    func resizeAxis(for proposed: CGSize, from start: CGSize) -> Axis {
        let widthChange = abs(proposed.width - start.width)
        let heightChange = abs(proposed.height - start.height) * aspectRatio
        return widthChange >= heightChange ? .width : .height
    }

    func size(for proposed: CGSize, minimum: CGSize, maximum: CGSize, resize: (start: CGSize, axis: Axis)? = nil) -> CGSize {
        let desiredImageWidth: CGFloat
        if let resize {
            let change = switch resize.axis {
            case .width: proposed.width - resize.start.width
            case .height: (proposed.height - resize.start.height) * aspectRatio
            }
            desiredImageWidth = imageWidth(fitting: resize.start) + change
        } else {
            desiredImageWidth = imageWidth(fitting: proposed)
        }
        return size(forImageWidth: desiredImageWidth, minimum: minimum, maximum: maximum)
    }

    func cornerSize(from start: CGSize, delta: CGSize, minimum: CGSize, maximum: CGSize) -> CGSize {
        // Project the pointer's movement onto the image diagonal for continuous proportional resizing.
        let length = hypot(aspectRatio, 1)
        let x = aspectRatio / length, y = 1 / length
        let widthChange = (delta.width * x + delta.height * y) * x
        return size(forImageWidth: imageWidth(fitting: start) + widthChange, minimum: minimum, maximum: maximum)
    }

    private func size(forImageWidth desiredImageWidth: CGFloat, minimum: CGSize, maximum: CGSize) -> CGSize {
        // Padding at the card's minimum size leaves room for the controls while preserving the image ratio.
        let fittedWidth = min(max(desiredImageWidth, imageWidth(fitting: minimum)), imageWidth(fitting: maximum))
        return CGSize(
            width: min(maximum.width, max(minimum.width, fittedWidth + Self.horizontalChrome)),
            height: min(maximum.height, max(minimum.height, fittedWidth / aspectRatio + verticalChrome))
        )
    }

    private func imageWidth(fitting size: CGSize) -> CGFloat {
        max(0, min(size.width - Self.horizontalChrome, (size.height - verticalChrome) * aspectRatio))
    }
}

@MainActor
final class DesktopPinWindow: NSObject, ObservableObject, NSWindowDelegate {
    static let size = CGSize(width: 296, height: 188)
    static let minimumSize = CGSize(width: 216, height: 144)
    private static let desktopSpaces: NSWindow.CollectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]

    private struct ImageResize {
        let start: CGSize
        var axis: DesktopPinImageLayout.Axis?
    }

    @Published var preview: DesktopPinPreview = .loading {
        didSet {
            if preview.imageLayout != oldValue.imageLayout, !panel.inLiveResize { fitOnScreen() }
        }
    }
    @Published var draft: String?
    @Published var errorMessage: String?
    @Published private(set) var focus: DesktopPinFocus = .application
    @Published private(set) var isAlwaysOnTop = false
    @Published private(set) var interaction: DesktopPinPanel.Interaction = .idle
    private(set) var originalText: String?
    var previewTask: Task<Void, Never>?

    let panel: DesktopPinPanel
    let resolveDragFileURL: (() -> URL?)?
    private let id: UUID
    private let frameName: String
    private var liveImageResize: ImageResize?
    var isVisible: Bool { panel.isVisible }
    var frame: CGRect { panel.frame }
    var isEmphasized: Bool { focus.emphasizes(id) }
    var canSaveDraft: Bool { draft?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false }
    private var restingLevel: NSWindow.Level { isAlwaysOnTop ? IslandPanel.onTopLevel : DesktopPinPanel.desktopLevel }

    init(
        id: UUID,
        sourceTitle: String,
        sourceSymbol: String,
        languageStore: AppLanguageStore,
        initialFrame: CGRect,
        focus: @escaping () -> Void,
        edit: @escaping () -> Void,
        save: @escaping () -> Void,
        toggleAlwaysOnTop: @escaping () -> Void,
        unpin: @escaping () -> Void,
        resolveDragFileURL: (() -> URL?)? = nil
    ) {
        self.id = id
        self.resolveDragFileURL = resolveDragFileURL
        frameName = "DesktopPin-\(id.uuidString)"
        panel = DesktopPinPanel(contentRect: initialFrame, styleMask: [.borderless, .nonactivatingPanel, .resizable], backing: .buffered, defer: false)
        super.init()
        panel.isReleasedWhenClosed = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hidesOnDeactivate = false
        panel.becomesKeyOnlyIfNeeded = true
        panel.level = DesktopPinPanel.desktopLevel
        panel.collectionBehavior = Self.desktopSpaces
        panel.delegate = self
        panel.setFrameUsingName(frameName)
        panel.setFrameAutosaveName(frameName)
        fitOnScreen()
        panel.onFocus = focus
        panel.onClose = unpin
        let saveDraft = { [weak self] in
            guard self?.canSaveDraft == true else { return }
            save()
        }
        panel.onSave = saveDraft
        panel.onResize = { [weak self] start, delta in self?.resizeFromHandle(start: start, delta: delta) }
        panel.onInteractionChanged = { [weak self] interaction in
            guard let self else { return }
            let dropped = self.interaction == .dragging && interaction == .idle
            self.interaction = interaction
            if dropped, self.panel.isVisible { self.fitOnScreen() }
        }

        let view = DesktopPinCard(window: self, sourceTitle: sourceTitle, sourceSymbol: sourceSymbol,
                                  edit: edit, save: saveDraft, toggleAlwaysOnTop: toggleAlwaysOnTop, unpin: unpin)
        let hosting = NSHostingView(rootView: AppLanguageEnvironment(languageStore: languageStore, content: view))
        hosting.sizingOptions = []
        panel.contentView = hosting
    }

    func show() {
        if !panel.isVisible { panel.orderFrontRegardless() }
    }

    func setFocus(_ focus: DesktopPinFocus) {
        if self.focus != focus { self.focus = focus }
    }

    func setAlwaysOnTop(_ enabled: Bool) {
        guard isAlwaysOnTop != enabled else { return }
        isAlwaysOnTop = enabled
        panel.collectionBehavior = enabled
            ? Self.desktopSpaces.union([.fullScreenAuxiliary, .canJoinAllApplications])
            : Self.desktopSpaces
        if !panel.isEditing || !panel.isKeyWindow { panel.level = restingLevel }
        if panel.isVisible { panel.orderFrontRegardless() }
    }

    func hide() {
        previewTask?.cancel()
        panel.orderOut(nil)
        panel.cancelInteraction()
    }

    func close() {
        previewTask?.cancel()
        panel.close()
        panel.cancelInteraction()
        // Release the hosting view's reference to its observable window.
        panel.contentView = nil
        panel.setFrameAutosaveName("")
    }

    static func removeSavedFrame(for id: UUID) {
        NSWindow.removeFrame(usingName: "DesktopPin-\(id.uuidString)")
    }

    func fitOnScreen() {
        guard let screen = panel.screen ?? WindowPlacement.screenUnderMouse() else { return }
        let bounds = screen.visibleFrame
        panel.contentMinSize = CGSize(width: min(Self.minimumSize.width, bounds.width),
                                      height: min(Self.minimumSize.height, bounds.height))
        panel.contentMaxSize = bounds.size
        let original = panel.frame
        let size = preview.imageLayout?.size(for: original.size, minimum: panel.contentMinSize, maximum: bounds.size)
            ?? CGSize(width: max(panel.contentMinSize.width, original.width),
                      height: max(panel.contentMinSize.height, original.height))
        let proposed = CGRect(x: original.maxX - size.width, y: original.maxY - size.height, width: size.width, height: size.height)
        let fitted = Self.clampedFrame(proposed, in: bounds)
        if fitted != original { panel.setFrame(fitted, display: panel.isVisible) }
    }

    static func clampedFrame(_ frame: CGRect, in bounds: CGRect) -> CGRect {
        let width = min(frame.width, bounds.width)
        let height = min(frame.height, bounds.height)
        return CGRect(x: max(bounds.minX, min(frame.minX, bounds.maxX - width)),
                      y: max(bounds.minY, min(frame.minY, bounds.maxY - height)),
                      width: width, height: height)
    }

    static func initialFrame(in bounds: CGRect, occupied: [CGRect]) -> CGRect {
        let margin: CGFloat = 24
        let gap: CGFloat = 12
        let first = clampedFrame(
            CGRect(origin: CGPoint(x: bounds.maxX - size.width - margin, y: bounds.maxY - size.height - margin), size: size),
            in: bounds
        )
        let occupied = occupied.filter { bounds.intersects($0) }
        for x in stride(from: first.minX, through: bounds.minX, by: -(size.width + gap)) {
            for y in stride(from: first.minY, through: bounds.minY, by: -(size.height + gap)) {
                let candidate = CGRect(origin: CGPoint(x: x, y: y), size: size)
                if !occupied.contains(where: { !$0.insetBy(dx: -gap, dy: -gap).intersection(candidate).isEmpty }) { return candidate }
            }
        }
        let offset = CGFloat(occupied.count % 6) * 20
        return clampedFrame(first.offsetBy(dx: -offset, dy: -offset), in: bounds)
    }

    func beginTextEdit(_ text: String) {
        panel.cancelInteraction()
        originalText = text
        draft = text
        errorMessage = nil
        panel.isEditing = true
        panel.level = WindowPlacement.modalWindowLevel
        panel.makeKeyAndOrderFront(nil)
    }

    func endTextEdit() {
        panel.cancelInteraction()
        originalText = nil
        draft = nil
        errorMessage = nil
        panel.isEditing = false
        if panel.isKeyWindow { panel.orderOut(nil) }
        panel.level = restingLevel
        panel.orderFrontRegardless()
    }

    func windowDidBecomeKey(_ notification: Notification) {
        if panel.isEditing { panel.level = WindowPlacement.modalWindowLevel }
    }

    func windowDidResignKey(_ notification: Notification) {
        panel.level = restingLevel
    }

    func windowWillStartLiveResize(_ notification: Notification) {
        liveImageResize = ImageResize(start: panel.frame.size)
    }

    func windowWillResize(_ sender: NSWindow, to frameSize: NSSize) -> NSSize {
        guard let layout = preview.imageLayout else { return frameSize }
        let start = liveImageResize?.start ?? sender.frame.size
        let axis: DesktopPinImageLayout.Axis
        if let lockedAxis = liveImageResize?.axis {
            axis = lockedAxis
        } else {
            guard frameSize != start else { return sender.frame.size }
            axis = layout.resizeAxis(for: frameSize, from: start)
            // The other dimension can reflect the previous proportional size after the user reverses the drag.
            liveImageResize?.axis = axis
        }
        return layout.size(for: frameSize, minimum: panel.contentMinSize, maximum: panel.contentMaxSize,
                           resize: (start, axis))
    }

    func windowDidEndLiveResize(_ notification: Notification) {
        liveImageResize = nil
        fitOnScreen()
    }

    private func resizeFromHandle(start: CGRect, delta: CGSize) {
        let minimum = panel.contentMinSize
        let maximum = panel.contentMaxSize
        let size = preview.imageLayout?.cornerSize(from: start.size, delta: delta, minimum: minimum, maximum: maximum)
            ?? CGSize(width: min(maximum.width, max(minimum.width, start.width + delta.width)),
                      height: min(maximum.height, max(minimum.height, start.height + delta.height)))
        let frame = CGRect(x: start.minX, y: start.maxY - size.height, width: size.width, height: size.height)
        let bounds = (panel.screen ?? WindowPlacement.screenUnderMouse())?.visibleFrame
        let fitted = bounds.map { Self.clampedFrame(frame, in: $0) } ?? frame
        if fitted != panel.frame { panel.setFrame(fitted, display: panel.isVisible) }
    }
}

struct DesktopPinExcerpt {
    let head: String
    let tail: String

    init(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let limit = trimmed.prefix(192).count / 2
        head = trimmed.prefix(limit).split(whereSeparator: \.isNewline).joined(separator: " ")
        tail = trimmed.suffix(limit).split(whereSeparator: \.isNewline).joined(separator: " ")
    }
}

struct DesktopPinCard: View {
    @ObservedObject var window: DesktopPinWindow
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.locale) private var locale
    @FocusState private var isEditingFocused: Bool
    let sourceTitle: String
    let sourceSymbol: String
    let edit: () -> Void
    let save: () -> Void
    let toggleAlwaysOnTop: () -> Void
    let unpin: () -> Void

    var body: some View {
        let cornerRadius: CGFloat = 22
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let showsBackdrop = !window.focus.isOnDesktop && !reduceTransparency
        let emphasized = window.isEmphasized || window.draft != nil
        let rightToLeft = layoutDirection == .rightToLeft
        VStack(alignment: .leading, spacing: DesktopPinCardLayout.spacing) {
            HStack(spacing: 4) {
                Label(AppLocalization.string(sourceTitle, locale: locale), systemImage: sourceSymbol)
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                    .background { DesktopPinHeaderRegion() }

                HStack(spacing: 4) {
                    if window.draft == nil, window.preview.canEdit {
                        action("编辑", symbol: "pencil", perform: edit)
                    }
                    action(window.isAlwaysOnTop ? "取消置顶" : "始终置顶", symbol: window.isAlwaysOnTop ? "pin.fill" : "pin",
                           isActive: window.isAlwaysOnTop, perform: toggleAlwaysOnTop)
                    if window.draft == nil {
                        action("关闭", symbol: "xmark", perform: unpin)
                    }
                }
            }
            .frame(height: DesktopPinCardLayout.headerHeight)

            if let draft = window.draft {
                textEditor(draft)
                if let error = window.errorMessage {
                    Text(error).font(.caption).foregroundStyle(.orange).lineLimit(2)
                }
                HStack {
                    Spacer()
                    Button(AppLocalization.string("取消", locale: locale), action: window.endTextEdit)
                        .keyboardShortcut(.cancelAction)
                    Button(AppLocalization.string("保存", locale: locale), action: save)
                        .keyboardShortcut(.return, modifiers: .command)
                        .disabled(!window.canSaveDraft)
                }
                .controlSize(.small)
                .padding(rightToLeft ? .leading : .trailing, DesktopPinResizeHandle.clearance)
            } else {
                preview
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                if let error = window.errorMessage {
                    Text(error).font(.caption).foregroundStyle(.orange).lineLimit(2)
                }
            }
        }
        .environment(\.colorScheme, showsBackdrop ? .dark : colorScheme)
        .opacity(emphasized ? 1 : 0.62)
        .padding(DesktopPinCardLayout.inset)
        .background {
            if showsBackdrop {
                Group {
                    if #available(macOS 26.0, *) {
                        LiquidGlassPaneBackground(cornerRadius: cornerRadius)
                    } else {
                        VisualEffectBackground().clipShape(shape)
                    }
                }
                .overlay { shape.fill(.black.opacity(0.30)) }
                .allowsHitTesting(false)
            } else {
                shape.fill(Color(nsColor: .windowBackgroundColor))
            }
        }
        .overlay {
            if !showsBackdrop {
                shape.strokeBorder(.primary.opacity(window.interaction != .idle || emphasized ? 0.28 : 0.12))
                    .allowsHitTesting(false)
            }
        }
        .overlay(alignment: rightToLeft ? .bottomLeading : .bottomTrailing) {
            DesktopPinResizeHandle()
                .environment(\.layoutDirection, .leftToRight)
                .environment(\.colorScheme, showsBackdrop ? .dark : colorScheme)
                .padding(DesktopPinResizeHandle.inset)
        }
        .scaleEffect(reduceMotion ? 1 : window.interaction.scale)
        .animation(reduceMotion ? nil : ZislaMotion.press, value: window.interaction)
        .animation(reduceMotion ? nil : ZislaMotion.hover, value: window.focus)
    }

    @ViewBuilder
    private func textEditor(_ draft: String) -> some View {
        let editor = TextEditor(text: Binding(get: { window.draft ?? draft }, set: { window.draft = $0 }))
            .scrollContentBackground(.hidden)
            .thinScrollChrome()
            .accessibilityLabel(AppLocalization.string("编辑", locale: locale))
            .focused($isEditingFocused)
            .onAppear { isEditingFocused = true }
        if #available(macOS 26.0, *) {
            editor.font(.body).lineHeight(.tight)
        } else {
            editor.font(.callout)
        }
    }

    private func action(_ title: String, symbol: String, isActive: Bool = false, perform: @escaping () -> Void) -> some View {
        let title = AppLocalization.string(title, locale: locale)
        return IconButton(symbol: symbol, help: title, isActive: isActive, size: .compact, action: perform)
            .accessibilityLabel(title)
    }

    @ViewBuilder
    private var preview: some View {
        switch window.preview {
        case .loading:
            ProgressView().controlSize(.small)
        case .unavailable:
            AppLocalizedText("原内容已不可用").foregroundStyle(.secondary)
        case .text(let text, _):
            DesktopPinText(text: text, isEmphasized: window.isEmphasized)
        case .file(let name, let image), .image(let name, let image):
            VStack(alignment: .leading, spacing: DesktopPinCardLayout.fileSpacing) {
                if let name {
                    Text(verbatim: name).font(.callout.weight(.medium)).lineLimit(1).truncationMode(.middle)
                        .frame(height: DesktopPinCardLayout.fileNameHeight)
                }
                Group {
                    if let image {
                        Image(nsImage: image).resizable().scaledToFit()
                            .saturation(window.isEmphasized ? 1 : 0)
                            .drawingGroup()
                            .accessibilityLabel(AppLocalization.string("图片", locale: locale))
                            .accessibilityHidden(name != nil)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        Image(systemName: "photo").font(.title).foregroundStyle(.secondary).accessibilityHidden(true)
                    }
                }
                .overlay {
                    if let resolveFileURL = window.resolveDragFileURL {
                        FileShelfDragSourceView(filePreview: image ?? NSWorkspace.shared.icon(for: .item), resolveFileURL: resolveFileURL)
                    }
                }
            }
        case .note(let note, let text):
            VStack(alignment: .leading, spacing: 6) {
                Text(verbatim: note.title.isEmpty ? AppLocalization.string("无标题", locale: locale) : note.title)
                    .font(.callout.weight(.semibold)).lineLimit(1).truncationMode(.middle)
                if note.isPasswordProtected {
                    Image(systemName: "lock").foregroundStyle(.secondary)
                } else if let text {
                    DesktopPinText(text: text, isEmphasized: window.isEmphasized)
                }
            }
        case .agenda(let item):
            VStack(alignment: .leading, spacing: 6) {
                Text(verbatim: item.title).font(.callout.weight(.semibold)).lineLimit(1).truncationMode(.middle)
                Text(item.startDate, format: Date.FormatStyle(date: .abbreviated, time: item.isAllDay ? .omitted : .shortened))
                    .font(.caption).foregroundStyle(.secondary)
                let details = [item.location, item.notes].compactMap { $0 }.joined(separator: "\n")
                if !details.isEmpty {
                    DesktopPinText(text: details, isEmphasized: window.isEmphasized)
                }
            }
        }
    }
}

private struct DesktopPinResizeHandle: View {
    static let inset: CGFloat = 4
    private static let size: CGFloat = 32
    static let clearance = size + inset - DesktopPinCardLayout.inset
    private static let symbol = "arrow.up.left.and.arrow.down.right"
    @State private var isHovered = false

    var body: some View {
        Image(systemName: Self.symbol)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(.primary.opacity(isHovered ? 1 : 0.65))
            .frame(width: 20, height: 20)
            .background(.primary.opacity(isHovered ? 0.16 : 0), in: Circle())
            .frame(width: Self.size, height: Self.size, alignment: .bottomTrailing)
            .background { ResizeRegion { isHovered = $0 } }
            .accessibilityHidden(true)
    }

    private struct ResizeRegion: NSViewRepresentable {
        let onHover: (Bool) -> Void

        final class RegionView: NSView {
            var onHover: ((Bool) -> Void)?
            private var pointerArea: NSTrackingArea?

            private static let cursor: NSCursor = {
                if #available(macOS 15.0, *) {
                    return .frameResize(position: .bottomRight, directions: .all)
                }
                let configuration = NSImage.SymbolConfiguration(pointSize: 16, weight: .medium)
                guard let image = NSImage(systemSymbolName: DesktopPinResizeHandle.symbol, accessibilityDescription: nil)?
                    .withSymbolConfiguration(configuration)
                else { return .crosshair }
                return NSCursor(image: image, hotSpot: CGPoint(x: image.size.width / 2, y: image.size.height / 2))
            }()

            override func viewDidMoveToWindow() {
                super.viewDidMoveToWindow()
                (window as? DesktopPinPanel)?.resizeRegion = self
            }

            override func resetCursorRects() {
                super.resetCursorRects()
                addCursorRect(visibleRect, cursor: Self.cursor)
            }

            override func updateTrackingAreas() {
                super.updateTrackingAreas()
                if let pointerArea { removeTrackingArea(pointerArea) }
                let area = NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                          owner: self, userInfo: nil)
                addTrackingArea(area)
                pointerArea = area
            }

            override func mouseEntered(with event: NSEvent) {
                onHover?(true)
                // AppKit updates cursor rectangles for the key window. Desktop pins can be hovered without becoming key.
                if window?.isKeyWindow == false { Self.cursor.set() }
            }

            override func mouseExited(with event: NSEvent) {
                onHover?(false)
                if window?.isKeyWindow == false, NSCursor.current == Self.cursor { NSCursor.arrow.set() }
            }

            override func hitTest(_ point: NSPoint) -> NSView? { nil }
        }

        func makeNSView(context: Context) -> RegionView { RegionView() }

        func updateNSView(_ view: RegionView, context: Context) { view.onHover = onHover }
    }
}

private struct DesktopPinText: View {
    let text: String
    let isEmphasized: Bool

    var body: some View {
        ViewThatFits(in: .vertical) {
            if text.utf16.count <= 256 {
                fullText
            }
            if isEmphasized {
                ScrollView(.vertical) {
                    fullText.frame(maxWidth: .infinity, alignment: .leading)
                }
                .scrollBounceBehavior(.basedOnSize)
                .thinScrollChrome()
                .padding(.bottom, DesktopPinResizeHandle.clearance)
            } else {
                let excerpt = DesktopPinExcerpt(text)
                VStack(alignment: .leading, spacing: 4) {
                    Text(verbatim: excerpt.head).lineLimit(2)
                    Text(verbatim: "...").foregroundStyle(.secondary)
                    Text(verbatim: excerpt.tail).lineLimit(1).truncationMode(.head)
                }
            }
        }
        .font(.callout)
    }

    private var fullText: some View {
        Text(verbatim: text).fixedSize(horizontal: false, vertical: true)
    }
}

private struct DesktopPinHeaderRegion: NSViewRepresentable {
    final class RegionView: NSView {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            (window as? DesktopPinPanel)?.headerRegion = self
        }

        override func hitTest(_ point: NSPoint) -> NSView? { nil }
    }

    func makeNSView(context: Context) -> RegionView { RegionView() }

    func updateNSView(_ view: RegionView, context: Context) {}
}
