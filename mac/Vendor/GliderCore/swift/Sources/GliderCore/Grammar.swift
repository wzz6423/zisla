import Foundation

// ---------------------------------------------------------------------------
// Grammar: the instant-layer request parser
//
// Recognizes the fixed action phrases before any model call: scroll, zoom,
// tabs, back/forward, reload, find, undo/redo, press, type, open, and the
// session-control words. Compound requests ("scroll down and reload") split
// into complete commands; open-lists ("open calculator and add 2 and 2")
// resolve app names left to right and keep the remainder.
// ---------------------------------------------------------------------------

/// A recognized instant command.
public enum Command: Sendable, Equatable {
    case scroll(Direction, amount: Int)
    case zoomIn
    case zoomOut
    case actualSize
    case nextTab
    case prevTab
    case newTab
    case closeTab
    case back
    case forward
    case reload
    case find(text: String)
    case undo
    case redo
    case copy
    case paste
    case cut
    case selectAll
    case save
    case print
    case press(KeyCombo)
    case type(text: String)
    /// Quit, exit, or close with an optional app name ("quit calculator").
    case quitApp(name: String)
    /// Close the front window, optionally only when its app matches the name.
    case closeWindow(name: String?)
    /// Open another window of the front app ("open a new window").
    case newWindow
    /// App names to resolve, left to right ("open calculator and mail").
    case open(names: [String])
    /// A validated http(s) URL, optionally in a named browser.
    case openURL(url: String, browser: String?)
    /// Point at a control without clicking it.
    case point(target: String)
    /// Underline a passage of page text without clicking.
    case highlight(text: String)
    /// Repeat the last scroll ("more", "again").
    case repeatLast
    /// A session-control word: stop, cancel, wait.
    case sessionControl(verb: String)
}

/// What `parseRequest` recognized for the whole request.
public enum InstantParse: Sendable, Equatable {
    /// One command.
    case single(Command)
    /// Several complete commands ("scroll down and reload").
    case compound([Command])
    /// An open-list with possible remainder; the cascade resolves names.
    case openList(names: [String])
}

/// The keymap command name and decline verb for a grammar command.
public func keymapCommand(_ command: Command) -> (name: String, verb: String)? {
    switch command {
    case .zoomIn: return ("zoom_in", "zoom in")
    case .zoomOut: return ("zoom_out", "zoom out")
    case .actualSize: return ("actual_size", "show actual size")
    case .nextTab: return ("next_tab", "switch to the next tab")
    case .prevTab: return ("prev_tab", "switch to the previous tab")
    case .newTab: return ("new_tab", "open a new tab")
    case .closeTab: return ("close_tab", "close the tab")
    case .back: return ("back", "go back")
    case .forward: return ("forward", "go forward")
    case .reload: return ("reload", "reload")
    case .find: return ("find", "find")
    case .undo: return ("undo", "undo")
    case .redo: return ("redo", "redo")
    case .copy: return ("copy", "copy")
    case .paste: return ("paste", "paste")
    case .cut: return ("cut", "cut")
    case .selectAll: return ("select_all", "select all")
    case .save: return ("save", "save")
    case .print: return ("print", "print")
    default: return nil
    }
}

