import ApplicationServices
import AppKit
import SkyfallLiteRT

// ---------------------------------------------------------------------------
// AX walk (mirror of `ax.rs`: live walk via the AX C API)
//
// Attributes are read in one round trip per element. A hung app cannot stall
// the walk: the system-wide messaging timeout is 0.25 s. Password fields
// never contribute their value.
// ---------------------------------------------------------------------------

public struct LiveTree {
    /// The frontmost app as named by NSWorkspace; nil when it could not be
    /// named and the walk fell back to the system-wide focused application.
    public var app: (name: String, pid: Int32)?
    public var elements: [Element]
    public var walkMs: Double
    /// The first web area walked: its load state says whether a page is
    /// still arriving.
    public var webArea: AXRef? = nil
}

/// One raw element as read from the AX API, before filtering.
struct RawElement {
    var role: String
    var subrole: String?
    var label: String
    var enabled: Bool?
    var position: (x: Double, y: Double)?
    var size: (width: Double, height: Double)?
    var on: Bool?
}

/// Deduplication key for walked elements. A Hashable struct is much cheaper
/// than building a string for every element in large trees.
private struct ElementKey: Hashable {
    let role: String
    let x: Double
    let y: Double
    let width: Double
    let height: Double
    let label: String

    init(from raw: RawElement) {
        self.role = raw.role
        self.x = raw.position?.x ?? 0
        self.y = raw.position?.y ?? 0
        self.width = raw.size?.width ?? 0
        self.height = raw.size?.height ?? 0
        self.label = raw.label
    }
}

/// Maximum time an Accessibility request may wait for an unresponsive app.
public let axMessagingTimeout: Float = 0.25

private let axTimeoutOnce: Void = {
    _ = AXUIElementSetMessagingTimeout(AXUIElementCreateSystemWide(), axMessagingTimeout)
}()

/// Copy one AX attribute; nil value when unreadable. Swift's importer takes
/// ownership of the +1 copy through the out parameter (no manual releases).
func axCopyAttribute(_ element: AXUIElement, _ attribute: String) -> (CFTypeRef?, Int32) {
    var value: CFTypeRef?
    let error = AXUIElementCopyAttributeValue(element, attribute as CFString, &value)
    return (value, error.rawValue)
}

/// Several attributes in one round trip. Missing attributes are omitted.
func axCopyAttributes(_ element: AXUIElement, _ names: [String]) -> [String: CFTypeRef] {
    var out: CFArray?
    let error = AXUIElementCopyMultipleAttributeValues(
        element, names as CFArray, AXCopyMultipleAttributeOptions(), &out
    )
    guard error == .success, let values = out as? [CFTypeRef], values.count == names.count else {
        var fallback: [String: CFTypeRef] = [:]
        for name in names {
            let (value, code) = axCopyAttribute(element, name)
            if code == 0, let value { fallback[name] = value }
        }
        return fallback
    }
    var result: [String: CFTypeRef] = [:]
    for (name, value) in zip(names, values) {
        if CFGetTypeID(value) == AXValueGetTypeID(), AXValueGetType(value as! AXValue) == .axError {
            continue
        }
        if CFGetTypeID(value) == CFNullGetTypeID() { continue }
        result[name] = value
    }
    return result
}

func cfToString(_ value: CFTypeRef?) -> String? {
    guard let value, CFGetTypeID(value) == CFStringGetTypeID() else { return nil }
    return (value as! CFString) as String
}

func cfToBool(_ value: CFTypeRef?) -> Bool? {
    guard let value else { return nil }
    return (value as! NSNumber).boolValue
}

func axPoint(_ value: CFTypeRef?) -> (Double, Double)? {
    guard let value, CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
    let axValue = value as! AXValue
    guard AXValueGetType(axValue) == .cgPoint else { return nil }
    var point = CGPoint.zero
    guard AXValueGetValue(axValue, .cgPoint, &point) else { return nil }
    return (Double(point.x), Double(point.y))
}

