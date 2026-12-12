import Foundation
import ZislaCore

public struct UpdateHistoryRelease: Codable, Equatable, Identifiable, Sendable {
    public let version: String
    public let date: String
    public let baseNotes: [String]
    public let translations: [String: [String]]

    public var id: String { version.hasPrefix("v") ? String(version.dropFirst()) : version }

    public init(
        version: String,
        date: String,
        baseNotes: [String],
        translations: [String: [String]]
    ) {
        self.version = version
        self.date = date
        self.baseNotes = baseNotes
        self.translations = translations
    }

    public func notes(for language: AppLanguage) -> [String] {
        let localized = translations[language.rawValue] ?? []
        return localized.isEmpty ? baseNotes : localized
    }
}

public enum UpdateHistoryCatalog {
    public static func load(bundle: Bundle? = nil) -> [UpdateHistoryRelease] {
        let bundle = bundle ?? .module
        guard let url = bundle.url(
                  forResource: "release-notes",
                  withExtension: "json",
                  subdirectory: "UpdateHistory"
              ),
              let data = try? Data(contentsOf: url),
              let catalog = try? JSONDecoder().decode(Container.self, from: data) else {
            return []
        }
        return catalog.releases
    }

    private struct Container: Decodable {
        let releases: [UpdateHistoryRelease]
    }
}
