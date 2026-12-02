import Foundation

public struct ShelfDropPreset: Codable, Equatable, Identifiable, Sendable {
    public enum Action: String, CaseIterable, Codable, Identifiable, Sendable {
        case copy
        case zip
        case convert

        public var id: Self { self }
    }

    public struct Destination: Codable, Equatable, Sendable {
        public let bookmark: Data
        public let displayPath: String

        public init(bookmark: Data, displayPath: String) {
            self.bookmark = bookmark
            self.displayPath = displayPath
        }
    }

    public let id: UUID
    public var name: String
    public var action: Action
    public var destination: Destination
    public var imageFormatIdentifier: String?

    public init(id: UUID = UUID(), name: String, action: Action, destination: Destination,
                imageFormatIdentifier: String? = nil) {
        self.id = id
        self.name = name
        self.action = action
        self.destination = destination
        self.imageFormatIdentifier = imageFormatIdentifier
    }
}

public extension FeatureSettings {
    var activeShelfDropPresets: [ShelfDropPreset] {
        fileShelfEnabled && shelfDropPresetsEnabled ? shelfDropPresets : []
    }
}
