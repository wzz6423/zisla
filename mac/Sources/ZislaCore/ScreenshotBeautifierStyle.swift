import CoreGraphics
import Foundation

public struct ScreenshotRGB: Codable, Equatable, Sendable {
    public var red: Double
    public var green: Double
    public var blue: Double

    public init(red: Double, green: Double, blue: Double) {
        self.red = red
        self.green = green
        self.blue = blue
    }

    public func clamped() -> ScreenshotRGB {
        ScreenshotRGB(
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

public enum ScreenshotMacDeviceModel: String, Codable, CaseIterable, Equatable, Sendable, Identifiable {
    case macBookPro
    case macBookProDynamicIsland
    case macBookAir
    case macBookNeo
    case iMac
    case studioDisplay

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .macBookPro: "MacBook Pro"
        case .macBookProDynamicIsland: "MacBook Pro 灵动岛"
        case .macBookAir: "MacBook Air"
        case .macBookNeo: "MacBook Neo"
        case .iMac: "iMac"
        case .studioDisplay: "Studio Display"
        }
    }

    public var titleKey: String? {
        switch self {
        case .macBookProDynamicIsland: "MacBook Pro 灵动岛"
        case .macBookPro, .macBookAir, .macBookNeo, .iMac, .studioDisplay: nil
        }
    }

    public var symbolName: String {
        switch self {
        case .macBookPro, .macBookProDynamicIsland: "macbook.gen2"
        case .macBookAir, .macBookNeo: "macbook"
        case .iMac: "desktopcomputer"
        case .studioDisplay: "display"
        }
    }

    public var screenAspectRange: ClosedRange<CGFloat> {
        switch self {
        case .macBookPro, .macBookProDynamicIsland, .macBookAir: 1.54...1.60
        case .macBookNeo: 1.56...1.62
        case .iMac, .studioDisplay: 1.72...1.80
        }
    }

    public var availableFinishes: [ScreenshotMacDeviceFinish] {
        switch self {
        case .macBookPro, .macBookProDynamicIsland: [.spaceBlack, .silver]
        case .macBookAir: [.skyBlue, .midnight, .starlight, .silver]
        case .macBookNeo: [.blush, .citrus, .indigo, .silver]
        case .iMac: [.silver, .blue, .purple, .pink, .orange, .yellow, .green]
        case .studioDisplay: [.silver, .spaceBlack]
        }
    }

    public var defaultFinish: ScreenshotMacDeviceFinish {
        switch self {
        case .macBookPro, .macBookProDynamicIsland: .spaceBlack
        case .macBookAir: .skyBlue
        case .macBookNeo: .blush
        case .iMac: .blue
        case .studioDisplay: .silver
        }
    }
}

public enum ScreenshotMacDeviceFinish: String, Codable, CaseIterable, Equatable, Sendable, Identifiable {
    case spaceBlack
    case silver
    case midnight
    case starlight
    case skyBlue
    case blush
    case citrus
    case indigo
    case blue
    case purple
    case pink
    case orange
    case yellow
    case green

    public struct Palette: Equatable, Sendable {
        public let shellLight: ScreenshotRGB
        public let shellMid: ScreenshotRGB
        public let shellDark: ScreenshotRGB
        public let edgeHighlight: ScreenshotRGB
        public let edgeShadow: ScreenshotRGB
        public let chinTop: ScreenshotRGB
        public let chinBottom: ScreenshotRGB
        public let standLight: ScreenshotRGB
        public let standMid: ScreenshotRGB
        public let standDark: ScreenshotRGB
        public let swatchColor: ScreenshotRGB
        public let isDark: Bool
    }

    public var id: String { rawValue }

    public var titleKey: String {
        switch self {
        case .spaceBlack: "深空黑"
        case .silver: "银色"
        case .midnight: "午夜色"
        case .starlight: "星光色"
        case .skyBlue: "天蓝色"
        case .blush: "桃粉色"
        case .citrus: "柑橘黄"
        case .indigo: "靛蓝色"
        case .blue: "蓝色"
        case .purple: "紫色"
        case .pink: "粉色"
        case .orange: "橙色"
        case .yellow: "黄色"
        case .green: "绿色"
        }
    }

