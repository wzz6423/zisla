import SwiftUI
import ZislaCore
import ZislaKit

struct FirstLaunchOnboardingView: View {
    @ObservedObject var session: FirstLaunchOnboardingSession
    @ObservedObject var screen: FirstLaunchOnboardingScreen
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.locale) private var locale
    @Environment(\.layoutDirection) private var layoutDirection
    @State private var pageTransitionDirection: CGFloat = 1
    @State private var transitionAccentProgress: CGFloat = 1
    @State private var selectedFeatureCategory: OnboardingFeatureCategory = .all
    @Namespace private var categorySelectionNamespace

    static let introductionWidth: CGFloat = 920

    var body: some View {
        GeometryReader { viewport in
            let clearance = max(screen.presentation?.topContentInset ?? 106, 112)
            ZStack {
                pageContent(viewport: viewport.size, clearance: clearance)
                    .id(session.page.rawValue)
                    .transition(
                        reduceMotion
                            ? .opacity
                            : .settingsPagePush(direction: pageTransitionDirection)
                    )
                    .animation(
                        reduceMotion ? nil : ZislaMotion.settingsPageSwitch,
                        value: session.page
                    )
                pageTransitionAccent(clearance: clearance)
                stepProgressIndicator
                    .padding(.top, clearance)
                    .padding(.trailing, 24)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                VStack {
                    Spacer()
                    navigation
                        .padding(.horizontal, 24)
                        .padding(.bottom, 20)
                        .frame(maxWidth: .infinity)
                }
                if let presentation = screen.presentation {
                    islandAnchor(presentation)
                }
            }
        }
        .background {
            FirstLaunchOnboardingStageBackground(page: session.page)
        }
        .ignoresSafeArea()
        .task(id: reduceMotion) { session.start(reduceMotion: reduceMotion) }
        .onChange(of: session.page) { _, page in
            beginPageTransitionAccent()
            if page == .greeting { session.start(reduceMotion: reduceMotion) }
            if page == .introduction { selectedFeatureCategory = .all }
        }
        .onDisappear { session.close() }
        .onExitCommand { session.end(completed: false) }
    }

    @ViewBuilder
    private func pageContent(viewport: CGSize, clearance: CGFloat) -> some View {
        if session.page == .permissions {
            permissions
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .padding(.leading, 48)
                .padding(.vertical, clearance)
        } else {
            let contentMaxWidth = session.page == .introduction
                ? Self.introductionWidth
                : FirstLaunchOnboardingPresentation.readingWidth
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    switch session.page {
                    case .greeting: greeting
                    case .introduction: introduction
                    case .permissions: EmptyView()
                    case .ready: ready
                    }
                }
                .frame(maxWidth: contentMaxWidth, alignment: .leading)
                .frame(minHeight: max(0, viewport.height - clearance * 2))
                .padding(.horizontal, 24)
                .padding(.vertical, clearance)
                .frame(maxWidth: .infinity)
            }
            .thinScrollChrome()
        }
    }

    static func transitionDirection(
        from oldPage: FirstLaunchOnboardingSession.Page,
        to newPage: FirstLaunchOnboardingSession.Page
    ) -> CGFloat {
        newPage.rawValue >= oldPage.rawValue ? 1 : -1
    }

    static func stepProgress(for page: FirstLaunchOnboardingSession.Page) -> Double {
        Double(page.rawValue + 1) / Double(FirstLaunchOnboardingSession.Page.ready.rawValue + 1)
    }

    static func transitionAccentOpacity(progress: CGFloat, reduceMotion: Bool) -> Double {
        guard !reduceMotion else { return 0 }
        return Double(1 - min(max(progress, 0), 1))
    }

    private func beginPageTransitionAccent() {
        guard !reduceMotion else {
            transitionAccentProgress = 1
            return
        }
        transitionAccentProgress = 0
        withAnimation(ZislaMotion.settingsPageSwitch) {
            transitionAccentProgress = 1
        }
    }

    private func pageTransitionAccent(clearance: CGFloat) -> some View {
        Capsule()
            .fill(Color.blue)
            .frame(width: 72, height: 3)
            .scaleEffect(x: 0.5 + transitionAccentProgress * 0.5, y: 1)
            .opacity(
                Self.transitionAccentOpacity(
                    progress: transitionAccentProgress,
                    reduceMotion: reduceMotion
                )
            )
            .padding(.top, clearance + 10)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private var stepProgressIndicator: some View {
        let step = session.page.rawValue + 1
        let total = FirstLaunchOnboardingSession.Page.ready.rawValue + 1
        let progress = Self.stepProgress(for: session.page)

        return ZStack {
            Circle()
                .stroke(Color.primary.opacity(0.14), lineWidth: 2)
            Circle()
                .trim(from: 0, to: progress)
                .stroke(Color.accentColor, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Text("\(step)/\(total)")
                .font(.system(size: 8, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(.secondary)
        }
        .frame(width: 38, height: 38)
        .animation(reduceMotion ? nil : ZislaMotion.selection, value: session.page)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: AppLocalization.format("第 %ld 页，共 %ld 页", locale: locale, [step, total])))
        .accessibilityIdentifier("onboarding-step-progress")
        .allowsHitTesting(false)
    }

    private func islandAnchor(_ presentation: FirstLaunchOnboardingPresentation) -> some View {
        let anchor = presentation.anchorFrame
        return VStack(spacing: 6) {
            FirstLaunchOnboardingArrow()
                .frame(width: 44, height: 40)
            AppLocalizedText("onboarding.feature.island.title")
                .font(.caption)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(localized("onboarding.feature.island.title")))
        .fixedSize()
        .frame(height: 60, alignment: .top)
        .position(x: anchor.midX, y: anchor.maxY + 8 + 30)
        .allowsHitTesting(false)
    }

    private var greeting: some View {
        VStack(spacing: 24) {
            FirstLaunchGreetingAnimation(
                timeline: session.greetingTimeline,
                startedAt: session.greetingStartedAt,
                preferredLanguage: session.preferredLanguage
            )
            .frame(height: 180)
            thanks
        }
        .frame(maxWidth: .infinity)
    }

    private var introduction: some View {
        let visibleFeatures = OnboardingFeatureCatalog.features(in: selectedFeatureCategory)
        return VStack(alignment: .leading, spacing: 20) {
            heading("onboarding.introduction.title", body: "onboarding.introduction.body")
                .onboardingReveal(delay: 0)
            introductionPillars
                .onboardingReveal(delay: 0.04)
            introductionCategoryBar
                .onboardingReveal(delay: 0.07)
            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: 340), spacing: 14, alignment: .top)],
                alignment: .leading,
                spacing: 14
            ) {
                ForEach(Array(visibleFeatures.enumerated()), id: \.element.id) { index, item in
                    OnboardingFeatureCard(
                        item: item,
                        revealDelay: 0.08 + Double(index) * 0.035
                    )
                }
            }
            .animation(reduceMotion ? nil : ZislaMotion.moduleSwitch, value: selectedFeatureCategory)
        }
    }

    private var introductionPillars: some View {
        OnboardingTagFlowLayout(
            horizontalSpacing: 8,
            verticalSpacing: 8,
            isRightToLeft: layoutDirection == .rightToLeft
        ) {
            ForEach(OnboardingFeatureCatalog.pillars) { pillar in
                HStack(spacing: 6) {
                    Image(systemName: pillar.symbol)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Color.accentColor)
                        .accessibilityHidden(true)
                    AppLocalizedText(pillar.titleKey)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.primary.opacity(0.86))
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(surfacePillFill, in: Capsule())
                .overlay(Capsule().strokeBorder(surfaceBorderColor, lineWidth: 0.75))
            }
        }
    }

    private var introductionCategoryBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(OnboardingFeatureCategory.allCases) { category in
                    let isSelected = selectedFeatureCategory == category
                    Button {
                        if reduceMotion {
                            selectedFeatureCategory = category
                        } else {
                            withAnimation(ZislaMotion.selection) {
                                selectedFeatureCategory = category
                            }
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: category.symbol)
                                .font(.system(size: 11, weight: .medium))
                                .accessibilityHidden(true)
                            AppLocalizedText(category.titleKey)
                                .font(.subheadline.weight(isSelected ? .semibold : .medium))
                        }
                        .foregroundStyle(isSelected ? Color.primary : Color.secondary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background {
                            if isSelected {
                                Capsule()
                                    .fill(selectedCategoryFill)
                                    .overlay(Capsule().strokeBorder(surfaceBorderColor, lineWidth: 0.75))
                                    .matchedGeometryEffect(
                                        id: "onboarding-feature-category-selection",
                                        in: categorySelectionNamespace
                                    )
                            }
                        }
                        .contentShape(Capsule())
                    }
                    .buttonStyle(PressableStyle(hoverScale: 1.02, pressedScale: 0.97))
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                    .accessibilityIdentifier("onboarding-category-\(category.rawValue)")
                }
            }
            .padding(4)
            .background(surfaceTrackFill, in: Capsule())
            .overlay(Capsule().strokeBorder(surfaceBorderColor.opacity(0.75), lineWidth: 0.75))
        }
    }

    private var surfacePillFill: Color {
        if reduceTransparency {
            return colorScheme == .dark ? Color(white: 0.19) : Color(white: 0.95)
        }
        return colorScheme == .dark ? Color.black.opacity(0.24) : Color.white.opacity(0.46)
    }

    private var surfaceTrackFill: Color {
        if reduceTransparency {
            return colorScheme == .dark ? Color(white: 0.16) : Color(white: 0.91)
        }
        return colorScheme == .dark ? Color.black.opacity(0.22) : Color.white.opacity(0.32)
    }

    private var selectedCategoryFill: Color {
        if reduceTransparency {
            return colorScheme == .dark ? Color(white: 0.28) : Color.white
        }
        return colorScheme == .dark ? Color.white.opacity(0.16) : Color.white.opacity(0.78)
    }

    private var surfaceBorderColor: Color {
        colorScheme == .dark ? Color.white.opacity(0.15) : Color.black.opacity(0.10)
    }

    private var permissions: some View {
        PermissionProgressSection(
            coordinator: session.permissions,
            performAction: session.performPermissionAction,
            explanation: "onboarding.permissions.body",
            scrollsList: true
        ) {
            AppLocalizedText("onboarding.permissions.title")
                .font(.largeTitle.weight(.semibold))
                .accessibilityAddTraits(.isHeader)
        }
    }

    private var ready: some View {
        VStack(alignment: .leading, spacing: 24) {
            Image(systemName: "checkmark.circle")
                .font(.system(size: 48, weight: .light))
                .foregroundStyle(Color.zislaSuccess)
                .accessibilityHidden(true)
                .onboardingReveal(delay: 0)
            heading("onboarding.ready.title", body: "onboarding.ready.body")
            thanks
        }
        .padding(.vertical, 40)
    }

    private var thanks: some View {
        Link(destination: URL(string: "https://github.com/wzz6423/zisla/issues")!) {
            AppLocalizedText("onboarding.thanks")
                .font(.body)
                .multilineTextAlignment(session.page == .greeting ? .center : .leading)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var navigation: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 16) {
                secondaryActions
                Spacer(minLength: 16)
                continueButton
            }
            VStack(alignment: .trailing, spacing: 12) {
                continueButton
                HStack(spacing: 16) {
                    secondaryActions
                    Spacer(minLength: 0)
                }
            }
        }
        .environment(\.layoutDirection, .leftToRight)
    }

    @ViewBuilder
    private var secondaryActions: some View {
        Group {
            if session.page == .greeting {
                Button {
                    session.isMuted.toggle()
                } label: {
                    Label(localized(session.isMuted ? "onboarding.unmute" : "onboarding.mute"),
                          systemImage: session.isMuted ? "speaker.slash" : "speaker.wave.2")
                }
                .buttonStyle(SettingsTintedButtonStyle())
                .onboardingButtonFeedback()
            } else {
                Button(localized("onboarding.back")) {
                    pageTransitionDirection = -1
                    session.back()
                }
                .buttonStyle(SettingsTintedButtonStyle())
                .onboardingButtonFeedback()
            }
            if session.page == .permissions {
                Button(localized("onboarding.skip_permission")) {
                    pageTransitionDirection = 1
                    session.advance()
                }
                .buttonStyle(SettingsTintedButtonStyle())
                .onboardingButtonFeedback()
            } else if session.page == .introduction {
                Button(localized("onboarding.skip_intro")) {
                    pageTransitionDirection = 1
                    session.skipIntroduction()
                }
                .buttonStyle(SettingsTintedButtonStyle())
                .onboardingButtonFeedback()
            }
        }
        .environment(\.layoutDirection, layoutDirection)
    }

    private var continueButton: some View {
        let navigationID = session.navigationID
        return Button(localized(session.page == .ready ? "onboarding.finish" : "onboarding.continue")) {
            if session.page != .ready { pageTransitionDirection = 1 }
            session.advance(from: navigationID)
        }
        .buttonStyle(.borderedProminent)
        .onboardingButtonFeedback()
        .keyboardShortcut(.defaultAction)
        .environment(\.layoutDirection, layoutDirection)
    }

    private func heading(_ title: String, body: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            AppLocalizedText(title)
                .font(.largeTitle.weight(.semibold))
                .accessibilityAddTraits(.isHeader)
            AppLocalizedText(body)
                .font(.body)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func localized(_ key: String) -> String {
        AppLocalization.string(key, locale: locale)
    }
}

