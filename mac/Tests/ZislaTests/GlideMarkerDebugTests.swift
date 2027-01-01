import AppKit
import Foundation
import Testing
import ZislaCore
import ZislaKit
@testable import Zisla

@MainActor
struct GlideMarkerDebugTests {
    #if DEBUG
        @Test
        func debugCenterPreviewEnabledOnlyForExactOne() {
            #expect(GlideMarker.debugCenterPreviewEnabled(environment: ["ZISLA_DEBUG_GLIDE_CURSOR": "1"]))
            for value in [nil, "", "0", "true", "01", " 1", "1 ", "2"] {
                let env = value.map { ["ZISLA_DEBUG_GLIDE_CURSOR": $0] } ?? [:]
                #expect(!GlideMarker.debugCenterPreviewEnabled(environment: env), "Unexpected match for \(String(describing: value))")
            }
        }

        @Test
        func debugCenterPointAndCursorLayoutStayCenteredOnScreen() {
            let screens = [
                CGRect(x: 0, y: 0, width: 1512, height: 982),
                CGRect(x: -1920, y: 200, width: 1920, height: 1080),
            ]
            for screenFrame in screens {
                let center = GlideMarker.debugCenterPoint(in: screenFrame)
                #expect(center == CGPoint(x: screenFrame.midX, y: screenFrame.midY))
                #expect(GlideStep.location(GlideMarker.debugCenterNormalizedPoint, in: screenFrame) == center)
                let layout = GlideMarker.cursorLayout(tip: center, screenFrame: screenFrame)
                #expect(layout.frame.minX >= screenFrame.minX)
                #expect(layout.frame.minY >= screenFrame.minY)
                #expect(layout.frame.maxX <= screenFrame.maxX)
                #expect(layout.frame.maxY <= screenFrame.maxY)
                #expect(layout.frame.minX + layout.tipInView.x == center.x)
                #expect(layout.frame.minY + layout.tipInView.y == center.y)
            }
        }

        @Test
        func shouldShowDebugCursorPreviewFollowsPhaseAndFlags() {
            let enabledEnv = ["ZISLA_DEBUG_GLIDE_CURSOR": "1"]
            #expect(GlidePlugin.shouldShowDebugCursorPreview(
                isShutDown: false, computerUseActive: false, enabled: true, locked: false, phase: .idle, environment: enabledEnv
            ))
            for phase in [GlideSession.Phase.working, .paused] {
                #expect(!GlidePlugin.shouldShowDebugCursorPreview(
                    isShutDown: false, computerUseActive: false, enabled: true, locked: false, phase: phase, environment: enabledEnv
                ))
            }
            #expect(!GlidePlugin.shouldShowDebugCursorPreview(
                isShutDown: false, computerUseActive: false, enabled: false, locked: false, phase: .idle, environment: enabledEnv
            ))
            #expect(!GlidePlugin.shouldShowDebugCursorPreview(
                isShutDown: true, computerUseActive: false, enabled: true, locked: false, phase: .idle, environment: enabledEnv
            ))
            #expect(!GlidePlugin.shouldShowDebugCursorPreview(
                isShutDown: false, computerUseActive: false, enabled: true, locked: false, phase: .idle, environment: [:]
            ))
        }
    #endif

    @Test
    func forceClearTextViewClearsStaleDraftWhilePreservingActiveIME() {
        #expect(GlideSidePanelLayout.shouldForceClearTextView(text: "", previousText: "", focusChanged: true))
        #expect(GlideSidePanelLayout.shouldForceClearTextView(text: "", previousText: "播放我喜欢的", focusChanged: false))
        #expect(GlideSidePanelLayout.shouldForceClearTextView(text: "", previousText: "z播放我喜欢的", focusChanged: true))
        #expect(!GlideSidePanelLayout.shouldForceClearTextView(text: "", previousText: "", focusChanged: false))
        #expect(!GlideSidePanelLayout.shouldForceClearTextView(text: "播放", previousText: "播放", focusChanged: false))
        #expect(!GlideSidePanelLayout.shouldForceClearTextView(text: "播放", previousText: "播放", focusChanged: true))
    }

    @Test
    func blockedAppsLocalizationCoversAll17Languages() throws {
        let keys = [
            "禁止操作的应用",
            "阻止 Glider 截屏、启动或操控列表中的应用。",
            "添加应用",
            "已禁止 Glider 操作此应用",
        ]
        #expect(AppLanguage.allCases.count == 17)
        let localizationRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Resources/Localization", isDirectory: true)
        for language in AppLanguage.allCases {
            let url = localizationRoot.appendingPathComponent("\(language.rawValue).lproj/Localizable.strings")
            let data = try Data(contentsOf: url)
            let table = try #require(
                try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: String],
                "Unreadable strings table for \(language.rawValue)"
            )
            for key in keys {
                let value = try #require(table[key], "Missing key '\(key)' in \(language.rawValue)")
                #expect(!value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "Empty value for '\(key)' in \(language.rawValue)")
                if language != .simplifiedChinese && language != .traditionalChinese {
                    #expect(value != key, "Untranslated key '\(key)' in \(language.rawValue)")
                }
            }
        }
    }
}
