import AppKit
import Foundation
import ImageIO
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
            #expect(!legacy.shelfDropPresetsEnabled && legacy.shelfDropPresets.isEmpty)
        }
        let fixture = try Fixture()
        defer { fixture.remove() }
        let suite = "zisla-drop-preset-tests-\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let settings = FeatureSettingsStore(defaults: defaults)
        #expect(!settings.settings.shelfDropPresetsEnabled)
        let preset = try fixture.preset(.convert, format: .jpeg)
        settings.settings.shelfDropPresets = [preset]
        settings.flushPendingChanges()
        let restored = FeatureSettingsStore(defaults: defaults)
        #expect(restored.settings.shelfDropPresets == [preset])
        #expect(restored.settings.activeShelfDropPresets.isEmpty)
        restored.settings.shelfDropPresetsEnabled = true
        #expect(restored.settings.activeShelfDropPresets == [preset])
        restored.settings.fileShelfEnabled = false
        #expect(restored.settings.activeShelfDropPresets.isEmpty)
        #expect(restored.settings.shelfDropPresets == [preset])
        let directory = try restored.settings.shelfDropPresets[0].destination.resolve(presetName: preset.name)
        #expect(directory.resolvingSymlinksInPath() == fixture.destination.resolvingSymlinksInPath())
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
        #expect(fixture.actions.performPreset(preset.id, settings: .init(shelfDropPresets: [preset]), from: .drop(payload),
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
