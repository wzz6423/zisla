import AppKit
import OSLog
import ScreenCaptureKit
import SwiftUI
import ZislaCore
import ZislaKit

enum GlidePrimaryAction: Equatable {
    case send
    case sendDisabled
    case resume
    case stop
    case clear
    case hidden

    static func resolve(
        hasDraft: Bool,
        phase: GlideSession.Phase,
        hasMessage: Bool,
        isListening: Bool = false
    ) -> Self {
        if hasDraft { return .send }
        switch phase {
        case .paused, .review:
            return .resume
        case .working:
            return .stop
        case .idle:
            if isListening { return .hidden }
            return hasMessage ? .clear : .sendDisabled
        }
    }
}

struct GlideIslandView: View {
    @ObservedObject var plugin: GlidePlugin
    @ObservedObject var session: GlideSession
    @ObservedObject var voice: VoiceInputController
    var topBarHeight: CGFloat = GlideSidePanelLayout.singleRowSize.height
    var focusRequestID: UInt64 = 0
    var usesDarkForeground: Bool = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let primaryInk: Color = usesDarkForeground ? Color.black.opacity(0.92) : Color.white.opacity(0.96)
        let secondaryInk: Color = usesDarkForeground ? Color.black.opacity(0.74) : Color.white.opacity(0.80)
        let subtleFill: Color = usesDarkForeground ? Color.black.opacity(0.07) : Color.white.opacity(0.11)
        let subtleBorder: Color = usesDarkForeground ? Color.black.opacity(0.22) : Color.white.opacity(0.24)
        let scopeTint: Color = usesDarkForeground
            ? Color(red: 0.04, green: 0.50, blue: 0.34)
            : Color(red: 0.38, green: 0.96, blue: 0.78)
        VStack(spacing: 0) {
            HStack(spacing: GlideSidePanelLayout.rowSpacing) {
                inlineStatusGlyph
                GlideScrollableTextField(
                    text: $plugin.draft,
                    placeholder: inputPlaceholder,
                    focusRequestID: focusRequestID,
                    usesDarkForeground: usesDarkForeground,
                    onSubmit: {
                        if trimmedDraft.isEmpty && (isReview || isPaused) {
                            plugin.resumeSession()
                        } else if !trimmedDraft.isEmpty {
                            plugin.send()
                        }
                    },
                    onTab: { plugin.acceptPrediction() },
                    onCancel: { plugin.close() }
                )
                .frame(minWidth: GlideSidePanelLayout.textFieldMinWidth, maxWidth: .infinity)
                .frame(height: 24)
                .help(statusHelp)
                if showsPredictionBadge {
                    Button(action: { _ = plugin.acceptPrediction() }) {
                        Text(verbatim: "Tab")
                            .font(.system(size: 9.5, weight: .medium, design: .rounded))
                            .foregroundStyle(secondaryInk)
                            .padding(.horizontal, 4.5)
                            .padding(.vertical, 2)
                            .background(subtleFill, in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                            .overlay {
                                RoundedRectangle(cornerRadius: 4, style: .continuous)
                                    .strokeBorder(subtleBorder, lineWidth: 0.6)
                            }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(AppLocalization.text("按 Tab 使用预测"))
                    .help(plugin.predictedAction)
                    .fixedSize()
                }

                HStack(spacing: GlideSidePanelLayout.actionGroupSpacing) {
                    GlideTargetButton(
                        active: plugin.selectedTarget != nil,
                        usesDarkForeground: usesDarkForeground,
                        action: plugin.startPicking
                    )
                    HStack(spacing: GlideSidePanelLayout.circularActionSpacing) {
                        GlideGlowVoiceButton(
                            listening: plugin.listening,
                            reduceMotion: reduceMotion,
                            usesDarkForeground: usesDarkForeground,
                            action: plugin.toggleVoice
                        )
                        primaryActionButton
                    }
                    GlideDismissButton(
                        usesDarkForeground: usesDarkForeground,
                        action: plugin.close
                    )
                }
            }
            .padding(
                .leading,
                !showsInlineStatus
                    ? GlideSidePanelLayout.defaultLeadingPadding
                    : GlideSidePanelLayout.compactLeadingPadding
            )
            .padding(.trailing, GlideSidePanelLayout.trailingPadding)
            .frame(height: GlideSidePanelLayout.singleRowSize.height)

            if let target = plugin.selectedTarget {
                Rectangle()
                    .fill(usesDarkForeground ? Color.black.opacity(0.10) : Color.white.opacity(0.14))
                    .frame(height: 0.5)
                    .padding(.horizontal, 12)
                HStack(spacing: 6) {
                    Image(systemName: "scope")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(scopeTint)
                    Text(verbatim: target.chipTitle)
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(primaryInk)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Button(action: plugin.clearSelection) {
                        Image(systemName: "xmark")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(secondaryInk)
                    }
                    .buttonStyle(PressableStyle(hoverScale: 1.12, pressedScale: 0.88))
                    .accessibilityLabel(AppLocalization.text("清除"))
                }
                .shadow(
                    color: GlideSidePanelLayout.legibilityHaloColor(usesDarkForeground: usesDarkForeground),
                    radius: 2,
                    x: 0,
                    y: 0
                )
                .padding(.horizontal, 12)
                .frame(height: GlideSidePanelLayout.selectedTargetRowHeight - 0.5)
                .help(target.chipTitle)
            }
        }
        .frame(height: max(36, topBarHeight))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(reduceMotion ? nil : GlideSidePanelLayout.inkTransition, value: usesDarkForeground)
        .environment(\.colorScheme, usesDarkForeground ? .light : .dark)
    }

    @ViewBuilder
    private var primaryActionButton: some View {
        switch GlidePrimaryAction.resolve(
            hasDraft: !trimmedDraft.isEmpty,
            phase: session.phase,
            hasMessage: !session.message.isEmpty,
            isListening: plugin.listening
        ) {
        case .send:
            IslandSendButton(usesDarkForeground: usesDarkForeground, send: plugin.send)
        case .sendDisabled:
            IslandSendButton(usesDarkForeground: usesDarkForeground, send: plugin.send)
                .disabled(true)
                .opacity(usesDarkForeground ? 0.70 : 0.58)
        case .resume:
            Button(action: plugin.resumeSession) {
                Image(systemName: "play.fill")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(usesDarkForeground ? Color.black.opacity(0.90) : .white)
                    .frame(width: 24, height: 24)
                    .background(Color.orange.opacity(usesDarkForeground ? 0.18 : 0.24), in: Circle())
                    .overlay {
                        LiquidMetalPerimeterGlow(
                            shape: Circle(),
                            preset: .amber,
                            lineWidth: 1.25,
                            glowWidth: 2.2,
                            glowRadius: 1.8,
                            glowOpacity: 0.30,
                            ringOpacity: 0.72,
                            innerHighlight: false
                        )
                    }
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(AppLocalization.text("继续"))
            .help(AppLocalization.text("继续"))
        case .stop:
            Button(action: plugin.stop) {
                Image(systemName: "stop.fill")
                    .font(.system(size: 9.5, weight: .bold))
                    .foregroundStyle(
                        usesDarkForeground
                            ? Color(red: 0.82, green: 0.14, blue: 0.20)
                            : Color(red: 1.0, green: 0.48, blue: 0.50)
                    )
                    .frame(width: 24, height: 24)
                    .background(Color.red.opacity(usesDarkForeground ? 0.14 : 0.20), in: Circle())
                    .overlay {
                        LiquidMetalPerimeterGlow(
                            shape: Circle(),
                            preset: .crimson,
                            lineWidth: 1.25,
                            glowWidth: 2.2,
                            glowRadius: 1.8,
                            glowOpacity: 0.28,
                            ringOpacity: 0.72,
                            innerHighlight: false
                        )
                    }
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(AppLocalization.text("停止"))
            .help(AppLocalization.text("停止"))
        case .clear:
            GlideGlowClearButton(usesDarkForeground: usesDarkForeground, action: plugin.stop)
        case .hidden:
            EmptyView()
        }
    }

    @ViewBuilder
    private var inlineStatusGlyph: some View {
        switch session.phase {
        case .working:
            ThinkingOrbView(state: .working, size: 14, theme: usesDarkForeground ? .light : .dark)
        case .paused:
            Image(systemName: "pause.circle.fill")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.orange)
                .accessibilityLabel(AppLocalization.text("已暂停"))
        case .review:
            Image(systemName: "hand.raised.fill")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.orange)
                .accessibilityLabel(AppLocalization.text("请确认下一步操作"))
        case .idle:
            EmptyView()
        }
    }

    private var showsInlineStatus: Bool {
        session.phase != .idle
    }

    private var showsPredictionBadge: Bool {
        !plugin.predictedAction.isEmpty
            && plugin.selectedTarget == nil
            && session.phase == .idle
            && !plugin.listening
            && voice.errorDescription == nil
    }

    private var inputPlaceholder: String {
        if plugin.listening, !trimmedTranscript.isEmpty {
            return trimmedTranscript
        }
        if let failure = voice.errorDescription, !failure.isEmpty {
            return failure
        }
        if case .review(let step) = session.phase {
            return reviewText(for: step)
        }
        if isPaused {
            return AppLocalization.text("已暂停")
        }
        if !session.message.isEmpty {
            return session.message
        }
        if !plugin.predictedAction.isEmpty {
            return plugin.predictedAction
        }
        return AppLocalization.text("输入 AI 提示词")
    }

    private var statusHelp: String {
        if case .review(let step) = session.phase {
            return reviewText(for: step)
        }
        if let failure = voice.errorDescription, !failure.isEmpty {
            return failure
        }
        if !trimmedTranscript.isEmpty, plugin.listening {
            return trimmedTranscript
        }
        return session.message
    }

    private func reviewText(for step: GlideStep) -> String {
        switch step.action {
        case .type(let text): text
        case .fill(_, let text): text
        case .key(let key): key.rawValue
        default: AppLocalization.text("请确认下一步操作")
        }
    }

    private var trimmedDraft: String {
        plugin.draft.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var trimmedTranscript: String {
        voice.transcript.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var isPaused: Bool {
        session.phase == .paused
    }

    private var isReview: Bool {
        if case .review = session.phase { return true }
        return false
    }
}

struct GlideButtonGlowStyle: Equatable, Sendable {
    let rimPreset: LiquidMetalRimPreset?
    let isAnimated: Bool

    var usesLiquidMetalRim: Bool { rimPreset != nil }

    static func send(enabled: Bool) -> Self {
        Self(rimPreset: .silver, isAnimated: enabled)
    }

    static let resume = Self(rimPreset: .amber, isAnimated: true)
    static let stop = Self(rimPreset: .crimson, isAnimated: true)
    static let clear = Self(rimPreset: .cyan, isAnimated: true)

    static func target(active: Bool) -> Self {
        Self(rimPreset: active ? .emerald : nil, isAnimated: active)
    }

    static func voice(listening: Bool) -> Self {
        Self(rimPreset: listening ? .cyan : nil, isAnimated: listening)
    }

    static let dismiss = Self(rimPreset: nil, isAnimated: false)
    static let prediction = Self(rimPreset: nil, isAnimated: false)
}

private struct GlideTargetButton: View {
    let active: Bool
    var usesDarkForeground: Bool = false
    let action: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovered = false

    var body: some View {
        let idleInk = usesDarkForeground
            ? Color.black.opacity(isHovered ? 0.94 : 0.80)
            : Color.white.opacity(isHovered ? 0.98 : 0.86)
        let activeInk = usesDarkForeground ? Color.black.opacity(0.94) : Color.white
        let hoverFill = usesDarkForeground
            ? Color.black.opacity(isHovered ? 0.08 : 0.0)
            : Color.white.opacity(isHovered ? 0.12 : 0.0)
        Button(action: action) {
            Image(systemName: "scope")
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(active ? activeInk : idleInk)
                .shadow(
                    color: GlideSidePanelLayout.legibilityHaloColor(usesDarkForeground: usesDarkForeground),
                    radius: 2,
                    x: 0,
                    y: 0
                )
                .frame(width: GlideSidePanelLayout.circularButtonWidth, height: GlideSidePanelLayout.circularButtonWidth)
                .background(
                    active
                        ? Color(red: 0.22, green: 0.85, blue: 0.65).opacity(usesDarkForeground ? 0.18 : 0.20)
                        : hoverFill,
                    in: Circle()
                )
                .overlay {
                    if active {
                        LiquidMetalPerimeterGlow(
                            shape: Circle(),
                            preset: .emerald,
                            lineWidth: 1.1,
                            glowWidth: 2.0,
                            glowRadius: 1.6,
                            glowOpacity: 0.28,
                            ringOpacity: 0.72,
                            innerHighlight: false,
                            isAnimated: !reduceMotion
                        )
                    }
                }
                .frame(width: GlideSidePanelLayout.circularButtonWidth, height: GlideSidePanelLayout.circularButtonWidth)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .accessibilityLabel(AppLocalization.text("选择目标"))
        .help(AppLocalization.text("选择目标"))
    }
}

private struct GlideDismissButton: View {
    var usesDarkForeground: Bool = false
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        let ink = usesDarkForeground
            ? Color.black.opacity(isHovered ? 0.94 : 0.74)
            : Color.white.opacity(isHovered ? 0.98 : 0.78)
        let hoverFill = usesDarkForeground
            ? Color.black.opacity(isHovered ? 0.08 : 0.0)
            : Color.white.opacity(isHovered ? 0.10 : 0.0)
        Button(action: action) {
            Image(systemName: "xmark")
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(ink)
                .shadow(
                    color: GlideSidePanelLayout.legibilityHaloColor(usesDarkForeground: usesDarkForeground),
                    radius: 2,
                    x: 0,
                    y: 0
                )
                .frame(width: GlideSidePanelLayout.iconButtonWidth, height: GlideSidePanelLayout.iconButtonWidth)
                .background(hoverFill, in: Circle())
                .frame(width: GlideSidePanelLayout.iconButtonWidth, height: GlideSidePanelLayout.circularButtonWidth)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .accessibilityLabel(AppLocalization.text("关闭"))
        .help(AppLocalization.text("关闭"))
    }
}

private struct GlideGlowVoiceButton: View {
    let listening: Bool
    let reduceMotion: Bool
    var usesDarkForeground: Bool = false
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        let idleInk = usesDarkForeground
            ? Color.black.opacity(isHovered ? 0.94 : 0.82)
            : Color.white.opacity(isHovered ? 0.98 : 0.90)
        let activeInk = usesDarkForeground ? Color.black.opacity(0.94) : .white
        let idleFill = usesDarkForeground
            ? Color.black.opacity(isHovered ? 0.09 : 0.04)
            : Color.white.opacity(isHovered ? 0.12 : 0.06)
        let idleBorder = usesDarkForeground
            ? Color.black.opacity(isHovered ? 0.28 : 0.18)
            : Color.white.opacity(isHovered ? 0.34 : 0.22)
        Button(action: action) {
            Image(systemName: listening ? "waveform" : "mic")
                .font(.system(size: 11.5, weight: .semibold))
                .symbolEffect(
                    .variableColor.iterative,
                    options: .repeating,
                    isActive: listening && !reduceMotion
                )
                .frame(
                    width: GlideSidePanelLayout.circularButtonWidth,
                    height: GlideSidePanelLayout.circularButtonWidth
                )
                .foregroundStyle(listening ? activeInk : idleInk)
                .shadow(
                    color: GlideSidePanelLayout.legibilityHaloColor(usesDarkForeground: usesDarkForeground),
                    radius: 2,
                    x: 0,
                    y: 0
                )
                .background(
                    listening
                        ? Color(red: 0.20, green: 0.72, blue: 1.00).opacity(usesDarkForeground ? 0.18 : 0.20)
                        : idleFill,
                    in: Circle()
                )
                .overlay {
                    if listening {
                        LiquidMetalPerimeterGlow(
                            shape: Circle(),
                            preset: .cyan,
                            lineWidth: 1.25,
                            glowWidth: 2.2,
                            glowRadius: 1.8,
                            glowOpacity: 0.30,
                            ringOpacity: 0.72,
                            innerHighlight: false,
                            isAnimated: !reduceMotion
                        )
                    } else {
                        Circle()
                            .strokeBorder(idleBorder, lineWidth: 0.75)
                    }
                }
                .scaleEffect(isHovered && !reduceMotion ? 1.04 : 1.0)
                .animation(reduceMotion ? nil : ZislaMotion.hover, value: isHovered)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .keyboardShortcut("d", modifiers: .command)
        .accessibilityLabel(AppLocalization.text("语音输入"))
        .help(AppLocalization.text("语音输入"))
    }
}

private struct GlideGlowClearButton: View {
    var usesDarkForeground: Bool = false
    let action: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovered = false

    var body: some View {
        let iconTint = usesDarkForeground
            ? Color(red: 0.05, green: 0.40, blue: 0.68)
            : Color(red: 0.88, green: 0.96, blue: 1.00)
        let fill = usesDarkForeground
            ? Color.black.opacity(isHovered ? 0.10 : 0.05)
            : Color.white.opacity(isHovered ? 0.14 : 0.08)
        Button(action: action) {
            Image(systemName: "eraser")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(iconTint)
                .frame(
                    width: GlideSidePanelLayout.circularButtonWidth,
                    height: GlideSidePanelLayout.circularButtonWidth
                )
                .background(fill, in: Circle())
                .overlay {
                    LiquidMetalPerimeterGlow(
                        shape: Circle(),
                        preset: .cyan,
                        lineWidth: 1.25,
                        glowWidth: 2.2,
                        glowRadius: 1.8,
                        glowOpacity: isHovered ? 0.34 : 0.24,
                        ringOpacity: isHovered ? 0.74 : 0.62,
                        innerHighlight: false,
                        isAnimated: true
                    )
                }
                .scaleEffect(isHovered && !reduceMotion ? 1.05 : 1.0)
                .animation(reduceMotion ? nil : ZislaMotion.hover, value: isHovered)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .accessibilityLabel(AppLocalization.text("清除"))
        .help(AppLocalization.text("清除"))
    }
}

@MainActor
final class GlideMarker: NSPanel {
    struct CursorLayout: Equatable {
        let frame: CGRect
        let tipInView: CGPoint
    }

    private var lastPoint: CGPoint?
    private var lastDisplayID: CGDirectDisplayID?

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

    static func cursorLayout(tip: CGPoint, screenFrame: CGRect) -> CursorLayout {
        let width: CGFloat = 34
        let height: CGFloat = 36
        let tipOffsetX: CGFloat = 11
        let tipOffsetY: CGFloat = 11

        var originX = tip.x - tipOffsetX
        var originY = tip.y - height + tipOffsetY
        let maxX = max(screenFrame.minX, screenFrame.maxX - width)
        let maxY = max(screenFrame.minY, screenFrame.maxY - height)
        originX = min(max(originX, screenFrame.minX), maxX)
        originY = min(max(originY, screenFrame.minY), maxY)
        let frame = CGRect(x: originX, y: originY, width: width, height: height)
        let tipInView = CGPoint(x: tip.x - frame.minX, y: tip.y - frame.minY)
        return CursorLayout(frame: frame, tipInView: tipInView)
    }

    #if DEBUG
        static let debugCenterPreviewKey = "ZISLA_DEBUG_GLIDE_CURSOR"
        static let debugCenterNormalizedPoint = CGPoint(x: 500, y: 500)

        static func debugCenterPreviewEnabled(
            environment: [String: String] = ProcessInfo.processInfo.environment
        ) -> Bool {
            environment[debugCenterPreviewKey] == "1"
        }

        static func debugCenterPoint(in screenFrame: CGRect) -> CGPoint {
            CGPoint(x: screenFrame.midX, y: screenFrame.midY)
        }

        func showDebugCenterPreview(showCursor: Bool, on screen: NSScreen?) {
            guard let targetScreen = screen ?? NSScreen.main ?? NSScreen.screens.first else {
                orderOut(nil)
                return
            }
            show(
                .point(Self.debugCenterNormalizedPoint),
                showCursor: showCursor,
                on: targetScreen,
                targetBounds: nil
            )
        }
    #endif

    func reset() {
        lastPoint = nil
        lastDisplayID = nil
        orderOut(nil)
    }

    func show(
        _ action: GlideStep.Action?,
        message: String = "",
        showCursor: Bool = true,
        on screen: NSScreen?,
        targetBounds: CGRect? = nil
    ) {
        _ = message
        guard let screen, let action, action != .done else {
            orderOut(nil)
            return
        }
        guard let displayID = ScreenshotCaptureService.displayID(for: screen) else {
            orderOut(nil)
            return
        }
        let quartzBounds = CGDisplayBounds(displayID)
        func position(_ p: CGPoint) -> CGPoint {
            Self.appKitPoint(p, targetBounds: targetBounds, quartzDisplayBounds: quartzBounds, screenFrame: screen.frame)
        }

        if !showCursor {
            guard let point = action.start else {
                orderOut(nil)
                return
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
            return
        }

        let showsRing: Bool
        let tip: CGPoint
        switch action {
        case .click(let p, _), .scroll(let p, _), .point(let p):
            tip = position(p)
            showsRing = true
        case .drag(_, let end), .draw(_, let end):
            tip = position(end)
            showsRing = true
        case .press, .fill:
            showsRing = true
            tip = lastDisplayID == displayID ? (lastPoint ?? fallbackPoint(on: screen)) : fallbackPoint(on: screen)
        case .type, .key, .wait, .done:
            showsRing = false
            tip = lastDisplayID == displayID ? (lastPoint ?? fallbackPoint(on: screen)) : fallbackPoint(on: screen)
        }

        let layout = Self.cursorLayout(tip: tip, screenFrame: screen.frame)
        contentView = NSHostingView(
            rootView: GlideCursorOverlayView(layout: layout, showsRing: showsRing)
        )

        let canAnimate = isVisible && lastDisplayID == displayID && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        if canAnimate {
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.14
                context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                animator().setFrame(layout.frame, display: true)
            }
        } else {
            setFrame(layout.frame, display: true)
        }
        lastPoint = tip
        lastDisplayID = displayID
        orderFrontRegardless()
    }

    static func appKitPoint(
        _ point: CGPoint,
        targetBounds: CGRect?,
        quartzDisplayBounds: CGRect,
        screenFrame: CGRect
    ) -> CGPoint {
        let coordinateBounds = targetBounds ?? quartzDisplayBounds
        let quartzPoint = GlideStep.location(point, in: coordinateBounds)
        return CGPoint(
            x: screenFrame.minX + quartzPoint.x - quartzDisplayBounds.minX,
            y: screenFrame.maxY - quartzPoint.y + quartzDisplayBounds.minY
        )
    }

    private func fallbackPoint(on screen: NSScreen) -> CGPoint {
        let mouse = NSEvent.mouseLocation
        let safe = screen.visibleFrame.insetBy(dx: 24, dy: 24)
        if safe.width > 0, safe.height > 0, screen.frame.contains(mouse) {
            return CGPoint(
                x: min(max(mouse.x, safe.minX), safe.maxX),
                y: min(max(mouse.y, safe.minY), safe.maxY)
            )
        }
        return CGPoint(x: screen.frame.midX, y: screen.frame.midY)
    }
}

private struct GlideCursorOverlayView: View {
    let layout: GlideMarker.CursorLayout
    let showsRing: Bool

    var body: some View {
        let tipX = layout.tipInView.x
        let tipY = layout.frame.height - layout.tipInView.y

        ZStack {
            if showsRing {
                Circle()
                    .fill(Color(white: 0.72).opacity(0.22))
                    .overlay(Circle().strokeBorder(Color(white: 0.54).opacity(0.55), lineWidth: 1.0))
                    .frame(width: 13, height: 13)
                    .position(x: tipX, y: tipY)
            }

            GlidePointerShape()
                .fill(
                    LinearGradient(
                        colors: [Color(white: 0.56), Color(white: 0.44)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .overlay(GlidePointerShape().stroke(Color.white.opacity(0.92), lineWidth: 1.2))
                .frame(width: 13, height: 16)
                .shadow(color: .black.opacity(0.24), radius: 2.2, x: 0, y: 1.0)
                .position(x: tipX + 6.5, y: tipY + 8.0)
        }
        .frame(width: layout.frame.width, height: layout.frame.height)
    }
}

private struct GlidePointerShape: Shape {
    func path(in rect: CGRect) -> Path {
        let w = rect.width
        let h = rect.height
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.minX + w * 0.92, y: rect.minY + h * 0.56))
        path.addLine(to: CGPoint(x: rect.minX + w * 0.52, y: rect.minY + h * 0.62))
        path.addLine(to: CGPoint(x: rect.minX + w * 0.72, y: rect.minY + h * 0.96))
        path.addLine(to: CGPoint(x: rect.minX + w * 0.54, y: rect.minY + h))
        path.addLine(to: CGPoint(x: rect.minX + w * 0.34, y: rect.minY + h * 0.67))
        path.addLine(to: CGPoint(x: rect.minX + w * 0.04, y: rect.minY + h * 0.84))
        path.closeSubpath()
        return path
    }
}

struct IslandSendButton: View {
    var usesDarkForeground: Bool = false
    var accessibilityLabel: String?
    let send: () -> Void
    @Environment(\.isEnabled) private var enabled

    var body: some View {
        let label = accessibilityLabel ?? AppLocalization.text("发送")
        Button(action: send) {
            Image(systemName: "arrow.up")
                .font(.system(size: 11.5, weight: .bold))
                .foregroundStyle(usesDarkForeground ? Color.black.opacity(0.92) : .white)
                .frame(width: 24, height: 24)
                .background(
                    usesDarkForeground
                        ? Color.black.opacity(enabled ? 0.08 : 0.04)
                        : Color.white.opacity(enabled ? 0.10 : 0.04),
                    in: Circle()
                )
                .overlay {
                    LiquidMetalPerimeterGlow(
                        shape: Circle(),
                        preset: .silver,
                        lineWidth: 1.25,
                        glowWidth: 2.2,
                        glowRadius: 1.8,
                        glowOpacity: 0.30,
                        ringOpacity: 0.72,
                        innerHighlight: false,
                        isAnimated: enabled
                    )
                    if usesDarkForeground && !enabled {
                        Circle()
                            .strokeBorder(Color.black.opacity(0.20), lineWidth: 0.75)
                    }
                }
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .help(label)
    }
}

enum GlideSidePanelLayout {
    static let minimumPanelWidth: CGFloat = 240
    static let maximumPanelWidth: CGFloat = 360
    static let singleRowSize = CGSize(width: minimumPanelWidth, height: 42)
    static let selectedTargetRowHeight: CGFloat = 28
    static let expandedWithTargetHeight: CGFloat = singleRowSize.height + selectedTargetRowHeight
    static let placesSelectedTargetBelowInput = true
    static let usesClearLiquidGlassSurface = true
    static let glassMaterial: NativeLiquidGlassMaterial = .regular
    static let inkTransitionDuration: TimeInterval = 0.24
    static var inkTransition: Animation { .easeInOut(duration: inkTransitionDuration) }

    static func legibilityHaloColor(usesDarkForeground: Bool) -> Color {
        usesDarkForeground ? Color.white.opacity(0.78) : Color.black.opacity(0.45)
    }

    static func shouldForceClearTextView(
        text: String,
        previousText: String,
        focusChanged: Bool
    ) -> Bool {
        text.isEmpty && (focusChanged || !previousText.isEmpty)
    }

    static func usesDarkForeground(
        visualStyle: IslandVisualStyle,
        surfaceTone: IslandSurfaceTone,
        reduceTransparency: Bool = false,
        backdropIsLight: Bool? = nil
    ) -> Bool {
        guard !reduceTransparency, visualStyle == .transparent else { return false }
        return backdropIsLight ?? (surfaceTone == .day)
    }
    static let rowSpacing: CGFloat = 6
    static let actionGroupSpacing: CGFloat = 6
    static let circularActionSpacing: CGFloat = 9
    static let iconButtonWidth: CGFloat = 20
    static let circularButtonWidth: CGFloat = 24
    static let targetChipMaxWidth: CGFloat = 48
    static let textFieldMinWidth: CGFloat = 34
    static let compactLeadingPadding: CGFloat = 8
    static let defaultLeadingPadding: CGFloat = 12
    static let trailingPadding: CGFloat = 9

    static func cornerRadius(for size: CGSize) -> CGFloat {
        min(size.height / 2, singleRowSize.height / 2)
    }

    static func panelSize(
        for layout: ScreenOverlayLayout,
        compactBarFrame: CGRect?,
        hasSelectedTarget: Bool = false
    ) -> CGSize {
        let sourceWidth: CGFloat
        if layout.edge == .top {
            sourceWidth = compactBarFrame?.width ?? layout.collapsedFrame.width
        } else {
            sourceWidth = layout.physicalOcclusionFrame?.width ?? singleRowSize.width
        }
        let width = min(maximumPanelWidth, max(minimumPanelWidth, sourceWidth.rounded()))
        let height = hasSelectedTarget ? expandedWithTargetHeight : singleRowSize.height
        return CGSize(width: width, height: height)
    }

    static func placement(hasOtherIslandContent: Bool) -> GlideIslandPlacement {
        _ = hasOtherIslandContent
        return .belowIsland
    }

    static func anchorFrame(
        for layout: ScreenOverlayLayout,
        isIslandExpanded: Bool,
        activeLayout: ScreenOverlayLayout?,
        occupiedCompactFrame: CGRect?,
        panelWidth: CGFloat = singleRowSize.width,
        margin: CGFloat = 12
    ) -> CGRect {
        let cameraAnchor = layout.physicalOcclusionFrame ?? CGRect(
            x: layout.screenFrame.midX,
            y: layout.screenFrame.maxY - max(0, layout.topBarHeight),
            width: 0,
            height: max(0, layout.topBarHeight)
        )
        guard layout.edge == .top else { return cameraAnchor }

        let islandFrame: CGRect
        if isIslandExpanded, activeLayout?.displayID == layout.displayID, let expanded = activeLayout?.expandedFrame {
            islandFrame = expanded
        } else {
            islandFrame = occupiedCompactFrame ?? layout.collapsedFrame
        }

        let width = min(panelWidth, max(120, layout.screenFrame.width - margin * 2))
        let panelMinX = min(
            max(layout.screenFrame.midX - width / 2, layout.screenFrame.minX + margin),
            max(layout.screenFrame.minX + margin, layout.screenFrame.maxX - margin - width)
        )
        let panelMaxX = panelMinX + width
        guard islandFrame.maxX > panelMinX && islandFrame.minX < panelMaxX else {
            return cameraAnchor
        }
        return islandFrame.minY <= cameraAnchor.minY ? islandFrame : cameraAnchor
    }

    static func frame(
        panelSize: CGSize,
        islandFrame: CGRect,
        screenFrame: CGRect,
        gap: CGFloat = 10,
        margin: CGFloat = 12
    ) -> CGRect {
        let width = min(panelSize.width, max(120, screenFrame.width - margin * 2))
        let height = min(panelSize.height, max(36, screenFrame.height - margin * 2))
        let x = screenFrame.midX - width / 2
        let y = islandFrame.minY - gap - height
        let clampedX = min(max(x, screenFrame.minX + margin), max(screenFrame.minX + margin, screenFrame.maxX - margin - width))
        let clampedY = min(max(y, screenFrame.minY + margin), max(screenFrame.minY + margin, screenFrame.maxY - margin - height))
        return CGRect(x: clampedX, y: clampedY, width: width, height: height).integral
    }

    /// Extends the panel canvas up to the main Dynamic Island bottom edge so the morph bridge never clips.
    static func morphCanvasFrame(
        targetFrame: CGRect,
        islandFrame: CGRect,
        screenFrame: CGRect
    ) -> (frame: CGRect, gap: CGFloat) {
        let gap = max(0, min(islandFrame.minY, screenFrame.maxY) - targetFrame.maxY)
        let canvas = CGRect(
            x: targetFrame.minX,
            y: targetFrame.minY,
            width: targetFrame.width,
            height: targetFrame.height + gap
        ).integral
        return (canvas, gap)
    }
}

/// Vertical fluid morph geometry growing downward from the main Dynamic Island's bottom edge (`y = 0`).
struct GlideIslandMorph {
    let capsule: CGRect
    let bridge: Path
    let surfaceBounds: CGRect
    let surfaceShape: Path
    let contentOpacity: Double

    init(targetSize: CGSize, anchorSize: CGSize, gap: CGFloat, progress: CGFloat) {
        let phase = min(1, max(0, progress))
        let startHeight = min(targetSize.height, max(16, anchorSize.height))
        let heightAtPhase = startHeight + (targetSize.height - startHeight) * phase
        let startWidth = min(targetSize.width, max(startHeight, min(anchorSize.width, targetSize.width) * 0.45))
        let widthAtPhase = startWidth + (targetSize.width - startWidth) * phase
        let travelPhase = phase * (2 - phase)
        let nearEdge = -startHeight + (startHeight + gap) * travelPhase
        let centerX = targetSize.width / 2
        capsule = CGRect(
            x: centerX - widthAtPhase / 2,
            y: nearEdge,
            width: widthAtPhase,
            height: heightAtPhase
        )
        let contentPhase = min(1, max(0, (phase - 0.57) / 0.43))
        contentOpacity = Double(contentPhase * contentPhase)

        let separation: CGFloat = 0.9
        let tipY = nearEdge + heightAtPhase * 0.22
        if gap > 0, tipY > 0, phase < separation {
            let rootY = -startHeight * 0.22
            let span = tipY - rootY
            let fade = min(1, (separation - phase) / 0.25)
            let rootHalf = min(widthAtPhase * 0.46, max(startHeight * 0.56, anchorSize.width * 0.22)) * fade
            let tipHalf = rootHalf * 0.30
            let c1Y = rootY + span * 0.4
            let c2Y = rootY + span * 0.75
            let c1Half = tipHalf + (rootHalf - tipHalf) * 0.28
            // Clockwise winding in y-down SwiftUI coordinates keeps the capsule union solid.
            bridge = Path { path in
                path.move(to: CGPoint(x: centerX + rootHalf, y: rootY))
                path.addCurve(
                    to: CGPoint(x: centerX + tipHalf, y: tipY),
                    control1: CGPoint(x: centerX + c1Half, y: c1Y),
                    control2: CGPoint(x: centerX + tipHalf, y: c2Y)
                )
                path.addLine(to: CGPoint(x: centerX - tipHalf, y: tipY))
                path.addCurve(
                    to: CGPoint(x: centerX - rootHalf, y: rootY),
                    control1: CGPoint(x: centerX - tipHalf, y: c2Y),
                    control2: CGPoint(x: centerX - c1Half, y: c1Y)
                )
                path.closeSubpath()
            }
        } else {
            bridge = Path()
        }

        surfaceBounds = bridge.isEmpty ? capsule : capsule.union(bridge.boundingRect)
        let localCapsule = capsule.offsetBy(dx: -surfaceBounds.minX, dy: -surfaceBounds.minY)
        let capsuleRadius = min(heightAtPhase / 2, GlideSidePanelLayout.singleRowSize.height / 2)
        let capsulePath = RoundedRectangle(cornerRadius: capsuleRadius, style: .continuous).path(in: localCapsule)
        surfaceShape = bridge.isEmpty
            ? capsulePath
            : capsulePath.union(bridge.offsetBy(dx: -surfaceBounds.minX, dy: -surfaceBounds.minY))
    }
}

/// Single-line horizontally scrollable text field with IME safety and explicit focus requests.
struct GlideScrollableTextField: View {
    @Binding var text: String
    let placeholder: String
    let focusRequestID: UInt64
    var usesDarkForeground: Bool = false
    var fontSize: CGFloat = 12.5
    var showsLegibilityHalo: Bool = true
    var isEnabled: Bool = true
    var onFocusChanged: ((Bool) -> Void)?
    let onSubmit: () -> Void
    var onTab: (() -> Bool)?
    var onCancel: (() -> Void)?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hasMarkedText = false

    var body: some View {
        ZStack(alignment: .leading) {
            if text.isEmpty && !hasMarkedText {
                Text(verbatim: placeholder)
                    .font(.system(size: fontSize))
                    .foregroundStyle(
                        usesDarkForeground
                            ? Color.black.opacity(showsLegibilityHalo ? 0.58 : 0.45)
                            : Color.white.opacity(showsLegibilityHalo ? 0.60 : 0.48)
                    )
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .allowsHitTesting(false)
                    .shadow(
                        color: showsLegibilityHalo
                            ? GlideSidePanelLayout.legibilityHaloColor(usesDarkForeground: usesDarkForeground)
                            : .clear,
                        radius: showsLegibilityHalo ? 2 : 0,
                        x: 0,
                        y: 0
                    )
                    .animation(reduceMotion ? nil : GlideSidePanelLayout.inkTransition, value: usesDarkForeground)
            }
            GlideScrollableTextFieldRepresentable(
                text: $text,
                placeholder: placeholder,
                focusRequestID: focusRequestID,
                usesDarkForeground: usesDarkForeground,
                fontSize: fontSize,
                isEnabled: isEnabled,
                onFocusChanged: onFocusChanged,
                onMarkedTextChanged: { marked in
                    if hasMarkedText != marked {
                        hasMarkedText = marked
                    }
                },
                onSubmit: onSubmit,
                onTab: onTab,
                onCancel: onCancel
            )
        }
    }
}

private final class GlideHorizontalScrollView: NSScrollView {
    override func layout() {
        super.layout()
        guard let textView = documentView as? NSTextView else { return }
        let minimumWidth = max(contentView.bounds.width, 1)
        if abs(textView.minSize.width - minimumWidth) > 0.5 {
            textView.minSize = NSSize(width: minimumWidth, height: textView.minSize.height)
            if textView.frame.width < minimumWidth {
                textView.setFrameSize(NSSize(width: minimumWidth, height: textView.frame.height))
            }
        }
    }

    override func scrollWheel(with event: NSEvent) {
        if abs(event.scrollingDeltaY) > abs(event.scrollingDeltaX) {
            nextResponder?.scrollWheel(with: event)
            return
        }
        super.scrollWheel(with: event)
    }
}

private final class GlideSingleLineTextView: NSTextView {
    var placeholderText: String = ""
    var onFocusChanged: ((Bool) -> Void)?
    var onMarkedTextChanged: ((Bool) -> Void)?

    override var acceptsFirstResponder: Bool { isEditable }

    override func becomeFirstResponder() -> Bool {
        let accepted = super.becomeFirstResponder()
        if accepted {
            onFocusChanged?(true)
        }
        return accepted
    }

    override func resignFirstResponder() -> Bool {
        let resigned = super.resignFirstResponder()
        if resigned {
            onFocusChanged?(false)
        }
        return resigned
    }

    override func setMarkedText(_ string: Any, selectedRange: NSRange, replacementRange: NSRange) {
        super.setMarkedText(string, selectedRange: selectedRange, replacementRange: replacementRange)
        onMarkedTextChanged?(hasMarkedText())
    }

    override func unmarkText() {
        super.unmarkText()
        onMarkedTextChanged?(hasMarkedText())
    }

    override func accessibilityRole() -> NSAccessibility.Role? {
        .textField
    }

    override func accessibilityLabel() -> String? {
        placeholderText.isEmpty ? super.accessibilityLabel() : placeholderText
    }
}

private struct GlideScrollableTextFieldRepresentable: NSViewRepresentable {
    @Binding var text: String
    let placeholder: String
    let focusRequestID: UInt64
    var usesDarkForeground: Bool = false
    var fontSize: CGFloat = 12.5
    var isEnabled: Bool = true
    var onFocusChanged: ((Bool) -> Void)?
    var onMarkedTextChanged: ((Bool) -> Void)?
    let onSubmit: () -> Void
    var onTab: (() -> Bool)?
    var onCancel: (() -> Void)?

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    private func verticalInset(for font: NSFont, height: CGFloat) -> CGFloat {
        let lineHeight = ceil(font.ascender - font.descender + font.leading)
        return max(0, ((height - lineHeight) / 2 * 2).rounded() / 2)
    }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = GlideHorizontalScrollView()
        scrollView.drawsBackground = false
        scrollView.hasHorizontalScroller = false
        scrollView.hasVerticalScroller = false
        scrollView.borderType = .noBorder
        scrollView.focusRingType = .none
        scrollView.horizontalScrollElasticity = .allowed
        scrollView.verticalScrollElasticity = .none
        scrollView.autohidesScrollers = true
        scrollView.contentView.drawsBackground = false

        let fieldHeight: CGFloat = 22
        let font = NSFont.systemFont(ofSize: fontSize)
        let textView = GlideSingleLineTextView(frame: NSRect(x: 0, y: 0, width: 100, height: fieldHeight))
        textView.placeholderText = placeholder
        textView.delegate = context.coordinator
        textView.onFocusChanged = { [weak coordinator = context.coordinator] focused in
            coordinator?.handleFocusChange(focused)
        }
        textView.onMarkedTextChanged = { [weak coordinator = context.coordinator] marked in
            coordinator?.handleMarkedTextChange(marked)
        }
        textView.isEditable = isEnabled
        textView.isSelectable = isEnabled
        textView.isRichText = false
        textView.isFieldEditor = true
        textView.focusRingType = .none
        textView.drawsBackground = false
        textView.backgroundColor = .clear
        textView.font = font
        textView.wantsLayer = true
        let initialColor = usesDarkForeground
            ? NSColor.black.withAlphaComponent(0.92)
            : NSColor.white.withAlphaComponent(0.96)
        textView.textColor = initialColor
        textView.typingAttributes[.foregroundColor] = initialColor
        textView.typingAttributes[.font] = font
        textView.insertionPointColor = .controlAccentColor
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.isHorizontallyResizable = true
        textView.isVerticallyResizable = false
        textView.minSize = NSSize(width: 0, height: fieldHeight)
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: fieldHeight)
        textView.textContainerInset = NSSize(width: 0, height: verticalInset(for: font, height: fieldHeight))
        textView.textContainer?.widthTracksTextView = false
        textView.textContainer?.heightTracksTextView = false
        textView.textContainer?.containerSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: fieldHeight)
        textView.textContainer?.maximumNumberOfLines = 1
        textView.textContainer?.lineFragmentPadding = 0
        textView.alignment = context.environment.layoutDirection == .rightToLeft ? .right : .left
        textView.string = text
        scrollView.documentView = textView

        context.coordinator.textView = textView
        context.coordinator.lastUsesDarkForeground = usesDarkForeground
        context.coordinator.lastText = text
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        context.coordinator.parent = self
        guard let textView = context.coordinator.textView else { return }
        context.coordinator.isUpdatingNSView = true
        defer { context.coordinator.isUpdatingNSView = false }

        textView.placeholderText = placeholder
        if textView.isEditable != isEnabled {
            textView.isEditable = isEnabled
            textView.isSelectable = isEnabled
        }
        let targetFont = NSFont.systemFont(ofSize: fontSize)
        if textView.font != targetFont {
            textView.font = targetFont
            textView.typingAttributes[.font] = targetFont
            textView.textContainerInset = NSSize(width: 0, height: verticalInset(for: targetFont, height: 22))
        }
        let targetAlignment: NSTextAlignment = context.environment.layoutDirection == .rightToLeft ? .right : .left
        if textView.alignment != targetAlignment {
            textView.alignment = targetAlignment
        }
        let targetColor = usesDarkForeground
            ? NSColor.black.withAlphaComponent(0.92)
            : NSColor.white.withAlphaComponent(0.96)
        if context.coordinator.lastUsesDarkForeground != usesDarkForeground {
            context.coordinator.lastUsesDarkForeground = usesDarkForeground
            if !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion,
               textView.window != nil,
               let layer = textView.layer {
                let transition = CATransition()
                transition.type = .fade
                transition.duration = GlideSidePanelLayout.inkTransitionDuration
                transition.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                layer.add(transition, forKey: "glideInkTransition")
            }
            textView.textColor = targetColor
            textView.typingAttributes[.foregroundColor] = targetColor
        } else if textView.textColor != targetColor {
            textView.textColor = targetColor
            textView.typingAttributes[.foregroundColor] = targetColor
        }
        let focusChanged = focusRequestID != context.coordinator.lastFocusRequestID
        if GlideSidePanelLayout.shouldForceClearTextView(
            text: text,
            previousText: context.coordinator.lastText,
            focusChanged: focusChanged
        ) {
            if textView.hasMarkedText() {
                textView.unmarkText()
            }
            if !textView.string.isEmpty {
                textView.string = ""
                let start = NSRange(location: 0, length: 0)
                textView.setSelectedRange(start)
                textView.scrollRangeToVisible(start)
            }
        } else if !textView.hasMarkedText(), textView.string != text {
            textView.string = text
            let end = NSRange(location: (text as NSString).length, length: 0)
            textView.setSelectedRange(end)
            textView.scrollRangeToVisible(end)
        }
        context.coordinator.lastText = text
        if focusChanged {
            context.coordinator.lastFocusRequestID = focusRequestID
            context.coordinator.requestFocus()
        }
    }

    @MainActor
    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: GlideScrollableTextFieldRepresentable
        weak var textView: GlideSingleLineTextView?
        var lastFocusRequestID: UInt64 = 0
        var lastUsesDarkForeground: Bool = false
        var lastText: String = ""
        var isUpdatingNSView = false

        init(parent: GlideScrollableTextFieldRepresentable) {
            self.parent = parent
        }

        func handleFocusChange(_ focused: Bool) {
            guard let onFocusChanged = parent.onFocusChanged else { return }
            if isUpdatingNSView {
                DispatchQueue.main.async { onFocusChanged(focused) }
            } else {
                onFocusChanged(focused)
            }
        }

        func handleMarkedTextChange(_ marked: Bool) {
            guard let onMarkedTextChanged = parent.onMarkedTextChanged else { return }
            if isUpdatingNSView {
                DispatchQueue.main.async { onMarkedTextChanged(marked) }
            } else {
                onMarkedTextChanged(marked)
            }
        }

        func requestFocus() {
            guard let textView, textView.isEditable else { return }
            if let window = textView.window {
                applyFocus(textView, in: window)
            } else {
                DispatchQueue.main.async { [weak self] in
                    guard let self, let tv = self.textView, tv.isEditable, let window = tv.window else { return }
                    self.applyFocus(tv, in: window)
                }
            }
        }

        private func applyFocus(_ textView: GlideSingleLineTextView, in window: NSWindow) {
            if window.firstResponder !== textView {
                window.makeFirstResponder(textView)
            }
            let end = NSRange(location: (textView.string as NSString).length, length: 0)
            textView.setSelectedRange(end)
            textView.scrollRangeToVisible(end)
        }

        func textDidChange(_ notification: Notification) {
            guard let textView = notification.object as? NSTextView else { return }
            handleMarkedTextChange(textView.hasMarkedText())
            guard !textView.hasMarkedText() else { return }
            let sanitized = textView.string
                .replacingOccurrences(of: "\r\n", with: " ")
                .replacingOccurrences(of: "\n", with: " ")
                .replacingOccurrences(of: "\r", with: " ")
            if textView.string != sanitized {
                let selection = textView.selectedRange()
                textView.string = sanitized
                let clamped = min(selection.location, (sanitized as NSString).length)
                textView.setSelectedRange(NSRange(location: clamped, length: 0))
            }
            if parent.text != sanitized {
                parent.text = sanitized
            }
        }

        func textView(_ textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
            switch commandSelector {
            case #selector(NSResponder.insertNewline(_:)):
                parent.onSubmit()
                return true
            case #selector(NSResponder.insertTab(_:)):
                guard let onTab = parent.onTab else { return false }
                _ = onTab()
                return true
            case #selector(NSResponder.cancelOperation(_:)):
                if let onCancel = parent.onCancel {
                    onCancel()
                } else {
                    textView.window?.makeFirstResponder(nil)
                }
                return true
            default:
                return false
            }
        }
    }
}

/// Deterministic smoothstep transition driven by `TimelineView` so non-activating panels animate reliably on open and close.
struct GlideMorphTransition: Equatable, Sendable {
    let from: CGFloat
    let to: CGFloat
    let startedAt: TimeInterval
    let duration: TimeInterval

    static func settled(_ value: CGFloat) -> Self {
        let clamped = min(1, max(0, value))
        return Self(from: clamped, to: clamped, startedAt: 0, duration: 0)
    }

    func progress(at now: TimeInterval) -> CGFloat {
        guard duration > 0, from != to else { return to }
        let elapsed = max(0, now - startedAt)
        if elapsed >= duration { return to }
        let t = CGFloat(elapsed / duration)
        let eased = t * t * (3 - 2 * t)
        return from + (to - from) * eased
    }

    func isActive(at now: TimeInterval) -> Bool {
        duration > 0 && from != to && now < startedAt + duration
    }
}

/// Computes backdrop luminance under the clear Liquid Glass panel with hysteresis so text does not flicker.
enum GlideBackdropLuminance {
    static let enterLightThreshold: Double = 0.56
    static let enterDarkThreshold: Double = 0.44
    static let initialLightThreshold: Double = 0.50

    nonisolated static func displayLocalSourceRect(panelFrame: CGRect, screenFrame: CGRect) -> CGRect? {
        let clamped = panelFrame.intersection(screenFrame)
        guard !clamped.isNull, clamped.width >= 1, clamped.height >= 1 else { return nil }
        return CGRect(
            x: clamped.minX - screenFrame.minX,
            y: screenFrame.maxY - clamped.maxY,
            width: clamped.width,
            height: clamped.height
        )
    }

    nonisolated static func luminanceStats(of image: CGImage) -> (p10: Double, median: Double, p90: Double, minAlpha: UInt8)? {
        let width = 24
        let height = 8
        let pixelCount = width * height
        guard let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(
                  data: nil,
                  width: width,
                  height: height,
                  bitsPerComponent: 8,
                  bytesPerRow: width * 4,
                  space: colorSpace,
                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              ),
              let baseAddress = context.data else { return nil }
        context.interpolationQuality = .low
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))

        let bytesPerRow = context.bytesPerRow
        let buffer = baseAddress.assumingMemoryBound(to: UInt8.self)
        var luminances = [Double]()
        luminances.reserveCapacity(pixelCount)
        var minAlpha: UInt8 = 255
        for row in 0..<height {
            let rowOffset = row * bytesPerRow
            for col in 0..<width {
                let index = rowOffset + col * 4
                let alpha = buffer[index + 3]
                if alpha < minAlpha { minAlpha = alpha }
                guard alpha > 0 else { continue }
                let r = Double(buffer[index])
                let g = Double(buffer[index + 1])
                let b = Double(buffer[index + 2])
                luminances.append((0.2126 * r + 0.7152 * g + 0.0722 * b) / 255.0)
            }
        }
        guard !luminances.isEmpty else { return nil }
        luminances.sort()
        let count = luminances.count
        let mid = count / 2
        let median = count.isMultiple(of: 2)
            ? (luminances[mid - 1] + luminances[mid]) / 2.0
            : luminances[mid]
        let p10 = luminances[min(count - 1, count / 10)]
        let p90 = luminances[min(count - 1, (count * 9) / 10)]
        return (p10, median, p90, minAlpha)
    }

    nonisolated static func medianLuminance(of image: CGImage) -> Double? {
        luminanceStats(of: image)?.median
    }

    nonisolated static func resolveIsLight(luminance: Double, previous: Bool?) -> Bool {
        guard let previous else {
            return luminance >= initialLightThreshold
        }
        return previous ? luminance > enterDarkThreshold : luminance >= enterLightThreshold
    }
}

private actor GlideBackdropSampler {
    private static let logger = Logger(subsystem: "dev.wzz.zisla", category: "Glide")
    private var cachedFilter: (displayID: CGDirectDisplayID, filter: SCContentFilter)?
    private var lastLoggedLight: Bool?

    func invalidate() {
        cachedFilter = nil
        lastLoggedLight = nil
    }

    func sample(sourceRect: CGRect, displayID: CGDirectDisplayID) async -> Double? {
        guard #available(macOS 26.0, *), CGPreflightScreenCaptureAccess() else { return nil }
        do {
            let filter: SCContentFilter
            if let cached = cachedFilter, cached.displayID == displayID {
                filter = cached.filter
            } else {
                let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
                guard let display = content.displays.first(where: { $0.displayID == displayID }) else { return nil }
                let selfPID = ProcessInfo.processInfo.processIdentifier
                let excluded = content.applications.filter { $0.processID == selfPID }
                let built = SCContentFilter(display: display, excludingApplications: excluded, exceptingWindows: [])
                cachedFilter = (displayID, built)
                filter = built
            }

            let config = SCScreenshotConfiguration()
            config.sourceRect = sourceRect
            config.width = 24
            config.height = 8
            config.showsCursor = false
            config.ignoreShadows = true
            config.ignoreClipping = false
            config.includeChildWindows = true
            config.displayIntent = .local
            config.dynamicRange = .sdr

            let output = try await SCScreenshotManager.captureScreenshot(contentFilter: filter, configuration: config)
            guard let image = output.sdrImage,
                  let stats = GlideBackdropLuminance.luminanceStats(of: image) else { return nil }
            let isLight = stats.median >= GlideBackdropLuminance.initialLightThreshold
            if lastLoggedLight != isLight {
                lastLoggedLight = isLight
                Self.logger.debug("backdrop img=\(image.width, privacy: .public)x\(image.height, privacy: .public) p10=\(String(format: "%.3f", stats.p10), privacy: .public) p50=\(String(format: "%.3f", stats.median), privacy: .public) p90=\(String(format: "%.3f", stats.p90), privacy: .public) minA=\(stats.minAlpha, privacy: .public) rect=\(String(describing: sourceRect), privacy: .public)")
            }
            return stats.median
        } catch {
            cachedFilter = nil
            Self.logger.debug("backdrop sample failed display=\(displayID, privacy: .public) rect=\(String(describing: sourceRect), privacy: .public) error=\(error.localizedDescription, privacy: .public)")
            return nil
        }
    }
}

@MainActor
private final class GlideSidePanelState: ObservableObject {
    @Published var transition = GlideMorphTransition.settled(0)
    @Published var targetSize: CGSize = GlideSidePanelLayout.singleRowSize
    @Published var anchorSize: CGSize = CGSize(width: 240, height: 32)
    @Published var gap: CGFloat = 0
    @Published var focusRequestID: UInt64 = 0
    @Published var isCollapsing = false
    @Published var backdropIsLight: Bool?
}

@MainActor
final class GlideSidePanelController {
    typealias BackdropLuminanceSampler = @Sendable (_ sourceRect: CGRect, _ displayID: CGDirectDisplayID) async -> Double?

