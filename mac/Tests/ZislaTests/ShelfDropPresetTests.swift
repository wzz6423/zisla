import AppKit
import Foundation
import ImageIO
import SwiftUI
import Testing
import UniformTypeIdentifiers
import ZislaCore
import ZislaKit
@testable import Zisla

@MainActor
struct ShelfDropPresetTests {
    @Test
    func legacySettingsKeepTheirChoicesAndPresetsPersistAcrossDisableAndReload() throws {
        for json in [
            #"{"fileShelfEnabled":true,"fileShelfShakeEnabled":false,"imageToolsEnabled":false}"#,
            #"{"fileShelfEnabled":true,"fileShelfShakeEnabled":false,"imageToolsEnabled":false,"shelfDropPresetsEnabled":"bad","shelfDropPresets":[null]}"#,
        ] {
            let legacy = try JSONDecoder().decode(FeatureSettings.self, from: Data(json.utf8))
            #expect(legacy.fileShelfEnabled && !legacy.fileShelfShakeEnabled && !legacy.imageToolsEnabled)
            #expect(legacy.shelfDropPresetsEnabled && legacy.shelfDropPresets.isEmpty)
        }
        let fixture = try Fixture()
        defer { fixture.remove() }
        let suite = "zisla-drop-preset-tests-\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let settings = FeatureSettingsStore(defaults: defaults)
        #expect(settings.settings.shelfDropPresetsEnabled)
        let preset = try fixture.preset(.convert, format: .jpeg)
        settings.settings.shelfDropPresets = [preset]
        #expect(settings.settings.activeShelfDropPresets == [preset])
        settings.settings.shelfDropPresetsEnabled = false
        settings.flushPendingChanges()
        let restored = FeatureSettingsStore(defaults: defaults)
        #expect(restored.settings.shelfDropPresets == [preset])
        #expect(!restored.settings.shelfDropPresetsEnabled)
        #expect(restored.settings.activeShelfDropPresets.isEmpty)
        restored.settings.shelfDropPresetsEnabled = true
        #expect(restored.settings.activeShelfDropPresets == [preset])
        restored.settings.fileShelfEnabled = false
        #expect(restored.settings.activeShelfDropPresets.isEmpty)
        #expect(restored.settings.shelfDropPresets == [preset])
        let destination = try #require(restored.settings.shelfDropPresets[0].destination)
        let directory = try destination.resolve(presetName: preset.name)
        #expect(directory.resolvingSymlinksInPath() == fixture.destination.resolvingSymlinksInPath())
    }

