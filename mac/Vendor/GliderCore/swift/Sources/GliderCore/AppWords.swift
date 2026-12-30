import Foundation

// ---------------------------------------------------------------------------
// App words and follow-up resolution (round 11)
//
// One table maps the spoken names of the apps Glider drives. "Find the
// latest email about the staging server" implies Mail even when Mail is not
// frontmost; a browser word - or a search verb followed by a site indicator -
// implies Safari. The front app's own keyword rules only apply when no other
// app is implied. A short request within FOLLOW_UP_WINDOW_MS of a decision
// ("give it a star") resolves against that decision and the current tree.
// ---------------------------------------------------------------------------

/// The app the browser words and the site indicators resolve to.
public let BROWSER_APP = "Safari"

/// Spoken words that name an app. The leftmost match wins; on a tie with the
/// browser pattern the app word wins, because it names the app outright.
public let APP_WORDS: [(app: String, words: [String])] = [
    (BROWSER_APP, [
        "safari", "chrome", "browser", "website", "websites", "web", "site",
        "repository", "repo", "github", "pull request",
    ]),
    ("Mail", ["mail", "email", "e-mail", "inbox"]),
    ("Reminders", ["reminders", "reminder", "remind"]),
    ("Calendar", ["calendar", "event", "meeting"]),
    ("Notes", ["notes", "note"]),
    ("Messages", ["messages", "message"]),
    ("Finder", ["finder", "files", "file", "folder", "folders"]),
    ("Music", ["music", "songs", "song", "albums", "album", "playlists", "playlist"]),
]

/// Search verbs whose object can be a place rather than a page.
let SEARCH_VERBS: [[String]] = [["search"], ["look", "up"], ["look", "for"], ["find"]]

/// Tokens that follow a search verb and mark a web destination.
let SITE_INDICATORS: Set<String> = [
    "on", "web", "site", "wiki", "google", "youtube", "github", "wikipedia",
    "mozilla", "docs", "news", "amazon", "reddit", "stack", "overflow",
    "hacker",
]

/// The leading verbs an implied app can act on: a request that starts with
/// one and names or implies an app opens it; a request without one ("my
/// email") stays with the model route, which asks.
let IMPLICATION_VERBS: Set<String> = [
    "add", "check", "copy", "draft", "find", "forward", "look", "move",
    "open", "pin", "play", "put", "remind", "reply", "rename", "search",
    "set", "show",
]

/// Standalone tokens that point back at something already decided.
let FOLLOW_UP_PRONOUNS: Set<String> = ["it", "that", "this", "one", "them", "its"]

/// Leading verbs of a follow-up reference that name an affordance the tree
/// carries ("reply", "forward"): the button beats every row the target might
/// be, because the verb acts on the open item, not on selecting it.
let FOLLOW_UP_AFFORDANCE_VERBS: Set<String> = ["reply", "forward"]

/// Function words that carry no target of their own.
let FOLLOW_UP_STOPWORDS: Set<String> = [
    "a", "about", "all", "and", "another", "any", "as", "at", "back", "be",
    "been", "before", "being", "below", "both", "but", "by", "called", "can",
    "cannot", "could", "did", "do", "does", "doing", "down", "for", "from",
    "get", "had", "has", "have", "having", "he", "her", "here", "him", "his",
    "how", "i", "if", "in", "into", "is", "its", "me", "might", "more",
    "most", "my", "new", "next", "no", "not", "now", "of", "on", "onto",
    "or", "our", "out", "over", "page", "pages", "please", "previous",
    "scroll", "separate", "say", "saying", "second", "see", "set", "she",
    "should", "some", "tab", "tabs", "than", "that", "the", "their", "them",
    "then", "there", "these", "they", "third", "this", "those", "through",
    "to", "up", "us", "want", "was", "way", "we", "were", "what", "when",
    "where", "which", "while", "window", "with", "would", "you", "your",
]

/// Lowercased word tokens: everything that is not a letter or digit splits.
func appTokens(_ task: String) -> [String] {
    var tokens: [String] = []
    var current = ""
    for character in task.lowercased() {
        if character.isLetter || character.isNumber {
            current.append(character)
        } else if !current.isEmpty {
            tokens.append(current)
            current = ""
        }
    }
    if !current.isEmpty { tokens.append(current) }
    return tokens
}

