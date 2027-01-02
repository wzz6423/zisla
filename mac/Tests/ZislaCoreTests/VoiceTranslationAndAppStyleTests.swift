import Foundation
import Testing
@testable import ZislaCore

struct VoiceTranslationAndAppStyleTests {
    @Test
    func targetLanguagesMatchAllAppLanguagesWithDistinctMetadata() {
        let languages = VoiceTranslationTargetLanguage.allCases
        #expect(languages.count == 17)
        #expect(Set(languages.map(\.rawValue)) == Set(AppLanguage.allCases.map(\.rawValue)))
        #expect(Set(languages.map(\.shortCode)).count == languages.count)
        #expect(Set(languages.map(\.promptLanguageName)).count == languages.count)
        for required in [
            VoiceTranslationTargetLanguage.english,
            .simplifiedChinese,
            .traditionalChinese,
            .japanese,
            .korean,
            .french,
            .german,
            .spanish,
            .italian,
            .brazilianPortuguese,
            .russian,
            .arabic,
            .dutch,
            .thai,
            .indonesian,
            .vietnamese,
            .turkish,
        ] {
            #expect(languages.contains(required))
        }
        #expect(VoiceTranslationTargetLanguage.simplifiedChinese.translationServiceCode == "zh-CN")
        #expect(VoiceTranslationTargetLanguage.traditionalChinese.translationServiceCode == "zh-TW")
        for language in languages where language != .simplifiedChinese && language != .traditionalChinese {
            #expect(language.translationServiceCode == language.rawValue)
        }
    }

    @Test
    func allSixAppStylePresetsRoundTripWithDistinctMetadata() throws {
        let presets = VoiceAppStylePreset.allCases
        #expect(presets == [.defaultFaithful, .casualChat, .formalEmail, .technicalCode, .conciseNote, .custom])
        #expect(Set(presets.map(\.titleKey)).count == presets.count)
        #expect(Set(presets.map(\.detailKey)).count == presets.count)
        for preset in presets {
            let rule = VoiceAppStyleRule(
                bundleIdentifier: "com.example.\(preset.rawValue)",
                appName: preset.rawValue,
                preset: preset,
                customInstruction: preset == .custom ? "Keep concise." : nil
            )
            let decoded = try JSONDecoder().decode(VoiceAppStyleRule.self, from: JSONEncoder().encode(rule))
            #expect(decoded == rule)
        }
    }

    @Test
    func legacySettingsDefaultTranslationOnAndPreserveExplicitOptOut() throws {
        #expect(FeatureSettings.default.voiceTranslationEnabled)
        #expect(!FeatureSettings.default.voiceAppStyleEnabled)
        #expect(FeatureSettings.default.voiceTranslationHotkey == .optionT)
        #expect(VoiceInputHotkeyPreset.optionT == VoiceInputHotkeyPreset(keyCode: 17, carbonModifiers: 0x0800, keyDisplayName: "T"))
        #expect(FeatureSettings.default.activeVoiceInputBindings.count == 2)
        #expect(FeatureSettings.default.activeVoiceInputBindings.contains { $0.translates && $0.hotkey == .optionT })

        let missingFlagPayloads = [
            "{}",
            #"{"voiceInputEnabled":true,"voiceTranslationTargetLanguage":"unknown-lang"}"#,
        ]
        for json in missingFlagPayloads {
            let settings = try JSONDecoder().decode(FeatureSettings.self, from: Data(json.utf8))
            #expect(settings.voiceTranslationEnabled)
            #expect(settings.voiceTranslationTargetLanguage == .english)
            #expect(settings.voiceTranslationHotkey == .optionT)
            #expect(!settings.voiceAppStyleEnabled)
            #expect(settings.voiceAppStyleRules.isEmpty)
        }

        let explicitOptOutPayloads = [
            #"{"voiceTranslationEnabled":false,"voiceTranslationHotkey":null}"#,
            #"{"voiceHotkeyDefaultsVersion":1,"voiceTranslationEnabled":false,"voiceTranslationHotkey":null}"#,
        ]
        for json in explicitOptOutPayloads {
            let settings = try JSONDecoder().decode(FeatureSettings.self, from: Data(json.utf8))
            #expect(!settings.voiceTranslationEnabled)
            #expect(settings.voiceTranslationTargetLanguage == .english)
            #expect(settings.voiceTranslationHotkey == .optionT)
            #expect(!settings.voiceAppStyleEnabled)
            #expect(settings.voiceAppStyleRules.isEmpty)
        }

        // Version 2 respects an explicit clear (nil) across reloads.
        let clearedV2 = #"{"voiceHotkeyDefaultsVersion":2,"voiceTranslationEnabled":false,"voiceTranslationHotkey":null}"#
        let decodedClearedV2 = try JSONDecoder().decode(FeatureSettings.self, from: Data(clearedV2.utf8))
        #expect(!decodedClearedV2.voiceTranslationEnabled)
        #expect(decodedClearedV2.voiceTranslationHotkey == nil)

        var migratedThenCleared = try JSONDecoder().decode(FeatureSettings.self, from: Data("{}".utf8))
        #expect(migratedThenCleared.voiceTranslationHotkey == .optionT)
        migratedThenCleared.voiceTranslationHotkey = nil
        let reloaded = try JSONDecoder().decode(FeatureSettings.self, from: JSONEncoder().encode(migratedThenCleared))
        #expect(reloaded.voiceTranslationHotkey == nil)

        // Migration skips Option+T when it conflicts with an existing voice shortcut.
        let conflictingPayload: [String: Any] = [
            "voiceHotkeyDefaultsVersion": 1,
            "voiceCombinedHotkey": [
                "keyCode": VoiceInputHotkeyPreset.optionT.keyCode,
                "carbonModifiers": VoiceInputHotkeyPreset.optionT.carbonModifiers,
                "keyDisplayName": VoiceInputHotkeyPreset.optionT.keyDisplayName,
            ],
        ]
        let conflicting = try JSONDecoder().decode(
            FeatureSettings.self,
            from: JSONSerialization.data(withJSONObject: conflictingPayload)
        )
        #expect(conflicting.voiceTranslationHotkey == nil)
    }