/// Parse a request into instant commands. `nil` when nothing matches.
public func parseRequest(_ text: String) -> InstantParse? {
    let trimmed = withoutPoliteOpening(text)
    guard !trimmed.isEmpty else { return nil }
    let lowered = normalizeGrammarText(trimmed)
    if let target = Language.pointTarget(lowered) { return .single(.point(target: target)) }
    if let url = parseOpenURL(trimmed) {
        return .single(.openURL(url: url.url, browser: url.browser))
    }
    if let command = parseSingle(lowered, original: trimmed) {
        // An open request keeps its name list: the cascade resolves the names
        // left to right and the first unresolved name becomes the remainder.
        if case .open(let names) = command { return .openList(names: names) }
        return .single(command)
    }
    if let keys = parseKeyList(lowered) { return .compound(keys) }
    // Compound: every part must parse as a complete command.
    // Separators: " then ", " and ", and ". " (sentence boundary).
    // ". " is safe because URLs don't contain spaces — "amazon.com" has a
    // period but no space after it, so it won't be split.
    for separator in [
        " then ", " and ", ". ",
        "，然後", "，然后", "，並且", "，并且", "，並", "，并", "，再",
        "然后", "然後", "接着", "接著", "并且", "並且", "并", "並", "，",
    ] {
        guard lowered.contains(separator) else { continue }
        let parts = splitCompound(trimmed, lowered: lowered, separator: separator)
        guard parts.count >= 2 else { continue }
        var commands: [Command] = []
        var ok = true
        for (partLowered, partOriginal) in parts {
            // Each part can be a URL open request ("open amazon.com").
            if let url = parseOpenURL(partOriginal) {
                commands.append(.openURL(url: url.url, browser: url.browser))
                continue
            }
            // A language whose commands attach may have kept the compound as
            // it was said; translate this part on its own.
            let englishPart = Language.inEnglish(partOriginal)
            if englishPart != partOriginal, let url = parseOpenURL(englishPart) {
                commands.append(.openURL(url: url.url, browser: url.browser))
                continue
            }
            let partToParse = englishPart
            let partToParseLowered = englishPart == partOriginal
                ? partLowered
                : normalizeGrammarText(withoutPoliteEnding(englishPart))
            if let command = parseSingle(partToParseLowered, original: partToParse) {
                commands.append(command)
            } else if let command = verbLastCommand(partToParse) {
                commands.append(command)
            } else if let keys = parseKeyList(partToParseLowered) {
                commands.append(contentsOf: keys)
            } else {
                ok = false
                break
            }
        }
        if ok { return .compound(commands) }
    }
    return parseVerbLast(trimmed)
}

/// One verb-last request as a single command, for compound parts that use a
/// verb-last language ("打开 ego lite"). Nil when there is none or it already
/// parses as a compound of its own.
private func verbLastCommand(_ text: String) -> Command? {
    guard let parsed = parseVerbLast(text) else { return nil }
    switch parsed {
    case .single(let command): return command
    case .openList(let names): return .open(names: names)
    case .compound: return nil
    }
}

/// Open and quit requests with the name before the verb, as in Korean.
private func parseVerbLast(_ text: String) -> InstantParse? {
    guard let request = Language.appRequest(in: text) else { return nil }
    switch request.verb {
    case .open: return .openList(names: [request.name])
    case .quit: return .single(.quitApp(name: request.name))
    case .turnOn, .turnOff:
        let name = Language.withoutParticle(request.name) ?? request.name
        let names = [request.name, name, Language.withoutKind(name)].compactMap { $0 }
        if let app = names.lazy.compactMap({ AppIndex.shared.namedOrBegins($0) }).first {
            let name = app.name.lowercased()
            return request.verb == .turnOn ? .openList(names: [name]) : .single(.quitApp(name: name))
        }
        // Opening the wrong app does no harm, quitting it does.
        guard request.verb == .turnOn, names.contains(where: { AppIndex.shared.soundsLike($0) != nil }) else { return nil }
        return .openList(names: [request.name])
    }
}

private func normalizeGrammarText(_ text: String) -> String {
    var result = text.lowercased().trimmingCharacters(in: .whitespaces)
    while result.hasSuffix(".") { result = String(result.dropLast()).trimmingCharacters(in: .whitespaces) }
    return result
}

/// Split on a separator found in `lowered`, keeping parallel character
/// offsets into `original` (the two differ only by trimming/case, and each
/// part is trimmed again before parsing).
private func splitCompound(_ text: String, lowered: String, separator: String) -> [(String, String)] {
    var parts: [(String, String)] = []
    var searchStart = lowered.startIndex
    var textStart = text.startIndex
    while let range = lowered[searchStart...].range(of: separator) {
        let headLen = lowered.distance(from: searchStart, to: range.lowerBound)
        let headOriginal = String(text[textStart..<(text.index(textStart, offsetBy: headLen, limitedBy: text.endIndex) ?? text.endIndex)])
        parts.append((String(lowered[searchStart..<range.lowerBound]), headOriginal))
        let consumed = lowered.distance(from: lowered.startIndex, to: range.upperBound)
        searchStart = range.upperBound
        textStart = text.index(text.startIndex, offsetBy: consumed, limitedBy: text.endIndex) ?? text.endIndex
    }
    parts.append((String(lowered[searchStart...]), String(text[textStart...])))
    return parts
}