/// The first index at which `run` appears in `tokens`, token by token.
func firstTokenRun(_ tokens: [String], _ run: [String]) -> Int? {
    guard run.count <= tokens.count else { return nil }
    for start in 0...(tokens.count - run.count) {
        if Array(tokens[start..<start + run.count]) == run { return start }
    }
    return nil
}

/// The position of the first site indicator that follows a search verb.
func browserPattern(_ tokens: [String]) -> Int? {
    for verb in SEARCH_VERBS {
        guard let at = firstTokenRun(tokens, verb) else { continue }
        let after = Array(tokens[(at + verb.count)...])
        if let offset = after.firstIndex(where: { SITE_INDICATORS.contains($0) }) {
            return at + verb.count + offset
        }
    }
    return nil
}

/// The app a task names or implies: the leftmost app word, or the browser
/// when a search verb is followed by a site indicator. `nil` when the task
/// names no app at all.
public func impliedApp(_ task: String) -> String? {
    let tokens = appTokens(task)
    guard let first = tokens.first, IMPLICATION_VERBS.contains(first) else { return nil }
    var best: (position: Int, app: String)?
    for entry in APP_WORDS {
        for word in entry.words {
            guard let at = firstTokenRun(tokens, appTokens(word)) else { continue }
            if best == nil || at < best!.position { best = (at, entry.app) }
        }
    }
    if let at = browserPattern(tokens), best == nil || at < best!.position {
        best = (at, BROWSER_APP)
    }
    return best?.app
}

/// True when a search verb is followed by a site indicator.
public func browserSearchIntent(_ task: String) -> Bool {
    browserPattern(appTokens(task)) != nil
}

/// Every app word flattened to tokens: the in-page check must not read an
/// app word as the request's object.
let APP_WORD_TOKENS: Set<String> = Set(
    APP_WORDS.flatMap { entry in entry.words.flatMap(appTokens) }
)

/// The words of a task that could name its object: content words minus the
/// function words, the app words, the site indicators and the search verbs.
/// "Search the web for pizza" leaves "pizza"; "open the weather forecast in
/// Safari" leaves "open", "weather", "forecast".
func requestObjectWords(_ task: String) -> [String] {
    let verbs = Set(SEARCH_VERBS.flatMap { $0 })
    func isContent(_ word: String) -> Bool {
        word.count >= 3
            && !FOLLOW_UP_STOPWORDS.contains(word)
            && !APP_WORD_TOKENS.contains(word)
            && !SITE_INDICATORS.contains(word)
            && !verbs.contains(word)
    }
    let words = appTokens(task)
    // Content words after a site indicator that follows the object name the
    // destination ("find the guide on Red the Docs"), not the page's object;
    // an indicator at the head of the request ("search the web for X")
    // introduces the object instead. Without the cut, "red" reached the
    // element check and matched "Redirect" on the repo page.
    var object: ArraySlice<String> = words[...]
    if let cut = words.firstIndex(where: { SITE_INDICATORS.contains($0) }),
        words[words.startIndex..<cut].contains(where: isContent)
    {
        object = words[words.startIndex..<cut]
    }
    return Array(object.filter(isContent))
}

/// True when the request asks for something on the current page rather than
/// the web (round 11b): "on this page" or "this page", "find the word", or a
/// tree element that carries the request's object - the Weather link when the
/// request asks to open the weather forecast. These mean the request is about
/// the screen in front, so the in-page path wins over the app implication.
func inPageRequest(_ task: String, elements: [Element]) -> Bool {
    let tokens = appTokens(task)
    for phrase in [["on", "this", "page"], ["this", "page"], ["find", "the", "word"]]
        where firstTokenRun(tokens, phrase) != nil
    {
        return true
    }
    let words = requestObjectWords(task)
    guard !words.isEmpty else { return false }
    return elements.contains { element in
        guard element.enabled,
            element.role != "AXMenuBarItem", element.role != "AXMenuBar"
        else { return false }
        let label = normalizeLabel(element.label)
        return words.contains { label.contains($0) }
    }
}

