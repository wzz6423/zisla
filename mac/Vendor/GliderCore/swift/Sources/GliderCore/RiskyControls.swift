import Foundation

// ---------------------------------------------------------------------------
// RiskyControls: names of controls that spend, publish, delete or shut down
//
// The acts of a language are looked for in requests too, so they hold only
// words that are risky wherever they stand. The names here are read on a
// control alone: "Merge" can be a word of any sentence, "Merge pull request"
// on a button is not. The words are in Languages.
// ---------------------------------------------------------------------------

private let actingRoles: Set<String> = ["AXButton", "AXMenuItem", "AXLink"]

/// True for a control whose name says that a click cannot be taken back.
public func isRiskyControl(_ element: Element) -> Bool {
    actingRoles.contains(element.role) && isRiskyName(NormalizedText(element.label), isLink: element.role == "AXLink")
}

/// The same for a place found by looking: `target` is how the request
/// describes it, such as "the green Deploy button".
func isRiskyTarget(_ target: String) -> Bool {
    var name = NormalizedText(target).value.split(separator: " ")
    while let first = name.first, ["the", "a", "an", "this", "that"].contains(first) { name.removeFirst() }
    let isButton = name.last.map { ["button", "link"].contains($0) } ?? false
    while let last = name.last, ["button", "link", "icon"].contains(last) { name.removeLast() }
    // A color or a place can come before the name of a button. Without that
    // word it may be a thing: "the red book".
    return name.indices.prefix(isButton ? name.count : 1).contains { isRiskyName(NormalizedText(name[$0...].joined(separator: " ")), isLink: false) }
}

private func isRiskyName(_ name: NormalizedText, isLink: Bool) -> Bool {
    // Longer names are titles of rows and cards, not what a button does.
    guard name.value.split(separator: " ").count <= 6 else { return false }
    return (Language.all.map(\.safety.controls) + otherControls.values).contains { list in
        var list = list
        if isLink { list.openings = [] }
        return list.matches(name)
    }
}