func axSize(_ value: CFTypeRef?) -> (Double, Double)? {
    guard let value, CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
    let axValue = value as! AXValue
    guard AXValueGetType(axValue) == .cgSize else { return nil }
    var size = CGSize.zero
    guard AXValueGetValue(axValue, .cgSize, &size) else { return nil }
    return (Double(size.width), Double(size.height))
}

/// The elements whose AXValue is their label when nothing else names them.
private let textRoles: Set<String> = ["AXTextField", "AXTextArea"]

private let walkAttributes = [
    "AXRole", "AXSubrole", "AXTitle", "AXDescription", "AXPlaceholderValue",
    "AXValue", "AXHelp", "AXEnabled", "AXPosition", "AXSize",
]

/// The first of `attributes` whose string value is non-empty after trimming.
private func firstLabel(_ attrs: [String: CFTypeRef], _ attributes: [String]) -> String? {
    for attribute in attributes {
        if let text = cfToString(attrs[attribute]),
            !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return text
        }
    }
    return nil
}

/// Read one element's attributes; nil when it has no role, no label, or no
/// frame (matching `ax::read_element`).
func readElement(_ element: AXUIElement) -> RawElement? {
    readElement(attrs: axCopyAttributes(element, walkAttributes))
}

/// Read one element from an already-fetched attribute dictionary; nil when it
/// has no role, no label, or no frame (matching `ax::read_element`).
func readElement(attrs: [String: CFTypeRef]) -> RawElement? {
    guard let role = cfToString(attrs["AXRole"]) else { return nil }
    let subrole = cfToString(attrs["AXSubrole"])
    let secure = isSecureField(role: role, subrole: subrole)

    let isText = textRoles.contains(role) || subrole == "AXSearchField"
    var label = firstLabel(attrs, ["AXTitle", "AXDescription", "AXPlaceholderValue"])
    // Password fields never contribute their value, even when the role is
    // AXTextField with a secure subrole.
    if label == nil, isText, !secure { label = firstLabel(attrs, ["AXValue"]) }
    if label == nil { label = firstLabel(attrs, ["AXHelp"]) }
    if label == nil, secure { label = "Password" }
    guard let label else { return nil }

    let enabled = cfToBool(attrs["AXEnabled"])
    let position = axPoint(attrs["AXPosition"])
    let size = axSize(attrs["AXSize"])
    guard position != nil, let size else { return nil }
    // A zero-sized element is not on screen — the items of a closed menu
    // report 0×0 at the screen's bottom-left corner. As a target it would
    // compete with real controls on label alone, and clicking its center
    // clicks the screen corner.
    guard size.0 > 0, size.1 > 0 else { return nil }

    return RawElement(
        role: role, subrole: subrole, label: cleanLabel(label),
        enabled: enabled, position: position, size: size,
        on: switchState(role: role, subrole: subrole, value: attrs["AXValue"])
    )
}

/// Whether a switch, check box or radio button is on. Tabs report the same
/// roles; "mixed" is neither.
private func switchState(role: String, subrole: String?, value: CFTypeRef?) -> Bool? {
    guard ["AXCheckBox", "AXSwitch", "AXRadioButton"].contains(role),
        subrole != "AXSegment", subrole != "AXTabButton",
        let value, CFGetTypeID(value) == CFNumberGetTypeID() || CFGetTypeID(value) == CFBooleanGetTypeID()
    else { return nil }
    switch (value as! NSNumber).intValue {
    case 0: return false
    case 1: return true
    default: return nil
    }
}

/// The text that names a control without a label of its own: the one that
/// starts on the control's line, to its left.
func lineLabel(
    of frame: (x: Double, y: Double, height: Double),
    texts: [(text: String, x: Double, y: Double, height: Double)]
) -> String? {
    texts.filter { $0.x < frame.x && abs($0.y - frame.y) <= max(6, frame.height / 2) }
        .min { abs($0.y - frame.y) < abs($1.y - frame.y) }?.text
}

