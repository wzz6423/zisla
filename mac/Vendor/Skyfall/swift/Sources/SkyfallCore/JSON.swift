//! A minimal ordered JSON value: parser, compact and pretty serializers.
//!
//! Mirrors the two shapes the Rust reference produces:
//! - derived `Serialize` structs (decision, bench runs) keep declaration
//!   order,
//! - `json!` macro values (payloads, the ground message) are `BTreeMap`
//!   backed and serialize with sorted keys.

import Foundation

public indirect enum JSONValue: Equatable {
    case string(String)
    case int(Int)
    case number(Double)
    case bool(Bool)
    case null
    case array([JSONValue])
    case object([(String, JSONValue)])
}

extension JSONValue {
    public static func == (lhs: JSONValue, rhs: JSONValue) -> Bool {
        switch (lhs, rhs) {
        case (.string(let a), .string(let b)): return a == b
        case (.int(let a), .int(let b)): return a == b
        case (.number(let a), .number(let b)): return a == b
        case (.bool(let a), .bool(let b)): return a == b
        case (.null, .null): return true
        case (.array(let a), .array(let b)): return a == b
        case (.object(let a), .object(let b)):
            guard a.count == b.count else { return false }
            for (index, pair) in a.enumerated() {
                guard pair.0 == b[index].0, pair.1 == b[index].1 else { return false }
            }
            return true
        default: return false
        }
    }
}

extension JSONValue {
    public var stringValue: String? {
        if case .string(let value) = self { return value }
        return nil
    }

    public var boolValue: Bool? {
        if case .bool(let value) = self { return value }
        return nil
    }

    public var doubleValue: Double? {
        switch self {
        case .number(let value): return value
        case .int(let value): return Double(value)
        default: return nil
        }
    }

    public var intValue: Int? {
        switch self {
        case .int(let value): return value
        case .number(let value) where value == value.rounded(): return Int(value)
        default: return nil
        }
    }

    /// Object member lookup.
    public func get(_ key: String) -> JSONValue? {
        guard case .object(let members) = self else { return nil }
        return members.first { $0.0 == key }?.1
    }

    /// Array element lookup.
    public subscript(index: Int) -> JSONValue? {
        guard case .array(let items) = self, items.indices.contains(index) else { return nil }
        return items[index]
    }

    public var arrayValue: [JSONValue]? {
        if case .array(let items) = self { return items }
        return nil
    }

    public var objectValue: [(String, JSONValue)]? {
        if case .object(let members) = self { return members }
        return nil
    }
}

public enum JSON {
    // ------------------------------------------------------------------
    // Serialization
    // ------------------------------------------------------------------

    /// Compact serialization, like `serde_json::to_string`.
    public static func stringify(_ value: JSONValue, sortedKeys: Bool = false) -> String {
        var out = ""
        write(value, into: &out, sorted: sortedKeys, indent: nil, level: 0)
        return out
    }

    /// Two-space pretty serialization, like `serde_json::to_string_pretty`.
    public static func prettyString(_ value: JSONValue, sortedKeys: Bool = false) -> String {
        var out = ""
        write(value, into: &out, sorted: sortedKeys, indent: "  ", level: 0)
        return out
    }

    private static func write(
        _ value: JSONValue, into out: inout String, sorted: Bool, indent: String?, level: Int
    ) {
        switch value {
        case .string(let text):
            out += "\""
            escape(text, into: &out)
            out += "\""
        case .int(let number):
            out += String(number)
        case .number(let number):
            if number.isFinite {
                out += String(number)
            } else {
                // serde_json writes null for non-finite floats.
                out += "null"
            }
        case .bool(let flag):
            out += flag ? "true" : "false"
        case .null:
            out += "null"
        case .array(let items):
            if items.isEmpty {
                out += "[]"
                return
            }
            out += "["
            let pretty = indent != nil
            for (index, item) in items.enumerated() {
                if index > 0 { out += "," }
                if pretty { out += "\n" + String(repeating: indent!, count: level + 1) }
                write(item, into: &out, sorted: sorted, indent: indent, level: level + 1)
            }
            if pretty { out += "\n" + String(repeating: indent!, count: level) }
            out += "]"
        case .object(let members):
            if members.isEmpty {
                out += "{}"
                return
            }
            let entries = sorted ? members.sorted { $0.0 < $1.0 } : members
            out += "{"
            let pretty = indent != nil
            for (index, (key, item)) in entries.enumerated() {
                if index > 0 { out += "," }
                if pretty { out += "\n" + String(repeating: indent!, count: level + 1) }
                out += "\""
                escape(key, into: &out)
                out += "\":"
                if pretty { out += " " }
                write(item, into: &out, sorted: sorted, indent: indent, level: level + 1)
            }
            if pretty { out += "\n" + String(repeating: indent!, count: level) }
            out += "}"
        }
    }

    /// serde_json's escaping: quote, backslash, the short control escapes,
    /// and `\u00XX` for the remaining control characters.
    private static func escape(_ text: String, into out: inout String) {
        for scalar in text.unicodeScalars {
            switch scalar {
            case "\"": out += "\\\""
            case "\\": out += "\\\\"
            case "\u{8}": out += "\\b"
            case "\u{C}": out += "\\f"
            case "\n": out += "\\n"
            case "\r": out += "\\r"
            case "\t": out += "\\t"
            default:
                if scalar.value < 0x20 {
                    out += String(format: "\\u%04X", scalar.value)
                } else {
                    out.unicodeScalars.append(scalar)
                }
            }
        }
    }