    private struct MonitoredBackdropTarget: Equatable {
        let displayID: CGDirectDisplayID
        let sourceRect: CGRect
    }

    private static let logger = Logger(subsystem: "dev.wzz.zisla", category: "Glide")
    private static let morphDuration: TimeInterval = 0.28
    private static let backdropPollInterval: Duration = .milliseconds(450)

    private(set) var panel: IslandPanel?
    private let state = GlideSidePanelState()
    private let reduceMotion: () -> Bool
    private let reduceTransparency: () -> Bool
    private let backdropSampler = GlideBackdropSampler()
    private let sampleBackdropLuminance: BackdropLuminanceSampler
    private var lastTargetFrame: CGRect?
    private var lastAnchorFrame: CGRect?
    private var lastScreenFrame: CGRect?
    private var settleTask: Task<Void, Never>?
    private var dismissTask: Task<Void, Never>?
    private var backdropMonitorTask: Task<Void, Never>?
    private var backdropMonitorGeneration: UInt64 = 0
    private var monitoredBackdropTarget: MonitoredBackdropTarget?
    private var isSamplingBackdrop = false
    private var needsFollowUpBackdropSample = false
    private nonisolated(unsafe) var backdropObservers: [NSObjectProtocol] = []
    private(set) var isCollapsing = false

