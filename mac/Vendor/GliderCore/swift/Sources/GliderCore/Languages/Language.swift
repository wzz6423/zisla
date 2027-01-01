import Foundation

// ---------------------------------------------------------------------------
// Languages
//
// What depends on the language of a request or of an app's interface is data
// here; the rules that use it (Safety.swift) name no word of any language.
//
// To add one: copy Korean.swift, translate it, and put it in `Language.all`.
// The compiler asks for every list, and LanguageTests for every act.
//
// All languages apply at once. Requests and apps mix them: "삭제해줘" may be
// said to an app in English, and a Korean app has an "OK" button.
// ---------------------------------------------------------------------------

public struct Language: Sendable {
    /// "en", "ko": the ISO 639-1 code.
    let code: String
    /// The same word looks different in a request and on a button, as endings
    /// are attached to it ("삭제해줘", "삭제").
    let attachesEndings: Bool
    /// One word that answers a yes/no question.
    public let answers: AnswerWords
    /// Opening and quitting apps (AppRequests.swift).
    let apps: AppRequestWords
    /// Asking for a click (Clicks.swift).
    let clicks: ClickWords
    /// Asking where a control is, without pressing it.
    var pointing: PointWords?
    /// How a name written in this language's letters sounds (Sounds.swift);
    /// nil for Latin letters, which app names have anyway.
    var sounds: (@Sendable (_ name: String) -> String?)?
    /// How a Latin letter or a digit is read out, for "티쓰리": T3.
    var spelledOut: [Character: [String]] = [:]
    let safety: SafetyWords
    /// Commands with the verb first, in the English the rules read
    /// (Commands.swift); empty for English itself.
    var commands = CommandWords()

    public static let all: [Language] = [.english, .korean, .chinese, .spanish, .polish, .french]
    /// The codes of all but English, which the names in an app itself are in.
    static let translated = all.map(\.code).filter { $0 != "en" }
}

public struct AnswerWords: Sendable {
    public var yes: Set<String>
    public var no: Set<String>
    /// All that is said to make Glider stop, without spaces: "잠깐만". English
    /// allows words around it, so its phrases are in RequestGate and Grammar.
    public var stop: Set<String> = []
}

/// What cannot be taken back. Words of one act mean the same, in any language.
enum RiskyAct: CaseIterable, Sendable {
    case delete, uninstall, reset
    case send, publish, pay, agree
    case quit, signOut
}

/// What stays changed after a click on a button nobody asked for.
enum LastingChange: CaseIterable, Sendable {
    case defaultApp, permission, install
}

/// The button that makes an app the default: Use "Safari", "Safari" 사용.
struct UseApp: Sendable {
    /// The word before, or after, the app's name.
    var before: Set<String> = []
    var after: Set<String> = []
    /// In a request: it asks for that.
    var asked: WordList

    /// What the label names between them.
    func appName(in label: [String]) -> String? {
        guard label.count > 1 else { return nil }
        if before.contains(label[0]) { return label.dropFirst().joined(separator: " ") }
        if after.contains(label[label.count - 1]) { return label.dropLast().joined(separator: " ") }
        return nil
    }
}

struct SafetyWords: Sendable {
    /// On a control or in a request: the action waits for a click on Confirm.
    var acts: [RiskyAct: WordList]
    /// The same, but on a control alone: "merge" can be a word of any request.
    /// On a link only `exact` and `words` count: "Deploy to Kubernetes" is an
    /// article there.
    var controls = WordList()
    /// The Trash itself.
    var trash: WordList
    /// On a button: it makes this change.
    var changes: [LastingChange: WordList]
    /// In a request: it asks for this change.
    var asksForChange: [LastingChange: WordList]
    /// On a button: it refuses a change ("Don't Allow", "Not Now").
    var refuses: WordList
    var useApp: UseApp
    /// In a dialog's message: agreeing to it matters. The message is prose, so
    /// the words come in the forms prose has. Milder ones ("order", "format")
    /// are names of settings in a print or export sheet.
    var dialogRisks: WordList
    /// On a dialog's button: it leaves things as they are.
    var backsOut: WordList
    /// On a dialog's button: a refusal that loses something ("Don't Save").
    var losesWork: WordList
    /// On a text field: only the person types into it.
    var secretFields: WordList
    /// In an app's name: Return may send what was typed.
    var chatOrMailApps: WordList
    /// In an app's name: Return runs what was typed.
    var terminalApps: WordList
}

extension Language {
    /// True when the text is a call to stop and nothing else, in a language
    /// other than English. The recognizer puts spaces where it likes.
    public static func isStop(_ text: String) -> Bool {
        let said = AppIndex.joined(text)
        return all.contains { $0.answers.stop.contains(said) }
    }

    /// True when the words of any language are in the text.
    static func any(_ list: KeyPath<SafetyWords, WordList>, in text: String) -> Bool {
        let text = NormalizedText(text)
        return all.contains { $0.safety[keyPath: list].matches(text) }
    }

    static func namesRiskyAct(_ text: String) -> Bool {
        let text = NormalizedText(text)
        return all.contains { $0.safety.acts.values.contains { $0.matches(text) } }
    }

    /// True when the request and the label name the same act in words that do
    /// not look the same: another language, or one that attaches endings.
    /// Where they would, a shared word is asked for.
    static func nameSameAct(request: String, label: String) -> Bool {
        let request = NormalizedText(request), label = NormalizedText(label)
        return RiskyAct.allCases.contains { act in
            let asked = all.filter { $0.safety.acts[act]?.matches(request) == true }
            let shown = all.filter { $0.safety.acts[act]?.matches(label) == true }
            return asked.contains { one in shown.contains { $0.code != one.code || one.attachesEndings } }
        }
    }

    static func makesUnaskedChange(label: String, request: String) -> Bool {
        let label = NormalizedText(label), request = NormalizedText(request)
        return LastingChange.allCases.contains { change in
            all.contains { $0.safety.changes[change]?.matches(label) == true }
                && !asks(for: change, in: request)
        }
    }

    static func asksToUseApp(_ request: String) -> Bool {
        let request = NormalizedText(request)
        return asks(for: .defaultApp, in: request) || all.contains { $0.safety.useApp.asked.matches(request) }
    }

    static func asks(for change: LastingChange, in request: NormalizedText) -> Bool {
        all.contains { $0.safety.asksForChange[change]?.matches(request) == true }
    }
}