/// A switch in a settings form. System Settings gives its switches no label:
/// the name is a text of its own, drawn before the switch.
private func formSwitch(
    _ element: AXUIElement, attrs: [String: CFTypeRef], before siblings: ArraySlice<AXUIElement>
) -> RawElement? {
    let role = cfToString(attrs["AXRole"]) ?? "", subrole = cfToString(attrs["AXSubrole"])
    guard let on = switchState(role: role, subrole: subrole, value: attrs["AXValue"]),
        let position = axPoint(attrs["AXPosition"]), let size = axSize(attrs["AXSize"]),
        size.0 > 0, size.1 > 0
    else { return nil }
    let texts = siblings.suffix(4).compactMap { sibling -> (text: String, x: Double, y: Double, height: Double)? in
        let attrs = axCopyAttributes(sibling, ["AXRole", "AXValue", "AXPosition", "AXSize"])
        guard cfToString(attrs["AXRole"]) == "AXStaticText", let text = firstLabel(attrs, ["AXValue"]),
            let origin = axPoint(attrs["AXPosition"]), let size = axSize(attrs["AXSize"])
        else { return nil }
        return (text, origin.0, origin.1, size.1)
    }
    guard let label = lineLabel(of: (position.0, position.1, size.1), texts: texts) else { return nil }
    return RawElement(
        role: role, subrole: subrole, label: cleanLabel(label), enabled: cfToBool(attrs["AXEnabled"]),
        position: position, size: size, on: on
    )
}

/// Where a scroll area can still go. macOS has the vertical bar only while
/// the content is longer than the area.
private func scrollArea(_ element: AXUIElement) -> ScrollArea? {
    let attrs = axCopyAttributes(element, ["AXVerticalScrollBar", "AXPosition", "AXSize"])
    guard let bar = attrs["AXVerticalScrollBar"].flatMap(axElement(of:)),
        let position = axPoint(attrs["AXPosition"]), let size = axSize(attrs["AXSize"]),
        let value = axCopyAttribute(bar, "AXValue").0, CFGetTypeID(value) == CFNumberGetTypeID()
    else { return nil }
    let at = (value as! NSNumber).doubleValue
    return ScrollArea(
        x: position.0, y: position.1, width: size.0, height: size.1, above: at > 0.005, below: at < 0.995
    )
}

/// A list row's own text. AppKit rows and their cells carry no label, only
/// the static texts inside do, and those are not actionable by themselves:
/// without this a standard list has no clickable rows. The first two texts
/// name the row; the few reads allowed keep a long list inside the budget.
func rowElement(_ row: AXUIElement) -> RawElement? {
    let frame = axCopyAttributes(row, ["AXPosition", "AXSize"])
    guard let position = axPoint(frame["AXPosition"]), let size = axSize(frame["AXSize"]),
        size.0 > 0, size.1 > 0
    else { return nil }
    var texts: [String] = []
    var pending = [row]
    var reads = 0
    while !pending.isEmpty, texts.count < 2, reads < 8 {
        let element = pending.removeFirst()
        reads += 1
        let attrs = axCopyAttributes(element, ["AXRole", "AXValue", "AXChildren"])
        if cfToString(attrs["AXRole"]) == "AXStaticText" {
            if let text = firstLabel(attrs, ["AXValue"]) { texts.append(text) }
        } else if let children = attrs["AXChildren"] {
            pending += cfArrayElements(children).compactMap(axElement(of:))
        }
    }
    guard !texts.isEmpty else { return nil }
    return RawElement(
        role: "AXRow", subrole: nil, label: String(cleanLabel(texts.joined(separator: ", ")).prefix(80)),
        enabled: true, position: position, size: size
    )
}

/// The elements of a CFArray as CFTypeRefs (empty when not an array).
func cfArrayElements(_ value: CFTypeRef) -> [CFTypeRef] {
    guard CFGetTypeID(value) == CFArrayGetTypeID() else { return [] }
    let array = value as! CFArray
    var out: [CFTypeRef] = []
    for index in 0..<CFArrayGetCount(array) {
        out.append(unsafeBitCast(CFArrayGetValueAtIndex(array, index), to: CFTypeRef.self))
    }
    return out
}