/// Words that introduce text to write: what follows is quoted, so an "it" in
/// there refers to nothing on screen.
let QUOTING_WORDS: Set<String> = ["say", "says", "saying", "called", "named", "titled"]

/// Words that "that" can follow and still point back ("reply to that one").
let REFERENCE_PREPOSITIONS: Set<String> = [
    "about", "at", "by", "for", "from", "in", "into", "of", "on", "onto", "to", "with",
]

/// Things on screen that "this" can name outright: "this page" is the page in
/// front, not the previous request's target.
let SCREEN_NOUNS: Set<String> = ["page", "pages", "tab", "tabs", "window"]

/// First words of a question. "Do" is missing: "do that one" is a request.
let QUESTION_WORDS: Set<String> = [
    "what", "who", "whose", "which", "where", "when", "why", "how",
    "is", "are", "was", "were", "does", "did", "has", "have",
]

/// First words of a request that wants words back, not a click.
let EXPLAIN_VERBS: Set<String> = ["explain", "describe", "summarize", "summarise"]

/// Words before the actual request: "and what does it do", "can you star it".
let LEAD_IN_WORDS: Set<String> = [
    "and", "but", "so", "ok", "okay", "hey", "now", "then", "please",
    "can", "could", "will", "would", "you",
]

/// True when the request asks to be told something. Nothing is to be clicked
/// for it. "How about this one?" and "what about it?" name a target instead.
func asksForWords(_ task: String) -> Bool {
    let tokens = Array(appTokens(task).drop { LEAD_IN_WORDS.contains($0) })
    guard let first = tokens.first else { return false }
    let second = tokens.dropFirst().first
    if first == "tell" { return second == "me" || second == "us" }
    if first == "there" { return second == "is" || second == "s" }
    if ["what", "how"].contains(first), second == "about" { return false }
    return QUESTION_WORDS.contains(first) || EXPLAIN_VERBS.contains(first)
}

/// `asksForWords`, plus the wordings that ask to be told about one's own things:
/// "do I have any messages", "read me my notes", "list my reminders". "Do that
/// one", "read more" and "list view" name something to click instead.
func asksToBeTold(_ task: String) -> Bool {
    if asksForWords(task) || listQuestion(task) != nil { return true }
    let tokens = Array(appTokens(task).drop { LEAD_IN_WORDS.contains($0) })
    guard tokens.count >= 3 else { return false }
    switch tokens[0] {
    case "do", "am": return ["i", "we"].contains(tokens[1])
    case "read", "list": return ["me", "us", "my", "our"].contains(tokens[1])
    default: return false
    }
}

/// True when the request points back at something already decided. "That" in
/// "the note that says milk" and "this" in "the total on this invoice" do not.
public func isFollowUpReference(_ task: String) -> Bool {
    if asksForWords(task) { return false }
    let tokens = appTokens(task)
    let quote = tokens.dropFirst().firstIndex { QUOTING_WORDS.contains($0) } ?? tokens.count
    return tokens.indices.prefix(quote).contains { index in
        guard FOLLOW_UP_PRONOUNS.contains(tokens[index]) else { return false }
        let next = index + 1 < tokens.count ? tokens[index + 1] : nil
        switch tokens[index] {
        case "that":
            return index <= 1 || next == nil || next == "one" || REFERENCE_PREPOSITIONS.contains(tokens[index - 1])
        case "this":
            return next.map {
                $0 == "one" || (FOLLOW_UP_STOPWORDS.contains($0) && !SCREEN_NOUNS.contains($0))
            } ?? true
        default:
            return true
        }
    }
}

/// The words of a task that could name a target on screen.
public func followUpContentWords(_ task: String) -> [String] {
    appTokens(task).filter { $0.count >= 3 && !FOLLOW_UP_STOPWORDS.contains($0) }
}

/// Follow-up verbs whose target may be a text field: the request types into
/// it or searches through it. Any other verb - "star that", "share that
/// one" - must not land a click on the address bar.
let FOLLOW_UP_TEXT_FIELD_VERBS: Set<String> = ["type", "search", "enter"]