    @Test
    func everyPresetActionPersistsOnlyItsRequiredOptions() throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        for action in ShelfDropPreset.Action.allCases {
            var draft = ShelfDropPresetDraft(nil)
            draft.name = "  My preset  "
            draft.action = action
            #expect((draft.preset == nil) == action.requiresDestination)
            draft.destination = try .init(directory: fixture.destination)
            let preset = try #require(draft.preset)
            #expect(preset.name == "My preset")
            #expect((preset.destination != nil) == action.requiresDestination)
            #expect((preset.imageMaximumDimension == 1920) == (action == .resize))
            #expect((preset.audioFormat == .m4a) == (action == .audioConvert))
            let restored = try JSONDecoder().decode(ShelfDropPreset.self, from: JSONEncoder().encode(preset))
            #expect(restored == preset)
        }
        var draft = ShelfDropPresetDraft(try fixture.preset(.resize))
        draft.imageMaximumDimension = 0
        #expect(draft.preset == nil)
        let legacy = try fixture.preset(.copy)
        var payload = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(legacy)) as? [String: Any])
        payload.removeValue(forKey: "imageMaximumDimension")
        payload.removeValue(forKey: "audioFormatIdentifier")
        #expect(try JSONDecoder().decode(ShelfDropPreset.self, from: JSONSerialization.data(withJSONObject: payload)) == legacy)
        draft.imageMaximumDimension = 150_001
        #expect(draft.preset == nil)
    }

    @Test
    func movePreservesConflictsAndRemovesOnlySuccessfulShelfReferences() async throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let file = try fixture.file("source/report.txt", text: "original")
        let missing = try fixture.file("missing.txt", text: "missing")
        let sameDirectory = try fixture.file("output/already.txt", text: "already here")
        try Data("existing".utf8).write(to: fixture.destination.appendingPathComponent("report.txt"))
        #expect(fixture.shelf.add([file, missing, sameDirectory]) == 3)
        try FileManager.default.removeItem(at: missing)
        let rows = fixture.shelf.items
        let preset = try fixture.preset(.move)
        #expect(fixture.actions.performPreset(preset.id, settings: fixture.settings(preset), from: .selection(rows),
                                              runner: fixture.runner) { _ in })
        await fixture.actions.task?.value
        #expect(!FileManager.default.fileExists(atPath: file.path))
        #expect(try fixture.read("report.txt") == "existing")
        #expect(try fixture.read("report-2.txt") == "original")
        #expect(try fixture.read("already.txt") == "already here")
        #expect(fixture.shelf.items.map(\.id) == rows.dropFirst().map(\.id))
        let reloaded = FileShelfStore(storageURL: fixture.root.appendingPathComponent("shelf.json"))
        #expect(reloaded.items.map(\.id) == fixture.shelf.items.map(\.id))
        #expect(try fixture.contents() == ["already.txt", "report-2.txt", "report.txt"])
    }

    @Test
    func trashConfirmationFailureAndCancellationPreserveUnchangedReferences() async throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let first = try fixture.file("first.txt", text: "first")
        let second = try fixture.file("second.txt", text: "second")
        #expect(fixture.shelf.add([first, second]) == 2)
        let rows = fixture.shelf.items
        let preset = ShelfDropPreset(name: "Trash", action: .trash)
        var runner = fixture.runner
        let fakeTrash = fixture.root.appendingPathComponent("fake-trash", isDirectory: true)
        try FileManager.default.createDirectory(at: fakeTrash, withIntermediateDirectories: false)
        runner.trash = { source in
            if source.lastPathComponent == second.lastPathComponent { throw CocoaError(.fileWriteNoPermission) }
            try FileManager.default.moveItem(at: source, to: fakeTrash.appendingPathComponent(source.lastPathComponent))
        }
        #expect(!fixture.actions.performPreset(preset.id, settings: fixture.settings(preset), from: .selection(rows),
                                               runner: runner, confirmTrash: { false }) { _ in })
        #expect(fixture.shelf.items == rows)
        #expect(FileManager.default.fileExists(atPath: first.path))
        #expect(fixture.actions.performPreset(preset.id, settings: fixture.settings(preset), from: .selection(rows),
                                              runner: runner, confirmTrash: { true }) { _ in })
        await fixture.actions.task?.value
        #expect(fixture.shelf.items == [rows[1]])
        #expect(try Data(contentsOf: fakeTrash.appendingPathComponent("first.txt")) == Data("first".utf8))
        #expect(try Data(contentsOf: second) == Data("second".utf8))
        #expect(fixture.actions.message?.contains(AppLocalization.text("%@：已处理 %ld 个文件，%ld 项失败。%@", "Trash", 1, 1, "")) == true)
    }

    @Test
    func cancellingAfterOneTrashCommitRetainsThatCommitAndStopsTheBatch() async throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let first = try fixture.file("first.txt", text: "first")
        let second = try fixture.file("second.txt", text: "second")
        let staged = fixture.root.appendingPathComponent("trashed.txt")
        #expect(fixture.shelf.add([first, second]) == 2)
        let rows = fixture.shelf.items
        let preset = ShelfDropPreset(name: "Trash", action: .trash)
        var runner = fixture.runner
        runner.trash = { source in
            try FileManager.default.moveItem(at: source, to: staged)
            withUnsafeCurrentTask { $0?.cancel() }
        }
        #expect(fixture.actions.performPreset(preset.id, settings: fixture.settings(preset), from: .selection(rows),
                                              runner: runner, confirmTrash: { true }) { _ in })
        await fixture.actions.task?.value
        #expect(fixture.shelf.items == [rows[1]])
        #expect(try Data(contentsOf: staged) == Data("first".utf8))
        #expect(try Data(contentsOf: second) == Data("second".utf8))
        #expect(fixture.actions.message == AppLocalization.text("%@：已取消，已处理 %ld 个文件", "Trash", 1))
        #expect(!fixture.actions.isProcessing && !fixture.actions.isCancellable)
    }

    @Test(arguments: [ShelfDropPreset.Action.move, .trash])
    func destructivePresetsRejectManagedItemsAndPromises(action: ShelfDropPreset.Action) async throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let source = try fixture.file("source.txt", text: "managed")
        #expect(fixture.shelf.importPromisedFile(at: source, from: fixture.root) == 1)
        let row = try #require(fixture.shelf.items.first)
        let preset = try fixture.preset(action)
        var runner = fixture.runner
        runner.trash = { _ in Issue.record("Managed file reached Trash") }
        #expect(fixture.actions.performPreset(preset.id, settings: fixture.settings(preset), from: .selection([row]),
                                              runner: runner, confirmTrash: { true }) { _ in })
        await fixture.actions.task?.value
        #expect(fixture.shelf.items == [row])
        #expect(FileManager.default.fileExists(atPath: row.url.path))
        #expect(try fixture.contents().isEmpty)
        let provider = NSFilePromiseReceiver()
        #expect(!fixture.actions.performPreset(preset.id, settings: fixture.settings(preset), from: .drop([.promise(provider)]),
                                               runner: runner, confirmTrash: { true }) { _ in })
        #expect(!fixture.actions.isProcessing)
        #expect(try fixture.stagingContents().isEmpty)
        #expect(!fixture.actions.performPreset(preset.id, settings: fixture.settings(preset), from: .drop([.content(.file(row.url))]),
                                               runner: runner, confirmTrash: { true }) { _ in })
        #expect(FileManager.default.fileExists(atPath: row.url.path))
    }

    @Test
    func LANPresetTransfersSnapshotOwnershipAndHonorsDisableAndFailure() async throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let source = try fixture.file("source.txt", text: "network input")
        let preset = ShelfDropPreset(name: "LAN", action: .lanTransfer)
        var settings = fixture.settings(preset)
        settings.shelfLANTransferEnabled = false
        #expect(!fixture.actions.performPreset(preset.id, settings: settings, from: .drop([.content(.file(source))]),
                                               runner: fixture.runner, presentLAN: { _, _ in Issue.record("Disabled LAN opened") }) { _ in })
        settings.shelfLANTransferEnabled = true
        var ownedDirectory: URL?
        let accepted = fixture.actions.performPreset(preset.id, settings: settings, from: .drop([.content(.file(source))]),
                                                     runner: fixture.runner, presentLAN: { inputs, directory in
                                                         #expect(inputs.count == 1)
                                                         let requiredDirectory = try #require(directory)
                                                         ownedDirectory = requiredDirectory
                                                     }) { _ in }
        #expect(accepted)
        await fixture.actions.task?.value
        let owned = try #require(ownedDirectory)
        #expect(FileManager.default.fileExists(atPath: owned.path))
        try FileManager.default.removeItem(at: owned)
        #expect(fixture.actions.performPreset(preset.id, settings: settings, from: .drop([.content(.file(source))]),
                                              runner: fixture.runner, presentLAN: { _, _ in throw CocoaError(.fileReadUnknown) }) { _ in })
        await fixture.actions.task?.value
        #expect(try fixture.stagingContents().isEmpty)
        #expect(try Data(contentsOf: source) == Data("network input".utf8))
        #expect(fixture.shelf.items.isEmpty)
    }

    @Test
    func LANWindowOwnsDropSnapshotsUntilReplacementOrClose() throws {
        _ = NSApplication.shared
        let fixture = try Fixture()
        defer { fixture.remove() }
        let defaultsName = "ShelfDropPresetLAN.\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: defaultsName))
        defer { defaults.removePersistentDomain(forName: defaultsName) }
        let settings = FeatureSettingsStore(defaults: defaults, persistenceDelay: .seconds(3600))
        var probes = 0
        let transfer = ShelfLANTransfer(shelf: fixture.shelf, settings: settings, address: { probes += 1; return nil })
        defer { transfer.stop() }
        for index in 1...2 {
            let snapshot = fixture.scratch.appendingPathComponent("drop-\(index)", isDirectory: true)
            try FileManager.default.createDirectory(at: snapshot, withIntermediateDirectories: false)
            let file = snapshot.appendingPathComponent("file.txt")
            try Data("payload".utf8).write(to: file)
            try transfer.present([.file(file)], snapshotDirectory: snapshot, language: .english)
            #expect(transfer.state == .idle && probes == 0)
            #expect(FileManager.default.fileExists(atPath: file.path))
            let contents = try FileManager.default.contentsOfDirectory(atPath: fixture.scratch.path)
            #expect(contents == ["drop-\(index)"])
        }
        transfer.stop()
        #expect(try fixture.stagingContents().isEmpty)
        #expect(fixture.shelf.items.isEmpty)
    }

    @Test
    func pasteboardBatchSkipsDuplicateReferencesReportsMissingFilesAndKeepsExistingTargets() async throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let preset = try fixture.preset(.copy)
        let first = try fixture.file("one/report.txt", text: "first")
        let second = try fixture.file("two/report.txt", text: "second")
        let missing = fixture.root.appendingPathComponent("missing.txt")
        let foreign = try fixture.file("foreign.txt", text: "foreign")
        let existing = fixture.destination.appendingPathComponent("report.txt")
        try FileManager.default.createSymbolicLink(at: existing, withDestinationURL: foreign)
        let pasteboard = NSPasteboard(name: .init("zisla-drop-preset-\(UUID())"))
        defer { pasteboard.releaseGlobally() }
        #expect(pasteboard.writeObjects([first, first, missing, second].map { $0 as NSURL }))
        let payload = TransferPasteboard.readShelfDropItems(from: pasteboard, includeMissingFiles: true)
        #expect(payload.count == 4)
        var message = ""
        #expect(fixture.actions.performPreset(preset.id, settings: .init(shelfDropPresetsEnabled: false, shelfDropPresets: [preset]), from: .drop(payload),
                                              runner: fixture.runner) { message = $0 } == false)
        #expect(!fixture.actions.isProcessing)
        #expect(try fixture.contents() == ["report.txt"])
        #expect(fixture.actions.performPreset(preset.id, settings: fixture.settings(preset), from: .drop(payload),
                                              runner: fixture.runner) { message = $0 })
        await fixture.actions.task?.value
        #expect(message.hasPrefix(AppLocalization.text("%@：已保存 %ld 个文件，%ld 项失败。%@", preset.name, 2, 1, "")))
        #expect(try fixture.contents() == ["report-2.txt", "report-3.txt", "report.txt"])
        #expect(try fixture.read("report-2.txt") == "first")
        #expect(try fixture.read("report-3.txt") == "second")
        #expect(try fixture.read("report.txt") == "foreign")
        #expect(try String(contentsOf: first, encoding: .utf8) == "first")
        #expect(try String(contentsOf: second, encoding: .utf8) == "second")
        #expect(fixture.shelf.items.isEmpty)
        #expect(try fixture.stagingContents().isEmpty)
    }

    @Test
    func clickingAPresetRequiresExplicitSelectionAndCopiesOnlySelectedItems() async throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let preset = try fixture.preset(.copy)
        let names = ["first.txt", "second.txt", "third.txt"]
        let files = try names.map { try fixture.file($0, text: $0) }
        #expect(fixture.shelf.add(files) == files.count)
        let rows = fixture.shelf.items
        let run: (ShelfDropPreset.ID, [FileShelfItem]) -> Void = { id, chosen in
            fixture.actions.performPreset(id, settings: fixture.settings(preset), from: .selection(chosen),
                                          runner: fixture.runner) { _ in }
        }
        var selection = FileShelfSelection()
        #expect(ShelfModuleView.presetSelectionAction(for: selection, items: rows, run: run) == nil)
        selection.toggleMode()
        #expect(ShelfModuleView.presetSelectionAction(for: selection, items: rows, run: run) == nil)
        selection.toggle(rows[0].id)
        selection.toggle(rows[2].id)
        let click = try #require(ShelfModuleView.presetSelectionAction(for: selection, items: rows, run: run))
        click(preset.id)
        await fixture.actions.task?.value
        #expect(try fixture.contents() == [names[0], names[2]])
        #expect(fixture.shelf.items == rows)
        selection.toggleMode()
        #expect(ShelfModuleView.presetSelectionAction(for: selection, items: rows, run: run) == nil)
    }

    @Test
    func selectionUsesStoredReferencesAndReportsUnsupportedTextWithoutChangingTheShelf() async throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let preset = try fixture.preset(.copy)
        let file = try fixture.file("first.txt", text: "first")
        #expect(fixture.shelf.add(payloads: [.file(file), .text("plain text")]) == 2)
        let selected = fixture.shelf.items
        let moved = fixture.root.appendingPathComponent("moved.txt")
        try FileManager.default.moveItem(at: file, to: moved)
        var message = ""
        #expect(fixture.actions.performPreset(preset.id, settings: fixture.settings(preset),
                                              from: .selection(selected + [selected[0]]),
                                              runner: fixture.runner) { message = $0 })
        await fixture.actions.task?.value
        #expect(try fixture.contents() == ["moved.txt"])
        #expect(try fixture.read("moved.txt") == "first")
        #expect(message.hasPrefix(AppLocalization.text("%@：已保存 %ld 个文件，%ld 项失败。%@", preset.name, 1, 1, "")))
        #expect(fixture.shelf.items == selected)
        #expect(FileManager.default.fileExists(atPath: moved.path))
    }

    @Test
    func configuredZipContainsTheEntireBatchAndKeepsAnExistingArchive() async throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let preset = try fixture.preset(.zip)
        let files = try [fixture.file("-one.txt", text: "one"), fixture.file("folder/two.txt", text: "two")]
        try Data("existing".utf8).write(to: fixture.destination.appendingPathComponent("Archive.zip"))
        let result = try await fixture.runner.run(preset, inputs: files.map(ShelfDropPresetRunner.Input.file), failures: [])
        #expect(result.failures.isEmpty && result.saved == 1)
        #expect(try fixture.read("Archive.zip") == "existing")
        #expect(try fixture.contents() == ["Archive-2.zip", "Archive.zip"])
        let archive = fixture.destination.appendingPathComponent("Archive-2.zip")
        let executable = URL(fileURLWithPath: "/usr/bin/unzip")
        for (name, text) in [("-one.txt", "one"), ("two.txt", "two")] {
            let contents = try await AIAgentProcessRunner.run(executableURL: executable, arguments: ["-p", archive.path, name],
                                                              workingDirectoryURL: fixture.root)
            #expect(contents.status == 0)
            #expect(contents.standardOutput == Data(text.utf8))
        }
    }

    @Test
    func copyingAFolderKeepsItsContentsAndTheOriginal() async throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let file = try fixture.file("assets/a.txt", text: "asset")
        let preset = try fixture.preset(.copy)
        let result = try await fixture.runner.run(preset, inputs: [.file(file.deletingLastPathComponent())], failures: [])
        #expect(result.saved == 1 && result.failures.isEmpty)
        #expect(try fixture.contents() == ["assets"])
        #expect(try fixture.read("assets/a.txt") == "asset")
        #expect(try String(contentsOf: file, encoding: .utf8) == "asset")
    }

    @Test
    func collidingMaxLengthDottedFilenameSavesWithinByteLimit() async throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let longName = "a." + String(repeating: "x", count: 253)
        #expect(longName.utf8.count == 255)
        let source = try fixture.file(longName, text: "payload")
        let preset = try fixture.preset(.copy)

        let first = try await fixture.runner.run(preset, inputs: [.file(source)], failures: [])
        #expect(first.saved == 1 && first.failures.isEmpty)
        let second = try await fixture.runner.run(preset, inputs: [.file(source)], failures: [])
        #expect(second.saved == 1 && second.failures.isEmpty)

        let contents = try fixture.contents()
        #expect(contents.count == 2)
        #expect(contents.contains(longName))
        #expect(contents.contains { $0 != longName && $0.hasSuffix("-2") })
        #expect(contents.allSatisfy { $0.utf8.count <= 255 })
        for name in contents {
            #expect(try fixture.read(name) == "payload")
        }
    }

    @Test
    func destinationErrorsAreSafeAndRecursiveCopiesAreRejected() async throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let file = try fixture.file("seed.txt", text: "seed")
        let manager = FileManager.default
        var preset = try fixture.preset(.copy)
        try manager.setAttributes([.posixPermissions: 0o500], ofItemAtPath: fixture.destination.path)
        await #expect(throws: CocoaError.self) {
            try await fixture.runner.run(preset, inputs: [.file(file)], failures: [])
        }
        try manager.setAttributes([.posixPermissions: 0o700], ofItemAtPath: fixture.destination.path)
        #expect(try fixture.contents().isEmpty)
        let recursive = try await fixture.runner.run(preset, inputs: [.file(fixture.root)], failures: [])
        #expect(recursive.saved == 0 && recursive.failures.count == 1)
        #expect(try fixture.contents().isEmpty)
        preset.destination = .init(bookmark: Data([1, 2, 3]), displayPath: fixture.destination.path)
        await #expect(throws: CocoaError.self) {
            try await fixture.runner.run(preset, inputs: [.file(file)], failures: [])
        }
        #expect(try fixture.contents().isEmpty)
        #expect(try String(contentsOf: file, encoding: .utf8) == "seed")
    }

    @Test
    func destinationFallsBackToMinimalBookmarkAndRejectsInvalidOrMissingTargets() throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let bookmark = try ShelfDropPreset.Destination.makeBookmark(for: fixture.destination) { _ in
            throw CocoaError(.fileReadUnknown)
        }
        let destination = ShelfDropPreset.Destination(bookmark: bookmark, displayPath: fixture.destination.path)
        let resolved = try destination.resolve(presetName: "Fallback")
        #expect(resolved.resolvingSymlinksInPath() == fixture.destination.resolvingSymlinksInPath())

        let fallbackResolved = try destination.resolve(presetName: "Fallback") { _, stale in
            stale = true
            throw CocoaError(.fileReadUnknown)
        }
        #expect(fallbackResolved.resolvingSymlinksInPath() == fixture.destination.resolvingSymlinksInPath())

        #expect(throws: CocoaError.self) {
            try destination.resolve(presetName: "Fallback") { _, _ in
                try #require(URL(string: "https://example.com"))
            }
        }
        #expect(throws: CocoaError.self) {
            try destination.resolve(presetName: "Fallback") { _, stale in
                stale = true
                return fixture.destination
            }
        }

        try FileManager.default.removeItem(at: fixture.destination)
        #expect(throws: CocoaError.self) {
            try destination.resolve(presetName: "Fallback")
        }
    }

    @Test
    func cancellationWaitsForWorkerAndRemovesUncommittedOutput() async throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let preset = try fixture.preset(.zip)
        let file = try fixture.file("seed.txt", text: "seed")
        let existing = fixture.destination.appendingPathComponent("seed.txt.zip")
        try Data("existing".utf8).write(to: existing)
        let (staged, signal) = AsyncStream.makeStream(of: Bool.self)
        var runner = fixture.runner
        runner.archive = { _, output in
            do { try Data([7]).write(to: output) }
            catch {
                signal.yield(false)
                signal.finish()
                throw error
            }
            signal.yield(true)
            signal.finish()
            try await Task.sleep(for: .seconds(30))
        }
        var message = ""
        let dropped: [FileShelfDropItem] = [.content(.file(file))]
        #expect(fixture.actions.performPreset(preset.id, settings: fixture.settings(preset), from: .drop(dropped),
                                              runner: runner) { message = $0 })
        let task = try #require(fixture.actions.task)
        var ready = staged.makeAsyncIterator()
        try #require(await ready.next() == true)
        #expect(fixture.actions.isProcessing && fixture.actions.isCancellable)
        #expect(!fixture.actions.performPreset(preset.id, settings: fixture.settings(preset), from: .drop(dropped),
                                               runner: runner) { _ in Issue.record("Busy drop started") })
        fixture.actions.cancel()
        await task.value
        #expect(!fixture.actions.isProcessing && !fixture.actions.isCancellable)
        #expect(message == AppLocalization.text("已取消操作"))
        #expect(try fixture.contents() == ["seed.txt.zip"])
        #expect(try fixture.read("seed.txt.zip") == "existing")
        #expect(try fixture.stagingContents().isEmpty)
        #expect(try String(contentsOf: file, encoding: .utf8) == "seed")
    }

    @Test
    func presetChipsAndCategorySelectionUnifyCornerRadiusWithIslandGeometry() {
        #expect(ShelfDropPresetBar.chipCornerRadius == IslandSurfaceGeometry.moduleInnerCornerRadius)
        #expect(ShelfModuleView.categorySelectionCornerRadius == IslandSurfaceGeometry.moduleInnerCornerRadius)
        #expect(ShelfDropPresetBar.chipCornerRadius == ShelfModuleView.categorySelectionCornerRadius)
    }

    @Test(arguments: [false, true])
    func shelfLayoutKeepsShareShoulderAndPresetBarWithinIslandContentHeight(presetsEnabled: Bool) throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let presets = presetsEnabled ? [try fixture.preset(.zip)] : []
        let contentWidth = IslandModuleLayout.shelf.islandSize.width - IslandSurfaceGeometry.moduleInset * 2
        let contentHeight = IslandModuleLayout.shelfContentHeight
        let layout = HStack(spacing: IslandModuleLayout.shelfColumnSpacing) {
            Color.clear
                .shareDropTarget(isTargeted: .constant(false), onItems: { _, _ in })
                .frame(width: IslandModuleLayout.shelfShareWidth)
                .frame(maxHeight: .infinity)
            VStack(spacing: 0) {
                Color.clear.frame(height: 30)
                if !presets.isEmpty {
                    ShelfDropPresetBar(presets: presets, contextActions: fixture.actions, onDrop: { _, _ in true })
                }
                Color.clear.frame(height: 34)
                Color.clear.frame(height: 26)
                Hairline()
                EmptyState(symbol: "tray.and.arrow.down", title: "Empty")
                    .shelfDropTarget(isTargeted: .constant(false), onItems: { _ in })
            }
        }
        .frame(width: contentWidth, height: contentHeight)

        let host = NSHostingView(rootView: layout)
        host.sizingOptions = []
        let panel = FileShelfShakeController.makeWindow(
            contentView: host,
            frame: CGRect(x: 0, y: 0, width: contentWidth, height: contentHeight)
        )
        defer { panel.close() }
        host.layoutSubtreeIfNeeded()

        let dropTargets = descendants(of: host).compactMap { $0 as? ShelfDropHostingView }
        let share = try #require(dropTargets.first { $0.registeredDraggedTypes == [.fileURL] })
        let shareFrame = share.convert(share.bounds, to: host)
        #expect(shareFrame == CGRect(x: 0, y: 0, width: IslandModuleLayout.shelfShareWidth, height: contentHeight))

        let shelf = try #require(dropTargets.first { Set($0.registeredDraggedTypes) == Set(TransferPasteboard.shelfDropTypes) })
        let shelfFrame = shelf.convert(shelf.bounds, to: host)
        #expect(shelfFrame.minX == IslandModuleLayout.shelfShareWidth + IslandModuleLayout.shelfColumnSpacing)
        #expect(shelfFrame.minY > 0 && shelfFrame.maxY == contentHeight)

        if presetsEnabled {
            let preset = try #require(dropTargets.first { Set($0.registeredDraggedTypes) == Set(TransferPasteboard.shelfFileDropTypes) })
            let presetFrame = preset.convert(preset.bounds, to: host)
            #expect(presetFrame.minX >= shelfFrame.minX)
            #expect(presetFrame.minY >= 30 - 0.5 && presetFrame.maxY <= 60 + 0.5)
            #expect(presetFrame.maxY <= shelfFrame.minY + 0.5)
            #expect(!presetFrame.intersects(shelfFrame) && !presetFrame.intersects(shareFrame))
        } else {
            #expect(dropTargets.filter { Set($0.registeredDraggedTypes) == Set(TransferPasteboard.shelfFileDropTypes) }.isEmpty)
        }
    }

    @Test(arguments: [AppLanguage.russian, .arabic], [false, true])
    func shelfToolbarKeepsNamedActionsInOneRow(language: AppLanguage, compact: Bool) async throws {
        let releaseAccessibility = EnhancedAccessibilityTestScope.acquire()
        defer { releaseAccessibility() }
        let frame = CGRect(x: 0, y: 0, width: compact ? 132 : 420, height: 30)
        let actions = ShelfBatchActions(canReveal: !compact, onQuickNote: {}, onCopy: {}, onShare: {}, onReveal: {})
            .frame(width: frame.width, height: frame.height)
            .environment(\.locale, language.locale)
            .environment(\.layoutDirection, language.isRightToLeft ? .rightToLeft : .leftToRight)
        let host = NSHostingView(rootView: actions)
        host.sizingOptions = []
        let panel = FileShelfShakeController.makeWindow(contentView: host, frame: frame)
        defer { panel.close() }
        let titles = ["随记", "复制", "分享", "显示"].map { AppLocalization.string($0, language: language) }
        await settleHost(host) {
            accessibilityElement(in: accessibilityObjects(host), title: titles[0], role: .button) != nil
        }
        let objects = accessibilityObjects(host)
        var frames: [CGRect] = []
        for title in titles {
            let button = try #require(accessibilityElement(in: objects, title: title, role: .button))
            let object = try #require(button as? NSObject)
            try #require(object.responds(to: NSSelectorFromString("isAccessibilityEnabled")))
            #expect(object.value(forKey: "isAccessibilityEnabled") as? Bool == (!compact || title != titles.last))
            let bounds = host.convert(panel.convertFromScreen(button.accessibilityFrame()), from: nil)
            #expect(host.bounds.contains(bounds))
            #expect(bounds.width >= 24 && bounds.height >= 24)
            #expect(!frames.contains { $0.intersects(bounds) })
            frames.append(bounds)
        }
        #expect(compact ? frames.allSatisfy { $0.width <= 25 } : frames.allSatisfy { $0.width > 25 })
        #expect(language.isRightToLeft ? frames[0].minX > frames[3].minX : frames[0].minX < frames[3].minX)
    }

    @Test(arguments: [false, true])
    func addButtonAlignsWithThePresetTitleAndPrecedesTheList(hasPreset: Bool) async throws {
        let releaseAccessibility = EnhancedAccessibilityTestScope.acquire()
        defer { releaseAccessibility() }
        let preset = ShelfDropPreset(name: "Preset fixture", action: .zip,
                                     destination: .init(bookmark: Data(), displayPath: "/private/tmp"))
        let title = AppLocalization.text("投放预设")
        let addTitle = AppLocalization.text("添加投放预设")
        let frame = CGRect(x: 0, y: 0, width: 500, height: 160)
        let layout = VStack(spacing: 0) {
            HStack(spacing: 10) {
                Color.clear.frame(width: 32, height: 32)
                Text(title).font(.system(size: 13, weight: .medium))
                Spacer()
            }
            .padding(.leading, 4)
            .frame(maxWidth: .infinity, minHeight: 56)
            ShelfDropPresetSettings(presets: .constant(hasPreset ? [preset] : []))
        }
        .frame(width: frame.width, height: frame.height, alignment: .top)
        let host = NSHostingView(rootView: layout)
        host.sizingOptions = []
        let panel = FileShelfShakeController.makeWindow(contentView: host, frame: frame)
        defer { panel.close() }
        await settleHost(host) {
            accessibilityElement(in: accessibilityObjects(host), title: addTitle, role: .button) != nil
        }

        let objects = accessibilityObjects(host)
        let titleElement = try #require(accessibilityElement(in: objects, title: title, role: .staticText))
        let addButton = try #require(accessibilityElement(in: objects, title: addTitle, role: .button))
        let titleFrame = host.convert(panel.convertFromScreen(titleElement.accessibilityFrame()), from: nil)
        let buttonFrame = host.convert(panel.convertFromScreen(addButton.accessibilityFrame()), from: nil)
        #expect(abs(buttonFrame.minX - titleFrame.minX) < 1)
        #expect(buttonFrame.minY >= titleFrame.maxY)
        if hasPreset {
            let presetElement = try #require(accessibilityElement(in: objects, title: preset.name, role: .staticText))
            let presetFrame = host.convert(panel.convertFromScreen(presetElement.accessibilityFrame()), from: nil)
            #expect(buttonFrame.maxY <= presetFrame.minY)
        }
    }

    @Test(arguments: [AppLanguage.simplifiedChinese, AppLanguage.english])
    func destinationRowPlacesTitleAndPathBesideTopTrailingChangeButton(language: AppLanguage) async throws {
        let releaseAccessibility = EnhancedAccessibilityTestScope.acquire()
        defer { releaseAccessibility() }
        let longPath = "/Users/example/Documents/Releases/2026/VeryLongNestedOutputDirectory/Subfolder/ArchiveTarget/ExtraSegment/MoreDepth"
        var buttonFrames: [CGRect] = []
        for path in [nil, longPath] as [String?] {
            var changeCount = 0
            let row = ShelfDropPresetDestinationRow(destinationPath: path) { changeCount += 1 }
                .padding(20)
                .frame(width: 440, height: 120, alignment: .top)
                .environment(\.locale, language.locale)
            let host = NSHostingView(rootView: row)
            host.sizingOptions = []
            let panel = FileShelfShakeController.makeWindow(contentView: host, frame: CGRect(x: 0, y: 0, width: 440, height: 120))
            defer { panel.close() }
            let titleText = AppLocalization.string("选择目标文件夹", language: language)
            let changeTitle = AppLocalization.string("修改", language: language)
            let detailText = path ?? AppLocalization.string("未选择", language: language)
            await settleHost(host) {
                accessibilityElement(in: accessibilityObjects(host), title: changeTitle, role: .button) != nil
            }

            let objects = accessibilityObjects(host)
            let titleElement = try #require(accessibilityElement(in: objects, title: titleText, role: .staticText))
            let detailElement = try #require(accessibilityElement(in: objects, title: detailText, role: .staticText))
            let changeButton = try #require(accessibilityElement(in: objects, title: changeTitle, role: .button))
            #expect(accessibilityElement(in: objects, title: titleText, role: .button) == nil,
                    "Destination title must be a static label, not a button.")

            let titleFrame = host.convert(panel.convertFromScreen(titleElement.accessibilityFrame()), from: nil)
            let detailFrame = host.convert(panel.convertFromScreen(detailElement.accessibilityFrame()), from: nil)
            let buttonFrame = host.convert(panel.convertFromScreen(changeButton.accessibilityFrame()), from: nil)
            buttonFrames.append(buttonFrame)

            #expect(detailFrame.minY > titleFrame.minY, "Path must sit below the title: title=\(titleFrame), detail=\(detailFrame)")
            #expect(buttonFrame.minX > titleFrame.maxX, "Change button must sit to the right of the title: \(buttonFrame) vs \(titleFrame)")
            #expect(buttonFrame.maxX >= host.bounds.maxX - 24, "Change button must align to the trailing edge: \(buttonFrame)")
            #expect(buttonFrame.minY <= 26, "Change button must stay top-aligned in the row: \(buttonFrame)")

            try performPress(changeButton)
            #expect(changeCount == 1)
        }
        #expect(abs(buttonFrames[0].minY - buttonFrames[1].minY) < 1,
                "Multi-line paths must not push the top-aligned Change button downward: \(buttonFrames)")
    }

    private func performPress(_ element: any NSAccessibilityElementProtocol) throws {
        let buttonObject = try #require(element as? NSObject)
        let pressAction = NSSelectorFromString("accessibilityPerformPress")
        try #require(buttonObject.responds(to: pressAction))
        buttonObject.performSelector(onMainThread: pressAction, with: nil, waitUntilDone: true)
    }

    private func settleHost(_ host: NSView, until isReady: () -> Bool) async {
        let deadline = ContinuousClock.now.advanced(by: .seconds(2))
        repeat {
            for _ in 0..<3 {
                host.layoutSubtreeIfNeeded()
                await withCheckedContinuation { continuation in DispatchQueue.main.async { continuation.resume() } }
            }
            if isReady() || ContinuousClock.now >= deadline { return }
            await withCheckedContinuation { continuation in
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.01) { continuation.resume() }
            }
        } while true
    }

    private func accessibilityObjects(_ object: NSObject) -> [NSObject] {
        guard object.responds(to: NSSelectorFromString("accessibilityChildren")) else { return [object] }
        return [object] + (object.value(forKey: "accessibilityChildren") as? [NSObject] ?? [])
            .flatMap { accessibilityObjects($0) }
    }

    private func accessibilityElement(
        in objects: [NSObject], title: String, role: NSAccessibility.Role
    ) -> (any NSAccessibilityElementProtocol)? {
        objects.first { object in
            object.responds(to: NSSelectorFromString("accessibilityRole"))
                && object.value(forKey: "accessibilityRole") as? String == role.rawValue
                && ["accessibilityLabel", "accessibilityValue", "accessibilityTitle"].contains { key in
                    object.responds(to: NSSelectorFromString(key)) && object.value(forKey: key) as? String == title
                }
        } as? any NSAccessibilityElementProtocol
    }

    private func descendants(of view: NSView) -> [NSView] {
        view.subviews.flatMap { [$0] + descendants(of: $0) }
    }

    struct Fixture {
        let root: URL
        let destination: URL
        let scratch: URL
        let shelf: FileShelfStore
        let actions: ShelfContextActions
        let runner = ShelfDropPresetRunner(imageService: ImageProcessingService(executableURL: nil))

        @MainActor
        init() throws {
            let dir = FileManager.default.temporaryDirectory.appendingPathComponent("zisla-shelf-presets-\(UUID())", isDirectory: true)
            root = dir
            destination = dir.appendingPathComponent("output", isDirectory: true)
            scratch = dir.appendingPathComponent("staging", isDirectory: true)
            do {
                try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)
                try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: false)
            } catch {
                try? FileManager.default.removeItem(at: dir)
                throw error
            }
            shelf = FileShelfStore(storageURL: dir.appendingPathComponent("shelf.json"))
            actions = ShelfContextActions(shelf: shelf, temporaryDirectory: scratch)
        }

        func preset(_ action: ShelfDropPreset.Action, format: ImageOutputFormat? = nil) throws -> ShelfDropPreset {
            ShelfDropPreset(name: "Release assets", action: action, destination: try .init(directory: destination),
                            imageFormatIdentifier: format?.rawValue)
        }

        func settings(_ preset: ShelfDropPreset) -> FeatureSettings {
            FeatureSettings(shelfDropPresetsEnabled: true, shelfDropPresets: [preset])
        }

        func file(_ name: String, text: String) throws -> URL {
            let url = root.appendingPathComponent(name)
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(text.utf8).write(to: url)
            return url
        }

        func read(_ name: String) throws -> String { try String(contentsOf: destination.appendingPathComponent(name), encoding: .utf8) }
        func contents() throws -> [String] { try FileManager.default.contentsOfDirectory(atPath: destination.path).sorted() }
        func stagingContents() throws -> [String] { try FileManager.default.contentsOfDirectory(atPath: scratch.path) }
        func remove() { try? FileManager.default.removeItem(at: root) }
    }
}