    // ------------------------------------------------------------------
    // Parsing
    // ------------------------------------------------------------------

    public static func parse(_ text: String) throws -> JSONValue {
        var parser = Parser(text)
        let value = try parser.parseValue()
        parser.skipWhitespace()
        guard parser.index == parser.text.count else {
            throw SkyfallError("trailing JSON after value at offset \(parser.index)")
        }
        return value
    }

    public static func parseOptional(_ text: String) -> JSONValue? {
        try? parse(text)
    }
}

private struct Parser {
    let text: [Character]
    var index = 0

    init(_ text: String) {
        self.text = Array(text)
    }

    mutating func skipWhitespace() {
        while index < text.count, text[index].isWhitespace { index += 1 }
    }

    mutating func parseValue() throws -> JSONValue {
        skipWhitespace()
        guard index < text.count else { throw SkyfallError("unexpected end of JSON") }
        switch text[index] {
        case "{":
            return try parseObject()
        case "[":
            return try parseArray()
        case "\"":
            return .string(try parseString())
        case "t":
            try expect("true")
            return .bool(true)
        case "f":
            try expect("false")
            return .bool(false)
        case "n":
            try expect("null")
            return .null
        default:
            return try parseNumber()
        }
    }

    mutating func expect(_ word: String) throws {
        for character in word {
            guard index < text.count, text[index] == character else {
                throw SkyfallError("expected \(word) at offset \(index)")
            }
            index += 1
        }
    }

    mutating func parseObject() throws -> JSONValue {
        index += 1  // '{'
        var members: [(String, JSONValue)] = []
        skipWhitespace()
        if index < text.count, text[index] == "}" {
            index += 1
            return .object(members)
        }
        while true {
            skipWhitespace()
            guard index < text.count, text[index] == "\"" else {
                throw SkyfallError("expected object key at offset \(index)")
            }
            let key = try parseString()
            skipWhitespace()
            guard index < text.count, text[index] == ":" else {
                throw SkyfallError("expected ':' at offset \(index)")
            }
            index += 1
            members.append((key, try parseValue()))
            skipWhitespace()
            guard index < text.count else { throw SkyfallError("unterminated object") }
            if text[index] == "," {
                index += 1
                continue
            }
            if text[index] == "}" {
                index += 1
                return .object(members)
            }
            throw SkyfallError("expected ',' or '}}' at offset \(index)")
        }
    }

    mutating func parseArray() throws -> JSONValue {
        index += 1  // '['
        var items: [JSONValue] = []
        skipWhitespace()
        if index < text.count, text[index] == "]" {
            index += 1
            return .array(items)
        }
        while true {
            items.append(try parseValue())
            skipWhitespace()
            guard index < text.count else { throw SkyfallError("unterminated array") }
            if text[index] == "," {
                index += 1
                continue
            }
            if text[index] == "]" {
                index += 1
                return .array(items)
            }
            throw SkyfallError("expected ',' or ']' at offset \(index)")
        }
    }

    mutating func parseString() throws -> String {
        index += 1  // opening quote
        var out = ""
        while true {
            guard index < text.count else { throw SkyfallError("unterminated string") }
            let character = text[index]
            index += 1
            if character == "\"" { return out }
            if character != "\\" {
                out.append(character)
                continue
            }
            guard index < text.count else { throw SkyfallError("unterminated escape") }
            let escape = text[index]
            index += 1
            switch escape {
            case "\"": out += "\""
            case "\\": out += "\\"
            case "/": out += "/"
            case "b": out += "\u{8}"
            case "f": out += "\u{C}"
            case "n": out += "\n"
            case "r": out += "\r"
            case "t": out += "\t"
            case "u":
                guard index + 4 <= text.count else { throw SkyfallError("short \\u escape") }
                let hex = String(text[index..<index + 4])
                guard let scalarValue = UInt32(hex, radix: 16) else {
                    throw SkyfallError("bad \\u escape \(hex)")
                }
                index += 4
                var scalar = Unicode.Scalar(scalarValue) ?? Unicode.Scalar(0xFFFD)!
                // Surrogate pair: the high surrogate must be followed by a
                // low one forming the real code point.
                if scalarValue >= 0xD800, scalarValue <= 0xDBFF,
                    index + 6 <= text.count, text[index] == "\\", text[index + 1] == "u"
                {
                    let lowHex = String(text[index + 2..<index + 6])
                    if let low = UInt32(lowHex, radix: 16), low >= 0xDC00, low <= 0xDFFF {
                        let pair =
                            0x10000
                            + ((scalarValue - 0xD800) << 10)
                            + (low - 0xDC00)
                        if let combined = Unicode.Scalar(pair) { scalar = combined }
                        index += 6
                    }
                }
                out.append(Character(scalar))
            default:
                throw SkyfallError("unknown escape '\\\(escape)'")
            }
        }
    }

    mutating func parseNumber() throws -> JSONValue {
        let start = index
        if index < text.count, text[index] == "-" || text[index] == "+" { index += 1 }
        while index < text.count, text[index].isNumber || text[index] == "."
            || text[index] == "e" || text[index] == "E" || text[index] == "-"
            || text[index] == "+"
        {
            index += 1
        }
        let token = String(text[start..<index])
        if token.isEmpty { throw SkyfallError("expected a value at offset \(start)") }
        if !token.contains(".") && !token.contains("e") && !token.contains("E"),
            let integer = Int(token)
        {
            return .int(integer)
        }
        guard let value = Double(token) else {
            throw SkyfallError("bad number '\(token)' at offset \(start)")
        }
        return .number(value)
    }
}