func mayTargetTextField(_ verb: String?) -> Bool {
    guard let verb else { return false }
    return FOLLOW_UP_TEXT_FIELD_VERBS.contains(verb)
}

/// Enabled elements whose label shares a content word with the task, best
/// (most shared words, then leftmost) first. Menu bar items never qualify,
/// and a text field only qualifies when the leading verb is a typing or
/// search verb. A word the recognizer misheard ("scar" for "star") counts
/// within the edit-distance threshold.
func followUpCandidates(
    _ task: String, _ elements: [Element], excludeLabel: String? = nil
) -> [Int] {
    let words = followUpContentWords(task)
    guard !words.isEmpty else { return [] }
    let lead = appTokens(task).first
    var scored: [(score: Int, index: Int)] = []
    for (index, element) in elements.enumerated() {
        guard element.enabled,
            element.role != "AXMenuBarItem", element.role != "AXMenuBar",
            element.role != "AXTextField" || mayTargetTextField(lead)
        else { continue }
        let label = normalizeLabel(element.label)
        if let excludeLabel, label == excludeLabel { continue }
        let tokens = label.split(separator: " ").map(String.init)
        let score = words.reduce(0) { total, word in
            // An exact word in the label counts double: a fuzzy near-miss
            // must never outrank a word the label actually carries.
            if label.contains(word) { return total + 2 }
            if tokens.contains(where: { heardAs(word, $0) }) { return total + 1 }
            return total
        }
        if score > 0 { scored.append((score, index)) }
    }
    return scored.sorted {
        if $0.score != $1.score { return $0.score > $1.score }
        return $0.index < $1.index
    }.map { $0.index }
}

/// Edit distance between two words with adjacent transpositions, capped at 3
/// so long words stop counting early.
func editDistance(_ a: String, _ b: String) -> Int {
    guard abs(a.count - b.count) < 3 else { return 3 }
    let left = Array(a), right = Array(b)
    guard !left.isEmpty, !right.isEmpty else { return min(max(left.count, right.count), 3) }
    var row2 = Array(0...right.count)  // row i-2: the transposition reaches back two
    var row1 = Array(0...right.count)  // row i-1
    var row = [Int](repeating: 0, count: right.count + 1)
    for i in 1...left.count {
        row[0] = i
        var rowMinimum = i
        for j in 1...right.count {
            let cost = left[i - 1] == right[j - 1] ? 0 : 1
            var best = min(row1[j] + 1, row[j - 1] + 1, row1[j - 1] + cost)
            if i > 1, j > 1, left[i - 1] == right[j - 2], left[i - 2] == right[j - 1] {
                best = min(best, row2[j - 2] + 1)
            }
            row[j] = best
            rowMinimum = min(rowMinimum, best)
        }
        // Once every prefix costs three edits, even a swap that skips
        // this row cannot help. It costs one and the previous row cost
        // at least two, since a deletion could have extended it here.
        if rowMinimum >= 3 { return 3 }
        (row2, row1, row) = (row1, row, row2)
    }
    return min(row1[right.count], 3)
}

/// True when the recognizer heard `a` as `b`: within the edit-distance
/// threshold for the word's length - one edit for words of four letters or
/// more, two for six or more ("sart" for "start", "renaim" for "rename").
/// Exact matches are handled by the callers' contains, so only near-misses
/// count here, and short words cannot misfire.
func heardAs(_ a: String, _ b: String) -> Bool {
    guard a != b, min(a.count, b.count) >= 4 else { return false }
    return editDistance(a, b) <= (min(a.count, b.count) >= 6 ? 2 : 1)
}

