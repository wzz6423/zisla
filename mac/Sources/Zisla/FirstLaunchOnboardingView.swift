import SwiftUI
import ZislaCore
import ZislaKit

struct FirstLaunchOnboardingView: View {
    @ObservedObject var session: FirstLaunchOnboardingSession
    @ObservedObject var screen: FirstLaunchOnboardingScreen
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.locale) private var locale
    @Environment(\.layoutDirection) private var layoutDirection
    @State private var pageTransitionDirection: CGFloat = 1
    @State private var transitionAccentProgress: CGFloat = 1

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
            FirstLaunchOnboardingBackdrop()
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
        .ignoresSafeArea()
        .task(id: reduceMotion) { session.start(reduceMotion: reduceMotion) }
        .onChange(of: session.page) { _, page in
            beginPageTransitionAccent()
            if page == .greeting { session.start(reduceMotion: reduceMotion) }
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
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    switch session.page {
                    case .greeting: greeting
                    case .introduction: introduction
                    case .permissions: EmptyView()
                    case .ready: ready
                    }
                }
                .frame(maxWidth: FirstLaunchOnboardingPresentation.readingWidth)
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
        VStack(alignment: .leading, spacing: 20) {
            heading("onboarding.introduction.title", body: "onboarding.introduction.body")
                .onboardingReveal(delay: 0)
            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: 280), spacing: 14, alignment: .top)],
                alignment: .leading,
                spacing: 14
            ) {
                feature("island", symbol: "rectangle.topthird.inset.filled", color: Color(nsColor: .systemBlue), revealDelay: 0.06)
                feature("capture", symbol: "camera.viewfinder", color: Color(nsColor: .systemIndigo), revealDelay: 0.10)
                feature("tools", symbol: "square.stack.3d.up", color: Color(nsColor: .systemOrange), revealDelay: 0.14)
                feature("media", symbol: "doc.text.fill", color: Color(nsColor: .systemRed), revealDelay: 0.18)
                feature("ai", symbol: "waveform", color: Color(nsColor: .systemPurple), revealDelay: 0.22)
                feature("companion", symbol: "pawprint.fill", color: Color(nsColor: .systemGreen), revealDelay: 0.26)
            }
        }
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

    private func feature(_ id: String, symbol: String, color: Color, revealDelay: Double) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(.white)
                .frame(width: 32, height: 32)
                .background(color, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 6) {
                AppLocalizedText("onboarding.feature.\(id).title").font(.headline)
                AppLocalizedText("onboarding.feature.\(id).body")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color.fillControl, in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.strokeCard))
        .onboardingReveal(delay: revealDelay)
    }

    private func localized(_ key: String) -> String {
        AppLocalization.string(key, locale: locale)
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
