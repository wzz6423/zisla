import Foundation

public struct TextSnippet: Codable, Equatable, Identifiable, Sendable {
    public var id = UUID()
    public var name = ""
    public var shortCode = ""
    public var text = ""

    public init() {}
}

public struct TextSnippetSettings: Codable, Equatable, Sendable {
    public enum ValidationError: Error, Equatable {
        case emptyNameOrText
        case invalidCode
        case duplicateCode
    }

    public static let maximumCodeLength = 32
    private static let sensitiveApps: Set<String> = [
        "com.apple.passwords",
        "com.apple.keychainaccess",
        "com.agilebits.onepassword7",
        "com.1password.1password",
        "com.1password.1password7",
        "com.bitwarden.desktop",
        "org.keepassxc.keepassxc",
    ]

    public var isEnabled = false
    public var automaticallyExpands = false
    public var excludedBundleIdentifiers: Set<String> = []
    public private(set) var snippets: [TextSnippet] = []

    public init() {}

    private enum CodingKeys: String, CodingKey {
        case isEnabled, automaticallyExpands, excludedBundleIdentifiers, snippets
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        isEnabled = try container.decodeIfPresent(Bool.self, forKey: .isEnabled) ?? false
        automaticallyExpands = try container.decodeIfPresent(Bool.self, forKey: .automaticallyExpands) ?? false
        excludedBundleIdentifiers = try container.decodeIfPresent(Set<String>.self, forKey: .excludedBundleIdentifiers) ?? []
        for snippet in try container.decodeIfPresent([TextSnippet].self, forKey: .snippets) ?? [] {
            guard !snippets.contains(where: { $0.id == snippet.id }) else { continue }
            try? save(snippet)
        }
    }

    public static func isCodeByte(_ byte: UInt8) -> Bool {
        (65...90).contains(byte) || (97...122).contains(byte) || (48...57).contains(byte) || byte == 45 || byte == 95
    }

    public func permitsApplication(bundleIdentifier: String?) -> Bool {
        guard let identifier = bundleIdentifier?.lowercased(), !identifier.isEmpty else { return false }
        return !Self.sensitiveApps.contains(identifier)
            && !excludedBundleIdentifiers.contains { $0.lowercased() == identifier }
    }

    public mutating func save(_ draft: TextSnippet) throws(ValidationError) {
        var snippet = draft
        snippet.name = snippet.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !snippet.name.isEmpty, !snippet.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw .emptyNameOrText
        }
        let code = snippet.shortCode.trimmingCharacters(in: .whitespacesAndNewlines).utf8
        guard (1...Self.maximumCodeLength).contains(code.count), code.allSatisfy(Self.isCodeByte) else {
            throw .invalidCode
        }
        snippet.shortCode = String(decoding: code, as: UTF8.self).lowercased()
        guard !snippets.contains(where: { $0.id != snippet.id && $0.shortCode == snippet.shortCode }) else {
            throw .duplicateCode
        }
        if let index = snippets.firstIndex(where: { $0.id == snippet.id }) {
            snippets[index] = snippet
        } else {
            snippets.append(snippet)
        }
    }

    public mutating func remove(id: UUID) {
        snippets.removeAll { $0.id == id }
    }

    public func matching(_ query: String) -> [TextSnippet] {
        let terms = query.split(whereSeparator: \.isWhitespace)
        return snippets.filter { snippet in
            terms.allSatisfy { term in
                snippet.name.localizedStandardContains(term)
                    || ";\(snippet.shortCode)".localizedStandardContains(term)
                    || snippet.text.localizedStandardContains(term)
            }
        }
    }
}