/// What a follow-up reference points at, scored: the affordance button the
/// leading verb names (200), a label the heard action word names (200), the
/// recorded decision's target (90), or a content word of the request in a
/// label (100). The previous request's words count only when the request's
/// own words match nothing (50 each) - they name the referent, not the
/// target. A text field qualifies only for a typing or search verb. Two
/// elements tied at the top fall to the model as the tie-breaker.
func followUpReferenceTarget(
    _ context: FollowUpContext, task: String, elements: [Element],
    excludeLabel: String? = nil
) -> Int? {
    let tokens = appTokens(task)
    guard let lead = tokens.first else { return nil }
    let affordance = FOLLOW_UP_AFFORDANCE_VERBS.contains(lead)
    // "What" is no misheard "Chat": only an action word can be misheard.
    let leadIsAction = !FOLLOW_UP_STOPWORDS.contains(lead)
    let words = tokens.dropFirst().filter {
        $0.count >= 3 && !FOLLOW_UP_STOPWORDS.contains($0)
    }
    let referentWords = followUpContentWords(context.task)
    guard affordance || !words.isEmpty || !referentWords.isEmpty else { return nil }
    var bestScore = 0
    var tied = 0
    var bestIndex: Int?
    for (index, element) in elements.enumerated() {
        guard element.enabled, element.role != "AXMenuBarItem", element.role != "AXMenuBar",
            element.role != "AXTextField" || mayTargetTextField(lead)
        else { continue }
        let label = normalizeLabel(element.label)
        if let excludeLabel, label == excludeLabel { continue }
        let labelTokens = label.split(separator: " ").map(String.init)
        var score = 0
        if affordance, label.contains(lead) { score += 200 }
        if leadIsAction, labelTokens.contains(where: { heardAs(lead, $0) }) { score += 200 }
        if let target = context.targetLabel, label == normalizeLabel(target) { score += 90 }
        for word in words {
            if label.contains(word) || labelTokens.contains(where: { heardAs(word, $0) }) {
                score += 100
            }
        }
        if score == 0 {
            // The referent counts once: carrying it is what matters, not how
            // many of its words the label repeats.
            for word in referentWords where label.contains(word) {
                score += 50
                break
            }
        }
        if score > 0 {
            if score > bestScore {
                bestScore = score
                tied = 1
                bestIndex = index
            } else if score == bestScore, let first = bestIndex,
                elements[first].role != element.role || elements[first].label != element.label {
                // Controls of one name are one choice; the row settles which.
                tied += 1
            }
        }
    }
    if tied > 1 { return nil }
    return bestIndex
}

/// A decision the session keeps so a later short request can refer back.
public struct FollowUpContext: Sendable {
    public var task: String
    public var targetLabel: String?
    public var targetApp: String?
    public var ageMs: Double

    public init(task: String, targetLabel: String?, targetApp: String?, ageMs: Double) {
        self.task = task
        self.targetLabel = targetLabel
        self.targetApp = targetApp
        self.ageMs = ageMs
    }
}

/// How long a follow-up may refer back to the previous decision.
public let FOLLOW_UP_WINDOW_MS: Double = 60_000

/// The follow-up rule's steps: a click on the tree element the request - or,
/// for a bare pronoun, the previous request - names; otherwise the previous
/// decision's app when it is not frontmost already. A request that does not
/// point back is a request of its own, however soon it comes: matching its
/// words against labels clicked the first of several buttons with one name.
public func followUpPlan(
    _ context: FollowUpContext, task: String, elements: [Element],
    frontApp: FrontAppInfo?
) -> [PlannedAction]? {
    guard isFollowUpReference(task) else { return nil }
    let indices: [Int]
    // The sidebar heading that carries the front app's name names the app,
    // not a target, so it never wins a follow-up.
    let heading = frontApp.map { normalizeLabel($0.name) }
    // The request points back at the recorded decision: the leading verb
    // names the action, the rest of the request names the target, and the
    // recorded target is the fallback referent.
    if let index = followUpReferenceTarget(
        context, task: task, elements: elements, excludeLabel: heading
    ) {
        indices = [index]
    } else {
        indices = followUpCandidates(context.task, elements, excludeLabel: heading)
    }
    if let index = indices.first {
        // "Add it to the cart": the previous request says which row.
        switch settleTwin(elements[index], in: elements, task: task + " " + context.task) {
        case .settled(let element):
            let (x, y) = element.center
            return [.click(element: element, x: x, y: y)]
        case .ambiguous(let count):
            return [.ask(question: twinQuestion(elements[index], count: count))]
        }
    }
    if let app = context.targetApp,
        frontApp?.name.lowercased() != app.lowercased(),
        case .found(let resolved) = AppIndex.shared.resolve(app) {
        return [.open(app: resolved)]
    }
    return nil
}

