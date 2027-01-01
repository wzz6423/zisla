import Foundation

// ---------------------------------------------------------------------------
// Safety: the second check and the confirmation extension
//
// - Consistency: the element decision runs twice - once on the tree in
//   document order, once on a deterministic shuffle of the same elements.
//   Both must agree on the element (and clear the threshold), or the
//   decision is order-sensitive and the cascade asks instead.
// - Grounding: a high-risk target (menu extra, dock item, trash, destructive
//   label) must be named by the request, or the cascade asks instead.
// - Confirmation extends to keystrokes: destructive shortcuts (cmd+q, cmd+w,
//   cmd+delete, force quit) and send-like ones (cmd+return in Mail/Messages).
// ---------------------------------------------------------------------------

/// The screen of the tree files, whose Dock and menu extras are told by their
/// place.
let REFERENCE_DISPLAY = DisplayGeometry(id: 0, x: 0, y: 0, width: 1440, height: 900, captureIndex: 1)
/// How far the Dock reaches up from the bottom edge, and the menu extras left
/// from the right edge.
private let dockHeight: Double = 100
private let menuExtrasWidth: Double = 290

private func isInDock(y: Double, on display: DisplayGeometry) -> Bool {
    y >= display.y + display.height - dockHeight
}

private func isInMenuExtras(x: Double, on display: DisplayGeometry) -> Bool {
    x >= display.x + display.width - menuExtrasWidth
}

/// True when a point found by looking at the screen is on the Dock or a menu
/// extra of the display it is on.
func isDockOrMenuExtra(x: Double, y: Double, displays: [DisplayGeometry]) -> Bool {
    let display = displays.first { $0.contains(x: x, y: y) } ?? REFERENCE_DISPLAY
    return isInDock(y: y, on: display) || (isInMenuExtras(x: x, on: display) && y < display.y + 40)
}

