import Foundation

/// Whitelisted browser playback speeds supported by Zisla's quick selector.
public enum BrowserPlaybackRate: Double, CaseIterable, Equatable, Sendable, Identifiable {
    case x0_75 = 0.75
    case x1 = 1.0
    case x1_25 = 1.25
    case x1_5 = 1.5
    case x2 = 2.0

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

/// Supported browsers for the quick video playback rate selector and opt-in AppleScript fallback.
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

    public static func browser(for bundleIdentifier: String?) -> SupportedMediaBrowser? {
        guard let bundleIdentifier else { return nil }
        return SupportedMediaBrowser(rawValue: bundleIdentifier)
    }

    public static func isSupportedBrowser(bundleIdentifier: String?) -> Bool {
        browser(for: bundleIdentifier) != nil
    }

    /// Accepts only finite rates matching the discrete whitelist; never passes arbitrary floats downstream.
    public static func validatedRate(_ value: Double) -> BrowserPlaybackRate? {
        BrowserPlaybackRate.allCases.first {
            abs($0.rawValue - value) <= matchTolerance
        }
    }

    public static func adapterArguments(for rate: Double) -> [String]? {
        guard let validated = validatedRate(rate) else { return nil }
        return ["speed", validated.adapterArgument]
    }

    /// Returns a static, non-interpolated AppleScript targeting only a whitelisted browser and rate.
    public static func appleScript(for bundleIdentifier: String?, rate: Double) -> String? {
        guard let browser = browser(for: bundleIdentifier),
              let validated = validatedRate(rate)
        else { return nil }
        let jsRate = validated.adapterArgument
        let jsBody = "(function(){var v=document.querySelector('video');if(!v){return false;}v.playbackRate=\(jsRate);return true;})()"
        switch browser {
        case .safari:
            return """
            if application id "com.apple.Safari" is running then
                tell application id "com.apple.Safari"
                    if not (exists front document) then return false
                    return do JavaScript "\(jsBody)" in current tab of front window
                end tell
            end if
            return false
            """
        case .chrome:
            return chromiumScript(bundleID: "com.google.Chrome", jsBody: jsBody)
        case .edge:
            return chromiumScript(bundleID: "com.microsoft.edgemac", jsBody: jsBody)
        case .brave:
            return chromiumScript(bundleID: "com.brave.Browser", jsBody: jsBody)
        case .arc:
            return chromiumScript(bundleID: "company.thebrowser.Browser", jsBody: jsBody)
        case .vivaldi:
            return chromiumScript(bundleID: "com.vivaldi.Vivaldi", jsBody: jsBody)
        }
    }

    private static func chromiumScript(bundleID: String, jsBody: String) -> String {
        """
        if application id "\(bundleID)" is running then
            tell application id "\(bundleID)"
                if (count of windows) is 0 then return false
                return execute active tab of front window javascript "\(jsBody)"
            end tell
        end if
        return false
        """
    }
}