    var currentBackdropIsLight: Bool? { state.backdropIsLight }

    init(
        reduceMotion: @escaping () -> Bool = { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion },
        reduceTransparency: @escaping () -> Bool = { NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency },
        sampleBackdropLuminance: BackdropLuminanceSampler? = nil
    ) {
        self.reduceMotion = reduceMotion
        self.reduceTransparency = reduceTransparency
        let sampler = backdropSampler
        self.sampleBackdropLuminance = sampleBackdropLuminance ?? { sourceRect, displayID in
            await sampler.sample(sourceRect: sourceRect, displayID: displayID)
        }
    }

    isolated deinit {
        stopBackdropMonitoring()
    }

    static func firstEditableTextView(in root: NSView?) -> NSTextView? {
        guard let root else { return nil }
        if let textView = root as? NSTextView, textView.isEditable {
            return textView
        }
        for subview in root.subviews {
            if let found = firstEditableTextView(in: subview) {
                return found
            }
        }
        return nil
    }

    private func focusInputField(in hostPanel: IslandPanel) {
        hostPanel.takeKeyboardFocus()
        state.focusRequestID &+= 1
        if let textView = Self.firstEditableTextView(in: hostPanel.contentView),
           hostPanel.firstResponder !== textView {
            hostPanel.makeFirstResponder(textView)
            let end = NSRange(location: (textView.string as NSString).length, length: 0)
            textView.setSelectedRange(end)
            textView.scrollRangeToVisible(end)
        }
    }

