import Foundation

public struct MenuBarOverflowItemID: Codable, Hashable, Sendable {
    public enum Source: String, Codable, Sendable {
        case identifier, title, description, soleItem
    }

    public let bundleIdentifier: String
    public let source: Source
    public let value: String

    public init(bundleIdentifier: String, source: Source, value: String) {
        self.bundleIdentifier = bundleIdentifier
        self.source = source
        self.value = value
    }
}

public struct MenuBarOverflowSelection: Codable, Equatable, Identifiable, Sendable {
    public let id: MenuBarOverflowItemID
    public let name: String

    public init(id: MenuBarOverflowItemID, name: String) {
        self.id = id
        self.name = name
    }
}

public struct MenuBarOverflowSettings: Codable, Equatable, Sendable {
    public var enabled: Bool
    public var pinned: Bool
    public var selections: [MenuBarOverflowSelection]

    public init(enabled: Bool = false, pinned: Bool = false, selections: [MenuBarOverflowSelection] = []) {
        self.enabled = enabled
        self.pinned = pinned
        self.selections = selections
    }
}