    @Test
    func translationAndAppStyleSettingsRoundTrip() throws {
        let hotkey = VoiceInputHotkeyPreset(keyCode: 17, carbonModifiers: 0x1000 | 0x0800, keyDisplayName: "T")
        let rule = VoiceAppStyleRule(
            bundleIdentifier: "com.apple.mail",
            appName: "Mail",
            preset: .formalEmail,
            customInstruction: "  Keep sentences crisp.  ",
            isEnabled: true
        )
        var settings = FeatureSettings.default
        settings.voiceTranslationEnabled = true
        settings.voiceTranslationTargetLanguage = .japanese
        settings.voiceTranslationHotkey = hotkey
        settings.voiceAppStyleEnabled = true
        settings.voiceAppStyleRules = [rule]

        let restored = try JSONDecoder().decode(FeatureSettings.self, from: JSONEncoder().encode(settings))
        #expect(restored.voiceTranslationEnabled)
        #expect(restored.voiceTranslationTargetLanguage == .japanese)
        #expect(restored.voiceTranslationHotkey == hotkey)
        #expect(restored.voiceAppStyleEnabled)
        #expect(restored.voiceAppStyleRules == [rule])
    }

    @Test
    func customInstructionIsTrimmedAndCappedAt300CharactersOnInitAndDecode() throws {
        let oversized = "  " + String(repeating: "a", count: 450) + "  "
        let constructed = VoiceAppStyleRule(
            bundleIdentifier: " com.example.Editor ",
            appName: " Editor ",
            preset: .custom,
            customInstruction: oversized
        )
        #expect(constructed.bundleIdentifier == "com.example.Editor")
        #expect(constructed.appName == "Editor")
        #expect(constructed.customInstruction?.count == VoiceAppStyleRule.maxCustomInstructionLength)

        let rawJSON = """
        {
          "bundleIdentifier": " com.example.Chat ",
          "appName": " Chat ",
          "preset": "custom",
          "customInstruction": "\(String(repeating: "x", count: 500))"
        }
        """
        let decoded = try JSONDecoder().decode(VoiceAppStyleRule.self, from: Data(rawJSON.utf8))
        #expect(decoded.bundleIdentifier == "com.example.Chat")
        #expect(decoded.appName == "Chat")
        #expect(decoded.customInstruction?.count == 300)
        #expect(decoded.isEnabled)

        let blank = VoiceAppStyleRule(
            bundleIdentifier: "com.example.Blank",
            appName: "Blank",
            preset: .custom,
            customInstruction: "  \n\t  "
        )
        #expect(blank.customInstruction == nil)
    }

    @Test
    func appStyleRuleMatchingIsCaseInsensitiveSkipsDisabledAndDefaultsToNil() {
        let disabledRule = VoiceAppStyleRule(
            bundleIdentifier: "com.apple.mail",
            appName: "Mail",
            preset: .formalEmail,
            isEnabled: false
        )
        let activeRule = VoiceAppStyleRule(
            bundleIdentifier: "com.apple.Terminal",
            appName: "Terminal",
            preset: .technicalCode,
            isEnabled: true
        )
        var settings = FeatureSettings.default
        settings.voiceAppStyleRules = [disabledRule, activeRule]

        #expect(settings.matchingVoiceAppStyleRule(forBundleIdentifier: "com.apple.terminal") == nil)

        settings.voiceAppStyleEnabled = true
        #expect(settings.matchingVoiceAppStyleRule(forBundleIdentifier: "COM.APPLE.TERMINAL") == activeRule)
        #expect(settings.matchingVoiceAppStyleRule(forBundleIdentifier: "com.apple.mail") == nil)
        #expect(settings.matchingVoiceAppStyleRule(forBundleIdentifier: "com.unknown.app") == nil)
        #expect(settings.matchingVoiceAppStyleRule(forBundleIdentifier: "   ") == nil)
        #expect(settings.matchingVoiceAppStyleRule(forBundleIdentifier: nil) == nil)
    }

