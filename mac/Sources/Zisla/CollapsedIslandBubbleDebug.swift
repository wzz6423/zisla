import Foundation
import ZislaCore
import ZislaKit

enum CollapsedIslandBubbleDebug {
    static let mode: String? = {
        #if DEBUG
            enabledMode(environment: ProcessInfo.processInfo.environment, isDebugBuild: true)
        #else
            nil
        #endif
    }()

    static let loops: Bool = {
        #if DEBUG
            loopEnabled(environment: ProcessInfo.processInfo.environment, isDebugBuild: true)
        #else
            false
        #endif
    }()

    static func loopEnabled(environment: [String: String], isDebugBuild: Bool) -> Bool {
        isDebugBuild && environment["ZISLA_DEBUG_COLLAPSED_BUBBLES_LOOP"] == "1"
    }

    static func enabledMode(environment: [String: String], isDebugBuild: Bool) -> String? {
        guard isDebugBuild, let mode = environment["ZISLA_DEBUG_COLLAPSED_BUBBLES"],
              mode == "1" || mode == "detailed" else { return nil }
        return mode
    }

    static func settings(_ original: FeatureSettings) -> FeatureSettings {
        guard mode != nil || loops else { return original }
        var settings = original
        settings.collapsedIslandBubblesEnabled = true
        if loops { settings.sideNoticesEnabled = true }
        settings.aiAccountBalanceCompactStyle = mode == "detailed" ? .detailed : .compact
        return settings
    }

    static func notices(_ original: [IslandNotice], settings: FeatureSettings, showBubbles: Bool = true,
                        mode: String? = Self.mode, loops: Bool = Self.loops) -> [IslandNotice] {
        guard (mode != nil || loops), CollapsedIslandBubbles.isEnabled(in: settings) else { return original }
        let notices = loops ? CollapsedIslandBubbles.mainNotices(from: original, settings: settings) : original
        return notices + [aiActivity] + (showBubbles ? samples : [])
    }

    static let quotaNotice = IslandNotice(
        id: "ai-balance-low-debug-bubbles", title: "Codex", side: .left, style: .status,
        symbolName: "gauge.with.dots.needle.67percent",
        metadata: ["quotaProviderID": AIProvider.codex.rawValue, "quotaRemainingFraction": "0.62", "quotaSeverity": "0",
                   "quota5hFraction": "0.62", "quota5hSeverity": "0", "quota7dFraction": "0.85", "quota7dSeverity": "0",
                   "quotaLine0": "5h 62%", "quotaLine1": "7d 85%"]
    )

    private static let aiActivity = IslandNotice(id: "ai-active-debug-bubbles", title: "AI", detail: "3", side: .left,
                                                 style: .status, symbolName: "sparkles")
    private static let samples: [IslandNotice] = [
        quotaNotice,
        IslandNotice(id: "browser-download-debug-bubbles", title: "Download", side: .right,
                     progress: 0.42, style: .status, symbolName: "arrow.down"),
        IslandNotice(id: "browser-download-debug-bubbles-2", title: "Download", side: .right,
                     progress: 0.2, style: .status, symbolName: "arrow.down"),
        IslandNotice(id: "browser-download-debug-bubbles-3", title: "Download", side: .right,
                     progress: 0.64, style: .status, symbolName: "arrow.down"),
    ]
}
