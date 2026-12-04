import Foundation

public struct ShelfDropPreset: Codable, Equatable, Identifiable, Sendable {
    public enum Action: String, CaseIterable, Codable, Identifiable, Sendable {
        case copy
        case move
        case trash
        case zip
        case convert
        case resize
        case audioConvert
        case lanTransfer

        public var id: Self { self }
        public var requiresDestination: Bool { self != .trash && self != .lanTransfer }
        public var changesOriginals: Bool { self == .move || self == .trash }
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
    public var destination: Destination?
    public var imageFormatIdentifier: String?
    public var imageMaximumDimension: Int?
    public var audioFormatIdentifier: String?

    public init(id: UUID = UUID(), name: String, action: Action, destination: Destination? = nil,
                imageFormatIdentifier: String? = nil, imageMaximumDimension: Int? = nil,
                audioFormatIdentifier: String? = nil) {
        self.id = id
        self.name = name
        self.action = action
        self.destination = destination
        self.imageFormatIdentifier = imageFormatIdentifier
        self.imageMaximumDimension = imageMaximumDimension
        self.audioFormatIdentifier = audioFormatIdentifier
    }
}

public extension FeatureSettings {
    var activeShelfDropPresets: [ShelfDropPreset] {
        fileShelfEnabled && shelfDropPresetsEnabled ? shelfDropPresets : []
    }
}
