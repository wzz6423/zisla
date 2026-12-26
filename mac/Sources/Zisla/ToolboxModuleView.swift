import AppKit
import ZislaCore
import ZislaKit
import SwiftUI

struct ToolboxModuleView: View {
    @Environment(\.islandControlStyle) private var controlStyle
    @ObservedObject var model: AppModel
    @ObservedObject private var pomodoro: PomodoroService
    @ObservedObject private var immediateCleanup: ImmediateCleanupController

    private enum Metrics {
        static func controlHeight(for style: IslandControlStyle) -> CGFloat {
            style == .skeuomorphic ? 48 : 40
        }

        static func contentHeight(for style: IslandControlStyle) -> CGFloat {
            style == .skeuomorphic ? 160 : 136
        }
    }

    init(model: AppModel) {
        _model = ObservedObject(wrappedValue: model)
        _pomodoro = ObservedObject(wrappedValue: model.pomodoro)
        _immediateCleanup = ObservedObject(wrappedValue: model.immediateCleanup)
    }

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            timerPanel
            toolActions
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private var timerPanel: some View {
        ToolboxTimerPanel(service: pomodoro)
            .frame(height: Metrics.contentHeight(for: controlStyle))
    }

    private var toolActions: some View {
        VStack(spacing: 8) {
            toolTogglesRow

            HStack(spacing: 8) {
                let rowHeight = Metrics.controlHeight(for: controlStyle)
                let keyShape = RoundedRectangle(cornerRadius: 8, style: .continuous)
                if controlStyle == .skeuomorphic {
                    LuminousActionCard(
                        title: AppLocalization.text("清理屏幕"),
                        symbol: "rectangle.dashed",
                        shape: keyShape,
                        accentColor: .zislaInfo,
                        isActive: model.screenCleaning.isScreenCleaning,
                        height: rowHeight,
                        iconAnimation: .screenWipe,
                        usesPureWhiteIdleIcon: true
                    ) {
                        model.startScreenCleaning(from: NSEvent.mouseLocation)
                    }
                    .help(AppLocalization.text("全屏黑色遮罩；点击中央「退出清屏」按钮或任意处退出"))

                    let isKeyboardCleaning = model.screenCleaning.isKeyboardCleaning
                    LuminousActionCard(
                        title: isKeyboardCleaning ? AppLocalization.text("结束清洁") : AppLocalization.text("清理键盘"),
                        symbol: "keyboard",
                        shape: keyShape,
                        accentColor: Color.zislaWarning,
                        isActive: isKeyboardCleaning,
                        height: rowHeight,
                        iconAnimation: .keyboardSweep,
                        usesPureWhiteIdleIcon: true
                    ) {
                        if isKeyboardCleaning {
                            model.screenCleaning.endKeyboardCleaning()
                        } else {
                            model.startKeyboardCleaning()
                        }
                    }
                    .help(
                        isKeyboardCleaning
                            ? AppLocalization.text("恢复键盘输入")
                            : AppLocalization.text("吞掉键盘输入；再次点击结束")
                    )
                } else {
                    Button {
                        model.startScreenCleaning(from: NSEvent.mouseLocation)
                    } label: {
                        Label(AppLocalization.text("清理屏幕"), systemImage: "rectangle.dashed")
                            .font(.system(size: 11, weight: .semibold))
                            .frame(maxWidth: .infinity)
                            .frame(height: rowHeight)
                            .contentShape(keyShape)
                            .background {
                                keyShape.fill(Color.fillCard)
                            }
                    }
                    .buttonStyle(IslandPlainButtonStyle())
                    .clipShape(keyShape)
                    .help(AppLocalization.text("全屏黑色遮罩；点击中央「退出清屏」按钮或任意处退出"))

                    let isKeyboardCleaning = model.screenCleaning.isKeyboardCleaning
                    Button {
                        if isKeyboardCleaning {
                            model.screenCleaning.endKeyboardCleaning()
                        } else {
                            model.startKeyboardCleaning()
                        }
                    } label: {
                        Label(
                            isKeyboardCleaning ? AppLocalization.text("结束清洁") : AppLocalization.text("清理键盘"),
                            systemImage: "keyboard"
                        )
                        .font(.system(size: 11, weight: .semibold))
                        .frame(maxWidth: .infinity)
                        .frame(height: rowHeight)
                        .contentShape(keyShape)
                        .background {
                            keyShape.fill(Color.fillCard)
                        }
                    }
                    .buttonStyle(IslandPlainButtonStyle())
                    .clipShape(keyShape)
                    .help(
                        isKeyboardCleaning
                            ? AppLocalization.text("恢复键盘输入")
                            : AppLocalization.text("吞掉键盘输入；再次点击结束")
                    )
                }
            }

            HStack(spacing: 8) {
                ToolShortcutButton(
                    title: AppLocalization.text("提词器"),
                    symbol: "text.viewfinder",
                    help: AppLocalization.text("打开提词器"),
                    accentColor: .zislaInfo,
                    iconAnimation: .teleprompterScroll
                ) {
                    model.presentTeleprompter()
                }

                ToolShortcutButton(
                    title: AppLocalization.text("镜子"),
                    symbol: "camera.viewfinder",
                    help: AppLocalization.text("打开摄像头镜子"),
                    accentColor: .indigo,
                    iconAnimation: .mirrorReflect
                ) {
                    model.presentMirror()
                }

                ToolShortcutButton(
                    title: AppLocalization.text("清理垃圾"),
                    symbol: "arrow.3.trianglepath",
                    help: AppLocalization.text("立即清理"),
                    accentColor: Color.zislaSuccess,
                    rotatesIconOnHover: true,
                    iconAnimation: .broomSweep,
                    usesPureWhiteIdleIcon: true
                ) {
                    immediateCleanup.start(settings: model.settingsStore.settings)
                }
                .disabled(immediateCleanup.isRunning || !ImmediateCleanupController.canCleanNow(settings: model.settingsStore.settings))

                ToolShortcutButton(
                    title: AppLocalization.text("废纸篓"),
                    symbol: "trash",
                    help: AppLocalization.text("清空废纸篓（不可撤销，会先确认）"),
                    accentColor: Color.zislaWarning,
                    iconAnimation: .trashDump,
                    usesPureWhiteIdleIcon: true,
                    bottomTrailingRadius: IslandSurfaceGeometry.moduleOuterBottomCornerRadius
                ) {
                    model.emptyTrash()
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .top)
    }

    static let maximumDurationSeconds = Int.max / 2

    static func durationSeconds(hours: Int, minutes: Int, seconds: Int) -> Int {
        let (hourSeconds, hourOverflow) = max(0, hours).multipliedReportingOverflow(by: 3_600)
        let (minuteSeconds, minuteOverflow) = max(0, minutes).multipliedReportingOverflow(by: 60)
        let (hourAndMinutes, hourAndMinutesOverflow) = hourSeconds.addingReportingOverflow(minuteSeconds)
        let (totalSeconds, totalOverflow) = hourAndMinutes.addingReportingOverflow(max(0, seconds))
        guard !hourOverflow, !minuteOverflow, !hourAndMinutesOverflow, !totalOverflow else {
            return maximumDurationSeconds
        }
        return min(maximumDurationSeconds, max(1, totalSeconds))
    }

    private var toolTogglesRow: some View {
        HStack(spacing: 8) {
            if controlStyle == .skeuomorphic {
                MechanicalPowerSwitch(
                    title: AppLocalization.text(model.powerAssertions.isChangingDisplayAwake ? "正在处理…" : "保持亮屏"),
                    isOn: model.powerAssertions.keepDisplayAwake,
                    isEnabled: !model.powerAssertions.isChangingDisplayAwake,
                    height: Metrics.controlHeight(for: controlStyle)
                ) {
                    let target = !model.powerAssertions.keepDisplayAwake
                    await model.powerAssertions.setKeepDisplayAwakeIncludingLidClose(target)
                    return model.powerAssertions.keepDisplayAwake == target
                }
                .help(AppLocalization.text("包括合盖时保持亮屏。需要管理员授权。保持亮屏开启时退出 zisla，系统仍禁止休眠。重开 zisla 后，先开启再关闭保持亮屏，即可恢复正常休眠。"))
            } else {
                ToolToggleButton(
                    title: AppLocalization.text(model.powerAssertions.isChangingDisplayAwake ? "正在处理…" : "保持亮屏"),
                    symbol: ToolboxReminder.displayAwakeSymbol,
                    isOn: model.powerAssertions.keepDisplayAwake,
                    help: AppLocalization.text("包括合盖时保持亮屏。需要管理员授权。保持亮屏开启时退出 zisla，系统仍禁止休眠。重开 zisla 后，先开启再关闭保持亮屏，即可恢复正常休眠。"),
                    isDisabled: model.powerAssertions.isChangingDisplayAwake
                ) {
                    Task {
                        await model.powerAssertions.setKeepDisplayAwakeIncludingLidClose(!model.powerAssertions.keepDisplayAwake)
                    }
                }
            }

            ToolToggleButton(
                title: AppLocalization.text("防止空闲休眠"),
                symbol: ToolboxReminder.preventIdleSleepSymbol,
                isOn: model.powerAssertions.preventIdleSystemSleep,
                help: AppLocalization.text("防止用户闲置导致系统休眠；合盖、低电量或用户主动休眠仍会让 Mac 进入睡眠")
            ) {
                model.powerAssertions.setPreventIdleSystemSleep(!model.powerAssertions.preventIdleSystemSleep)
            }

            if model.powerAssertions.timedIdleSleepPreventionEnabled || model.powerAssertions.timedIdleSleepDeadline != nil {
                TimedIdleSleepControl(controller: model.powerAssertions)
            }
        }
    }

    private struct TimedIdleSleepControl: View {
        @Environment(\.islandControlStyle) private var controlStyle
        @ObservedObject var controller: PowerAssertionController
        @Environment(\.locale) private var locale
        @State private var showsDurationPicker = false
        @State private var isStarting = false
        @State private var startFailed = false

        var body: some View {
            if let deadline = controller.timedIdleSleepDeadline {
                let cancel = AppLocalization.text("取消限时亮屏防休眠")
                let cardShape = RoundedRectangle(cornerRadius: 8, style: .continuous)
                HStack(spacing: 6) {
                    TimelineView(.periodic(from: .now, by: 1)) { _ in
                        let remaining = max(.zero, ContinuousClock.now.duration(to: deadline))
                        let seconds = remaining.components.seconds + (remaining.components.attoseconds > 0 ? 1 : 0)
                        let pattern: Duration.TimeFormatStyle.Pattern = seconds >= 3_600 ? .hourMinuteSecond : .minuteSecond
                        let time = Duration.seconds(seconds).formatted(.time(pattern: pattern).locale(locale))
                        Text(AppLocalization.text("剩余 %@", time))
                            .font(.system(size: 10, weight: .semibold))
                            .monospacedDigit()
                            .fitsSingleLine()
                    }

                    IconButton(symbol: "xmark", help: cancel, size: .compact) {
                        Task { await controller.cancelTimedIdleSleepPrevention() }
                    }
                    .accessibilityLabel(cancel)
                    .disabled(controller.isChangingDisplayAwake)
                }
                .padding(.horizontal, controlStyle == .skeuomorphic ? 8 : 0)
                .frame(maxWidth: .infinity)
                .frame(height: Metrics.controlHeight(for: controlStyle))
                .background(Color.accentColor.opacity(0.2), in: cardShape)
                .clipShape(cardShape)
            } else {
                let title = AppLocalization.text("限时亮屏防休眠")
                ToolToggleButton(title: title, symbol: "timer", isOn: false, help: title, isDisabled: controller.isChangingDisplayAwake) {
                    startFailed = false
                    showsDurationPicker.toggle()
                }
                .popover(isPresented: $showsDurationPicker, arrowEdge: .top) {
                    VStack(alignment: .leading, spacing: 8) {
                        DurationIntervalControl(
                            interval: .constant(PowerAssertionController.timedIdleSleepDefaultDuration),
                            identifierPrefix: "toolbox.timedIdleSleep"
                        ) { duration in
                            guard !isStarting, !controller.isChangingDisplayAwake else { return }
                            isStarting = true
                            startFailed = false
                            Task {
                                defer { isStarting = false }
                                if await controller.startTimedIdleSleepPrevention(for: duration) {
                                    showsDurationPicker = false
                                } else {
                                    startFailed = true
                                }
                            }
                        }
                        .disabled(isStarting || controller.isChangingDisplayAwake)
                        if startFailed {
                            AppLocalizedText("无法开启限时亮屏防休眠，请重试。")
                                .font(.system(size: 11))
                                .foregroundStyle(.red)
                        }
                    }
                    .padding(12)
                }
            }
        }
    }

    private struct ToolToggleButton: View {
        @Environment(\.islandControlStyle) private var controlStyle
        let title: String
        let symbol: String
        let isOn: Bool
        let help: String
        let isDisabled: Bool
        let action: () -> Void

        init(
            title: String,
            symbol: String,
            isOn: Bool,
            help: String,
            isDisabled: Bool = false,
            action: @escaping () -> Void
        ) {
            self.title = title
            self.symbol = symbol
            self.isOn = isOn
            self.help = help
            self.isDisabled = isDisabled
            self.action = action
        }

        @ViewBuilder
        var body: some View {
            if controlStyle == .skeuomorphic {
                LuminousToggleCard(
                    title: title,
                    symbol: symbol,
                    isOn: isOn,
                    isDisabled: isDisabled,
                    accentColor: .accentColor,
                    height: Metrics.controlHeight(for: controlStyle),
                    action: action
                )
                .help(help)
            } else {
                Button(action: action) {
                    Label(title, systemImage: symbol)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(
                            isDisabled
                                ? Color.secondary.opacity(0.5)
                                : (isOn ? Color.primary : Color.secondary)
                        )
                        .fitsSingleLine()
                        .frame(maxWidth: .infinity)
                        .frame(height: Metrics.controlHeight(for: controlStyle))
                        .background {
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(isOn ? Color.accentColor.opacity(0.2) : Color.fillControl)
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
                .buttonStyle(IslandPlainButtonStyle())
                .disabled(isDisabled)
                .help(help)
            }
        }
    }

    private struct ToolShortcutButton: View {
        @Environment(\.islandControlStyle) private var controlStyle
        let title: String
        let symbol: String
        let help: String
        let accentColor: Color
        let rotatesIconOnHover: Bool
        let iconAnimation: MechanicalActionIconKind?
        let usesPureWhiteIdleIcon: Bool
        let bottomTrailingRadius: CGFloat
        let action: () -> Void

        init(
            title: String,
            symbol: String,
            help: String,
            accentColor: Color = .accentColor,
            rotatesIconOnHover: Bool = false,
            iconAnimation: MechanicalActionIconKind? = nil,
            usesPureWhiteIdleIcon: Bool = false,
            bottomTrailingRadius: CGFloat = IslandSurfaceGeometry.moduleInnerCornerRadius,
            action: @escaping () -> Void
        ) {
            self.title = title
            self.symbol = symbol
            self.help = help
            self.accentColor = accentColor
            self.rotatesIconOnHover = rotatesIconOnHover
            self.iconAnimation = iconAnimation
            self.usesPureWhiteIdleIcon = usesPureWhiteIdleIcon
            self.bottomTrailingRadius = bottomTrailingRadius
            self.action = action
        }

        private var shape: UnevenRoundedRectangle {
            IslandSurfaceGeometry.moduleContentShape(bottomTrailingRadius: bottomTrailingRadius)
        }

        @ViewBuilder
        var body: some View {
            if controlStyle == .skeuomorphic {
                LuminousActionCard(
                    title: title,
                    symbol: symbol,
                    shape: shape,
                    accentColor: accentColor,
                    height: Metrics.controlHeight(for: controlStyle),
                    rotatesIconOnHover: rotatesIconOnHover,
                    iconAnimation: iconAnimation,
                    usesPureWhiteIdleIcon: usesPureWhiteIdleIcon,
                    action: action
                )
                .accessibilityLabel(title)
                .help(help)
            } else {
                Button(action: action) {
                    Label(title, systemImage: symbol)
                        .font(.system(size: 11, weight: .semibold))
                        .fitsSingleLine()
                        .frame(maxWidth: .infinity)
                        .frame(height: Metrics.controlHeight(for: controlStyle))
                        .contentShape(shape)
                        .background {
                            shape.fill(Color.fillCard)
                        }
                }
                .buttonStyle(IslandPlainButtonStyle())
                .clipShape(shape)
                .accessibilityLabel(title)
                .help(help)
            }
        }
    }
}

struct ToolboxTimerPanel: View {
    @ObservedObject var service: PomodoroService

    var body: some View {
        TimerList(service: service)
            .thinScrollChrome(softensEdges: true)
            .accessibilityIdentifier("toolbox.timers")
            .frame(width: 236)
            .overlay(alignment: .topTrailing) {
                IconButton(symbol: "plus", help: AppLocalization.text("添加计时器"), size: .compact) {
                    service.addCountdown()
                }
                .accessibilityLabel(AppLocalization.text("添加计时器"))
                .accessibilityIdentifier("toolbox.addTimer")
                .padding(.trailing, service.countdowns.count > 1
                    ? NSScroller.scrollerWidth(for: .mini, scrollerStyle: .legacy) : 0)
                .padding(6)
            }
    }

    private struct TimerList: NSViewRepresentable {
        @ObservedObject var service: PomodoroService

        func makeNSView(context: Context) -> NSScrollView {
            let scroll = NSScrollView()
            scroll.contentView = TimerClipView()
            scroll.drawsBackground = false
            scroll.horizontalScrollElasticity = .none
            ThinScrollChrome.apply(to: scroll, softensEdges: true)
            let hosting = NSHostingView(rootView: rows(environment: context.environment))
            hosting.translatesAutoresizingMaskIntoConstraints = false
            scroll.documentView = hosting
            hosting.widthAnchor.constraint(equalTo: scroll.contentView.widthAnchor).isActive = true
            return scroll
        }

        func updateNSView(_ scroll: NSScrollView, context: Context) {
            let hosting = scroll.documentView as! NSHostingView<AnyView>
            hosting.rootView = rows(environment: context.environment)
        }

        private func rows(environment: EnvironmentValues) -> AnyView {
            let timerIDs: [UUID?] = [nil] + service.countdowns.map { $0.id }
            return AnyView(VStack(spacing: 6) {
                ForEach(Array(stride(from: 0, to: timerIDs.count, by: 2)), id: \.self) { index in
                    HStack(spacing: 6) {
                        ForEach(timerIDs[index..<min(index + 2, timerIDs.count)], id: \.self) { timerID in
                            ToolboxTimerCard(service: service, timerID: timerID, compact: timerIDs.count > 1)
                        }
                    }
                }
            }
            .environment(\.colorScheme, environment.colorScheme)
            .environment(\.islandControlStyle, environment.islandControlStyle)
            .environment(\.locale, environment.locale)
            .environment(\.layoutDirection, environment.layoutDirection))
        }
    }

    private final class TimerClipView: NSClipView {
        override var frame: NSRect {
            didSet {
                synchronizeDocumentWidth()
            }
        }

        private func synchronizeDocumentWidth() {
            // Autohiding changes the clip width after SwiftUI has laid out the timer cards.
            if let documentView, documentView.frame.width != bounds.width {
                documentView.setFrameSize(NSSize(width: bounds.width, height: documentView.frame.height))
            }
        }
    }
}

struct ToolboxTimerCard: View {
    @Environment(\.islandControlStyle) private var controlStyle
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject var service: PomodoroService
    let timerID: UUID?
    let compact: Bool
    @State private var isDurationPickerPresented = false
    @State private var isEditingName = false
    @State private var draftName = ""
    @FocusState private var nameIsFocused: Bool

    private var countdown: CountdownTimer? { service.countdowns.first { $0.id == timerID } }
    private var engine: PomodoroEngine { countdown?.engine ?? service.engine }
    private var clock: String { countdown?.displayClock ?? service.displayClock }
    private var name: String { countdown?.name ?? service.name }
    private var title: String { name.isEmpty ? AppLocalization.text(timerID == nil ? engine.mode.title : "计时器") : name }
    private var toggleTitle: String { AppLocalization.text(engine.phase == .running ? "暂停" : engine.phase == .paused ? "继续" : "开始") }
    private var identifier: String { timerID?.uuidString ?? "pomodoro" }
    private var shape: UnevenRoundedRectangle {
        IslandSurfaceGeometry.moduleContentShape(
            bottomLeadingRadius: compact ? IslandSurfaceGeometry.moduleInnerCornerRadius : IslandSurfaceGeometry.moduleOuterBottomCornerRadius
        )
    }

    @ViewBuilder
    var body: some View {
        if controlStyle == .skeuomorphic {
            mechanicalTimer
        } else {
            flatTimer
        }
    }

    private var flatTimer: some View {
        VStack(alignment: .leading, spacing: 0) {
            nameField
                .padding(.trailing, 24)
            Spacer(minLength: 0)
            durationDisplay
                .frame(maxWidth: .infinity, alignment: .center)
            Spacer(minLength: 0)
            if compact {
                controls
                    .frame(maxWidth: .infinity, minHeight: 40)
            } else {
                HStack(spacing: 8) {
                    Button(action: toggle) {
                        Image(systemName: engine.phase == .running ? "pause.fill" : "play.fill")
                            .font(.system(size: 11, weight: .semibold))
                            .frame(maxWidth: .infinity)
                            .frame(height: 40)
                            .contentShape(Rectangle())
                            .background {
                                IslandSurfaceGeometry.moduleContentShape(
                                    bottomLeadingRadius: IslandSurfaceGeometry.nestedBottomCornerRadius(inset: 10)
                                )
                                .fill(Color.fillCard)
                            }
                    }
                    .buttonStyle(IslandPlainButtonStyle())
                    .clipShape(IslandSurfaceGeometry.moduleContentShape(
                        bottomLeadingRadius: IslandSurfaceGeometry.nestedBottomCornerRadius(inset: 10)
                    ))
                    .help(toggleTitle)
                    .accessibilityLabel(toggleTitle)
                    .accessibilityIdentifier("toolbox.toggleTimer.\(identifier)")
                    Button(action: cancel) {
                        Text(AppLocalization.text("取消"))
                            .font(.system(size: 11, weight: .semibold))
                            .frame(maxWidth: .infinity)
                            .frame(height: 40)
                            .contentShape(Rectangle())
                            .background {
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(Color.fillControl)
                            }
                    }
                    .buttonStyle(IslandPlainButtonStyle())
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .help(AppLocalization.text("取消"))
                    .accessibilityIdentifier("toolbox.cancelTimer.\(identifier)")
                }
            }
        }
        .padding(compact ? 8 : 10)
        .frame(maxWidth: .infinity)
        .frame(height: 136)
        .background(Color.fillCard)
        .clipShape(shape)
        .overlay { shape.strokeBorder(Color.strokeCard, lineWidth: 1) }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("toolbox.timer.\(identifier)")
        .onReceive(service.$name) { _ in
            if timerID == nil { isEditingName = false }
        }
    }

    private var dialDuration: TimeInterval {
        engine.phase == .idle ? currentDuration : max(0, engine.remaining())
    }

    private var mechanicalClockDisplay: some View {
        let readout = Text(clock)
            .font(.system(size: compact ? 22 : 28, weight: .light, design: .rounded))
            .foregroundStyle(.primary)
            .monospacedDigit()
            .contentTransition(.numericText(countsDown: engine.phase == .running))
            .animation(reduceMotion ? nil : .snappy(duration: 0.22), value: clock)
            .lineLimit(1)
            .minimumScaleFactor(0.45)
            .frame(maxWidth: .infinity)
            .accessibilityIdentifier("toolbox.timerClock.\(identifier)")
        return Group {
            if engine.phase == .idle {
                Button { isDurationPickerPresented.toggle() } label: {
                    readout
                }
                .buttonStyle(IslandPlainButtonStyle())
                .help(AppLocalization.text("设置时长"))
                .popover(isPresented: $isDurationPickerPresented, arrowEdge: .top) {
                    HStack(spacing: 8) {
                        durationInput("小时", value: durationHours)
                        Text(AppLocalization.text("小时")).foregroundStyle(.secondary)
                        durationInput("分钟", value: durationMinutes)
                        Text(AppLocalization.text("分")).foregroundStyle(.secondary)
                        durationInput("秒", value: durationSeconds)
                        Text(AppLocalization.text("秒")).foregroundStyle(.secondary)
                    }
                    .padding(12)
                }
            } else {
                readout
            }
        }
    }

    private var mechanicalTimer: some View {
        VStack(alignment: .leading, spacing: 6) {
            nameField
                .padding(.trailing, 24)
            mechanicalClockDisplay
            MechanicalTimerDial(duration: dialDuration, isEditable: engine.phase == .idle) { duration in
                applyDuration(duration)
            }
            .frame(height: compact ? 32 : 38)
            .accessibilityIdentifier("toolbox.timerDial.\(identifier)")
            Spacer(minLength: 2)
            mechanicalTimerControls
        }
        .padding(compact ? 8 : 10)
        .frame(maxWidth: .infinity)
        .frame(height: 160)
        .background(Color.fillCard)
        .clipShape(shape)
        .overlay { shape.strokeBorder(Color.strokeCard, lineWidth: 1) }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("toolbox.timer.\(identifier)")
        .onReceive(service.$name) { _ in
            if timerID == nil { isEditingName = false }
        }
    }

    @ViewBuilder
    private var mechanicalTimerControls: some View {
        let startIconColor: Color = engine.phase == .running ? Color.zislaWarning : Color.zislaSuccess
        if compact {
            let buttonShape = RoundedRectangle(cornerRadius: 8, style: .continuous)
            // The compact card has 99 points inside its padding. Leave two whole 47-point buttons at 1x.
            HStack(spacing: 5) {
                Button(action: toggle) {
                    Image(systemName: engine.phase == .running ? "pause.fill" : "play.fill")
                        .foregroundStyle(startIconColor)
                        .font(.system(size: 10, weight: .semibold))
                        .frame(maxWidth: .infinity)
                        .frame(height: 28)
                        .contentShape(buttonShape)
                        .background(Color.fillControl, in: buttonShape)
                }
                .buttonStyle(IslandPlainButtonStyle())
                .clipShape(buttonShape)
                .help(toggleTitle)
                .accessibilityLabel(toggleTitle)
                .accessibilityIdentifier("toolbox.toggleTimer.\(identifier)")

                Button(action: cancel) {
                    Image(systemName: "xmark")
                        .foregroundStyle(Color.zislaError)
                        .font(.system(size: 10, weight: .semibold))
                        .frame(maxWidth: .infinity)
                        .frame(height: 28)
                        .contentShape(buttonShape)
                        .background(Color.fillControl, in: buttonShape)
                }
                .buttonStyle(IslandPlainButtonStyle())
                .clipShape(buttonShape)
                .help(AppLocalization.text("取消"))
                .accessibilityLabel(AppLocalization.text("取消"))
                .accessibilityIdentifier("toolbox.cancelTimer.\(identifier)")
            }
        } else {
            let showsCancel = engine.phase != .idle
            let leftShape = IslandSurfaceGeometry.moduleContentShape(
                bottomLeadingRadius: IslandSurfaceGeometry.nestedBottomCornerRadius(inset: 10),
                bottomTrailingRadius: IslandSurfaceGeometry.moduleInnerCornerRadius
            )
            let rightShape = RoundedRectangle(cornerRadius: 8, style: .continuous)
            HStack(spacing: 8) {
                Button(action: toggle) {
                    HStack(spacing: 4) {
                        Image(systemName: engine.phase == .running ? "pause.fill" : "play.fill")
                            .foregroundStyle(startIconColor)
                        Text(toggleTitle)
                    }
                    .font(.system(size: 11, weight: .semibold))
                    .frame(maxWidth: .infinity)
                    .frame(height: 30)
                    .contentShape(leftShape)
                    .background(Color.fillControl, in: leftShape)
                }
                .buttonStyle(IslandPlainButtonStyle())
                .clipShape(leftShape)
                .help(toggleTitle)
                .accessibilityLabel(toggleTitle)
                .accessibilityIdentifier("toolbox.toggleTimer.\(identifier)")

                if showsCancel {
                    Button(action: cancel) {
                        HStack(spacing: 4) {
                            Image(systemName: "xmark")
                                .font(.system(size: 9.5, weight: .bold))
                                .foregroundStyle(Color.zislaError)
                            Text(AppLocalization.text("取消"))
                        }
                        .font(.system(size: 11, weight: .semibold))
                        .frame(maxWidth: .infinity)
                        .frame(height: 30)
                        .contentShape(rightShape)
                        .background(Color.fillControl, in: rightShape)
                    }
                    .buttonStyle(IslandPlainButtonStyle())
                    .clipShape(rightShape)
                    .help(AppLocalization.text("取消"))
                    .accessibilityLabel(AppLocalization.text("取消"))
                    .accessibilityIdentifier("toolbox.cancelTimer.\(identifier)")
                }
            }
        }
    }

    @ViewBuilder
    private var nameField: some View {
        if isEditingName {
            TextField(AppLocalization.text("计时器名称"), text: $draftName)
                .textFieldStyle(.plain)
                .font(.system(size: 12, weight: .semibold))
                .focused($nameIsFocused)
                .onSubmit(commitName)
                .onExitCommand { isEditingName = false }
                .onChange(of: nameIsFocused) { _, focused in
                    if !focused && isEditingName { commitName() }
                }
                .accessibilityIdentifier("toolbox.timerName.\(identifier)")
        } else {
            Button {
                draftName = name
                isEditingName = true
                nameIsFocused = true
            } label: {
                Text(title)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(IslandPlainButtonStyle())
            .help(AppLocalization.text("计时器名称"))
            .accessibilityIdentifier("toolbox.renameTimer.\(identifier)")
        }
    }

    private func commitName() {
        if let timerID { service.renameCountdown(id: timerID, name: draftName) }
        else { service.setName(draftName) }
        isEditingName = false
    }

    private var controls: some View {
        HStack(spacing: 2) {
            IconButton(symbol: engine.phase == .running ? "pause.fill" : "play.fill", help: toggleTitle, size: .compact, action: toggle)
                .accessibilityLabel(toggleTitle)
                .accessibilityIdentifier("toolbox.toggleTimer.\(identifier)")
            IconButton(symbol: "xmark", help: AppLocalization.text("取消"), size: .compact, action: cancel)
                .accessibilityLabel(AppLocalization.text("取消"))
                .accessibilityIdentifier("toolbox.cancelTimer.\(identifier)")
        }
    }

    private func toggle() {
        if let timerID { service.toggleCountdown(id: timerID) }
        else { service.toggleStartPause() }
    }

    private func cancel() {
        if let timerID { service.cancelCountdown(id: timerID) }
        else { service.reset() }
    }

    @ViewBuilder
    private var durationDisplay: some View {
        if engine.phase == .idle {
            Button { isDurationPickerPresented.toggle() } label: {
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    timeText
                    if !compact {
                        Image(systemName: "chevron.down")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .buttonStyle(IslandPlainButtonStyle(addsSurface: true))
            .help(AppLocalization.text("设置时长"))
            .popover(isPresented: $isDurationPickerPresented, arrowEdge: .top) {
                HStack(spacing: 8) {
                    durationInput("小时", value: durationHours)
                    Text(AppLocalization.text("小时")).foregroundStyle(.secondary)
                    durationInput("分钟", value: durationMinutes)
                    Text(AppLocalization.text("分")).foregroundStyle(.secondary)
                    durationInput("秒", value: durationSeconds)
                    Text(AppLocalization.text("秒")).foregroundStyle(.secondary)
                }
                .padding(12)
            }
        } else { timeText }
    }

    private var timeText: some View {
        Text(clock)
            .font(.system(size: 26, weight: .bold, design: .rounded))
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .foregroundStyle(.primary)
            .accessibilityLabel(clock)
            .accessibilityIdentifier("toolbox.timerClock.\(identifier)")
    }

    private var currentDuration: TimeInterval {
        let seconds = engine.mode == .focus
            ? engine.focusDuration
            : engine.restDuration
        return max(1, seconds)
    }

    private var durationHours: Binding<Int> {
        Binding(
            get: { Int(currentDuration) / 3_600 },
            set: {
                setDuration(
                    hours: $0,
                    minutes: durationMinutes.wrappedValue,
                    seconds: durationSeconds.wrappedValue
                )
            }
        )
    }

    private var durationMinutes: Binding<Int> {
        Binding(
            get: { Int(currentDuration / 60) % 60 },
            set: {
                setDuration(
                    hours: durationHours.wrappedValue,
                    minutes: $0,
                    seconds: durationSeconds.wrappedValue
                )
            }
        )
    }

    private var durationSeconds: Binding<Int> {
        Binding(
            get: { Int(currentDuration) % 60 },
            set: {
                setDuration(
                    hours: durationHours.wrappedValue,
                    minutes: durationMinutes.wrappedValue,
                    seconds: $0
                )
            }
        )
    }

    private func durationInput(_ title: String, value: Binding<Int>) -> some View {
        TextField(AppLocalization.text(title), value: value, format: .number)
            .textFieldStyle(.roundedBorder)
            .multilineTextAlignment(.trailing)
            .frame(width: 44)
    }

    private func setDuration(hours: Int, minutes: Int, seconds: Int) {
        let duration = TimeInterval(ToolboxModuleView.durationSeconds(
            hours: hours,
            minutes: minutes,
            seconds: seconds
        ))
        applyDuration(duration)
    }

    private func applyDuration(_ duration: TimeInterval) {
        guard engine.phase == .idle else { return }
        if let timerID {
            service.setCountdownDuration(id: timerID, duration: duration)
        } else if engine.mode == .focus {
            service.setFocusDuration(duration)
        } else {
            service.setRestDuration(duration)
        }
    }

}