/// "Scroll down please" and "Go back!" are "scroll down" and "go back". Text to
/// type or highlight keeps every word, and "press !" keeps its key.
private func parseSingle(_ lowered: String, original: String) -> Command? {
    let takesText = ["type ", "highlight ", "underline "].contains { lowered.hasPrefix($0) }
    if !takesText, let command = parseCommand(withoutPoliteEnding(lowered), original: original) {
        return command
    }
    return parseCommand(lowered, original: original)
}

private let pressPrefixes = ["press ", "hit ", "push "]

/// The key a part of a request asks for: "press Return", "hit the enter key".
/// nil for "press Save", which is about a button.
func keyRequest(_ part: String) -> KeyCombo? {
    let said = withoutPoliteEnding(part).lowercased()
    guard let prefix = pressPrefixes.first(where: { said.hasPrefix($0) }) else { return nil }
    var name = said.dropFirst(prefix.count).trimmingCharacters(in: .whitespaces)
    if name.hasPrefix("the ") { name = String(name.dropFirst(4)) }
    if name.hasSuffix(" key") { name = String(name.dropLast(4)) }
    return KeyCombo(machine: name).flatMap { $0.isPressable ? $0 : nil }
}

/// Several keys in a row: "press 7, 8, 9", "press 7 8 and 9", "press 789".
private func parseKeyList(_ lowered: String) -> [Command]? {
    let said = withoutPoliteEnding(lowered)
    guard let prefix = pressPrefixes.first(where: { said.hasPrefix($0) }) else { return nil }
    let tokens = said.dropFirst(prefix.count).split { $0 == " " || $0 == "," }
        .map(String.init).filter { $0 != "and" && $0 != "then" }
        .flatMap { token in
            token.allSatisfy { $0.isASCII && $0.isNumber } ? token.map { String($0) } : [token]
        }
    let combos = tokens.compactMap { KeyCombo(machine: $0) }.filter(\.isPressable)
    guard combos.count >= 2, combos.count == tokens.count else { return nil }
    return combos.map { .press($0) }
}

/// Every way to say one thing: "the next tab" after "go to", "switch to", ...
private func phrases(_ verbs: [String], _ objects: [String]) -> Set<String> {
    Set(verbs.flatMap { verb in objects.map { verb + $0 } })
}

private let tabMoves = ["", "go to ", "switch to ", "move to ", "show "]
private let nextTabPhrases = phrases(tabMoves, ["next tab", "the next tab"])
private let prevTabPhrases = phrases(tabMoves, ["previous tab", "the previous tab"])
    .union(["prev tab", "last tab", "prior tab"])
private let makers = ["", "open ", "open up ", "make ", "create ", "start "]
private let newTabPhrases = phrases(makers, ["new tab", "a new tab", "another tab"]).union(["open a tab"])
private let newWindowPhrases = phrases(makers, ["new window", "a new window", "another window"])
private let thisOne = ["", "this ", "that ", "the ", "current ", "the current "]
private let closeTabPhrases = phrases(thisOne.map { "close " + $0 }, ["tab"])
    .union(["close this page", "close the page", "delete this page", "delete the page"])
private let closeWindowPhrases = phrases(thisOne.map { "close " + $0 }, ["window"])
private let quitFrontPhrases = phrases(
    ["quit ", "exit ", "close "].flatMap { verb in thisOne.map { verb + $0 } }, ["app", "application"]
).union(["quit", "exit"])

/// The app in "close this [app] window". The caller only acts when this name
/// matches the front app; phrases about other windows stay with the planner.
private func namedWindowApp(_ lowered: String) -> String? {
    guard lowered.hasPrefix("close "), lowered.hasSuffix(" window") else { return nil }
    var name = String(lowered.dropFirst("close ".count).dropLast(" window".count))
        .trimmingCharacters(in: .whitespaces)
    for determiner in ["the current ", "this ", "that ", "the ", "current "] {
        if name.hasPrefix(determiner) {
            name = String(name.dropFirst(determiner.count)).trimmingCharacters(in: .whitespaces)
            break
        }
    }
    return name.isEmpty ? nil : name
}

