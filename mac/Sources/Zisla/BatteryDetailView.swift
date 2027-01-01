import SwiftUI
import ZislaKit

struct LocalPowerFlowPresentation: Equatable {
    enum Mode: Equatable {
        case pluggedIn
        case onBattery
    }

    enum BatteryRoute: Equatable {
        case charging
        case supplying
        case idle
        case unavailable
    }

    enum Topology: Equatable {
        case batteryToMac
        case adapterSplit
        case adapterAndBatteryMerge
        case adapterToMac

        var height: CGFloat {
            switch self {
            case .adapterSplit, .adapterAndBatteryMerge: 176
            case .batteryToMac, .adapterToMac: 96
            }
        }
    }

    let mode: Mode
    let topology: Topology
    let inputWatts: Double?
    let inputIsRated: Bool
    let batteryWatts: Double?
    let systemWatts: Double?
    let batteryRoute: BatteryRoute

    var branchWatts: (upper: Double?, lower: Double?) {
        switch topology {
        case .adapterSplit: (batteryWatts, systemWatts)
        case .adapterAndBatteryMerge: (inputIsRated ? nil : inputWatts, batteryWatts)
        case .batteryToMac, .adapterToMac: (nil, nil)
        }
    }

    var upperFraction: Double {
        guard let upper = branchWatts.upper, let lower = branchWatts.lower, upper + lower > 0 else {
            return 0.5
        }
        return min(max(upper / (upper + lower), 0.35), 0.65)
    }

    init(battery: BatterySnapshot) {
        if battery.isPluggedIn {
            mode = .pluggedIn
            inputWatts = battery.adapterWatts ?? battery.adapterRatedWatts
            inputIsRated = battery.adapterWatts == nil && battery.adapterRatedWatts != nil
            systemWatts = battery.systemPowerWatts

            if let flow = battery.batteryFlowWatts {
                batteryWatts = abs(flow)
                if abs(flow) < 0.05 {
                    batteryRoute = .idle
                    topology = .adapterToMac
                } else {
                    batteryRoute = flow > 0 ? .charging : .supplying
                    topology = flow > 0 ? .adapterSplit : .adapterAndBatteryMerge
                }
            } else if battery.isCharging, let power = battery.powerWatts {
                batteryWatts = power
                batteryRoute = .charging
                topology = .adapterSplit
            } else {
                batteryWatts = nil
                batteryRoute = .unavailable
                topology = .adapterToMac
            }
        } else {
            mode = .onBattery
            topology = .batteryToMac
            let power = battery.systemPowerWatts
            inputWatts = power
            inputIsRated = false
            batteryWatts = nil
            systemWatts = power
            batteryRoute = .supplying
        }
    }
}

struct BatteryHistoryPresentation: Equatable {
    let text: String?

    init(
        battery: BatterySnapshot,
        lastUnpluggedAt: Date?,
        now: Date,
        locale: Locale = BatteryLocalization.defaultLocale
    ) {
        guard !battery.isCharging, !battery.isPluggedIn else {
            text = nil
            return
        }

        text = BatteryLocalization.historyText(
            lastUnpluggedAt: lastUnpluggedAt,
            now: now,
            locale: locale
        )
    }

    static func durationText(
        from start: Date,
        to end: Date,
        locale: Locale = BatteryLocalization.defaultLocale
    ) -> String {
        BatteryLocalization.durationText(from: start, to: end, locale: locale)
    }

    static func durationText(
        forMinutes minutes: Int,
        locale: Locale = BatteryLocalization.defaultLocale
    ) -> String {
        BatteryLocalization.durationText(forMinutes: minutes, locale: locale)
    }
}

struct PowerFlowMotion {
    let topology: LocalPowerFlowPresentation.Topology
    let layoutDirection: LayoutDirection
    let isInViewport: Bool
    let reduceMotion: Bool

    var isEnabled: Bool { isInViewport && !reduceMotion }
    var branchScaleX: CGFloat { topology == .adapterAndBatteryMerge ? -1 : 1 }

    func sweepDirection(watts: Double?) -> CGFloat? {
        guard isEnabled, let watts, watts.isFinite, watts > 0 else { return nil }
        // The merge lanes are flipped after clipping, so reverse the sweep in their local space.
        return layoutDirection == .rightToLeft ? -branchScaleX : branchScaleX
    }

    static func isVisible(size: CGSize, in viewport: CGRect?) -> Bool {
        guard let viewport else { return false }
        return !CGRect(origin: .zero, size: size).intersection(viewport).isEmpty
    }
}

private struct LocalPowerFlowView: View {
    let battery: BatterySnapshot
    private let presentation: LocalPowerFlowPresentation
    @Environment(\.locale) private var locale
    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isInViewport = false