    private func syncHostPanelAppearance(settingsStore: FeatureSettingsStore) {
        guard let hostPanel = panel else { return }
        let surfaceTone = SystemAppearanceObserver.shared.surfaceTone(for: settingsStore.settings.appearanceMode)
        let usesDarkInk = GlideSidePanelLayout.usesDarkForeground(
            visualStyle: settingsStore.settings.islandVisualStyle,
            surfaceTone: surfaceTone,
            reduceTransparency: reduceTransparency(),
            backdropIsLight: state.backdropIsLight
        )
        let desiredName: NSAppearance.Name = usesDarkInk ? .aqua : .darkAqua
        if hostPanel.appearance?.name != desiredName {
            hostPanel.appearance = NSAppearance(named: desiredName)
            let backdrop = String(describing: state.backdropIsLight)
            Self.logger.debug("panel appearance=\(desiredName.rawValue, privacy: .public) surfaceTone=\(surfaceTone.rawValue, privacy: .public) backdropIsLight=\(backdrop, privacy: .public) visualStyle=\(settingsStore.settings.islandVisualStyle.rawValue, privacy: .public)")
        }
        hostPanel.keepsNativeGlassActive = (settingsStore.settings.islandVisualStyle == .transparent)
    }

    private func stopBackdropMonitoring() {
        backdropMonitorGeneration &+= 1
        backdropMonitorTask?.cancel()
        backdropMonitorTask = nil
        monitoredBackdropTarget = nil
        isSamplingBackdrop = false
        needsFollowUpBackdropSample = false
        for observer in backdropObservers {
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
        }
        backdropObservers.removeAll()
    }

