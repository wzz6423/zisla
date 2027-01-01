import AppKit
import ApplicationServices

// ---------------------------------------------------------------------------
// WindowText: what an app's window says, for a coding agent that asked
//
// The walk of the screen lists controls. This reads the words between them
// and what is in the fields, and puts both in the order of the window, so that
// a price stands next to the thing it belongs to. Passwords are never read.
// ---------------------------------------------------------------------------

/// One line of a window as an agent reads it.
public enum WindowItem: Sendable {
    case text(String)
    /// `value` is what is in a field.
    case control(Element, value: String? = nil)
}

public struct WindowReading: Sendable {
    public var items: [WindowItem]
    /// The window has more than was read: it is very long, or its app slow.
    public var isPartial: Bool

    public init(items: [WindowItem], isPartial: Bool = false) {
        self.items = items
        self.isPartial = isPartial
    }
}

public let fieldRoles: Set<String> = ["AXTextArea", "AXTextField", "AXComboBox"]
/// Longer than this, what is in a field is a text of its own.
private let maxInlineValue = 200

/// The front window of `pid`, top to bottom: the controls of `elements` with
/// the text around them, up to `limit` characters of it. Stops after
/// `budgetMs` in a slow app; controls it did not come to are at the end.
public func readWindow(pid: pid_t, elements: [Element], limit: Int = 20_000, budgetMs: Double = 1200) -> WindowReading {
    var byHash: [CFHashCode: [Int]] = [:]
    for (index, element) in elements.enumerated() {
        if let ref = element.ref { byHash[CFHash(ref.element), default: []].append(index) }
    }
    var placed: Set<Int> = []
    var items: [WindowItem] = []
    var isPartial = elements.count >= maxElements

    let app = AXUIElementCreateApplication(pid)
    AXUIElementSetMessagingTimeout(app, axMessagingTimeout)
    let window = frontWindowElement(app)
    let deadline = DispatchTime.now().uptimeNanoseconds + UInt64(budgetMs * 1_000_000)
    var length = 0
    /// With each element, the name of the control it is in.
    var pending: [(element: AXUIElement, inside: String)] = window.map { [($0, "")] } ?? []
    while let (element, inside) = pending.popLast() {
        guard length < limit, DispatchTime.now().uptimeNanoseconds < deadline else {
            isPartial = true
            break
        }
        let attrs = axCopyAttributes(element, ["AXRole", "AXSubrole", "AXValue", "AXVisibleRows", "AXChildren"])
        let role = cfToString(attrs["AXRole"]) ?? ""
        let secure = isSecureField(role: role, subrole: cfToString(attrs["AXSubrole"]))
        let index = byHash[CFHash(element)]?.first { elements[$0].ref.map { CFEqual($0.element, element) } ?? false }
        let isField = fieldRoles.contains(role)
        var text = ""
        if !secure, isField || role == "AXStaticText" {
            text = (cfToString(attrs["AXValue"]) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        }
        var name = inside
        if let index, placed.insert(index).inserted {
            let control = elements[index]
            name = control.label
            // A field without a name is called by what is in it.
            let value = isField && !text.isEmpty && cleanLabel(text) != control.label ? text : nil
            let isShort = value.map { $0.count <= maxInlineValue && !$0.contains(where: \.isNewline) } ?? true
            items.append(.control(control, value: isShort ? value : nil))
            if isShort { text = "" }
        }
        // The walk of the screen leaves out what has no name, such as the page
        // of an empty note. An agent has to be able to write there.
        if index == nil, isField || secure, var field = unnamedField(element, role: secure ? SECURE_TEXT_ROLE : role) {
            field.id = "unnamed \(items.count)"
            items.append(.control(field))
        }
        // The words on a button are its name already.
        if !text.isEmpty, isField || !name.contains(cleanLabel(text)) {
            if text.count > limit - length { isPartial = true }
            items.append(.text(String(text.prefix(limit - length))))
            length += text.count + 1
        }
        if secure || isField || role == "AXStaticText" { continue }
        // Of a long list only what shows.
        let children = attrs["AXVisibleRows"].map(cfArrayElements).flatMap { $0.isEmpty ? nil : $0 }
            ?? attrs["AXChildren"].map(cfArrayElements) ?? []
        pending += children.compactMap(axElement(of:)).reversed().map { ($0, name) }
    }
    items += elements.indices.filter { !placed.contains($0) }.map { .control(elements[$0]) }
    return WindowReading(items: items, isPartial: isPartial)
}

/// The window `readWindow` reads: its Accessibility frame when available,
/// else the front window CoreGraphics lists.
public func workingWindowFrame(pid: pid_t) -> CGRect? {
    focusedWindowFrame(pid: pid) ?? frontWindowFrame(pid: pid)
}

/// The focused (or main) window of `app`, as Accessibility reports it.
func frontWindowElement(_ app: AXUIElement) -> AXUIElement? {
    let appAttrs = axCopyAttributes(app, ["AXFocusedWindow", "AXMainWindow"])
    return appAttrs["AXFocusedWindow"].flatMap(axElement(of:))
        ?? appAttrs["AXMainWindow"].flatMap(axElement(of:))
}

/// The frame of the focused (or main) window of `pid`, on the screen or not.
func focusedWindowFrame(pid: pid_t) -> CGRect? {
    let app = AXUIElementCreateApplication(pid)
    AXUIElementSetMessagingTimeout(app, axMessagingTimeout)
    guard let attrs = frontWindowElement(app).map({ axCopyAttributes($0, ["AXPosition", "AXSize"]) }),
        let position = axPoint(attrs["AXPosition"]), let size = axSize(attrs["AXSize"])
    else { return nil }
    return CGRect(x: position.0, y: position.1, width: size.0, height: size.1)
}

/// A field the walk of the screen did not list.
private func unnamedField(_ ref: AXUIElement, role: String) -> Element? {
    let attrs = axCopyAttributes(ref, ["AXPosition", "AXSize", "AXEnabled"])
    guard let position = axPoint(attrs["AXPosition"]), let size = axSize(attrs["AXSize"]), size.0 >= 4, size.1 >= 4
    else { return nil }
    var field = Element(
        id: "", role: role, label: "unnamed", x: position.0, y: position.1, width: size.0, height: size.1,
        enabled: (attrs["AXEnabled"] as? Bool) ?? true, ref: AXRef(ref)
    )
    field.isPointed = true
    // What shows of it is what its scrolled area shows.
    var parent = axCopyAttribute(ref, "AXParent").0.flatMap(axElement(of:))
    for _ in 0..<6 {
        guard let around = parent else { break }
        if cfToString(axCopyAttribute(around, "AXRole").0) == "AXScrollArea" {
            let frame = axCopyAttributes(around, ["AXPosition", "AXSize"])
            if let position = axPoint(frame["AXPosition"]), let size = axSize(frame["AXSize"]) {
                field.area = ScrollArea(
                    x: position.0, y: position.1, width: size.0, height: size.1, above: false, below: false
                )
            }
            break
        }
        parent = axCopyAttribute(around, "AXParent").0.flatMap(axElement(of:))
    }
    return field
}

/// The same field as it is now; nil when it is gone.
public func currentUnnamedField(_ field: Element) -> Element? {
    guard let ref = field.ref?.element else { return nil }
    let attrs = axCopyAttributes(ref, ["AXRole", "AXSubrole"])
    guard let role = cfToString(attrs["AXRole"]) else { return nil }
    let secure = isSecureField(role: role, subrole: cfToString(attrs["AXSubrole"]))
    guard (secure ? SECURE_TEXT_ROLE : role) == field.role else { return nil }
    return unnamedField(ref, role: field.role)
}

/// Apps a coding agent must not work through Glider: a terminal or a script
/// editor would let it run what its own sandbox forbids, and System Settings
/// could give it permissions. In a code editor it asks for each step instead:
/// see `runsCode`.
public func isOffLimitsForAgents(name: String?, bundleId: String?) -> Bool {
    if isTerminalApp(name, bundleId: bundleId) || keepsSecrets(name: name, bundleId: bundleId)
        || SystemPrompts.owns(bundleId: bundleId, name: name) { return true }
    let id = bundleId?.lowercased() ?? "", name = name?.lowercased() ?? ""
    return [
        "com.apple.systempreferences", "com.apple.scripteditor2", "com.apple.automator", "com.apple.shortcuts",
    ].contains(id)
        || ["script editor", "automator", "shortcuts", "system settings"]
            .contains(name)
}

/// Password managers: nothing in them is read for an agent.
public func keepsSecrets(name: String?, bundleId: String?) -> Bool {
    let id = bundleId?.lowercased() ?? "", name = name?.lowercased() ?? ""
    return [
        "com.apple.passwords", "com.apple.keychainaccess",
        "com.1password.1password", "com.agilebits.onepassword7", "com.bitwarden.desktop",
        "org.keepassxc.keepassxc", "me.proton.pass.electron",
        "com.markmcguill.strongbox",
    ].contains(id)
        || id.hasPrefix("com.markmcguill.strongbox.")
        || ["1password", "bitwarden", "keychain", "passwords", "lastpass", "dashlane", "keepass", "enpass",
            "proton pass", "strongbox"]
            .contains { name.contains($0) }
}

/// What only holds other controls: its name says little, and it does nothing.
private let containerRoles: Set<String> = [
    "AXMenuBarItem", "AXMenuBar", "AXWindow", "AXWebArea", "AXList", "AXToolbar", "AXTable", "AXOutline",
    "AXScrollArea", "AXSplitGroup", "AXTabGroup", "AXOpaqueProviderGroup",
]
/// How much an agent gets in one answer.
private let maxListing = 12_000

/// What an agent calls a control: `[e12] `, or nothing without an id.
private func tag(_ id: String?) -> String { id.map { "[\($0)] " } ?? "" }

/// The window as lines: controls start with a dash, the rest is text.
func listingLines(_ items: [WindowItem], frame: CGRect? = nil, id: (Element) -> String? = { _ in nil }) -> [String] {
    var lines: [String] = []
    // A name is often there twice: as the control, its heading and its text.
    var last = ""
    /// The line of a heading a control of the same name would repeat.
    var heading: Int?
    for item in items {
        switch item {
        case .text(let text):
            if text != last { lines.append(text) }
            last = text
            heading = nil
        case .control(let element, _) where containerRoles.contains(element.role):
            continue
        case .control(let element, _) where element.role == "AXHeading":
            if element.label != last {
                lines.append("# " + element.label)
                heading = lines.count - 1
            }
            last = element.label
        case .control(let element, _) where element.role == "AXCell" && element.label == last:
            continue
        case .control(let element, let value):
            if let line = heading, element.label == last { lines.remove(at: line) }
            heading = nil
            var line = "- \(tag(id(element)))\(roleWords(element.role)) \u{201C}\(element.label)\u{201D}"
            if let value { line += ": \u{201C}\(value)\u{201D}" }
            if let on = element.on { line += on ? " (on)" : " (off)" }
            if !element.enabled { line += " (unavailable)" }
            // Large enough to draw in: for that its shape matters.
            if let frame, let shown = visibleFrame(of: element, window: frame), shown.width >= 200, shown.height >= 150 {
                line += " (\(Int(shown.width)) \u{D7} \(Int(shown.height)) points)"
            }
            lines.append(line)
            last = element.label
        }
    }
    return lines
}

/// The lines with every word of `phrase`, each with the two before and after.
func lines(_ lines: [String], about phrase: String) -> [String] {
    let options: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive]
    let wanted = phrase.split(whereSeparator: \.isWhitespace)
    let hits = lines.indices.filter { index in
        !wanted.isEmpty && wanted.allSatisfy { lines[index].range(of: $0, options: options) != nil }
    }
    var out: [String] = []
    var next = 0
    for hit in hits {
        let from = max(next, hit - 2), to = min(lines.count, hit + 3)
        guard from < to else { continue }
        if !out.isEmpty, from > next { out.append("\u{2026}") }
        out += lines[from..<to]
        next = to
    }
    return out
}

