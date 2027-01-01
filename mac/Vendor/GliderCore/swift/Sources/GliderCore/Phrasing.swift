import Foundation

// ---------------------------------------------------------------------------
// Phrasing: the words people put around a command
//
// "Could you open Safari, please?" is "open Safari". The parser and the open
// route read the request without the words around it; the model still gets the
// request as it was said.
// ---------------------------------------------------------------------------

private let politeOpenings = ([
    "hey glider", "ok glider", "okay glider", "glider", "hey", "hi", "okay", "ok", "so", "um", "uh",
    "please", "just", "can you", "could you", "would you", "will you", "can we", "could we",
    "i want to", "i want you to", "i wanna", "i need to", "i need you to", "i would like to",
    "i would like you to", "i'd like to", "i'd like you to", "i\u{2019}d like to", "i\u{2019}d like you to",
    "let's", "let\u{2019}s", "lets", "go ahead and",
] + Language.politeOpenings).sorted { $0.count > $1.count }

private let politeEndings = ["please", "for me", "thanks", "thank you", "right now"] + Language.politeEndings

/// The request as the rules read it: without the polite words before it, and
/// with a command of another language in English ("abre Safari" is "open
/// Safari", Languages/Commands.swift). The rest keeps its words and case, so
/// text to type is not touched.
public func withoutPoliteOpening(_ text: String) -> String {
    Language.inEnglish(withoutOpening(text))
}

private let openingSeparators: Set<Character> = [" ", ",", "，"]

private func withoutOpening(_ text: String) -> String {
    // "¿Puedes abrir Safari?"
    var rest = text.trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "¿¡")))
    while true {
        let lowered = rest.lowercased()
        guard lowered.count == rest.count,
            let opening = politeOpenings.first(where: { opening in
                guard lowered.hasPrefix(opening) else { return false }
                guard let next = lowered.dropFirst(opening.count).first else { return false }
                return openingSeparators.contains(next)
            })
        else { return rest }
        let after = rest.dropFirst(opening.count).drop(while: openingSeparators.contains)
        // "Hey" alone is not a request with something taken off.
        guard !after.isEmpty else { return rest }
        rest = String(after)
    }
}

/// A spoken name without the polite words and punctuation after it.
func withoutPoliteEnding(_ text: String) -> String {
    let edges = CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: ".,!?"))
    var rest = text.trimmingCharacters(in: edges)
    while let ending = politeEndings.first(where: { rest.lowercased().hasSuffix(" " + $0) }) {
        rest = String(rest.dropLast(ending.count)).trimmingCharacters(in: edges)
    }
    return rest
}

/// The one app a request to open something names, wherever the name stands
/// ("I'd rather have Safari open"). `nil` when it names none or several, says
/// not to, or is about closing.
func appToOpen(in task: String, index: AppIndex = .shared) -> AppRef? {
    let tokens = words(task)
    let said = Set(tokens)
    guard !said.isDisjoint(with: ["open", "launch", "start", "switch", "bring", "pull", "show", "go", "take", "get"]),
        said.isDisjoint(with: ["not", "don", "dont", "never", "without", "close", "quit", "exit"])
    else { return nil }
    var found: [AppRef] = []
    var start = 0
    while start < tokens.count {
        var length = min(4, tokens.count - start)
        while length > 0 {
            if let app = index.named(tokens[start..<(start + length)].joined(separator: " ")) {
                if !found.contains(app) { found.append(app) }
                break
            }
            length -= 1
        }
        start += max(length, 1)
    }
    return found.count == 1 ? found[0] : nil
}

/// True when the request itself says to close or quit this app ("close
/// Safari", "open Mail and quit Safari"). Then ⌘Q is what was asked for, and
/// the app asks about unsaved work itself. A bare "quit", a name that fits no
/// app ("close this popup") or another app in front is not that.
public func requestsQuit(of appName: String?, task: String) -> Bool {
    guard let appName, !appName.isEmpty, let parse = parseRequest(task) else { return false }
    var names: [String] = []
    func collect(_ command: Command) {
        switch command {
        case .quitApp(let name): names.append(name)
        case .open(let opened): opened.forEach(collectToken)
        default: break
        }
    }
    func collectToken(_ token: String) {
        for prefix in QUIT_VERB_PREFIXES where token.lowercased().hasPrefix(prefix) {
            names.append(String(token.dropFirst(prefix.count)))
        }
    }
    switch parse {
    case .single(let command): collect(command)
    case .compound(let commands): commands.forEach(collect)
    case .openList(let tokens): tokens.forEach(collectToken)
    }
    let app = AppIndex.shared.named(appName)
    return names.contains { name in
        if name.lowercased() == appName.lowercased() { return true }
        guard let app else { return false }
        return AppIndex.shared.resolveSaid(name).singleApp == app
    }
}
