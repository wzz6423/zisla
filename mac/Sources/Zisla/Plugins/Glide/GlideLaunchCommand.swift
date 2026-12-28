import AppKit
import ZislaKit

/// Only the user's own text may select another app. Screen text and model actions never enter this parser.
enum GlideLaunchCommand: Equatable {
    case application(String)
    case defaultBrowser
    case running(pid_t, String)

    typealias WindowTask = (app: Self, goal: String)

    struct Application {
        let names: Set<String>
        let bundleID: String
        let pid: pid_t?
    }

    @MainActor
    static func applications() -> [Application] {
        let catalog = InstalledApplicationCatalog.shared.currentApplications
        let running = NSWorkspace.shared.runningApplications.filter {
            $0.activationPolicy == .regular && $0.processIdentifier != getpid() && !$0.isTerminated
        }
        let registered = Dictionary(grouping: catalog, by: \.bundleIdentifier)
        var result = running.compactMap { app -> Application? in
            guard let bundle = app.bundleIdentifier else { return nil }
            let aliases = [app.localizedName, app.bundleURL?.deletingPathExtension().lastPathComponent].compactMap { $0 }
            var names = Set(aliases.map(InstalledApplicationCatalog.matchKey(for:)))
            for item in registered[bundle] ?? [] { names.formUnion(item.matchKeys) }
            return Application(names: names, bundleID: bundle, pid: app.processIdentifier)
        }
        let active = Set(result.map(\.bundleID))
        for item in catalog where !active.contains(item.bundleIdentifier) {
            result.append(Application(names: item.matchKeys, bundleID: item.bundleIdentifier, pid: nil))
        }
        return result
    }

    private static func isASCIIAlphaNumeric(_ ch: Character) -> Bool {
        ch.isASCII && (ch.isLetter || ch.isNumber)
    }

    private static func fold(_ ch: Character) -> String {
        String(ch).folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
    }

    private static func matchRange(of name: String, in text: String, atEnd: Bool) -> Range<String.Index>? {
        let nameChars = Array(name)
        guard !nameChars.isEmpty else { return nil }
        if !atEnd {
            var idx = text.startIndex
            var prevNameChar: Character?
            for nameChar in nameChars {
                if let prev = prevNameChar,
                   !prev.isWhitespace,
                   !nameChar.isWhitespace,
                   !(isASCIIAlphaNumeric(prev) && isASCIIAlphaNumeric(nameChar)) {
                    while idx < text.endIndex, text[idx].isWhitespace {
                        idx = text.index(after: idx)
                    }
                }
                guard idx < text.endIndex, fold(text[idx]) == fold(nameChar) else { return nil }
                idx = text.index(after: idx)
                prevNameChar = nameChar
            }
            return text.startIndex..<idx
        }
        var idx = text.endIndex
        var nextNameChar: Character?
        for nameChar in nameChars.reversed() {
            if let next = nextNameChar,
               !next.isWhitespace,
               !nameChar.isWhitespace,
               !(isASCIIAlphaNumeric(nameChar) && isASCIIAlphaNumeric(next)) {
                while idx > text.startIndex {
                    let before = text.index(before: idx)
                    guard text[before].isWhitespace else { break }
                    idx = before
                }
            }
            guard idx > text.startIndex else { return nil }
            let before = text.index(before: idx)
            guard fold(text[before]) == fold(nameChar) else { return nil }
            idx = before
            nextNameChar = nameChar
        }
        return idx..<text.endIndex
    }

    private static func namedApp(
        in text: String, applications: [Application], atEnd: Bool = false
    ) -> (app: Application, range: Range<String.Index>)? {
        var best: (Application, Range<String.Index>)?
        var length = 0
        var ambiguous = false
        for app in applications {
            for name in app.names where name.count >= max(2, length) {
                guard let range = matchRange(of: name, in: text, atEnd: atEnd) else { continue }
                let before = atEnd ? text[..<range.lowerBound].last : name.last
                let after = atEnd ? name.first : text[range.upperBound...].first
                if let before, let after, before.isASCII, after.isASCII,
                   before.isLetter || before.isNumber, after.isLetter || after.isNumber { continue }
                if name.count == length, let previous = best?.0 {
                    if previous.bundleID != app.bundleID || previous.pid != app.pid { ambiguous = true }
                } else {
                    best = (app, range)
                    length = name.count
                    ambiguous = false
                }
            }
        }
        return ambiguous ? nil : best
    }

    // Keep the remainder verbatim, including case, spaces and punctuation in text to enter.
    static func launchParts(in input: String, applications: [Application] = []) -> (app: String, followUp: String)? {
        guard input.rangeOfCharacter(from: .controlCharacters) == nil,
              let lead = input.prefixMatch(of: /^\s*(?:请帮我|帮我|请|(?i:please\s+))?(?:打开|启动|(?i:open\s+|launch\s+))\s*/)
        else { return nil }
        let body = String(input[lead.range.upperBound...])
        let connector = /(?:[，,]\s*)?(?:并且|然后|接着|并|(?i:\s+(?:and then|and|then)\s+))|[，,]/
        if let match = namedApp(in: body, applications: applications) {
            let tail = body[match.range.upperBound...]
            let start = tail.prefixMatch(of: connector)?.range.upperBound ?? tail.startIndex
            let goal = tail[start...].trimmingCharacters(in: .whitespaces)
            guard !goal.isEmpty else { return nil }
            return (String(lead.0) + body[match.range], goal)
        }
        // The application catalog may still be warming up. Split only on explicit UI instructions.
        let boundary = body.dropFirst().firstMatch(of: /(?=(?:搜索|搜一下|输入|点击|找到|查找)\s*\S)/)?.range
        let join = body.firstMatch(of: connector)?.range
        guard let split = [join, boundary].compactMap({ $0 }).min(by: { $0.lowerBound < $1.lowerBound }) else { return nil }
        let app = String(lead.0) + body[..<split.lowerBound]
        let goal = body[split.upperBound...].trimmingCharacters(in: .whitespaces)
        guard !goal.isEmpty, parse(app) != nil else { return nil }
        return (app, goal)
    }