    public func resolvedFinish(for model: ScreenshotMacDeviceModel) -> ScreenshotMacDeviceFinish {
        model.availableFinishes.contains(self) ? self : model.defaultFinish
    }

    public var palette: Palette {
        switch self {
        case .spaceBlack:
            Palette(
                shellLight: ScreenshotRGB(red: 0.30, green: 0.31, blue: 0.33),
                shellMid: ScreenshotRGB(red: 0.18, green: 0.19, blue: 0.21),
                shellDark: ScreenshotRGB(red: 0.11, green: 0.11, blue: 0.13),
                edgeHighlight: ScreenshotRGB(red: 0.44, green: 0.45, blue: 0.48),
                edgeShadow: ScreenshotRGB(red: 0.05, green: 0.05, blue: 0.06),
                chinTop: ScreenshotRGB(red: 0.25, green: 0.26, blue: 0.28),
                chinBottom: ScreenshotRGB(red: 0.17, green: 0.18, blue: 0.20),
                standLight: ScreenshotRGB(red: 0.31, green: 0.32, blue: 0.34),
                standMid: ScreenshotRGB(red: 0.20, green: 0.21, blue: 0.23),
                standDark: ScreenshotRGB(red: 0.12, green: 0.13, blue: 0.15),
                swatchColor: ScreenshotRGB(red: 0.19, green: 0.20, blue: 0.22),
                isDark: true
            )
        case .silver:
            Palette(
                shellLight: ScreenshotRGB(red: 0.91, green: 0.92, blue: 0.94),
                shellMid: ScreenshotRGB(red: 0.80, green: 0.82, blue: 0.84),
                shellDark: ScreenshotRGB(red: 0.66, green: 0.68, blue: 0.71),
                edgeHighlight: ScreenshotRGB(red: 0.98, green: 0.98, blue: 0.99),
                edgeShadow: ScreenshotRGB(red: 0.48, green: 0.50, blue: 0.53),
                chinTop: ScreenshotRGB(red: 0.87, green: 0.88, blue: 0.90),
                chinBottom: ScreenshotRGB(red: 0.76, green: 0.78, blue: 0.81),
                standLight: ScreenshotRGB(red: 0.93, green: 0.94, blue: 0.95),
                standMid: ScreenshotRGB(red: 0.81, green: 0.83, blue: 0.85),
                standDark: ScreenshotRGB(red: 0.67, green: 0.69, blue: 0.72),
                swatchColor: ScreenshotRGB(red: 0.83, green: 0.84, blue: 0.86),
                isDark: false
            )
        case .midnight:
            Palette(
                shellLight: ScreenshotRGB(red: 0.26, green: 0.30, blue: 0.39),
                shellMid: ScreenshotRGB(red: 0.15, green: 0.18, blue: 0.26),
                shellDark: ScreenshotRGB(red: 0.09, green: 0.11, blue: 0.17),
                edgeHighlight: ScreenshotRGB(red: 0.41, green: 0.46, blue: 0.58),
                edgeShadow: ScreenshotRGB(red: 0.04, green: 0.05, blue: 0.09),
                chinTop: ScreenshotRGB(red: 0.23, green: 0.28, blue: 0.39),
                chinBottom: ScreenshotRGB(red: 0.15, green: 0.19, blue: 0.29),
                standLight: ScreenshotRGB(red: 0.28, green: 0.33, blue: 0.43),
                standMid: ScreenshotRGB(red: 0.17, green: 0.21, blue: 0.30),
                standDark: ScreenshotRGB(red: 0.10, green: 0.13, blue: 0.20),
                swatchColor: ScreenshotRGB(red: 0.17, green: 0.21, blue: 0.30),
                isDark: true
            )
        case .starlight:
            Palette(
                shellLight: ScreenshotRGB(red: 0.95, green: 0.92, blue: 0.87),
                shellMid: ScreenshotRGB(red: 0.86, green: 0.82, blue: 0.76),
                shellDark: ScreenshotRGB(red: 0.73, green: 0.69, blue: 0.63),
                edgeHighlight: ScreenshotRGB(red: 0.99, green: 0.97, blue: 0.94),
                edgeShadow: ScreenshotRGB(red: 0.56, green: 0.52, blue: 0.46),
                chinTop: ScreenshotRGB(red: 0.92, green: 0.88, blue: 0.82),
                chinBottom: ScreenshotRGB(red: 0.82, green: 0.78, blue: 0.71),
                standLight: ScreenshotRGB(red: 0.95, green: 0.93, blue: 0.88),
                standMid: ScreenshotRGB(red: 0.86, green: 0.82, blue: 0.76),
                standDark: ScreenshotRGB(red: 0.73, green: 0.69, blue: 0.62),
                swatchColor: ScreenshotRGB(red: 0.88, green: 0.84, blue: 0.78),
                isDark: false
            )
        case .skyBlue:
            Palette(
                shellLight: ScreenshotRGB(red: 0.83, green: 0.89, blue: 0.94),
                shellMid: ScreenshotRGB(red: 0.71, green: 0.79, blue: 0.87),
                shellDark: ScreenshotRGB(red: 0.55, green: 0.64, blue: 0.74),
                edgeHighlight: ScreenshotRGB(red: 0.93, green: 0.96, blue: 0.99),
                edgeShadow: ScreenshotRGB(red: 0.38, green: 0.46, blue: 0.55),
                chinTop: ScreenshotRGB(red: 0.77, green: 0.84, blue: 0.91),
                chinBottom: ScreenshotRGB(red: 0.65, green: 0.74, blue: 0.83),
                standLight: ScreenshotRGB(red: 0.84, green: 0.90, blue: 0.95),
                standMid: ScreenshotRGB(red: 0.71, green: 0.79, blue: 0.87),
                standDark: ScreenshotRGB(red: 0.56, green: 0.65, blue: 0.75),
                swatchColor: ScreenshotRGB(red: 0.74, green: 0.82, blue: 0.90),
                isDark: false
            )
        case .blush:
            Palette(
                shellLight: ScreenshotRGB(red: 0.96, green: 0.82, blue: 0.84),
                shellMid: ScreenshotRGB(red: 0.91, green: 0.70, blue: 0.73),
                shellDark: ScreenshotRGB(red: 0.79, green: 0.54, blue: 0.58),
                edgeHighlight: ScreenshotRGB(red: 0.99, green: 0.92, blue: 0.93),
                edgeShadow: ScreenshotRGB(red: 0.57, green: 0.36, blue: 0.40),
                chinTop: ScreenshotRGB(red: 0.94, green: 0.78, blue: 0.81),
                chinBottom: ScreenshotRGB(red: 0.86, green: 0.65, blue: 0.69),
                standLight: ScreenshotRGB(red: 0.95, green: 0.81, blue: 0.83),
                standMid: ScreenshotRGB(red: 0.89, green: 0.68, blue: 0.72),
                standDark: ScreenshotRGB(red: 0.77, green: 0.53, blue: 0.58),
                swatchColor: ScreenshotRGB(red: 0.92, green: 0.73, blue: 0.76),
                isDark: false
            )
        case .citrus:
            Palette(
                shellLight: ScreenshotRGB(red: 0.91, green: 0.95, blue: 0.62),
                shellMid: ScreenshotRGB(red: 0.83, green: 0.89, blue: 0.42),
                shellDark: ScreenshotRGB(red: 0.67, green: 0.75, blue: 0.27),
                edgeHighlight: ScreenshotRGB(red: 0.97, green: 0.99, blue: 0.82),
                edgeShadow: ScreenshotRGB(red: 0.45, green: 0.52, blue: 0.16),
                chinTop: ScreenshotRGB(red: 0.88, green: 0.93, blue: 0.55),
                chinBottom: ScreenshotRGB(red: 0.79, green: 0.85, blue: 0.38),
                standLight: ScreenshotRGB(red: 0.90, green: 0.94, blue: 0.60),
                standMid: ScreenshotRGB(red: 0.81, green: 0.87, blue: 0.41),
                standDark: ScreenshotRGB(red: 0.65, green: 0.73, blue: 0.26),
                swatchColor: ScreenshotRGB(red: 0.84, green: 0.90, blue: 0.44),
                isDark: false
            )
        case .indigo:
            Palette(
                shellLight: ScreenshotRGB(red: 0.37, green: 0.42, blue: 0.64),
                shellMid: ScreenshotRGB(red: 0.23, green: 0.27, blue: 0.46),
                shellDark: ScreenshotRGB(red: 0.14, green: 0.17, blue: 0.32),
                edgeHighlight: ScreenshotRGB(red: 0.55, green: 0.60, blue: 0.80),
                edgeShadow: ScreenshotRGB(red: 0.07, green: 0.09, blue: 0.19),
                chinTop: ScreenshotRGB(red: 0.34, green: 0.39, blue: 0.61),
                chinBottom: ScreenshotRGB(red: 0.22, green: 0.26, blue: 0.45),
                standLight: ScreenshotRGB(red: 0.38, green: 0.43, blue: 0.65),
                standMid: ScreenshotRGB(red: 0.24, green: 0.29, blue: 0.48),
                standDark: ScreenshotRGB(red: 0.15, green: 0.18, blue: 0.33),
                swatchColor: ScreenshotRGB(red: 0.26, green: 0.30, blue: 0.51),
                isDark: true
            )
        case .blue:
            Palette(
                shellLight: ScreenshotRGB(red: 0.52, green: 0.70, blue: 0.86),
                shellMid: ScreenshotRGB(red: 0.34, green: 0.54, blue: 0.74),
                shellDark: ScreenshotRGB(red: 0.22, green: 0.40, blue: 0.60),
                edgeHighlight: ScreenshotRGB(red: 0.76, green: 0.87, blue: 0.96),
                edgeShadow: ScreenshotRGB(red: 0.14, green: 0.27, blue: 0.43),
                chinTop: ScreenshotRGB(red: 0.71, green: 0.81, blue: 0.90),
                chinBottom: ScreenshotRGB(red: 0.61, green: 0.73, blue: 0.85),
                standLight: ScreenshotRGB(red: 0.60, green: 0.76, blue: 0.89),
                standMid: ScreenshotRGB(red: 0.40, green: 0.59, blue: 0.78),
                standDark: ScreenshotRGB(red: 0.24, green: 0.42, blue: 0.62),
                swatchColor: ScreenshotRGB(red: 0.36, green: 0.57, blue: 0.77),
                isDark: true
            )
        case .purple:
            Palette(
                shellLight: ScreenshotRGB(red: 0.66, green: 0.62, blue: 0.86),
                shellMid: ScreenshotRGB(red: 0.50, green: 0.45, blue: 0.74),
                shellDark: ScreenshotRGB(red: 0.36, green: 0.32, blue: 0.59),
                edgeHighlight: ScreenshotRGB(red: 0.83, green: 0.80, blue: 0.95),
                edgeShadow: ScreenshotRGB(red: 0.24, green: 0.21, blue: 0.42),
                chinTop: ScreenshotRGB(red: 0.80, green: 0.77, blue: 0.91),
                chinBottom: ScreenshotRGB(red: 0.72, green: 0.68, blue: 0.86),
                standLight: ScreenshotRGB(red: 0.72, green: 0.68, blue: 0.89),
                standMid: ScreenshotRGB(red: 0.54, green: 0.49, blue: 0.76),
                standDark: ScreenshotRGB(red: 0.38, green: 0.33, blue: 0.61),
                swatchColor: ScreenshotRGB(red: 0.53, green: 0.48, blue: 0.76),
                isDark: true
            )
        case .pink:
            Palette(
                shellLight: ScreenshotRGB(red: 0.94, green: 0.63, blue: 0.69),
                shellMid: ScreenshotRGB(red: 0.86, green: 0.45, blue: 0.54),
                shellDark: ScreenshotRGB(red: 0.71, green: 0.31, blue: 0.40),
                edgeHighlight: ScreenshotRGB(red: 0.99, green: 0.83, blue: 0.87),
                edgeShadow: ScreenshotRGB(red: 0.51, green: 0.19, blue: 0.27),
                chinTop: ScreenshotRGB(red: 0.95, green: 0.79, blue: 0.82),
                chinBottom: ScreenshotRGB(red: 0.91, green: 0.70, blue: 0.74),
                standLight: ScreenshotRGB(red: 0.94, green: 0.67, blue: 0.72),
                standMid: ScreenshotRGB(red: 0.85, green: 0.49, blue: 0.58),
                standDark: ScreenshotRGB(red: 0.70, green: 0.33, blue: 0.42),
                swatchColor: ScreenshotRGB(red: 0.87, green: 0.49, blue: 0.57),
                isDark: false
            )
        case .orange:
            Palette(
                shellLight: ScreenshotRGB(red: 0.96, green: 0.69, blue: 0.56),
                shellMid: ScreenshotRGB(red: 0.89, green: 0.51, blue: 0.35),
                shellDark: ScreenshotRGB(red: 0.75, green: 0.36, blue: 0.22),
                edgeHighlight: ScreenshotRGB(red: 0.99, green: 0.85, blue: 0.77),
                edgeShadow: ScreenshotRGB(red: 0.54, green: 0.23, blue: 0.12),
                chinTop: ScreenshotRGB(red: 0.97, green: 0.82, blue: 0.73),
                chinBottom: ScreenshotRGB(red: 0.93, green: 0.73, blue: 0.62),
                standLight: ScreenshotRGB(red: 0.96, green: 0.73, blue: 0.60),
                standMid: ScreenshotRGB(red: 0.88, green: 0.54, blue: 0.38),
                standDark: ScreenshotRGB(red: 0.73, green: 0.37, blue: 0.23),
                swatchColor: ScreenshotRGB(red: 0.90, green: 0.54, blue: 0.37),
                isDark: false
            )
        case .yellow:
            Palette(
                shellLight: ScreenshotRGB(red: 0.96, green: 0.84, blue: 0.50),
                shellMid: ScreenshotRGB(red: 0.90, green: 0.72, blue: 0.28),
                shellDark: ScreenshotRGB(red: 0.76, green: 0.58, blue: 0.16),
                edgeHighlight: ScreenshotRGB(red: 0.99, green: 0.93, blue: 0.74),
                edgeShadow: ScreenshotRGB(red: 0.54, green: 0.39, blue: 0.08),
                chinTop: ScreenshotRGB(red: 0.97, green: 0.90, blue: 0.69),
                chinBottom: ScreenshotRGB(red: 0.93, green: 0.83, blue: 0.56),
                standLight: ScreenshotRGB(red: 0.96, green: 0.86, blue: 0.55),
                standMid: ScreenshotRGB(red: 0.89, green: 0.74, blue: 0.31),
                standDark: ScreenshotRGB(red: 0.74, green: 0.57, blue: 0.17),
                swatchColor: ScreenshotRGB(red: 0.92, green: 0.75, blue: 0.32),
                isDark: false
            )
        case .green:
            Palette(
                shellLight: ScreenshotRGB(red: 0.52, green: 0.77, blue: 0.68),
                shellMid: ScreenshotRGB(red: 0.31, green: 0.60, blue: 0.50),
                shellDark: ScreenshotRGB(red: 0.19, green: 0.44, blue: 0.36),
                edgeHighlight: ScreenshotRGB(red: 0.75, green: 0.90, blue: 0.84),
                edgeShadow: ScreenshotRGB(red: 0.10, green: 0.29, blue: 0.23),
                chinTop: ScreenshotRGB(red: 0.72, green: 0.85, blue: 0.79),
                chinBottom: ScreenshotRGB(red: 0.61, green: 0.77, blue: 0.70),
                standLight: ScreenshotRGB(red: 0.59, green: 0.81, blue: 0.73),
                standMid: ScreenshotRGB(red: 0.36, green: 0.64, blue: 0.54),
                standDark: ScreenshotRGB(red: 0.21, green: 0.46, blue: 0.38),
                swatchColor: ScreenshotRGB(red: 0.34, green: 0.63, blue: 0.53),
                isDark: true
            )
        }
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
        public let color: ScreenshotRGB
        public let location: CGFloat

        public init(color: ScreenshotRGB, location: CGFloat) {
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
                ColorStop(color: ScreenshotRGB(red: 0.38, green: 0.44, blue: 0.96), location: 0),
                ColorStop(color: ScreenshotRGB(red: 0.62, green: 0.42, blue: 0.94), location: 0.5),
                ColorStop(color: ScreenshotRGB(red: 0.95, green: 0.60, blue: 0.78), location: 1),
            ]
        case .sunset:
            [
                ColorStop(color: ScreenshotRGB(red: 0.98, green: 0.42, blue: 0.36), location: 0),
                ColorStop(color: ScreenshotRGB(red: 0.99, green: 0.64, blue: 0.30), location: 0.52),
                ColorStop(color: ScreenshotRGB(red: 0.99, green: 0.84, blue: 0.55), location: 1),
            ]
        case .ocean:
            [
                ColorStop(color: ScreenshotRGB(red: 0.06, green: 0.16, blue: 0.34), location: 0),
                ColorStop(color: ScreenshotRGB(red: 0.08, green: 0.42, blue: 0.62), location: 0.55),
                ColorStop(color: ScreenshotRGB(red: 0.24, green: 0.72, blue: 0.78), location: 1),
            ]
        case .meadow:
            [
                ColorStop(color: ScreenshotRGB(red: 0.18, green: 0.44, blue: 0.34), location: 0),
                ColorStop(color: ScreenshotRGB(red: 0.36, green: 0.68, blue: 0.48), location: 0.55),
                ColorStop(color: ScreenshotRGB(red: 0.76, green: 0.88, blue: 0.64), location: 1),
            ]
        case .graphite:
            [
                ColorStop(color: ScreenshotRGB(red: 0.11, green: 0.12, blue: 0.14), location: 0),
                ColorStop(color: ScreenshotRGB(red: 0.20, green: 0.22, blue: 0.26), location: 0.55),
                ColorStop(color: ScreenshotRGB(red: 0.32, green: 0.35, blue: 0.40), location: 1),
            ]
        case .porcelain:
            [
                ColorStop(color: ScreenshotRGB(red: 0.94, green: 0.95, blue: 0.97), location: 0),
                ColorStop(color: ScreenshotRGB(red: 0.88, green: 0.89, blue: 0.92), location: 0.55),
                ColorStop(color: ScreenshotRGB(red: 0.82, green: 0.84, blue: 0.88), location: 1),
            ]
        }
    }
}

