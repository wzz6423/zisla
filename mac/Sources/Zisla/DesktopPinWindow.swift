import AppKit
import CoreGraphics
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
    private final class Panel: NSPanel {
        var isEditing = false
        override var canBecomeKey: Bool { isEditing }
        override var canBecomeMain: Bool { false }
    }

    private static let desktopLevel = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)
    static let size = CGSize(width: 296, height: 188)

    @Published var preview: DesktopPinPreview = .loading
    @Published var draft: String?
    @Published var errorMessage: String?
    private(set) var originalText: String?
    var previewTask: Task<Void, Never>?

    private let panel: Panel
    private let frameName: String
    var isVisible: Bool { panel.isVisible }

    init(
        id: UUID,
        sourceTitle: String,
        sourceSymbol: String,
        languageStore: AppLanguageStore,
        initialFrame: CGRect,
        edit: @escaping () -> Void,
        save: @escaping () -> Void,
        unpin: @escaping () -> Void
    ) {
        frameName = "DesktopPin-\(id.uuidString)"
        panel = Panel(contentRect: initialFrame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        super.init()
        panel.isReleasedWhenClosed = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hidesOnDeactivate = false
        panel.level = Self.desktopLevel
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        panel.delegate = self
        panel.setFrameUsingName(frameName)
        panel.setContentSize(Self.size)
        panel.setFrameAutosaveName(frameName)
        fitOnScreen()

        let view = DesktopPinCard(window: self, sourceTitle: sourceTitle, sourceSymbol: sourceSymbol,
                                  edit: edit, save: save, unpin: unpin)
        let hosting = NSHostingView(rootView: AppLanguageEnvironment(languageStore: languageStore, content: view))
        hosting.sizingOptions = []
        panel.contentView = hosting
    }

    func show() {
        if !panel.isVisible { panel.orderFrontRegardless() }
    }

    func hide() {
        previewTask?.cancel()
        panel.orderOut(nil)
    }

    func close() {
        previewTask?.cancel()
        panel.close()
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

    func beginTextEdit(_ text: String) {
        originalText = text
        draft = text
        errorMessage = nil
        panel.isEditing = true
        panel.level = WindowPlacement.modalWindowLevel
        panel.makeKeyAndOrderFront(nil)
    }

    func endTextEdit() {
        originalText = nil
        draft = nil
        errorMessage = nil
        panel.isEditing = false
        if panel.isKeyWindow { panel.orderOut(nil) }
        panel.level = Self.desktopLevel
        panel.orderFrontRegardless()
    }

    func windowDidBecomeKey(_ notification: Notification) {
        if panel.isEditing { panel.level = WindowPlacement.modalWindowLevel }
    }

    func windowDidResignKey(_ notification: Notification) {
        panel.level = Self.desktopLevel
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

private struct DesktopPinCard: View {
    @ObservedObject var window: DesktopPinWindow
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.locale) private var locale
    @FocusState private var isEditingFocused: Bool
    let sourceTitle: String
    let sourceSymbol: String
    let edit: () -> Void
    let save: () -> Void
    let unpin: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 4) {
                Label(AppLocalization.string(sourceTitle, locale: locale), systemImage: sourceSymbol)
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                    .overlay { DesktopPinDragArea() }

                if window.draft == nil {
                    if window.preview.canEdit {
                        action("编辑", symbol: "pencil", perform: edit)
                    }
                    action("取消固定", symbol: "pin.slash", perform: unpin)
                }
            }
            .frame(height: 24)

            if let draft = window.draft {
                TextEditor(text: Binding(get: { window.draft ?? draft }, set: { window.draft = $0 }))
                    .font(.body)
                    .scrollContentBackground(.hidden)
                    .background(.quaternary, in: RoundedRectangle(cornerRadius: 6))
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
        .padding(12)
        .background {
            let shape = RoundedRectangle(cornerRadius: 14)
            if reduceTransparency {
                shape.fill(Color(nsColor: .windowBackgroundColor))
            } else {
                shape.fill(.regularMaterial)
            }
        }
        .overlay { RoundedRectangle(cornerRadius: 14).strokeBorder(.primary.opacity(0.12)) }
    }

    private func action(_ title: String, symbol: String, perform: @escaping () -> Void) -> some View {
        let title = AppLocalization.string(title, locale: locale)
        return IconButton(symbol: symbol, help: title, size: .compact, action: perform)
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
            DesktopPinText(text: text)
        case .file(let name, let image):
            VStack(alignment: .leading, spacing: 6) {
                if let name {
                    Text(verbatim: name).font(.callout.weight(.medium)).lineLimit(1).truncationMode(.middle)
                }
                if let image {
                    Image(nsImage: image).resizable().scaledToFit()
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
                    DesktopPinText(text: text)
                }
            }
        case .agenda(let item):
            VStack(alignment: .leading, spacing: 6) {
                Text(verbatim: item.title).font(.callout.weight(.semibold)).lineLimit(1).truncationMode(.middle)
                Text(item.startDate, format: Date.FormatStyle(date: .abbreviated, time: item.isAllDay ? .omitted : .shortened))
                    .font(.caption).foregroundStyle(.secondary)
                let details = [item.location, item.notes].compactMap { $0 }.joined(separator: "\n")
                if !details.isEmpty {
                    DesktopPinText(text: details)
                }
            }
        }
    }
}

private struct DesktopPinText: View {
    let text: String

    var body: some View {
        let excerpt = DesktopPinExcerpt(text)
        ViewThatFits(in: .vertical) {
            if text.utf16.count <= 256 {
                Text(verbatim: text).fixedSize(horizontal: false, vertical: true)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: excerpt.head).lineLimit(2)
                Text(verbatim: "...").foregroundStyle(.secondary)
                Text(verbatim: excerpt.tail).lineLimit(1).truncationMode(.head)
            }
        }
        .font(.callout)
    }
}

private struct DesktopPinDragArea: NSViewRepresentable {
    final class DragView: NSView {
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

        override func mouseDown(with event: NSEvent) {
            window?.performDrag(with: event)
        }
    }

    func makeNSView(context: Context) -> DragView { DragView() }
    func updateNSView(_ view: DragView, context: Context) {}
}