private func parseCommand(_ lowered: String, original: String) -> Command? {
    // Session control.
    switch lowered {
    case "stop", "stop it", "stop that", "cancel", "cancel that", "cancel it",
         "wait", "never mind", "nevermind", "forget it":
        return .sessionControl(verb: String(lowered.split(separator: " ").first ?? "stop"))
    default:
        if Language.isStop(lowered) { return .sessionControl(verb: "stop") }
    }

    // Repeat the last scroll.
    switch lowered {
    case "more", "again", "keep going", "one more", "even more",
         "a bit more", "a little more", "a little bit more":
        return .repeatLast
    default:
        break
    }

    // Scroll.
    if lowered == "scroll" || lowered.hasPrefix("scroll ") || lowered.hasPrefix("keep scrolling") {
        var rest = lowered
        if rest.hasPrefix("keep scrolling") {
            rest = String(rest.dropFirst("keep scrolling".count)).trimmingCharacters(in: .whitespaces)
        } else if rest.hasPrefix("scroll") {
            rest = String(rest.dropFirst("scroll".count)).trimmingCharacters(in: .whitespaces)
        }
        var direction: Direction? = nil
        var amount = 1
        var remainder = rest
        if remainder.hasPrefix("down") { direction = .down; remainder = String(remainder.dropFirst(4)) }
        else if remainder.hasPrefix("up") { direction = .up; remainder = String(remainder.dropFirst(2)) }
        remainder = remainder.trimmingCharacters(in: .whitespaces)
        if remainder.hasPrefix("by") {
            let count = String(remainder.dropFirst(2)).trimmingCharacters(in: .whitespaces)
            if let parsed = Int(count) { amount = parsed }
            remainder = ""
        } else if ["a bit", "a little", "a little bit", "slightly"].contains(remainder) {
            amount = 1
            remainder = ""
        } else if ["a lot", "way down", "way up", "far"].contains(remainder)
            || remainder.hasPrefix("a lot") {
            amount = 5
            remainder = ""
        } else if remainder == "more" || remainder == "again" {
            remainder = ""
        }
        if remainder.isEmpty {
            return .scroll(direction ?? .down, amount: amount)
        }
    }

    // Zoom.
    switch lowered {
    case "zoom in", "zoom in a bit", "bigger", "make it bigger": return .zoomIn
    case "zoom out", "smaller", "make it smaller": return .zoomOut
    case "actual size", "zoom to actual size", "zoom back to actual size", "real size", "100%": return .actualSize
    default: break
    }

    // Tabs.
    if nextTabPhrases.contains(lowered) { return .nextTab }
    if prevTabPhrases.contains(lowered) { return .prevTab }
    if newTabPhrases.contains(lowered) { return .newTab }
    if closeTabPhrases.contains(lowered) { return .closeTab }

    // Windows / quit / exit / close <app>.
    if newWindowPhrases.contains(lowered) { return .newWindow }
    if closeWindowPhrases.contains(lowered) { return .closeWindow(name: nil) }
    if let name = namedWindowApp(lowered) { return .closeWindow(name: name) }
    if quitFrontPhrases.contains(lowered) { return .quitApp(name: "") }
    for prefix in ["quit ", "exit ", "close "] {
        if lowered.hasPrefix(prefix) {
            let rest = withoutPoliteEnding(String(lowered.dropFirst(prefix.count)))
            guard !rest.isEmpty else { break }
            return .quitApp(name: rest)
        }
    }

    // Back / forward / reload.
    switch lowered {
    case "back", "go back", "go back a page", "back a page", "previous page": return .back
    case "forward", "go forward", "go forward a page", "forward a page", "next page": return .forward
    case "reload", "refresh", "reload this page", "refresh this page", "reload the page",
         "refresh the page", "reload page", "refresh page": return .reload
    default: break
    }

    // Undo / redo / clipboard / save.
    switch lowered {
    case "undo", "undo that", "undo it": return .undo
    case "redo", "redo that", "redo it": return .redo
    case "copy", "copy that", "copy this", "copy the selection": return .copy
    case "paste", "paste that", "paste it", "paste here": return .paste
    case "cut", "cut that", "cut this", "cut the selection": return .cut
    case "select all", "select everything": return .selectAll
    case "save", "save this", "save it", "save the file": return .save
    case "print", "print this", "print it", "print the page": return .print
    default: break
    }

    // Point / highlight, without clicking.
    for prefix in ["circle ", "point at ", "point to ", "show me where ", "where is "] {
        if lowered.hasPrefix(prefix) {
            let rest = String(lowered.dropFirst(prefix.count)).trimmingCharacters(in: .whitespaces)
            if !rest.isEmpty { return .point(target: rest) }
        }
    }
    for prefix in ["highlight ", "underline "] {
        if lowered.hasPrefix(prefix) {
            let rest = String(original.dropFirst(prefix.count)).trimmingCharacters(in: .whitespaces)
            if !rest.isEmpty { return .highlight(text: rest) }
        }
    }
    if lowered.hasPrefix("how do i ") || lowered.hasPrefix("how do you ") {
        return .point(target: lowered)
    }

    // Find.
    if lowered == "find" { return .find(text: "") }
    if lowered.hasPrefix("find ") {
        var rest = String(lowered.dropFirst(5)).trimmingCharacters(in: .whitespaces)
        if rest.hasSuffix(" on this page") {
            rest = String(rest.dropLast(" on this page".count))
        }
        rest = rest.trimmingCharacters(in: .whitespaces)
        if !rest.isEmpty { return .find(text: rest) }
    }

    // Press.
    // Only keys that exist: "press save" is about a button.
    for prefix in pressPrefixes where lowered.hasPrefix(prefix) {
        let key = String(lowered.dropFirst(prefix.count)).trimmingCharacters(in: .whitespaces)
        if let combo = KeyCombo(machine: key), combo.isPressable { return .press(combo) }
    }

    // Type: the text after "type " keeps its original case. A field mention
    // ("type in the address bar") carries no payload: fall through to the
    // router, which focuses the field instead of inventing text.
    for prefix in ["type ", "type in "] {
        if lowered.hasPrefix(prefix) {
            let offset = original.index(original.startIndex, offsetBy: prefix.count)
            let rest = String(original[offset...]).trimmingCharacters(in: .whitespaces)
            if !rest.isEmpty, !isFieldMention(rest) { return .type(text: rest) }
        }
    }

    // Open / launch / switch to / go to / start / show <apps>.
    for prefix in [
        "open up ", "open ", "launch ", "switch to ", "go to ", "start ", "show ",
        "bring up ", "pull up ", "take me to ", "get me to ",
    ] {
        if lowered.hasPrefix(prefix) {
            let rest = withoutPoliteEnding(String(lowered.dropFirst(prefix.count)))
            guard !rest.isEmpty else { break }
            // "show me the X" / "show the X" ask to display something on
            // screen, not to open an app; "show me a map" still opens Maps.
            if prefix == "show ", rest.hasPrefix("me the ") || rest.hasPrefix("the ") { break }
            if rest == "a new tab" || rest == "new tab" { return .newTab }
            let names = openNameTokens(rest)
            if names.count >= 1 { return .open(names: names) }
            break
        }
    }
    return nil
}

/// Split an open-list into name tokens on " and " / "," boundaries:
/// "safari and mail" -> ["safari", "mail"], "calculator, notes" likewise.
/// Public for the router's open route.
public func openNameTokens(_ rest: String) -> [String] {
    var result: [String] = []
    var current = ""
    for token in rest.split(separator: " ") {
        let word = String(token).lowercased()
        if word == "and" || word == "," {
            if !current.isEmpty { result.append(current) }
            current = ""
        } else {
            current = current.isEmpty ? word : current + " " + word
        }
    }
    if !current.isEmpty { result.append(current) }
    return result
}
