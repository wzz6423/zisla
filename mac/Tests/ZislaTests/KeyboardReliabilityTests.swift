import Foundation
import Testing

@testable import KeyboardKit

struct KeyboardReliabilityTests {
    @Test @MainActor
    func functionKeyDeduplicatorRetainsSuppressedSourcesAcrossRepeats() {
        var deduplicator = KeyboardMonitor.FunctionKeyDeduplicator()
        let keyCode: UInt16 = 96 // F5

        let initialDown = deduplicator.isDuplicate(
            KeyboardEvent(kind: .keyDown, keyCode: keyCode, isRepeat: false),
            from: .standardKey,
            at: 1.0
        )
        #expect(!initialDown)

        let duplicateAux = deduplicator.isDuplicate(
            KeyboardEvent(kind: .keyDown, keyCode: keyCode, isRepeat: false),
            from: .auxiliaryControl,
            at: 1.01
        )
        #expect(duplicateAux)

        // Repeated keyDown events belong to the same hold and must keep duplicate sources suppressed.
        let repeatDown = deduplicator.isDuplicate(
            KeyboardEvent(kind: .keyDown, keyCode: keyCode, isRepeat: true),
            from: .standardKey,
            at: 1.5
        )
        #expect(!repeatDown)

        let suppressedDuringHold = deduplicator.isDuplicate(
            KeyboardEvent(kind: .keyDown, keyCode: keyCode, isRepeat: false),
            from: .auxiliaryControl,
            at: 1.6
        )
        #expect(suppressedDuringHold)

        // A later non-repeat keyDown starts a new physical press and clears suppressed sources.
        let nextPress = deduplicator.isDuplicate(
            KeyboardEvent(kind: .keyDown, keyCode: keyCode, isRepeat: false),
            from: .standardKey,
            at: 2.0
        )
        #expect(!nextPress)

        let auxAfterReset = deduplicator.isDuplicate(
            KeyboardEvent(kind: .keyDown, keyCode: keyCode, isRepeat: false),
            from: .auxiliaryControl,
            at: 2.2
        )
        #expect(!auxAfterReset)
    }

    @Test
    func soundPackExportRejectsSymlinkPointingToOrInsideSourceRoot() async throws {
        let fileManager = FileManager.default
        let tempRoot = fileManager.temporaryDirectory
            .appendingPathComponent("Zisla.KeyboardReliability.\(UUID().uuidString)", isDirectory: true)
        try fileManager.createDirectory(at: tempRoot, withIntermediateDirectories: true)
        defer { try? fileManager.removeItem(at: tempRoot) }

        let packID = UUID()
        let packRoot = tempRoot.appendingPathComponent("\(packID.uuidString.lowercased()).simuboardpack", isDirectory: true)
        try fileManager.createDirectory(at: packRoot, withIntermediateDirectories: true)
        let manifest = SoundPackManifest(id: packID, name: "Reliability Fixture")
        try SoundPackCoding.encode(manifest).write(
            to: packRoot.appendingPathComponent("manifest.json"),
            options: [.atomic]
        )
        let document = SoundPackDocument(
            descriptor: .custom(manifest: manifest),
            manifest: manifest,
            rootURL: packRoot
        )
        let service = SoundPackArchiveService()

        let packAlias = tempRoot.appendingPathComponent("alias.simuboardpack")
        try fileManager.createSymbolicLink(at: packAlias, withDestinationURL: packRoot)
        do {
            _ = try await service.export(document: document, to: packAlias)
            Issue.record("Expected export to reject symlink pointing to source root")
        } catch let SoundPackError.unsafePath(path) {
            #expect(path == packAlias.standardizedFileURL.path)
        }

        let directoryAlias = tempRoot.appendingPathComponent("alias-dir")
        try fileManager.createSymbolicLink(at: directoryAlias, withDestinationURL: packRoot)
        let nestedDestination = directoryAlias
            .appendingPathComponent("nested", isDirectory: true)
            .appendingPathComponent("export.simuboardpack")
        do {
            _ = try await service.export(document: document, to: nestedDestination)
            Issue.record("Expected export to reject destination inside symlinked source root")
        } catch let SoundPackError.unsafePath(path) {
            #expect(path == nestedDestination.standardizedFileURL.path)
        }
        #expect(!fileManager.fileExists(atPath: packRoot.appendingPathComponent("nested").path))
    }
}
