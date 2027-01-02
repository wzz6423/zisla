import Foundation
import Testing
@testable import ZislaCore

struct FeatureSettingsCompatibilityTests {
    @Test func voiceDefaultsAndLegacyChoicesSurviveReload() throws {
        for input in ["{}", #"{"voiceInputHotkeyPreset":"optionSpace","voiceLipReadingDefaultMode":"audioAndLip"}"#] {
            let settings = try JSONDecoder().decode(FeatureSettings.self, from: Data(input.utf8))
            #expect(settings.voiceLipReadingDefaultMode == .voiceOnly)
            #expect(settings.voiceInputHotkeyPreset.modifierSides == [.rightOption])
            #expect(settings.voiceInputHotkeyPreset.isModifierOnly)
            #expect(settings.voiceTranslationEnabled)
            #expect(settings.voiceTranslationHotkey == .optionT)
            #expect(settings.activeVoiceInputHotkeys.count == 2)
        }
        var settings = FeatureSettings.default
        settings.voiceLipReadingEnabled = true
        #expect(settings.activeVoiceInputHotkeys.map(\.hotkey.keyDisplayName) == ["R⌥", "L + M", "L", "T"])
        settings.voiceLipReadingDefaultMode = .lipOnly
        #expect(settings.activeVoiceInputHotkeys.map(\.hotkey.keyDisplayName) == ["R⌥", "L + M", "M", "T"])
        settings.voiceLipReadingDefaultMode = .audioAndLip
        #expect(settings.activeVoiceInputHotkeys.map(\.hotkey.keyDisplayName) == ["R⌥", "M", "L", "T"])
        settings.voiceInputHotkeyPreset = .optionSpace
        settings.voiceLipOnlyHotkey = nil
        settings.voiceAudioOnlyHotkey = .commandShiftV
        let restored = try JSONDecoder().decode(FeatureSettings.self, from: JSONEncoder().encode(settings))
        #expect(restored.voiceInputHotkeyPreset == .optionSpace)
        #expect(restored.voiceLipReadingDefaultMode == .audioAndLip)
        #expect(restored.voiceLipOnlyHotkey == nil)
        #expect(restored.voiceAudioOnlyHotkey == .commandShiftV)
        #expect(restored.voiceCombinedHotkey == settings.voiceCombinedHotkey)
        #expect(restored.voiceTranslationHotkey == .optionT)
    }

    @Test func voiceRecognitionLanguageFollowsSystemUntilExplicitlySelected() throws {
        let decoder = JSONDecoder()
        for json in ["{}", #"{"voiceLipReadingEnabled":true}"#, #"{"voiceInputLanguage":"unknown"}"#] {
            let settings = try decoder.decode(FeatureSettings.self, from: Data(json.utf8))
            #expect(settings.voiceInputLanguage == nil)
        }
        for language in [AppLanguage.english, .simplifiedChinese, .traditionalChinese] {
            var settings = FeatureSettings.default
            settings.voiceInputLanguage = language
            let restored = try decoder.decode(FeatureSettings.self, from: JSONEncoder().encode(settings))
            #expect(restored.voiceInputLanguage == language)
            #expect(!restored.voiceLipReadingEnabled)
        }
    }

    @Test func liveActivityDefaultsOffAndPreservesExplicitChoice() throws {
        #expect(!FeatureSettings.default.liveActivityEnabled)
        let decoder = JSONDecoder()
        for json in ["{}", #"{"liveActivityEnabled":null}"#] {
            let legacy = try decoder.decode(FeatureSettings.self, from: Data(json.utf8))
            #expect(!legacy.liveActivityEnabled)
        }
        let enabled = FeatureSettings(liveActivityEnabled: true)
        let restored = try decoder.decode(FeatureSettings.self, from: JSONEncoder().encode(enabled))
        #expect(restored.liveActivityEnabled)
    }

    @Test func shelfLANTransferDefaultsOnAndPreservesExplicitChoices() throws {
        #expect(FeatureSettings.default.shelfLANTransferEnabled)
        let decoder = JSONDecoder()
        for json in ["{}", #"{"fileShelfEnabled":false}"#, #"{"shelfLANTransferEnabled":null}"#] {
            let legacy = try decoder.decode(FeatureSettings.self, from: Data(json.utf8))
            #expect(legacy.shelfLANTransferEnabled)
        }
        for enabled in [false, true] {
            let explicit = FeatureSettings(fileShelfEnabled: false, shelfLANTransferEnabled: enabled)
            let restored = try decoder.decode(FeatureSettings.self, from: JSONEncoder().encode(explicit))
            #expect(restored.shelfLANTransferEnabled == enabled)
            #expect(!restored.fileShelfEnabled)
        }
    }

    @Test func screenRecordingIncludesIslandDefaultsOffAndRoundTrips() throws {
        #expect(!FeatureSettings.default.screenRecordingIncludesIsland)
        let decoder = JSONDecoder()
        for json in ["{}", #"{"screenRecordingEnabled":true}"#, #"{"screenRecordingIncludesIsland":null}"#] {
            let legacy = try decoder.decode(FeatureSettings.self, from: Data(json.utf8))
            #expect(!legacy.screenRecordingIncludesIsland)
        }
        for includesIsland in [false, true] {
            let explicit = FeatureSettings(screenRecordingIncludesIsland: includesIsland)
            let restored = try decoder.decode(FeatureSettings.self, from: JSONEncoder().encode(explicit))
            #expect(restored.screenRecordingIncludesIsland == includesIsland)
        }
    }

