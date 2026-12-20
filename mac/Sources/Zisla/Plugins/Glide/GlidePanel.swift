import AppKit
import SwiftUI
import ZislaCore
import ZislaKit

struct GlideIslandView: View {
    @ObservedObject var plugin: GlidePlugin
    @ObservedObject var session: GlideSession
    @ObservedObject var voice: VoiceInputController
    var topBarHeight: CGFloat = 34
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var typing: Bool

    private var voiceOnly: Bool { plugin.presentationMode == .voiceOnly }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                HStack(spacing: 6) {
                    statusGlyph
                    if !voiceOnly {
                        Text(verbatim: GlidePlugin.name)
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(isPaused ? Color.orange : .primary)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 12)
                HStack(spacing: 4) {
                    if !voiceOnly {
                        icon("scope", "选择目标", action: plugin.startPicking)
                            .foregroundStyle(plugin.selectedTarget == nil ? Color.secondary : Color.white)
                    }
                    if isPaused || isReview {
                        Button(action: plugin.resumeSession) {
                            Image(systemName: "play.fill")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(.white)
                                .frame(width: 24, height: 24)
                                .background(Color.orange.opacity(0.32), in: Circle())
                                .background(Color.black.opacity(0.72), in: Circle())
                                .overlay {
                                    LiquidMetalPerimeterGlow(
                                        shape: Circle(),
                                        preset: .amber,
                                        lineWidth: 1.6,
                                        glowWidth: 3.0,
                                        glowRadius: 2.0,
                                        glowOpacity: 0.48,
                                        innerHighlight: true
                                    )
                                }
                                .contentShape(Circle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(AppLocalization.text("继续"))
                        .help(AppLocalization.text("继续"))
                    }
                    if session.phase != .idle || (plugin.listening && !voiceOnly) {
                        icon("stop.fill", "停止", action: plugin.stop)
                            .foregroundStyle(.red)
                    } else if !session.message.isEmpty {
                        icon("eraser", "清除", action: plugin.stop)
                    }
                    icon("xmark", "收起", action: plugin.minimize)
                }
            }
            .frame(height: max(28, topBarHeight))
            .padding(.horizontal, 12)

            if voiceOnly {
                Group {
                    if showsDetail {
                        detailRow
                    } else {
                        Text(AppLocalization.text("语音输入"))
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity)
                .frame(height: 16)
                .padding(.horizontal, 14)
            } else {
                composer
                if showsDetail {
                    detailRow
                        .padding(.horizontal, 14)
                        .frame(height: 22, alignment: .leading)
                }
            }
        }
        .font(.system(size: 12.5))
        .padding(.bottom, voiceOnly ? 6 : 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .environment(\.colorScheme, .dark)
    }

    private var composer: some View {
        HStack(spacing: 6) {
            if let target = plugin.selectedTarget {
                HStack(spacing: 4) {
                    Image(systemName: "scope")
                        .font(.system(size: 10, weight: .semibold))
                    Text(verbatim: compactTargetTitle(target.chipTitle))
                        .font(.system(size: 11, weight: .medium))
                        .lineLimit(1)
                    Button(action: plugin.clearSelection) {
                        Image(systemName: "xmark")
                            .font(.system(size: 8.5, weight: .bold))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(AppLocalization.text("清除"))
                }
                .foregroundStyle(.white.opacity(0.92))
                .padding(.horizontal, 8)
                .padding(.vertical, 3.5)
                .background(.white.opacity(0.14), in: Capsule())
                .fixedSize(horizontal: true, vertical: false)
            }
            TextField(AppLocalization.text("输入 AI 提示词"), text: $plugin.draft)
                .textFieldStyle(.plain)
                .focused($typing)
                .onAppear { typing = true }
                .onSubmit {
                    if trimmedDraft.isEmpty && (isReview || isPaused) {
                        plugin.resumeSession()
                    } else {
                        plugin.send()
                    }
                }
            Button(action: plugin.toggleVoice) {
                Image(systemName: plugin.listening ? "waveform" : "mic")
                    .font(.system(size: 12.5, weight: .semibold))
                    .symbolEffect(
                        .variableColor.iterative,
                        options: .repeating,
                        isActive: plugin.listening && !reduceMotion
                    )
                    .frame(width: 24, height: 24)
                    .foregroundStyle(plugin.listening ? .black : .white.opacity(0.9))
                    .background(plugin.listening ? Color.white : Color.white.opacity(0.12), in: Circle())
            }
            .buttonStyle(.plain)
            .keyboardShortcut("d", modifiers: .command)
            .accessibilityLabel(AppLocalization.text("语音输入"))
            .help(AppLocalization.text("语音输入"))
            if !trimmedDraft.isEmpty {
                IslandSendButton(send: plugin.send)
            }
        }
        .padding(.leading, plugin.selectedTarget == nil ? 10 : 5)
        .padding(.trailing, 7)
        .padding(.vertical, 6)
        .background(.white.opacity(0.10), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
        .overlay {
            if isPaused {
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .strokeBorder(.orange.opacity(0.65), lineWidth: 1)
            } else if session.phase == .working {
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .strokeBorder(.white.opacity(0.28), lineWidth: 1)
            }
        }
        .padding(.horizontal, 12)
    }

    @ViewBuilder
    private var statusGlyph: some View {
        switch session.phase {
        case .working:
            ThinkingOrbView(state: .working, size: 16, theme: .dark)
        case .paused:
            Image(systemName: "pause.circle.fill")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.orange)
                .accessibilityLabel(AppLocalization.text("已暂停"))
        case .review:
            Image(systemName: "hand.raised.fill")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.orange)
                .accessibilityLabel(AppLocalization.text("请确认下一步操作"))
        case .idle:
            if plugin.listening {
                Image(systemName: "waveform")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.92))
                    .symbolEffect(.variableColor.iterative, options: .repeating, isActive: !reduceMotion)
                    .accessibilityLabel(AppLocalization.text("语音输入"))
            } else {
                Image(systemName: "cursorarrow.motionlines")
                    .foregroundStyle(.white.opacity(0.9))
                    .font(.system(size: 13, weight: .semibold))
            }
        }
    }

