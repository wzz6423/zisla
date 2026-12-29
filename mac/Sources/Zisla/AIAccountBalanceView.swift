import SwiftUI
import ZislaCore
import ZislaKit

extension AIAccountQuotaSeverity {
    var balanceColor: Color {
        switch self { case .normal: .green; case .warning: .yellow; case .critical: .red; case .exhausted: .gray }
    }
}

struct AIAccountBalanceSection: View {
    let balances: [AIAccountBalance]
    let displayedProviders: Set<AIProvider>
    let monitoredProviders: Set<AIProvider>
    let language: AppLanguage
    var monitoredAntigravityGroups = Set(AIAccountBalanceAntigravityGroup.allCases)
    var displayedAntigravityGroups = Set(AIAccountBalanceAntigravityGroup.allCases)
    var monitoredGeminiSources = Set(AIAccountBalanceGeminiSource.allCases)
    var displayedGeminiSources = Set(AIAccountBalanceGeminiSource.allCases)

    var displayedBalances: [AIAccountBalance] {
        AIAccountBalanceCatalog.displayedBalances(balances, monitoredProviders: monitoredProviders,
                                                  displayedProviders: displayedProviders,
                                                  monitoredAntigravityGroups: monitoredAntigravityGroups,
                                                  displayedAntigravityGroups: displayedAntigravityGroups,
                                                  monitoredGeminiSources: monitoredGeminiSources,
                                                  displayedGeminiSources: displayedGeminiSources)
    }

    var body: some View {
        if !displayedBalances.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                Label(AppLocalization.string("账户剩余额度", language: language), systemImage: "gauge.with.dots.needle.67percent")
                    .font(.system(size: 11, weight: .semibold))
                AIAccountBalanceCardLayout(direction: language.isRightToLeft ? .rightToLeft : .leftToRight) {
                    ForEach(displayedBalances) { balance in
                        AIAccountBalanceCard(balance: balance, language: language)
                    }
                }
            }
            .environment(\.layoutDirection, language.isRightToLeft ? .rightToLeft : .leftToRight)
        }
    }
}

struct AIAccountBalanceCardLayout: Layout {
    var direction: LayoutDirection = .leftToRight
    private let spacing: CGFloat = 12

    private func columns(width: CGFloat) -> Int { min(3, max(1, Int((width + spacing) / (176 + spacing)))) }

    private func rowHeights(width: CGFloat, subviews: Subviews) -> [CGFloat] {
        let count = columns(width: width)
        let cardWidth = max(0, (width - CGFloat(count - 1) * spacing) / CGFloat(count))
        var heights: [CGFloat] = []
        for (index, subview) in subviews.enumerated() {
            if index % count == 0 { heights.append(0) }
            heights[index / count] = max(heights[index / count],
                                         subview.sizeThatFits(ProposedViewSize(width: cardWidth, height: nil)).height)
        }
        return heights
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 420
        let heights = rowHeights(width: width, subviews: subviews)
        return CGSize(width: width, height: heights.reduce(0, +) + CGFloat(max(0, heights.count - 1)) * spacing)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let count = columns(width: bounds.width)
        let width = max(0, (bounds.width - CGFloat(count - 1) * spacing) / CGFloat(count))
        let heights = rowHeights(width: bounds.width, subviews: subviews)
        var y = bounds.minY
        for (index, subview) in subviews.enumerated() {
            let column = index % count
            if column == 0, index > 0 { y += heights[index / count - 1] + spacing }
            let x = CGFloat(column) * (width + spacing)
            subview.place(at: CGPoint(x: bounds.minX + (direction == .rightToLeft ? bounds.width - x - width : x), y: y),
                          anchor: .topLeading, proposal: ProposedViewSize(width: width, height: heights[index / count]))
        }
    }
}

struct AIAccountBalanceCard: View {
    let balance: AIAccountBalance
    let language: AppLanguage