enum OnboardingFeatureCategory: String, CaseIterable, Identifiable {
    case all
    case daily
    case ai
    case workflow
    case system

    var id: String { rawValue }

    var titleKey: String {
        "onboarding.introduction.category.\(rawValue)"
    }

    var symbol: String {
        switch self {
        case .all: "square.grid.2x2"
        case .daily: "rectangle.topthird.inset.filled"
        case .ai: "sparkles"
        case .workflow: "wand.and.stars"
        case .system: "slider.horizontal.3"
        }
    }
}

struct OnboardingFeaturePillar: Identifiable, Equatable {
    let id: String
    let symbol: String

    var titleKey: String {
        "onboarding.introduction.pillar.\(id)"
    }
}

struct OnboardingFeatureItem: Identifiable, Equatable {
    let id: String
    let category: OnboardingFeatureCategory
    let symbol: String
    let accentColor: Color

    var titleKey: String { "onboarding.feature.\(id).title" }
    var bodyKey: String { "onboarding.feature.\(id).body" }
    var highlightKeys: [String] {
        (1...3).map { "onboarding.feature.\(id).highlight.\($0)" }
    }

    static func == (lhs: OnboardingFeatureItem, rhs: OnboardingFeatureItem) -> Bool {
        lhs.id == rhs.id && lhs.category == rhs.category && lhs.symbol == rhs.symbol
    }
}

