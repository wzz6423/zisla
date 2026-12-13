import SwiftUI
import ZislaCore
import ZislaKit

private struct SettingsSearchTargetKey: EnvironmentKey {
    static let defaultValue: SettingsSearchAnchor? = nil
}

private struct SettingsScrollTopRecedeKey: EnvironmentKey {
    static let defaultValue: SettingsScrollTopRecede? = nil
}

extension EnvironmentValues {
    var settingsSearchTarget: SettingsSearchAnchor? {
        get { self[SettingsSearchTargetKey.self] }
        set { self[SettingsSearchTargetKey.self] = newValue }
    }

    var settingsScrollTopRecede: SettingsScrollTopRecede? {
        get { self[SettingsScrollTopRecedeKey.self] }
        set { self[SettingsScrollTopRecedeKey.self] = newValue }
    }
}

enum SettingsScrollTopRecede: Sendable {
    case standard, contained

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
            minimumScale: minimumScale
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
        style: Self = .standard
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
                // Disclosure groups clip their contents to the unscaled row width.
                let delta = (defaultMaximumScale - 1) * eased
                return style == .contained ? 1 - delta : 1 + delta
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
    @Environment(\.settingsScrollTopRecede) private var style
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @ViewBuilder
    func body(content: Content) -> some View {
        if let style, !reduceMotion {
            let zone = topZone
            let bottom = bottomZone
            let margin = exitMargin
            let scaleAnchor = anchor
            content.visualEffect { effect, proxy in
                let frame = proxy.frame(in: .scrollView(axis: .vertical))
                let viewportHeight = proxy.bounds(of: .scrollView(axis: .vertical))?.height
                let factor = SettingsScrollTopRecede.scale(
                    minY: frame.minY,
                    maxY: frame.maxY,
                    viewportHeight: viewportHeight,
                    topZone: zone,
                    bottomZone: bottom,
                    exitMargin: margin,
                    style: style
                )
                return effect.scaleEffect(factor, anchor: scaleAnchor)
            }
        } else {
            content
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
    @Environment(\.islandVisualStyle) private var visualStyle
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @State private var scrolledTarget: SettingsSearchAnchor?

    private var softensScrollEdges: Bool {
        // Avoid applying NSScrollView.layer.mask and edge CIGaussianBlur layers when
        // translucent Liquid Glass controls render inside the scroll view.
        if #available(macOS 26, *), visualStyle == .transparent, !reduceTransparency {
            return false
        }
        return true
    }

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
            .thinScrollChrome(scrollerStyle: scrollerStyle, softensEdges: softensScrollEdges)
            .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
            .environment(\.settingsSearchTarget, target)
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