    private func updateBackdropMonitoring(
        settingsStore: FeatureSettingsStore,
        frame: CGRect,
        screenFrame: CGRect,
        displayID: CGDirectDisplayID?
    ) {
        let canSample = settingsStore.settings.islandVisualStyle == .transparent
            && !reduceTransparency()
        guard canSample,
              let displayID,
              let sourceRect = GlideBackdropLuminance.displayLocalSourceRect(panelFrame: frame, screenFrame: screenFrame) else {
            stopBackdropMonitoring()
            if state.backdropIsLight != nil {
                state.backdropIsLight = nil
            }
            syncHostPanelAppearance(settingsStore: settingsStore)
            return
        }

        let target = MonitoredBackdropTarget(displayID: displayID, sourceRect: sourceRect)
        if monitoredBackdropTarget == target, backdropMonitorTask != nil {
            return
        }

        stopBackdropMonitoring()
        monitoredBackdropTarget = target
        let generation = backdropMonitorGeneration

        let center = NSWorkspace.shared.notificationCenter
        let triggerImmediate: @Sendable (Notification) -> Void = { [weak self, weak settingsStore] _ in
            Task { @MainActor [weak self, weak settingsStore] in
                guard let self, let settingsStore else { return }
                await self.performBackdropSample(target: target, generation: generation, settingsStore: settingsStore)
            }
        }
        backdropObservers = [
            center.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main, using: triggerImmediate),
            center.addObserver(forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main, using: triggerImmediate)
        ]

