import ApplicationServices
import Foundation

// ---------------------------------------------------------------------------
// Closed menus: the app's commands, without opening a menu
//
// The items of a closed menu have no place on screen, so the tree leaves them
// out. The system still knows them, and an item can be pressed as it is. A
// request that says the name of a command ("export as PDF") needs no model
// and no look at the screen then.
//
// Only the exact name counts. Anything looser is left to the model, which
// sees the screen.
// ---------------------------------------------------------------------------

/// A longer menu is a list of the user's own things (history, bookmarks,
/// fonts), not of commands.
private let maxMenuItems = 60
/// A bar that takes longer to read is not used: with a part of it missing, a
/// name could look unique that is not.
private let menuBudgetMs: Double = 300
private let menuItemAttributes = ["AXRole", "AXTitle", "AXEnabled", "AXChildren"]

extension Element {
    /// How a person would name it: "File › Export as PDF…" for a command of a
    /// closed menu, the label for everything else.
    public var shownName: String {
        menu.map { ($0 + [label]).joined(separator: " \u{203A} ") } ?? label
    }

    /// The same command, in a fresh reading of the menus.
    public func isSameCommand(as other: Element) -> Bool { menu == other.menu && label == other.label }
}

/// Every command the app's menus offer now. The Apple menu is left out: it
/// belongs to the system. Empty when the menus cannot be read in time.
public func closedMenuCommands(pid: pid_t) -> [Element] {
    guard pid > 0, AXIsProcessTrusted() else { return [] }
    let app = AXUIElementCreateApplication(pid)
    AXUIElementSetMessagingTimeout(app, axMessagingTimeout)
    guard let bar = axCopyAttribute(app, "AXMenuBar").0.flatMap(axElement(of:)),
        let titles = axCopyAttribute(bar, "AXChildren").0
    else { return [] }
    let deadline = WebAccessibility.nowMs() + menuBudgetMs
    var commands: [Element] = []

    /// False when the time ran out.
    func read(_ menu: AXUIElement, path: [String], frame: CGRect, depth: Int) -> Bool {
        guard depth < 5, let children = axCopyAttribute(menu, "AXChildren").0 else { return true }
        let items = cfArrayElements(children).compactMap(axElement(of:))
        guard items.count <= maxMenuItems else { return true }
        for item in items {
            guard WebAccessibility.nowMs() < deadline else { return false }
            let attrs = axCopyAttributes(item, menuItemAttributes)
            guard cfToString(attrs["AXRole"]) == "AXMenuItem", let title = cfToString(attrs["AXTitle"]),
                !title.isEmpty
            else { continue }
            let label = cleanLabel(title)
            let submenus = attrs["AXChildren"].map(cfArrayElements)?.compactMap(axElement(of:)) ?? []
            if let submenu = submenus.first {
                guard read(submenu, path: path + [label], frame: frame, depth: depth + 1) else { return false }
                continue
            }
            var command = Element(
                id: "?", role: "AXMenuItem", label: label, x: frame.minX, y: frame.minY,
                width: frame.width, height: frame.height, enabled: cfToBool(attrs["AXEnabled"]) ?? true,
                ref: AXRef(item)
            )
            command.menu = path
            commands.append(command)
        }
        return true
    }

    for title in cfArrayElements(titles).compactMap(axElement(of:)).dropFirst() {
        let attrs = axCopyAttributes(title, ["AXTitle", "AXPosition", "AXSize", "AXChildren"])
        guard let name = cfToString(attrs["AXTitle"]), let position = axPoint(attrs["AXPosition"]),
            let size = axSize(attrs["AXSize"]),
            let menu = attrs["AXChildren"].map(cfArrayElements)?.first.flatMap(axElement(of:))
        else { continue }
        // Only the title of the menu has a place: that is what gets shown.
        let frame = CGRect(x: position.0, y: position.1, width: size.0, height: size.1)
        guard read(menu, path: [cleanLabel(name)], frame: frame, depth: 0) else { return [] }
    }
    return commands
}

private let menuChoosers: Set<String> = ["choose", "select", "pick", "click", "press", "use", "hit", "run"]
private let articles: Set<String> = ["the", "a", "an"]
/// "Print this page" is Print. Only for commands that mean the document in
/// front anyway: "open this file" is about a file on screen.
private let documentVerbs: Set<String> = [
    "duplicate", "print", "save", "export", "revert", "minimize", "archive",
]
private let documentNouns: Set<String> = ["document", "file", "page", "note", "image", "picture", "window"]

/// The names a request may be saying, the most literal first.
private func commandNames(_ request: String) -> [[String]] {
    let said = words(withoutPoliteEnding(withoutPoliteOpening(request)))
    guard !said.isEmpty else { return [] }
    var names = [said]
    if let first = said.first, menuChoosers.contains(first), said.count > 1 { names.append(Array(said.dropFirst())) }
    if let first = said.first, documentVerbs.contains(first) {
        var short: [String] = []
        for word in said {
            if documentNouns.contains(word), let before = short.last, ["this", "the", "my"].contains(before) {
                short.removeLast()
            } else {
                short.append(word)
            }
        }
        if short != said { names.append(short) }
    }
    return names.map { $0.filter { !articles.contains($0) } }.filter { !$0.isEmpty }
}

