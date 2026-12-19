import AppKit
import SwiftUI
import ZislaCore
import ZislaKit

struct GlideIslandView: View {
    @ObservedObject var plugin: GlidePlugin
    @ObservedObject var session: GlideSession
    @ObservedObject var voice: VoiceInputController
    @FocusState private var typing: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "cursorarrow.motionlines")
                    .foregroundStyle(.cyan)
                    .font(.system(size: 14, weight: .semibold))
                Text(verbatim: GlidePlugin.name).font(.headline)
                if let choice = plugin.selected {
                    Text(verbatim: choice.title)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 6)
                if session.phase == .working { ProgressView().controlSize(.small) }
                if session.phase == .paused || isReview {
                    Button(AppLocalization.text("继续")) {
                        plugin.onReleaseFocus()
                        session.resume()
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                }
                if session.phase != .idle || plugin.listening {
                    icon("stop.fill", "停止", action: plugin.stop).foregroundStyle(.red)
                } else if !session.message.isEmpty {
                    icon("eraser", "清除", action: plugin.stop)
                }
                icon("xmark", "收起", action: plugin.minimize)
            }
            if plugin.selected == nil {
                AppLocalizedText("请选择支持图片输入的 AI 模型。")
                    .foregroundStyle(.orange)
            } else {
                HStack(spacing: 8) {
                    TextField(AppLocalization.text("输入 AI 提示词"), text: $plugin.draft)
                        .textFieldStyle(.plain)
                        .focused($typing)
                        .onSubmit { plugin.send() }
                    icon(plugin.listening ? "waveform" : "mic", "语音输入", action: plugin.toggleVoice)
                        .keyboardShortcut("d", modifiers: .command)
                        .foregroundStyle(plugin.listening ? Color.cyan : Color.primary)
                    icon("arrow.up.circle.fill", "发送", action: plugin.send)
                        .disabled(plugin.draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(.white.opacity(0.10), in: RoundedRectangle(cornerRadius: 12))
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 4) {
                    if plugin.listening, !voice.transcript.isEmpty {
                        Text(verbatim: voice.transcript).foregroundStyle(.cyan).lineLimit(2)
                    }
                    if let failure = voice.errorDescription {
                        Text(verbatim: failure).foregroundStyle(.orange)
                    }
                    if case .review(let step) = session.phase {
                        Label(AppLocalization.text("请确认下一步操作"), systemImage: "hand.raised.fill")
                            .foregroundStyle(.orange)
                        if case .type(let text) = step.action {
                            Text(verbatim: text).textSelection(.enabled)
                        }
                        if case .key(let key) = step.action {
                            Text(verbatim: key.rawValue).monospaced()
                        }
                    }
                    if !session.message.isEmpty {
                        Text(verbatim: session.message)
                            .textSelection(.enabled)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .font(.system(size: 13))
        .padding(.horizontal, 16)
        .padding(.top, 14)
        .padding(.bottom, 12)
        .environment(\.colorScheme, .dark)
        .onAppear { typing = true }
        .onChange(of: session.phase) { _, phase in
            if case .review = phase { plugin.reveal() }
        }
    }

    private var isReview: Bool {
        if case .review = session.phase { return true }
        return false
    }

    private func icon(_ symbol: String, _ key: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .medium))
                .frame(width: 22, height: 22)
                .contentShape(Rectangle())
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

    func show(_ action: GlideStep.Action?, on screen: NSScreen?) {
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
        let shape = RoundedRectangle(cornerRadius: radius)
        contentView = NSHostingView(rootView: shape.fill(.cyan.opacity(0.12))
            .overlay(shape.strokeBorder(.black.opacity(0.8), lineWidth: 5))
            .overlay(shape.inset(by: 1).strokeBorder(.cyan, lineWidth: 3)))
        setFrame(rect, display: true)
        orderFrontRegardless()
    }
}