        backdropMonitorTask = Task { @MainActor [weak self, weak settingsStore] in
            while !Task.isCancelled {
                guard let self, let settingsStore, self.backdropMonitorGeneration == generation else { return }
                await self.performBackdropSample(target: target, generation: generation, settingsStore: settingsStore)
                do {
                    try await Task.sleep(for: Self.backdropPollInterval)
                } catch {
                    return
                }
            }
        }
    }

    private func performBackdropSample(
        target: MonitoredBackdropTarget,
        generation: UInt64,
        settingsStore: FeatureSettingsStore
    ) async {
        guard backdropMonitorGeneration == generation else { return }
        if isSamplingBackdrop {
            needsFollowUpBackdropSample = true
            return
        }
        isSamplingBackdrop = true
        defer {
            if backdropMonitorGeneration == generation {
                isSamplingBackdrop = false
            }
        }

        repeat {
            needsFollowUpBackdropSample = false
            let luminance = await sampleBackdropLuminance(target.sourceRect, target.displayID)
            guard !Task.isCancelled, backdropMonitorGeneration == generation else { return }
            if let luminance {
                let previous = state.backdropIsLight
                let resolved = GlideBackdropLuminance.resolveIsLight(
                    luminance: luminance,
                    previous: previous
                )
                if previous != resolved {
                    state.backdropIsLight = resolved
                    let surfaceTone = SystemAppearanceObserver.shared.surfaceTone(for: settingsStore.settings.appearanceMode)
                    Self.logger.debug("backdrop luma=\(String(format: "%.3f", luminance), privacy: .public) prev=\(String(describing: previous), privacy: .public) resolved=\(resolved, privacy: .public) surfaceTone=\(surfaceTone.rawValue, privacy: .public) display=\(target.displayID, privacy: .public) rect=\(String(describing: target.sourceRect), privacy: .public)")
                }
                syncHostPanelAppearance(settingsStore: settingsStore)
            } else if state.backdropIsLight != nil {
                state.backdropIsLight = nil
                syncHostPanelAppearance(settingsStore: settingsStore)
                Self.logger.debug("backdrop cleared on nil sample display=\(target.displayID, privacy: .public) rect=\(String(describing: target.sourceRect), privacy: .public)")
            }
        } while needsFollowUpBackdropSample && !Task.isCancelled && backdropMonitorGeneration == generation
    }

