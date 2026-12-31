import Foundation

// ---------------------------------------------------------------------------
// What the model reads when it answers a question from the screen
//
// The other prompts list one element at a time. For an answer that loses which
// time belongs to which reminder: "What do I have to do at 10?" got the item
// after the right one. Here the texts of one row are one item.
// ---------------------------------------------------------------------------

/// Roles that only show text. Buttons and fields stay items of their own.
private let ROW_ROLES: Set<String> = ["AXStaticText", "AXCell"]

/// True when `next` stands to the right of `last` on the same line.
private func continuesRow(_ last: Element, _ next: Element) -> Bool {
    ROW_ROLES.contains(last.role) && ROW_ROLES.contains(next.role)
        && abs(last.center.y - next.center.y) < min(last.height, next.height) / 2
        // A cell and the text inside it are not two columns.
        && next.x >= last.x + last.width - 2
}

/// The screen's rows. Neighbours are looked for in the order of the walk, so a
/// sidebar entry is not joined with the list beside it; a large screen comes
/// ranked, and its rows keep the rank of their best element.
func screenRows(_ elements: [Element]) -> [[Element]] {
    let walk = elements.enumerated().sorted {
        ($0.element.walkIndex ?? $0.offset, $0.offset) < ($1.element.walkIndex ?? $1.offset, $1.offset)
    }
    var rows: [(rank: Int, elements: [Element])] = []
    for (rank, element) in walk {
        if let last = rows.last?.elements.last, continuesRow(last, element) {
            rows[rows.count - 1].elements.append(element)
            rows[rows.count - 1].rank = min(rows[rows.count - 1].rank, rank)
        } else {
            rows.append((rank, [element]))
        }
    }
    return rows.sorted { $0.rank < $1.rank }.map(\.elements)
}

/// `routerSummary` with a row per item: `AXStaticText "Call the dentist, 10:00"`.
func answerSummary(_ elements: [Element], maxItems: Int = 200, maxChars: Int = 3000) -> String {
    var lines: [String] = []
    var chars = 0
    for row in screenRows(elements).prefix(maxItems) {
        let label = row.map { String($0.label.prefix(60)) }.filter { !$0.isEmpty }.joined(separator: ", ")
        let line = label.isEmpty ? row[0].role : "\(row[0].role) \"\(label)\""
        chars += line.count + 2
        if chars > maxChars { break }
        lines.append(line)
    }
    return lines.joined(separator: "; ")
}

// MARK: - Asking for a whole list

/// One wording of a request for all of one's own things, and how to ask the
/// model for them in the same language.
private struct ListWording {
    let before: [String]
    var after: [String] = []
    /// What a plural ends in, so "what time do I have" is not taken for a list.
    let plural: [String]
    let ask: @Sendable (String) -> String
}

private let LIST_WORDINGS: [ListWording] = {
    let english: @Sendable (String) -> String = { "Tell me which \($0) are on the screen" }
    let polish: @Sendable (String) -> String = { "Powiedz mi, jakie \($0) są na ekranie" }
    let spanish: @Sendable (String) -> String = { "Dime qué \($0) hay en la pantalla" }
    let german: @Sendable (String) -> String = { "Sag mir, welche \($0) auf dem Bildschirm sind" }
    func wordings(
        _ before: [String], after: String = "", plural: [String], _ ask: @escaping @Sendable (String) -> String
    ) -> [ListWording] {
        before.map {
            ListWording(
                before: $0.split(separator: " ").map(String.init),
                after: after.split(separator: " ").map(String.init), plural: plural, ask: ask
            )
        }
    }
    return wordings(["what"], after: "do i have", plural: ["s"], english)
        + wordings(
            ["what are my", "read my", "read me my", "read all my", "read me all my", "list my", "list all my", "tell me my", "tell me all my"],
            plural: ["s"], english
        )
        + wordings(
            [
                "jakie mam", "jakie są moje", "jakie sa moje", "przeczytaj moje", "przeczytaj mi moje", "przeczytaj wszystkie moje",
                "wymień moje", "wymien moje",
            ],
            plural: ["a", "e", "i", "y"], polish
        )
        + wordings(["qué", "que"], after: "tengo", plural: ["s"], spanish)
        + wordings(["cuáles son mis", "cuales son mis", "lee mis", "léeme mis", "leeme mis", "lee todas mis", "lee todos mis"], plural: ["s"], spanish)
        + wordings(["welche"], after: "habe ich", plural: ["n", "s"], german)
        + wordings(["was sind meine", "lies meine", "lies mir meine"], plural: ["n", "s"], german)
        + wordings(["lies meine", "lies mir meine"], after: "vor", plural: ["n", "s"], german)
}()

/// Polite and spoken endings after the thing asked for.
private let LIST_ENDINGS: [[String]] = [
    ["please"], ["out", "loud"], ["aloud"], ["proszę"], ["prosze"], ["na", "głos"], ["na", "glos"],
    ["por", "favor"], ["en", "voz", "alta"], ["bitte"],
]

/// A request for a whole list of one's own things, in the wording the model
/// answers best: "read me my notes" got just "Notes", "tell me which notes are
/// on the screen" gets their titles, and "Jakie mam przypomnienia?" was only
/// repeated. `nil` for anything more specific ("read me my email from Dana").
func listQuestion(_ task: String, on elements: [Element] = []) -> String? {
    var tokens = Array(appTokens(task).drop { LEAD_IN_WORDS.contains($0) })
    for ending in LIST_ENDINGS where tokens.suffix(ending.count) == ending[...] {
        tokens.removeLast(ending.count)
    }
    for wording in LIST_WORDINGS
    where tokens.count == wording.before.count + 1 + wording.after.count
        && tokens.starts(with: wording.before) && tokens.suffix(wording.after.count) == wording.after[...]
    {
        let things = tokens[wording.before.count]
        guard things.count > 3, wording.plural.contains(where: things.hasSuffix) else { continue }
        let asked = wording.ask(things)
        // Reminders is in front and names no notes: without a way out the model
        // passes the reminders off as notes. English only, where it was tried.
        let isEnglish = asked.hasPrefix("Tell me")
        let named = elements.contains { $0.label.lowercased().contains(things.dropLast()) }
        return isEnglish && !elements.isEmpty && !named ? asked + ", if any" : asked
    }
    return nil
}
