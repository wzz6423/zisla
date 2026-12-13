import SwiftUI
import ZislaKit

private struct SettingsSearchTargetKey: EnvironmentKey {
    static let defaultValue: SettingsSearchAnchor? = nil
}

private struct SettingsScrollTopRecedeEnabledKey: EnvironmentKey {
    static let defaultValue = false
}

private struct SettingsScrollContentKey: EnvironmentKey {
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

    var settingsScrollContent: Bool {
        get { self[SettingsScrollContentKey.self] }
        set { self[SettingsScrollContentKey.self] = newValue }
    }
}

enum SettingsScrollTopRecede {
    static let coordinateSpaceName = "settings-scroll-viewport"
    static let defaultTopZone: CGFloat = 76
    static let defaultBottomZone: CGFloat = 76
    static let headingTopZone: CGFloat = 24
    static let defaultExitMargin: CGFloat = 24
    static let defaultMinimumScale: CGFloat = 0.90
    static let defaultMaximumScale: CGFloat = 1.04

    nonisolated static func scale(
        minY: CGFloat,
        topZone: CGFloat = defaultTopZone,
        exitMargin: CGFloat = defaultExitMargin,
        minimumScale: CGFloat = defaultMinimumScale
    ) -> CGFloat {
        scale(
            minY: minY,
            maxY: minY,
            viewportHeight: nil,
            topZone: topZone,
            bottomZone: 0,
            exitMargin: exitMargin,
            minimumScale: minimumScale,
            maximumScale: 1
        )
    }

    nonisolated static func scale(
        minY: CGFloat,
        maxY: CGFloat,
        viewportHeight: CGFloat?,
        topZone: CGFloat = defaultTopZone,
        bottomZone: CGFloat = defaultBottomZone,
        exitMargin: CGFloat = defaultExitMargin,
        minimumScale: CGFloat = defaultMinimumScale,
        maximumScale: CGFloat = defaultMaximumScale
    ) -> CGFloat {
        if topZone > 0, minY < topZone {
            let span = max(1, topZone + exitMargin)
            let progress = min(1, max(0, (topZone - minY) / span))
            let eased = progress * progress
            return 1 - (1 - minimumScale) * eased
        }
        if bottomZone > 0, let viewportHeight, viewportHeight > 0 {
            let bottomStart = viewportHeight - bottomZone
            if maxY > bottomStart {
                let span = max(1, bottomZone + exitMargin)
                let progress = min(1, max(0, (maxY - bottomStart) / span))
                let eased = progress * progress
                return 1 + (maximumScale - 1) * eased
            }
        }
        return 1
    }
}

private struct SettingsScrollTopRecedeModifier: ViewModifier {
    let topZone: CGFloat
    let bottomZone: CGFloat
    let exitMargin: CGFloat
    let anchor: UnitPoint
    @Environment(\.settingsScrollTopRecedeEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        let active = isEnabled && !reduceMotion
        let zone = topZone
        let bottom = bottomZone
        let margin = exitMargin
        let scaleAnchor = anchor
        content.visualEffect { effect, proxy in
            var factor: CGFloat = 1
            if active {
                let frame = proxy.frame(in: .scrollView(axis: .vertical))
                let viewportHeight = proxy.bounds(of: .scrollView(axis: .vertical))?.height
                factor = SettingsScrollTopRecede.scale(
                    minY: frame.minY,
                    maxY: frame.maxY,
                    viewportHeight: viewportHeight,
                    topZone: zone,
                    bottomZone: bottom,
                    exitMargin: margin
                )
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
        bottomZone: CGFloat = SettingsScrollTopRecede.defaultBottomZone,
        exitMargin: CGFloat = SettingsScrollTopRecede.defaultExitMargin,
        anchor: UnitPoint = .center
    ) -> some View {
        modifier(SettingsScrollTopRecedeModifier(topZone: topZone, bottomZone: bottomZone, exitMargin: exitMargin, anchor: anchor))
    }
}

struct SettingsSearchScrollView<Content: View>: View {
    let target: SettingsSearchAnchor?
    let resetID: String
    var scrollsContent = true
    var scrollerStyle: NSScroller.Style = .overlay
    @ViewBuilder var content: () -> Content
    @State private var scrolledTarget: SettingsSearchAnchor?

    @ViewBuilder
    var body: some View {
        if scrollsContent {
            scrollingContent
        } else {
            content()
                .environment(\.settingsSearchTarget, target)
                .environment(\.settingsScrollContent, false)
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
            .environment(\.settingsScrollContent, true)
            .environment(\.settingsScrollTopRecedeEnabled, true)
            .onChange(of: target) { _, _ in
                scrolledTarget = nil
            }
            .onChange(of: resetID) { _, _ in
                scrolledTarget = nil
            }
            .onPreferenceChange(SettingsSearchLayoutKey.self) { frames in
                guard let target, scrolledTarget != target, let frame = frames[target], frame.height > 0 else { return }
                // A deferred page can report the row at the origin before the preceding content mounts.
                if frame.minY > 0 { scrolledTarget = target }
                var transaction = Transaction(animation: nil)
                transaction.disablesAnimations = true
                withTransaction(transaction) {
                    proxy.scrollTo(target, anchor: .center)
                }
            }
        }
    }
}