/// Cast a CF value to an AXUIElement when it really is one.
func axElement(of value: CFTypeRef) -> AXUIElement? {
    guard CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
    return unsafeDowncast(value, to: AXUIElement.self)
}

/// Roles that are usually not actionable on their own — skip reading their
/// attributes beyond the role to save round trips, unless the element
/// supports AXPress (`pressableCheckRoles`).
private let nonActionableRoles: Set<String> = [
    "AXStaticText", "AXImage", "AXGroup", "AXSplitter", "AXSeparator",
    "AXUnknown", "AXLayoutArea", "AXLayoutItem",
]

/// Usually-inert roles some apps make pressable: Calendar's events are
/// AXStaticText with AXPress. One action-name read per element decides.
private let pressableCheckRoles: Set<String> = ["AXStaticText", "AXImage", "AXGroup"]

/// True when the element lists AXPress among its actions.
func supportsPress(_ element: AXUIElement) -> Bool {
    var names: CFArray?
    guard AXUIElementCopyActionNames(element, &names) == .success,
        let actions = names as? [String]
    else { return false }
    return actions.contains("AXPress")
}

/// Roles a dialog can have. Only a sheet always is one; a window or a group of
/// a web page says so in its subrole.
private let dialogRoles: Set<String> = ["AXSheet", "AXWindow", "AXGroup"]
private let dialogSubroles: Set<String> = [
    "AXDialog", "AXSystemDialog", "AXApplicationDialog", "AXApplicationAlertDialog",
]
/// What a dialog holds besides its message: the files of a save panel, or
/// what someone wrote.
private let dialogContentRoles: Set<String> = [
    "AXTable", "AXOutline", "AXList", "AXBrowser", "AXTextArea", "AXTextField", "AXComboBox", "AXMenu",
]

/// The title and message of a dialog; nil when `element` is not one.
private func dialogText(
    _ element: AXUIElement, role: String, subrole knownSubrole: String? = nil, subroleKnown: Bool = false
) -> String? {
    if role != "AXSheet" {
        let subrole = subroleKnown ? knownSubrole : cfToString(axCopyAttribute(element, "AXSubrole").0)
        guard let subrole, dialogSubroles.contains(subrole)
        else { return nil }
    }
    var texts: [String] = []
    var pending = [element]
    var reads = 0
    while !pending.isEmpty, reads < 60 {
        let next = pending.removeFirst()
        reads += 1
        let attrs = axCopyAttributes(next, ["AXRole", "AXTitle", "AXValue", "AXDescription", "AXChildren"])
        let nextRole = cfToString(attrs["AXRole"]) ?? ""
        if nextRole == "AXStaticText" || nextRole == "AXHeading" || reads == 1 {
            if let text = firstLabel(attrs, ["AXValue", "AXTitle", "AXDescription"]) { texts.append(text) }
        }
        if !dialogContentRoles.contains(nextRole), let children = attrs["AXChildren"] {
            pending += cfArrayElements(children).compactMap(axElement(of:))
        }
    }
    return String(texts.joined(separator: " ").prefix(600))
}