    static func firstApp(in input: String) -> Self? {
        launchParts(in: input).flatMap { parse($0.app) }
    }

    static func task(in input: String, applications: [Application]) -> WindowTask? {
        guard input.rangeOfCharacter(from: .controlCharacters) == nil else { return nil }
        if let parts = launchParts(in: input, applications: applications), let app = parse(parts.app) {
            return (app, parts.followUp)
        }
        if let app = parse(input) { return (app, "") }

        // An implicit reference can only bind an already running process, never start one.
        let body = input.replacing(/^((?:请帮我|帮我|请)?(?:在|用)|(?i:in\s+))\s*/, with: "")
        if let match = namedApp(in: body, applications: applications), let pid = match.app.pid {
            let goal = String(body[match.range.upperBound...]).replacing(/^\s*(?:里|中)?[，,：:]?\s*/, with: "")
            guard !goal.isEmpty else { return nil }
            return (.running(pid, match.app.bundleID), goal)
        }
        let trailingTrim = CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "。.!！?？"))
        let cleaned = input.trimmingCharacters(in: trailingTrim)
        guard cleaned.contains(/然后|并|接着|(?i:\s+(?:then|and)\s+)/),
              !cleaned.contains(/搜索|输入|查找|找到|点击|(?i:\b(?:search|type|find|click)\b)/),
              let match = namedApp(in: cleaned, applications: applications, atEnd: true), let pid = match.app.pid
        else { return nil }
        return (.running(pid, match.app.bundleID), cleaned[..<match.range.lowerBound].trimmingCharacters(in: .whitespaces))
    }

    static func windowTasks(in input: String, applications: [Application] = []) -> [WindowTask] {
        let boundary = /[，,、；;。]?\s*(?:然后|接着|之后|再)\s*(?=打开|启动)|,?\s+(?i:(?:and )?then\s+(?=open |launch ))/
        let parts = input.split(separator: boundary, omittingEmptySubsequences: false)
        guard parts.count > 1, input.rangeOfCharacter(from: .controlCharacters) == nil else { return [] }
        var tasks: [WindowTask] = []
        for part in parts {
            let trimmed = part.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, trimmed.count(where: { "\"“”「」".contains($0) }).isMultiple(of: 2),
                  let task = task(in: trimmed, applications: applications) else { return [] }
            tasks.append(task)
        }
        return tasks
    }

    static func parse(_ input: String) -> Self? {
        guard input.rangeOfCharacter(from: .controlCharacters) == nil else { return nil }
        let punctuation = CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "。.!！?？"))
        let text = InstalledApplicationCatalog.matchKey(for: input).trimmingCharacters(in: punctuation)
        guard text.count <= 80,
              let match = text.wholeMatch(of: /(?:请帮我|帮我|请|please\s+)?(?:打开|启动|open\s+|launch\s+)\s*(.+)/)
        else { return nil }
        let name = match.1.trimmingCharacters(in: .whitespaces)
        if name.wholeMatch(of: /(?:默认)?(?:浏览器|网页)|(?:the\s+)?(?:default\s+)?browser/) != nil { return .defaultBrowser }
        guard !name.isEmpty, !name.contains(/[\/:，,;；"“”「」]|然后|并且|并|接着|\s+(?:and|then)\s+/) else { return nil }
        return .application(name)
    }

    @MainActor
    func perform(onLaunched: (NSRunningApplication) throws -> Void) async throws -> Bool {
        try Task.checkCancellation()
        try GlideInput.checkSecureInput()
        let id: String
        switch self {
        case .application(let name):
            guard let app = await InstalledApplicationCatalog.shared.application(named: name),
                  !GlideInput.requiresReview(bundleIdentifier: app.bundleIdentifier) else { return false }
            id = app.bundleIdentifier
        case .defaultBrowser:
            guard let probe = URL(string: "https://example.com"),
                  let appURL = NSWorkspace.shared.urlForApplication(toOpen: probe),
                  let bundle = Bundle(url: appURL)?.bundleIdentifier else { throw GlideError.launch }
            id = bundle
        case .running(let pid, let bundle):
            guard let app = NSRunningApplication(processIdentifier: pid), !app.isTerminated,
                  app.bundleIdentifier == bundle else { throw GlideError.changed }
            try onLaunched(app)
            return true
        }
        try Task.checkCancellation()
        try GlideInput.checkSecureInput()
        guard let app = await AppModel.launchInstalledApplication(bundleIdentifier: id, activates: false),
              app.bundleIdentifier == id else { throw GlideError.launch }
        try Task.checkCancellation()
        try onLaunched(app)
        for _ in 0..<30 {
            try Task.checkCancellation()
            if app.isTerminated { break }
            if app.isFinishedLaunching { return true }
            try await Task.sleep(for: .milliseconds(50))
        }
        throw GlideError.launch
    }
}
