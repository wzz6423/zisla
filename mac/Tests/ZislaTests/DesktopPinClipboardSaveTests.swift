import Foundation
import Testing
import ZislaKit

@testable import Zisla

@MainActor
struct DesktopPinClipboardSaveTests {
    @Test
    func savingAnEditCreatesAnIndependentHistoryItemAndKeepsThePinLinked() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let historyURL = directory.appendingPathComponent("history.sqlite")
        var now = Date(timeIntervalSinceReferenceDate: 100)
        let history = ClipboardHistoryStore(storageURL: historyURL, persistenceDelay: .seconds(60), now: { now })
        await history.waitUntilLoaded()

        let sourceApp = ClipboardSourceApp(bundleIdentifier: "com.example.source", name: "Source")
        #expect(history.record(.text("original"), sourceApp: sourceApp))
        let original = try #require(history.items.first)
        now += 1
        #expect(history.recordPinned(.text("edited"), sourceApp: sourceApp))
        let existingMatch = try #require(history.items.first)

        let pinDirectory = directory.appendingPathComponent("pins")
        let pins = DesktopPinStore(directory: pinDirectory)
        let pin = try pins.pin(.clipboard(original.id, original.content))
        now += 1
        try pins.saveClipboardEdit("edited", for: pin, history: history)

        let saved = try #require(pins.pins.first)
        let edited = try #require(history.historyItems.first)
        #expect(saved.id == pin.id)
        #expect(saved.source == .clipboard(original.id, .text("edited")))
        #expect(edited.content == .text("edited"))
        #expect(edited.id != existingMatch.id)
        #expect(history.items.contains(existingMatch))
        #expect(history.items.contains(original))
        #expect(history.items.count == 3)

        let previousHistory = history.items
        try pins.saveClipboardEdit("edited", for: saved, history: history)
        #expect(history.items == previousHistory)

        now += 1
        history.setPinned(id: edited.id, isPinned: true)
        history.flushPendingChanges()
        let reopened = ClipboardHistoryStore(storageURL: historyURL)
        await reopened.waitUntilLoaded()
        #expect(reopened.items.contains(original))
        #expect(reopened.items.contains(existingMatch))
        #expect(reopened.pinnedItems.contains { $0.id == edited.id })
        #expect(reopened.items.count == 3)
        #expect(try DesktopPinStore(directory: pinDirectory).pin(.clipboard(original.id, original.content)) == saved)
    }

    @Test
    func rejectedPinEditsLeaveTheClipboardHistoryUntouched() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let history = ClipboardHistoryStore(storageURL: directory.appendingPathComponent("history.sqlite"))
        await history.waitUntilLoaded()
        #expect(history.record(.text("original")))
        history.flushPendingChanges()
        let previousHistory = history.items
        let original = try #require(previousHistory.first)

        let pinDirectory = directory.appendingPathComponent("pins")
        let pins = DesktopPinStore(directory: pinDirectory)
        let pin = try pins.pin(.clipboard(original.id, original.content))
        #expect(throws: FileShelfTextEditError.self) {
            try pins.saveClipboardEdit(" \n", for: pin, history: history)
        }
        #expect(pins.pins == [pin])
        #expect(history.items == previousHistory)

        let pinFile = pinDirectory.appendingPathComponent(pin.id.uuidString + ".json")
        try FileManager.default.removeItem(at: pinFile)
        try FileManager.default.createDirectory(at: pinFile, withIntermediateDirectories: false)
        #expect(throws: (any Error).self) {
            try pins.saveClipboardEdit("unsaved edit", for: pin, history: history)
        }
        #expect(pins.pins == [pin])
        #expect(history.items == previousHistory)
    }
}