    @Test
    func translationHotkeyParticipatesInBindingsAndConflictChecks() {
        let translationHotkey = VoiceInputHotkeyPreset(keyCode: 17, carbonModifiers: 0x1000 | 0x0200, keyDisplayName: "T")
        var settings = FeatureSettings.default
        settings.voiceTranslationEnabled = false
        settings.voiceTranslationHotkey = translationHotkey
        #expect(settings.activeVoiceInputBindings.count == 1)
        #expect(settings.recordingShortcutConflict(for: translationHotkey) == nil)

        settings.voiceTranslationEnabled = true
        #expect(settings.activeVoiceInputBindings.count == 2)
        let translationBinding = settings.activeVoiceInputBindings.last
        #expect(translationBinding?.label == "语音直译快捷键")
        #expect(translationBinding?.translates == true)
        #expect(translationBinding?.hotkey == translationHotkey)
        #expect(settings.recordingShortcutConflict(for: translationHotkey) == "语音直译快捷键")

        // Duplicate hotkey against the primary voice shortcut is not registered twice.
        settings.voiceTranslationHotkey = settings.voiceInputHotkeyPreset
        #expect(settings.activeVoiceInputBindings.count == 1)

        // Right-Option + key (and compound chord) translation shortcuts carry voiceOptionKeys.
        let rightOptionT = VoiceInputHotkeyPreset(
            keyCode: 17,
            carbonModifiers: 0,
            keyDisplayName: "T",
            modifierSides: [.rightOption]
        )
        let rightOptionLT = VoiceInputHotkeyPreset(
            keyCode: 37,
            carbonModifiers: 0,
            keyDisplayName: "L + T",
            modifierSides: [.rightOption],
            additionalKeyCode: 17
        )
        #expect(rightOptionT.voiceOptionKeys == [17])
        #expect(rightOptionLT.voiceOptionKeys == [37, 17])
        settings.voiceTranslationHotkey = rightOptionLT
        let compoundBinding = settings.activeVoiceInputBindings.last
        #expect(compoundBinding?.translates == true)
        #expect(compoundBinding?.hotkey.voiceOptionKeys == [37, 17])
    }

    @Test
    func lipReadingAndTranslationBindingsStayWithinHotkeyManagerCapacity() {
        var settings = FeatureSettings.default
        settings.voiceInputEnabled = true
        settings.voiceLipReadingEnabled = true
        settings.voiceLipReadingDefaultMode = .audioAndLip
        settings.voiceInputHotkeyPreset = .init(keyCode: 49, carbonModifiers: 0x0800, keyDisplayName: "Space")
        settings.voiceCombinedHotkey = .init(keyCode: 1, carbonModifiers: 0x1000, keyDisplayName: "S")
        settings.voiceAudioOnlyHotkey = .init(keyCode: 2, carbonModifiers: 0x1000, keyDisplayName: "D")
        settings.voiceLipOnlyHotkey = .init(keyCode: 3, carbonModifiers: 0x1000, keyDisplayName: "F")
        settings.voiceTranslationEnabled = true
        settings.voiceTranslationHotkey = .optionT

        let bindings = settings.activeVoiceInputBindings
        #expect(bindings.count == VoiceInputRecognitionMode.allCases.count + 1)
        #expect(bindings.contains { $0.translates && $0.hotkey == .optionT })
    }

    @Test
    func screenshotHotkeyMigrationReservesEnabledTranslationHotkey() throws {
        // Control+B is the default editor long-capture shortcut.
        let occupied = ScreenshotHotkeyDefaults.editorLongCapture
        let payload: [String: Any] = [
            "voiceInputEnabled": true,
            "voiceTranslationEnabled": true,
            "voiceTranslationHotkey": [
                "keyCode": occupied.keyCode,
                "carbonModifiers": occupied.carbonModifiers,
                "keyDisplayName": occupied.keyDisplayName,
            ],
        ]
        let data = try JSONSerialization.data(withJSONObject: payload)
        let settings = try JSONDecoder().decode(FeatureSettings.self, from: data)
        #expect(!settings.screenshotEditorLongHotkey.conflicts(with: occupied))
    }
}
