import AppKit
import Combine
import CoreGraphics
import ZislaCore

/// Visual tone for the expanded Dynamic Island and shared glass surfaces.
public enum IslandSurfaceTone: String, CaseIterable, Sendable, Equatable, Hashable {
    case day
    case night

    public struct GradientStopSpec: Sendable, Equatable {
        public let white: CGFloat
        public let opacity: CGFloat
        public let location: CGFloat

        public init(white: CGFloat, opacity: CGFloat, location: CGFloat) {
            self.white = white
            self.opacity = opacity
            self.location = location
        }
    }

    public struct RegularGlassTint: Sendable, Equatable {
        public let white: CGFloat
        public let alpha: CGFloat

        public init(white: CGFloat, alpha: CGFloat) {
            self.white = white
            self.alpha = alpha
        }
    }

    public static func resolve(mode: AppearanceMode, systemIsDark: Bool) -> Self {
        switch mode {
        case .system: systemIsDark ? .night : .day
        case .light: .day
        case .dark: .night
        }
    }

    /// Tint applied to the `.regular` native Liquid Glass layer.
    public var regularLiquidGlassTint: RegularGlassTint {
        switch self {
        case .day: RegularGlassTint(white: 0, alpha: 0.23)
        case .night: RegularGlassTint(white: 0.08, alpha: 0.52)
        }
    }

    /// Alpha mask fading the `.regular` Liquid Glass layer toward the bottom edge.
    /// Day reveals more bottom refraction; night retains more smoked coverage.
    public var expandedLiquidGlassMaskStops: [GradientStopSpec] {
        switch self {
        case .day:
            [
                .init(white: 0, opacity: 1, location: 0),
                .init(white: 0, opacity: 1, location: 0.72),
                .init(white: 0, opacity: 0.92, location: 0.78),
                .init(white: 0, opacity: 0.70, location: 0.84),
                .init(white: 0, opacity: 0.38, location: 0.90),
                .init(white: 0, opacity: 0.12, location: 0.96),
                .init(white: 0, opacity: 0, location: 1),
            ]
        case .night:
            [
                .init(white: 0, opacity: 1, location: 0),
                .init(white: 0, opacity: 1, location: 0.76),
                .init(white: 0, opacity: 0.94, location: 0.82),
                .init(white: 0, opacity: 0.78, location: 0.88),
                .init(white: 0, opacity: 0.54, location: 0.94),
                .init(white: 0, opacity: 0.28, location: 1),
            ]
        }
    }

    /// Subtle body gradient layered under the solid-black crown on Liquid Glass surfaces.
    public var liquidGlassBodyVeilStops: [GradientStopSpec] {
        switch self {
        case .day:
            [
                .init(white: 1, opacity: 0, location: 0),
                .init(white: 1, opacity: 0, location: 0.42),
                .init(white: 1, opacity: 0.05, location: 0.74),
                .init(white: 1, opacity: 0.11, location: 1),
            ]
        case .night:
            [
                .init(white: 0.14, opacity: 0, location: 0),
                .init(white: 0.14, opacity: 0, location: 0.42),
                .init(white: 0.14, opacity: 0.26, location: 0.72),
                .init(white: 0.16, opacity: 0.38, location: 1),
            ]
        }
    }

    /// Overlay gradient for compact Liquid Glass surfaces (recording, transient notices, HUD).
    public var compactLiquidGlassOverlayStops: [GradientStopSpec] {
        switch self {
        case .day:
            [
                .init(white: 0, opacity: 0.15, location: 0),
                .init(white: 0, opacity: 0.08, location: 0.6),
                .init(white: 0, opacity: 0, location: 1),
            ]
        case .night:
            [
                .init(white: 0.08, opacity: 0.42, location: 0),
                .init(white: 0.14, opacity: 0.34, location: 0.6),
                .init(white: 0.16, opacity: 0.28, location: 1),
            ]
        }
    }

    /// Subtle body gradient layered between the frosted blur and the crown.
    public var frostedBodyVeilStops: [GradientStopSpec] {
        switch self {
        case .day:
            [
                .init(white: 1, opacity: 0, location: 0),
                .init(white: 1, opacity: 0, location: 0.42),
                .init(white: 1, opacity: 0.10, location: 0.72),
                .init(white: 1, opacity: 0.18, location: 1),
            ]
        case .night:
            [
                .init(white: 0.10, opacity: 0, location: 0),
                .init(white: 0.10, opacity: 0, location: 0.42),
                .init(white: 0.11, opacity: 0.34, location: 0.72),
                .init(white: 0.13, opacity: 0.42, location: 1),
            ]
        }
    }

    /// Opaque vertical gradient used when Reduce Transparency is enabled.
    public var opaqueFallbackStops: [GradientStopSpec] {
        switch self {
        case .day:
            [
                .init(white: 0, opacity: 1, location: 0),
                .init(white: 0, opacity: 1, location: 0.40),
                .init(white: 0.22, opacity: 1, location: 0.62),
                .init(white: 0.34, opacity: 1, location: 1),
            ]
        case .night:
            [
                .init(white: 0, opacity: 1, location: 0),
                .init(white: 0, opacity: 1, location: 0.40),
                .init(white: 0.10, opacity: 1, location: 0.62),
                .init(white: 0.16, opacity: 1, location: 1),
            ]
        }
    }

    /// Opaque fallback white level for vertical compact side surfaces.
    public var compactSideOpaqueWhite: CGFloat {
        switch self {
        case .day: 0.26
        case .night: 0.10
        }
    }

    /// Extra dark-gray scrim beneath floating Liquid Glass card/input chrome in night mode.
    public var glassCardNightScrimOpacity: CGFloat {
        switch self {
        case .day: 0
        case .night: 0.24
        }
    }

    /// White lift tint applied to frosted card and input surfaces.
    public func frostedCardTintOpacity(isInput: Bool) -> CGFloat {
        switch self {
        case .day: isInput ? 0.05 : 0.08
        case .night: isInput ? 0.03 : 0.05
        }
    }
}

/// Publishes the resolved application effective appearance so dark-pinned island panels
/// can react to macOS and Settings appearance changes.
@MainActor
public final class SystemAppearanceObserver: ObservableObject {
    public static let shared = SystemAppearanceObserver()

    @Published public private(set) var isDark: Bool
    private let isDarkProvider: @MainActor () -> Bool
    private var observation: NSKeyValueObservation?

    public init(
        application: NSApplication? = nil,
        isDarkProvider: (@MainActor () -> Bool)? = nil
    ) {
        if let isDarkProvider {
            self.isDarkProvider = isDarkProvider
            isDark = isDarkProvider()
        } else {
            let app = application ?? NSApplication.shared
            let provider: @MainActor () -> Bool = { [weak app] in
                (app ?? NSApplication.shared).effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            }
            self.isDarkProvider = provider
            isDark = provider()
            observation = app.observe(\.effectiveAppearance, options: [.new]) { [weak self] _, _ in
                Task { @MainActor [weak self] in
                    self?.refresh()
                }
            }
        }
    }

    public func refresh() {
        let updated = isDarkProvider()
        if isDark != updated {
            isDark = updated
        }
    }

    public func surfaceTone(for mode: AppearanceMode) -> IslandSurfaceTone {
        IslandSurfaceTone.resolve(mode: mode, systemIsDark: isDark)
    }
}