    func show(
        plugin: GlidePlugin,
        settingsStore: FeatureSettingsStore,
        languageStore: AppLanguageStore,
        frame: CGRect,
        anchorFrame: CGRect? = nil,
        screenFrame: CGRect? = nil,
        displayID: CGDirectDisplayID? = nil,
        allowsKeyWindow: Bool,
        focusInput: Bool
    ) {
        let resolvedAnchor = anchorFrame ?? CGRect(
            x: frame.minX,
            y: frame.maxY + 10,
            width: frame.width,
            height: 32
        )
        let resolvedScreen = screenFrame ?? CGRect(
            x: frame.minX - 100,
            y: frame.minY - 100,
            width: frame.width + 200,
            height: frame.height + 200
        )
        let resolvedDisplayID = displayID ?? NSScreen.screens
            .first(where: { $0.frame == resolvedScreen })
            .flatMap(ScreenshotCaptureService.displayID(for:))
        let canvas = GlideSidePanelLayout.morphCanvasFrame(
            targetFrame: frame,
            islandFrame: resolvedAnchor,
            screenFrame: resolvedScreen
        )
        let wasCollapsing = dismissTask != nil
        dismissTask?.cancel()
        dismissTask = nil
        settleTask?.cancel()
        settleTask = nil
        isCollapsing = false
        state.isCollapsing = false
        lastTargetFrame = frame
        lastAnchorFrame = resolvedAnchor
        lastScreenFrame = resolvedScreen

        let hostPanel: IslandPanel
        let wasVisible: Bool
        if let existing = panel {
            hostPanel = existing
            wasVisible = existing.isVisible
        } else {
            let rootView = AppLanguageEnvironment(
                languageStore: languageStore,
                content: GlideSideIslandContainer(
                    plugin: plugin,
                    session: plugin.session,
                    settingsStore: settingsStore,
                    state: state
                )
            )
            let hostingView = NSHostingView(rootView: rootView)
            hostingView.sizingOptions = []
            hostPanel = IslandPanel(contentView: hostingView, frame: frame)
            hostPanel.isDynamicIsland = true
            hostPanel.isPinned = true
            hostPanel.avoidsAppActivation = false
            panel = hostPanel
            wasVisible = false
        }

        if wasCollapsing || !wasVisible {
            state.backdropIsLight = nil
        }

        syncHostPanelAppearance(settingsStore: settingsStore)
        updateBackdropMonitoring(
            settingsStore: settingsStore,
            frame: frame,
            screenFrame: resolvedScreen,
            displayID: resolvedDisplayID
        )

        hostPanel.ignoresMouseEvents = false
        hostPanel.allowsKeyWindow = allowsKeyWindow
        hostPanel.level = IslandPanel.onTopLevel

        let shouldMorph = !reduceMotion() && canvas.gap > 0
        let now = Date.timeIntervalSinceReferenceDate
        var immediate = Transaction(animation: nil)
        immediate.disablesAnimations = true
        if shouldMorph {
            if !wasVisible {
                withTransaction(immediate) {
                    state.targetSize = frame.size
                    state.anchorSize = resolvedAnchor.size
                    state.gap = canvas.gap
                    state.transition = GlideMorphTransition(from: 0, to: 1, startedAt: now, duration: Self.morphDuration)
                }
                if hostPanel.frame != canvas.frame {
                    hostPanel.setFrame(canvas.frame, display: true)
                }
                hostPanel.orderFrontRegardless()
                hostPanel.contentView?.layoutSubtreeIfNeeded()
                if focusInput && allowsKeyWindow {
                    focusInputField(in: hostPanel)
                }
                scheduleSettle(for: hostPanel, duration: Self.morphDuration, verifyFocus: focusInput && allowsKeyWindow)
                return
            } else if wasCollapsing {
                let current = state.transition.progress(at: now)
                let duration = Self.morphDuration * Double(max(0.15, 1 - current))
                withTransaction(immediate) {
                    state.targetSize = frame.size
                    state.anchorSize = resolvedAnchor.size
                    state.gap = canvas.gap
                    state.transition = GlideMorphTransition(from: current, to: 1, startedAt: now, duration: duration)
                }
                if hostPanel.frame != canvas.frame {
                    hostPanel.setFrame(canvas.frame, display: true)
                }
                scheduleSettle(for: hostPanel, duration: duration, verifyFocus: focusInput && allowsKeyWindow)
            } else {
                withTransaction(immediate) {
                    state.targetSize = frame.size
                    state.anchorSize = resolvedAnchor.size
                    state.gap = canvas.gap
                    if !state.transition.isActive(at: now) {
                        state.transition = .settled(1)
                    }
                }
                if hostPanel.frame != canvas.frame {
                    hostPanel.setFrame(canvas.frame, display: true)
                }
            }
        } else {
            withTransaction(immediate) {
                state.targetSize = frame.size
                state.anchorSize = resolvedAnchor.size
                state.gap = 0
                state.transition = .settled(1)
            }
            if hostPanel.frame != frame {
                hostPanel.setFrame(frame, display: true)
            }
            if !wasVisible {
                hostPanel.orderFrontRegardless()
            }
        }

        if focusInput && allowsKeyWindow {
            focusInputField(in: hostPanel)
        }
    }

