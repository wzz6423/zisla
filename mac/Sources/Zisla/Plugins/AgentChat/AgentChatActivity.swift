import AppKit
import SwiftUI
import ZislaCore
import ZislaKit

/// Nanobot-inspired live thinking, tool execution trajectory, and compact summary header for Luma and Orbit.
struct AgentChatActivity: View {
    enum Status: Equatable {
        case active
        case done
        case stopped
        case error
    }

    let turn: AgentChatSession.Turn
    let running: AIChatTools.Call?
    var streamingReasoning: String = ""
    var isStreamingAnswer: Bool = false

    @State private var userExpanded: Bool?
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.locale) private var locale

    private var active: Bool { turn.answer == nil && turn.failure == nil }
    private var steps: [AgentChatSession.ActivityStep] {
        Self.effectiveActivities(for: turn, running: running, streamingReasoning: streamingReasoning)
    }

    private var hasFailedStep: Bool { steps.contains { $0.failed } }
    private var status: Status { Self.resolveStatus(turn: turn, hasFailedStep: hasFailedStep) }
    private var isExpanded: Bool { userExpanded ?? (active && !isStreamingAnswer) }
    private var toolCount: Int { steps.filter { $0.kind == .tool }.count }
    private var failedToolCount: Int { steps.filter { $0.kind == .tool && $0.failed }.count }
    private var hasReasoning: Bool { steps.contains { $0.kind == .reasoning } }
    private var hasMutatingTool: Bool {
        steps.contains { $0.kind == .tool && $0.toolName.map(Self.isMutatingTool) == true }
    }

    private var hasBranches: Bool { toolCount > 0 || steps.count > 1 }
    private var activeTool: AIChatTools.Call? {
        running
    }

    private var latestPreview: (id: String, text: String, isReasoning: Bool)? {
        guard let last = steps.last else { return nil }
        if last.kind == .reasoning {
            let preview = Self.compactReasoningPreview(last.text)
            return (last.id, preview.isEmpty ? AppLocalization.string("思考中…", locale: locale) : preview, true)
        }
        let name = last.toolName.map { Self.label($0, locale: locale) } ?? AppLocalization.string("工具调用", locale: locale)
        let detail = last.toolInput.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) } ?? ""
        let text = detail.isEmpty ? name : "\(name) · \(detail)"
        return (last.id, text, false)
    }

    var body: some View {
        if active || !steps.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                headerRow
                if isExpanded, !steps.isEmpty {
                    trajectoryList
                        .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }
            .font(.system(size: 12))
            .animation(reduceMotion ? nil : .easeOut(duration: 0.22), value: isExpanded)
        }
    }

    private var headerRow: some View {
        HStack(spacing: 8) {
            Button {
                let next = !isExpanded
                if reduceMotion {
                    userExpanded = next
                } else {
                    withAnimation(.easeOut(duration: 0.22)) {
                        userExpanded = next
                    }
                }
            } label: {
                HStack(spacing: 7) {
                    TrajectoryMiniGraph(
                        status: status,
                        hasBranches: hasBranches,
                        hasMutatingTool: hasMutatingTool,
                        colorScheme: colorScheme,
                        reduceMotion: reduceMotion
                    )
                    headerLabel
                    if !active && !isExpanded {
                        collapsedSummary
                    }
                    if !steps.isEmpty && !(active && !isExpanded && latestPreview != nil) {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(.secondary.opacity(0.65))
                            .rotationEffect(.degrees(isExpanded ? 90 : 0))
                            .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: isExpanded)
                    }
                }
                .frame(minHeight: 26)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(steps.isEmpty)
            .accessibilityLabel(headerAccessibilityLabel)

            if active && !isExpanded, let latest = latestPreview {
                Rectangle()
                    .fill(Color.secondary.opacity(0.26))
                    .frame(width: 1, height: 12)
                LatestActivityWheel(
                    id: latest.id,
                    text: latest.text,
                    isReasoning: latest.isReasoning,
                    reduceMotion: reduceMotion
                )
            }
        }
    }

    @ViewBuilder
    private var headerLabel: some View {
        if active {
            let text = activeHeaderText
            HStack(spacing: 5) {
                StreamingLabelSheen(
                    text: text,
                    active: true,
                    baseColor: statusColor,
                    colorScheme: colorScheme,
                    reduceMotion: reduceMotion
                )
                .fontWeight(.medium)
                TimelineView(.periodic(from: turn.startedAt, by: 1)) { context in
                    let formatted = Self.formatDuration(max(0, context.date.timeIntervalSince(turn.startedAt)))
                    Text(verbatim: formatted)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .contentTransition(reduceMotion ? .identity : .numericText())
                }
            }
        } else {
            let duration = Self.formatDuration(max(0, (turn.finishedAt ?? Date()).timeIntervalSince(turn.startedAt)))
            Text(verbatim: completedHeaderText(duration: duration))
                .fontWeight(.medium)
                .foregroundStyle(statusColor)
                .monospacedDigit()
        }
    }

    private var collapsedSummary: some View {
        HStack(spacing: 6) {
            if hasReasoning {
                Text(verbatim: AppLocalization.string("思考", locale: locale))
                    .foregroundStyle(.secondary.opacity(0.8))
            }
            if toolCount > 0 {
                Text(verbatim: AppLocalization.format("%ld 项工具", locale: locale, [toolCount]))
                    .foregroundStyle(.secondary.opacity(0.8))
                    .monospacedDigit()
            }
            if failedToolCount > 0 {
                Text(verbatim: AppLocalization.format("%ld 项失败", locale: locale, [failedToolCount]))
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(Color.red.opacity(0.9))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1)
                    .background(Color.red.opacity(0.12), in: Capsule())
            }
        }
        .font(.system(size: 11.5))
    }

    private var trajectoryList: some View {
        let content = VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(steps.enumerated()), id: \.element.id) { index, step in
                let isFirst = index == 0
                let isLast = index == steps.count - 1
                HStack(alignment: .top, spacing: 8) {
                    TrajectoryRailSegment(
                        step: step,
                        isFirst: isFirst,
                        isLast: isLast,
                        isStoppedTail: isLast && status == .stopped,
                        turnActive: active,
                        colorScheme: colorScheme,
                        reduceMotion: reduceMotion
                    )
                    if step.kind == .reasoning {
                        ThoughtRow(
                            step: step,
                            streaming: active && step.finishedAt == nil,
                            colorScheme: colorScheme,
                            reduceMotion: reduceMotion,
                            locale: locale
                        )
                    } else {
                        ToolExecutionRow(
                            step: step,
                            running: active && step.finishedAt == nil,
                            colorScheme: colorScheme,
                            reduceMotion: reduceMotion,
                            locale: locale
                        )
                    }
                }
            }
        }
        .padding(.vertical, 2)

        return Group {
            if steps.count > 6 {
                ScrollView {
                    content
                        .padding(.trailing, 8)
                }
                .thinScrollChrome(softensEdges: true)
                .frame(maxHeight: 320)
            } else {
                content
            }
        }
    }

    private var activeHeaderText: String {
        if let activeTool {
            return AppLocalization.format("正在执行 %@", locale: locale, [Self.label(activeTool.name, locale: locale)])
        }
        if isStreamingAnswer {
            return AppLocalization.string("生成回复中…", locale: locale)
        }
        return AppLocalization.string("思考中…", locale: locale)
    }

    private func completedHeaderText(duration: String) -> String {
        switch status {
        case .stopped:
            return AppLocalization.format("已停止 %@", locale: locale, [duration])
        case .error:
            return AppLocalization.format("执行出错 %@", locale: locale, [duration])
        case .active, .done:
            if toolCount == 0 && hasReasoning {
                return AppLocalization.format("已思考 %@", locale: locale, [duration])
            }
            return AppLocalization.format("已工作 %@", locale: locale, [duration])
        }
    }

    private var headerAccessibilityLabel: String {
        let stateText = active
            ? activeHeaderText
            : completedHeaderText(duration: Self.formatDuration(max(0, (turn.finishedAt ?? Date()).timeIntervalSince(turn.startedAt))))
        guard !steps.isEmpty else { return stateText }
        let toggleText = AppLocalization.string(isExpanded ? "收起过程" : "展开过程", locale: locale)
        return "\(stateText), \(toggleText)"
    }

    private var statusColor: Color {
        switch status {
        case .active:
            return colorScheme == .dark ? .white.opacity(0.85) : .primary.opacity(0.82)
        case .error:
            return Color.red.opacity(0.88)
        case .stopped:
            return Color.orange.opacity(0.9)
        case .done:
            return isExpanded ? .primary.opacity(0.82) : .secondary
        }
    }

    // MARK: - Pure Helpers

    static func resolveStatus(turn: AgentChatSession.Turn, hasFailedStep: Bool) -> Status {
        if turn.failure == .stopped { return .stopped }
        if turn.failure != nil { return .error }
        if turn.answer == nil { return .active }
        return hasFailedStep ? .error : .done
    }

    static func isMutatingTool(_ name: AIChatTools.Name) -> Bool {
        switch name {
        case .operateMac, .createNote, .updateTasks, .updateMemory, .manageMemory, .createBot, .updateBot, .manageSkills:
            true
        case .currentTime, .searchSettings, .listBots, .messageBot:
            false
        }
    }

    static func compactReasoningPreview(_ text: String, maxLength: Int = 140) -> String {
        let lines = text
            .replacingOccurrences(of: "\r\n", with: "\n")
            .split(separator: "\n", omittingEmptySubsequences: true)
            .map { line -> String in
                var s = String(line).trimmingCharacters(in: .whitespaces)
                while let first = s.first, "#>*-`".contains(first) {
                    s.removeFirst()
                    s = s.trimmingCharacters(in: .whitespaces)
                }
                return s
            }
            .filter { !$0.isEmpty }
        let joined = lines.joined(separator: " ")
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard joined.count > maxLength else { return joined }
        return String(joined.prefix(maxLength)).trimmingCharacters(in: .whitespaces) + "…"
    }

    static func formatDuration(_ seconds: TimeInterval, precise: Bool = false) -> String {
        let clamped = max(0, seconds)
        if precise && clamped < 60 {
            if clamped < 10 {
                return String(format: "%.1fs", clamped)
            }
            return "\(Int(clamped.rounded()))s"
        }
        let whole = clamped > 0 && clamped < 1 ? 1 : Int(clamped.rounded())
        if whole < 60 {
            return "\(whole)s"
        }
        let minutes = whole / 60
        let remainder = whole % 60
        return remainder > 0 ? "\(minutes)m \(remainder)s" : "\(minutes)m"
    }

    static func prettyFormattedInput(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let data = trimmed.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data),
              JSONSerialization.isValidJSONObject(object),
              let pretty = try? JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys]),
              let string = String(data: pretty, encoding: .utf8) else {
            return trimmed
        }
        return string
    }

    static func effectiveActivities(
        for turn: AgentChatSession.Turn,
        running: AIChatTools.Call?,
        streamingReasoning: String
    ) -> [AgentChatSession.ActivityStep] {
        var list = turn.activities
        if list.isEmpty && !turn.results.isEmpty {
            list = turn.results.map { result in
                AgentChatSession.ActivityStep(
                    id: result.id,
                    kind: .tool,
                    text: result.output,
                    toolName: result.name,
                    toolInput: result.input,
                    failed: result.failed,
                    startedAt: turn.startedAt,
                    finishedAt: turn.finishedAt ?? turn.startedAt
                )
            }
        }
        if let running, !list.contains(where: { $0.id == running.id }) {
            list.append(AgentChatSession.ActivityStep(
                id: running.id,
                kind: .tool,
                text: "",
                toolName: running.name,
                toolInput: running.input,
                startedAt: Date(),
                finishedAt: nil
            ))
        }
        let trimmedReasoning = streamingReasoning.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedReasoning.isEmpty && !list.contains(where: { $0.kind == .reasoning && $0.finishedAt == nil }) {
            list.append(AgentChatSession.ActivityStep(
                id: "live-reasoning",
                kind: .reasoning,
                text: trimmedReasoning,
                startedAt: turn.startedAt,
                finishedAt: nil
            ))
        }
        return list
    }

    static func label(_ name: AIChatTools.Name, locale: Locale = AppLocalization.currentLanguage.locale) -> String {
        switch name {
        case .currentTime: AppLocalization.string("时间", locale: locale)
        case .searchSettings: AppLocalization.string("搜索设置", locale: locale)
        case .updateTasks: AppLocalization.string("任务清单", locale: locale)
        case .createNote: AppLocalization.string("新建随记", locale: locale)
        case .operateMac: AppLocalization.string("操作电脑", locale: locale)
        case .updateMemory: AppLocalization.string("长期记忆", locale: locale)
        case .manageMemory: AppLocalization.string("管理记忆", locale: locale)
        case .createBot: AppLocalization.string("创建 Bot", locale: locale)
        case .listBots, .updateBot: AppLocalization.string("管理 Bot", locale: locale)
        case .messageBot: AppLocalization.string("协作 Bot", locale: locale)
        case .manageSkills: AppLocalization.string("技能库", locale: locale)
        }
    }

    private static func copyToPasteboard(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    // MARK: - Subcomponents

    private struct TrajectoryMiniGraph: View {
        let status: Status
        let hasBranches: Bool
        let hasMutatingTool: Bool
        let colorScheme: ColorScheme
        let reduceMotion: Bool

        private var width: CGFloat { hasBranches ? 26 : 22 }
        private var cy: CGFloat { hasBranches ? 10.5 : 8 }

        var body: some View {
            if status == .active && !reduceMotion {
                TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { context in
                    draw(time: context.date.timeIntervalSinceReferenceDate)
                }
                .frame(width: width, height: 16)
            } else {
                draw(time: nil)
                    .frame(width: width, height: 16)
            }
        }

        private func draw(time: TimeInterval?) -> some View {
            Canvas { context, _ in
                let isDark = colorScheme == .dark
                let active = status == .active
                let stopped = status == .stopped
                let trunkBase = status == .error
                    ? Color.red.opacity(0.85)
                    : stopped
                    ? Color.orange.opacity(0.88)
                    : (isDark ? Color.white.opacity(0.45) : Color.black.opacity(0.35))
                let accent = status == .error
                    ? Color.red.opacity(0.9)
                    : stopped
                    ? Color.orange.opacity(0.9)
                    : Color.accentColor
                let highlight = isDark ? Color(red: 1, green: 0.95, blue: 0.87) : Color(red: 0.98, green: 0.8, blue: 0.54)
                let halo = isDark ? Color.black.opacity(0.7) : Color.white

                let trunkPath = Path { path in
                    if hasBranches {
                        path.move(to: CGPoint(x: 2.5, y: cy))
                        path.addLine(to: CGPoint(x: stopped ? 21.5 : 23, y: cy))
                    } else {
                        path.move(to: CGPoint(x: 3, y: cy))
                        path.addLine(to: CGPoint(x: stopped ? 18 : 19, y: cy))
                    }
                }
                context.stroke(
                    trunkPath,
                    with: .color(trunkBase.opacity(active ? 0.6 : 0.5)),
                    style: StrokeStyle(lineWidth: 1.4, lineCap: .round)
                )

                let arcPath = Path { path in
                    path.move(to: CGPoint(x: 5.5, y: cy))
                    path.addCurve(
                        to: CGPoint(x: 10.5, y: 4.5),
                        control1: CGPoint(x: 7.5, y: cy),
                        control2: CGPoint(x: 8, y: 4.5)
                    )
                    path.addLine(to: CGPoint(x: 15, y: 4.5))
                    path.addCurve(
                        to: CGPoint(x: 20, y: cy),
                        control1: CGPoint(x: 17.5, y: 4.5),
                        control2: CGPoint(x: 18, y: cy)
                    )
                }
                if hasBranches {
                    context.stroke(
                        arcPath,
                        with: .color(accent.opacity(active ? 0.85 : 0.68)),
                        style: StrokeStyle(lineWidth: 1.35, lineCap: .round)
                    )
                }

                if let time {
                    let phase = CGFloat((time / 1.85).truncatingRemainder(dividingBy: 1.0))
                    let centerX = -4 + (width + 8) * phase
                    let gradient = Gradient(stops: [
                        .init(color: accent.opacity(0), location: 0),
                        .init(color: accent.opacity(0.85), location: 0.35),
                        .init(color: highlight, location: 0.5),
                        .init(color: accent.opacity(0.85), location: 0.65),
                        .init(color: accent.opacity(0), location: 1),
                    ])
                    context.stroke(
                        hasBranches ? arcPath : trunkPath,
                        with: .linearGradient(
                            gradient,
                            startPoint: CGPoint(x: centerX - 7, y: 0),
                            endPoint: CGPoint(x: centerX + 7, y: 0)
                        ),
                        style: StrokeStyle(lineWidth: 1.6, lineCap: .round)
                    )
                }

                let startCenter = CGPoint(x: hasBranches ? 5.5 : 4.5, y: cy)
                let startRect = CGRect(x: startCenter.x - 2, y: startCenter.y - 2, width: 4, height: 4)
                context.fill(Path(ellipseIn: startRect), with: .color(halo))
                context.stroke(Path(ellipseIn: startRect), with: .color(trunkBase), lineWidth: 1.3)

                if hasBranches {
                    let midRect = CGRect(x: 10.75, y: 2.5, width: 4, height: 4)
                    context.fill(Path(ellipseIn: midRect), with: .color(accent))
                } else if hasMutatingTool {
                    let diamond = Path { path in
                        path.move(to: CGPoint(x: 11.5, y: 4.5))
                        path.addLine(to: CGPoint(x: 15, y: 8))
                        path.addLine(to: CGPoint(x: 11.5, y: 11.5))
                        path.addLine(to: CGPoint(x: 8, y: 8))
                        path.closeSubpath()
                    }
                    context.fill(diamond, with: .color(Color.orange))
                } else {
                    let dot = CGRect(x: 9.8, y: 6.3, width: 3.4, height: 3.4)
                    context.fill(Path(ellipseIn: dot), with: .color(trunkBase))
                }

                if stopped {
                    let bar = Path { path in
                        let x: CGFloat = hasBranches ? 22 : 18.5
                        path.move(to: CGPoint(x: x, y: cy - 3.2))
                        path.addLine(to: CGPoint(x: x, y: cy + 3.2))
                    }
                    context.stroke(bar, with: .color(accent), style: StrokeStyle(lineWidth: 1.6, lineCap: .round))
                } else {
                    let endCenter = CGPoint(x: hasBranches ? 20.5 : 18, y: cy)
                    let radius: CGFloat = active ? 2.3 : 2.0
                    if let time {
                        let pulse = CGFloat((time / 2.05).truncatingRemainder(dividingBy: 1.0))
                        let ringR = radius + pulse * 3.8
                        let ringRect = CGRect(x: endCenter.x - ringR, y: endCenter.y - ringR, width: ringR * 2, height: ringR * 2)
                        context.stroke(
                            Path(ellipseIn: ringRect),
                            with: .color(accent.opacity(Double(max(0, (1 - pulse) * 0.55)))),
                            lineWidth: 1.2
                        )
                    }
                    let endRect = CGRect(x: endCenter.x - radius, y: endCenter.y - radius, width: radius * 2, height: radius * 2)
                    context.fill(Path(ellipseIn: endRect), with: .color(active ? accent : trunkBase))
                }
            }
            .accessibilityHidden(true)
        }
    }

    private struct StreamingLabelSheen: View {
        let text: String
        let active: Bool
        let baseColor: Color
        let colorScheme: ColorScheme
        let reduceMotion: Bool

        var body: some View {
            if active && !reduceMotion {
                TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { context in
                    let phase = CGFloat((context.date.timeIntervalSinceReferenceDate / 1.9).truncatingRemainder(dividingBy: 1.0))
                    let start = phase * 1.6 - 0.5
                    Text(verbatim: text)
                        .lineLimit(1)
                        .foregroundStyle(baseColor.opacity(0.68))
                        .overlay {
                            LinearGradient(
                                stops: [
                                    .init(color: .clear, location: max(0, min(1, start))),
                                    .init(color: colorScheme == .dark ? .white.opacity(0.95) : .black.opacity(0.9), location: max(0, min(1, start + 0.2))),
                                    .init(color: .clear, location: max(0, min(1, start + 0.4))),
                                ],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                            .mask(Text(verbatim: text).lineLimit(1))
                        }
                }
            } else {
                Text(verbatim: text)
                    .lineLimit(1)
                    .foregroundStyle(baseColor)
            }
        }
    }

    private struct LatestActivityWheel: View {
        let id: String
        let text: String
        let isReasoning: Bool
        let reduceMotion: Bool

        var body: some View {
            ZStack(alignment: .leading) {
                Text(verbatim: text)
                    .id(id)
                    .font(.system(size: 11.5))
                    .italic(isReasoning)
                    .foregroundStyle(.secondary.opacity(0.85))
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .transition(
                        reduceMotion
                            ? .identity
                            : .asymmetric(
                                insertion: .move(edge: .bottom).combined(with: .opacity),
                                removal: .move(edge: .top).combined(with: .opacity)
                            )
                    )
            }
            .frame(height: 22, alignment: .leading)
            .clipped()
            .mask(
                LinearGradient(
                    stops: [
                        .init(color: .clear, location: 0),
                        .init(color: .black, location: 0.14),
                        .init(color: .black, location: 0.86),
                        .init(color: .clear, location: 1),
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            .animation(reduceMotion ? nil : .timingCurve(0.22, 0.7, 0.26, 1, duration: 0.24), value: id)
            .accessibilityHidden(true)
        }
    }

    private struct TrajectoryRailSegment: View {
        let step: AgentChatSession.ActivityStep
        let isFirst: Bool
        let isLast: Bool
        let isStoppedTail: Bool
        let turnActive: Bool
        let colorScheme: ColorScheme
        let reduceMotion: Bool

        private var isRunning: Bool { turnActive && step.finishedAt == nil }

        var body: some View {
            if isRunning && !reduceMotion {
                TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { context in
                    railCanvas(time: context.date.timeIntervalSinceReferenceDate)
                }
                .frame(width: 18)
                .frame(maxHeight: .infinity)
            } else {
                railCanvas(time: nil)
                    .frame(width: 18)
                    .frame(maxHeight: .infinity)
            }
        }

        private func railCanvas(time: TimeInterval?) -> some View {
            Canvas { context, size in
                let cx = size.width / 2
                let nodeY: CGFloat = 13
                let isDark = colorScheme == .dark
                let trunkColor = isDark ? Color.white.opacity(0.22) : Color.black.opacity(0.18)
                let topY: CGFloat = isFirst ? nodeY - 9 : 0
                let bottomY: CGFloat = isLast ? (isStoppedTail ? nodeY + 10 : nodeY + 9) : size.height

                if bottomY > topY {
                    let rail = Path { path in
                        path.move(to: CGPoint(x: cx, y: topY))
                        path.addLine(to: CGPoint(x: cx, y: bottomY))
                    }
                    context.stroke(
                        rail,
                        with: .linearGradient(
                            Gradient(stops: [
                                .init(color: trunkColor.opacity(isFirst ? 0.2 : 1), location: 0),
                                .init(color: trunkColor, location: 0.25),
                                .init(color: trunkColor, location: 0.8),
                                .init(color: trunkColor.opacity(isLast ? 0.2 : 1), location: 1),
                            ]),
                            startPoint: CGPoint(x: cx, y: topY),
                            endPoint: CGPoint(x: cx, y: bottomY)
                        ),
                        style: StrokeStyle(lineWidth: 1.5, lineCap: .round)
                    )
                }

                let nodeColor: Color
                if step.failed {
                    nodeColor = Color.red.opacity(0.9)
                } else if isRunning {
                    nodeColor = Color.accentColor
                } else if step.kind == .tool, let name = step.toolName, isMutatingTool(name) {
                    nodeColor = Color.orange.opacity(0.88)
                } else {
                    nodeColor = isDark ? Color.white.opacity(0.55) : Color.black.opacity(0.45)
                }

                if let time {
                    let pulse = CGFloat((time / 2.05).truncatingRemainder(dividingBy: 1.0))
                    let ringR: CGFloat = 3.5 + pulse * 4.2
                    let ringRect = CGRect(x: cx - ringR, y: nodeY - ringR, width: ringR * 2, height: ringR * 2)
                    context.stroke(
                        Path(ellipseIn: ringRect),
                        with: .color(nodeColor.opacity(Double(max(0, (1 - pulse) * 0.56)))),
                        lineWidth: 1.25
                    )
                }

                let halo = isDark ? Color.black.opacity(0.85) : Color.white
                if step.kind == .reasoning {
                    let r: CGFloat = 3.1
                    let rect = CGRect(x: cx - r, y: nodeY - r, width: r * 2, height: r * 2)
                    context.fill(Path(ellipseIn: rect), with: .color(halo))
                    context.stroke(Path(ellipseIn: rect), with: .color(nodeColor), lineWidth: 1.45)
                } else if let name = step.toolName, isMutatingTool(name) && !step.failed {
                    let r: CGFloat = 3.9
                    let diamond = Path { path in
                        path.move(to: CGPoint(x: cx, y: nodeY - r))
                        path.addLine(to: CGPoint(x: cx + r, y: nodeY))
                        path.addLine(to: CGPoint(x: cx, y: nodeY + r))
                        path.addLine(to: CGPoint(x: cx - r, y: nodeY))
                        path.closeSubpath()
                    }
                    context.fill(diamond, with: .color(nodeColor))
                } else {
                    let r: CGFloat = step.failed ? 3.3 : 2.8
                    let rect = CGRect(x: cx - r, y: nodeY - r, width: r * 2, height: r * 2)
                    context.fill(Path(ellipseIn: rect), with: .color(nodeColor))
                }

                if isStoppedTail {
                    let bar = Path { path in
                        path.move(to: CGPoint(x: cx - 4.2, y: nodeY + 10))
                        path.addLine(to: CGPoint(x: cx + 4.2, y: nodeY + 10))
                    }
                    context.stroke(bar, with: .color(Color.orange.opacity(0.9)), style: StrokeStyle(lineWidth: 1.75, lineCap: .round))
                }
            }
            .accessibilityHidden(true)
        }
    }

    private struct ThoughtRow: View {
        let step: AgentChatSession.ActivityStep
        let streaming: Bool
        let colorScheme: ColorScheme
        let reduceMotion: Bool
        let locale: Locale
        @State private var open = false

        private var preview: String {
            let trimmed = compactReasoningPreview(step.text)
            if !trimmed.isEmpty { return trimmed }
            return AppLocalization.string(streaming ? "思考中…" : "思考", locale: locale)
        }

        private var expandable: Bool {
            let trimmed = step.text.trimmingCharacters(in: .whitespacesAndNewlines)
            return !trimmed.isEmpty && (trimmed.contains("\n") || trimmed.count > 56)
        }

        var body: some View {
            VStack(alignment: .leading, spacing: 4) {
                Button {
                    guard expandable else { return }
                    if reduceMotion {
                        open.toggle()
                    } else {
                        withAnimation(.easeOut(duration: 0.2)) { open.toggle() }
                    }
                } label: {
                    HStack(spacing: 6) {
                        StreamingLabelSheen(
                            text: preview,
                            active: streaming,
                            baseColor: .secondary.opacity(0.86),
                            colorScheme: colorScheme,
                            reduceMotion: reduceMotion
                        )
                        .italic()
                        .font(.system(size: 12))
                        Spacer(minLength: 4)
                        if let finished = step.finishedAt {
                            Text(verbatim: formatDuration(finished.timeIntervalSince(step.startedAt), precise: true))
                                .font(.system(size: 10.5))
                                .foregroundStyle(.secondary.opacity(0.7))
                                .monospacedDigit()
                        }
                        if expandable {
                            Image(systemName: "chevron.right")
                                .font(.system(size: 9, weight: .medium))
                                .foregroundStyle(.secondary.opacity(0.6))
                                .rotationEffect(.degrees(open ? 90 : 0))
                        }
                    }
                    .frame(minHeight: 26)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(!expandable)

                if open {
                    ScrollView {
                        AgentChatAnswer(answer: step.text)
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(10)
                    }
                    .thinScrollChrome()
                    .frame(maxHeight: 220)
                    .background(
                        Color.primary.opacity(colorScheme == .dark ? 0.04 : 0.03),
                        in: RoundedRectangle(cornerRadius: 8)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(Color.primary.opacity(colorScheme == .dark ? 0.08 : 0.07), lineWidth: 0.75)
                    )
                    .padding(.bottom, 4)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private struct ToolExecutionRow: View {
        let step: AgentChatSession.ActivityStep
        let running: Bool
        let colorScheme: ColorScheme
        let reduceMotion: Bool
        let locale: Locale
        @State private var open = false
        @State private var hovering = false
        @State private var copiedInput = false
        @State private var copiedOutput = false

        private var toolLabel: String {
            step.toolName.map { label($0, locale: locale) } ?? AppLocalization.string("工具调用", locale: locale)
        }

        private var rawInput: String {
            (step.toolInput ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        }

        private var expandable: Bool {
            !running && (!rawInput.isEmpty || !step.text.isEmpty)
        }

        var body: some View {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Button {
                        guard expandable else { return }
                        if reduceMotion {
                            open.toggle()
                        } else {
                            withAnimation(.easeOut(duration: 0.2)) { open.toggle() }
                        }
                    } label: {
                        HStack(spacing: 6) {
                            StreamingLabelSheen(
                                text: toolLabel,
                                active: running,
                                baseColor: step.failed ? Color.red.opacity(0.88) : .primary.opacity(0.82),
                                colorScheme: colorScheme,
                                reduceMotion: reduceMotion
                            )
                            .fontWeight(.medium)
                            if !rawInput.isEmpty {
                                Text(verbatim: rawInput)
                                    .font(.system(size: 11.5, design: .monospaced))
                                    .foregroundStyle(.secondary.opacity(0.82))
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                            }
                            Spacer(minLength: 4)
                            if running {
                                Text(verbatim: AppLocalization.string("执行中", locale: locale))
                                    .font(.system(size: 10, weight: .medium))
                                    .foregroundStyle(Color.accentColor)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 1)
                                    .background(Color.accentColor.opacity(0.12), in: Capsule())
                            } else if step.failed {
                                Text(verbatim: AppLocalization.string("失败", locale: locale))
                                    .font(.system(size: 10, weight: .medium))
                                    .foregroundStyle(Color.red.opacity(0.9))
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 1)
                                    .background(Color.red.opacity(0.12), in: Capsule())
                            }
                            if let finished = step.finishedAt {
                                Text(verbatim: formatDuration(finished.timeIntervalSince(step.startedAt), precise: true))
                                    .font(.system(size: 10.5))
                                    .foregroundStyle(.secondary.opacity(0.7))
                                    .monospacedDigit()
                            }
                        }
                        .frame(minHeight: 26)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(!expandable)

                    if !rawInput.isEmpty && (hovering || open || copiedInput) {
                        Button {
                            copyToPasteboard(rawInput)
                            copiedInput = true
                            Task {
                                try? await Task.sleep(for: .milliseconds(1_200))
                                copiedInput = false
                            }
                        } label: {
                            Image(systemName: copiedInput ? "checkmark" : "doc.on.doc")
                                .font(.system(size: 10))
                                .foregroundStyle(copiedInput ? Color.green : Color.secondary)
                        }
                        .buttonStyle(.plain)
                        .help(AppLocalization.string(copiedInput ? "已复制" : "复制", locale: locale))
                        .accessibilityLabel(AppLocalization.string(copiedInput ? "已复制" : "复制", locale: locale))
                    }

                    if expandable {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 9, weight: .medium))
                            .foregroundStyle(.secondary.opacity(0.6))
                            .rotationEffect(.degrees(open ? 90 : 0))
                    }
                }
                .onHover { hovering = $0 }

                if open {
                    VStack(alignment: .leading, spacing: 0) {
                        if !rawInput.isEmpty {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(verbatim: AppLocalization.string("输入", locale: locale))
                                    .font(.system(size: 10, weight: .medium))
                                    .foregroundStyle(.secondary)
                                Text(verbatim: prettyFormattedInput(rawInput))
                                    .font(.system(size: 11, design: .monospaced))
                                    .foregroundStyle(.primary.opacity(0.84))
                                    .textSelection(.enabled)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 8)
                            .background(Color.primary.opacity(colorScheme == .dark ? 0.045 : 0.03))
                        }

                        if !rawInput.isEmpty && !step.text.isEmpty {
                            Divider().opacity(0.5)
                        }

                        if !step.text.isEmpty {
                            VStack(alignment: .leading, spacing: 4) {
                                HStack {
                                    Text(verbatim: AppLocalization.string(step.failed ? "失败" : "输出", locale: locale))
                                        .font(.system(size: 10, weight: .medium))
                                        .foregroundStyle(step.failed ? Color.red.opacity(0.88) : Color.secondary)
                                    Spacer()
                                    Button {
                                        copyToPasteboard(step.text)
                                        copiedOutput = true
                                        Task {
                                            try? await Task.sleep(for: .milliseconds(1_200))
                                            copiedOutput = false
                                        }
                                    } label: {
                                        Label(
                                            AppLocalization.string(copiedOutput ? "已复制" : "复制", locale: locale),
                                            systemImage: copiedOutput ? "checkmark" : "doc.on.doc"
                                        )
                                        .font(.system(size: 10))
                                    }
                                    .buttonStyle(.borderless)
                                    .foregroundStyle(copiedOutput ? Color.green : Color.secondary)
                                }
                                ScrollView {
                                    Text(verbatim: step.text)
                                        .font(.system(size: 11, design: .monospaced))
                                        .foregroundStyle(step.failed ? Color.red.opacity(0.88) : Color.primary.opacity(0.78))
                                        .textSelection(.enabled)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                }
                                .thinScrollChrome()
                                .frame(maxHeight: 190)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 8)
                        }
                    }
                    .background(
                        Color.primary.opacity(colorScheme == .dark ? 0.03 : 0.02),
                        in: RoundedRectangle(cornerRadius: 10)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 10)
                            .stroke(Color.primary.opacity(colorScheme == .dark ? 0.1 : 0.08), lineWidth: 0.75)
                    )
                    .padding(.bottom, 4)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
