import CoreGraphics
import Foundation

public struct ScreenshotBeautifierRGB: Codable, Equatable, Sendable {
    public var red: Double
    public var green: Double
    public var blue: Double

    public init(red: Double, green: Double, blue: Double) {
        self.red = red
        self.green = green
        self.blue = blue
    }

    public func clamped() -> ScreenshotBeautifierRGB {
        ScreenshotBeautifierRGB(
            red: Self.clampUnit(red),
            green: Self.clampUnit(green),
            blue: Self.clampUnit(blue)
        )
    }

    private static func clampUnit(_ value: Double) -> Double {
        guard value.isFinite else { return 0 }
        return min(max(value, 0), 1)
    }
}

public enum ScreenshotBeautifierGradientPreset: String, CaseIterable, Codable, Equatable, Sendable, Identifiable {
    case aurora
    case sunset
    case ocean
    case meadow
    case graphite
    case porcelain

    public struct ColorStop: Equatable, Sendable {
        public let color: ScreenshotBeautifierRGB
        public let location: CGFloat

        public init(color: ScreenshotBeautifierRGB, location: CGFloat) {
            self.color = color
            self.location = location
        }
    }

    public var id: String { rawValue }

    public var titleKey: String {
        switch self {
        case .aurora: "晨曦"
        case .sunset: "落日"
        case .ocean: "深海"
        case .meadow: "青野"
        case .graphite: "石墨"
        case .porcelain: "素瓷"
        }
    }

    public var stops: [ColorStop] {
        switch self {
        case .aurora:
            [
                ColorStop(color: ScreenshotBeautifierRGB(red: 0.38, green: 0.44, blue: 0.96), location: 0),
                ColorStop(color: ScreenshotBeautifierRGB(red: 0.62, green: 0.42, blue: 0.94), location: 0.5),
                ColorStop(color: ScreenshotBeautifierRGB(red: 0.95, green: 0.60, blue: 0.78), location: 1),
            ]
        case .sunset:
            [
                ColorStop(color: ScreenshotBeautifierRGB(red: 0.98, green: 0.42, blue: 0.36), location: 0),
                ColorStop(color: ScreenshotBeautifierRGB(red: 0.99, green: 0.64, blue: 0.30), location: 0.52),
                ColorStop(color: ScreenshotBeautifierRGB(red: 0.99, green: 0.84, blue: 0.55), location: 1),
            ]
        case .ocean:
            [
                ColorStop(color: ScreenshotBeautifierRGB(red: 0.06, green: 0.16, blue: 0.34), location: 0),
                ColorStop(color: ScreenshotBeautifierRGB(red: 0.08, green: 0.42, blue: 0.62), location: 0.55),
                ColorStop(color: ScreenshotBeautifierRGB(red: 0.24, green: 0.72, blue: 0.78), location: 1),
            ]
        case .meadow:
            [
                ColorStop(color: ScreenshotBeautifierRGB(red: 0.18, green: 0.44, blue: 0.34), location: 0),
                ColorStop(color: ScreenshotBeautifierRGB(red: 0.36, green: 0.68, blue: 0.48), location: 0.55),
                ColorStop(color: ScreenshotBeautifierRGB(red: 0.76, green: 0.88, blue: 0.64), location: 1),
            ]
        case .graphite:
            [
                ColorStop(color: ScreenshotBeautifierRGB(red: 0.11, green: 0.12, blue: 0.14), location: 0),
                ColorStop(color: ScreenshotBeautifierRGB(red: 0.20, green: 0.22, blue: 0.26), location: 0.55),
                ColorStop(color: ScreenshotBeautifierRGB(red: 0.32, green: 0.35, blue: 0.40), location: 1),
            ]
        case .porcelain:
            [
                ColorStop(color: ScreenshotBeautifierRGB(red: 0.94, green: 0.95, blue: 0.97), location: 0),
                ColorStop(color: ScreenshotBeautifierRGB(red: 0.88, green: 0.89, blue: 0.92), location: 0.55),
                ColorStop(color: ScreenshotBeautifierRGB(red: 0.82, green: 0.84, blue: 0.88), location: 1),
            ]
        }
    }
}