enum OnboardingFeatureCatalog {
    static let pillars: [OnboardingFeaturePillar] = [
        OnboardingFeaturePillar(id: "ondemand", symbol: "arrow.down.to.line.compact"),
        OnboardingFeaturePillar(id: "local", symbol: "lock.shield"),
        OnboardingFeaturePillar(id: "displays", symbol: "display.2"),
    ]

    static let features: [OnboardingFeatureItem] = [
        OnboardingFeatureItem(
            id: "island",
            category: .daily,
            symbol: "rectangle.topthird.inset.filled",
            accentColor: Color(nsColor: .systemBlue)
        ),
        OnboardingFeatureItem(
            id: "ai_monitor",
            category: .ai,
            symbol: "cpu.fill",
            accentColor: Color(nsColor: .systemTeal)
        ),
        OnboardingFeatureItem(
            id: "tools",
            category: .workflow,
            symbol: "square.stack.3d.up",
            accentColor: Color(nsColor: .systemOrange)
        ),
        OnboardingFeatureItem(
            id: "ai",
            category: .ai,
            symbol: "waveform",
            accentColor: Color(nsColor: .systemPurple)
        ),
        OnboardingFeatureItem(
            id: "capture",
            category: .workflow,
            symbol: "camera.viewfinder",
            accentColor: Color(nsColor: .systemIndigo)
        ),
        OnboardingFeatureItem(
            id: "media",
            category: .workflow,
            symbol: "doc.text.fill",
            accentColor: Color(nsColor: .systemRed)
        ),
        OnboardingFeatureItem(
            id: "system",
            category: .system,
            symbol: "slider.horizontal.3",
            accentColor: Color(nsColor: .systemCyan)
        ),
        OnboardingFeatureItem(
            id: "companion",
            category: .system,
            symbol: "pawprint.fill",
            accentColor: Color(nsColor: .systemGreen)
        ),
    ]