@Suite(.enabled(if: ProcessInfo.processInfo.environment["ZISLA_IMAGE_TOOLS_INTEGRATION"] == "1"))
struct ShelfDropPresetImageIntegrationTests {
    @Test @MainActor
    func resizeKeepsAspectRatioAndDoesNotEnlargeSmallImages() async throws {
        let fixture = try ShelfDropPresetTests.Fixture()
        defer { fixture.remove() }
        let large = fixture.root.appendingPathComponent("large.png")
        let small = fixture.root.appendingPathComponent("small.png")
        let largePNG = try Self.png(width: 24)
        let smallPNG = try Self.png(width: 4)
        try largePNG.write(to: large)
        try smallPNG.write(to: small)
        var preset = try fixture.preset(.resize)
        preset.imageMaximumDimension = 6
        let runner = ShelfDropPresetRunner(imageService: ImageProcessingService(executableURL: URL(fileURLWithPath: "/opt/homebrew/bin/vips")))
        let report = try await runner.run(preset, inputs: [.file(large)], failures: [])
        #expect(report.saved == 1 && report.failures.isEmpty)
        preset.imageMaximumDimension = 24
        let smallReport = try await runner.run(preset, inputs: [.file(small)], failures: [])
        #expect(smallReport.saved == 1 && smallReport.failures.isEmpty)
        for (name, width, height) in [("large.png", 6, 3), ("small.png", 4, 12)] {
            let source = try #require(CGImageSourceCreateWithURL(fixture.destination.appendingPathComponent(name) as CFURL, nil))
            let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
            #expect(image.width == width && image.height == height)
        }
        #expect(try Data(contentsOf: large) == largePNG)
        #expect(try Data(contentsOf: small) == smallPNG)
    }

