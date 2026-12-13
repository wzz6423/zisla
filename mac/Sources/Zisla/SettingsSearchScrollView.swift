import SwiftUI
import ZislaCore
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
    static let sidebarContentSpace = "settings-sidebar-content"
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
        restingMinY: CGFloat? = nil,
        bottomZone: CGFloat = defaultBottomZone,
        exitMargin: CGFloat = defaultExitMargin,
        minimumScale: CGFloat = defaultMinimumScale,
        maximumScale: CGFloat = defaultMaximumScale
    ) -> CGFloat {
        let topZone = min(topZone, restingMinY ?? topZone)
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
    let scaleRange: ClosedRange<CGFloat>
    let anchor: UnitPoint
    @Environment(\.settingsScrollTopRecedeEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @ViewBuilder
    func body(content: Content) -> some View {
        let active = isEnabled && !reduceMotion
        if active {
            let zone = topZone
            let bottom = bottomZone
            let margin = exitMargin
            let range = scaleRange
            let scaleAnchor = anchor
            content.visualEffect { effect, proxy in
                let frame = proxy.frame(in: .scrollView(axis: .vertical))
                let viewportHeight = proxy.bounds(of: .scrollView(axis: .vertical))?.height
                // Limit the top effect to the distance each row can travel from its resting position.
                let sidebar = proxy.bounds(of: .named(SettingsScrollTopRecede.sidebarContentSpace))
                let factor = SettingsScrollTopRecede.scale(
                    minY: frame.minY,
                    maxY: frame.maxY,
                    viewportHeight: viewportHeight,
                    topZone: zone,
                    restingMinY: sidebar.map { -$0.minY },
                    bottomZone: bottom,
                    exitMargin: margin,
                    minimumScale: range.lowerBound,
                    maximumScale: range.upperBound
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
        scaleRange: ClosedRange<CGFloat> = SettingsScrollTopRecede.defaultMinimumScale...SettingsScrollTopRecede.defaultMaximumScale,
        anchor: UnitPoint = .center
    ) -> some View {
        modifier(SettingsScrollTopRecedeModifier(topZone: topZone, bottomZone: bottomZone, exitMargin: exitMargin,
                                                 scaleRange: scaleRange, anchor: anchor))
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
