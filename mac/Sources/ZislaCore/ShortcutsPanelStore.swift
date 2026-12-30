import Foundation

public enum ShortcutsPanelLayout: String, Codable, CaseIterable, Sendable {
    case grid
    case list

    public var titleKey: String {
        switch self {
        case .grid: "紧凑网格"
        case .list: "列表"
        }
    }

    public var symbol: String {
        switch self {
        case .grid: "square.grid.2x2"
        case .list: "list.bullet"
        }
    }
}

public enum ShortcutsPanelAccent: String, Codable, CaseIterable, Sendable {
    case blue
    case purple
    case pink
    case red
    case orange
    case yellow
    case green
    case teal
    case indigo
    case gray

    public var titleKey: String {
        switch self {
        case .blue: "蓝色"
        case .purple: "紫色"
        case .pink: "粉色"
        case .red: "红色"
        case .orange: "橙色"
        case .yellow: "黄色"
        case .green: "绿色"
        case .teal: "青色"
        case .indigo: "靛蓝色"
        case .gray: "灰色"
        }
    }
}

public enum ShortcutsPanelSymbols {
    public static let defaultSymbol = "bolt.fill"

    public static let all: [String] = [
        "bolt.fill",
        "square.stack.3d.up.fill",
        "sparkles",
        "terminal.fill",
        "doc.text.fill",
        "folder.fill",
        "link",
        "bell.fill",
        "moon.fill",
        "sun.max.fill",
        "music.note",
        "camera.fill",
        "mic.fill",
        "envelope.fill",
        "calendar",
        "checkmark.circle.fill",
        "timer",
        "wand.and.stars",
        "gearshape.fill",
        "lock.fill",
    ]
}

public struct PinnedShortcut: Codable, Equatable, Identifiable, Sendable {
    public let id: UUID
    public var name: String
    public var symbol: String
    public var accent: ShortcutsPanelAccent

    public init(
        id: UUID,
        name: String,
        symbol: String = ShortcutsPanelSymbols.defaultSymbol,
        accent: ShortcutsPanelAccent = .blue
    ) {
        self.id = id
        self.name = name
        self.symbol = symbol.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? ShortcutsPanelSymbols.defaultSymbol
            : symbol
        self.accent = accent
    }

    private enum CodingKeys: String, CodingKey {
        case id, name, symbol, accent
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        let rawName = try container.decode(String.self, forKey: .name)
        guard !rawName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw DecodingError.dataCorruptedError(
                forKey: .name,
                in: container,
                debugDescription: "Shortcut name must not be empty."
            )
        }
        name = rawName
        let decodedSymbol = try? container.decodeIfPresent(String.self, forKey: .symbol)
        let trimmedSymbol = decodedSymbol?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        symbol = trimmedSymbol.isEmpty ? ShortcutsPanelSymbols.defaultSymbol : trimmedSymbol
        accent = (try? container.decodeIfPresent(ShortcutsPanelAccent.self, forKey: .accent)) ?? .blue
    }
}

public struct ShortcutsPanelConfiguration: Codable, Equatable, Sendable {
    public static let currentSchemaVersion = 1

    public var schemaVersion: Int
    public var layout: ShortcutsPanelLayout
    public var pins: [PinnedShortcut]

    public init(
        schemaVersion: Int = currentSchemaVersion,
        layout: ShortcutsPanelLayout = .grid,
        pins: [PinnedShortcut] = []
    ) {
        self.schemaVersion = schemaVersion
        self.layout = layout
        self.pins = Self.deduplicated(pins)
    }

    private enum CodingKeys: String, CodingKey {
        case schemaVersion, layout, pins
    }

    private struct LossyPinnedShortcut: Decodable {
        let value: PinnedShortcut?

        init(from decoder: Decoder) throws {
            value = try? PinnedShortcut(from: decoder)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = (try? container.decodeIfPresent(Int.self, forKey: .schemaVersion)) ?? Self.currentSchemaVersion
        layout = (try? container.decodeIfPresent(ShortcutsPanelLayout.self, forKey: .layout)) ?? .grid
        let rawPins = (try? container.decodeIfPresent([LossyPinnedShortcut].self, forKey: .pins)) ?? []
        pins = Self.deduplicated(rawPins.compactMap(\.value))
    }

    private static func deduplicated(_ items: [PinnedShortcut]) -> [PinnedShortcut] {
        var seen: Set<UUID> = []
        return items.filter { item in
            !item.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                && seen.insert(item.id).inserted
        }
    }

    public mutating func pin(
        id: UUID,
        name: String,
        symbol: String = ShortcutsPanelSymbols.defaultSymbol,
        accent: ShortcutsPanelAccent = .blue
    ) -> Bool {
        guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !pins.contains(where: { $0.id == id })
        else { return false }
        pins.append(PinnedShortcut(id: id, name: name, symbol: symbol, accent: accent))
        return true
    }

    @discardableResult
    public mutating func unpin(id: UUID) -> Bool {
        let previousCount = pins.count
        pins.removeAll { $0.id == id }
        return pins.count != previousCount
    }

    @discardableResult
    public mutating func movePin(id: UUID, to destinationID: UUID) -> Bool {
        guard id != destinationID,
              let sourceIndex = pins.firstIndex(where: { $0.id == id }),
              let destinationIndex = pins.firstIndex(where: { $0.id == destinationID })
        else { return false }
        let moved = pins.remove(at: sourceIndex)
        pins.insert(moved, at: destinationIndex)
        return true
    }

    @discardableResult
    public mutating func movePin(id: UUID, offset: Int) -> Bool {
        guard offset != 0,
              let sourceIndex = pins.firstIndex(where: { $0.id == id })
        else { return false }
        let targetIndex = sourceIndex + offset
        guard pins.indices.contains(targetIndex) else { return false }
        let moved = pins.remove(at: sourceIndex)
        pins.insert(moved, at: targetIndex)
        return true
    }

    @discardableResult
    public mutating func updatePin(
        id: UUID,
        symbol: String? = nil,
        accent: ShortcutsPanelAccent? = nil
    ) -> Bool {
        guard let index = pins.firstIndex(where: { $0.id == id }) else { return false }
        var updated = pins[index]
        if let symbol {
            let trimmed = symbol.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                updated.symbol = trimmed
            }
        }
        if let accent {
            updated.accent = accent
        }
        guard updated != pins[index] else { return false }
        pins[index] = updated
        return true
    }

    @discardableResult
    public mutating func syncAvailableNames(_ availableByID: [UUID: String]) -> Bool {
        var changed = false
        for index in pins.indices {
            guard let latestName = availableByID[pins[index].id],
                  !latestName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  latestName != pins[index].name
            else { continue }
            pins[index].name = latestName
            changed = true
        }
        return changed
    }

    public static func isMissing(pin: PinnedShortcut, availableIDs: Set<UUID>?) -> Bool {
        guard let availableIDs else { return false }
        return !availableIDs.contains(pin.id)
    }
}

public struct ShortcutsPanelStore: Sendable {
    public let fileURL: URL

    public init(fileURL: URL) {
        self.fileURL = fileURL
    }

    public func load() -> ShortcutsPanelConfiguration {
        guard let data = try? Data(contentsOf: fileURL),
              let configuration = try? JSONDecoder().decode(ShortcutsPanelConfiguration.self, from: data)
        else {
            return ShortcutsPanelConfiguration()
        }
        return configuration
    }

    public func save(_ configuration: ShortcutsPanelConfiguration) throws {
        let directory = fileURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(configuration)
        try data.write(to: fileURL, options: .atomic)
    }
}