    @ViewBuilder
    private var detailRow: some View {
        HStack(spacing: 6) {
            if plugin.listening, !trimmedTranscript.isEmpty {
                Text(verbatim: trimmedTranscript)
                    .foregroundStyle(.white.opacity(0.82))
                    .lineLimit(1)
                    .truncationMode(.head)
            } else if let failure = voice.errorDescription {
                Text(verbatim: failure)
                    .foregroundStyle(.orange)
                    .lineLimit(1)
                    .truncationMode(.tail)
            } else if case .review(let step) = session.phase {
                Image(systemName: "hand.raised.fill")
                    .font(.system(size: 11))
                    .foregroundStyle(.orange)
                if case .local = step.action {
                    Text(verbatim: step.message).lineLimit(1).truncationMode(.middle).help(step.message)
                } else if case .type(let text) = step.action {
                    Text(verbatim: text).lineLimit(1).truncationMode(.tail).textSelection(.enabled).help(text)
                } else if case .fill(_, let text) = step.action {
                    Text(verbatim: text).lineLimit(1).truncationMode(.tail).textSelection(.enabled).help(text)
                } else if case .key(let key) = step.action {
                    Text(verbatim: key.rawValue).monospaced().lineLimit(1)
                } else {
                    Text(AppLocalization.text("请确认下一步操作")).foregroundStyle(.orange).lineLimit(1)
                }
            } else if !session.message.isEmpty, !isPaused {
                Text(verbatim: session.message)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .textSelection(.enabled)
            }
        }
        .font(.system(size: 11))
    }

    private func compactTargetTitle(_ title: String) -> String {
        title.count > 16 ? String(title.prefix(15)) + "…" : title
    }

    private var trimmedDraft: String {
        plugin.draft.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var trimmedTranscript: String {
        voice.transcript.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var showsDetail: Bool {
        if plugin.listening, !trimmedTranscript.isEmpty { return true }
        if voice.errorDescription != nil { return true }
        if isReview { return true }
        return !session.message.isEmpty && !isPaused
    }

    private var isPaused: Bool {
        session.phase == .paused
    }

    private var isReview: Bool {
        if case .review = session.phase { return true }
        return false
    }

    private func icon(_ symbol: String, _ key: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .semibold))
                .frame(width: 24, height: 24)
                .contentShape(Circle())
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
        contentView = NSHostingView(rootView: shape.fill(.white.opacity(0.10))
            .overlay(shape.strokeBorder(.black.opacity(0.75), lineWidth: 5))
            .overlay(shape.inset(by: 1).strokeBorder(.white.opacity(0.95), lineWidth: 2.5)))
        setFrame(rect, display: true)
        orderFrontRegardless()
    }
}

struct IslandSendButton: View {
    let send: () -> Void
    @Environment(\.isEnabled) private var enabled

    var body: some View {
        Button(action: send) {
            Image(systemName: "arrow.up")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 26, height: 26)
                .background(.linearGradient(
                    colors: [Color(white: 0.22), Color(white: 0.06)],
                    startPoint: .top, endPoint: .bottom
                ), in: Circle())
                .overlay {
                    LiquidMetalPerimeterGlow(
                        shape: Circle(),
                        preset: .silver,
                        lineWidth: 1.6,
                        glowWidth: 3.0,
                        glowRadius: 2.0,
                        glowOpacity: 0.48,
                        innerHighlight: true,
                        isAnimated: enabled
                    )
                }
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(AppLocalization.text("发送"))
        .help(AppLocalization.text("发送"))
    }
}