public enum ScreenshotBeautifierBackdrop: Codable, Equatable, Sendable {
    case gradient(ScreenshotBeautifierGradientPreset)
    case solid(ScreenshotBeautifierRGB)
    case image(path: String)
}

public enum ScreenshotBeautifierWindowChromeStyle: String, CaseIterable, Codable, Equatable, Sendable, Identifiable {
    case light
    case dark

    public var id: String { rawValue }

    public var titleKey: String {
        switch self {
        case .light: "浅色"
        case .dark: "深色"
        }
    }
}

public enum ScreenshotBeautifierAspectRatio: String, CaseIterable, Codable, Equatable, Sendable, Identifiable {
    case auto
    case ratio16x9 = "16:9"
    case ratio4x3 = "4:3"
    case ratio1x1 = "1:1"
    case ratio3x4 = "3:4"

    public var id: String { rawValue }

    public var numericValue: CGFloat? {
        switch self {
        case .auto: nil
        case .ratio16x9: 16.0 / 9.0
        case .ratio4x3: 4.0 / 3.0
        case .ratio1x1: 1.0
        case .ratio3x4: 3.0 / 4.0
        }
    }
}

public struct ScreenshotBeautifierStyle: Codable, Equatable, Sendable {
    public static let paddingRange: ClosedRange<CGFloat> = 0...160
    public static let cornerRadiusRange: ClosedRange<CGFloat> = 0...32
    public static let shadowRange: ClosedRange<Double> = 0...1
    public static let windowChromeHeight: CGFloat = 28

    public static let `default` = ScreenshotBeautifierStyle()

    public var isEnabled: Bool
    public var backdrop: ScreenshotBeautifierBackdrop
    public var padding: CGFloat
    public var cornerRadius: CGFloat
    public var shadowIntensity: Double
    public var showsWindowChrome: Bool
    public var windowChromeStyle: ScreenshotBeautifierWindowChromeStyle
    public var aspectRatio: ScreenshotBeautifierAspectRatio
    public var insetBorder: Bool

    public init(
        isEnabled: Bool = false,
        backdrop: ScreenshotBeautifierBackdrop = .gradient(.aurora),
        padding: CGFloat = 48,
        cornerRadius: CGFloat = 12,
        shadowIntensity: Double = 0.45,
        showsWindowChrome: Bool = false,
        windowChromeStyle: ScreenshotBeautifierWindowChromeStyle = .light,
        aspectRatio: ScreenshotBeautifierAspectRatio = .auto,
        insetBorder: Bool = true
    ) {
        self.isEnabled = isEnabled
        self.backdrop = backdrop
        self.padding = padding
        self.cornerRadius = cornerRadius
        self.shadowIntensity = shadowIntensity
        self.showsWindowChrome = showsWindowChrome
        self.windowChromeStyle = windowChromeStyle
        self.aspectRatio = aspectRatio
        self.insetBorder = insetBorder
    }

    public func sanitized() -> ScreenshotBeautifierStyle {
        var clampedBackdrop = backdrop
        if case .solid(let color) = backdrop {
            clampedBackdrop = .solid(color.clamped())
        }
        return ScreenshotBeautifierStyle(
            isEnabled: isEnabled,
            backdrop: clampedBackdrop,
            padding: Self.clamp(padding, to: Self.paddingRange, fallback: Self.default.padding),
            cornerRadius: Self.clamp(cornerRadius, to: Self.cornerRadiusRange, fallback: Self.default.cornerRadius),
            shadowIntensity: Self.clamp(shadowIntensity, to: Self.shadowRange, fallback: Self.default.shadowIntensity),
            showsWindowChrome: showsWindowChrome,
            windowChromeStyle: windowChromeStyle,
            aspectRatio: aspectRatio,
            insetBorder: insetBorder
        )
    }

    private static func clamp<T: BinaryFloatingPoint>(_ value: T, to range: ClosedRange<T>, fallback: T) -> T {
        guard value.isFinite else { return fallback }
        return min(max(value, range.lowerBound), range.upperBound)
    }
}