    init(battery: BatterySnapshot) {
        self.battery = battery
        presentation = LocalPowerFlowPresentation(battery: battery)
    }

    private var motion: PowerFlowMotion {
        PowerFlowMotion(topology: presentation.topology, layoutDirection: layoutDirection,
                        isInViewport: isInViewport, reduceMotion: reduceMotion)
    }

    var body: some View {
        ZStack {
            switch presentation.topology {
            case .batteryToMac:
                onBatteryFlow
            case .adapterSplit:
                chargingSplitFlow
            case .adapterAndBatteryMerge:
                batteryAssistFlow
            case .adapterToMac:
                adapterPassThroughFlow
            }
        }
        .frame(height: presentation.topology.height)
        .animation(ZislaMotion.surfaceResize, value: presentation.topology)
        .animation(ZislaMotion.surfaceResize, value: presentation.upperFraction)
        .transaction { transaction in
            if !motion.isEnabled {
                transaction.animation = nil
                transaction.disablesAnimations = true
            }
        }
        .background {
            if !reduceMotion {
                Color.clear.onGeometryChange(for: Bool.self) { proxy in
                    PowerFlowMotion.isVisible(size: proxy.size, in: proxy.bounds(of: .scrollView(axis: .vertical)))
                } action: { isInViewport = $0 }
                    .onDisappear { isInViewport = false }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityText)
    }

    private var chargingSplitFlow: some View {
        let chargingBranchFraction = presentation.upperFraction
        return HStack(spacing: 8) {
            endpointNode(
                symbol: "powerplug.fill",
                value: wattsText(presentation.inputWatts, wholeIfExact: true),
                caption: adapterInputTitle,
                tint: .zislaWarning
            )
            .frame(width: 84)

            ZStack {
                branchLane(
                    .upper,
                    tint: .zislaWarning,
                    endTint: batteryRouteTint,
                    upperFraction: chargingBranchFraction
                )
                branchLane(
                    .lower,
                    tint: .zislaWarning,
                    endTint: .zislaInfo,
                    upperFraction: chargingBranchFraction
                )

                GeometryReader { proxy in
                    routeLabel(
                        watts: presentation.batteryWatts,
                        title: batteryRouteTitle
                    )
                    .position(
                        x: proxy.size.width / 2,
                        y: proxy.size.height * chargingBranchFraction / 2
                    )
                    routeLabel(
                        watts: presentation.systemWatts,
                        title: localized("系统使用")
                    )
                    .position(
                        x: proxy.size.width / 2,
                        y: proxy.size.height * (1 + chargingBranchFraction) / 2
                    )
                }
            }

            GeometryReader { proxy in
                let availableHeight = proxy.size.height - 8
                let upperHeight = availableHeight * chargingBranchFraction
                VStack(spacing: 8) {
                    endpointNode(
                        symbol: battery.symbolName,
                        value: "\(battery.percentInt)%",
                        caption: batteryRouteTitle,
                        tint: batteryRouteTint
                    )
                    .frame(height: upperHeight)
                    endpointNode(
                        symbol: "laptopcomputer",
                        value: nil,
                        caption: localized("本机 Mac"),
                        tint: .zislaInfo
                    )
                    .frame(height: availableHeight - upperHeight)
                }
            }
            .frame(width: 88)
        }
    }

    private var batteryAssistFlow: some View {
        let assistInputFraction = presentation.upperFraction
        return HStack(spacing: 8) {
            GeometryReader { proxy in
                let availableHeight = proxy.size.height - 8
                let upperHeight = availableHeight * assistInputFraction
                VStack(spacing: 8) {
                    endpointNode(
                        symbol: "powerplug.fill",
                        value: wattsText(presentation.inputWatts, wholeIfExact: true),
                        caption: adapterInputTitle,
                        tint: .zislaWarning
                    )
                    .frame(height: upperHeight)
                    endpointNode(
                        symbol: battery.symbolName,
                        value: "\(battery.percentInt)%",
                        caption: localized("电池供电"),
                        tint: .zislaWarning
                    )
                    .frame(height: availableHeight - upperHeight)
                }
            }
            .frame(width: 88)

            ZStack {
                branchLane(
                    .upper,
                    tint: .zislaInfo,
                    endTint: .zislaWarning,
                    upperFraction: assistInputFraction
                )
                branchLane(
                    .lower,
                    tint: .zislaInfo,
                    endTint: .zislaWarning,
                    upperFraction: assistInputFraction
                )

                GeometryReader { proxy in
                    routeLabel(
                        watts: presentation.inputWatts,
                        title: adapterInputTitle
                    )
                    .position(
                        x: proxy.size.width / 2,
                        y: proxy.size.height * assistInputFraction / 2
                    )
                    routeLabel(
                        watts: presentation.batteryWatts,
                        title: localized("电池供电")
                    )
                    .position(
                        x: proxy.size.width / 2,
                        y: proxy.size.height * (1 + assistInputFraction) / 2
                    )
                }
            }

            endpointNode(
                symbol: "laptopcomputer",
                value: wattsText(presentation.systemWatts),
                caption: localized("系统使用"),
                tint: .zislaInfo
            )
            .frame(width: 84)
        }
    }

    private var adapterPassThroughFlow: some View {
        HStack(spacing: 8) {
            endpointNode(
                symbol: "powerplug.fill",
                value: wattsText(presentation.inputWatts, wholeIfExact: true),
                caption: adapterInputTitle,
                tint: .zislaWarning
            )
            .frame(width: 84)

            simpleRouteLane(
                watts: presentation.systemWatts,
                title: localized("系统使用"),
                startTint: presentation.systemWatts == nil ? .secondary : .zislaWarning,
                endTint: presentation.systemWatts == nil ? .secondary : .zislaInfo
            )

            endpointNode(
                symbol: "laptopcomputer",
                value: nil,
                caption: localized("本机 Mac"),
                tint: .zislaInfo
            )
            .frame(width: 84)
        }
    }

    private var onBatteryFlow: some View {
        HStack(spacing: 8) {
            endpointNode(
                symbol: battery.symbolName,
                value: "\(battery.percentInt)%",
                caption: localized("电池供电"),
                tint: batteryLevelTint
            )
            .frame(width: 84)

            simpleRouteLane(
                watts: presentation.systemWatts,
                title: localized("电池供电"),
                startTint: .zislaWarning,
                endTint: .zislaInfo
            )

            endpointNode(
                symbol: "laptopcomputer",
                value: nil,
                caption: localized("本机 Mac"),
                tint: .zislaInfo
            )
            .frame(width: 84)
        }
    }

    private func simpleRouteLane(
        watts: Double?,
        title: String,
        startTint: Color,
        endTint: Color
    ) -> some View {
        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
        return ZStack {
            routeFill(watts: watts, startTint: startTint, endTint: endTint)
                .clipShape(shape)
            shape.strokeBorder(Color.strokeCard, lineWidth: 0.5)
            routeLabel(watts: watts, title: title)
        }
    }

    private func endpointNode(
        symbol: String,
        value: String?,
        caption: String,
        tint: Color
    ) -> some View {
        VStack(spacing: 5) {
            Image(systemName: symbol)
                .font(.system(size: 22, weight: .medium))
                .foregroundStyle(tint)
                .frame(height: 24)
            if let value {
                Text(value)
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .modifier(IslandReadingMotion(value: value))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            Text(caption)
                .font(.system(size: 9, weight: .medium))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .padding(.horizontal, 6)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.fillCard)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(Color.strokeCard, lineWidth: 0.5)
        }
    }

    private func routeLabel(watts: Double?, title: String) -> some View {
        VStack(spacing: 2) {
            Text(wattsText(watts))
                .font(.system(size: 15, weight: .bold, design: .rounded))
                .monospacedDigit()
                .modifier(IslandReadingMotion(value: watts))
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            Text(title)
                .font(.system(size: 9, weight: .medium))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .padding(.horizontal, 8)
    }

    private func branchLane(
        _ lane: PowerBranchLaneShape.Lane,
        tint: Color,
        endTint: Color,
        upperFraction: Double
    ) -> some View {
        let shape = PowerBranchLaneShape(lane: lane, upperFraction: upperFraction)
        let watts = lane == .upper ? presentation.branchWatts.upper : presentation.branchWatts.lower
        return routeFill(watts: watts, startTint: tint, endTint: endTint)
            .clipShape(shape)
            .overlay { shape.stroke(Color.strokeCard, lineWidth: 0.5) }
            .scaleEffect(x: motion.branchScaleX, y: 1)
    }

    private func routeFill(watts: Double?, startTint: Color, endTint: Color) -> some View {
        let direction = motion.sweepDirection(watts: watts)
        return TimelineView(.animation(minimumInterval: 1.0 / 24, paused: direction == nil)) { timeline in
            PowerFlowFill(startTint: startTint, endTint: endTint, direction: direction,
                          time: timeline.date.timeIntervalSinceReferenceDate)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var batteryRouteTitle: String {
        switch presentation.batteryRoute {
        case .charging: localized("充入电池")
        case .supplying: localized("电池供电")
        case .idle: localized("电池未参与")
        case .unavailable: localized("电池功率")
        }
    }

    private var adapterInputTitle: String {
        localized(presentation.inputIsRated ? "充电器额定" : "充电器输入")
    }

    private var batteryRouteTint: Color {
        switch presentation.batteryRoute {
        case .charging: .zislaSuccess
        case .supplying: .zislaWarning
        case .idle: .secondary
        case .unavailable: batteryLevelTint
        }
    }

    private var batteryLevelTint: Color {
        if battery.level < 0.15 { return .zislaError }
        if battery.level < 0.30 { return .zislaWarning }
        return .zislaSuccess
    }

    private func wattsText(_ watts: Double?, wholeIfExact: Bool = false) -> String {
        guard let watts else { return "-- W" }
        if wholeIfExact, abs(watts.rounded() - watts) < 0.15 {
            return BatteryLocalization.number("%.0f W", locale: locale, watts)
        }
        if abs(watts) < 10 {
            return BatteryLocalization.number("%.2f W", locale: locale, watts)
        }
        return BatteryLocalization.number("%.1f W", locale: locale, watts)
    }

    private var accessibilityText: String {
        let mac = localized("本机 Mac")
        let localBattery = localized("本机电池")
        let systemLoad = localized("系统使用")
        let percent = "\(battery.percentInt)%"
        switch presentation.topology {
        case .batteryToMac:
            return "\(mac), \(localized("电池供电")) \(percent), \(systemLoad) \(wattsText(presentation.systemWatts))"
        case .adapterSplit:
            return "\(mac), \(adapterInputTitle) \(wattsText(presentation.inputWatts)), \(localBattery) \(percent), \(batteryRouteTitle) \(wattsText(presentation.batteryWatts)), \(systemLoad) \(wattsText(presentation.systemWatts))"
        case .adapterAndBatteryMerge:
            return "\(mac), \(adapterInputTitle) \(wattsText(presentation.inputWatts)), \(localized("电池供电")) \(percent) \(wattsText(presentation.batteryWatts)), \(systemLoad) \(wattsText(presentation.systemWatts))"
        case .adapterToMac:
            return "\(mac), \(adapterInputTitle) \(wattsText(presentation.inputWatts)), \(localBattery) \(percent), \(batteryRouteTitle), \(systemLoad) \(wattsText(presentation.systemWatts))"
        }
    }

    private func localized(_ key: String) -> String {
        BatteryLocalization.string(key, locale: locale)
    }
}

struct PowerFlowFill: View {
    let startTint: Color
    let endTint: Color
    let direction: CGFloat?
    let time: TimeInterval

    var body: some View {
        LinearGradient(colors: [startTint, endTint], startPoint: .leading, endPoint: .trailing)
            .opacity(0.32)
            .overlay {
                if let direction {
                    Canvas { context, size in
                        let phase = (time / 3.2).truncatingRemainder(dividingBy: 1)
                        let offset = direction * phase * size.width
                        context.fill(Path(CGRect(origin: .zero, size: size)), with: .linearGradient(
                            Gradient(colors: [endTint, startTint, endTint]),
                            startPoint: CGPoint(x: offset, y: 0),
                            endPoint: CGPoint(x: offset + size.width, y: 0), options: .repeat
                        ))
                    }
                    .opacity(0.21)
                }
            }
    }
}

struct PowerBranchLaneShape: Shape {
    enum Lane {
        case upper
        case lower
    }

    let lane: Lane
    var upperFraction: Double

    var layoutDirectionBehavior: LayoutDirectionBehavior { .mirrors }

    var animatableData: Double {
        get { upperFraction }
        set { upperFraction = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let radius = min(8, rect.width * 0.08)
        let gap = min(28, rect.height * 0.18)
        let splitY = rect.minY + rect.height * min(max(upperFraction, 0.35), 0.65)
        let upperBottom = splitY - gap / 2
        let lowerTop = splitY + gap / 2
        let junctionX = rect.minX + rect.width * 0.18
        var path = Path()

        switch lane {
        case .upper:
            path.move(to: CGPoint(x: rect.minX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX - radius, y: rect.minY))
            path.addQuadCurve(
                to: CGPoint(x: rect.maxX, y: rect.minY + radius),
                control: CGPoint(x: rect.maxX, y: rect.minY)
            )
            path.addLine(to: CGPoint(x: rect.maxX, y: upperBottom - radius))
            path.addQuadCurve(
                to: CGPoint(x: rect.maxX - radius, y: upperBottom),
                control: CGPoint(x: rect.maxX, y: upperBottom)
            )
            path.addCurve(
                to: CGPoint(x: junctionX, y: splitY),
                control1: CGPoint(x: rect.minX + rect.width * 0.62, y: upperBottom),
                control2: CGPoint(x: rect.minX + rect.width * 0.36, y: splitY)
            )
            path.addLine(to: CGPoint(x: rect.minX, y: splitY))
            path.closeSubpath()
        case .lower:
            path.move(to: CGPoint(x: rect.minX, y: splitY))
            path.addLine(to: CGPoint(x: junctionX, y: splitY))
            path.addCurve(
                to: CGPoint(x: rect.maxX - radius, y: lowerTop),
                control1: CGPoint(x: rect.minX + rect.width * 0.36, y: splitY),
                control2: CGPoint(x: rect.minX + rect.width * 0.62, y: lowerTop)
            )
            path.addQuadCurve(
                to: CGPoint(x: rect.maxX, y: lowerTop + radius),
                control: CGPoint(x: rect.maxX, y: lowerTop)
            )
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - radius))
            path.addQuadCurve(
                to: CGPoint(x: rect.maxX - radius, y: rect.maxY),
                control: CGPoint(x: rect.maxX, y: rect.maxY)
            )
            path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
            path.closeSubpath()
        }
        return path
    }
}

struct BatteryTrendPresentation {
    let samples: [BatteryTrendSample]
    let powerSamples: [BatteryTrendSample]
    let powerScale: Double

    init(samples: [BatteryTrendSample]) {
        self.samples = samples
        powerSamples = Array(samples.reversed().prefix { $0.systemPowerWatts != nil }.reversed())
        powerScale = max(1, powerSamples.compactMap(\.systemPowerWatts).max() ?? 0)
    }

    var levels: [Double] { samples.map(\.level) }
    var powerLevels: [Double] { powerSamples.compactMap(\.systemPowerWatts).map { $0 / powerScale } }
}

struct BatteryDetailView: View {
    @ObservedObject var batteryMonitor: BatteryMonitor
    @ObservedObject var networkMonitor: NetworkBatteryMonitor
    @ObservedObject var bluetoothControls: BluetoothAudioControlService
    let onTransientMessage: (String) -> Void

    @Environment(\.locale) private var locale

    init(
        batteryMonitor: BatteryMonitor,
        networkMonitor: NetworkBatteryMonitor,
        bluetoothControls: BluetoothAudioControlService = BluetoothAudioControlService(),
        onTransientMessage: @escaping (String) -> Void
    ) {
        _batteryMonitor = ObservedObject(wrappedValue: batteryMonitor)
        _networkMonitor = ObservedObject(wrappedValue: networkMonitor)
        _bluetoothControls = ObservedObject(wrappedValue: bluetoothControls)
        self.onTransientMessage = onTransientMessage
    }

    private var deviceCardShape: UnevenRoundedRectangle {
        IslandSurfaceGeometry.moduleContentShape(
            cornerRadius: IslandSurfaceGeometry.nestedBottomCornerRadius(
                inset: IslandSurfaceGeometry.moduleInset
            )
        )
    }

    var body: some View {
        VStack(spacing: 12) {
            if let battery = batteryMonitor.snapshot {
                localBatterySection(battery)
            } else {
                noLocalBatterySection
            }
            SignificantEnergyView()
            deviceSection
        }
        .onAppear {
            batteryMonitor.refresh()
            networkMonitor.refresh()
        }
    }

    func localBatterySection(_ battery: BatterySnapshot) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            localBatteryHeader(battery, locale: locale) {
                BatteryPowerModeButton(
                    isPluggedIn: battery.isPluggedIn,
                    isLowPowerMode: battery.isLowPowerMode
                )
            } chargingAction: {
                BatteryChargeToFullButton(batteryMonitor: batteryMonitor, onTransientMessage: onTransientMessage)
            }

            LocalPowerFlowView(battery: battery)
            HStack(alignment: .top, spacing: 12) {
                trendColumn(battery)
                    .frame(maxWidth: .infinity, alignment: .top)
                metricGrid(battery)
                    .frame(width: 250)
            }
            .fixedSize(horizontal: false, vertical: true)

            if let minutes = battery.timeRemainingMinutes {
                overviewRow(
                    symbol: "clock",
                    label: localized(battery.isCharging ? "距离充满" : "预计可用"),
                    value: timeRemainingText(minutes)
                )
                .padding(.horizontal, 2)
            }
        }
    }

    /// Separates live controllers from layout so constrained rendering never changes system power policy.
    func localBatteryHeader<PowerMode: View, ChargingAction: View>(
        _ battery: BatterySnapshot,
        locale: Locale,
        @ViewBuilder powerMode: () -> PowerMode,
        @ViewBuilder chargingAction: () -> ChargingAction
    ) -> some View {
        HStack {
            Label(BatteryLocalization.string("本机电池", locale: locale), systemImage: "laptopcomputer")
                .font(.system(size: 12, weight: .semibold))
                .fitsSingleLine()
            powerMode()
            Spacer(minLength: 8)
            batteryHistoryView(for: battery)
            chargingAction()
            Text(BatteryLocalization.summaryStatusText(battery, locale: locale))
                .font(.system(size: 9, weight: .medium))
                .fitsSingleLine()
                .foregroundStyle(.secondary)
            HStack(spacing: 4) {
                Image(systemName: battery.symbolName)
                    .foregroundStyle(Self.batteryLevelTint(battery.level, isLowPowerMode: battery.isLowPowerMode))
                Text("\(battery.percentInt)%")
                    .monospacedDigit()
            }
            .font(.system(size: 10, weight: .semibold, design: .rounded))
            if battery.isLowPowerMode {
                Image(systemName: "leaf.fill")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(Color.zislaSuccess)
                    .help(BatteryLocalization.string("低电量模式已开启", locale: locale))
            }
        }
    }

    private func trendColumn(_ battery: BatterySnapshot) -> some View {
        let trend = BatteryTrendPresentation(samples: batteryMonitor.trendSamples)
        return VStack(spacing: 10) {
            trendChart(
                title: localized("电量"),
                value: "\(battery.percentInt)%",
                values: trend.levels,
                tint: Self.batteryLevelTint(battery.level, isLowPowerMode: battery.isLowPowerMode)
            )
            trendChart(
                title: localized("本机功率"),
                value: battery.systemPowerWatts.map { BatteryLocalization.number("%.1f W", locale: locale, $0) } ?? "--",
                values: trend.powerLevels,
                tint: .zislaWarning
            )
        }
    }

    func trendChart(
        title: String,
        value: String,
        values: [Double],
        tint: Color
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Text(title)
                    .font(.system(size: 12, weight: .semibold))
                    .fitsSingleLine()
                Spacer(minLength: 4)
                Text(value)
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .foregroundStyle(tint)
                    .monospacedDigit()
                    .fitsSingleLine()
            }
            MultiLineWaveform(series: [WaveSeries(samples: values, color: tint)], height: 40)
        }
        .padding(10)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Color.fillCard)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Color.strokeCard, lineWidth: 0.5)
        }
    }

    @ViewBuilder
    private func batteryHistoryView(for battery: BatterySnapshot) -> some View {
        if !battery.isCharging,
           !battery.isPluggedIn,
           batteryMonitor.lastUnpluggedAt != nil {
            TimelineView(.periodic(from: .now, by: 60)) { context in
                let presentation = BatteryHistoryPresentation(
                    battery: battery,
                    lastUnpluggedAt: batteryMonitor.lastUnpluggedAt,
                    now: context.date,
                    locale: locale
                )
                if let text = presentation.text {
                    Text(text)
                        .font(.system(size: 8, weight: .medium))
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .layoutPriority(1)
                }
            }
        }
    }

    private func metricGrid(_ battery: BatterySnapshot) -> some View {
        VStack(spacing: 8) {
            metricTile(
                title: localized("健康度"),
                value: battery.healthPercent.map { "\($0)%" } ?? "--",
                symbol: "heart.fill",
                tint: battery.healthPercent.map(healthTint) ?? .secondary
            )
            metricTile(
                title: localized("循环次数"),
                value: battery.cycleCount.map(String.init) ?? "--",
                symbol: "arrow.triangle.2.circlepath"
            )
            metricTile(
                title: localized("温度"),
                value: battery.temperatureCelsius.map {
                    BatteryLocalization.number("%.1f°C", locale: locale, $0)
                } ?? "--",
                symbol: "thermometer.medium"
            )
            metricTile(
                title: localized("最大容量"),
                value: battery.maxCapacityMAh.map { "\($0) mAh" } ?? "--",
                symbol: "battery.100percent"
            )
            metricTile(
                title: localized("设计容量"),
                value: battery.designCapacityMAh.map { "\($0) mAh" } ?? "--",
                symbol: "ruler"
            )
            metricTile(
                title: localized("当前电量"),
                value: battery.currentCapacityMAh.map { "\($0) mAh" } ?? "--",
                symbol: "battery.50percent"
            )
            metricTile(
                title: localized("电流"),
                value: battery.currentMilliamps.map {
                    BatteryLocalization.number("%.2f A", locale: locale, $0 / 1_000)
                } ?? "--",
                symbol: "waveform.path.ecg"
            )
            metricTile(
                title: localized("电压"),
                value: battery.voltageVolts.map {
                    BatteryLocalization.number("%.2f V", locale: locale, $0)
                } ?? "--",
                symbol: "bolt.circle"
            )
            metricTile(
                title: localized("充电器额定"),
                value: battery.adapterRatedWatts.map {
                    BatteryLocalization.number("%.0f W", locale: locale, $0)
                } ?? "--",
                symbol: "powerplug.fill"
            )
        }
        .padding(8)
        .background(Color.fillCard.opacity(0.5))
        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .strokeBorder(Color.strokeCard.opacity(0.5), lineWidth: 0.5)
        }
    }

    private func metricTile(
        title: String,
        value: String,
        symbol: String,
        tint: Color = .primary
    ) -> some View {
        HStack(spacing: 4) {
            Label(title, systemImage: symbol)
                .font(.system(size: 9, weight: .medium))
                .foregroundStyle(.secondary)
                .fitsSingleLine()
            Spacer(minLength: 4)
            Text(value)
                .font(.system(size: 9, weight: .semibold, design: .rounded))
                .foregroundStyle(tint)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.78)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title)，\(value)")
    }

    private var deviceSection: some View {
        let devices = networkMonitor.devices

        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label(localized("设备电量"), systemImage: "rectangle.stack.badge.person.crop")
                    .font(.system(size: 12, weight: .semibold))
                Spacer()
                if networkMonitor.isScanning {
                    ProgressView()
                        .controlSize(.mini)
                        .frame(width: 24, height: 24)
                } else {
                    Button {
                        networkMonitor.refresh()
                        bluetoothControls.refreshDevices(networkMonitor.devices)
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 11, weight: .semibold))
                            .skeuomorphicSymbolMotion("arrow.clockwise")
                            .frame(width: 24, height: 24)
                            .contentShape(Rectangle())
                            .skeuomorphicHoverGroup()
                    }
                    .buttonStyle(.plain)
                    .help(localized("刷新设备电量"))
                    .accessibilityLabel(localized("刷新设备电量"))
                }
            }

            if devices.isEmpty {
                ContentUnavailableView {
                    Label(localized("未发现其他设备"), systemImage: "battery.0percent")
                } description: {
                    Text(localized("当前没有 macOS 可读取的蓝牙设备或已信任的 Apple 移动设备"))
                }
                .frame(maxWidth: .infinity, minHeight: 112)
            } else if devices.count == 1 {
                deviceRow(devices[0])
                    .background(Color.fillCard)
                    .clipShape(deviceCardShape)
                    .overlay {
                        deviceCardShape
                            .strokeBorder(Color.strokeCard, lineWidth: 0.5)
                    }
            } else {
                VStack(spacing: 8) {
                    LazyVGrid(
                        columns: [
                            GridItem(.flexible(), spacing: 8),
                            GridItem(.flexible(), spacing: 8)
                        ],
                        spacing: 8
                    ) {
                        ForEach(pairedDevices(from: devices), id: \.id) { device in
                            deviceCard(device)
                        }
                    }

                    if let unpairedDevice = unpairedDevice(from: devices) {
                        deviceRow(unpairedDevice)
                            .frame(minHeight: 64)
                            .background(Color.fillCard)
                            .clipShape(deviceCardShape)
                            .overlay {
                                deviceCardShape
                                    .strokeBorder(Color.strokeCard, lineWidth: 0.5)
                            }
                    }
                }
            }
        }
    }

    private func pairedDevices(from devices: [NetworkBatteryDevice]) -> ArraySlice<NetworkBatteryDevice> {
        devices.dropLast(devices.count.isMultiple(of: 2) ? 0 : 1)
    }

    private func unpairedDevice(from devices: [NetworkBatteryDevice]) -> NetworkBatteryDevice? {
        devices.count.isMultiple(of: 2) ? nil : devices.last
    }

    private func deviceRow(_ device: NetworkBatteryDevice) -> some View {
        let supportsQuickControls = BluetoothAudioControlService.isAudioDevice(device)
            && BluetoothAudioControlService.bluetoothAddress(fromIdentifier: device.identifier) != nil
        return HStack(spacing: 10) {
            Image(systemName: device.deviceType.symbolName)
                .font(.system(size: 22, weight: .regular))
                .foregroundStyle(.secondary)
                .frame(width: 30, height: 32)

            VStack(alignment: .leading, spacing: 2) {
                Text(device.name)
                    .font(.system(size: 11, weight: .semibold))
                    .fitsSingleLine()
                    .truncationMode(.middle)
                    .help(device.name)
                HStack(spacing: 4) {
                    Image(systemName: device.source.symbolName)
                        .font(.system(size: 8, weight: .semibold))
                    Text(deviceSubtitle(device))
                        .fitsSingleLine()
                }
                .font(.system(size: 9))
                .foregroundStyle(.secondary)
                if supportsQuickControls {
                    BluetoothAudioControlsView(device: device, controls: bluetoothControls)
                }
            }

            Spacer(minLength: 8)

            if !device.components.isEmpty {
                Text(componentText(device.components))
                    .font(.system(size: 9, weight: .medium, design: .rounded))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .help(componentText(device.components))
            }

            HStack(spacing: 5) {
                Image(systemName: device.batterySymbolName)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(Self.batteryLevelTint(device.batteryLevel))
                Text("\(device.batteryPercentInt)%")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .frame(minWidth: 34, alignment: .trailing)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, supportsQuickControls ? 6 : 0)
        .frame(minHeight: 50)
        .accessibilityElement(children: supportsQuickControls ? .contain : .combine)
        .accessibilityLabel(deviceAccessibilityLabel(device))
    }

    private func deviceCard(_ device: NetworkBatteryDevice) -> some View {
        let supportsQuickControls = BluetoothAudioControlService.isAudioDevice(device)
            && BluetoothAudioControlService.bluetoothAddress(fromIdentifier: device.identifier) != nil
        return HStack(spacing: 8) {
            Image(systemName: device.deviceType.symbolName)
                .font(.system(size: 20, weight: .regular))
                .foregroundStyle(.secondary)
                .frame(width: 26, height: 30)

            VStack(alignment: .leading, spacing: 2) {
                Text(device.name)
                    .font(.system(size: 10, weight: .semibold))
                    .fitsSingleLine()
                    .truncationMode(.middle)
                    .help(device.name)

                HStack(spacing: 4) {
                    Image(systemName: device.source.symbolName)
                        .font(.system(size: 8, weight: .semibold))
                    Text(deviceSubtitle(device))
                        .fitsSingleLine()
                }
                .font(.system(size: 8))
                .foregroundStyle(.secondary)

                if !device.components.isEmpty {
                    Text(componentText(device.components))
                        .font(.system(size: 8, weight: .medium, design: .rounded))
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .help(componentText(device.components))
                }

                if supportsQuickControls {
                    BluetoothAudioControlsView(device: device, controls: bluetoothControls)
                }
            }

            Spacer(minLength: 4)

            VStack(spacing: 3) {
                Image(systemName: device.batterySymbolName)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Self.batteryLevelTint(device.batteryLevel))
                Text("\(device.batteryPercentInt)%")
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .monospacedDigit()
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .frame(maxWidth: .infinity, minHeight: 64, alignment: .leading)
        .background(Color.fillCard)
        .clipShape(deviceCardShape)
        .overlay {
            deviceCardShape
                .strokeBorder(Color.strokeCard, lineWidth: 0.5)
        }
        .accessibilityElement(children: supportsQuickControls ? .contain : .combine)
        .accessibilityLabel(deviceAccessibilityLabel(device))
    }

    private var noLocalBatterySection: some View {
        HStack(spacing: 12) {
            Image(systemName: "desktopcomputer")
                .font(.system(size: 28))
                .foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 2) {
                Text(localized("此 Mac 无内置电池"))
                    .font(.system(size: 12, weight: .semibold))
                Text(localized("仍会显示可读取电量的蓝牙设备和已信任的 Apple 移动设备"))
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
        .padding(12)
        .background(Color.fillCard)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(Color.strokeCard, lineWidth: 0.5)
        }
    }

    private func overviewRow(symbol: String, label: String, value: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: symbol)
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(.secondary)
                .frame(width: 12)
            Text(label)
                .font(.system(size: 9))
                .foregroundStyle(.secondary)
            Spacer(minLength: 4)
            Text(value)
                .font(.system(size: 9, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .fitsSingleLine()
        }
    }

    private func deviceSubtitle(_ device: NetworkBatteryDevice) -> String {
        var parts = [
            BatteryLocalization.sourceName(device.source, locale: locale),
            BatteryLocalization.deviceTypeName(device.deviceType, locale: locale),
        ]
        if let parentName = device.parentName {
            parts.append("\(localized("通过")) \(parentName)")
        }
        if let detail = device.connectionDetail {
            parts.append(BatteryLocalization.metadataText(detail, locale: locale))
        }
        return parts.joined(separator: " · ")
    }

    private func componentText(_ components: [BatteryLevelComponent]) -> String {
        components
            .map {
                "\(BatteryLocalization.componentName($0.kind, locale: locale)) \($0.percentInt)%"
            }
            .joined(separator: " · ")
    }

    private func deviceAccessibilityLabel(_ device: NetworkBatteryDevice) -> String {
        var parts = [device.name, "\(device.batteryPercentInt)%"]
        if device.isCharging {
            parts.append(localized("正在充电"))
        }
        if !device.components.isEmpty {
            parts.append(componentText(device.components))
        }
        return parts.joined(separator: "，")
    }

    private func timeRemainingText(_ minutes: Int) -> String {
        BatteryHistoryPresentation.durationText(forMinutes: minutes, locale: locale)
    }

    private func localized(_ key: String) -> String {
        BatteryLocalization.string(key, locale: locale)
    }

    static func batteryLevelTint(_ level: Double, isLowPowerMode: Bool = false) -> Color {
        if isLowPowerMode { return .yellow }
        if level < 0.15 { return .zislaError }
        if level < 0.30 { return .zislaWarning }
        return .zislaSuccess
    }

    private func healthTint(_ health: Int) -> Color {
        if health < 70 { return .zislaError }
        if health < 85 { return .zislaWarning }
        return .zislaSuccess
    }
}