/// Deterministic Fisher-Yates permutation (splitmix-style LCG):
/// `permutation[i]` is the original index of the element at position `i`.
public func shufflePermutation(_ elements: [ModelElement], seed: UInt64? = nil) -> [Int] {
    var permutation = Array(0..<elements.count)
    guard permutation.count > 1 else { return permutation }
    var state = seed ?? shuffleSeed(elements)
    func next() -> UInt64 {
        state = state &+ 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
    for index in stride(from: permutation.count - 1, through: 1, by: -1) {
        let j = Int(next() % UInt64(index + 1))
        permutation.swapAt(index, j)
    }
    return permutation
}

/// The elements in the deterministic shuffle order.
public func shuffledModelElements(_ elements: [ModelElement], seed: UInt64? = nil) -> [ModelElement] {
    shufflePermutation(elements, seed: seed).map { elements[$0] }
}

/// FNV-1a over the elements' roles and labels: the shuffle seed.
public func shuffleSeed(_ elements: [ModelElement]) -> UInt64 {
    var hash: UInt64 = 0xCBF29CE484222325
    for element in elements {
        for byte in element.role.utf8 { hash = (hash ^ UInt64(byte)) &* 0x100000001B3 }
        hash = (hash ^ 0x1F) &* 0x100000001B3
        for byte in element.label.utf8 { hash = (hash ^ UInt64(byte)) &* 0x100000001B3 }
        hash = (hash ^ 0x1F) &* 0x100000001B3
    }
    return hash
}

/// True when the label names the Trash.
public func namesTrash(_ label: String) -> Bool {
    Language.any(\.trash, in: label)
}

/// Words that make an element high-risk regardless of the request.
public func isHighRisk(_ element: Element) -> Bool {
    if element.role == "AXDockItem" { return true }
    // A live tree is the front app's window and its own menus: whatever is
    // low on a large screen there is an ordinary control, not the Dock.
    if element.ref == nil {
        if element.role == "AXMenuBarItem", isInMenuExtras(x: element.x, on: REFERENCE_DISPLAY) { return true }
        if isInDock(y: element.y, on: REFERENCE_DISPLAY) { return true }
    }
    return namesTrash(element.label) || Language.namesRiskyAct(element.label)
}

/// True when the request names the element: a shared content word, the same
/// risky act in other words (another language's for "Delete"), or an app alias the
/// request speaks ("switch to my email" -> Mail).
public func requestNamesElement(task: String, element: Element) -> Bool {
    let taskWords = Set(words(task))
    let labelWords = words(element.label)
    for word in labelWords where word.count >= 3 && taskWords.contains(word) { return true }
    if Language.nameSameAct(request: task, label: element.label) { return true }
    if let app = AppIndex.shared.resolve(element.label).singleApp {
        let appWords = Set(words(app.name))
        for word in appWords where word.count >= 3 && taskWords.contains(word) { return true }
        for (alias, target) in AppIndex.aliases where target == app.name.lowercased() {
            if taskWords.contains(where: { $0 == alias }) { return true }
            let aliasWords = words(alias)
            for word in aliasWords where word.count >= 3 && taskWords.contains(word) { return true }
        }
    }
    return false
}

/// Nouns that name something visible but not in the accessibility tree:
/// a click miss on these grounds with vision instead of asking.
public let VISIBLE_TARGET_NOUNS: Set<String> = [
    "photo", "picture", "image", "icon", "banner", "video", "thumbnail",
    "avatar", "wallpaper", "logo", "screenshot", "chart", "graph", "button",
    // Menu bar items often carry no AX label at all (the Apple menu), so
    // vision grounding is the only way to click them.
    "menu",
]

/// True when the request's object is something only vision can see.
public func namesVisibleTarget(_ task: String) -> Bool {
    let taskWords = Set(words(task))
    for noun in VISIBLE_TARGET_NOUNS where taskWords.contains(noun) { return true }
    return false
}

/// True when a click would change a default, give a permission or install
/// something and the request does not ask for that. Links are left out: "How
/// to install Python" only opens a page.
public func isUnaskedChange(task: String, element: Element) -> Bool {
    guard element.role != "AXLink", element.role != "AXStaticText" else { return false }
    // A switch that is on is being turned off, and "turn on notifications"
    // asks for the one called "Allow notifications".
    if element.on == true { return false }
    if ["AXCheckBox", "AXSwitch"].contains(element.role), requestNamesElement(task: task, element: element) {
        return false
    }
    let label = words(element.label)
    // Longer labels are titles of rows and cards, not what a button does.
    guard !label.isEmpty, label.count <= 6 else { return false }
    // The macOS dialog for the default browser: Use "Safari" / Keep "Chrome".
    if Language.all.compactMap({ $0.safety.useApp.appName(in: label) }).contains(where: { AppIndex.shared.named($0) != nil }),
        !Language.asksToUseApp(task) {
        return true
    }
    // "Don't Allow" and "Not Now" change nothing.
    if Language.any(\.refuses, in: element.label) { return false }
    return Language.makesUnaskedChange(label: element.label, request: task)
}

/// True when a dialog says that agreeing does something that cannot be taken
/// back.
func isRiskyDialog(_ text: String?) -> Bool {
    guard let text else { return false }
    return Language.any(\.dialogRisks, in: text)
}

/// True for the button that agrees to such a dialog: its own label may be
/// just "OK".
public func agreesToRiskyDialog(_ element: Element) -> Bool {
    guard element.role == "AXButton", !words(element.label).isEmpty else { return false }
    // "Don't Save" is the one refusal that loses something.
    guard Language.any(\.losesWork, in: element.label) || !Language.any(\.backsOut, in: element.label)
    else { return false }
    return isRiskyDialog(element.dialog)
}

/// The confirmation extension: keystrokes that can do real damage. `dialog`
/// is what an open dialog says; it is read only for the keys that answer one.
public func needsConfirmationAction(
    task: String, action: PlannedAction, frontAppName: String?, bundleId: String? = nil,
    focused: FocusedField? = nil, displays: [DisplayGeometry]? = nil,
    dialog: @autoclosure () -> String? = nil
) -> Bool {
    switch action {
    case .click(let element, _, _):
        return needsConfirmation(task: task, label: element.label)
            || isHighRisk(element)
            || isRiskyControl(element)
            || isUnaskedChange(task: task, element: element)
            || agreesToRiskyDialog(element)
    case .clickPoint(let x, let y, let target):
        if needsConfirmation(task: task, label: target) || isRiskyTarget(target) { return true }
        return isDockOrMenuExtra(x: x, y: y, displays: displays ?? activeDisplays())
    case .press(let combo):
        if ["return", "enter", "space"].contains(combo.key), isRiskyDialog(dialog()) { return true }
        return needsConfirmationPress(
            combo: combo, frontAppName: frontAppName, bundleId: bundleId, focused: focused, task: task
        )
    case .type(let text, let into):
        if isDeniedTypedText(text) { return true }
        if isTerminalApp(frontAppName, bundleId: bundleId) { return true }
        return needsConfirmation(task: task, label: into?.label ?? "")
    case .point, .highlight, .openURL:
        return false
    default:
        return false
    }
}

/// Destructive or send-like shortcuts.
public func needsConfirmationPress(
    combo: KeyCombo, frontAppName: String?, bundleId: String? = nil,
    focused: FocusedField? = nil, task: String = ""
) -> Bool {
    let key = combo.key
    let hasCommand = combo.modifiers.contains("command")
    let others = Set(combo.modifiers.filter { $0 != "command" })
    if hasCommand {
        if key == "q" { return true }
        if key == "w" {
            if isTerminalApp(frontAppName, bundleId: bundleId) { return true }
            return true
        }
        if key == "delete" { return true }
        if key == "escape" && others.contains("option") { return true }
        if key == "return" {
            if isChatOrMailApp(frontAppName, bundleId: bundleId) || isTerminalApp(frontAppName, bundleId: bundleId) { return true }
            return sendsFromPage(focused)
        }
    }
    if key == "return" || key == "enter" {
        let spoken = task.lowercased()
        if spoken.contains("press enter") || spoken.contains("press return")
            || spoken.contains("hit enter") || spoken.contains("hit return")
        {
            return false
        }
        if focused?.isSearchOrAddress == true { return false }
        if isChatOrMailApp(frontAppName, bundleId: bundleId) || isTerminalApp(frontAppName, bundleId: bundleId) { return true }
        return sendsFromPage(focused)
    }
    if key == "delete" && others == ["command", "shift"] { return true }
    return false
}

/// True when Return in this field can send what is in it: a message, a mail
/// or a form on a web page, whichever app shows it.
private func sendsFromPage(_ focused: FocusedField?) -> Bool {
    guard let focused, focused.inPage else { return false }
    return focused.isTextInput && !focused.isSearchOrAddress
}

/// Labels that look like actions but are ordinary dismissals or navigation.
public func isHarmlessLabel(_ label: String) -> Bool {
    let trimmed = label.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    let harmless: Set<String> = [
        "ok", "okay", "cancel", "close", "done", "dismiss", "got it",
        "not now", "later", "skip", "back", "next", "continue", "search",
    ]
    return harmless.contains(trimmed)
}

private let terminalBundleIds: Set<String> = [
    "com.apple.terminal", "com.googlecode.iterm2", "dev.warp.warp-stable", "net.kovidgoyal.kitty", "org.alacritty",
    "com.mitchellh.ghostty", "com.github.wez.wezterm", "co.zeit.hyper", "org.tabby", "com.raphaelamorim.rio",
]

/// By its identifier too: macOS translates the name of Terminal into more
/// languages than the word lists have.
public func isTerminalApp(_ name: String?, bundleId: String? = nil) -> Bool {
    terminalBundleIds.contains(bundleId?.lowercased() ?? "")
        || name.map { Language.any(\.terminalApps, in: $0) } ?? false
}

/// Mail and Messages by their identifiers too: they are the ones whose names
/// macOS translates. The others are called the same everywhere.
public func isChatOrMailApp(_ name: String?, bundleId: String? = nil) -> Bool {
    ["com.apple.mail", "com.apple.mobilesms"].contains(bundleId?.lowercased() ?? "")
        || name.map { Language.any(\.chatOrMailApps, in: $0) } ?? false
}

/// True for a field only the person types into, going by its label.
public func isSecretField(_ label: String) -> Bool {
    Language.any(\.secretFields, in: label)
}

extension AppResolution {
    /// The single match, when there is exactly one.
    public var singleApp: AppRef? {
        if case .found(let app) = self { return app }
        return nil
    }
}