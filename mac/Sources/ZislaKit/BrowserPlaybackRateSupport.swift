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
        guard let validated = validatedRate(rate) else { return nil }
        return ["speed", validated.adapterArgument]
    }

    /// Returns a static, non-interpolated AppleScript targeting only a whitelisted browser and rate.
    /// Scans all tabs for active playing `<video>` elements and returns `false` without mutating any tab
    /// when zero or multiple playing targets are found (ambiguous).
    public static func appleScript(for bundleIdentifier: String?, rate: Double) -> String? {
        guard let browser = browser(for: bundleIdentifier),
              let validated = validatedRate(rate)
        else { return nil }
        let jsRate = validated.adapterArgument
        let jsProbe = "(function(){return Array.prototype.slice.call(document.querySelectorAll('video')).filter(function(v){return !v.paused&&!v.ended&&v.readyState>0;}).length;})()"
        let jsApply = "(function(){var vs=Array.prototype.slice.call(document.querySelectorAll('video')).filter(function(v){return !v.paused&&!v.ended&&v.readyState>0;});if(vs.length!==1){return false;}vs[0].playbackRate=\(jsRate);return true;})()"
        switch browser {
        case .safari:
            return """
            if application id "com.apple.Safari" is running then
                tell application id "com.apple.Safari"
                    set totalPlaying to 0
                    set targetTab to missing value
                    repeat with w in windows
                        repeat with t in tabs of w
                            try
                                set cnt to do JavaScript "\(jsProbe)" in t
                                if cnt is greater than 0 then
                                    set totalPlaying to totalPlaying + cnt
                                    set targetTab to t
                                end if
                            end try
                        end repeat
                    end repeat
                    if totalPlaying is 1 and targetTab is not missing value then
                        return do JavaScript "\(jsApply)" in targetTab
                    end if
                end tell
            end if
            return false
            """
        case .chrome:
            return chromiumScript(bundleID: "com.google.Chrome", jsProbe: jsProbe, jsApply: jsApply)
        case .edge:
            return chromiumScript(bundleID: "com.microsoft.edgemac", jsProbe: jsProbe, jsApply: jsApply)
        case .brave:
            return chromiumScript(bundleID: "com.brave.Browser", jsProbe: jsProbe, jsApply: jsApply)
        case .arc:
            return chromiumScript(bundleID: "company.thebrowser.Browser", jsProbe: jsProbe, jsApply: jsApply)
        case .vivaldi:
            return chromiumScript(bundleID: "com.vivaldi.Vivaldi", jsProbe: jsProbe, jsApply: jsApply)
        }
    }

    private static func chromiumScript(bundleID: String, jsProbe: String, jsApply: String) -> String {
        """
        if application id "\(bundleID)" is running then
            tell application id "\(bundleID)"
                set totalPlaying to 0
                set targetTab to missing value
                repeat with w in windows
                    repeat with t in tabs of w
                        try
                            set cnt to execute t javascript "\(jsProbe)"
                            if cnt is greater than 0 then
                                set totalPlaying to totalPlaying + cnt
                                set targetTab to t
                            end if
                        end try
                    end repeat
                end repeat
                if totalPlaying is 1 and targetTab is not missing value then
                    return execute targetTab javascript "\(jsApply)"
                end if
            end tell
        end if
        return false
        """
    }
}
