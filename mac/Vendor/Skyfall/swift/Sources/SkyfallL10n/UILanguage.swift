import Foundation

/// A UI localization shipped in `SkyfallL10n`'s resource bundle (a BCP-47
/// identifier such as `"en"`, `"zh-Hans"`, `"ja"`, `"fr"`).
///
/// New languages are discovered automatically from `Bundle.module.localizations`
/// when a `<lang>.lproj` directory is added under `SkyfallL10n/Resources/`.
public struct UILanguage: RawRepresentable, Hashable, Sendable {
    public let rawValue: String

    public init(rawValue: String) {
        self.rawValue = rawValue
    }

    public static let english = UILanguage(rawValue: "en")
    public static let simplifiedChinese = UILanguage(rawValue: "zh-Hans")

    /// All localizations bundled in `SkyfallL10n`, with English first and the
    /// remaining localizations sorted stably by identifier.
    public static var available: [UILanguage] {
        let bundled = Bundle.module.localizations
            .filter { $0 != "Base" }
            .map { UILanguage(rawValue: $0) }
        var seen = Set<UILanguage>()
        let unique = bundled.filter { seen.insert($0).inserted }
        let sorted = unique.sorted { lhs, rhs in
            if lhs == .english { return true }
            if rhs == .english { return false }
            return lhs.rawValue.localizedStandardCompare(rhs.rawValue) == .orderedAscending
        }
        return sorted.isEmpty ? [.english] : sorted
    }

    public var locale: Locale {
        Locale(identifier: rawValue)
    }

    public var localeLanguage: Locale.Language {
        Locale.Language(identifier: rawValue)
    }

    /// The language's autonym (its name written in itself), e.g. `"English"`,
    /// `"简体中文"`, `"日本語"`, `"한국어"`, `"Français"`.
    public var nativeName: String {
        let selfLocale = Locale(identifier: rawValue)
        if let name = selfLocale.localizedString(forIdentifier: rawValue), !name.isEmpty {
            return name.prefix(1).uppercased(with: selfLocale) + name.dropFirst()
        }
        return rawValue
    }

    /// Match a user- or CLI-supplied language tag against `available`.
    /// Rejects cross-script Chinese mismatches (e.g. `zh-Hant` will not match
    /// `zh-Hans` unless `zh-Hant` is actually bundled).
    public static func parse(
        _ raw: String,
        available: [UILanguage] = UILanguage.available
    ) -> UILanguage? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let canonical = trimmed.replacingOccurrences(of: "_", with: "-")

        if let exact = available.first(where: { $0.rawValue.caseInsensitiveCompare(canonical) == .orderedSame }) {
            return exact
        }

        let inputLang = Locale.Language(identifier: canonical)
        guard let inputCode = inputLang.languageCode?.identifier.lowercased() else { return nil }
        let inputScript = inputLang.script?.identifier.lowercased()

        // Try Apple's BCP-47 negotiation among candidates sharing the same language code.
        let sameLanguage = available.filter { candidate in
            let candLang = Locale.Language(identifier: candidate.rawValue)
            guard candLang.languageCode?.identifier.lowercased() == inputCode else { return false }
            // Keep Traditional and Simplified Chinese distinct when an explicit script is present.
            if inputCode == "zh" {
                let candScript = candLang.script?.identifier.lowercased()
                let effectiveInputScript = inputScript ?? inferredChineseScript(from: canonical)
                if let effectiveInputScript, let candScript, effectiveInputScript != candScript {
                    return false
                }
            }
            return true
        }
        guard !sameLanguage.isEmpty else { return nil }

        let negotiated = Bundle.preferredLocalizations(
            from: sameLanguage.map(\.rawValue),
            forPreferences: [canonical]
        )
        if let first = negotiated.first,
           let matched = sameLanguage.first(where: { $0.rawValue.caseInsensitiveCompare(first) == .orderedSame })
        {
            return matched
        }
        return sameLanguage.first
    }

    private static func inferredChineseScript(from identifier: String) -> String? {
        let region = Locale.Language(identifier: identifier).region?.identifier.lowercased()
        switch region {
        case "tw", "hk", "mo":
            return "hant"
        case "cn", "sg":
            return "hans"
        default:
            return nil
        }
    }
}

/// User-selected interface language preference persisted in `UserDefaults`.
public enum UILanguagePreference: Hashable, Sendable {
    case system
    case language(UILanguage)

    public static let defaultsKey = "skyfall.interfaceLanguage"

    public static let english: UILanguagePreference = .language(.english)
    public static let simplifiedChinese: UILanguagePreference = .language(.simplifiedChinese)

    public var rawValue: String {
        switch self {
        case .system: return "system"
        case let .language(language): return language.rawValue
        }
    }

    public static func load(
        from defaults: UserDefaults = .standard,
        available: [UILanguage] = UILanguage.available
    ) -> UILanguagePreference {
        guard let raw = defaults.string(forKey: defaultsKey), raw != "system" else {
            return .system
        }
        guard let matched = UILanguage.parse(raw, available: available) else {
            return .system
        }
        return .language(matched)
    }

    public func save(to defaults: UserDefaults = .standard) {
        defaults.set(rawValue, forKey: Self.defaultsKey)
    }

    public var explicitLanguage: UILanguage? {
        switch self {
        case .system: return nil
        case let .language(language): return language
        }
    }
}