/// What the dialog in front says; nil when none is open.
public func openDialogText(pid: pid_t? = nil) -> String? {
    guard AXIsProcessTrusted(), let pid = pid ?? NSWorkspace.shared.frontmostApplication?.processIdentifier
    else { return nil }
    let app = AXUIElementCreateApplication(pid)
    AXUIElementSetMessagingTimeout(app, axMessagingTimeout)
    // From the focused control outwards: a page's dialog is inside a window
    // that is none.
    var next = axCopyAttribute(app, "AXFocusedUIElement").0.flatMap(axElement(of:))
        ?? axCopyAttribute(app, "AXFocusedWindow").0.flatMap(axElement(of:))
    for _ in 0..<40 {
        guard let element = next else { return nil }
        let role = cfToString(axCopyAttribute(element, "AXRole").0) ?? ""
        if dialogRoles.contains(role), let text = dialogText(element, role: role) { return text }
        if role == "AXWindow" {
            // The focus can stay on the window under its sheet.
            let children = axCopyAttribute(element, "AXChildren").0.map(cfArrayElements) ?? []
            return children.lazy.compactMap(axElement(of:))
                .first { cfToString(axCopyAttribute($0, "AXRole").0) == "AXSheet" }
                .flatMap { dialogText($0, role: "AXSheet") }
        }
        next = axCopyAttribute(element, "AXParent").0.flatMap(axElement(of:))
    }
    return nil
}

/// Depth-first walk state, mirroring `ax::Walk`.
private final class Walk {
    var elements: [Element] = []
    var seen: Set<ElementKey> = []
    var budgetExpired = false
    var webArea: AXRef?
    var walkStartedMs: UInt64 = 0
    /// The scroll area being walked, when part of it is out of view.
    private var area: ScrollArea?
    /// The text of the dialog being walked.
    private var dialog: String?

    func walk(
        _ element: AXUIElement, _ depth: Int, before siblings: ArraySlice<AXUIElement> = [],
        prefetchedAttrs: [String: CFTypeRef]? = nil
    ) {
        if budgetExpired || elements.count >= maxElements || depth > maxDepth { return }

        // Batch all walk attributes in a single AX IPC round trip per node
        // (reusing prefetched attributes for reordered AXWindow children).
        let attrs = prefetchedAttrs ?? axCopyAttributes(element, walkAttributes)
        let role = cfToString(attrs["AXRole"])
        let subrole = cfToString(attrs["AXSubrole"])
        let size = axSize(attrs["AXSize"])
        let outerArea = area
        let outerDialog = dialog
        defer { (area, dialog) = (outerArea, outerDialog) }
        if let role, dialogRoles.contains(role),
            let text = dialogText(element, role: role, subrole: subrole, subroleKnown: true) {
            dialog = text
        }
        if role == "AXScrollArea" { area = scrollArea(element) ?? outerArea }
        if role == "AXWebArea", webArea == nil { webArea = AXRef(element) }
        if let role, nonActionableRoles.contains(role) {
            // Skip AXUIElementCopyActionNames on pure containers and on
            // pressable-check nodes that lack a label or positive frame.
            if pressableCheckRoles.contains(role), let raw = readElement(attrs: attrs), supportsPress(element) {
                if append(raw, element: element) { return }
            }
            walkChildren(element, depth: depth, role: role, size: size)
            return
        }

        let raw = readElement(attrs: attrs) ?? (role == "AXRow" ? rowElement(element) : nil)
            ?? (role == "AXCheckBox" || role == "AXSwitch" ? formSwitch(element, attrs: attrs, before: siblings) : nil)
        if let raw, append(raw, element: element) { return }

        walkChildren(element, depth: depth, role: role, size: size)
    }

    /// Record a raw element if unseen; returns `true` when `maxElements` is reached.
    private func append(_ raw: RawElement, element: AXUIElement) -> Bool {
        let key = ElementKey(from: raw)
        guard !seen.contains(key) else { return false }
        seen.insert(key)
        let ids = elementIds()
        let id = elements.count < maxModelIds
            ? ids[elements.count]
            : String(elements.count)
        var found = Element(
            id: id,
            role: raw.role,
            label: raw.label,
            x: raw.position?.x ?? 0,
            y: raw.position?.y ?? 0,
            width: raw.size?.width ?? 0,
            height: raw.size?.height ?? 0,
            enabled: raw.enabled ?? true,
            ref: AXRef(element)
        )
        found.on = raw.on
        found.area = area
        found.dialog = dialog
        elements.append(found)
        return elements.count >= maxElements
    }

    private struct WalkChild {
        let element: AXUIElement
        let prefetchedAttrs: [String: CFTypeRef]?
    }

