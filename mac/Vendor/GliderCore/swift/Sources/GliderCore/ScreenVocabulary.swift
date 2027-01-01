import Foundation

// ---------------------------------------------------------------------------
// ScreenVocabulary: extract visible proper nouns and control names from the
// foreground accessibility tree to feed speech recognizer contextual hints.
// ---------------------------------------------------------------------------

public enum ScreenVocabulary {
    /// Common English command verbs, pronouns, prepositions, and generic UI
    /// words that add noise to speech recognizer contextual hints.
    private static let excludedSingleWords: Set<String> = [
        "open", "launch", "start", "switch", "go", "show", "bring", "pull",
        "click", "press", "hit", "push", "tap", "select", "choose", "pick",
        "close", "quit", "exit", "stop", "cancel", "wait", "pause", "resume",
        "scroll", "zoom", "back", "forward", "reload", "refresh", "find", "search",
        "type", "write", "enter", "undo", "redo", "copy", "paste", "cut", "save",
        "print", "delete", "remove", "send", "submit", "confirm", "pay", "buy",
        "check", "read", "tell", "ask", "highlight", "underline", "point", "circle",
        "the", "this", "that", "these", "those", "my", "your", "our", "his", "her",
        "can", "could", "would", "will", "should", "may", "might", "please", "just",
        "hey", "hi", "ok", "okay", "yes", "no", "not", "dont", "never", "now", "here",
        "there", "where", "what", "which", "who", "how", "why", "when",
        "and", "or", "but", "for", "from", "with", "into", "onto", "about", "after",
        "before", "over", "under", "between", "through", "up", "down", "left", "right",
        "tab", "tabs", "window", "windows", "page", "pages", "screen", "menu", "button",
        "bar", "field", "box", "list", "link", "app", "application", "browser", "file",
        "folder", "email", "mail", "message", "messages", "chat", "text", "line",
        "more", "again", "next", "previous", "last", "first", "all", "new", "one", "two",
        "have", "has", "had", "make", "get", "take", "give", "use", "see", "look",
        "like", "want", "need", "know", "think", "say", "said", "done", "finish",
    ]

    /// Extract clean, deduplicated terms from the live AX elements, front app
    /// name, window title, and optional installed app names.
    public static func extract(
        elements: [Element],
        appName: String? = nil,
        windowTitle: String? = nil,
        installedApps: [String] = [],
        maxTerms: Int = 60
    ) -> [String] {
        var seen = Set<String>()
        var result: [String] = []
        let trimChars = CharacterSet.whitespacesAndNewlines
            .union(CharacterSet(charactersIn: ".,:;!?…()[]\"'"))

        func add(_ raw: String) {
            guard result.count < maxTerms else { return }
            let cleaned = raw.trimmingCharacters(in: trimChars)
            guard cleaned.count >= 2, cleaned.count <= 40 else { return }
            let wordCount = cleaned.split(whereSeparator: \.isWhitespace).count
            guard wordCount <= 4 else { return }
            guard cleaned.contains(where: \.isLetter) else { return }
            let key = cleaned.lowercased()
            guard !excludedSingleWords.contains(key), !seen.contains(key) else { return }
            seen.insert(key)
            result.append(cleaned)
        }

        func addWithSubphrases(_ label: String) {
            add(label)
            // Extract parenthetical names: "Switch workspaces… (Proteinbase)" -> "Proteinbase".
            if let open = label.firstIndex(of: "("), let close = label[open...].firstIndex(of: ")") {
                let inside = String(label[label.index(after: open)..<close])
                add(inside)
            }
            // Extract suffix after common AX prefixes: "Conversation details for Ada Lovelace" -> "Ada Lovelace".
            for marker in [" for ", " with ", " in ", " - ", " — ", " · ", ": "] {
                if let range = label.range(of: marker, options: .caseInsensitive) {
                    let tail = String(label[range.upperBound...])
                    add(tail)
                }
            }
        }

        if let appName { add(appName) }
        if let windowTitle { addWithSubphrases(windowTitle) }
        for element in elements {
            if result.count >= maxTerms { break }
            addWithSubphrases(element.label)
        }
        for app in installedApps {
            if result.count >= maxTerms { break }
            add(app)
        }
        return result
    }
}