    var body: some View {
        let shape = IslandSurfaceGeometry.moduleContentShape(
            cornerRadius: IslandSurfaceGeometry.moduleOuterBottomCornerRadius
        )
        VStack(alignment: .leading, spacing: 10) {
            Text(balance.providerTitle(language: language))
                .font(.system(size: 11, weight: .semibold))
                .fixedSize(horizontal: false, vertical: true)
            if balance.fiveHourWindow != nil || balance.weeklyWindow != nil {
                HStack(alignment: .center, spacing: 8) {
                    AIAccountQuotaRing(provider: balance.displayProvider,
                                       fraction: balance.weeklyWindow?.remainingFraction,
                                       severity: balance.weeklyWindow?.severity, diameter: 52,
                                       innerFraction: balance.fiveHourWindow?.remainingFraction,
                                       innerSeverity: balance.fiveHourWindow?.severity)
                    VStack(alignment: .leading, spacing: 8) {
                        if let window = balance.fiveHourWindow { quotaDetails(window, label: "5h") }
                        if let window = balance.weeklyWindow { quotaDetails(window, label: "7d") }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            ForEach(Self.extraRows(for: balance)) { row in
                switch row {
                case let .paired(name, fiveHour, weekly):
                    HStack(alignment: .center, spacing: 8) {
                        AIAccountQuotaRing(provider: balance.displayProvider,
                                           fraction: weekly.remainingFraction,
                                           severity: weekly.severity, diameter: 52,
                                           innerFraction: fiveHour.remainingFraction,
                                           innerSeverity: fiveHour.severity)
                        VStack(alignment: .leading, spacing: 6) {
                            Text(name)
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                            quotaDetails(fiveHour, label: "5h")
                            quotaDetails(weekly, label: "7d")
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                case let .single(window):
                    HStack(alignment: .center, spacing: 8) {
                        AIAccountQuotaRing(provider: balance.displayProvider, fraction: window.remainingFraction,
                                           severity: window.severity, diameter: 42)
                        quotaDetails(window, label: window.label(language: language))
                    }
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color.fillCard, in: shape)
        .overlay {
            shape.strokeBorder(Color.strokeCard, lineWidth: 1)
        }
    }

    enum ExtraQuotaRow: Identifiable, Equatable {
        case paired(name: String, fiveHour: AIAccountQuotaWindow, weekly: AIAccountQuotaWindow)
        case single(AIAccountQuotaWindow)

        var id: String {
            switch self {
            case let .paired(_, fiveHour, weekly): fiveHour.id + "|" + weekly.id
            case let .single(window): window.id
            }
        }
    }

    /// Pairs same-named 5h and 7d extra windows into one concentric ring (inner 5h, outer 7d) while keeping unpaired windows separate.
    static func extraRows(for balance: AIAccountBalance) -> [ExtraQuotaRow] {
        let extras = balance.windows.filter { $0.id != balance.fiveHourWindow?.id && $0.id != balance.weeklyWindow?.id }
        var consumed: Set<String> = []
        var rows: [ExtraQuotaRow] = []
        for (index, window) in extras.enumerated() {
            guard !consumed.contains(window.id) else { continue }
            if let name = window.name, !name.isEmpty, window.nameKey == nil,
               window.kind == .fiveHours || window.kind == .weekly {
                let partnerKind: AIAccountQuotaKind = window.kind == .fiveHours ? .weekly : .fiveHours
                if let partner = extras[(index + 1)...].first(where: {
                    !consumed.contains($0.id) && $0.name == name && $0.nameKey == nil && $0.kind == partnerKind
                }) {
                    consumed.insert(window.id)
                    consumed.insert(partner.id)
                    let fiveHour = window.kind == .fiveHours ? window : partner
                    let weekly = window.kind == .weekly ? window : partner
                    rows.append(.paired(name: name, fiveHour: fiveHour, weekly: weekly))
                    continue
                }
            }
            consumed.insert(window.id)
            rows.append(.single(window))
        }
        return rows
    }

    private func quotaDetails(_ window: AIAccountQuotaWindow, label: String) -> some View {
        let title = Text(label).font(.system(size: 10)).foregroundStyle(.secondary)
        let value = Text(window.value(language: language))
            .font(.system(size: 12, weight: .semibold, design: .rounded))
            .monospacedDigit().foregroundStyle(window.severity.balanceColor)
        var details = Text("\(title) \(value)")
        if let reset = window.resetsAt {
            let resetText = Text(AppLocalization.format("%@ 重置", locale: language.locale,
                                                        [reset.formatted(.dateTime.month(.twoDigits).day(.twoDigits).hour().minute().locale(language.locale))]))
                .font(.system(size: 9)).foregroundStyle(.secondary)
            details = Text("\(details) · \(resetText)")
        }
        return details.fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct AIAccountQuotaRing: View {
    let provider: AIProvider?
    let fraction: Double?
    let severity: AIAccountQuotaSeverity?
    let diameter: CGFloat
    var innerFraction: Double?
    var innerSeverity: AIAccountQuotaSeverity?
    var isBubble = false

    var body: some View {
        ZStack {
            if let severity { arc(fraction: fraction, severity: severity, diameter: diameter) }
            if let innerSeverity {
                arc(fraction: innerFraction, severity: innerSeverity, diameter: diameter * (isBubble ? 0.75 : 0.7))
            }
        }
        .overlay {
            if let provider {
                let mascot = AIMascotView(identity: AIMascotIdentity(provider: provider, taskID: ""),
                                          size: diameter * (isBubble || innerSeverity == nil ? 0.48 : 0.36))
                if isBubble {
                    mascot.clipShape(Circle()).environment(\.colorScheme, .dark)
                } else {
                    mascot
                }
            }
        }
        .frame(width: diameter, height: diameter)
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
    }

    private func arc(fraction: Double?, severity: AIAccountQuotaSeverity, diameter: CGFloat) -> some View {
        let width = self.diameter * 3.5 / 42
        return ZStack {
            Circle().stroke(severity.balanceColor.opacity(0.2), lineWidth: width)
            if let fraction, fraction > 0 {
                Circle().trim(from: 0, to: fraction)
                    .stroke(severity.balanceColor, style: StrokeStyle(lineWidth: width, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
        }
        .padding(width / 2 + 0.5)
        .frame(width: diameter, height: diameter)
    }
}

struct AIAccountBalanceProviderStatus: View {
    @ObservedObject var monitor: AIStateMonitor
    let provider: AIProvider
    let language: AppLanguage
    var qoderRegion: AIAccountBalanceQoderRegion?
    var antigravityGroup: AIAccountBalanceAntigravityGroup?
    var geminiSource: AIAccountBalanceGeminiSource?

    var title: String {
        if let geminiSource { return geminiSource.title }
        if let antigravityGroup { return AppLocalization.string(antigravityGroup.title, language: language) }
        return qoderRegion.map { AppLocalization.string($0.title, language: language) }
            ?? AIAccountBalanceCatalog.providerName(provider)
    }

    var status: AIAccountBalanceStatus {
        let credential = monitor.accountBalanceCredentialStatuses.first {
            $0.providers.contains(provider) && (qoderRegion == nil || $0.qoderRegion == qoderRegion)
                && (geminiSource == nil || $0.quotaGroup == geminiSource?.rawValue)
        }
        let liveMatches = monitor.accountBalances.filter {
            $0.providers.contains(provider) && (qoderRegion == nil || $0.qoderRegion == qoderRegion)
                && (antigravityGroup == nil || $0.quotaGroup == antigravityGroup?.rawValue)
                && (geminiSource == nil || $0.quotaGroup == geminiSource?.rawValue)
        }
        let live = liveMatches.first { $0.status == .available }
            ?? liveMatches.first { $0.status == .credentialsExpired }
            ?? liveMatches.first { $0.status == .notSignedIn }
            ?? liveMatches.first
        if let live, [.available, .credentialsExpired, .notSignedIn].contains(live.status) { return live.status }
        if credential?.status == .signedIn { return .signedIn }
        if [.workbuddy, .workbuddyAI, .cursor, .grokBot, .coder, .copilot].contains(provider),
           credential?.status == .available, live != nil { return .signedIn }
        if let live { return live.status }
        if let credential {
            return credential.status == .available ? .signedIn : credential.status
        }
        let fallback = AIAccountBalanceCatalog.placeholder(for: [provider], qoderRegion: qoderRegion)
        if geminiSource == .amp { return .queryUnsupported }
        return antigravityGroup == .gemini || geminiSource == .app ? .additionalCredentialsRequired : fallback.status
    }

    var showsAuthorizationButton: Bool {
        let canAuthorize = [.coder, .cursor, .grokBot, .copilot].contains(provider)
            || (provider == .gemini && geminiSource == .fx)
        return canAuthorize && monitor.isMonitoringAccountBalance(provider)
            && monitor.accountBalances.contains(where: {
                $0.providers.contains(provider) && $0.qoderRegion == qoderRegion
                    && (geminiSource == nil || $0.quotaGroup == geminiSource?.rawValue)
                    && $0.status == .credentialsUnavailable
            })
    }

    @ViewBuilder var authorizationButton: some View {
        if showsAuthorizationButton {
            Button {
                monitor.authorizeAccountBalanceKeychainAndRefresh(for: provider, qoderRegion: qoderRegion)
            } label: {
                Image(systemName: "key.fill").font(.system(size: 10))
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .help(AppLocalization.text("请求授权"))
            .accessibilityLabel(AppLocalization.text("请求授权"))
        }
    }

    private var quotaRequestFailure: AIAccountBalanceStatus? {
        guard status == .signedIn,
              let live = monitor.accountBalances.first(where: {
                  $0.providers.contains(provider) && (qoderRegion == nil || $0.qoderRegion == qoderRegion)
                      && (antigravityGroup == nil || $0.quotaGroup == antigravityGroup?.rawValue)
                      && (geminiSource == nil || $0.quotaGroup == geminiSource?.rawValue)
              }), live.status != .available else { return nil }
        return live.status
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
            HStack(spacing: 5) {
                Text(AppLocalization.string(status.title, language: language))
                    .font(.system(size: 10)).foregroundStyle(.secondary)
                if let quotaRequestFailure {
                    Text(AppLocalization.string(quotaRequestFailure.title, language: language))
                        .font(.system(size: 10)).foregroundStyle(.secondary)
                }
                if qoderRegion == nil { authorizationButton }
            }
        }
        .frame(maxWidth: qoderRegion == nil ? .infinity : nil, alignment: .leading)
    }
}

struct CompactAIAccountBalanceBar: View {
    let notice: IslandNotice
    let height: CGFloat
    var centerInset: CGFloat = 0
    var edge: IslandEdge = .top
    var leadingInset: CGFloat = CompactPillStatusPresentation.trailingInset
    var ringOnly: Bool = false
    var isBubble: Bool = false
    @Environment(\.layoutDirection) private var direction

    private var lines: [String] { (0..<2).compactMap { notice.metadata?["quotaLine\($0)"] } }
    private var severity: AIAccountQuotaSeverity {
        quotaSeverity(key: "quotaSeverity") ?? .normal
    }
    private var provider: AIProvider? { notice.metadata?["quotaProviderID"].flatMap(AIProvider.init(rawValue:)) }
    private var fraction: Double? { notice.metadata?["quotaRemainingFraction"].flatMap(Double.init) }
    private var ringDiameter: CGFloat {
        isBubble ? CompactPillStatusPresentation.accountBalanceBubbleRingDiameter(height: height) : max(0, height - 8)
    }

    private var ring: some View {
        let hasCanonical = notice.metadata?["quota5hSeverity"] != nil || notice.metadata?["quota7dSeverity"] != nil
        return AIAccountQuotaRing(provider: provider,
                                  fraction: hasCanonical ? notice.metadata?["quota7dFraction"].flatMap(Double.init) : fraction,
                                  severity: hasCanonical ? quotaSeverity(key: "quota7dSeverity") : severity,
                                  diameter: ringDiameter, innerFraction: notice.metadata?["quota5hFraction"].flatMap(Double.init),
                                  innerSeverity: quotaSeverity(key: "quota5hSeverity"), isBubble: isBubble)
    }

    var body: some View {
        GeometryReader { geometry in
            if ringOnly || (isBubble && lines.isEmpty) {
                ring.frame(width: geometry.size.width, height: geometry.size.height)
            } else if !isBubble, !edge.isVertical, centerInset > 0 {
                let center = min(centerInset, geometry.size.width)
                let sideWidth = max(0, (geometry.size.width - center) / 2)
                HStack(spacing: 0) {
                    ring.frame(width: sideWidth)
                    Spacer(minLength: 0).frame(width: center)
                    horizontalValues
                        .padding(.horizontal, CompactPillStatusPresentation.accountBalanceSideInset)
                        .frame(width: sideWidth)
                        .environment(\.layoutDirection, direction)
                }
                .environment(\.layoutDirection, .leftToRight)
                .frame(width: geometry.size.width, height: geometry.size.height)
            } else if !isBubble, edge.isVertical {
                let valueHeight = max(0, geometry.size.height - leadingInset
                    - CompactPillStatusPresentation.trailingInset - ringDiameter - 6)
                let valueWidth = max(0, (geometry.size.width - 8 - CGFloat(max(0, lines.count - 1)) * 2)
                    / CGFloat(max(1, lines.count)))
                VStack(spacing: 6) {
                    ring
                    HStack(alignment: .top, spacing: 2) {
                        ForEach(Array(lines.enumerated()), id: \.offset) { index, line in
                            VerticalStatusText(text: line, availableWidth: valueWidth,
                                               availableHeight: valueHeight, scrollsAutomatically: true)
                                .foregroundStyle(textColor(index: index))
                        }
                    }
                    .environment(\.layoutDirection, direction)
                    .frame(height: valueHeight)
                    .id(notice.metadata?["quotaAccountID"])
                }
                .padding(.top, leadingInset).padding(.bottom, CompactPillStatusPresentation.trailingInset)
                .frame(width: geometry.size.width, height: geometry.size.height)
                .clipped()
            } else {
                let bubbleInset = CompactPillStatusPresentation.accountBalanceBubbleInset
                HStack(spacing: isBubble ? CompactPillStatusPresentation.accountBalanceBubbleGap : 6) {
                    ring
                    horizontalValues
                        .environment(\.layoutDirection, direction)
                }
                .padding(.leading, isBubble ? bubbleInset : leadingInset)
                .padding(.trailing, isBubble ? bubbleInset : CompactPillStatusPresentation.trailingInset)
                .environment(\.layoutDirection, .leftToRight)
                .frame(width: geometry.size.width, height: geometry.size.height)
                .clipped()
            }
        }
        .frame(height: !isBubble && edge.isVertical ? nil : height)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(notice.title + " " + lines.joined(separator: " "))
        .help(notice.title + " " + lines.joined(separator: " "))
    }

    private var horizontalValues: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(lines.enumerated()), id: \.offset) { index, line in
                MarqueeText(line, font: .system(size: lines.count > 1 ? 9 : 11).monospacedDigit(),
                            textColor: textColor(index: index),
                            fontWeight: lines.count > 1 ? .medium : .semibold,
                            pointsPerSecond: CompactPillStatusPresentation.accountBalanceScrollSpeed,
                            scrollDirection: direction == .rightToLeft ? .right : .left,
                            repeats: false,
                            viewportHeight: lines.count > 1 ? 11 : 16)
            }
        }
        .id(notice.metadata?["quotaAccountID"])
    }

    private func quotaSeverity(key: String) -> AIAccountQuotaSeverity? {
        notice.metadata?[key].flatMap(Int.init).flatMap(AIAccountQuotaSeverity.init(rawValue:))
    }

    private func textColor(index: Int) -> Color {
        let severity = quotaSeverity(key: "quotaLineSeverity\(index)") ?? severity
        return severity.balanceColor
    }
}