    private func walkChildren(_ element: AXUIElement, depth: Int, role: String?, size: (Double, Double)?) {
        if DispatchTime.now().uptimeNanoseconds / 1_000_000 >= Int64(walkStartedMs) + Int64(walkBudgetMs) {
            budgetExpired = true
            return
        }
        let all = children(of: element, role: role, size: size)
        let refs = all.map(\.element)
        for (index, child) in all.enumerated() {
            walk(child.element, depth + 1, before: refs[..<index], prefetchedAttrs: child.prefetchedAttrs)
        }
    }

    /// The children worth walking. Three cases keep a slow app's walk inside
    /// the budget (Mail exposes every row of a 2,778-message list, ~19,000
    /// nodes at ~1.5 ms each, and the depth-first walk never reached the
    /// toolbar's Compose button):
    /// - a table or outline contributes its visible rows only;
    /// - a closed menu (0×0) contributes nothing - its items are off screen;
    /// - a window walks its toolbar first, so the main commands survive any
    ///   budget the content exhausts.
    private func children(of element: AXUIElement, role: String?, size: (Double, Double)?) -> [WalkChild] {
        if role == "AXMenu", let size = size ?? axSize(axCopyAttribute(element, "AXSize").0),
            size.0 <= 0 || size.1 <= 0 {
            return []
        }
        if role == "AXTable" || role == "AXOutline" {
            let (rowsValue, rowsCode) = axCopyAttribute(element, "AXVisibleRows")
            if rowsCode == 0, let rowsValue {
                let rows = cfArrayElements(rowsValue).compactMap(axElement(of:))
                if !rows.isEmpty { return rows.map { WalkChild(element: $0, prefetchedAttrs: nil) } }
            }
        }
        let (childrenValue, childrenCode) = axCopyAttribute(element, "AXChildren")
        guard childrenCode == 0, let childrenValue else { return [] }
        var children = cfArrayElements(childrenValue).compactMap(axElement(of:))
        if children.isEmpty, let single = axElement(of: childrenValue) { children = [single] }
        if role == "AXWindow" {
            let tagged = children.map { child in
                WalkChild(element: child, prefetchedAttrs: axCopyAttributes(child, walkAttributes))
            }
            let toolbars = tagged.filter { cfToString($0.prefetchedAttrs?["AXRole"]) == "AXToolbar" }
            if !toolbars.isEmpty {
                let rest = tagged.filter { cfToString($0.prefetchedAttrs?["AXRole"]) != "AXToolbar" }
                return toolbars + rest
            }
            return tagged
        }
        return children.map { WalkChild(element: $0, prefetchedAttrs: nil) }
    }
}

/// True while a web area reports that its page has not finished loading.
/// Unreadable or gone (the page was replaced) counts as not loading.
func webAreaIsLoading(_ ref: AXRef) -> Bool {
    let (value, code) = axCopyAttribute(ref.element, "AXLoaded")
    guard code == 0, let value, CFGetTypeID(value) == CFBooleanGetTypeID() else { return false }
    return cfToBool(value) == false
}

/// The frontmost UI app via NSWorkspace, without the system-wide AX element.
private func frontmostApp() -> (name: String, pid: Int32)? {
    guard let app = NSWorkspace.shared.frontmostApplication else { return nil }
    return (app.localizedName ?? "unknown", Int32(app.processIdentifier))
}