    private static func png(width: Int) throws -> Data {
        let bitmap = try #require(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: 12, bitsPerSample: 8,
                                                   samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                                   bytesPerRow: 0, bitsPerPixel: 0))
        let pixels = try #require(bitmap.bitmapData)
        pixels.initialize(repeating: 255, count: bitmap.bytesPerRow * bitmap.pixelsHigh)
        return try #require(bitmap.representation(using: .png, properties: [:]))
    }

    @Test @MainActor
    func presetConvertsSupportedImagesAndReportsUnsupportedAndCorruptInputs() async throws {
        #if arch(arm64)
            let executable = URL(fileURLWithPath: "/opt/homebrew/bin/vips")
        #else
            let executable = URL(fileURLWithPath: "/usr/local/bin/vips")
        #endif
        let fixture = try ShelfDropPresetTests.Fixture()
        defer { fixture.remove() }
        let preset = try fixture.preset(.convert, format: .jpeg)
        let bitmap = try #require(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 18, pixelsHigh: 24, bitsPerSample: 8,
                                                   samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                                   bytesPerRow: 0, bitsPerPixel: 0))
        let pixels = try #require(bitmap.bitmapData)
        pixels.initialize(repeating: 255, count: bitmap.bytesPerRow * bitmap.pixelsHigh)
        let png = try #require(bitmap.representation(using: .png, properties: [:]))
        let photo = fixture.root.appendingPathComponent("image.png")
        try png.write(to: photo)
        let text = try fixture.file("unrelated.txt", text: "text")
        let corrupt = try fixture.file("bad.png", text: "not a PNG")
        let prior = fixture.destination.appendingPathComponent("image.jpg")
        try Data("existing".utf8).write(to: prior)
        let runner = ShelfDropPresetRunner(imageService: ImageProcessingService(executableURL: executable))
        let result = try await runner.run(preset, inputs: [photo, text, corrupt].map(ShelfDropPresetRunner.Input.file), failures: [])
        #expect(result.saved == 1)
        #expect(result.failures.count == 2)
        #expect(try fixture.contents() == ["image-2.jpg", "image.jpg"])
        let output = fixture.destination.appendingPathComponent("image-2.jpg")
        let source = try #require(CGImageSourceCreateWithURL(output as CFURL, nil))
        #expect(CGImageSourceGetType(source) == UTType.jpeg.identifier as CFString)
        let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
        #expect(image.width == 18 && image.height == 24)
        #expect(try fixture.read("image.jpg") == "existing")
        #expect(try Data(contentsOf: photo) == png)
    }
}

