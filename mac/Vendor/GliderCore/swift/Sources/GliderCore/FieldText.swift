import Foundation

// ---------------------------------------------------------------------------
// Which text goes into which field
//
// "Type 12 Oak Road in the street field and Berlin in the city field" says
// it outright, and so do a mail's recipient and subject. Read from the
// request by rule: the text is always the request's own words.
// ---------------------------------------------------------------------------

struct FieldText: Equatable {
    var text: String
    /// What the request calls the field.
    var field: String
}

/// Words for a field as such; they do not say which one.
private let genericFieldWords: Set<String> = [
    "field", "box", "bar", "text", "the", "a", "an", "my", "in", "input", "smart",
]
private let recipientWords: Set<String> = ["to", "recipient", "recipients"]

private func compileRegex(_ pattern: String) -> NSRegularExpression {
    try! NSRegularExpression(pattern: pattern, options: [.caseInsensitive])
}

private func groups(_ regex: NSRegularExpression, _ text: String) -> [String]? {
    guard let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text))
    else { return nil }
    return (1..<match.numberOfRanges).map { index in
        Range(match.range(at: index), in: text).map { String(text[$0]) } ?? ""
    }
}

private func unquoted(_ text: String) -> String {
    text.trimmingCharacters(in: CharacterSet(charactersIn: "\"\u{201C}\u{201D}' "))
}

private let entryVerbs = "(?:type|write|enter|put|input|fill in|fill out|set|add)"
private let mailFieldEnd = "(?= with | about | saying | that | called |$)"

private let fillSetRegex = compileRegex("^(?:fill in|fill out|fill|set) (?:the |my )?(.+?) (?:field|box) (?:with|to) (.+)$")
private let cursorFocusRegex = compileRegex("\\b(cursor|caret|focus)\\b")
private let entryIntoRegex = compileRegex("^(?:\(entryVerbs) )?(.+?) (?:into|in|to|on) (?:the |my )?((?:\\S+ ){1,3}?)(?:field|box)$")
private let mailToRegex = compileRegex("\\b(?:email|mail|message) to (.+?)\(mailFieldEnd)")
private let forwardToRegex = compileRegex("^forward .+ to (.+?)\(mailFieldEnd)")
private let mailSubjectRegex = compileRegex("\\bwith (?:the |a )?subject (?:line )?(.+?)(?= saying | that says |$)")
private let entryVerbPrefixRegex = compileRegex("^(\(entryVerbs)) .")

/// "[enter] Berlin in the city field", "fill in the city field with Berlin".
/// The whole part is about one field, and it says "field" or "box".
func namedFieldText(_ part: String) -> FieldText? {
    let part = part.trimmingCharacters(in: CharacterSet(charactersIn: " .,!?"))
    if let found = groups(fillSetRegex, part) {
        return FieldText(text: unquoted(found[1]), field: found[0])
    }
    // "Put the cursor in the address bar" moves the cursor and types nothing.
    guard groups(cursorFocusRegex, part) == nil else { return nil }
    if let found = groups(entryIntoRegex, part) {
        return FieldText(text: unquoted(found[0]), field: found[1].trimmingCharacters(in: .whitespaces))
    }
    return nil
}

/// Who a mail goes to and what its subject is, from the part that asks for it.
func mailFieldTexts(_ part: String) -> [FieldText] {
    let part = part.trimmingCharacters(in: CharacterSet(charactersIn: " .,!?"))
    var found: [FieldText] = []
    if let to = groups(mailToRegex, part) ?? groups(forwardToRegex, part) {
        found.append(FieldText(text: unquoted(to[0]), field: "to"))
    }
    if let subject = groups(mailSubjectRegex, part) {
        found.append(FieldText(text: unquoted(subject[0]), field: "subject"))
    }
    return found
}

/// The parts of a request, kept whole where the text to type has a connector
/// of its own ("type salt and pepper in the title field").
func fieldAwareParts(_ goal: String, payload: String?) -> [String] {
    var parts = goalParts(goal, payload: payload ?? quotedString(goal))
    var index = 0
    while index + 1 < parts.count {
        let next = parts[index + 1]
        if groups(entryVerbPrefixRegex, parts[index]) != nil, namedFieldText(parts[index]) == nil,
            namedFieldText(next) != nil, groups(entryVerbPrefixRegex, next) == nil,
            let start = goal.range(of: parts[index]),
            let end = goal.range(of: next, range: start.upperBound..<goal.endIndex) {
            parts[index] = String(goal[start.lowerBound..<end.upperBound])
            parts.remove(at: index + 1)
        } else {
            index += 1
        }
    }
    return parts
}

/// The field on screen the request means. Only a word that says which field
/// counts: "city field" and Safari's "smart search field" share just the word
/// "field". nil when no field, or more than one, answers to the name.
func fieldNamed(_ name: String, in elements: [Element]) -> Element? {
    var wanted = Set(words(name)).subtracting(genericFieldWords)
    let recipient = name.lowercased() == "to"
    if recipient { wanted = recipientWords }
    guard !wanted.isEmpty else { return nil }
    let scored = elements.filter { $0.enabled && isTextField($0.role) }.map { element in
        let label = Set(words(element.label)).subtracting(genericFieldWords)
        let score = label.intersection(wanted).count
        // A shorter label ("Email" for "email address") still answers. One
        // with a word of its own ("Billing City") has to say every word.
        let answers = recipient || label.isSubset(of: wanted) || score == wanted.count
        return (element: element, score: answers ? score : 0)
    }
    guard let best = scored.map(\.score).max(), best > 0 else { return nil }
    // "The search box" is the page's own, not the address bar that also says
    // "search".
    if wanted == ["search"], let search = searchFieldTarget(elements) { return search }
    let hits = scored.filter { $0.score == best }
    if hits.count == 1 { return hits[0].element }
    let ordinary = hits.filter { $0.element.role != "AXComboBox" }
    return ordinary.count == 1 ? ordinary[0].element : nil
}
