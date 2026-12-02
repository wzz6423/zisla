import AppKit
import ApplicationServices
import Carbon.HIToolbox
import Testing
import ZislaCore
@testable import ZislaKit

@MainActor
struct TextSnippetInputTests {
    @Test
    func completeCodesExpandOnlyAfterSpaceAndCancellationClearsTheCandidate() {
        let mail = snippet(code: "mail", text: "person@example.test")
        let longer = snippet(code: "mail2", text: "another@example.test")
        let snippets = [mail, longer]
        var trigger = TextSnippetTrigger()

        for byte in "mail ".utf8 { #expect(trigger.consume(byte, snippets: snippets) == nil) }
        for byte in ";MAI".utf8 { #expect(trigger.consume(byte, snippets: snippets) == nil) }
        #expect(trigger.consume(nil, snippets: []) == nil)
        #expect(trigger.prefix == nil)
        for byte in "L ".utf8 { #expect(trigger.consume(byte, snippets: snippets) == nil) }
        for byte in ";MAIL".utf8 { #expect(trigger.consume(byte, snippets: snippets) == nil) }
        #expect(trigger.consume(32, snippets: snippets) == mail)
        #expect(trigger.prefix == nil)
        for byte in ";mail2".utf8 { #expect(trigger.consume(byte, snippets: snippets) == nil) }
        #expect(trigger.consume(32, snippets: snippets) == longer)
    }

    @Test
    func candidateStateContainsOnlyPrefixesOfConfiguredCodes() {
        let code = String(repeating: "a", count: 32)
        let maxLength = snippet(code: code, text: "Maximum")
        var trigger = TextSnippetTrigger()
        for byte in (";" + code).utf8 { #expect(trigger.consume(byte, snippets: [maxLength]) == nil) }
        #expect(trigger.prefix == code)
        #expect(trigger.consume(32, snippets: [maxLength]) == maxLength)
        for byte in (";" + code + "b ").utf8 { #expect(trigger.consume(byte, snippets: [maxLength]) == nil) }
        #expect(trigger.prefix == nil)
    }

    @Test
    func onlySinglePhysicalASCIIKeysQualifyForExpansion() throws {
        let event = try #require(CGEvent(keyboardEventSource: nil, virtualKey: CGKeyCode(kVK_ANSI_Semicolon), keyDown: true))
        func setText(_ value: String) {
            let characters = Array(value.utf16)
            event.keyboardSetUnicodeString(stringLength: characters.count, unicodeString: characters)
        }

        event.flags = []
        event.setIntegerValueField(.eventSourceUnixProcessID, value: 123)
        setText(";")
        #expect(TextSnippetExpansionMonitor.physicalASCIIKey(event) == nil)
        event.setIntegerValueField(.eventSourceUnixProcessID, value: 0)
        #expect(TextSnippetExpansionMonitor.physicalASCIIKey(event) == 59)
        setText(";x")
        #expect(TextSnippetExpansionMonitor.physicalASCIIKey(event) == nil)
        setText("é")
        #expect(TextSnippetExpansionMonitor.physicalASCIIKey(event) == nil)
        setText(" ")
        #expect(TextSnippetExpansionMonitor.physicalASCIIKey(event) == nil)
        event.setIntegerValueField(.keyboardEventKeycode, value: Int64(kVK_Space))
        #expect(TextSnippetExpansionMonitor.physicalASCIIKey(event) == 32)
        event.flags = .maskCommand
        #expect(TextSnippetExpansionMonitor.physicalASCIIKey(event) == nil)
    }

    @Test
    func onlyOptedInAndAuthorizedExpansionCanMonitor() throws {
        var settings = TextSnippetSettings()
        try settings.save(snippet(code: "sig", text: "A"))
        func allowed(paused: Bool = false, input: Bool = true, ax: Bool = true) -> Bool {
            TextSnippetExpansionMonitor.isAuthorized(settings: settings, isPaused: paused, hasInputMonitoring: input, isTrusted: ax)
        }

        #expect(!allowed())
        settings.isEnabled = true
        #expect(!allowed())
        settings.automaticallyExpands = true
        #expect(allowed())
        #expect(!allowed(paused: true))
        #expect(!allowed(input: false))
        #expect(!allowed(ax: false))
        settings.automaticallyExpands = false
        #expect(!allowed())
    }

    @Test
    func secureDisabledUnknownAndReadOnlyInputsAreUnsupported() {
        let role = kAXTextFieldRole as String
        #expect(TextSnippetInputTarget.isSupported(role: role, subrole: nil, isEnabled: true, isReadOnly: false))
        #expect(!TextSnippetInputTarget.isSupported(
            role: role, subrole: kAXSecureTextFieldSubrole as String, isEnabled: true, isReadOnly: false
        ))
        #expect(!TextSnippetInputTarget.isSupported(role: nil, subrole: nil, isEnabled: true, isReadOnly: false))
        #expect(!TextSnippetInputTarget.isSupported(role: role, subrole: nil, isEnabled: false, isReadOnly: false))
        #expect(!TextSnippetInputTarget.isSupported(role: role, subrole: nil, isEnabled: true, isReadOnly: true))
    }

    @Test(arguments: [0, 1])
    func expansionReplacesOnlyVerifiedTokenAndKeepsTheSpace(anchorOffset: Int) {
        let field = Field("🖊️ notes\n;SIG trailing")
        let token = (field.value as NSString).range(of: ";SIG ")
        field.selection = NSRange(location: NSMaxRange(token), length: 0)
        let snippet = snippet(code: "sig", text: "Hello 🐾\nKind regards")
        #expect(field.edit.expand(snippet, startingAt: token.location + anchorOffset))
        #expect(field.value == "🖊️ notes\nHello 🐾\nKind regards trailing")
        #expect(field.reads == [NSRange(location: token.location - 1, length: 1), token, token])
    }

    @Test
    func expansionSkipsEmbeddedCodesAndStaleOrChangedSelections() {
        let example = snippet(code: "sig", text: "Hello")
        let embedded = Field("word;sig ")
        #expect(!embedded.edit.expand(example, startingAt: 4))
        let shifted = Field("word ;sig ")
        #expect(!shifted.edit.expand(example, startingAt: 1))
        let different = Field("word ;sip ")
        #expect(!different.edit.expand(example, startingAt: 5))
        let selected = Field(";sig ")
        selected.selection = NSRange(location: 0, length: 5)
        #expect(!selected.edit.expand(example, startingAt: 0))
        for field in [embedded, shifted, different, selected] {
            #expect(field.writes.isEmpty)
        }
    }

    @Test
    func recheckingTheRangePreventsOverwritingChangedText() {
        let field = Field(";sig ")
        let caret = field.selection
        field.onSelection = { field.value = ";bad " }
        #expect(!field.edit.expand(snippet(code: "sig", text: "Hello"), startingAt: 0))
        #expect(field.value == ";bad ")
        #expect(field.writes.isEmpty)
        #expect(field.selection == caret)
        field.onSelection = nil
    }

    @Test
    func focusChangeOrPermissionRevocationSuppressesPendingEdits() {
        let field = Field(";sig ")
        field.onSelection = { field.isCurrent = false }
        #expect(!field.edit.expand(snippet(code: "sig", text: "Hello"), startingAt: 0))
        #expect(field.value == ";sig ")
        #expect(field.writes.isEmpty)
        field.onSelection = nil

        let manual = Field("Draft")
        let original = manual.selection
        manual.isCurrent = false
        #expect(!manual.edit.insert("Replacement", at: original))
        #expect(manual.value == "Draft")
        #expect(manual.writes.isEmpty)
    }

    @Test
    func permissionChangeAfterFinalReadPreventsReplacement() {
        let field = Field(";sig ")
        field.onRead = {
            if field.reads.count == 2 { field.isCurrent = false }
        }
        #expect(!field.edit.expand(snippet(code: "sig", text: "Hello"), startingAt: 0))
        #expect(field.value == ";sig ")
        #expect(field.writes.isEmpty)
        field.onRead = nil
    }

    @Test
    func failedWriteRestoresOriginalCaretAndNeverRetries() {
        let field = Field(";sig ")
        let caret = field.selection
        field.rejectWrite = true
        #expect(!field.edit.expand(snippet(code: "sig", text: "Hello"), startingAt: 0))
        #expect(field.value == ";sig ")
        #expect(field.selection == caret)
        #expect(field.writes == ["Hello "])
    }

    @Test
    func explicitInsertionPreservesExistingTextAndTheIsolatedClipboard() {
        let pasteboard = NSPasteboard(name: .init("TextSnippetInputTests.\(UUID())"))
        defer { pasteboard.releaseGlobally() }
        pasteboard.clearContents()
        #expect(pasteboard.setString("clipboard test value", forType: .string))
        let changeCount = pasteboard.changeCount

        let field = Field("Before After")
        let original = NSRange(location: 7, length: 0)
        #expect(!field.edit.insert("Wrong caret", at: original))
        field.selection = original
        #expect(field.edit.insert("Line 1\nLine 2 ", at: original))
        #expect(field.value == "Before Line 1\nLine 2 After")
        #expect(field.reads.isEmpty)
        #expect(pasteboard.changeCount == changeCount)
        #expect(pasteboard.string(forType: .string) == "clipboard test value")
    }

    private func snippet(code: String, text: String) -> TextSnippet {
        var result = TextSnippet()
        result.name = code
        result.shortCode = code
        result.text = text
        return result
    }

    @MainActor
    private final class Field {
        var value: String
        var selection: NSRange
        var isCurrent = true
        var rejectWrite = false
        var onSelection: (() -> Void)?
        var onRead: (() -> Void)?
        var reads: [NSRange] = []
        var writes: [String] = []

        init(_ value: String) {
            self.value = value
            selection = NSRange(location: value.utf16.count, length: 0)
        }

        var edit: TextSnippetEdit {
            TextSnippetEdit(
                isCurrent: { self.isCurrent },
                selection: { self.selection },
                read: { range in
                    self.reads.append(range)
                    self.onRead?()
                    return (self.value as NSString).substring(with: range)
                },
                select: { range in
                    self.selection = range
                    self.onSelection?()
                    return true
                },
                replaceSelection: { replacement in
                    self.writes.append(replacement)
                    guard !self.rejectWrite else { return false }
                    self.value = (self.value as NSString).replacingCharacters(in: self.selection, with: replacement)
                    self.selection = NSRange(location: self.selection.location + replacement.utf16.count, length: 0)
                    return true
                }
            )
        }
    }
}