    static func features(in category: OnboardingFeatureCategory) -> [OnboardingFeatureItem] {
        guard category != .all else { return features }
        return features.filter { $0.category == category }
    }
}

private struct OnboardingFeatureCard: View {
    let item: OnboardingFeatureItem
    let revealDelay: Double
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.layoutDirection) private var layoutDirection
    @State private var isHovering = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: item.symbol)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 36, height: 36)
                    .background(
                        item.accentColor.gradient,
                        in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                    )
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 5) {
                    AppLocalizedText(item.titleKey)
                        .font(.headline)
                        .fixedSize(horizontal: false, vertical: true)
                    AppLocalizedText(item.bodyKey)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineSpacing(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }

            OnboardingTagFlowLayout(
                horizontalSpacing: 6,
                verticalSpacing: 6,
                isRightToLeft: layoutDirection == .rightToLeft
            ) {
                ForEach(item.highlightKeys, id: \.self) { key in
                    AppLocalizedText(key)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.primary.opacity(0.78))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(chipFill, in: Capsule())
                        .overlay(Capsule().strokeBorder(chipBorder, lineWidth: 0.5))
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(cardFill, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(cardBorder, lineWidth: isHovering ? 1.15 : 0.85)
        )
        .shadow(
            color: Color.black.opacity(colorScheme == .dark ? 0.18 : 0.05),
            radius: isHovering ? 10 : 5,
            y: isHovering ? 4 : 2
        )
        .scaleEffect(reduceMotion || !isHovering ? 1 : 1.008)
        .animation(reduceMotion ? nil : ZislaMotion.hover, value: isHovering)
        .onHover { isHovering = $0 }
        .onboardingReveal(delay: revealDelay)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("onboarding-feature-\(item.id)")
    }

    private var cardFill: Color {
        if reduceTransparency {
            return colorScheme == .dark ? Color(white: 0.17) : Color(white: 0.96)
        }
        if colorScheme == .dark {
            return Color.black.opacity(isHovering ? 0.34 : 0.26)
        }
        return Color.white.opacity(isHovering ? 0.68 : 0.54)
    }

    private var cardBorder: Color {
        if isHovering {
            return item.accentColor.opacity(colorScheme == .dark ? 0.55 : 0.42)
        }
        return colorScheme == .dark ? Color.white.opacity(0.14) : Color.white.opacity(0.72)
    }

    private var chipFill: Color {
        if reduceTransparency {
            return colorScheme == .dark ? Color(white: 0.24) : Color(white: 0.90)
        }
        return colorScheme == .dark ? Color.white.opacity(0.08) : Color.black.opacity(0.05)
    }

    private var chipBorder: Color {
        colorScheme == .dark ? Color.white.opacity(0.10) : Color.black.opacity(0.07)
    }
}

