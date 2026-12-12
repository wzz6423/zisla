import SwiftUI
import ZislaKit

private struct SettingsSearchTargetKey: EnvironmentKey {
    static let defaultValue: SettingsSearchAnchor? = nil
}

private struct SettingsScrollTopRecedeEnabledKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    var settingsSearchTarget: SettingsSearchAnchor? {
        get { self[SettingsSearchTargetKey.self] }
        set { self[SettingsSearchTargetKey.self] = newValue }
    }

    var settingsScrollTopRecedeEnabled: Bool {
        get { self[SettingsScrollTopRecedeEnabledKey.self] }
        set { self[SettingsScrollTopRecedeEnabledKey.self] = newValue }
    }
}

enum SettingsScrollTopRecede {
    static let coordinateSpaceName = "settings-scroll-viewport"
    static let defaultTopZone: CGFloat = 76
    static let headingTopZone: CGFloat = 24
    static let defaultExitMargin: CGFloat = 24
    static let defaultMinimumScale: CGFloat = 0.93

    nonisolated static func scale(
        minY: CGFloat,
        topZone: CGFloat = defaultTopZone,
        exitMargin: CGFloat = defaultExitMargin,
        minimumScale: CGFloat = defaultMinimumScale
    ) -> CGFloat {
        guard minY < topZone else { return 1 }
        let span = max(1, topZone + exitMargin)
        let progress = min(1, max(0, (topZone - minY) / span))
        let eased = progress * progress
        return 1 - (1 - minimumScale) * eased
    }
}

private struct SettingsScrollTopRecedeModifier: ViewModifier {
    let topZone: CGFloat
    let exitMargin: CGFloat
    let anchor: UnitPoint
    @Environment(\.settingsScrollTopRecedeEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        let active = isEnabled && !reduceMotion
        let zone = topZone
        let margin = exitMargin
        let scaleAnchor = anchor
        content.visualEffect { effect, proxy in
            let factor: CGFloat = if active {
                SettingsScrollTopRecede.scale(
                    minY: proxy.frame(in: .named(SettingsScrollTopRecede.coordinateSpaceName)).minY,
                    topZone: zone,
                    exitMargin: margin
                )
            } else {
                1
            }
            return effect.scaleEffect(factor, anchor: scaleAnchor)
        }
    }
}

private struct SettingsSearchLayoutKey: PreferenceKey {
    static let defaultValue: [SettingsSearchAnchor: CGRect] = [:]

    static func reduce(value: inout [SettingsSearchAnchor: CGRect], nextValue: () -> [SettingsSearchAnchor: CGRect]) {
        value.merge(nextValue(), uniquingKeysWith: { _, latest in latest })
    }
}

private struct SettingsSearchAnchorModifier: ViewModifier {
    let anchor: SettingsSearchAnchor
    @Environment(\.settingsSearchTarget) private var target

    func body(content: Content) -> some View {
        content
            .id(anchor)
            .background {
                if target == anchor {
                    GeometryReader { geometry in
                        Color.clear.preference(
                            key: SettingsSearchLayoutKey.self,
                            value: [anchor: geometry.frame(in: .named("settings-search-content"))]
                        )
                    }
                }
            }
    }
}

extension View {
    func settingsSearchAnchor(_ anchor: SettingsSearchAnchor) -> some View {
        modifier(SettingsSearchAnchorModifier(anchor: anchor))
    }

    func settingsScrollTopRecede(
        topZone: CGFloat = SettingsScrollTopRecede.defaultTopZone,
        exitMargin: CGFloat = SettingsScrollTopRecede.defaultExitMargin,
        anchor: UnitPoint = .center
    ) -> some View {
        modifier(SettingsScrollTopRecedeModifier(topZone: topZone, exitMargin: exitMargin, anchor: anchor))
    }
}

struct SettingsSearchScrollView<Content: View>: View {
    let target: SettingsSearchAnchor?
    let resetID: String
    var scrollsContent = true
    var scrollerStyle: NSScroller.Style = .legacy
    @ViewBuilder var content: () -> Content

    @ViewBuilder
    var body: some View {
        if scrollsContent {
            scrollingContent
        } else {
            content()
                .environment(\.settingsSearchTarget, target)
        }
    }

    private var scrollingContent: some View {
        ScrollViewReader { proxy in
            ScrollView {
                content()
                    .coordinateSpace(name: "settings-search-content")
            }
            .id(resetID)
            .coordinateSpace(name: SettingsScrollTopRecede.coordinateSpaceName)
            .thinScrollChrome(scrollerStyle: scrollerStyle, softensEdges: true)
            .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
            .environment(\.settingsSearchTarget, target)
            .environment(\.settingsScrollTopRecedeEnabled, true)
            .onPreferenceChange(SettingsSearchLayoutKey.self) { frames in
                guard let target, let frame = frames[target], frame.height > 0 else { return }
                // A mounted page can still have no scrollable layout; wait for the destination's geometry.
                var transaction = Transaction(animation: nil)
                transaction.disablesAnimations = true
                withTransaction(transaction) {
                    proxy.scrollTo(target, anchor: .center)
                }
            }
        }
    }
}