/// A window as an agent reads it; with `find`, only the parts about that and
/// the commands of closed menus that say it. `notes` come first.
public func agentListing(
    app: String, window: String?, reading: WindowReading, find: String? = nil, isLoading: Bool = false,
    notes: [String] = [], menuCommands: [Element] = [], frame: CGRect? = nil, id: (Element) -> String? = { _ in nil }
) -> String {
    var out = notes + ["App: \(app)"]
    if let window { out.append("Window: \(window)") }
    if isLoading { out.append("The page is still loading: this may be the old page or a part of the new one.") }
    let all = listingLines(reading.items, frame: frame, id: id)
    let partial = "The window has more than Glider read. Scroll or open a part of it to see the rest."
    if let find = find?.trimmingCharacters(in: .whitespacesAndNewlines), !find.isEmpty {
        let found = lines(all, about: find)
        out.append(found.isEmpty
            ? "Nothing in this window says \u{201C}\(find.prefix(100))\u{201D}."
            : "Around \u{201C}\(find.prefix(100))\u{201D}:")
        append(found, hint: "Look for something more exact to see them.")
        let commands = menuCommands.filter { !lines([$0.shownName], about: find).isEmpty }
        if !commands.isEmpty {
            out.append("In the menus:")
            append(
                commands.map { "- \(tag(id($0)))menu command \u{201C}\($0.shownName)\u{201D}" },
                hint: "Look for something more exact to see them."
            )
        }
        if reading.isPartial { out.append(partial) }
        return out.joined(separator: "\n")
    }
    let menus = reading.items.compactMap { item -> String? in
        if case .control(let element, _) = item, element.role == "AXMenuBarItem" { tag(id(element)) + element.label } else { nil }
    }
    if !menus.isEmpty { out.append("Menus: " + menus.joined(separator: ", ")) }
    out.append(all.isEmpty ? "The window shows no controls and no text." : "Content (controls start with a dash):")
    append(all, hint: "Call look with `find` to search all of them.")
    if reading.isPartial { out.append(partial) }
    return out.joined(separator: "\n")

    func append(_ lines: [String], hint: String) {
        var length = 0
        for (index, line) in lines.enumerated() {
            guard length + line.count <= maxListing else {
                // One endless line, such as a document, is cut and not left out.
                if index == 0 { out.append(String(line.prefix(maxListing))) }
                let left = lines.count - max(index, 1)
                out.append(left > 0 ? "[\(left) more lines. \(hint)]" : "[The rest is left out.]")
                return
            }
            out.append(line)
            length += line.count + 1
        }
    }
}

/// "AXPopUpButton" as "pop up button".
func roleWords(_ role: String) -> String {
    var words = ""
    for character in role.hasPrefix("AX") ? role.dropFirst(2) : role[...] {
        if character.isUppercase, !words.isEmpty { words.append(" ") }
        words.append(character.lowercased())
    }
    return words
}