/// The keymap-verb commands the front app's keyword rules answer.
func isKeymapVerbCommand(_ command: Command) -> Bool {
    switch command {
    case .zoomIn, .zoomOut, .actualSize, .nextTab, .prevTab, .newTab, .closeTab,
         .back, .forward, .reload, .find, .undo, .redo, .copy, .paste, .cut,
         .selectAll, .save, .print:
        return true
    default:
        return false
    }
}

/// The app implication for a keymap-verb request: the implied app opens when
/// it is not frontmost, and a browser that is already frontmost gets its
/// address or search field focused instead of the front app's keyword - but
/// only when the request asks for a web search rather than something on the
/// current page.
func impliedAppPlan(
    _ task: String, elements: [Element], frontApp: FrontAppInfo?
) -> InstantPlan? {
    guard let implied = impliedApp(task) else { return nil }
    if frontApp?.name.lowercased() == implied.lowercased() {
        // Round 11b: the front app's own keyword rules already ran, so an
        // implied app that is frontmost earns a field focus only when it is
        // a browser and the request asks for a web search: "open the weather
        // forecast in Safari" with Safari in front is about the current
        // screen, and a browser shortcut means something else in a
        // non-browser front app (Finder's cmd+l is Make Alias). "On this
        // page", "find the word", or an element carrying the request's
        // object mean the request is about the page, and that path wins.
        guard implied == BROWSER_APP, browserSearchIntent(task),
            !inPageRequest(task, elements: elements)
        else { return nil }
        // The field a site search types into: the search field when the tree
        // carries one, the address bar otherwise.
        if let field = elements.first(where: { element in
            element.enabled && element.role != "AXMenuBarItem"
                && SEARCH_FIELD_LABELS.contains {
                    normalizeLabel($0) == normalizeLabel(element.label)
                }
        }) {
            let (x, y) = field.center
            return InstantPlan(
                steps: [.click(element: field, x: x, y: y)], continues: false,
                note: "app implication: frontmost \(implied) gets \(field.label) focused"
            )
        }
        return InstantPlan(
            steps: [.press(KeyCombo(machine: "cmd+l")!)], continues: false,
            note: "app implication: frontmost \(implied) gets the address field focused"
        )
    }
    // Weak implication: "file(s)"/"folder(s)" alone imply Finder, but most
    // apps have files and folders. When the screen in front already carries
    // the request's object ("copy the newest receipts into a folder" with the
    // receipts listed), the request is about that screen, not Finder.
    if implied == "Finder", !appTokens(task).contains("finder"),
        screenCarriesObject(task, elements: elements)
    {
        return nil
    }
    // The front app may be showing a different name for the same bundle.
    guard case .found(let app) = AppIndex.shared.resolve(implied), app.bundleId != frontApp?.bundleId
    else { return nil }
    return InstantPlan(
        steps: [.open(app: app)], continues: false,
        note: "app implication: \(implied) implies \(app.name)"
    )
}

/// True when an enabled element's label carries one of the request's object
/// words, singular or plural ("receipts" matches "Receipt 1").
func screenCarriesObject(_ task: String, elements: [Element]) -> Bool {
    // Verbs ("copy", "open") match buttons on almost any screen: objects only.
    let verbs = SELECTION_VERBS.union(OPERATION_VERBS).union(KEYBOARD_VERBS).union([
        "copy", "move", "open", "close", "delete", "rename", "find", "search",
        "select", "click", "paste", "show", "add", "send", "save", "newest", "latest",
    ])
    let words = requestObjectWords(task).filter { !verbs.contains($0) }.flatMap { word -> [String] in
        word.hasSuffix("s") && word.count > 3 ? [word, String(word.dropLast())] : [word]
    }
    guard !words.isEmpty else { return false }
    return elements.contains { element in
        guard element.enabled,
            element.role != "AXMenuBarItem", element.role != "AXMenuBar"
        else { return false }
        let label = normalizeLabel(element.label)
        return words.contains { label.contains($0) }
    }
}
