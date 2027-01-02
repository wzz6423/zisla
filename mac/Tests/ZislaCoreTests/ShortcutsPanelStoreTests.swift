import Foundation
import Testing

@testable import ZislaCore

struct ShortcutsPanelStoreTests {
    @Test
    func featureSettingsDefaultOffAndDecodeBackwardSafely() throws {
        #expect(!FeatureSettings.default.shortcutsPanelEnabled)
        let legacyJSON = Data("{}".utf8)
        let decoded = try JSONDecoder().decode(FeatureSettings.self, from: legacyJSON)
        #expect(!decoded.shortcutsPanelEnabled)

        var enabled = FeatureSettings.default
        enabled.shortcutsPanelEnabled = true
        let roundTrip = try JSONDecoder().decode(FeatureSettings.self, from: JSONEncoder().encode(enabled))
        #expect(roundTrip.shortcutsPanelEnabled)
    }

    @Test
    func storeRoundTripsAtomicallyAndCreatesParentDirectory() throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("zisla-shortcuts-store-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let fileURL = dir.appendingPathComponent("ShortcutsPanel/pins.json")
        let store = ShortcutsPanelStore(fileURL: fileURL)

        // Missing file returns default empty configuration.
        #expect(store.load() == ShortcutsPanelConfiguration())

        let firstID = UUID()
        let secondID = UUID()
        let config = ShortcutsPanelConfiguration(
            pins: [
                PinnedShortcut(id: firstID, name: "Focus Work", symbol: "timer", accent: .orange),
                PinnedShortcut(id: secondID, name: "Open Notes", symbol: "doc.text.fill", accent: .green),
            ]
        )
        try store.save(config)
        #expect(store.load() == config)
    }

    @Test
    func legacyLayoutKeysAreIgnoredAndMalformedJSONRecoversGracefully() throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("zisla-shortcuts-malformed-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

        let fileURL = dir.appendingPathComponent("pins.json")
        let store = ShortcutsPanelStore(fileURL: fileURL)

        try Data("not-valid-json{{{".utf8).write(to: fileURL)
        #expect(store.load() == ShortcutsPanelConfiguration())

        // Legacy pins.json files containing "layout": "grid" or "list" must decode seamlessly.
        let legacyPinID = UUID()
        for legacyLayout in ["grid", "list"] {
            let legacyPayload = """
            {
              "schemaVersion": 1,
              "layout": "\(legacyLayout)",
              "pins": [
                { "id": "\(legacyPinID.uuidString)", "name": "Legacy Pin", "symbol": "bolt.fill", "accent": "teal" }
              ]
            }
            """
            try Data(legacyPayload.utf8).write(to: fileURL)
            #expect(store.load() == ShortcutsPanelConfiguration(
                pins: [PinnedShortcut(id: legacyPinID, name: "Legacy Pin", symbol: "bolt.fill", accent: .teal)]
            ))
        }

        let validID = UUID()
        let missingSymbolID = UUID()
        let payload = """
        {
          "layout": "unsupported-layout",
          "pins": [
            { "id": "\(validID.uuidString)", "name": "Deploy", "symbol": "terminal.fill", "accent": "purple" },
            { "id": "\(validID.uuidString)", "name": "Duplicate", "symbol": "sparkles", "accent": "red" },
            { "id": "not-a-uuid", "name": "Broken" },
            { "id": "\(UUID().uuidString)", "name": "   " },
            { "id": "\(missingSymbolID.uuidString)", "name": "Legacy", "accent": "unknown" }
          ]
        }
        """
        try Data(payload.utf8).write(to: fileURL)

        let loaded = store.load()
        #expect(loaded.schemaVersion == ShortcutsPanelConfiguration.currentSchemaVersion)
        #expect(loaded.pins == [
            PinnedShortcut(id: validID, name: "Deploy", symbol: "terminal.fill", accent: .purple),
            PinnedShortcut(id: missingSymbolID, name: "Legacy", symbol: ShortcutsPanelSymbols.defaultSymbol, accent: .blue),
        ])
    }

    @Test
    func pinUnpinReorderCustomizeSyncAndMissingDetectionWork() {
        let idA = UUID()
        let idB = UUID()
        let idC = UUID()
        var config = ShortcutsPanelConfiguration()

        let pinA = config.pin(id: idA, name: "Alpha")
        let pinADupe = config.pin(id: idA, name: "Alpha Duplicate")
        let pinBlank = config.pin(id: UUID(), name: "  ")
        let pinB = config.pin(id: idB, name: "Beta")
        let pinC = config.pin(id: idC, name: "Gamma")
        #expect(pinA)
        #expect(!pinADupe)
        #expect(!pinBlank)
        #expect(pinB)
        #expect(pinC)
        #expect(config.pins.map(\.id) == [idA, idB, idC])

        let movedCToA = config.movePin(id: idC, to: idA)
        let movedCPastStart = config.movePin(id: idC, offset: -1)
        let movedCDown = config.movePin(id: idC, offset: 1)
        let movedBPastEnd = config.movePin(id: idB, offset: 1)
        #expect(movedCToA)
        #expect(!movedCPastStart)
        #expect(movedCDown)
        #expect(!movedBPastEnd)
        #expect(config.pins.map(\.id) == [idA, idC, idB])

        let updatedA = config.updatePin(id: idA, symbol: "sparkles", accent: .indigo)
        let updatedBlank = config.updatePin(id: idA, symbol: "   ")
        #expect(updatedA)
        #expect(!updatedBlank)
        #expect(config.pins[0].symbol == "sparkles")
        #expect(config.pins[0].accent == .indigo)

        let synced = config.syncAvailableNames([idA: "Alpha Renamed", idB: "   "])
        #expect(synced)
        #expect(config.pins[0].name == "Alpha Renamed")
        #expect(config.pins[2].name == "Beta")

        // Before refresh, pins are not marked missing.
        #expect(!ShortcutsPanelConfiguration.isMissing(pin: config.pins[1], availableIDs: nil))
        #expect(ShortcutsPanelConfiguration.isMissing(pin: config.pins[1], availableIDs: [idA, idB]))
        #expect(!ShortcutsPanelConfiguration.isMissing(pin: config.pins[0], availableIDs: [idA, idB]))

        let unpinnedC = config.unpin(id: idC)
        let unpinnedCAgain = config.unpin(id: idC)
        #expect(unpinnedC)
        #expect(!unpinnedCAgain)
        #expect(config.pins.map(\.id) == [idA, idB])
    }
}
