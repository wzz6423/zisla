import Foundation
import Testing
@testable import ZislaCore

struct TextSnippetSettingsTests {
    @Test
    func oldPreferencesKeepExistingValuesWithBothSnippetSwitchesOff() throws {
        let data = Data(#"{"clipboardHistoryEnabled":false,"mediaEnabled":false}"#.utf8)
        let settings = try JSONDecoder().decode(FeatureSettings.self, from: data)
        #expect(!settings.clipboardHistoryEnabled)
        #expect(!settings.mediaEnabled)
        #expect(!settings.textSnippets.isEnabled)
        #expect(!settings.textSnippets.automaticallyExpands)
        #expect(settings.textSnippets.snippets.isEmpty)
    }

    @Test
    func malformedSnippetPreferencesLeaveOtherFeaturesIntact() throws {
        let data = Data(#"{"mediaEnabled":false,"textSnippets":{"automaticallyExpands":"true"}}"#.utf8)
        let settings = try JSONDecoder().decode(FeatureSettings.self, from: data)
        #expect(!settings.mediaEnabled)
        #expect(settings.textSnippets == TextSnippetSettings())
    }

    @Test
    func savingEditingSearchingAndRemovingPreservesPlainMultilineText() throws {
        var settings = FeatureSettings.default
        settings.textSnippets.isEnabled = true
        var draft = TextSnippet()
        draft.name = "Résumé prompt "
        draft.shortCode = "Prompt-1"
        draft.text = "  Summarize the resume.\nKeep the headings exactly.\n"
        try settings.textSnippets.save(draft)

        var saved = try #require(settings.textSnippets.matching("resume ;prompt Keep").first)
        #expect(saved.id == draft.id)
        #expect(saved.shortCode == "prompt-1")
        #expect(saved.text == draft.text)
        #expect(settings.textSnippets.matching("missing").isEmpty)

        saved.text += "Keep emoji 🐾."
        try settings.textSnippets.save(saved)
        let data = try JSONEncoder().encode(settings)
        var restored = try JSONDecoder().decode(FeatureSettings.self, from: data)
        #expect(restored.textSnippets.snippets == [saved])
        restored.textSnippets.remove(id: draft.id)
        #expect(restored.textSnippets.snippets.isEmpty)
    }

    @Test
    func duplicateCodesFailWithoutMutatingTheSavedSnippet() throws {
        var settings = TextSnippetSettings()
        var original = TextSnippet()
        original.name = "Email"
        original.shortCode = "Work"
        original.text = "example@example.test"
        try settings.save(original)
        var another = TextSnippet()
        another.name = "Other"
        another.shortCode = " work "
        another.text = "other@example.test"
        #expect(throws: TextSnippetSettings.ValidationError.duplicateCode) { try settings.save(another) }
        #expect(settings.snippets.count == 1)
        #expect(settings.snippets.first?.text == original.text)
    }

    @Test(arguments: ["", "a b", ";name", "你好", String(repeating: "a", count: 33)])
    func invalidCodesAreRejected(shortCode: String) {
        var settings = TextSnippetSettings()
        var snippet = TextSnippet()
        snippet.name = "Example"
        snippet.text = "Example text"
        snippet.shortCode = shortCode
        #expect(throws: TextSnippetSettings.ValidationError.invalidCode) { try settings.save(snippet) }
        #expect(settings.snippets.isEmpty)
    }

    @Test
    func applicationExclusionsIncludeKnownSensitiveAppsAndUserChoices() {
        var settings = TextSnippetSettings()
        settings.excludedBundleIdentifiers.insert("test.example")
        #expect(!settings.permitsApplication(bundleIdentifier: "com.apple.Passwords"))
        #expect(!settings.permitsApplication(bundleIdentifier: "test.EXAMPLE"))
        #expect(!settings.permitsApplication(bundleIdentifier: nil))
        #expect(settings.permitsApplication(bundleIdentifier: "com.apple.TextEdit"))
    }
}