@Suite(.enabled(if: ProcessInfo.processInfo.environment["ZISLA_RUN_AUDIO_TOOL_TESTS"] == "1"))
struct ShelfDropPresetAudioIntegrationTests {
    @Test @MainActor
    func audioConversionPreservesConflictsAndReportsCorruptInputs() async throws {
        let fixture = try ShelfDropPresetTests.Fixture()
        defer { fixture.remove() }
        let source = fixture.root.appendingPathComponent("tone.wav")
        let tools = try AudioProcessingService.resolveTools()
        let generated = try await AIAgentProcessRunner.run(executableURL: tools.ffmpeg,
                                                           arguments: ["-v", "error", "-f", "lavfi", "-i", "sine=frequency=440:duration=0.15", "-y", source.path],
                                                           workingDirectoryURL: fixture.root)
        #expect(generated.status == 0)
        let original = try Data(contentsOf: source)
        let corrupt = try fixture.file("corrupt.wav", text: "invalid audio")
        try Data("existing".utf8).write(to: fixture.destination.appendingPathComponent("tone.m4a"))
        var preset = try fixture.preset(.audioConvert)
        preset.audioFormatIdentifier = "m4a"
        let report = try await fixture.runner.run(preset, inputs: [.file(source), .file(corrupt)], failures: [])
        #expect(report.saved == 1 && report.failures.count == 1)
        #expect(try fixture.contents() == ["tone-2.m4a", "tone.m4a"])
        #expect(try fixture.read("tone.m4a") == "existing")
        #expect(try Data(contentsOf: source) == original)
        let summary = try await AudioProcessingService().inspect(fixture.destination.appendingPathComponent("tone-2.m4a"))
        #expect(summary.duration > 0 && summary.sampleRate == 48_000)
    }
}