/// Walk the frontmost application's focused window (falling back to its first
/// window) plus the menu bar's top-level items. `excludePid` skips the walk
/// when the resolved frontmost application is that pid (the GUI overlay's own
/// pid, so Skyfall never walks its own panels). When the frontmost app is the
/// excluded one — Skyfall's own window is frontmost, as during the onboarding
/// practice request — the walk falls back to `frontPid`, the target the
/// request's chip resolved, instead of failing. A given `frontPid` is always
/// the app that is walked: whoever is in front by now is not what was asked.
public func liveTree(excludePid: Int32? = nil, frontPid: pid_t? = nil) throws -> LiveTree {
    _ = axTimeoutOnce
    let started = DispatchTime.now().uptimeNanoseconds
    guard AXIsProcessTrusted() else {
        throw SkyfallError("Accessibility permission required: System Settings > Privacy & Security > \(AccessibilityAccess.paneName)")
    }
    // NSWorkspace names the frontmost app without the system-wide element;
    // the system-wide focused application is the fallback.
    var front = frontmostApp()
    if let frontPid, frontPid > 0, frontPid != excludePid, frontPid != front?.pid,
        let app = NSRunningApplication(processIdentifier: frontPid) {
        front = (app.localizedName ?? "unknown", Int32(frontPid))
    }
    var frontExcluded = false
    if let excludePid, front?.pid == excludePid { front = nil; frontExcluded = true }
    let appRef: AXUIElement
    var appName = front
    if let front {
        appRef = AXUIElementCreateApplication(front.pid)
    } else if frontExcluded, let frontPid, frontPid != excludePid {
        appRef = AXUIElementCreateApplication(frontPid)
        appName = NSRunningApplication(processIdentifier: frontPid).map {
            ($0.localizedName ?? "unknown", Int32(frontPid))
        }
    } else {
        let systemWide = AXUIElementCreateSystemWide()
        let (focusedValue, focusedCode) = axCopyAttribute(systemWide, "AXFocusedApplication")
        guard focusedCode == 0 else {
            throw SkyfallError(
                "could not read AXFocusedApplication (AXError \(focusedCode)); is a UI app frontmost?"
            )
        }
        guard let focusedValue, let focusedApp = axElement(of: focusedValue) else {
            throw SkyfallError("could not read AXFocusedApplication; the frontmost app has none")
        }
        if let excludePid {
            var focusedPid: pid_t = 0
            if AXUIElementGetPid(focusedApp, &focusedPid) == .success, focusedPid == excludePid {
                throw SkyfallError("the frontmost application is excluded (pid \(excludePid))")
            }
        }
        appRef = focusedApp
    }
    AXUIElementSetMessagingTimeout(appRef, axMessagingTimeout)

    var window: AXUIElement?
    let (windowValue, windowCode) = axCopyAttribute(appRef, "AXFocusedWindow")
    if windowCode == 0, let windowValue, let windowElement = axElement(of: windowValue) {
        window = windowElement
    }
    if window == nil {
        let (windowsValue, windowsCode) = axCopyAttribute(appRef, "AXWindows")
        if windowsCode == 0, let windowsValue {
            for child in cfArrayElements(windowsValue) {
                if let el = axElement(of: child) { window = el; break }
            }
        }
    }

    // A frontmost app without a window still contributes its menu bar.
    func walkWindow() -> Walk {
        let walk = Walk()
        walk.walkStartedMs = DispatchTime.now().uptimeNanoseconds / 1_000_000
        if let window { walk.walk(window, 0) }
        return walk
    }
    var walk = walkWindow()
    if window != nil, walk.webArea == nil, let pid = appName?.pid,
        let deadline = WebAccessibility.shared.wake(pid: pid) {
        walk = WebAccessibility.waitForPage(until: deadline, walk: walkWindow) { ($0.elements.count, $0.webArea != nil) }
    }

    let (menuValue, menuCode) = axCopyAttribute(appRef, "AXMenuBar")
    if menuCode == 0, let menuValue, let menuBar = axElement(of: menuValue) {
        let (itemsValue, itemsCode) = axCopyAttribute(menuBar, "AXChildren")
        if itemsCode == 0, let itemsValue {
            for item in cfArrayElements(itemsValue) {
                if let item = axElement(of: item) { walk.walk(item, 0) }
            }
        }
    }

    let elapsed = Double(DispatchTime.now().uptimeNanoseconds - started) / 1_000_000
    return LiveTree(app: appName, elements: walk.elements, walkMs: elapsed, webArea: walk.webArea)
}
