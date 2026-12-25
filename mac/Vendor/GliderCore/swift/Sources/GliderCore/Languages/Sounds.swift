import Foundation

// ---------------------------------------------------------------------------
// The same name in two alphabets: "어사이드" is Aside
//
// Vowels hardly survive the way into another alphabet, consonants do. A name
// becomes the row of its consonants in classes that languages do not keep
// apart in loanwords (b, p, f and v are one), with "." for a vowel it starts
// with: ".ST".
// ---------------------------------------------------------------------------

/// How a name in Latin letters may sound: "c" is a k or an s, an "r" may be
/// silent. Empty when the name has letters of another alphabet or digits.
func latinSounds(_ name: String) -> Set<String> {
    let letters = Array(name.lowercased().filter { $0.isLetter || $0.isNumber })
    guard let first = letters.first, letters.count <= 24, letters.allSatisfy({ ("a"..."z").contains($0) }) else { return [] }
    var results: Set<String> = ["aeiouwy".contains(first) ? "." : ""]
    var index = 0
    func next(_ offset: Int = 1) -> Character? { index + offset < letters.count ? letters[index + offset] : nil }
    while index < letters.count {
        var length = 1
        let sounds: [String]
        switch letters[index] {
        case "c" where next() == "h": (sounds, length) = (["J", "K"], 2)
        case "c" where next() == "k": (sounds, length) = (["K"], 2)
        case "c" where next().map("eiy".contains) == true: sounds = ["S"]
        case "s" where next() == "h": (sounds, length) = (["S"], 2)
        case "p" where next() == "h": (sounds, length) = (["P"], 2)
        case "t" where next() == "h": (sounds, length) = (["S", "T"], 2)
        case "g" where next() == "h": (sounds, length) = (index == 0 ? ["K"] : ["", "K"], 2)
        // "Notion"
        case "t" where next() == "i" && next(2) == "o": sounds = ["S"]
        case "g" where next().map("eiy".contains) == true: sounds = ["K", "J"]
        case "c", "k", "q", "g": sounds = ["K"]
        case "b", "p", "f", "v": sounds = ["P"]
        case "d", "t": sounds = ["T"]
        // "browser", "Parallels"
        case "s" where index > 0 && next().map("aeiouy".contains) != false: sounds = ["S", "J"]
        case "s": sounds = ["S"]
        case "z": sounds = ["J", "S"]
        case "j": sounds = ["J"]
        case "x": sounds = index == 0 ? ["S", "J"] : ["KS"]
        case "l": sounds = ["L"]
        case "r": sounds = next().map("aeiouy".contains) == true ? ["L"] : ["L", ""]
        case "m": sounds = ["M"]
        case "n" where next() == "g": (sounds, length) = (["N", "NK"], 2)
        case "n": sounds = ["N"]
        case "h": sounds = next().map("aeiouy".contains) == true ? ["H"] : [""]
        default: sounds = [""]
        }
        // "ll", "tt" are one sound.
        while index + length < letters.count, letters[index + length] == letters[index + length - 1],
            !"aeiou".contains(letters[index + length]) { length += 1 }
        results = Set(results.flatMap { start in sounds.map { start + $0 } })
        index += length
    }
    return results
}

/// True when `said` reads `word` out, character by character: "티쓰리" and
/// "티3" are T3.
func spellsOut(_ said: Substring, _ word: Substring) -> Bool {
    guard let character = word.first else { return said.isEmpty }
    let forms = Language.all.flatMap { $0.spelledOut[character] ?? [] } + [String(character)]
    return forms.contains { said.hasPrefix($0) && spellsOut(said.dropFirst($0.count), word.dropFirst()) }
}

/// How a name in Hangul sounds; nil when there is anything else in it.
func hangulSounds(_ name: String) -> String? {
    let initials = ["K", "K", "N", "T", "T", "L", "M", "P", "P", "S", "S", "", "J", "J", "J", "K", "T", "P", "H"]
    // As they are pronounced at the end of a syllable: ㅅ is a t ("봇").
    let finals = [
        "", "K", "K", "K", "N", "N", "N", "T", "L", "L", "L", "L", "L", "L", "L", "L", "M", "P", "P", "T", "T", "N",
        "T", "T", "K", "T", "P", "T",
    ]
    var result = ""
    var before = ""
    for (index, scalar) in name.precomposedStringWithCanonicalMapping.unicodeScalars.filter({ $0 != " " }).enumerated() {
        guard (0xAC00...0xD7A3).contains(scalar.value) else { return nil }
        let syllable = Int(scalar.value - 0xAC00)
        let initial = initials[syllable / 588], final = finals[syllable % 28]
        if index == 0, initial.isEmpty { result = "." }
        // The l of "텔레" is written twice and said once.
        if !(initial == "L" && before == "L") { result += initial }
        result += final
        before = final
    }
    return result.isEmpty ? nil : result
}