public enum ScreenshotBeautifierBackdrop: Codable, Equatable, Sendable {
    case transparent
    case solid(ScreenshotRGB)
    case gradient(ScreenshotBeautifierGradientPreset)

    private enum CodingKeys: String, CodingKey {
        case transparent
        case solid
        case gradient
    }

    private enum PayloadKeys: String, CodingKey {
        case _0
    }

    public init(from decoder: Decoder) throws {
        // Legacy persisted styles may contain `.image` or unrecognized cases; fall back to `.transparent`.
        guard let container = try? decoder.container(keyedBy: CodingKeys.self) else {
            self = .transparent
            return
        }
        if container.contains(.transparent) {
            self = .transparent
        } else if container.contains(.solid),
                  let nested = try? container.nestedContainer(keyedBy: PayloadKeys.self, forKey: .solid),
                  let color = try? nested.decode(ScreenshotRGB.self, forKey: ._0) {
            self = .solid(color.clamped())
        } else if container.contains(.gradient),
                  let nested = try? container.nestedContainer(keyedBy: PayloadKeys.self, forKey: .gradient),
                  let rawPreset = try? nested.decode(String.self, forKey: ._0),
                  let preset = ScreenshotBeautifierGradientPreset(rawValue: rawPreset) {
            self = .gradient(preset)
        } else {
            self = .transparent
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .transparent:
            _ = container.nestedContainer(keyedBy: PayloadKeys.self, forKey: .transparent)
        case .solid(let color):
            var nested = container.nestedContainer(keyedBy: PayloadKeys.self, forKey: .solid)
            try nested.encode(color.clamped(), forKey: ._0)
        case .gradient(let preset):
            var nested = container.nestedContainer(keyedBy: PayloadKeys.self, forKey: .gradient)
            try nested.encode(preset.rawValue, forKey: ._0)
        }
    }
}

