import AppKit
import SwiftUI
import ZislaCore
import ZislaKit

enum DesktopPinPreview {
    case loading
    case unavailable
    case text(String, editable: Bool)
    case file(String?, image: NSImage?)
    case note(NotesAppBridge.NoteSummary, text: String?)
    case agenda(CalendarEventSnapshot)

    var canEdit: Bool {
        switch self {
        case .text(_, let editable): editable
        case .note: true
        case .agenda(let item): item.allowsContentModifications && !item.isProjectedOccurrence
        case .loading, .unavailable, .file: false
        }
    }
}

@MainActor
final class DesktopPinWindow: NSObject, ObservableObject, NSWindowDelegate {
    static let size = CGSize(width: 296, height: 188)
    private static let desktopSpaces: NSWindow.CollectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]

    @Published var preview: DesktopPinPreview = .loading
    @Published var draft: String?
    @Published var errorMessage: String?
    @Published private(set) var focus: DesktopPinFocus = .application
    @Published private(set) var isAlwaysOnTop = false
    @Published private(set) var interaction: DesktopPinPanel.Interaction = .idle
    private(set) var originalText: String?
    var previewTask: Task<Void, Never>?

    let panel: DesktopPinPanel
    private let id: UUID
    private let frameName: String
    var isVisible: Bool { panel.isVisible }
    var frame: CGRect { panel.frame }
    var isEmphasized: Bool { focus.emphasizes(id) }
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
        unpin: @escaping () -> Void
    ) {
        self.id = id
        frameName = "DesktopPin-\(id.uuidString)"
        panel = DesktopPinPanel(contentRect: initialFrame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        super.init()
        panel.isReleasedWhenClosed = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hidesOnDeactivate = false
        panel.level = DesktopPinPanel.desktopLevel
        panel.collectionBehavior = Self.desktopSpaces
        panel.delegate = self
        panel.setFrameUsingName(frameName)
        panel.setContentSize(Self.size)
        panel.setFrameAutosaveName(frameName)
        fitOnScreen()
        panel.onFocus = focus
        panel.onInteractionChanged = { [weak self] interaction in
            guard let self else { return }
            let dropped = self.interaction == .dragging && interaction == .idle
            self.interaction = interaction
            if dropped, self.panel.isVisible { self.fitOnScreen() }
        }

        let view = DesktopPinCard(window: self, sourceTitle: sourceTitle, sourceSymbol: sourceSymbol,
                                  edit: edit, save: save, toggleAlwaysOnTop: toggleAlwaysOnTop, unpin: unpin)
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
        let frame = Self.clampedFrame(panel.frame, in: screen.visibleFrame)
        if frame != panel.frame { panel.setFrameOrigin(frame.origin) }
    }

    static func clampedFrame(_ frame: CGRect, in bounds: CGRect) -> CGRect {
        CGRect(x: max(bounds.minX, min(frame.minX, bounds.maxX - frame.width)),
               y: max(bounds.minY, min(frame.minY, bounds.maxY - frame.height)),
               width: frame.width, height: frame.height)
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
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 4) {
                Label(AppLocalization.string(sourceTitle, locale: locale), systemImage: sourceSymbol)
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                    .background { DesktopPinHitRegion(.header) }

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
                .background { DesktopPinHitRegion(.actions) }
            }
            .frame(height: 24)

            if let draft = window.draft {
                TextEditor(text: Binding(get: { window.draft ?? draft }, set: { window.draft = $0 }))
                    .font(.body)
                    .scrollContentBackground(.hidden)
                    .accessibilityLabel(AppLocalization.string("编辑", locale: locale))
                    .focused($isEditingFocused)
                    .onAppear { isEditingFocused = true }
                if let error = window.errorMessage {
                    Text(error).font(.caption).foregroundStyle(.orange).lineLimit(2)
                }
                HStack {
                    Spacer()
                    Button(AppLocalization.string("取消", locale: locale), action: window.endTextEdit)
                        .keyboardShortcut(.cancelAction)
                    Button(AppLocalization.string("保存", locale: locale), action: save)
                        .keyboardShortcut(.return, modifiers: .command)
                        .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                .controlSize(.small)
            } else {
                preview
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                if let error = window.errorMessage {
                    Text(error).font(.caption).foregroundStyle(.orange).lineLimit(2)
                }
            }
        }
        .environment(\.colorScheme, showsBackdrop ? .dark : colorScheme)
        .opacity(emphasized ? 1 : 0.62)
        .padding(12)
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
        .scaleEffect(reduceMotion ? 1 : window.interaction.scale)
        .animation(reduceMotion ? nil : ZislaMotion.press, value: window.interaction)
        .animation(reduceMotion ? nil : ZislaMotion.hover, value: window.focus)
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
        case .file(let name, let image):
            VStack(alignment: .leading, spacing: 6) {
                if let name {
                    Text(verbatim: name).font(.callout.weight(.medium)).lineLimit(1).truncationMode(.middle)
                }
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

private struct DesktopPinHitRegion: NSViewRepresentable {
    enum Kind { case header, actions }

    let kind: Kind

    init(_ kind: Kind) { self.kind = kind }

    final class RegionView: NSView {
        var kind: Kind = .header

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard let panel = window as? DesktopPinPanel else { return }
            switch kind {
            case .header: panel.headerRegion = self
            case .actions: panel.actionRegion = self
            }
        }

        override func hitTest(_ point: NSPoint) -> NSView? { nil }
    }

    func makeNSView(context: Context) -> RegionView {
        let view = RegionView()
        view.kind = kind
        return view
    }

    func updateNSView(_ view: RegionView, context: Context) {}
}