    private func scheduleSettle(for hostPanel: IslandPanel, duration: TimeInterval, verifyFocus: Bool) {
        let delayMs = max(40, Int((duration * 1000).rounded()) + 40)
        settleTask = Task { @MainActor [weak self, weak hostPanel] in
            try? await Task.sleep(for: .milliseconds(delayMs))
            guard !Task.isCancelled, let self, let hostPanel,
                  hostPanel.isVisible, !self.isCollapsing else { return }
            self.settleTask = nil
            self.state.transition = .settled(1)
            if verifyFocus, !(hostPanel.firstResponder is NSTextView) {
                self.focusInputField(in: hostPanel)
            }
        }
    }

    func hide() {
        guard dismissTask == nil, let panel, panel.isVisible else { return }
        stopBackdropMonitoring()
        settleTask?.cancel()
        settleTask = nil
        if panel.isKeyWindow {
            panel.resignKey()
        }
        panel.ignoresMouseEvents = true

        let now = Date.timeIntervalSinceReferenceDate
        let current = state.transition.progress(at: now)
        guard !reduceMotion(), state.gap > 0, (current > 0.01 || state.transition.isActive(at: now)) else {
            hideImmediately()
            return
        }

        let duration = Self.morphDuration * Double(max(0.15, current))
        isCollapsing = true
        state.isCollapsing = true
        var immediate = Transaction(animation: nil)
        immediate.disablesAnimations = true
        withTransaction(immediate) {
            state.transition = GlideMorphTransition(from: current, to: 0, startedAt: now, duration: duration)
        }
        let delayMs = max(40, Int((duration * 1000).rounded()) + 40)
        dismissTask = Task { @MainActor [weak self, weak panel] in
            try? await Task.sleep(for: .milliseconds(delayMs))
            guard !Task.isCancelled, let self, let panel else { return }
            panel.orderOut(nil)
            self.state.transition = .settled(0)
            self.state.backdropIsLight = nil
            self.isCollapsing = false
            self.state.isCollapsing = false
            self.dismissTask = nil
            await self.backdropSampler.invalidate()
        }
    }

    func hideImmediately() {
        stopBackdropMonitoring()
        settleTask?.cancel()
        settleTask = nil
        dismissTask?.cancel()
        dismissTask = nil
        isCollapsing = false
        state.isCollapsing = false
        state.backdropIsLight = nil
        Task { [backdropSampler] in
            await backdropSampler.invalidate()
        }
        guard let panel else { return }
        if panel.isKeyWindow {
            panel.resignKey()
        }
        var immediate = Transaction(animation: nil)
        immediate.disablesAnimations = true
        withTransaction(immediate) {
            state.transition = .settled(0)
            state.gap = 0
        }
        panel.orderOut(nil)
    }
}

private struct GlideSideIslandMorphSlot: View {
    let progress: CGFloat
    let targetSize: CGSize
    let anchorSize: CGSize
    let gap: CGFloat
    let visualStyle: IslandVisualStyle
    let surfaceTone: IslandSurfaceTone
    let usesDarkForeground: Bool
    let plugin: GlidePlugin
    let sessionPhase: GlideSession.Phase
    let focusRequestID: UInt64
    let isCollapsing: Bool
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let geometry = GlideIslandMorph(
            targetSize: targetSize,
            anchorSize: anchorSize,
            gap: gap,
            progress: progress
        )
        let bounds = geometry.surfaceBounds
        let restingRadius = GlideSidePanelLayout.cornerRadius(for: targetSize)
        ZStack(alignment: .topLeading) {
            ZStack {
                if !reduceTransparency, visualStyle == .transparent, #available(macOS 26.0, *) {
                    LiquidGlassPaneBackground(
                        cornerRadius: restingRadius,
                        appearance: usesDarkForeground ? .aqua : .darkAqua,
                        material: GlideSidePanelLayout.glassMaterial
                    )
                } else {
                    StandaloneExpandedIslandBackground(
                        visualStyle: visualStyle,
                        surfaceTone: surfaceTone,
                        cornerRadius: restingRadius
                    )
                }
                if sessionPhase == .paused {
                    geometry.surfaceShape.stroke(Color.orange.opacity(0.65), lineWidth: 2.2)
                } else if sessionPhase == .working {
                    geometry.surfaceShape.stroke(
                        usesDarkForeground ? Color.black.opacity(0.16) : Color.white.opacity(0.28),
                        lineWidth: 1.8
                    )
                } else if usesDarkForeground {
                    geometry.surfaceShape.stroke(Color.black.opacity(0.14), lineWidth: 0.75)
                } else if !reduceTransparency, visualStyle == .transparent {
                    geometry.surfaceShape.stroke(Color.white.opacity(0.18), lineWidth: 0.75)
                }
            }
            .animation(reduceMotion ? nil : GlideSidePanelLayout.inkTransition, value: usesDarkForeground)
            .frame(width: bounds.width, height: bounds.height)
            .clipShape(geometry.surfaceShape)
            .position(x: bounds.midX, y: bounds.midY)
            .allowsHitTesting(false)
            .accessibilityHidden(true)

            GlideIslandView(
                plugin: plugin,
                session: plugin.session,
                voice: plugin.voice,
                topBarHeight: targetSize.height,
                focusRequestID: focusRequestID,
                usesDarkForeground: usesDarkForeground
            )
            .frame(width: targetSize.width, height: targetSize.height)
            .position(x: geometry.capsule.midX, y: geometry.capsule.midY)
            .mask {
                RoundedRectangle(
                    cornerRadius: min(geometry.capsule.height / 2, GlideSidePanelLayout.singleRowSize.height / 2),
                    style: .continuous
                )
                .frame(width: geometry.capsule.width, height: geometry.capsule.height)
                .position(x: geometry.capsule.midX, y: geometry.capsule.midY)
            }
            .opacity(geometry.contentOpacity)
            .allowsHitTesting(progress > 0.01 && !isCollapsing)
            .accessibilityHidden(progress < 0.5 || isCollapsing)
        }
        .frame(width: targetSize.width, height: targetSize.height + gap, alignment: .topLeading)
        .clipped()
        .opacity(progress > 0 ? 1 : 0)
    }
}

private struct GlideSideIslandContainer: View {
    @ObservedObject var plugin: GlidePlugin
    @ObservedObject var session: GlideSession
    @ObservedObject var settingsStore: FeatureSettingsStore
    @ObservedObject var state: GlideSidePanelState
    @ObservedObject private var systemAppearance = SystemAppearanceObserver.shared
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    private var visualStyle: IslandVisualStyle {
        settingsStore.settings.islandVisualStyle
    }

    private var surfaceTone: IslandSurfaceTone {
        systemAppearance.surfaceTone(for: settingsStore.settings.appearanceMode)
    }

    var body: some View {
        let usesDarkForeground = GlideSidePanelLayout.usesDarkForeground(
            visualStyle: visualStyle,
            surfaceTone: surfaceTone,
            reduceTransparency: reduceTransparency,
            backdropIsLight: state.backdropIsLight
        )
        let isAnimating = state.transition.isActive(at: Date.timeIntervalSinceReferenceDate)
        TimelineView(.animation(minimumInterval: 1.0 / 60.0, paused: !isAnimating)) { context in
            let progress = state.transition.progress(at: context.date.timeIntervalSinceReferenceDate)
            GlideSideIslandMorphSlot(
                progress: progress,
                targetSize: state.targetSize,
                anchorSize: state.anchorSize,
                gap: state.gap,
                visualStyle: visualStyle,
                surfaceTone: surfaceTone,
                usesDarkForeground: usesDarkForeground,
                plugin: plugin,
                sessionPhase: session.phase,
                focusRequestID: state.focusRequestID,
                isCollapsing: state.isCollapsing
            )
        }
        .environment(\.islandVisualStyle, visualStyle)
        .environment(\.islandSurfaceTone, surfaceTone)
        .environment(\.colorScheme, usesDarkForeground ? .light : .dark)
    }
}
