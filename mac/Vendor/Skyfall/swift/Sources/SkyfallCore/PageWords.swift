import Foundation

// ---------------------------------------------------------------------------
// PageWords: find a spoken phrase in the current window's accessibility text
//
// Only letters and digits count, so a model or a transcript that drops
// spaces, quotes, or dashes can still land on the right passage.
// ---------------------------------------------------------------------------

public struct PageHit: Sendable {
    public var element: Element
    public var text: String

    public init(element: Element, text: String) {
        self.element = element
        self.text = text
    }
}

public enum PageWords {
    public static let shortest = 4

    /// Letters and digits of `text`, lowercased.
    public static func letters(of text: String) -> String {
        var out = ""
        for scalar in text.unicodeScalars {
            if scalar.isASCII {
                let v = scalar.value
                if (48...57).contains(v) || (97...122).contains(v) {
                    out.unicodeScalars.append(scalar)
                } else if (65...90).contains(v) {
                    out.unicodeScalars.append(UnicodeScalar(v + 32)!)
                }
            } else if scalar.properties.isAlphabetic || scalar.properties.numericType != nil {
                out += String(scalar).precomposedStringWithCompatibilityMapping.lowercased()
            }
        }
        return out
    }

    /// Elements whose labels contain `phrase`, in tree order.
    public static func hits(of phrase: String, in elements: [Element]) -> [PageHit] {
        let needle = letters(of: phrase)
        guard needle.count >= shortest else { return [] }
        var found: [PageHit] = []
        for element in elements {
            let hay = letters(of: element.label)
            if hay.contains(needle) {
                found.append(PageHit(element: element, text: element.label))
            }
        }
        if !found.isEmpty { return found }
        // A long phrase with a slip in the middle still matches by its ends.
        guard needle.count >= 44 else { return [] }
        let head = String(needle.prefix(18))
        let tail = String(needle.suffix(18))
        for element in elements {
            let hay = letters(of: element.label)
            if hay.contains(head) && hay.contains(tail) {
                found.append(PageHit(element: element, text: element.label))
            }
        }
        return found
    }
}