private struct OnboardingTagFlowLayout: Layout {
    var horizontalSpacing: CGFloat = 6
    var verticalSpacing: CGFloat = 6
    var isRightToLeft: Bool = false

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var currentX: CGFloat = 0
        var currentY: CGFloat = 0
        var rowHeight: CGFloat = 0
        var usedWidth: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if currentX > 0, currentX + size.width > maxWidth {
                currentX = 0
                currentY += rowHeight + verticalSpacing
                rowHeight = 0
            }
            usedWidth = max(usedWidth, currentX + size.width)
            currentX += size.width + horizontalSpacing
            rowHeight = max(rowHeight, size.height)
        }
        return CGSize(width: min(usedWidth, maxWidth), height: currentY + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var rows: [[(subview: LayoutSubview, size: CGSize)]] = []
        var currentRow: [(subview: LayoutSubview, size: CGSize)] = []
        var currentWidth: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            let extra = currentRow.isEmpty ? size.width : horizontalSpacing + size.width
            if !currentRow.isEmpty, currentWidth + extra > bounds.width {
                rows.append(currentRow)
                currentRow = [(subview, size)]
                currentWidth = size.width
            } else {
                currentRow.append((subview, size))
                currentWidth += extra
            }
        }
        if !currentRow.isEmpty { rows.append(currentRow) }

        var currentY = bounds.minY
        for row in rows {
            let rowHeight = row.map(\.size.height).max() ?? 0
            var cursorX = isRightToLeft ? bounds.maxX : bounds.minX
            for item in row {
                let originX = isRightToLeft ? cursorX - item.size.width : cursorX
                let originY = currentY + (rowHeight - item.size.height) / 2
                item.subview.place(
                    at: CGPoint(x: originX, y: originY),
                    proposal: ProposedViewSize(item.size)
                )
                cursorX = isRightToLeft
                    ? originX - horizontalSpacing
                    : originX + item.size.width + horizontalSpacing
            }
            currentY += rowHeight + verticalSpacing
        }
    }
}

private struct FirstLaunchOnboardingReveal: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isVisible = false
    let delay: Double

    func body(content: Content) -> some View {
        content
            .opacity(reduceMotion || isVisible ? 1 : 0)
            .offset(y: reduceMotion || isVisible ? 0 : 12)
            .animation(
                reduceMotion ? nil : ZislaMotion.settingsPageSwitch.delay(delay),
                value: isVisible
            )
            .onAppear { isVisible = true }
    }
}

private extension View {
    func onboardingReveal(delay: Double) -> some View {
        modifier(FirstLaunchOnboardingReveal(delay: delay))
    }

    func onboardingButtonFeedback() -> some View {
        modifier(FirstLaunchOnboardingButtonFeedback())
    }
}

private struct FirstLaunchOnboardingButtonFeedback: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovering = false

    func body(content: Content) -> some View {
        content
            .scaleEffect(reduceMotion || !isHovering ? 1 : 1.02)
            .animation(reduceMotion ? nil : ZislaMotion.hover, value: isHovering)
            .onHover { isHovering = $0 }
    }
}
