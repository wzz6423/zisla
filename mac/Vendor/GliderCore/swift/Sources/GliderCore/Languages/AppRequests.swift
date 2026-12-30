import Foundation

// ---------------------------------------------------------------------------
// Requests about an app, in a language whose verb comes last
//
// "슬랙 앱을 열어줘" is a name and, after it, a particle, a verb and a polite
// ending. Languages with the verb first say it the way English does, which
// Grammar.swift reads.
// ---------------------------------------------------------------------------

struct AppRequestWords: Sendable {
    /// The verb as it stands last, before a polite ending. A longer one that
    /// ends the same goes first.
    var open: [String] = []
    var quit: [String] = []
    /// These also switch settings on and off, so they need the whole name of
    /// an app: "블루투스 켜줘" is not about Bluetooth File Exchange.
    var turnOn: [String] = []
    var turnOff: [String] = []
    /// Verb-first open/quit/turnOn words (e.g. "打开", "退出" in Chinese; "włącz" in Polish).
    var openFirst: [String] = []
    var quitFirst: [String] = []
    var turnOnFirst: [String] = []
    /// Polite openings stripped before a verb-first app request.
    var openings: [String] = []
    /// After the verb: "please", "could you".
    var endings: [String] = []
    /// Words between the name and the verb that say nothing about it.
    var fillers: [String] = []
    /// Attached to the name.
    var particles: [String] = []
    /// What an app is, said after its name: "Slack app", "Aside browser".
    var kinds: [String]
    /// What people call an app, to its name. macOS knows the names of the apps
    /// that are translated; these are the others.
    var nicknames: [String: String] = [:]
}

struct AppRequest: Equatable {
    enum Verb { case open, quit, turnOn, turnOff }
    var verb: Verb
    var name: String
}

extension Language {
    /// "슬랙 열어줘": open 슬랙. Whether there is such an app is not known here.
    static func appRequest(in task: String) -> AppRequest? {
        all.lazy.compactMap { $0.appRequest(in: task) }.first
    }

    private func appRequest(in task: String) -> AppRequest? {
        let edges = CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: ".,!?~。！？"))
        var rest = task.precomposedStringWithCanonicalMapping.trimmingCharacters(in: edges)
        var head = rest
        while let opening = apps.openings.filter({
            attachesEndings ? head.lowercased().hasPrefix($0) : head.lowercased().hasPrefix($0 + " ")
        }).max(by: { $0.count < $1.count }) {
            head = String(head.dropFirst(opening.count)).trimmingCharacters(in: edges)
        }
        func matchFirst(_ verb: String, in text: String) -> Bool {
            let lowered = text.lowercased()
            return attachesEndings ? lowered.hasPrefix(verb) : lowered.hasPrefix(verb + " ")
        }
        if let verb = apps.turnOnFirst.first(where: { matchFirst($0, in: head) }) {
            let name = withoutPoliteEnding(String(head.dropFirst(verb.count))).trimmingCharacters(in: edges)
            return name.isEmpty ? nil : AppRequest(verb: .turnOn, name: name.lowercased())
        }
        let firstVerbs: [(AppRequest.Verb, [String])] = [(.open, apps.openFirst), (.quit, apps.quitFirst)]
        for (verb, prefixes) in firstVerbs {
            if let prefix = prefixes.filter({ matchFirst($0, in: head) }).max(by: { $0.count < $1.count }) {
                let name = withoutPoliteEnding(String(head.dropFirst(prefix.count))).trimmingCharacters(in: edges)
                return name.isEmpty ? nil : AppRequest(verb: verb, name: name.lowercased())
            }
        }
        /// Take one of the words off the end.
        func cut(_ words: [String]) -> Bool {
            guard let word = words.filter({ rest.hasSuffix($0) }).max(by: { $0.count < $1.count }) else { return false }
            rest = String(rest.dropLast(word.count)).trimmingCharacters(in: edges)
            return true
        }
        while cut(apps.endings) {}
        let verbs: [(AppRequest.Verb, [String])] = [
            (.open, apps.open), (.quit, apps.quit), (.turnOn, apps.turnOn), (.turnOff, apps.turnOff),
        ]
        guard let verb = verbs.first(where: { cut($0.1) })?.0 else { return nil }
        while cut(apps.fillers.map { " " + $0 }) {}
        guard !rest.isEmpty else { return nil }
        return AppRequest(verb: verb, name: rest.lowercased())
    }

    /// "슬랙을" is 슬랙. A name may end like that itself ("플로"), so the whole
    /// is tried first.
    static func withoutParticle(_ name: String) -> String? {
        cutting(name) { $0.apps.particles }
    }

    /// "aside browser" is aside.
    static func withoutKind(_ name: String) -> String? {
        cutting(name) { $0.apps.kinds }
    }

    private static func cutting(_ name: String, _ words: (Language) -> [String]) -> String? {
        for language in all {
            let ending = words(language).filter { word in
                name.hasSuffix((language.attachesEndings ? "" : " ") + word) && name.count > word.count
            }.max { $0.count < $1.count }
            guard let ending else { continue }
            let rest = String(name.dropLast(ending.count)).trimmingCharacters(in: .whitespaces)
            if !rest.isEmpty { return rest }
        }
        return nil
    }

    /// The nicknames of all languages, both sides as `AppIndex.joined`.
    static let nicknames: [String: String] = all.reduce(into: [:]) { names, language in
        for (nickname, name) in language.apps.nicknames { names[AppIndex.joined(nickname)] = AppIndex.joined(name) }
    }
}
