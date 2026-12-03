import Foundation
import Testing
import ZislaCore

struct ClipboardAssistantSavedContentSettingsTests {
    @Test
    func savedContentKindHasStableIdentityPlacementAndDefaultCopyAction() throws {
        #expect(ClipboardAssistantKind.savedContentMatch.rawValue == "savedContentMatch")
        #expect(try JSONDecoder().decode(ClipboardAssistantKind.self, from: Data(#""savedContentMatch""#.utf8)) == .savedContentMatch)
        #expect(ClipboardAssistantKind.allCases.filter { $0 == .savedContentMatch }.count == 1)
        #expect(ClipboardAssistantKind.savedContentMatch.symbolName == "doc.text.magnifyingglass")

        let matchIndex = try #require(ClipboardAssistantKind.allCases.firstIndex(of: .savedContentMatch))
        let textIndex = try #require(ClipboardAssistantKind.allCases.firstIndex(of: .text))
        #expect(matchIndex < textIndex)

        let expectedActions: [ClipboardAssistantActionKind] = [.copyText, .search, .translate, .addToQuickNote, .share]
        #expect(ClipboardAssistantActionOrder.defaults(for: .savedContentMatch) == expectedActions)
        #expect(FeatureSettings.default.clipboardAssistantActionOrders[.savedContentMatch] == expectedActions)
        #expect(FeatureSettings.default.clipboardAssistantEnabledKinds.contains(.savedContentMatch))
        #expect(FeatureSettings.clipboardAssistantKindSetVersionCurrent == 6)
    }

    @Test
    func priorityDefaultsToQuickNotesFirstAndRoundTrips() throws {
        #expect(FeatureSettings.default.clipboardAssistantSavedContentPriority == .quickNotesFirst)
        #expect(ClipboardAssistantSavedContentPriority.quickNotesFirst.orderedSources == [.quickNotes, .clipboardHistory])
        #expect(ClipboardAssistantSavedContentPriority.clipboardHistoryFirst.orderedSources == [.clipboardHistory, .quickNotes])
        #expect(ClipboardAssistantSavedContentPriority.quickNotesFirst.menuTitle == "随记优先")
        #expect(ClipboardAssistantSavedContentPriority.clipboardHistoryFirst.menuTitle == "剪贴板优先")

        for priority in ClipboardAssistantSavedContentPriority.allCases {
            var settings = FeatureSettings.default
            settings.clipboardAssistantSavedContentPriority = priority
            let restored = try JSONDecoder().decode(FeatureSettings.self, from: JSONEncoder().encode(settings))
            #expect(restored.clipboardAssistantSavedContentPriority == priority)
        }
    }

    @Test
    func decodingLegacySettingsWithoutPriorityFallsBackToQuickNotesFirst() throws {
        let missingField = try JSONDecoder().decode(FeatureSettings.self, from: Data("{}".utf8))
        #expect(missingField.clipboardAssistantSavedContentPriority == .quickNotesFirst)

        let invalidValue = try JSONDecoder().decode(
            FeatureSettings.self,
            from: Data(#"{"clipboardAssistantSavedContentPriority":"unknownPriority"}"#.utf8)
        )
        #expect(invalidValue.clipboardAssistantSavedContentPriority == .quickNotesFirst)
    }

    @Test
    func versionFiveMigratesSavedContentMatchOnceAndRespectsExplicitOptOut() throws {
        let payload = Data(#"{"clipboardAssistantKindSetVersion":5,"clipboardAssistantEnabledKinds":["url","text"],"clipboardAssistantConversionDefaultApplied":true,"clipboardAssistantAppDefaultApplied":true}"#.utf8)
        var settings = try JSONDecoder().decode(FeatureSettings.self, from: payload)
        #expect(settings.clipboardAssistantEnabledKinds == [.url, .text, .savedContentMatch])
        #expect(settings.clipboardAssistantKindSetVersion == FeatureSettings.clipboardAssistantKindSetVersionCurrent)

        settings.clipboardAssistantEnabledKinds.remove(.savedContentMatch)
        for _ in 0..<2 {
            settings = try JSONDecoder().decode(FeatureSettings.self, from: JSONEncoder().encode(settings))
            #expect(settings.clipboardAssistantEnabledKinds == [.url, .text])
            #expect(settings.clipboardAssistantKindSetVersion == FeatureSettings.clipboardAssistantKindSetVersionCurrent)
        }
    }

    @Test
    func versionSixRespectsExplicitOptOutOnInitialDecode() throws {
        let payload = Data(#"{"clipboardAssistantKindSetVersion":6,"clipboardAssistantEnabledKinds":["url"],"clipboardAssistantConversionDefaultApplied":true,"clipboardAssistantAppDefaultApplied":true}"#.utf8)
        let settings = try JSONDecoder().decode(FeatureSettings.self, from: payload)
        #expect(settings.clipboardAssistantEnabledKinds == [.url])
        #expect(settings.clipboardAssistantKindSetVersion == 6)
    }

    @Test
    func emptyKindSelectionKeepsAllKindsSemanticsAcrossVersionSixMigration() throws {
        let payload = Data(#"{"clipboardAssistantKindSetVersion":5,"clipboardAssistantEnabledKinds":[]}"#.utf8)
        let settings = try JSONDecoder().decode(FeatureSettings.self, from: payload)
        #expect(settings.clipboardAssistantEnabledKinds.isEmpty)
        #expect(settings.clipboardAssistantKindSetVersion == FeatureSettings.clipboardAssistantKindSetVersionCurrent)
    }

    @Test
    func customActionOrderForSavedContentMatchSurvivesRestart() throws {
        var settings = FeatureSettings.default
        let customOrder: [ClipboardAssistantActionKind] = [.translate, .copyText, .share, .search, .addToQuickNote]
        settings.clipboardAssistantActionOrders[.savedContentMatch] = customOrder
        let restored = try JSONDecoder().decode(FeatureSettings.self, from: JSONEncoder().encode(settings))
        #expect(restored.clipboardAssistantActionOrders[.savedContentMatch] == customOrder)

        let ordered = ClipboardAssistantActionOrder.ordered(
            [.copyText("full match"), .search("kw"), .translate("kw"), .addToQuickNote, .share],
            for: .savedContentMatch,
            using: restored.clipboardAssistantActionOrders
        )
        #expect(ordered.first == .translate("kw"))
    }
}
