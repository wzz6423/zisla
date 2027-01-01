import ApplicationServices
import Foundation
import GliderLiteRT

// ---------------------------------------------------------------------------
// Elements
// ---------------------------------------------------------------------------

/// The live accessibility element behind a walked `Element`, so an action can
/// address the control itself instead of searching the app for it again.
/// AXUIElement is an immutable, thread-safe CF reference.
public final class AXRef: @unchecked Sendable {
    public let element: AXUIElement

    public init(_ element: AXUIElement) { self.element = element }

    public func isSame(as other: AXRef) -> Bool { CFEqual(element, other.element) }
}

/// The visible part of something that scrolls, and where there is more.
public struct ScrollArea: Sendable, Equatable {
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double
    public var above: Bool
    public var below: Bool

    public init(x: Double, y: Double, width: Double, height: Double, above: Bool, below: Bool) {
        (self.x, self.y, self.width, self.height) = (x, y, width, height)
        (self.above, self.below) = (above, below)
    }
}

/// One accessibility-tree element, as the model prompt and the cascade use it.
///
/// The fields mirror `ax::Element` and its `Serialize` field order.
public struct Element: Sendable {
    public var id: String
    public var role: String
    public var label: String
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double
    public var enabled: Bool
    /// The live element; nil for fixture trees.
    public var ref: AXRef?
    /// What tells this control from others of the same name: the label of the
    /// row it belongs to. Set only when it was needed to choose it.
    public var context: String?
    /// Whether a switch, check box or radio button is on; nil for the rest.
    public var on: Bool?
    /// The scrolled area this element is in, when not all of it shows.
    public var area: ScrollArea?
    /// What the dialog this element is in says, when it is in one.
    public var dialog: String?
    /// The menus that lead to this command of a closed menu. It has no place
    /// on screen: it is pressed, never clicked.
    public var menu: [String]?
    /// Its place in the walk, when a large screen was ranked for a request.
    public var walkIndex: Int?
    /// Found under the mouse and not listed by the walk of the screen: it is
    /// looked up by itself, not in the tree.
    public var isPointed = false

    public init(id: String, role: String, label: String, x: Double, y: Double, width: Double, height: Double, enabled: Bool, ref: AXRef? = nil) {
        self.ref = ref
        self.id = id
        self.role = role
        self.label = label
        self.x = x
        self.y = y
        self.width = width
        self.height = height
        self.enabled = enabled
    }

    /// Click point: center of the element's frame.
    public var center: (x: Double, y: Double) { (x + width / 2, y + height / 2) }

    public var jsonValue: JSONValue {
        .object([
            ("id", .string(id)),
            ("role", .string(role)),
            ("label", .string(label)),
            ("frame", .object([
                ("x", .number(x)), ("y", .number(y)), ("w", .number(width)), ("h", .number(height)),
            ])),
            ("enabled", .bool(enabled)),
        ] + (on.map { [("on", .bool($0))] } ?? []))
    }
}

/// Shared limits with `src/ax.rs`.
public let maxDepth = 30
public let maxElements = 400
public let walkBudgetMs: Double = 400.0
public let labelMaxChars = 80
/// The decide prompt addresses at most this many elements: single-token ids
/// `A`-`Z` then `a`-`z` without `n`.
public let maxModelIds = 51

private enum ElementIDs {
    static let all: [String] = {
        var ids: [String] = []
        ids.reserveCapacity(maxModelIds)
        for code in UInt8(ascii: "A")...UInt8(ascii: "Z") {
            ids.append(String(Unicode.Scalar(code)))
        }
        for code in UInt8(ascii: "a")...UInt8(ascii: "z") {
            let id = String(Unicode.Scalar(code))
            if id == "n" { continue }
            ids.append(id)
        }
        return ids
    }()
}

/// The prompt id alphabet, in order, matching `ax::element_ids`.
public func elementIds() -> [String] {
    ElementIDs.all
}

/// Collapse whitespace and cap a label at `labelMaxChars` chars.
func cleanLabel(_ label: String) -> String {
    var out = ""
    var lastSpace = false
    for character in label {
        if character == " " || character == "\n" || character == "\t" {
            if !out.isEmpty && !lastSpace { out.append(" ") }
            lastSpace = true
        } else {
            out.append(character)
            lastSpace = false
        }
    }
    if out.hasSuffix(" ") { out.removeLast() }
    return String(out.prefix(labelMaxChars))
}

/// The numbered prompt lines for the model, one element per line.
public func toPromptLines(_ elements: [Element]) -> String {
    elements.map { "\($0.id) \($0.role) \"\($0.label)\"" }.joined(separator: "\n")
}

/// Parse a tree file (`role|label|x|y|w|h`, `#` comments, blank lines
/// ignored; ids assigned in order), mirroring `ax::parse_tree_file`.
public func parseTreeFile(_ path: URL) throws -> [Element] {
    let text = try String(contentsOf: path, encoding: .utf8)
    let ids = elementIds()
    var elements: [Element] = []
    for (number, rawLine) in text.split(separator: "\n", omittingEmptySubsequences: false).enumerated() {
        let line = rawLine.trimmingCharacters(in: .whitespaces)
        if line.isEmpty || line.hasPrefix("#") { continue }
        let parts = line.split(separator: "|", omittingEmptySubsequences: false).map(String.init)
        guard parts.count == 6 else {
            throw GliderError("\(path.path):\(number + 1): expected role|label|x|y|w|h, got \"\(line)\"")
        }
        func coordinate(_ index: Int, _ name: String) throws -> Double {
            guard let value = Double(parts[index].trimmingCharacters(in: .whitespaces)) else {
                throw GliderError("bad \(name) on line \(number + 1)")
            }
            return value
        }
        let id = elements.count < ids.count ? ids[elements.count] : "e\(elements.count)"
        elements.append(Element(
            id: id,
            role: parts[0].trimmingCharacters(in: .whitespaces),
            label: parts[1],
            x: try coordinate(2, "x"),
            y: try coordinate(3, "y"),
            width: try coordinate(4, "w"),
            height: try coordinate(5, "h"),
            enabled: true
        ))
    }
    return elements
}