/// Words that point at the front window: "center this window".
private let windowPointers: Set<String> = ["this", "the", "a", "my", "current"]
private let windowMovers: Set<String> = ["move", "put", "place", "snap", "tile", "resize"]
/// Words around the place in "put this window on the left half of the screen".
private let windowFillers: Set<String> = [
    "this", "that", "the", "a", "my", "it", "current", "window", "to", "on", "in", "into", "at", "of",
    "with", "screen", "display", "half", "side", "corner", "quarter",
]
private let windowPlaces: [[String]: String] = [
    ["left"]: "Left", ["right"]: "Right", ["top"]: "Top", ["bottom"]: "Bottom",
    ["top", "left"]: "Top Left", ["top", "right"]: "Top Right",
    ["bottom", "left"]: "Bottom Left", ["bottom", "right"]: "Bottom Right",
]

/// The macOS command of the Window menu a request to move the front window
/// means. The window has to be what is moved, or nothing at all with "screen",
/// "snap" or "tile": "snap this to the left" can be about a shape in a
/// drawing. Any other word leaves it to the model.
func windowCommand(_ request: String) -> (menu: String, label: String)? {
    let said = words(withoutPoliteEnding(withoutPoliteOpening(request)))
    guard let verb = said.first else { return nil }
    // "Put this at the top of the window" and "the left window" are not it.
    let window = said.dropFirst().first { !windowPointers.contains($0) } == "window"
    guard window || verb == "fill" || !said.contains("window") else { return nil }
    guard said.contains("window") || said.allSatisfy({ !["this", "that", "it"].contains($0) }) else { return nil }
    let rest = said.dropFirst().filter { !windowFillers.contains($0) }
    switch verb {
    case "maximize", "maximise":
        return window && rest.isEmpty ? ("Window", "Fill") : nil
    case "fill":
        return said.contains("screen") && rest.isEmpty ? ("Window", "Fill") : nil
    case "center", "centre":
        return window && rest.isEmpty ? ("Window", "Center") : nil
    case "restore":
        return window && rest.isEmpty ? ("Move & Resize", "Return to Previous Size") : nil
    case _ where windowMovers.contains(verb):
        guard window || said.contains("screen") || verb == "snap" || verb == "tile" else { return nil }
        // Only "the left half of the screen" is about this one: "the left
        // screen" and "the screen on the right" are other displays.
        if let index = said.firstIndex(where: { ["screen", "display"].contains($0) }),
            said[..<index].last(where: { !windowPointers.contains($0) }) != "of" { return nil }
        if let place = windowPlaces[rest] { return ("Move & Resize", place) }
        if [["center"], ["centre"], ["middle"]].contains(rest) { return ("Window", "Center") }
        if window, [["back"], ["back", "how", "was"], ["back", "where", "was"]].contains(rest) {
            return ("Move & Resize", "Return to Previous Size")
        }
        return nil
    default:
        return nil
    }
}

/// The one command a request says by name; nil when none or several fit, and
/// when something on `screen` has that name: what can be seen comes first.
/// `menus` is read only for a request short enough to be a name.
public func menuCommand(_ request: String, screen: [Element], menus: () -> [Element]) -> Element? {
    var names = commandNames(request)
    guard let longest = names.first, typingPayload(request) == nil else { return nil }
    if let command = windowCommand(request) {
        // The app's own "Center Window" comes before the one of macOS.
        names.append(longest.filter { !windowPointers.contains($0) })
        names.append(words(command.menu + " " + command.label))
    } else if longest.count > 8 {
        return nil
    }
    func plain(_ text: String) -> [String] { words(text).filter { !articles.contains($0) } }
    guard !screen.contains(where: { element in element.enabled && names.contains(plain(element.label)) })
    else { return nil }
    let commands = menus().filter(\.enabled)
    for name in names {
        // "PDF" in "Export As" is "export as PDF", and "file export as PDF".
        let hits = commands.filter { command in
            var full = plain(command.label)
            if full == name { return true }
            for title in (command.menu ?? []).reversed() {
                full = plain(title) + full
                if full == name { return true }
            }
            return false
        }
        if !hits.isEmpty { return hits.count == 1 ? hits[0] : nil }
    }
    return nil
}

/// The decision for a request that says the name of a menu command.
public func menuDecision(
    _ request: String, screen: [Element], frontApp: FrontAppInfo?, timings: Timings,
    totalStarted: DispatchTime, menus: () -> [Element]
) -> Decision? {
    guard let command = menuCommand(CustomWords.apply(request), screen: screen, menus: menus) else { return nil }
    let (x, y) = command.center
    var decision = baseDecision(
        task: request, stage: .rule, element: command, click: Click(x: x, y: y), p: 1.0,
        timings: timings, note: "rule: menu command \(command.shownName)"
    )
    decision.actions = [.click(element: command, x: x, y: y)]
    return finish(decision, totalStarted: totalStarted, frontAppName: frontApp?.name)
}
