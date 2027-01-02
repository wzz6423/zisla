import Foundation

/// Whitelisted browser playback speeds supported by Zisla's quick selector.
public enum BrowserPlaybackRate: Double, CaseIterable, Equatable, Sendable, Identifiable {
    case x0_75 = 0.75
    case x1 = 1.0
    case x1_25 = 1.25
    case x1_5 = 1.5
    case x2 = 2.0

    /// Integer speed presets supported by the vendored MediaRemote Adapter (`adapter_speed(int)`).
    public static let adapterSupportedCases: [Self] = [.x1, .x2]

    public var id: Double { rawValue }

    public var adapterArgument: String {
        switch self {
        case .x0_75: "0.75"
        case .x1: "1"
        case .x1_25: "1.25"
        case .x1_5: "1.5"
        case .x2: "2"
        }
    }

    public var displayLabel: String {
        switch self {
        case .x0_75: "0.75x"
        case .x1: "1x"
        case .x1_25: "1.25x"
        case .x1_5: "1.5x"
        case .x2: "2x"
        }
    }
}

/// Supported browsers for the quick video playback rate selector via native MediaRemote controls.
public enum SupportedMediaBrowser: String, CaseIterable, Equatable, Sendable {
    case safari = "com.apple.Safari"
    case chrome = "com.google.Chrome"
    case edge = "com.microsoft.edgemac"
    case brave = "com.brave.Browser"
    case arc = "company.thebrowser.Browser"
    case vivaldi = "com.vivaldi.Vivaldi"

    public var bundleIdentifier: String { rawValue }
}

public enum BrowserPlaybackRateSupport {
    private static let matchTolerance = 0.001
    private static let knownRateBundleIdentifiers: Set<String> = [
        "com.apple.podcasts",
        "com.apple.QuickTimePlayerX",
        "com.colliderli.iina",
    ]

    public static func browser(for bundleIdentifier: String?) -> SupportedMediaBrowser? {
        guard let bundleIdentifier else { return nil }
        return SupportedMediaBrowser(rawValue: bundleIdentifier)
    }

    public static func isSupportedBrowser(bundleIdentifier: String?) -> Bool {
        browser(for: bundleIdentifier) != nil
    }

    /// Returns true for browsers, video players, known rate-capable apps, or sources reporting a non-1x rate.
    public static func supportsPlaybackRateControl(
        for bundleIdentifier: String?,
        isVideo: Bool = false,
        reportedRate: Double? = nil
    ) -> Bool {
        if isVideo || isSupportedBrowser(bundleIdentifier: bundleIdentifier) {
            return true
        }
        if let bundleIdentifier, knownRateBundleIdentifiers.contains(bundleIdentifier) {
            return true
        }
        if let reportedRate,
           reportedRate.isFinite,
           reportedRate > 0,
           abs(reportedRate - 1.0) > matchTolerance {
            return true
        }
        return false
    }

    /// Accepts only finite rates matching the allowed discrete whitelist; never passes arbitrary floats downstream.
    public static func validatedRate(
        _ value: Double,
        allowedRates: [BrowserPlaybackRate] = BrowserPlaybackRate.allCases
    ) -> BrowserPlaybackRate? {
        allowedRates.first {
            abs($0.rawValue - value) <= matchTolerance
        }
    }

    /// Formats any finite positive reported rate accurately for display without coercing it to `1x`.
    public static func formatDisplayLabel(for rate: Double) -> String {
        guard rate.isFinite, rate > 0 else { return BrowserPlaybackRate.x1.displayLabel }
        if let preset = validatedRate(rate) {
            return preset.displayLabel
        }
        let rounded = (rate * 100).rounded() / 100
        let formatted = String(format: "%.2f", locale: Locale(identifier: "en_US_POSIX"), rounded)
        let trimmed = formatted
            .replacingOccurrences(of: #"\.?0+$"#, with: "", options: .regularExpression)
        return "\(trimmed)x"
    }

    public static func adapterArguments(for rate: Double) -> [String]? {
        guard let validated = validatedRate(
            rate,
            allowedRates: BrowserPlaybackRate.adapterSupportedCases
        ) else { return nil }
        return ["speed", validated.adapterArgument]
    }
}