public struct ScreenshotBeautifierStyle: Codable, Equatable, Sendable {
    public static let paddingRange: ClosedRange<CGFloat> = 0...160

    public static let `default` = ScreenshotBeautifierStyle()

    public var isEnabled: Bool
    public var deviceModel: ScreenshotMacDeviceModel
    public var finish: ScreenshotMacDeviceFinish
    public var backdrop: ScreenshotBeautifierBackdrop
    public var padding: CGFloat

    public init(
        isEnabled: Bool = false,
        deviceModel: ScreenshotMacDeviceModel = .macBookPro,
        finish: ScreenshotMacDeviceFinish = .spaceBlack,
        backdrop: ScreenshotBeautifierBackdrop = .transparent,
        padding: CGFloat = 0
    ) {
        self.isEnabled = isEnabled
        self.deviceModel = deviceModel
        self.finish = finish
        self.backdrop = backdrop
        self.padding = padding
    }

    private enum CodingKeys: String, CodingKey {
        case isEnabled
        case deviceModel
        case finish
        case backdrop
        case padding
    }

    public init(from decoder: Decoder) throws {
        // Legacy persisted JSON may include removed keys (such as `shadowIntensity`); CodingKeys ignores them.
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let isEnabled = try container.decodeIfPresent(Bool.self, forKey: .isEnabled) ?? Self.default.isEnabled
        let deviceRaw = try container.decodeIfPresent(String.self, forKey: .deviceModel)
        let deviceModel = deviceRaw.flatMap(ScreenshotMacDeviceModel.init(rawValue:)) ?? Self.default.deviceModel
        let finishRaw = try container.decodeIfPresent(String.self, forKey: .finish)
        let finish = finishRaw.flatMap(ScreenshotMacDeviceFinish.init(rawValue:)) ?? Self.default.finish
        let backdrop = try container.decodeIfPresent(ScreenshotBeautifierBackdrop.self, forKey: .backdrop) ?? Self.default.backdrop
        let padding = try container.decodeIfPresent(CGFloat.self, forKey: .padding) ?? Self.default.padding
        self.init(
            isEnabled: isEnabled,
            deviceModel: deviceModel,
            finish: finish,
            backdrop: backdrop,
            padding: padding
        )
    }

    public func sanitized() -> ScreenshotBeautifierStyle {
        var clampedBackdrop = backdrop
        if case .solid(let color) = backdrop {
            clampedBackdrop = .solid(color.clamped())
        }
        return ScreenshotBeautifierStyle(
            isEnabled: isEnabled,
            deviceModel: deviceModel,
            finish: finish.resolvedFinish(for: deviceModel),
            backdrop: clampedBackdrop,
            padding: Self.clamp(padding, to: Self.paddingRange, fallback: Self.default.padding)
        )
    }

    private static func clamp<T: BinaryFloatingPoint>(_ value: T, to range: ClosedRange<T>, fallback: T) -> T {
        guard value.isFinite else { return fallback }
        return min(max(value, range.lowerBound), range.upperBound)
    }
}