    @Test func systemNotificationMirroringDefaultsOffAndPreservesExplicitChoices() throws {
        #expect(!FeatureSettings.default.systemNotificationMirroringEnabled)
        #expect(!FeatureSettings.default.systemNotificationMirroringActive)
        let decoder = JSONDecoder()
        for json in ["{}", #"{"sideNoticesEnabled":true}"#, #"{"systemNotificationMirroringEnabled":null}"#] {
            let legacy = try decoder.decode(FeatureSettings.self, from: Data(json.utf8))
            #expect(!legacy.systemNotificationMirroringEnabled)
            #expect(!legacy.systemNotificationMirroringActive)
        }
        for sideNotices in [false, true] {
            for mirroring in [false, true] {
                let explicit = FeatureSettings(
                    sideNoticesEnabled: sideNotices,
                    systemNotificationMirroringEnabled: mirroring
                )
                let restored = try decoder.decode(FeatureSettings.self, from: JSONEncoder().encode(explicit))
                #expect(restored.systemNotificationMirroringEnabled == mirroring)
                #expect(restored.systemNotificationMirroringActive == (sideNotices && mirroring))
            }
        }
        for invalid in [#""true""#, "[]", "{}"] {
            #expect(throws: DecodingError.self) {
                try decoder.decode(
                    FeatureSettings.self,
                    from: Data("{\"systemNotificationMirroringEnabled\":\(invalid)}".utf8)
                )
            }
        }
    }

    @Test(arguments: [false, true], [false, true])
    func legacyBatteryChoiceDoesNotOverrideTheSystemMonitorToggle(systemEnabled: Bool, batteryEnabled: Bool) throws {
        let data = try JSONSerialization.data(withJSONObject: [
            "systemMonitorEnabled": systemEnabled,
            "batteryMonitorEnabled": batteryEnabled,
            "mediaEnabled": false,
        ])
        let settings = try JSONDecoder().decode(FeatureSettings.self, from: data)
        #expect(settings.systemMonitorEnabled == systemEnabled)
        #expect(!settings.mediaEnabled)
        let encoded = try JSONEncoder().encode(settings)
        let object = try #require(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        #expect(object["batteryMonitorEnabled"] == nil)
        #expect(try JSONDecoder().decode(FeatureSettings.self, from: encoded) == settings)
    }

    @Test(arguments: [
        "{}",
        #"{"batteryMonitorEnabled":false}"#,
        #"{"systemMonitorEnabled":null,"batteryMonitorEnabled":false}"#,
        #"{"systemMonitorEnabled":true,"batteryMonitorEnabled":"legacy"}"#,
    ])
    func combinedMonitorUsesTheSystemDefaultWithoutAnIndependentBatterySetting(json: String) throws {
        let settings = try JSONDecoder().decode(FeatureSettings.self, from: Data(json.utf8))
        #expect(settings.systemMonitorEnabled)
        let encoded = try JSONEncoder().encode(settings)
        let object = try #require(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        #expect(object["batteryMonitorEnabled"] == nil)
    }

    @Test(arguments: [#""false""#, "[]", "{}"])
    func combinedMonitorRejectsInvalidSystemToggleValues(value: String) {
        #expect(throws: DecodingError.self) {
            try JSONDecoder().decode(FeatureSettings.self,
                                     from: Data("{\"systemMonitorEnabled\":\(value)}".utf8))
        }
    }

    @Test
    func userCareIntervalUsesLegacyDefaultAndRoundTripsSecondPrecision() throws {
        for json in ["{}", #"{"userCareEnabled":true}"#, #"{"userCareReminderInterval":null}"#] {
            let settings = try JSONDecoder().decode(FeatureSettings.self, from: Data(json.utf8))
            #expect(settings.userCareReminderInterval == 2_700)
        }
        for interval in [1.0, 5, 30, 2_700, 359_999] {
            let settings = FeatureSettings(userCareEnabled: true, userCareReminderInterval: interval)
            let restored = try JSONDecoder().decode(FeatureSettings.self, from: JSONEncoder().encode(settings))
            #expect(restored == settings)
            #expect(restored.userCareReminderInterval == interval)
        }
    }

    @Test(arguments: [(0.0, 1.0), (-100, 1), (1.9, 1), (360_000, 359_999), (Double(Int.max), 359_999)] as [(Double, Double)])
    func numericUserCareIntervalsAreBoundedWithoutReturningToFortyFiveMinutes(raw: Double, expected: Double) throws {
        let payload = try JSONSerialization.data(withJSONObject: [
            "userCareReminderInterval": raw, "userCareEnabled": true, "petEnabled": false,
        ])
        let decoded = try JSONDecoder().decode(FeatureSettings.self, from: payload)
        #expect(decoded.userCareReminderInterval == expected)
        #expect(decoded.userCareEnabled)
        #expect(!decoded.petEnabled)
    }

    @Test(arguments: [#""5""#, "[]", "{}", "true"])
    func userCareIntervalRejectsNonnumericSettings(value: String) {
        #expect(throws: DecodingError.self) {
            try JSONDecoder().decode(FeatureSettings.self, from: Data("{\"userCareReminderInterval\":\(value)}".utf8))
        }
    }

    @Test
    func userCareDefaultsOnForNewAndLegacySettingsAndPreservesSavedChoices() throws {
        #expect(FeatureSettings.default.userCareEnabled)
        for json in ["{}", #"{"userCareEnabled":null,"petEnabled":false}"#] {
            let settings = try JSONDecoder().decode(FeatureSettings.self, from: Data(json.utf8))
            #expect(settings.userCareEnabled)
        }
        for enabled in [false, true] {
            let settings = FeatureSettings(userCareEnabled: enabled)
            let restored = try JSONDecoder().decode(FeatureSettings.self, from: JSONEncoder().encode(settings))
            #expect(restored == settings)
            #expect(restored.userCareEnabled == enabled)
        }
    }

    @Test(arguments: [#""true""#, "1", "[]", "{}"])
    func userCareRejectsInvalidSettingValues(value: String) {
        #expect(throws: DecodingError.self) {
            try JSONDecoder().decode(FeatureSettings.self, from: Data("{\"userCareEnabled\":\(value)}".utf8))
        }
    }

    private static let previousScreenshotToolHotkeys: [String: VoiceInputHotkeyPreset] = [
        "rectangle": .init(keyCode: 23, carbonModifiers: 0x1000, keyDisplayName: "5"),
        "ellipse": .init(keyCode: 22, carbonModifiers: 0x1000, keyDisplayName: "6"),
        "brush": .init(keyCode: 26, carbonModifiers: 0x1000, keyDisplayName: "7"),
        "arrow": .init(keyCode: 28, carbonModifiers: 0x1000, keyDisplayName: "8"),
        "number": .init(keyCode: 25, carbonModifiers: 0x1000, keyDisplayName: "9"),
        "text": .init(keyCode: 29, carbonModifiers: 0x1000, keyDisplayName: "0"),
        "mosaic": .init(keyCode: 22, carbonModifiers: 0x1200, keyDisplayName: "6"),
    ]

    @Test
    func fileShelfShakeDefaultsOnForNewAndLegacySettings() throws {
        #expect(FeatureSettings.default.fileShelfEnabled)
        #expect(FeatureSettings.default.fileShelfShakeEnabled)
        for json in ["{}", #"{"fileShelfEnabled":false}"#, #"{"fileShelfShakeEnabled":null}"#] {
            let legacy = try JSONDecoder().decode(FeatureSettings.self, from: Data(json.utf8))
            #expect(legacy.fileShelfShakeEnabled)
        }
        let disabledShelf = try JSONDecoder().decode(
            FeatureSettings.self, from: Data(#"{"fileShelfEnabled":false}"#.utf8)
        )
        #expect(!disabledShelf.fileShelfEnabled)
    }

    @Test(arguments: [false, true], [false, true])
    func fileShelfSwitchesRoundTripIndependently(shelfEnabled: Bool, shakeEnabled: Bool) throws {
        let configured = FeatureSettings(fileShelfEnabled: shelfEnabled, fileShelfShakeEnabled: shakeEnabled)
        #expect(configured.fileShelfEnabled == shelfEnabled)
        #expect(configured.fileShelfShakeEnabled == shakeEnabled)
        let restored = try JSONDecoder().decode(FeatureSettings.self, from: JSONEncoder().encode(configured))
        #expect(restored.fileShelfEnabled == shelfEnabled)
        #expect(restored.fileShelfShakeEnabled == shakeEnabled)
    }

    @Test(arguments: [#""true""#, "1", "[]", "{}"])
    func fileShelfShakeRejectsInvalidValues(value: String) {
        let json = "{\"fileShelfShakeEnabled\":\(value)}"
        #expect(throws: DecodingError.self) {
            try JSONDecoder().decode(FeatureSettings.self, from: Data(json.utf8))
        }
    }

    @Test
    func aiResultSweepDefaultsOnForNewAndLegacySettingsAndPreservesOptOut() throws {
        #expect(FeatureSettings.default.aiTaskResultSweepEnabled)
        let legacy = try JSONDecoder().decode(FeatureSettings.self, from: Data("{}".utf8))
        #expect(legacy.aiTaskResultSweepEnabled)
        for enabled in [false, true] {
            var configured = legacy
            configured.aiTaskResultSweepEnabled = enabled
            let restored = try JSONDecoder().decode(FeatureSettings.self, from: JSONEncoder().encode(configured))
            #expect(restored.aiTaskResultSweepEnabled == enabled)
        }
        #expect(throws: DecodingError.self) {
            try JSONDecoder().decode(FeatureSettings.self, from: Data(#"{"aiTaskResultSweepEnabled":"true"}"#.utf8))
        }
    }

    @Test
    func downloadFolderActionDefaultsOnAndOptOutSurvivesRestart() throws {
        let legacy = try JSONDecoder().decode(FeatureSettings.self, from: Data("{}".utf8))
        #expect(legacy.downloadCompletionFolderActionEnabled)

        var configured = legacy
        configured.downloadCompletionFolderActionEnabled = false
        let restored = try JSONDecoder().decode(FeatureSettings.self, from: JSONEncoder().encode(configured))
        #expect(!restored.downloadCompletionFolderActionEnabled)
        #expect(restored.clipboardAssistantEnabled)
        #expect(restored.browserDownloadIslandEnabled)
    }

    @Test
    func windowPreviewsDefaultOnForExistingSettingsAndPreserveSavedChoices() throws {
        #expect(FeatureSettings().windowPreviewsEnabled)
        let legacy = Data(#"{"hoverActivationEnabled":true}"#.utf8)
        var settings = try JSONDecoder().decode(FeatureSettings.self, from: legacy)
        #expect(settings.windowPreviewsEnabled)

        for enabled in [true, false] {
            settings.windowPreviewsEnabled = enabled
            let restored = try JSONDecoder().decode(
                FeatureSettings.self,
                from: JSONEncoder().encode(settings)
            )
            #expect(restored.windowPreviewsEnabled == enabled)
        }
    }

    @Test
    func windowPreviewSettingRejectsInvalidValues() {
        let invalid = Data(#"{"windowPreviewsEnabled":"true"}"#.utf8)
        #expect(throws: DecodingError.self) {
            try JSONDecoder().decode(FeatureSettings.self, from: invalid)
        }
    }

    @Test
    func recommendationSettingsKeepLegacyVisibilityAndRequireUpdateOptIn() throws {
        let legacy = try JSONDecoder().decode(FeatureSettings.self, from: Data("{}".utf8))
        #expect(legacy.recommendedToolsEnabled)
        #expect(!legacy.recommendedToolsAutomaticUpdatesEnabled)
        var configured = legacy
        configured.recommendedToolsEnabled = false
        configured.recommendedToolsAutomaticUpdatesEnabled = true
        let restored = try JSONDecoder().decode(FeatureSettings.self, from: JSONEncoder().encode(configured))
        #expect(!restored.recommendedToolsEnabled)
        #expect(restored.recommendedToolsAutomaticUpdatesEnabled)
    }

    @Test
    func clipboardAssistantConversionDefaultsOnForLegacyEnabledKinds() throws {
        let legacy = Data(#"{"clipboardAssistantEnabledKinds":["text"]}"#.utf8)

        let decoded = try JSONDecoder().decode(FeatureSettings.self, from: legacy)

        #expect(decoded.clipboardAssistantEnabledKinds == Set<ClipboardAssistantKind>([.text, .conversion, .app, .emojiName]).union([.address, .flight, .train, .tracking, .meeting, .shellCommand, .ipAddress, .appCannotOpen, .savedContentMatch]))
        let payload = try #require(
            JSONSerialization.jsonObject(
                with: JSONEncoder().encode(decoded)
            ) as? [String: Any]
        )
        #expect(payload["clipboardAssistantConversionDefaultApplied"] as? Bool == true)
    }

    @Test
    func legacyCurrencyEnabledStateMigratesToConversionAndOptOutPersistsAfterRestart() throws {
        let legacy = Data(#"{"clipboardAssistantCurrencyDefaultApplied":true,"clipboardAssistantEnabledKinds":["text","currency"]}"#.utf8)
        var settings = try JSONDecoder().decode(FeatureSettings.self, from: legacy)
        #expect(settings.clipboardAssistantEnabledKinds == Set<ClipboardAssistantKind>([.text, .conversion, .app, .emojiName]).union([.address, .flight, .train, .tracking, .meeting, .shellCommand, .ipAddress, .appCannotOpen, .savedContentMatch]))
        settings.clipboardAssistantEnabledKinds.remove(.conversion)

        let decoded = try JSONDecoder().decode(
            FeatureSettings.self,
            from: JSONEncoder().encode(settings)
        )

        #expect(!decoded.clipboardAssistantEnabledKinds.contains(.conversion))
    }

    @Test
    func legacyCurrencyActionOrderMigratesToConversion() throws {
        let legacy = try JSONEncoder().encode(
            LegacySettings(clipboardAssistantActionOrders: [
                .currency: [.copyFullExpression, .copyText, .addToQuickNote, .sendToTeleprompter, .share],
            ])
        )
        let decoded = try JSONDecoder().decode(FeatureSettings.self, from: legacy)

        #expect(decoded.clipboardAssistantActionOrders[.conversion] == [
            .copyFullExpression, .copyText, .addToQuickNote, .sendToTeleprompter, .share,
        ])
    }

    @Test
    func clipboardAssistantConversionIsEnabledForNewSettings() throws {
        #expect(FeatureSettings.default.clipboardAssistantEnabledKinds.contains(.conversion))
        #expect(FeatureSettings.default.clipboardAssistantEnabledKinds.contains(.emojiName))
        #expect(!FeatureSettings.default.clipboardAssistantEnabledKinds.contains(.currency))
        #expect(!ClipboardAssistantKind.allCases.contains(.currency))
        #expect(ClipboardAssistantKind.allCases.contains(.conversion))
        let payload = try #require(
            JSONSerialization.jsonObject(
                with: JSONEncoder().encode(FeatureSettings.default)
            ) as? [String: Any]
        )
        #expect(payload["clipboardAssistantConversionDefaultApplied"] as? Bool == true)
    }

    @Test
    func clipboardAssistantAppDetectionIsEnabledByDefault() throws {
        #expect(FeatureSettings.default.clipboardAssistantEnabled)
        #expect(
            FeatureSettings.default.clipboardAssistantEnabledKinds
                == Set(ClipboardAssistantKind.allCases)
        )
        let payload = try #require(
            JSONSerialization.jsonObject(
                with: JSONEncoder().encode(FeatureSettings.default)
            ) as? [String: Any]
        )
        #expect(payload["clipboardAssistantAppDefaultApplied"] as? Bool == true)
    }

    @Test
    func clipboardAssistantAppDetectionDefaultsOnForLegacyEnabledKinds() throws {
        let legacy = Data(#"{"clipboardAssistantConversionDefaultApplied":true,"clipboardAssistantEnabledKinds":["text"]}"#.utf8)

        let decoded = try JSONDecoder().decode(FeatureSettings.self, from: legacy)

        #expect(decoded.clipboardAssistantEnabledKinds == Set<ClipboardAssistantKind>([.text, .app, .emojiName]).union([.address, .flight, .train, .tracking, .meeting, .shellCommand, .ipAddress, .appCannotOpen, .savedContentMatch]))
        let payload = try #require(
            JSONSerialization.jsonObject(
                with: JSONEncoder().encode(decoded)
            ) as? [String: Any]
        )
        #expect(payload["clipboardAssistantAppDefaultApplied"] as? Bool == true)
    }

    @Test
    func clipboardAssistantAppDetectionOptOutPersistsAfterRestart() throws {
        let legacy = Data(#"{"clipboardAssistantConversionDefaultApplied":true,"clipboardAssistantEnabledKinds":["text"]}"#.utf8)
        var settings = try JSONDecoder().decode(FeatureSettings.self, from: legacy)
        #expect(settings.clipboardAssistantEnabledKinds.contains(.app))
        settings.clipboardAssistantEnabledKinds.remove(.app)

        let decoded = try JSONDecoder().decode(
            FeatureSettings.self,
            from: JSONEncoder().encode(settings)
        )

        #expect(decoded.clipboardAssistantEnabledKinds == Set<ClipboardAssistantKind>([.text, .emojiName]).union([.address, .flight, .train, .tracking, .meeting, .shellCommand, .ipAddress, .appCannotOpen, .savedContentMatch]))
    }

    @Test
    func clipboardAssistantActionOrdersDefaultAndRoundTrip() throws {
        let legacy = Data(#"{"activityNoticeDisplayDuration":"threeSeconds"}"#.utf8)
        let legacySettings = try JSONDecoder().decode(FeatureSettings.self, from: legacy)
        #expect(
            legacySettings.clipboardAssistantActionOrders[.text]
                == ClipboardAssistantActionOrder.defaults(for: .text)
        )

        var settings = FeatureSettings.default
        settings.clipboardAssistantActionOrders[.text] = [
            .translate, .search, .saveText, .addToQuickNote, .share, .sendToTeleprompter,
        ]
        let decoded = try JSONDecoder().decode(
            FeatureSettings.self,
            from: JSONEncoder().encode(settings)
        )
        #expect(decoded.clipboardAssistantActionOrders[.text] == [
            .translate, .search, .saveText, .addToQuickNote, .share, .sendToTeleprompter,
        ])
    }

    /// Older payloads omit search; normalization must append it without replacing the first custom action.
    @Test(arguments: [ClipboardAssistantKind.flight, .train])
    func lookupActionPrioritiesSurviveUpgradeAndSettingsRoundTrip(_ kind: ClipboardAssistantKind) throws {
        let oldDefault: [ClipboardAssistantActionKind] = [.openURL, .copyText, .addToQuickNote, .share]
        let legacy = try JSONEncoder().encode(LegacySettings(clipboardAssistantActionOrders: [kind: oldDefault]))
        let upgraded = try JSONDecoder().decode(FeatureSettings.self, from: legacy)
        #expect(upgraded.clipboardAssistantActionOrders[kind]?.first == .openURL)

        let custom: [ClipboardAssistantActionKind] = [.copyText, .openURL, .addToQuickNote, .share]
        let saved = try JSONEncoder().encode(LegacySettings(clipboardAssistantActionOrders: [kind: custom]))
        let restored = try JSONDecoder().decode(FeatureSettings.self, from: saved)
        #expect(restored.clipboardAssistantActionOrders[kind] == custom + [.search])
        let reopened = try JSONDecoder().decode(FeatureSettings.self, from: JSONEncoder().encode(restored))
        #expect(reopened.clipboardAssistantActionOrders[kind] == restored.clipboardAssistantActionOrders[kind])

        let number = kind == .train ? "ICE 123" : "CA1234"
        let actions: [ClipboardAssistantAction] = [.search(number), .openURL(URL(string: "https://example.invalid/")!), .copyText(number)]
        let ordered = ClipboardAssistantActionOrder.ordered(actions, for: kind, using: reopened.clipboardAssistantActionOrders)
        #expect(ordered.first == .copyText(number))
        #expect(Set(ordered.map(\.identifier)) == Set(actions.map(\.identifier)))
    }

    @Test
    func legacyClipboardAssistantKindRawValueDecodesFromCompleteFeatureSettingsPayload() throws {
        var payload = try #require(
            JSONSerialization.jsonObject(
                with: JSONEncoder().encode(FeatureSettings.default)
            ) as? [String: Any]
        )
        payload["clipboardAssistantEnabledKinds"] = ["text", "chineseText"]
        // A genuine pre-versioning payload carries no kind-set version marker.
        payload.removeValue(forKey: "clipboardAssistantKindSetVersion")
        payload["clipboardAssistantActionOrders"] = [
            "chineseText",
            ["search", "translate", "saveText", "addToQuickNote", "sendToTeleprompter", "share"],
        ]

        let decoded = try JSONDecoder().decode(
            FeatureSettings.self,
            from: JSONSerialization.data(withJSONObject: payload)
        )

        #expect(decoded.clipboardAssistantEnabledKinds == Set<ClipboardAssistantKind>([.text, .nonSystemLanguageText, .emojiName]).union([.address, .flight, .train, .tracking, .meeting, .shellCommand, .ipAddress, .appCannotOpen, .savedContentMatch]))
        #expect(decoded.clipboardAssistantActionOrders[.nonSystemLanguageText] == [
            .search, .translate, .autoTranslate, .saveText, .addToQuickNote, .sendToTeleprompter, .share,
        ])

        let reencoded = String(
            decoding: try JSONEncoder().encode(decoded),
            as: UTF8.self
        )
        #expect(reencoded.contains("\"chineseText\""))
        #expect(!reencoded.contains("\"nonSystemLanguageText\""))
    }

    @Test
    func emojiNameKindIsEnabledOnceWhenUpgradingLegacyKindSets() throws {
        var payload = try #require(
            JSONSerialization.jsonObject(
                with: JSONEncoder().encode(FeatureSettings.default)
            ) as? [String: Any]
        )
        // Stored before emojiName shipped: no version marker, set lacks the kind.
        payload["clipboardAssistantEnabledKinds"] = ["url", "text"]
        payload.removeValue(forKey: "clipboardAssistantKindSetVersion")

        let decoded = try JSONDecoder().decode(
            FeatureSettings.self,
            from: JSONSerialization.data(withJSONObject: payload)
        )

        #expect(decoded.clipboardAssistantEnabledKinds == Set<ClipboardAssistantKind>([.url, .text, .emojiName]).union([.address, .flight, .train, .tracking, .meeting, .shellCommand, .ipAddress, .appCannotOpen, .savedContentMatch]))

        // The upgrade is one-shot: a post-upgrade payload carries the version
        // marker, so a set without emojiName is a deliberate user choice.
        var postUpgrade = try #require(
            JSONSerialization.jsonObject(
                with: JSONEncoder().encode(decoded)
            ) as? [String: Any]
        )
        postUpgrade["clipboardAssistantEnabledKinds"] = ["url", "text"]

        let redecoded = try JSONDecoder().decode(
            FeatureSettings.self,
            from: JSONSerialization.data(withJSONObject: postUpgrade)
        )

        #expect(redecoded.clipboardAssistantEnabledKinds == [.url, .text])
    }

    @Test
    func smartKindsMigrateVersionOneOnceAndRespectOptOut() throws {
        let payload = Data(#"{"clipboardAssistantKindSetVersion":1,"clipboardAssistantEnabledKinds":["url"],"clipboardAssistantConversionDefaultApplied":true,"clipboardAssistantAppDefaultApplied":true}"#.utf8)
        var settings = try JSONDecoder().decode(FeatureSettings.self, from: payload)
        let smartKinds: Set<ClipboardAssistantKind> = [.address, .flight, .train, .tracking, .meeting]
        #expect(settings.clipboardAssistantEnabledKinds == smartKinds.union([.url, .shellCommand, .ipAddress, .appCannotOpen, .savedContentMatch]))
        settings.clipboardAssistantEnabledKinds.subtract(smartKinds.union([.shellCommand]))
        let decoded = try JSONDecoder().decode(FeatureSettings.self, from: JSONEncoder().encode(settings))
        #expect(decoded.clipboardAssistantEnabledKinds == [.url, .ipAddress, .appCannotOpen, .savedContentMatch])
        #expect(decoded.clipboardAssistantKindSetVersion == FeatureSettings.clipboardAssistantKindSetVersionCurrent)
    }

    @Test
    func emptyLegacyKindSetKeepsItsAllKindsMeaning() throws {
        var payload = try #require(
            JSONSerialization.jsonObject(
                with: JSONEncoder().encode(FeatureSettings.default)
            ) as? [String: Any]
        )
        payload["clipboardAssistantEnabledKinds"] = [String]()

        let decoded = try JSONDecoder().decode(
            FeatureSettings.self,
            from: JSONSerialization.data(withJSONObject: payload)
        )

        // Empty keeps its "all kinds" meaning at the use sites; the migration
        // must not shrink it to just the newly introduced kind.
        #expect(decoded.clipboardAssistantEnabledKinds.isEmpty)
    }

    @Test
    func legacyClipboardAssistantDefaultOrdersMigrateSystemSharingToTheEnd() throws {
        let legacyOrders: [ClipboardAssistantKind: [ClipboardAssistantActionKind]] = [
            .math: [.copyText, .addToQuickNote, .share, .sendToTeleprompter],
            .nonSystemLanguageText: [.translate, .search, .saveText, .addToQuickNote, .share, .sendToTeleprompter],
            .code: [.saveText, .addToQuickNote, .share, .sendToTeleprompter],
            .text: [.search, .saveText, .translate, .addToQuickNote, .share, .sendToTeleprompter],
        ]
        let legacy = try JSONEncoder().encode(
            LegacySettings(clipboardAssistantActionOrders: legacyOrders)
        )

        let decoded = try JSONDecoder().decode(FeatureSettings.self, from: legacy)

        for kind in [ClipboardAssistantKind.math, .nonSystemLanguageText, .code, .text] {
            #expect(decoded.clipboardAssistantActionOrders[kind] == ClipboardAssistantActionOrder.defaults(for: kind))
            #expect(decoded.clipboardAssistantActionOrders[kind]?.last == .share)
        }
    }

    @Test
    func clipboardAssistantSystemSharingIsLastOutsideTheRepairAction() {
        for kind in ClipboardAssistantKind.allCases where kind != .appCannotOpen {
            let order = ClipboardAssistantActionOrder.defaults(for: kind)
            #expect(order.last == .share)
        }
    }

    private struct LegacySettings: Encodable {
        let activityNoticeDisplayDuration: ActivityNoticeDisplayDuration = .threeSeconds
        let clipboardAssistantActionOrders: [ClipboardAssistantKind: [ClipboardAssistantActionKind]]
    }

    @Test
    func lidCloseAnimationDefaultsEnabledForNewAndLegacySettingsAndRoundTrips() throws {
        #expect(FeatureSettings.default.lidCloseAnimationEnabled)

        let legacy = Data(#"{"activityNoticeDisplayDuration":"threeSeconds"}"#.utf8)
        let legacySettings = try JSONDecoder().decode(FeatureSettings.self, from: legacy)
        #expect(legacySettings.lidCloseAnimationEnabled)

        var settings = FeatureSettings.default
        settings.lidCloseAnimationEnabled = false
        let decoded = try JSONDecoder().decode(
            FeatureSettings.self,
            from: JSONEncoder().encode(settings)
        )
        #expect(!decoded.lidCloseAnimationEnabled)
    }

    @Test
    func aiProgressDefaultsEnabledForNewAndLegacySettings() throws {
        #expect(FeatureSettings.default.aiProgressEnabled)

        let legacy = Data(#"{"activityNoticeDisplayDuration":"threeSeconds"}"#.utf8)
        let decoded = try JSONDecoder().decode(FeatureSettings.self, from: legacy)
        #expect(decoded.aiProgressEnabled)
    }

    @Test
    func collapsedProgressGlowDefaultsEnabledForNewAndLegacySettingsAndRoundTrips() throws {
        #expect(FeatureSettings.default.collapsedProgressGlowEnabled)

        let legacy = Data(#"{"activityNoticeDisplayDuration":"threeSeconds"}"#.utf8)
        let decodedLegacy = try JSONDecoder().decode(FeatureSettings.self, from: legacy)
        #expect(decodedLegacy.collapsedProgressGlowEnabled)

        var settings = FeatureSettings.default
        settings.collapsedProgressGlowEnabled = false
        let decoded = try JSONDecoder().decode(
            FeatureSettings.self,
            from: JSONEncoder().encode(settings)
        )
        #expect(!decoded.collapsedProgressGlowEnabled)
    }

    @Test
    func settingsMissingActivityDurationUsesDefaultAndPreservesExistingValues() throws {
        let data = Data(#"{"appearanceMode":"light","mediaEnabled":false,"fileShelfEnabled":true,"aiProgressEnabled":true,"downloaderEnabled":true,"updateChecksEnabled":true,"clipboardDetectionEnabled":false,"sideNoticesEnabled":true}"#.utf8)

        let decoded = try JSONDecoder().decode(FeatureSettings.self, from: data)

        #expect(decoded.activityNoticeDisplayDuration == .threeSeconds)
        #expect(decoded.appearanceMode == .light)
        #expect(!decoded.mediaEnabled)
        #expect(decoded.fileShelfEnabled)
        #expect(decoded.aiProgressEnabled)
        #expect(decoded.downloaderEnabled)
        #expect(decoded.updateChecksEnabled)
        #expect(!decoded.clipboardDetectionEnabled)
        #expect(decoded.sideNoticesEnabled)
    }

    @Test
    func keyboardSoundSettingsDefaultForLegacyPayloadAndRoundTrip() throws {
        let legacy = Data(#"{"activityNoticeDisplayDuration":"threeSeconds"}"#.utf8)
        let decodedLegacy = try JSONDecoder().decode(FeatureSettings.self, from: legacy)
        #expect(decodedLegacy.keyboardEnabled)
        #expect(decodedLegacy.keyboardTypingStatsEnabled)
        #expect(decodedLegacy.keyboardSelectedProfileID == "holypanda")

        // Round-trip a non-default value, or a dropped key would still decode to what we expect.
        var settings = FeatureSettings.default
        settings.keyboardEnabled = false
        settings.keyboardVolume = 0.62
        settings.keyboardTypingStatsEnabled = false
        let encoded = try JSONEncoder().encode(settings)
        let encodedText = String(decoding: encoded, as: UTF8.self)
        #expect(encodedText.contains("\"keyboardEnabled\""))
        let decoded = try JSONDecoder().decode(
            FeatureSettings.self,
            from: encoded
        )
        #expect(!decoded.keyboardEnabled)
        #expect(decoded.keyboardVolume == 0.62)
        #expect(!decoded.keyboardTypingStatsEnabled)
    }
    @Test
    func activityNoticeDisplayDurationRoundTripsAllCases() throws {
        for duration in ActivityNoticeDisplayDuration.allCases {
            var settings = FeatureSettings.default
            settings.activityNoticeDisplayDuration = duration
            settings.activityNoticeDisplayIDs = [1, 2]

            let encoded = try JSONEncoder().encode(settings)
            let decoded = try JSONDecoder().decode(FeatureSettings.self, from: encoded)

            #expect(decoded.activityNoticeDisplayDuration == duration)
            #expect(decoded.activityNoticeDisplayIDs == [1, 2])
        }
    }

    @Test
    func systemMonitorMenuBarSelectionAndDisplayStyleDefaultForLegacySettingsAndRoundTrip() throws {
        #expect(FeatureSettings.default.systemMonitorMenuBarMetrics == [.cpu])
        #expect(FeatureSettings.default.systemMonitorMenuBarDisplayStyle == .compact)

        let legacy = Data(#"{"mediaEnabled":true,"fileShelfEnabled":true,"aiProgressEnabled":true,"downloaderEnabled":true,"calendarEnabled":true,"weatherEnabled":true,"updateChecksEnabled":true,"automaticUpdatesEnabled":true,"clipboardDetectionEnabled":false,"sideNoticesEnabled":true,"hoverActivationEnabled":true,"activityNoticeDisplayDuration":"threeSeconds"}"#.utf8)
        let decodedLegacy = try JSONDecoder().decode(FeatureSettings.self, from: legacy)
        #expect(decodedLegacy.systemMonitorMenuBarMetrics == [.cpu])
        #expect(decodedLegacy.systemMonitorMenuBarDisplayStyle == .compact)
        #expect(decodedLegacy.menuBarAppIconEnabled)

        var settings = FeatureSettings.default
        settings.systemMonitorMenuBarMetrics = [.gpu, .memory, .fan]
        settings.systemMonitorMenuBarDisplayStyle = .detailed
        settings.menuBarAppIconEnabled = false
        let decoded = try JSONDecoder().decode(FeatureSettings.self, from: JSONEncoder().encode(settings))
        #expect(decoded.systemMonitorMenuBarMetrics == [.gpu, .memory, .fan])
        #expect(decoded.systemMonitorMenuBarDisplayStyle == .detailed)
        #expect(!decoded.menuBarAppIconEnabled)
    }

    @Test
    func mediaSourceDefaultsForLegacySettingsAndRoundTrips() throws {
        let legacy = Data(#"{"activityNoticeDisplayDuration":"threeSeconds"}"#.utf8)
        let decodedLegacy = try JSONDecoder().decode(FeatureSettings.self, from: legacy)
        #expect(decodedLegacy.mediaSource == .automatic)

        var settings = FeatureSettings.default
        settings.mediaSource = .spotify
        let decoded = try JSONDecoder().decode(
            FeatureSettings.self,
            from: JSONEncoder().encode(settings)
        )
        #expect(decoded.mediaSource == .spotify)
        #expect(MediaSourcePreference.appleMusic.bundleIdentifier == "com.apple.Music")
        #expect(MediaSourcePreference.automatic.bundleIdentifier == nil)
    }

    @Test
    func mediaCompactStyleDefaultsForLegacySettingsAndRoundTrips() throws {
        let legacy = Data(#"{"activityNoticeDisplayDuration":"threeSeconds"}"#.utf8)
        let decodedLegacy = try JSONDecoder().decode(FeatureSettings.self, from: legacy)
        #expect(decodedLegacy.mediaCompactStyle == .compact)

        var settings = FeatureSettings.default
        settings.mediaCompactStyle = .detailed
        let decoded = try JSONDecoder().decode(
            FeatureSettings.self,
            from: JSONEncoder().encode(settings)
        )
        #expect(decoded.mediaCompactStyle == .detailed)
    }

    @Test
    func updateChannelDefaultsForLegacySettingsAndRoundTrips() throws {
        let legacy = Data(#"{"activityNoticeDisplayDuration":"threeSeconds"}"#.utf8)
        let decodedLegacy = try JSONDecoder().decode(FeatureSettings.self, from: legacy)
        #expect(decodedLegacy.updateChannel == .release)

        var settings = FeatureSettings.default
        settings.updateChannel = .preview
        let decoded = try JSONDecoder().decode(
            FeatureSettings.self,
            from: JSONEncoder().encode(settings)
        )
        #expect(decoded.updateChannel == .preview)
    }

    @Test
    func activityNoticeDisplaySelectionUsesConnectedScreensWhenUnconfiguredOrUnavailable() {
        var settings = FeatureSettings.default
        let connected: Set<UInt32> = [1, 2]

        #expect(settings.resolvedActivityNoticeDisplayIDs(from: connected) == connected)

        settings.activityNoticeDisplayIDs = [2]
        #expect(settings.resolvedActivityNoticeDisplayIDs(from: connected) == [2])

        settings.activityNoticeDisplayIDs = [9]
        #expect(settings.resolvedActivityNoticeDisplayIDs(from: connected) == connected)
    }

    @Test
    func activityNoticeDisplayDurationExpiresAfterMatchesPresets() {
        #expect(ActivityNoticeDisplayDuration.threeSeconds.expiresAfter == 3)
        #expect(ActivityNoticeDisplayDuration.fiveSeconds.expiresAfter == 5)
        #expect(ActivityNoticeDisplayDuration.tenSeconds.expiresAfter == 10)
        #expect(ActivityNoticeDisplayDuration.thirtySeconds.expiresAfter == 30)
        #expect(ActivityNoticeDisplayDuration.always.expiresAfter == nil)
    }

    @Test
    func focusModeNoticeDisplayDurationDefaultsAndRoundTrips() throws {
        #expect(FeatureSettings.default.focusModeNoticeDisplayDuration == .threeSeconds)
        #expect(FocusModeNoticeDisplayDuration.threeSeconds.expiresAfter == 3)
        #expect(FocusModeNoticeDisplayDuration.always.expiresAfter == nil)

        var settings = FeatureSettings.default
        settings.focusModeNoticeDisplayDuration = .always
        let decoded = try JSONDecoder().decode(
            FeatureSettings.self,
            from: JSONEncoder().encode(settings)
        )
        #expect(decoded.focusModeNoticeDisplayDuration == .always)
    }

    @Test
    func toolboxEnabledDefaultsWhenMissingFromLegacyJSON() throws {
        let data = Data(#"{"mediaEnabled":false,"fileShelfEnabled":true,"aiProgressEnabled":true,"downloaderEnabled":true,"calendarEnabled":true,"weatherEnabled":true,"updateChecksEnabled":true,"automaticUpdatesEnabled":true,"clipboardDetectionEnabled":false,"sideNoticesEnabled":true,"hoverActivationEnabled":true,"activityNoticeDisplayDuration":"threeSeconds"}"#.utf8)
        let decoded = try JSONDecoder().decode(FeatureSettings.self, from: data)
        #expect(decoded.toolboxEnabled == true)
        #expect(decoded.timedIdleSleepPreventionEnabled)
        #expect(decoded.toolboxReminderEnabled == true)
        #expect(decoded.focusCountdownIslandEnabled == true)
        #expect(decoded.focusModeNoticeDisplayDuration == .threeSeconds)
        #expect(decoded.mediaEnabled == false)
    }

    @Test(arguments: [false, true])
    func explicitTimedKeepAwakeSettingSurvivesARoundTrip(enabled: Bool) throws {
        var settings = FeatureSettings.default
        #expect(settings.timedIdleSleepPreventionEnabled)
        settings.timedIdleSleepPreventionEnabled = enabled
        let decoded = try JSONDecoder().decode(FeatureSettings.self, from: JSONEncoder().encode(settings))
        #expect(decoded.timedIdleSleepPreventionEnabled == enabled)
    }

    @Test
    func islandZOrderAndNotificationMuteDefaultWhenMissingFromLegacyJSON() throws {
        let data = Data(#"{"mediaEnabled":true,"fileShelfEnabled":true,"aiProgressEnabled":true,"downloaderEnabled":true,"calendarEnabled":true,"toolboxEnabled":true,"weatherEnabled":true,"updateChecksEnabled":true,"automaticUpdatesEnabled":true,"clipboardDetectionEnabled":false,"sideNoticesEnabled":true,"hoverActivationEnabled":true,"activityNoticeDisplayDuration":"threeSeconds"}"#.utf8)
        let decoded = try JSONDecoder().decode(FeatureSettings.self, from: data)
        // Legacy configs lack these keys: collapsed island defaults to on-top; notifications default unmuted.
        #expect(decoded.islandCollapsedOnTop == true)
        #expect(decoded.notificationsMuted == false)
    }

    @Test
    func islandZOrderAndNotificationMuteRoundTrip() throws {
        var settings = FeatureSettings.default
        settings.islandCollapsedOnTop = false
        settings.notificationsMuted = true

        let decoded = try JSONDecoder().decode(
            FeatureSettings.self,
            from: JSONEncoder().encode(settings)
        )
        #expect(decoded.islandCollapsedOnTop == false)
        #expect(decoded.notificationsMuted == true)
    }

    @Test
    func focusCountdownIslandDisplayRoundTrips() throws {
        var settings = FeatureSettings.default
        settings.focusCountdownIslandEnabled = false

        let decoded = try JSONDecoder().decode(
            FeatureSettings.self,
            from: JSONEncoder().encode(settings)
        )

        #expect(decoded.focusCountdownIslandEnabled == false)
    }

    @Test
    func browserDownloadIslandDisplayRoundTripsAndDefaultsOnForLegacyJSON() throws {
        var settings = FeatureSettings.default
        #expect(settings.browserDownloadIslandEnabled == true)
        settings.browserDownloadIslandEnabled = false

        let decoded = try JSONDecoder().decode(
            FeatureSettings.self,
            from: JSONEncoder().encode(settings)
        )
        #expect(decoded.browserDownloadIslandEnabled == false)

        let legacy = Data(#"{"mediaEnabled":true,"fileShelfEnabled":true,"aiProgressEnabled":true,"downloaderEnabled":true,"calendarEnabled":true,"weatherEnabled":true,"updateChecksEnabled":true,"automaticUpdatesEnabled":true,"clipboardDetectionEnabled":false,"sideNoticesEnabled":true,"hoverActivationEnabled":true,"activityNoticeDisplayDuration":"threeSeconds"}"#.utf8)
        let legacyDecoded = try JSONDecoder().decode(FeatureSettings.self, from: legacy)
        #expect(legacyDecoded.browserDownloadIslandEnabled == true)
    }

    @Test
    func videoDownloadIslandDisplayRoundTripsAndDefaultsOnForLegacyJSON() throws {
        var settings = FeatureSettings.default
        #expect(settings.videoDownloadIslandEnabled == true)
        settings.videoDownloadIslandEnabled = false

        let decoded = try JSONDecoder().decode(
            FeatureSettings.self,
            from: JSONEncoder().encode(settings)
        )
        #expect(decoded.videoDownloadIslandEnabled == false)

        let legacy = Data(#"{"mediaEnabled":true,"fileShelfEnabled":true,"aiProgressEnabled":true,"downloaderEnabled":true,"calendarEnabled":true,"weatherEnabled":true,"updateChecksEnabled":true,"automaticUpdatesEnabled":true,"clipboardDetectionEnabled":false,"sideNoticesEnabled":true,"hoverActivationEnabled":true,"activityNoticeDisplayDuration":"threeSeconds"}"#.utf8)
        let legacyDecoded = try JSONDecoder().decode(FeatureSettings.self, from: legacy)
        #expect(legacyDecoded.videoDownloadIslandEnabled == true)
    }

    @Test
    func lockScreenPresentationOptionsDefaultWhenMissingFromExistingJSON() throws {
        let data = Data(#"{"mediaEnabled":true,"fileShelfEnabled":true,"aiProgressEnabled":true,"downloaderEnabled":true,"calendarEnabled":true,"weatherEnabled":true,"lockScreenInfoEnabled":true,"quickNotesEnabled":true,"updateChecksEnabled":true,"automaticUpdatesEnabled":true,"clipboardDetectionEnabled":false,"sideNoticesEnabled":true,"hoverActivationEnabled":true,"activityNoticeDisplayDuration":"threeSeconds"}"#.utf8)

        let decoded = try JSONDecoder().decode(FeatureSettings.self, from: data)

        #expect(decoded.lockScreenMessage.isEmpty)
        #expect(decoded.lockScreenShowsLunar == true)
    }

    @Test
    func clipboardHistoryDefaultsToEnabledWhenMissingFromExistingJSON() throws {
        let data = Data(#"{"mediaEnabled":true,"fileShelfEnabled":true,"aiProgressEnabled":true,"downloaderEnabled":true,"calendarEnabled":true,"weatherEnabled":true,"updateChecksEnabled":true,"automaticUpdatesEnabled":true,"clipboardDetectionEnabled":false,"sideNoticesEnabled":true,"hoverActivationEnabled":true,"activityNoticeDisplayDuration":"threeSeconds"}"#.utf8)

        let decoded = try JSONDecoder().decode(FeatureSettings.self, from: data)

        #expect(decoded.clipboardHistoryEnabled)
    }

    @Test
    func quickNotesEnabledDefaultsTrue() {
        #expect(FeatureSettings.default.quickNotesEnabled == true)
    }

    @Test
    func quickNotesEnabledDefaultsTrueWhenMissingFromLegacyJSON() throws {
        let data = Data(#"{"mediaEnabled":true,"fileShelfEnabled":true,"aiProgressEnabled":true,"downloaderEnabled":true,"calendarEnabled":true,"toolboxEnabled":true,"systemMonitorEnabled":true,"weatherEnabled":true,"lockScreenInfoEnabled":true,"updateChecksEnabled":true,"automaticUpdatesEnabled":true,"clipboardDetectionEnabled":false,"sideNoticesEnabled":true,"hoverActivationEnabled":true,"activityNoticeDisplayDuration":"threeSeconds","appearanceMode":"system"}"#.utf8)
        let decoded = try JSONDecoder().decode(FeatureSettings.self, from: data)
        #expect(decoded.quickNotesEnabled == true)
    }

    @Test
    func quickNotesEnabledRoundTrips() throws {
        var settings = FeatureSettings.default
        settings.quickNotesEnabled = false
        let decoded = try JSONDecoder().decode(
            FeatureSettings.self,
            from: JSONEncoder().encode(settings)
        )
        #expect(decoded.quickNotesEnabled == false)
    }

    @Test
    func voiceRecordingRetentionDefaultsAndRoundTrips() throws {
        let legacy = Data(#"{"activityNoticeDisplayDuration":"threeSeconds"}"#.utf8)
        let legacySettings = try JSONDecoder().decode(FeatureSettings.self, from: legacy)
        #expect(legacySettings.voiceRecordingRetentionEnabled)
        #expect(legacySettings.voiceRecordingCleanupPolicy == .never)
        #expect(VoiceRecordingCleanupPolicy.allCases == [
            .sevenDays,
            .fifteenDays,
            .thirtyDays,
            .never,
        ])

        for policy in VoiceRecordingCleanupPolicy.allCases {
            var settings = FeatureSettings.default
            settings.voiceRecordingRetentionEnabled = false
            settings.voiceRecordingCleanupPolicy = policy

            let decoded = try JSONDecoder().decode(
                FeatureSettings.self,
                from: JSONEncoder().encode(settings)
            )

            #expect(!decoded.voiceRecordingRetentionEnabled)
            #expect(decoded.voiceRecordingCleanupPolicy == policy)
        }
    }
    @Test
    func clipboardHistoryCleanupDefaultsToNeverForLegacySettingsAndRejectsInvalidPolicies() throws {
        #expect(FeatureSettings.default.clipboardHistoryCleanupPolicy == .never)
        for json in [
            #"{"activityNoticeDisplayDuration":"threeSeconds"}"#,
            #"{"clipboardHistoryCleanupPolicy":null}"#,
        ] {
            let settings = try JSONDecoder().decode(FeatureSettings.self, from: Data(json.utf8))
            #expect(settings.clipboardHistoryCleanupPolicy == .never)
        }
        #expect(throws: DecodingError.self) {
            try JSONDecoder().decode(
                FeatureSettings.self,
                from: Data(#"{"clipboardHistoryCleanupPolicy":"invalid"}"#.utf8)
            )
        }
    }

    @Test(arguments: VoiceRecordingCleanupPolicy.allCases, [false, true])
    func clipboardHistoryCleanupRoundTripsIndependentlyOfVoiceAndHistoryCapture(
        policy: VoiceRecordingCleanupPolicy, historyEnabled: Bool
    ) throws {
        let settings = FeatureSettings(
            clipboardHistoryEnabled: historyEnabled,
            clipboardHistoryCleanupPolicy: policy,
            voiceRecordingCleanupPolicy: .thirtyDays
        )
        let data = try JSONEncoder().encode(settings)
        let decoded = try JSONDecoder().decode(FeatureSettings.self, from: data)
        #expect(decoded.clipboardHistoryCleanupPolicy == policy)
        #expect(decoded.clipboardHistoryEnabled == historyEnabled)
        #expect(decoded.voiceRecordingCleanupPolicy == .thirtyDays)
    }

    @Test
    func voiceLexiconSelectionDefaultsForLegacySettingsAndRoundTrips() throws {
        #expect(FeatureSettings.default.voiceEnabledLexicons == VoiceLexicon.defaultEnabled)
        let terms = VoiceLexicon.terms(for: VoiceLexicon.defaultEnabled)
        let representativeTerms = [
            "SwiftUI", "GitHub", "SSH key", "DeepSeek Harness", "开源", "床前明月光", "YYDS", "杭州六小龙", "北京", "Apple", "玛巴洛沙韦", "民法典", "对等关税", "教育大模型",
            "哪吒之魔童闹海", "三角洲行动", "240小时过境免签", "即时零售"
        ]
        for term in representativeTerms {
            #expect(terms.contains(term))
        }
        #expect(Set(terms).count == terms.count)

        let contextualTerms = VoiceLexicon.contextualTerms(for: VoiceLexicon.defaultEnabled)
        #expect(contextualTerms.count <= 100)
        #expect(Set(contextualTerms).isSubset(of: Set(terms)))
        for lexicon in VoiceLexicon.allCases {
            let hints = VoiceLexicon.contextualTerms(for: [lexicon])
            #expect(!hints.isEmpty && hints.count <= 100)
            #expect(Set(hints).isSubset(of: Set(lexicon.terms)))
        }

        for lexicon in VoiceLexicon.allCases {
            #expect(!lexicon.terms.isEmpty)
            #expect(Set(lexicon.terms).count == lexicon.terms.count)
            #expect(!lexicon.title.isEmpty)
            #expect(!lexicon.detail.isEmpty)
        }

        let legacy = Data(#"{"activityNoticeDisplayDuration":"threeSeconds"}"#.utf8)
        let legacySettings = try JSONDecoder().decode(FeatureSettings.self, from: legacy)
        #expect(legacySettings.voiceEnabledLexicons == VoiceLexicon.defaultEnabled)

        var settings = FeatureSettings.default
        settings.voiceEnabledLexicons = [.computerTerms, .internetBuzzwords]
        let decoded = try JSONDecoder().decode(
            FeatureSettings.self,
            from: JSONEncoder().encode(settings)
        )
        #expect(decoded.voiceEnabledLexicons == [.computerTerms, .internetBuzzwords])
    }

    @Test
    func customVoiceHotwordsDefaultForLegacySettingsAndParticipateInRecognition() throws {
        let legacy = Data(#"{"activityNoticeDisplayDuration":"threeSeconds"}"#.utf8)
        let legacySettings = try JSONDecoder().decode(FeatureSettings.self, from: legacy)
        #expect(legacySettings.voiceCustomHotwords.isEmpty)

        let customHotwords = [" Zisla ", "RSP-VSR", "Zisla", ""]
        let contextualTerms = VoiceLexicon.contextualTerms(
            for: [],
            customTerms: customHotwords
        )
        #expect(contextualTerms == ["Zisla", "RSP-VSR"])

        let normalized = VoiceLexicon.normalizeTranscript(
            "zisla 和 rsp vsr",
            for: [],
            customTerms: customHotwords
        )
        #expect(normalized == "Zisla 和 RSP-VSR")

        let settings = FeatureSettings(voiceCustomHotwords: customHotwords)
        let decoded = try JSONDecoder().decode(FeatureSettings.self, from: JSONEncoder().encode(settings))
        #expect(decoded.voiceCustomHotwords == ["Zisla", "RSP-VSR"])
    }

    @Test
    func voiceLexiconNormalizationUsesEnabledTermsWithoutChangingOrdinaryText() {
        let normalized = VoiceLexicon.normalizeTranscript(
            "我在说 git hub 和 S S H key、S H key，也会用 mac os；painting 这个普通单词不要改。",
            for: [.computerTerms]
        )

        #expect(normalized.contains("GitHub"))
        #expect(normalized.contains("SSH key"))
        #expect(normalized.contains("macOS"))
        #expect(normalized.contains("painting"))

        let contextualGitHub = VoiceLexicon.normalizeTranscript(
            "get up的SSH key",
            for: [.computerTerms]
        )
        #expect(contextualGitHub == "GitHub的SSH key")

        for alias in ["git hub", "get-up", "get_up", "get.hub"] {
            let normalizedAlias = VoiceLexicon.normalizeTranscript(
                "请检查 \(alias) 的 SSH key",
                for: [.computerTerms]
            )
            #expect(normalizedAlias == "请检查 GitHub 的 SSH key")
        }

        let otherComputerContext = VoiceLexicon.normalizeTranscript(
            "把代码推到 get up 的 GitLab 仓库",
            for: [.computerTerms]
        )
        #expect(otherComputerContext == "把代码推到 GitHub 的 GitLab 仓库")

        let pullRequestContext = VoiceLexicon.normalizeTranscript(
            "你在get up提一个PR",
            for: [.computerTerms]
        )
        #expect(pullRequestContext == "你在GitHub提一个PR")

        let contextRecoveredAfterAI = VoiceLexicon.normalizeTranscript(
            "get up",
            for: [.computerTerms],
            contextualTranscript: "get up 的 SSH key"
        )
        #expect(contextRecoveredAfterAI == "GitHub")

        let contextRecoveredFromCanonicalRaw = VoiceLexicon.normalizeTranscript(
            "get up",
            for: [.computerTerms],
            contextualTranscript: "GitHub 的 SSH key"
        )
        #expect(contextRecoveredFromCanonicalRaw == "GitHub")

        let contextRecoveredAfterAIWithPullRequest = VoiceLexicon.normalizeTranscript(
            "get up",
            for: [.computerTerms],
            contextualTranscript: "你在get up提一个PR"
        )
        #expect(contextRecoveredAfterAIWithPullRequest == "GitHub")

        let ordinaryContextRemainsOrdinary = VoiceLexicon.normalizeTranscript(
            "get up",
            for: [.computerTerms],
            contextualTranscript: "早上我要 get up，然后去散步。"
        )
        #expect(ordinaryContextRemainsOrdinary == "get up")

        let ordinaryPhrase = VoiceLexicon.normalizeTranscript(
            "早上我要 get up，然后去散步。",
            for: [.computerTerms]
        )
        #expect(ordinaryPhrase.contains("get up"))
        #expect(!ordinaryPhrase.contains("GitHub"))

        let unrelatedLexiconContext = VoiceLexicon.normalizeTranscript(
            "早上我要 get up，然后播放 QQ 音乐。",
            for: [.computerTerms, .filmAndMusic]
        )
        #expect(unrelatedLexiconContext.contains("get up"))

        let mixedLexiconText = VoiceLexicon.normalizeTranscript(
            "QQ 音乐和 A 股",
            for: [.filmAndMusic, .financeAndBusiness]
        )
        #expect(mixedLexiconText == "QQ音乐和 A股")

        let openSourceTerms = VoiceLexicon.terms(for: [.computerTerms])
        for term in ["开源", "开源项目", "开源软件", "开源代码", "开源模型", "开源协议", "开放源代码"] {
            #expect(openSourceTerms.contains(term))
        }

        let openSourceNormalized = VoiceLexicon.normalizeTranscript(
            "这个开元项目的代码采用开元协议，另一个开元大模型发布到开元社区。",
            for: [.computerTerms]
        )
        #expect(openSourceNormalized == "这个开源项目的代码采用开源协议，另一个开源大模型发布到开源社区。")

        let ordinaryKaiyuan = VoiceLexicon.normalizeTranscript(
            "开元年间的故事发生在开元大道附近。",
            for: [.computerTerms]
        )
        #expect(ordinaryKaiyuan == "开元年间的故事发生在开元大道附近。")

        let ordinaryKaiyuanWithGenericVerb = VoiceLexicon.normalizeTranscript(
            "开元年间发布了一篇文章。",
            for: [.computerTerms]
        )
        #expect(ordinaryKaiyuanWithGenericVerb == "开元年间发布了一篇文章。")

        let ordinaryKaiyuanProject = VoiceLexicon.normalizeTranscript(
            "开元年间的项目留下了历史记录。",
            for: [.computerTerms]
        )
        #expect(ordinaryKaiyuanProject == "开元年间的项目留下了历史记录。")

        let sentenceScopedOpenSource = VoiceLexicon.normalizeTranscript(
            "开元年间的故事。这个开元项目发布到 GitLab 仓库。",
            for: [.computerTerms]
        )
        #expect(sentenceScopedOpenSource == "开元年间的故事。这个开源项目发布到 GitLab 仓库。")
    }

    @Test
    func computerLexiconIncludesCurrentAIAgentTools() {
        let terms = VoiceLexicon.terms(for: [.computerTerms])
        let agentTerms = [
            "Claude Code", "Codex", "OpenAI Codex", "Gemini CLI", "Grok CLI", "OpenCode", "Kimi Code", "Qwen Code",
            "Qoder CLI", "GLM Coding", "GitHub Copilot", "GitHub Copilot CLI", "DeepSeek Harness", "dsh", "Cordis", "Pi Coding Agent",
            "Amazon Q Developer CLI", "OpenHands", "Goose", "Browser Use", "LangGraph", "AutoGen", "CrewAI", "PydanticAI", "Semantic Kernel",
            "Google ADK", "A2A Protocol", "Agent Card", "MCP Registry", "Streamable HTTP", "OpenAI Compatible", "TRAE", "豆包", "Harnext"
        ]
        for term in agentTerms {
            #expect(terms.contains(term))
        }

        let normalized = VoiceLexicon.normalizeTranscript(
            "用 deep seek harness、claude code 和 mcp server 处理任务。",
            for: [.computerTerms]
        )
        #expect(normalized == "用 DeepSeek Harness、Claude Code 和 MCP Server 处理任务。")

        let currentTermsNormalized = VoiceLexicon.normalizeTranscript(
            "用 open hands、browser use、mcp registry 和 A 2 A protocol 编排任务。",
            for: [.computerTerms]
        )
        #expect(currentTermsNormalized == "用 OpenHands、Browser Use、MCP Registry 和 A2A Protocol 编排任务。")

        let brands = VoiceLexicon.contextualTerms(for: [.brandsAndProducts])
        for term in ["OpenAI", "Anthropic", "Moonshot AI", "通义千问", "豆包", "TRAE", "Z.ai", "Amazon Q"] {
            #expect(brands.contains(term))
        }
    }

    @Test
    func voiceStructuredFormattingDefaultsToTrueForNewAndLegacySettings() throws {
        #expect(FeatureSettings.default.voiceStructuredFormattingEnabled == true)

        let legacy = Data(#"{"activityNoticeDisplayDuration":"threeSeconds"}"#.utf8)
        let legacySettings = try JSONDecoder().decode(FeatureSettings.self, from: legacy)
        #expect(legacySettings.voiceStructuredFormattingEnabled == true)
    }

    @Test
    func voiceStructuredFormattingRoundTrips() throws {
        var settings = FeatureSettings.default
        settings.voiceStructuredFormattingEnabled = true

        let decoded = try JSONDecoder().decode(
            FeatureSettings.self,
            from: JSONEncoder().encode(settings)
        )

        #expect(decoded.voiceStructuredFormattingEnabled == true)
    }

    @Test
    func voiceStructuredFormattingPreservesExplicitFalse() throws {
        let explicitFalse = Data(#"{"activityNoticeDisplayDuration":"threeSeconds","voiceStructuredFormattingEnabled":false}"#.utf8)
        let decoded = try JSONDecoder().decode(FeatureSettings.self, from: explicitFalse)
        #expect(decoded.voiceStructuredFormattingEnabled == false)

        var settings = FeatureSettings.default
        settings.voiceStructuredFormattingEnabled = false
        let roundTripped = try JSONDecoder().decode(
            FeatureSettings.self,
            from: JSONEncoder().encode(settings)
        )
        #expect(roundTripped.voiceStructuredFormattingEnabled == false)
    }

    // MARK: - VoiceInputHotkeyPreset

    @Test
    func voiceInputHotkeyPresetLegacyStringDecoding() throws {
        let cases: [(String, VoiceInputHotkeyPreset)] = [
            (#""optionSpace""#, .optionSpace),
            (#""controlSpace""#, .controlSpace),
            (#""commandShiftV""#, .commandShiftV),
        ]
        for (json, expected) in cases {
            let decoded = try JSONDecoder().decode(VoiceInputHotkeyPreset.self, from: Data(json.utf8))
            #expect(decoded == expected)
            #expect(decoded.keyCode == expected.keyCode)
            #expect(decoded.carbonModifiers == expected.carbonModifiers)
            #expect(decoded.keyDisplayName == expected.keyDisplayName)
        }
    }

    @Test
    func voiceInputHotkeyPresetStructuredRoundTrip() throws {
        let custom = VoiceInputHotkeyPreset(
            keyCode: 40,
            carbonModifiers: 0x0100 | 0x0800,
            keyDisplayName: "K"
        )
        let data = try JSONEncoder().encode(custom)
        let jsonText = String(data: data, encoding: .utf8) ?? ""
        #expect(!jsonText.contains("optionSpace"))
        #expect(jsonText.contains("\"keyCode\""))
        #expect(jsonText.contains("\"carbonModifiers\""))
        #expect(jsonText.contains("\"keyDisplayName\""))
        #expect(jsonText.contains("\"K\""))

        let decoded = try JSONDecoder().decode(VoiceInputHotkeyPreset.self, from: data)
        #expect(decoded == custom)
        #expect(decoded.keyCode == 40)
        #expect(decoded.carbonModifiers == 0x0100 | 0x0800)
        #expect(decoded.keyDisplayName == "K")
        #expect(decoded.modifierSides == nil)
        #expect(decoded.displayName == "⌥⌘ K")
    }

    @Test
    func voiceInputHotkeyPresetUsesCarbonForModifierKeyCombinations() throws {
        let custom = VoiceInputHotkeyPreset(
            keyCode: 40,
            carbonModifiers: 0,
            keyDisplayName: "K",
            modifierSides: [.leftCommand, .rightShift]
        )

        #expect(!custom.requiresInputMonitoring)
        #expect(custom.carbonModifiers == 0x0100 | 0x0200)
        #expect(custom.displayName == "⌘⇧ K")
        #expect(custom.matches(keyCode: 40, modifierSides: [.leftCommand, .rightShift]))
        #expect(!custom.matches(keyCode: 40, modifierSides: [.rightCommand, .rightShift]))
        #expect(!custom.matches(keyCode: 40, modifierSides: [.leftCommand]))
        #expect(!custom.matches(keyCode: 41, modifierSides: [.leftCommand, .rightShift]))

        let data = try JSONEncoder().encode(custom)
        let decoded = try JSONDecoder().decode(VoiceInputHotkeyPreset.self, from: data)
        #expect(decoded == custom)
        #expect(decoded.modifierSides == [.leftCommand, .rightShift])
    }

    @Test
    func voiceInputModifierResolvesBothSidesForOptionCommandAndShift() {
        #expect(VoiceInputModifier(keyCode: 58) == .leftOption)
        #expect(VoiceInputModifier(keyCode: 61) == .rightOption)
        #expect(VoiceInputModifier(keyCode: 55) == .leftCommand)
        #expect(VoiceInputModifier(keyCode: 54) == .rightCommand)
        #expect(VoiceInputModifier(keyCode: 56) == .leftShift)
        #expect(VoiceInputModifier(keyCode: 60) == .rightShift)
        #expect(VoiceInputModifier(keyCode: 49) == nil)
    }

    @Test
    func voiceInputHotkeyPresetSupportsSingleKeysAndStandaloneModifiers() {
        let singleKey = VoiceInputHotkeyPreset(
            keyCode: 40,
            carbonModifiers: 0,
            keyDisplayName: "K"
        )
        #expect(singleKey.displayName == "K")
        #expect(!singleKey.requiresInputMonitoring)
        #expect(!singleKey.isModifierOnly)

        let leftOption = VoiceInputHotkeyPreset(
            keyCode: VoiceInputModifier.leftOption.keyCode,
            carbonModifiers: VoiceInputModifier.leftOption.carbonModifier,
            keyDisplayName: VoiceInputModifier.leftOption.displayName,
            modifierSides: [.leftOption]
        )
        #expect(leftOption.displayName == "左⌥")
        #expect(leftOption.requiresInputMonitoring)
        #expect(leftOption.isModifierOnly)
        #expect(leftOption.matches(
            keyCode: VoiceInputModifier.leftOption.keyCode,
            modifierSides: [.leftOption]
        ))
    }

    @Test
    func voiceInputHotkeyPresetDisplayNames() {
        #expect(VoiceInputHotkeyPreset.optionSpace.displayName == "⌥ Space")
        #expect(VoiceInputHotkeyPreset.controlSpace.displayName == "⌃ Space")
        // Matches the legacy enum display contract: ⌘⇧ V
        #expect(VoiceInputHotkeyPreset.commandShiftV.displayName == "⌘⇧ V")
        #expect(VoiceInputHotkeyPreset.modifierSymbols(carbonModifiers: 0x0100 | 0x0200) == "⌘⇧")
    }

    @Test
    func hotkeyConflictUsesRegistrationIdentity() {
        let generic = VoiceInputHotkeyPreset(
            keyCode: 40,
            carbonModifiers: 0x0100,
            keyDisplayName: "K"
        )
        let sideAware = VoiceInputHotkeyPreset(
            keyCode: 40,
            carbonModifiers: 0,
            keyDisplayName: "K",
            modifierSides: [.leftCommand]
        )
        let differentKey = VoiceInputHotkeyPreset(
            keyCode: 41,
            carbonModifiers: 0x0100,
            keyDisplayName: "L"
        )

        #expect(generic.conflicts(with: sideAware))
        #expect(!generic.conflicts(with: differentKey))
    }

    @Test
    func voiceInputHotkeyPresetLegacyInsideFeatureSettings() throws {
        // Same as other compatibility tests: legacy config has required fields + a single-string hotkey preset only
        let json = Data(#"""
        {"mediaEnabled":true,"fileShelfEnabled":true,"aiProgressEnabled":true,"downloaderEnabled":true,"calendarEnabled":true,"weatherEnabled":true,"updateChecksEnabled":true,"automaticUpdatesEnabled":true,"clipboardDetectionEnabled":false,"sideNoticesEnabled":true,"hoverActivationEnabled":true,"activityNoticeDisplayDuration":"threeSeconds","voiceInputHotkeyPreset":"controlSpace"}
        """#.utf8)
        let decoded = try JSONDecoder().decode(FeatureSettings.self, from: json)
        #expect(decoded.voiceInputHotkeyPreset == .controlSpace)
        #expect(decoded.voiceInputHotkeyPreset.displayName == "⌃ Space")
    }

    // MARK: - Island Appearance

    @Test
    func islandAppearanceDefaultsToBlackBackgroundWithLiquidGlass() throws {
        #expect(FeatureSettings.default.islandVisualStyle == .transparent)
        #expect(FeatureSettings.default.islandNotchBackground == .black)
        #expect(IslandVisualStyle.frosted.title == "磨砂玻璃")
        #expect(IslandVisualStyle.transparent.title == "Liquid Glass")
        #expect(IslandNotchBackground.black.title == "黑色")
        #expect(IslandNotchBackground.frosted.title == "磨砂玻璃")

        let legacy = Data(#"{"activityNoticeDisplayDuration":"threeSeconds"}"#.utf8)
        let decodedLegacy = try JSONDecoder().decode(FeatureSettings.self, from: legacy)
        #expect(decodedLegacy.islandVisualStyle == .transparent)
        #expect(decodedLegacy.islandNotchBackground == .black)
    }

    @Test
    func islandVisualStyleRoundTrips() throws {
        var settings = FeatureSettings.default
        settings.islandVisualStyle = .transparent
        let decoded = try JSONDecoder().decode(
            FeatureSettings.self,
            from: JSONEncoder().encode(settings)
        )
        #expect(decoded.islandVisualStyle == .transparent)

        settings.islandVisualStyle = .frosted
        let decodedFrosted = try JSONDecoder().decode(
            FeatureSettings.self,
            from: JSONEncoder().encode(settings)
        )
        #expect(decodedFrosted.islandVisualStyle == .frosted)
    }

    @Test
    func islandNotchBackgroundRoundTrips() throws {
        for background in IslandNotchBackground.allCases {
            var settings = FeatureSettings.default
            settings.islandNotchBackground = background

            let decoded = try JSONDecoder().decode(
                FeatureSettings.self,
                from: JSONEncoder().encode(settings)
            )

            #expect(decoded.islandNotchBackground == background)
        }
    }

    @Test
    func removedLiquidGlassNotchBackgroundMigratesToFrosted() throws {
        let legacy = Data(#""liquidGlass""#.utf8)

        let decoded = try JSONDecoder().decode(IslandNotchBackground.self, from: legacy)

        #expect(decoded == .frosted)
    }

    @Test
    func compactStatusPriorityDefaultsForLegacySettings() throws {
        let legacy = Data(#"{"activityNoticeDisplayDuration":"threeSeconds"}"#.utf8)

        let decoded = try JSONDecoder().decode(FeatureSettings.self, from: legacy)

        #expect(decoded.compactStatusPriority == CompactStatusPriority.defaultOrder)
    }

    @Test
    func compactStatusPriorityRoundTripsCustomOrder() throws {
        var settings = FeatureSettings.default
        settings.compactStatusPriority = [
            .media,
            .aiActivity,
            .aiAccountBalance,
            .focusMode,
            .transient,
            .updateAvailable,
            .mail,
            .videoDownload,
            .browserDownload,
            .meeting,
            .focusCountdown,
            .toolboxReminder,
            .systemMonitor,
        ]

        let decoded = try JSONDecoder().decode(
            FeatureSettings.self,
            from: JSONEncoder().encode(settings)
        )

        #expect(decoded.compactStatusPriority == settings.compactStatusPriority)
    }

    @Test
    func compactStatusPriorityDeduplicatesAndAppendsMissingValues() throws {
        let data = Data(#"""
        {"activityNoticeDisplayDuration":"threeSeconds","compactStatusPriority":["media","transient","media","aiActivity"]}
        """#.utf8)

        let decoded = try JSONDecoder().decode(FeatureSettings.self, from: data)

        #expect(decoded.compactStatusPriority == [
            .media,
            .transient,
            .aiActivity,
            .videoDownload,
            .browserDownload,
            .mail,
            .meeting,
            .focusCountdown,
            .focusMode,
            .aiAccountBalance,
            .toolboxReminder,
            .updateAvailable,
            .systemMonitor,
        ])
    }

    @Test
    func moduleOrderDefaultsAndNormalizesLegacyValues() throws {
        let legacy = Data(#"{"moduleOrder":["clipboard","clipboard","unknown","mail"]}"#.utf8)
        let decoded = try JSONDecoder().decode(FeatureSettings.self, from: legacy)

        #expect(decoded.moduleOrder == [
            .clipboard,
            .mail,
            .dashboard,
            .shelf,
            .download,
            .agenda,
            .toolbox,
            .quickNotes,
            .aiMonitor,
            .keyboardSound,
            .system,
            .volumeMixer,
        ])
        #expect(FeatureSettings.default.moduleOrder == IslandModuleOrder.defaultOrder)
    }

    @Test
    func moduleOrderRoundTripsAndExcludesLockScreen() throws {
        var settings = FeatureSettings.default
        settings.moduleOrder = [.pdf, .dashboard, .pdf]
        let decoded = try JSONDecoder().decode(
            FeatureSettings.self,
            from: JSONEncoder().encode(settings)
        )

        #expect(decoded.moduleOrder == [
            .volumeMixer,
            .dashboard,
            .shelf,
            .clipboard,
            .download,
            .agenda,
            .toolbox,
            .quickNotes,
            .aiMonitor,
            .keyboardSound,
            .mail,
            .system,
        ])
        #expect(!decoded.moduleOrder.contains { $0.rawValue == "lockScreen" })
    }

    @Test(arguments: [
        ["battery", "mail", "system", "battery"],
        ["system", "mail", "battery", "system"],
        ["battery", "mail"],
    ])
    func legacyBatteryModuleOrderMergesAtFirstMonitorPosition(rawValues: [String]) throws {
        let payload = try JSONSerialization.data(withJSONObject: ["moduleOrder": rawValues])
        let decoded = try JSONDecoder().decode(FeatureSettings.self, from: payload)

        #expect(Array(decoded.moduleOrder.prefix(2)) == [.system, .mail])
        #expect(decoded.moduleOrder.filter { $0 == .system }.count == 1)
        #expect(!decoded.moduleOrder.contains(.battery))
        #expect(Set(decoded.moduleOrder) == Set(IslandModuleOrder.defaultOrder))
        let roundTripped = try JSONDecoder().decode(
            FeatureSettings.self, from: JSONEncoder().encode(decoded)
        )
        #expect(roundTripped.moduleOrder == decoded.moduleOrder)
    }

    @Test
    func screenshotHotkeysDefaultForLegacySettings() throws {
        let legacy = Data(#"{"activityNoticeDisplayDuration":"threeSeconds"}"#.utf8)
        let decoded = try JSONDecoder().decode(FeatureSettings.self, from: legacy)

        #expect(decoded.screenshotEnabled)
        #expect(decoded.screenshotHotkey.keyCode == 18)
        #expect(decoded.screenshotHotkey.carbonModifiers == 0x1000)
        #expect(decoded.screenshotHotkey.keyDisplayName == "1")

        #expect(decoded.screenshotPinHotkey.keyCode == 18)
        #expect(decoded.screenshotPinHotkey.carbonModifiers == 0x1000)
        #expect(decoded.screenshotPinHotkey.keyDisplayName == "1")
        #expect(decoded.screenshotHotkey == ScreenshotHotkeyDefaults.capture)
        #expect(decoded.screenshotPinHotkey == ScreenshotHotkeyDefaults.pin)
        #expect(decoded.screenshotLongHotkey == ScreenshotHotkeyDefaults.longCapture)
        #expect(decoded.screenshotLongHotkey.keyCode == 19)
        #expect(decoded.screenshotLongHotkey.carbonModifiers == 0x1000)
        #expect(decoded.screenshotToolHotkeys == ScreenshotHotkeyDefaults.tools)
        #expect(decoded.screenshotToolHotkeys.count == 10)
    }

    @Test
    func screenshotEnabledRoundTripsWithoutChangingCustomizedHotkeys() throws {
        var settings = FeatureSettings.default
        settings.screenshotEnabled = false
        settings.screenshotHotkey = VoiceInputHotkeyPreset(
            keyCode: 45,
            carbonModifiers: 0x0800,
            keyDisplayName: "N"
        )
        settings.screenshotPinHotkey = VoiceInputHotkeyPreset(
            keyCode: 46,
            carbonModifiers: 0x0800,
            keyDisplayName: "M"
        )

        let decoded = try JSONDecoder().decode(
            FeatureSettings.self,
            from: JSONEncoder().encode(settings)
        )

        #expect(!decoded.screenshotEnabled)
        #expect(decoded.screenshotHotkey == settings.screenshotHotkey)
        #expect(decoded.screenshotPinHotkey == settings.screenshotPinHotkey)
    }

    @Test
    func screenshotHotkeysRoundTrip() throws {
        var settings = FeatureSettings.default
        settings.screenshotHotkey = VoiceInputHotkeyPreset(
            keyCode: 45,
            carbonModifiers: 0x0800,
            keyDisplayName: "N"
        )
        settings.screenshotPinHotkey = VoiceInputHotkeyPreset(
            keyCode: 46,
            carbonModifiers: 0x0800,
            keyDisplayName: "M"
        )
        settings.screenshotLongHotkey = VoiceInputHotkeyPreset(
            keyCode: 17,
            carbonModifiers: 0x0100,
            keyDisplayName: "T"
        )
        settings.screenshotToolHotkeys["rectangle"] = VoiceInputHotkeyPreset(
            keyCode: 15,
            carbonModifiers: 0x0100,
            keyDisplayName: "R"
        )

        let decoded = try JSONDecoder().decode(
            FeatureSettings.self,
            from: JSONEncoder().encode(settings)
        )

        #expect(decoded.screenshotHotkey.keyCode == 45)
        #expect(decoded.screenshotHotkey.carbonModifiers == 0x0800)
        #expect(decoded.screenshotHotkey.keyDisplayName == "N")

        #expect(decoded.screenshotPinHotkey.keyCode == 46)
        #expect(decoded.screenshotPinHotkey.carbonModifiers == 0x0800)
        #expect(decoded.screenshotPinHotkey.keyDisplayName == "M")
        #expect(decoded.screenshotLongHotkey == settings.screenshotLongHotkey)
        #expect(decoded.screenshotToolHotkeys == settings.screenshotToolHotkeys)
    }

    @Test
    func screenshotToolSettingsDiscardRemovedStoredTool() throws {
        var legacy = FeatureSettings.default
        let custom = VoiceInputHotkeyPreset(
            keyCode: 15,
            carbonModifiers: 0x0100,
            keyDisplayName: "R"
        )
        legacy.screenshotToolHotkeys["rectangle"] = custom
        legacy.screenshotToolHotkeys["emoji"] = VoiceInputHotkeyPreset(
            keyCode: 23,
            carbonModifiers: 0x1200,
            keyDisplayName: "5"
        )

        let decoded = try JSONDecoder().decode(
            FeatureSettings.self,
            from: JSONEncoder().encode(legacy)
        )
        #expect(decoded.screenshotToolHotkeys["emoji"] == nil)
        #expect(decoded.screenshotToolHotkeys["rectangle"] == custom)

        let stored = try #require(JSONSerialization.jsonObject(
            with: JSONEncoder().encode(decoded)
        ) as? [String: Any])
        let toolHotkeys = try #require(stored["screenshotToolHotkeys"] as? [String: Any])
        #expect(toolHotkeys["emoji"] == nil)

        let initialized = FeatureSettings(screenshotToolHotkeys: legacy.screenshotToolHotkeys)
        #expect(initialized.screenshotToolHotkeys["emoji"] == nil)
        #expect(initialized.screenshotToolHotkeys["rectangle"] == custom)
    }

    @Test
    func screenshotToolOldDefaultsMigrateAfterRemovedToolIsFiltered() throws {
        var legacy = FeatureSettings.default
        legacy.screenshotToolHotkeys = Self.previousScreenshotToolHotkeys
        legacy.screenshotPinHotkey = .init(keyCode: 19, carbonModifiers: 0x1000, keyDisplayName: "2")
        legacy.screenshotLongHotkey = .init(keyCode: 20, carbonModifiers: 0x1000, keyDisplayName: "3")
        legacy.screenshotToolHotkeys["emoji"] = VoiceInputHotkeyPreset(
            keyCode: 23,
            carbonModifiers: 0x1200,
            keyDisplayName: "5"
        )
        var object = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(legacy)) as? [String: Any])
        object.removeValue(forKey: "screenshotHotkeyVersion")
        object.removeValue(forKey: "screenshotStashHotkey")
        object.removeValue(forKey: "screenshotEditorLongHotkey")
        let data = try JSONSerialization.data(withJSONObject: object)

        let decoded = try JSONDecoder().decode(FeatureSettings.self, from: data)

        #expect(decoded.screenshotToolHotkeys == ScreenshotHotkeyDefaults.tools)
        #expect(decoded.screenshotToolHotkeys["rectangle"]?.keyCode == 20)
        #expect(decoded.screenshotHotkey == legacy.screenshotHotkey)
        #expect(decoded.screenshotPinHotkey == ScreenshotHotkeyDefaults.pin)
        #expect(decoded.screenshotLongHotkey == ScreenshotHotkeyDefaults.longCapture)
        let restarted = try JSONDecoder().decode(
            FeatureSettings.self,
            from: JSONEncoder().encode(decoded)
        )
        #expect(restarted.screenshotToolHotkeys == ScreenshotHotkeyDefaults.tools)
    }

    @Test
    func screenshotToolOldDefaultsWithOneCustomKeyRemainUnchanged() throws {
        var legacy = FeatureSettings.default
        legacy.screenshotToolHotkeys = Self.previousScreenshotToolHotkeys
        legacy.screenshotToolHotkeys["rectangle"] = VoiceInputHotkeyPreset(
            keyCode: 15,
            carbonModifiers: 0x0100,
            keyDisplayName: "R"
        )
        var object = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(legacy)) as? [String: Any])
        object["screenshotHotkeyVersion"] = 1

        let decoded = try JSONDecoder().decode(
            FeatureSettings.self,
            from: JSONSerialization.data(withJSONObject: object)
        )

        for (id, hotkey) in legacy.screenshotToolHotkeys {
            #expect(decoded.screenshotToolHotkeys[id] == hotkey)
        }
    }

    @Test
    func screenshotToolDefaultsFollowControlNumbersThenLetters() {
        let expected: [(String, UInt32, String)] = [
            ("rectangle", 20, "3"),
            ("ellipse", 21, "4"),
            ("brush", 23, "5"),
            ("highlighter", 22, "6"),
            ("arrow", 26, "7"),
            ("number", 28, "8"),
            ("text", 25, "9"),
            ("mosaic", 29, "0"),
            ("extraction", 0, "A"),
            ("region", 8, "C"),
        ]
        #expect(ScreenshotHotkeyDefaults.tools.count == expected.count)
        for (tool, keyCode, displayName) in expected {
            let hotkey = ScreenshotHotkeyDefaults.tools[tool]
            #expect(hotkey?.keyCode == keyCode, "Wrong key for \(tool)")
            #expect(hotkey?.carbonModifiers == 0x1000, "Wrong modifiers for \(tool)")
            #expect(hotkey?.keyDisplayName == displayName, "Wrong display name for \(tool)")
        }
    }

    @Test
    func screenshotHotkeysDecodeNullAndEmptyValuesAndRejectMalformedRecords() throws {
        let nullValues = try JSONDecoder().decode(
            FeatureSettings.self,
            from: Data(#"{"screenshotLongHotkey":null,"screenshotToolHotkeys":null}"#.utf8)
        )
        #expect(nullValues.screenshotLongHotkey == ScreenshotHotkeyDefaults.longCapture)
        #expect(nullValues.screenshotToolHotkeys == ScreenshotHotkeyDefaults.tools)

        let emptyTools = try JSONDecoder().decode(
            FeatureSettings.self,
            from: Data(#"{"screenshotToolHotkeys":{}}"#.utf8)
        )
        #expect(Set(emptyTools.screenshotToolHotkeys.keys) == ["highlighter", "extraction", "region"])

        for json in [
            #"{"screenshotLongHotkey":"unknown"}"#,
            #"{"screenshotToolHotkeys":[]}"#,
            #"{"screenshotToolHotkeys":{"rectangle":{"keyCode":"invalid"}}}"#,
        ] {
            #expect(throws: DecodingError.self) {
                _ = try JSONDecoder().decode(FeatureSettings.self, from: Data(json.utf8))
            }
        }
    }

    @Test
    func screenshotPinnedToolbarVisibilityDefaultsOnForLegacySettingsAndRoundTrips() throws {
        #expect(FeatureSettings.default.screenshotPinnedToolbarVisible)

        let legacy = Data(#"{"activityNoticeDisplayDuration":"threeSeconds"}"#.utf8)
        let legacyDecoded = try JSONDecoder().decode(FeatureSettings.self, from: legacy)
        #expect(legacyDecoded.screenshotPinnedToolbarVisible)

        var settings = FeatureSettings.default
        settings.screenshotPinnedToolbarVisible = false
        let decoded = try JSONDecoder().decode(
            FeatureSettings.self,
            from: JSONEncoder().encode(settings)
        )
        #expect(!decoded.screenshotPinnedToolbarVisible)
    }

    @Test
    func backgroundSoundSettingsDefaultForLegacyConfigurationAndRoundTrip() throws {
        let legacy = Data(#"{"activityNoticeDisplayDuration":"threeSeconds"}"#.utf8)
        let legacySettings = try JSONDecoder().decode(FeatureSettings.self, from: legacy)
        #expect(!legacySettings.systemBackgroundSoundEnabled)
        #expect(legacySettings.systemBackgroundSound == .rain)
        #expect(legacySettings.systemBackgroundSoundStopsWhenUnused)

        var settings = FeatureSettings.default
        settings.systemBackgroundSoundEnabled = true
        settings.systemBackgroundSound = .ocean
        settings.systemBackgroundSoundStopsWhenUnused = false
        let decoded = try JSONDecoder().decode(
            FeatureSettings.self,
            from: JSONEncoder().encode(settings)
        )
        #expect(decoded.systemBackgroundSoundEnabled)
        #expect(decoded.systemBackgroundSound == .ocean)
        #expect(!decoded.systemBackgroundSoundStopsWhenUnused)
    }

    @Test
    func backgroundSoundNamesRemainCompatibleAcrossMacOSVersions() throws {
        let legacy = Data(#"{"activityNoticeDisplayDuration":"threeSeconds","systemBackgroundSound":"BalancedNoise"}"#.utf8)
        let legacySettings = try JSONDecoder().decode(FeatureSettings.self, from: legacy)
        #expect(legacySettings.systemBackgroundSound == .balancedNoise)

        var settings = FeatureSettings.default
        settings.systemBackgroundSound = .pinkNoise
        let decoded = try JSONDecoder().decode(
            FeatureSettings.self,
            from: JSONEncoder().encode(settings)
        )
        #expect(decoded.systemBackgroundSound == .pinkNoise)
    }
}

@Test
func voiceLexiconClassicalPoetryTermsAppearWhenEnabled() {
    let enabled: Set<VoiceLexicon> = [.classicalPoetry]
    let terms = VoiceLexicon.terms(for: enabled)
    let contextualTerms = VoiceLexicon.contextualTerms(for: enabled)

    #expect(terms.contains("唐诗"))
    #expect(terms.contains("李白"))
    #expect(contextualTerms.contains("唐诗"))
    #expect(contextualTerms.contains("李白"))
}

@Test
func voiceLexiconInternetBuzzwordsTermsAppearWhenEnabled() {
    let enabled: Set<VoiceLexicon> = [.internetBuzzwords]
    let terms = VoiceLexicon.terms(for: enabled)
    let contextualTerms = VoiceLexicon.contextualTerms(for: enabled)

    #expect(terms.contains("YYDS"))
    #expect(terms.contains("破防"))
    #expect(contextualTerms.contains("YYDS"))
    #expect(contextualTerms.contains("破防"))
}

@Test
func voiceLexiconPeopleAndPlacesTermsAppearWhenEnabled() {
    let enabled: Set<VoiceLexicon> = [.peopleAndPlaces]
    let terms = VoiceLexicon.terms(for: enabled)
    let contextualTerms = VoiceLexicon.contextualTerms(for: enabled)

    #expect(terms.contains("北京"))
    #expect(terms.contains("马云"))
    #expect(contextualTerms.contains("北京"))
    #expect(contextualTerms.contains("马云"))
}

@Test
func voiceLexiconBrandsAndProductsTermsAppearWhenEnabled() {
    let enabled: Set<VoiceLexicon> = [.brandsAndProducts]
    let terms = VoiceLexicon.terms(for: enabled)
    let contextualTerms = VoiceLexicon.contextualTerms(for: enabled)

    #expect(terms.contains("iPhone"))
    #expect(terms.contains("ChatGPT"))
    #expect(contextualTerms.contains("iPhone"))
    #expect(contextualTerms.contains("ChatGPT"))
}

@Test
func voiceLexiconMedicineAndHealthTermsAppearWhenEnabled() {
    let enabled: Set<VoiceLexicon> = [.medicineAndHealth]
    let terms = VoiceLexicon.terms(for: enabled)
    let contextualTerms = VoiceLexicon.contextualTerms(for: enabled)

    #expect(terms.contains("新冠"))
    #expect(terms.contains("布洛芬"))
    #expect(contextualTerms.contains("新冠"))
    #expect(contextualTerms.contains("布洛芬"))
}

@Test
func voiceLexiconLawAndGovernmentTermsAppearWhenEnabled() {
    let enabled: Set<VoiceLexicon> = [.lawAndGovernment]
    let terms = VoiceLexicon.terms(for: enabled)
    let contextualTerms = VoiceLexicon.contextualTerms(for: enabled)

    #expect(terms.contains("民法典"))
    #expect(terms.contains("知识产权"))
    #expect(contextualTerms.contains("民法典"))
    #expect(contextualTerms.contains("知识产权"))
}

@Test
func voiceLexiconFinanceAndBusinessTermsAppearWhenEnabled() {
    let enabled: Set<VoiceLexicon> = [.financeAndBusiness]
    let terms = VoiceLexicon.terms(for: enabled)
    let contextualTerms = VoiceLexicon.contextualTerms(for: enabled)

    #expect(terms.contains("股票"))
    #expect(terms.contains("市盈率"))
    #expect(contextualTerms.contains("股票"))
    #expect(contextualTerms.contains("市盈率"))
}

@Test
func voiceLexiconEducationAndResearchTermsAppearWhenEnabled() {
    let enabled: Set<VoiceLexicon> = [.educationAndResearch]
    let terms = VoiceLexicon.terms(for: enabled)
    let contextualTerms = VoiceLexicon.contextualTerms(for: enabled)

    #expect(terms.contains("论文"))
    #expect(terms.contains("自然语言处理"))
    #expect(contextualTerms.contains("论文"))
    #expect(contextualTerms.contains("自然语言处理"))
}

@Test
func voiceLexiconFilmAndMusicTermsAppearWhenEnabled() {
    let enabled: Set<VoiceLexicon> = [.filmAndMusic]
    let terms = VoiceLexicon.terms(for: enabled)
    let contextualTerms = VoiceLexicon.contextualTerms(for: enabled)

    #expect(terms.contains("周杰伦"))
    #expect(terms.contains("三体"))
    #expect(contextualTerms.contains("周杰伦"))
    #expect(contextualTerms.contains("三体"))
}

@Test
func voiceLexiconGamesAndAnimeTermsAppearWhenEnabled() {
    let enabled: Set<VoiceLexicon> = [.gamesAndAnime]
    let terms = VoiceLexicon.terms(for: enabled)
    let contextualTerms = VoiceLexicon.contextualTerms(for: enabled)

    #expect(terms.contains("原神"))
    #expect(terms.contains("黑神话：悟空"))
    #expect(contextualTerms.contains("原神"))
    #expect(contextualTerms.contains("黑神话：悟空"))
}

@Test
func voiceLexiconTravelAndTransportTermsAppearWhenEnabled() {
    let enabled: Set<VoiceLexicon> = [.travelAndTransport]
    let terms = VoiceLexicon.terms(for: enabled)
    let contextualTerms = VoiceLexicon.contextualTerms(for: enabled)

    #expect(terms.contains("高铁"))
    #expect(terms.contains("高德地图"))
    #expect(contextualTerms.contains("高铁"))
    #expect(contextualTerms.contains("高德地图"))
}

@Test
func voiceLexiconDailyLifeTermsAppearWhenEnabled() {
    let enabled: Set<VoiceLexicon> = [.dailyLife]
    let terms = VoiceLexicon.terms(for: enabled)
    let contextualTerms = VoiceLexicon.contextualTerms(for: enabled)

    #expect(terms.contains("外卖"))
    #expect(terms.contains("奶茶"))
    #expect(contextualTerms.contains("外卖"))
    #expect(contextualTerms.contains("奶茶"))
}
