import AppKit
import SwiftUI
import ZislaCore
import ZislaKit

@MainActor
final class GlidePanel: NSPanel {
    override var canBecomeKey: Bool { true }

    init() {
        super.init(contentRect: CGRect(x: 0, y: 0, width: 464, height: 120),
                   styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isReleasedWhenClosed = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        hidesOnDeactivate = false
        level = WindowPlacement.modalWindowLevel
        collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary, .ignoresCycle]
        title = GlidePlugin.name
        setAccessibilityLabel(title)
    }

    func present(_ plugin: GlidePlugin, on screen: NSScreen, language: AppLanguageStore) {
        let view = GlideBar(plugin: plugin, session: plugin.session, voice: plugin.voice, panel: self)
        let hosting = NSHostingView(rootView: AppLanguageEnvironment(languageStore: language, content: view))
        hosting.sizingOptions = []
        contentView = hosting
        let area = screen.visibleFrame
        setFrameTopLeftPoint(CGPoint(x: area.midX - frame.width / 2, y: area.maxY - 8))
        makeKeyAndOrderFront(nil)
    }

    func align(to x: CGFloat) {
        guard let area = screen?.visibleFrame else { return }
        let left = area.minX + 8
        let center = area.midX - frame.width / 2
        let right = area.maxX - frame.width - 8
        let origin = [left, center, right].min(by: { abs($0 - x) < abs($1 - x) }) ?? center
        setFrameTopLeftPoint(CGPoint(x: origin, y: area.maxY - 8))
    }

    func releaseFocus() {
        // Ordering out returns the key window to the app under a non-activating panel.
        if isKeyWindow {
            orderOut(nil)
            orderFront(nil)
        }
    }
}

private struct GlideBar: View {
    @ObservedObject var plugin: GlidePlugin
    @ObservedObject var session: GlideSession
    @ObservedObject var voice: VoiceInputController
    let panel: GlidePanel
    @FocusState private var typing: Bool
    @State private var dragOrigin: CGFloat?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "cursorarrow.motionlines")
                    .foregroundStyle(.cyan)
                    .font(.system(size: 15, weight: .semibold))
                    .padding(4)
                    .contentShape(Rectangle())
                    .gesture(DragGesture(coordinateSpace: .global).onChanged { value in
                        if dragOrigin == nil { dragOrigin = panel.frame.minX }
                        panel.align(to: (dragOrigin ?? 0) + value.translation.width)
                    }.onEnded { _ in dragOrigin = nil })
                Text(verbatim: GlidePlugin.name).font(.headline)
                if let choice = plugin.selected {
                    Text(verbatim: choice.title).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer()
                if session.phase == .working { ProgressView().controlSize(.small) }
                if session.phase == .paused || isReview {
                    Button(AppLocalization.text("继续")) {
                        panel.releaseFocus()
                        session.resume()
                    }
                    .buttonStyle(.borderedProminent)
                }
                if session.phase != .idle || plugin.listening {
                    icon("stop.fill", "停止", action: plugin.stop).foregroundStyle(.red)
                } else if !session.message.isEmpty {
                    icon("eraser", "清除", action: plugin.stop)
                }
                icon("xmark", "收起", action: plugin.minimize)
            }
            if plugin.selected == nil {
                AppLocalizedText("请选择支持图片输入的 AI 模型。").foregroundStyle(.orange)
            } else {
                HStack(spacing: 8) {
                    TextField(AppLocalization.text("输入 AI 提示词"), text: $plugin.draft)
                        .textFieldStyle(.plain).focused($typing)
                        .onSubmit { plugin.send() }
                    icon(plugin.listening ? "waveform" : "mic", "语音输入", action: plugin.toggleVoice)
                        .keyboardShortcut("d", modifiers: .command)
                        .foregroundStyle(plugin.listening ? Color.cyan : Color.primary)
                    icon("arrow.up.circle.fill", "发送", action: plugin.send)
                        .disabled(plugin.draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                .padding(.horizontal, 10).padding(.vertical, 8)
                .background(.white.opacity(0.10), in: RoundedRectangle(cornerRadius: 12))
            }
            if plugin.listening, !voice.transcript.isEmpty {
                Text(verbatim: voice.transcript).foregroundStyle(.cyan).lineLimit(2)
            }
            if let failure = voice.errorDescription { Text(verbatim: failure).foregroundStyle(.orange) }
            if case .review(let step) = session.phase {
                Label(AppLocalization.text("请确认下一步操作"), systemImage: "hand.raised.fill").foregroundStyle(.orange)
                if case .type(let text) = step.action { Text(verbatim: text).textSelection(.enabled) }
                if case .key(let key) = step.action { Text(verbatim: key.rawValue).monospaced() }
            }
            if !session.message.isEmpty {
                Text(verbatim: session.message).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
            }
        }
        .font(.system(size: 13))
        .padding(14).frame(width: 464)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(.white.opacity(0.14)))
        .environment(\.colorScheme, .dark)
        .fixedSize()
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in
            var frame = panel.frame
            frame.origin.y = frame.maxY - height
            frame.size.height = height
            panel.setFrame(frame, display: true)
        }
        .onAppear { typing = true }
        .onChange(of: session.phase) { _, phase in
            if case .review = phase { panel.orderFront(nil) }
        }
    }

    private var isReview: Bool {
        if case .review = session.phase { return true }
        return false
    }

    private func icon(_ symbol: String, _ key: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 14, weight: .medium))
                .frame(width: 22, height: 22).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(AppLocalization.text(key))
        .help(AppLocalization.text(key))
    }
}

@MainActor
final class GlideMarker: NSPanel {
    init() {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isReleasedWhenClosed = false
        backgroundColor = .clear
        isOpaque = false
        ignoresMouseEvents = true
        hidesOnDeactivate = false
        level = .statusBar
        collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary, .ignoresCycle]
    }

    func show(_ action: GlideStep.Action?, on screen: NSScreen?, avoiding bar: GlidePanel) {
        guard let screen, let action, let point = action.start else { orderOut(nil); return }
        func position(_ p: CGPoint) -> CGPoint {
            let relative = GlideStep.location(p, in: CGRect(origin: .zero, size: screen.frame.size))
            return CGPoint(x: screen.frame.minX + relative.x, y: screen.frame.maxY - relative.y)
        }
        let p = position(point)
        let rect: CGRect
        let radius: CGFloat
        switch action {
        case .draw(_, let end), .drag(_, let end):
            let q = position(end)
            rect = CGRect(x: p.x, y: p.y, width: q.x - p.x, height: q.y - p.y).standardized.insetBy(dx: -5, dy: -5)
            radius = 6
        default:
            rect = CGRect(x: p.x - 15, y: p.y - 15, width: 30, height: 30)
            radius = 15
        }
        if bar.frame.intersects(rect) {
            bar.align(to: p.x > screen.frame.midX ? screen.frame.minX : screen.frame.maxX)
        }
        let shape = RoundedRectangle(cornerRadius: radius)
        contentView = NSHostingView(rootView: shape.fill(.cyan.opacity(0.12))
            .overlay(shape.strokeBorder(.black.opacity(0.8), lineWidth: 5))
            .overlay(shape.inset(by: 1).strokeBorder(.cyan, lineWidth: 3)))
        setFrame(rect, display: true)
        orderFrontRegardless()
    }
}
