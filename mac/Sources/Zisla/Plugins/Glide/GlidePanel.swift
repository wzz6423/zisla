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
                    if voiceOnly {
                        icon("keyboard", "文字", action: plugin.switchToComposer)
                            .foregroundStyle(Color.secondary)
                    } else {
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
        case .working where !voiceOnly || !plugin.listening:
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
        case .idle, .working:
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
                if case .type(let text) = step.action {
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
    struct CursorLayout: Equatable {
        let frame: CGRect
        let tipInView: CGPoint
        let badgeOnLeft: Bool
        let badgeAbove: Bool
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

    static func cursorLayout(tip: CGPoint, screenFrame: CGRect, badgeSize: CGSize) -> CursorLayout {
        let ringHalf: CGFloat = 14
        let badgeOffsetX: CGFloat = 14
        let badgeOffsetY: CGFloat = 16
        let padding: CGFloat = 4
        let badgeWidth = min(220, max(56, badgeSize.width))
        let badgeHeight = max(24, badgeSize.height)

        let badgeOnLeft = (tip.x + badgeOffsetX + badgeWidth + padding) > screenFrame.maxX
        let badgeAbove = (tip.y - badgeOffsetY - badgeHeight - padding) < screenFrame.minY

        let badgeRect = CGRect(
            x: badgeOnLeft ? (tip.x - badgeOffsetX - badgeWidth) : (tip.x + badgeOffsetX),
            y: badgeAbove ? (tip.y + badgeOffsetY) : (tip.y - badgeOffsetY - badgeHeight),
            width: badgeWidth,
            height: badgeHeight
        )
        let ringRect = CGRect(
            x: tip.x - ringHalf,
            y: tip.y - ringHalf,
            width: ringHalf * 2,
            height: ringHalf * 2
        )
        var frame = ringRect.union(badgeRect).insetBy(dx: -padding, dy: -padding)
        let maxX = max(screenFrame.minX, screenFrame.maxX - frame.width)
        let maxY = max(screenFrame.minY, screenFrame.maxY - frame.height)
        frame.origin.x = min(max(frame.origin.x, screenFrame.minX), maxX)
        frame.origin.y = min(max(frame.origin.y, screenFrame.minY), maxY)

        let tipInView = CGPoint(x: tip.x - frame.minX, y: tip.y - frame.minY)
        return CursorLayout(frame: frame, tipInView: tipInView, badgeOnLeft: badgeOnLeft, badgeAbove: badgeAbove)
    }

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

        let labelText = message.trimmingCharacters(in: .whitespacesAndNewlines)
        let displayLabel = labelText.isEmpty ? GlidePlugin.name : labelText
        let font = NSFont.systemFont(ofSize: 11.5, weight: .medium)
        let measuredWidth = ceil((displayLabel as NSString).size(withAttributes: [.font: font]).width)
        let badgeSize = CGSize(width: min(220, max(56, measuredWidth + 34)), height: 26)
        let layout = Self.cursorLayout(tip: tip, screenFrame: screen.frame, badgeSize: badgeSize)
        let symbol = Self.symbol(for: action)

        contentView = NSHostingView(
            rootView: GlideCursorOverlayView(
                layout: layout,
                badgeSize: badgeSize,
                symbol: symbol,
                label: displayLabel,
                showsRing: showsRing
            )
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

    private static func symbol(for action: GlideStep.Action) -> String {
        switch action {
        case .click, .point, .press: "cursorarrow.click"
        case .drag, .draw: "cursorarrow.motionlines"
        case .scroll: "arrow.up.and.down"
        case .type, .fill, .key: "keyboard"
        case .wait: "hourglass"
        case .done: "checkmark"
        }
    }
}

private struct GlideCursorOverlayView: View {
    let layout: GlideMarker.CursorLayout
    let badgeSize: CGSize
    let symbol: String
    let label: String
    let showsRing: Bool

    var body: some View {
        let tipX = layout.tipInView.x
        let tipY = layout.frame.height - layout.tipInView.y
        let badgeCenterX = layout.badgeOnLeft
            ? (tipX - 14 - badgeSize.width / 2)
            : (tipX + 14 + badgeSize.width / 2)
        let badgeCenterY = layout.badgeAbove
            ? (tipY - 16 - badgeSize.height / 2)
            : (tipY + 16 + badgeSize.height / 2)

        ZStack {
            if showsRing {
                Circle()
                    .strokeBorder(Color(red: 0.23, green: 0.51, blue: 0.96).opacity(0.85), lineWidth: 2)
                    .background(Circle().fill(Color(red: 0.23, green: 0.51, blue: 0.96).opacity(0.16)))
                    .frame(width: 24, height: 24)
                    .position(x: tipX, y: tipY)
            }

            HStack(spacing: 5) {
                Image(systemName: symbol)
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(Color(red: 0.56, green: 0.78, blue: 1.0))
                Text(verbatim: label)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            .padding(.horizontal, 9)
            .frame(width: badgeSize.width, height: badgeSize.height, alignment: .leading)
            .background(Color.black.opacity(0.82), in: Capsule())
            .overlay(Capsule().strokeBorder(.white.opacity(0.18), lineWidth: 1))
            .shadow(color: .black.opacity(0.32), radius: 5, x: 0, y: 2)
            .position(x: badgeCenterX, y: badgeCenterY)

            GlidePointerShape()
                .fill(
                    LinearGradient(
                        colors: [
                            Color(red: 0.15, green: 0.39, blue: 0.92),
                            Color(red: 0.23, green: 0.51, blue: 0.96),
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .overlay(GlidePointerShape().stroke(.white, lineWidth: 1.8))
                .frame(width: 18, height: 22)
                .shadow(color: .black.opacity(0.35), radius: 3, x: 0, y: 1.5)
                .position(x: tipX + 9, y: tipY + 11)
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

enum GlideSidePanelLayout {
    static func placement(hasOtherIslandContent: Bool) -> GlideIslandPlacement {
        hasOtherIslandContent ? .leftOfIsland : .inPlace
    }

    static func frame(
        panelSize: CGSize,
        islandFrame: CGRect,
        screenFrame: CGRect,
        gap: CGFloat = 10,
        margin: CGFloat = 12
    ) -> CGRect {
        let width = min(panelSize.width, max(120, screenFrame.width - margin * 2))
        let height = min(panelSize.height, max(56, screenFrame.height - margin * 2))
        let leftX = islandFrame.minX - gap - width
        let rightX = islandFrame.maxX + gap
        let x: CGFloat
        let y: CGFloat
        if leftX >= screenFrame.minX + margin {
            x = leftX
            y = islandFrame.maxY - height
        } else if rightX + width <= screenFrame.maxX - margin {
            x = rightX
            y = islandFrame.maxY - height
        } else {
            x = islandFrame.midX - width / 2
            y = islandFrame.minY - gap - height
        }
        let clampedX = min(max(x, screenFrame.minX + margin), max(screenFrame.minX + margin, screenFrame.maxX - margin - width))
        let clampedY = min(max(y, screenFrame.minY + margin), max(screenFrame.minY + margin, screenFrame.maxY - margin - height))
        return CGRect(x: clampedX, y: clampedY, width: width, height: height).integral
    }
}

@MainActor
final class GlideSidePanelController {
    private(set) var panel: IslandPanel?

    func show(
        plugin: GlidePlugin,
        languageStore: AppLanguageStore,
        frame: CGRect,
        allowsKeyWindow: Bool,
        focusInput: Bool
    ) {
        let hostPanel: IslandPanel
        let created: Bool
        if let existing = panel {
            hostPanel = existing
            created = false
        } else {
            let rootView = AppLanguageEnvironment(
                languageStore: languageStore,
                content: GlideSideIslandContainer(plugin: plugin)
            )
            let hostingView = NSHostingView(rootView: rootView)
            hostingView.sizingOptions = []
            hostPanel = IslandPanel(contentView: hostingView, frame: frame)
            hostPanel.isDynamicIsland = true
            hostPanel.isPinned = true
            hostPanel.avoidsAppActivation = false
            hostPanel.keepsNativeGlassActive = true
            panel = hostPanel
            created = true
        }
        hostPanel.allowsKeyWindow = allowsKeyWindow
        hostPanel.level = IslandPanel.onTopLevel
        if hostPanel.frame != frame {
            hostPanel.setFrame(frame, display: true)
        }
        if created || !hostPanel.isVisible {
            hostPanel.orderFrontRegardless()
        }
        if focusInput && allowsKeyWindow {
            hostPanel.takeKeyboardFocus()
        }
    }

    func hide() {
        guard let panel else { return }
        if panel.isKeyWindow {
            panel.resignKey()
        }
        panel.orderOut(nil)
    }
}

private struct GlideSideIslandContainer: View {
    @ObservedObject var plugin: GlidePlugin

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        GlideIslandView(plugin: plugin, session: plugin.session, voice: plugin.voice, topBarHeight: 34)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(Color.black.opacity(0.92), in: shape)
            .overlay {
                LiquidMetalPerimeterGlow(
                    shape: shape,
                    preset: .silver,
                    lineWidth: 1.4,
                    glowWidth: 2.6,
                    glowRadius: 2.0,
                    glowOpacity: 0.42,
                    innerHighlight: true
                )
            }
            .clipShape(shape)
            .environment(\.colorScheme, .dark)
    }
}
