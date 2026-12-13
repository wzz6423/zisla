import AppKit
import AVFoundation
import Foundation
import Testing
import ZislaCore
import ZislaKit
@testable import Zisla

@MainActor
struct PetMediaImportIntegrationTests {
    private let removalFileManager = PetRemovalFileManager()

    @Test(arguments: ["mp4", "mov"])
    func videoContainersProducePlayableOwnedPetSprites(container: String) async throws {
        let fixture = try RecordingMultitrackTestFixture()
        defer { fixture.remove() }
        let movie = try await fixture.createVideo(duration: 1)
        let source: URL
        if container == "mov" {
            source = fixture.directory.appendingPathComponent("pet.mov")
            let exporter = try #require(AVAssetExportSession(asset: AVURLAsset(url: movie), presetName: AVAssetExportPresetPassthrough))
            exporter.outputURL = source
            exporter.outputFileType = .mov
            await exporter.export()
            try #require(exporter.status == .completed)
        } else { source = movie }
        let pets = fixture.root.appendingPathComponent("pets/user_pets")
        let original = try Data(contentsOf: source)
        let entry = try await PetMediaImporter.importPet(from: source, name: "Video Pet", directory: pets)
        #expect(try Data(contentsOf: pets.appendingPathComponent(entry.id + "/original." + container)) == original)
        try FileManager.default.removeItem(at: source)
        let sprite = try #require(PetLibrary.loadSelectedSprite(for: entry.id, userPetsDirectory: pets))
        #expect(sprite.frames == 12)
        #expect(sprite.frameSize == CGSize(width: 64, height: 48))
        #expect(sprite.fps == 12)
        let first = try #require(sprite.frame(at: 0).cgImage(forProposedRect: nil, context: nil, hints: nil))
        let last = try #require(sprite.frame(at: 8).cgImage(forProposedRect: nil, context: nil, hints: nil))
        #expect(try RecordingMultitrackTestFixture.pixel(first, x: 32, y: 24)[0] > 200)
        #expect(try RecordingMultitrackTestFixture.pixel(last, x: 32, y: 24)[2] > 200)
        #expect(try FileManager.default.contentsOfDirectory(atPath: pets.path) == [entry.id])

        var settings = FeatureSettings(petEnabled: false, petID: entry.id, petSide: .right)
        var expected = settings
        expected.petID = FeatureSettings.default.petID
        try SettingsView.removePet(id: entry.id, settings: &settings, userPetsDirectory: pets, fileManager: removalFileManager)
        #expect(settings == expected)
        #expect(try FileManager.default.contentsOfDirectory(atPath: pets.path).isEmpty)
        #expect(PetLibrary.loadSprite(for: entry.id, userPetsDirectory: pets) == nil)
        let fallback = try #require(PetLibrary.loadSelectedSprite(for: settings.petID, userPetsDirectory: pets))
        let builtin = try #require(PetLibrary.loadSprite(for: FeatureSettings.default.petID, userPetsDirectory: pets))
        #expect(fallback.image.tiffRepresentation == builtin.image.tiffRepresentation)
    }

    @Test
    func failedPetRemovalPreservesSettingsAndAllowsRetry() async throws {
        let fixture = try RecordingMultitrackTestFixture()
        defer { fixture.remove() }
        let source = try await fixture.createVideo(duration: 1)
        let pets = fixture.root.appendingPathComponent("pets/user_pets")
        let entry = try await PetMediaImporter.importPet(from: source, name: "Retained", directory: pets)
        var settings = FeatureSettings(petID: "bear", petSelectionMode: .randomRotation,
                                       petRandomPool: ["bear", entry.id], petSide: .right)
        let before = settings
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: pets.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: pets.path) }

        #expect(throws: (any Error).self) {
            try SettingsView.removePet(id: entry.id, settings: &settings, userPetsDirectory: pets, fileManager: removalFileManager)
        }
        #expect(settings == before)
        #expect(PetLibrary.entry(for: entry.id, userPetsDirectory: pets) == entry)
        #expect(PetLibrary.loadSprite(for: entry.id, userPetsDirectory: pets) != nil)
        #expect(FileManager.default.fileExists(atPath: source.path))

        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: pets.path)
        try SettingsView.removePet(id: entry.id, settings: &settings, userPetsDirectory: pets, fileManager: removalFileManager)
        #expect(settings.petID == before.petID)
        #expect(settings.petRandomPool == ["bear"])
        #expect(settings.petSide == before.petSide)
        #expect(settings.petEnabled == before.petEnabled)
        #expect(try FileManager.default.contentsOfDirectory(atPath: pets.path).isEmpty)
    }

    @Test(arguments: [30.0, 30.25])
    func videoDurationLimitIsEnforcedBeforeConversion(duration: Double) async throws {
        let fixture = try RecordingMultitrackTestFixture()
        defer { fixture.remove() }
        let source = try await fixture.createVideo(duration: duration)
        let pets = fixture.root.appendingPathComponent("pets/user_pets")
        if duration > PetMediaImporter.maximumDuration {
            await #expect(throws: PetMediaImportError.tooLong) {
                try await PetMediaImporter.importPet(from: source, name: "Long video", directory: pets)
            }
            #expect(try FileManager.default.contentsOfDirectory(atPath: pets.path).isEmpty)
        } else {
            let entry = try await PetMediaImporter.importPet(from: source, name: "30 seconds", directory: pets)
            let sprite = try #require(PetLibrary.loadSprite(for: entry.id, userPetsDirectory: pets))
            #expect(sprite.frames == 360)
            #expect(sprite.fps == 12)
        }
        #expect(FileManager.default.fileExists(atPath: source.path))
    }

    @Test
    func audioOnlyFilesAreRejectedAndCleanedUp() async throws {
        let fixture = try RecordingMultitrackTestFixture()
        defer { fixture.remove() }
        let source = try fixture.createTone()
        let pets = fixture.root.appendingPathComponent("pets/user_pets")
        await #expect(throws: PetMediaImportError.unsupportedMedia) {
            try await PetMediaImporter.importPet(from: source, name: "Audio", directory: pets)
        }
        #expect(try FileManager.default.contentsOfDirectory(atPath: pets.path).isEmpty)
        #expect(FileManager.default.fileExists(atPath: source.path))
    }

    @Test(arguments: AppLanguage.allCases)
    func petSettingsStringsResolveInEveryLanguage(language: AppLanguage) throws {
        let package = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let settingsSource = try String(contentsOf: package.appendingPathComponent("Sources/Zisla/SettingsView.swift"), encoding: .utf8)
        let petContent = try #require(settingsSource.range(of: "private var petContent:"))
        let removePet = try #require(settingsSource.range(of: "static func removePet("))
        let sources = try ["Zisla/PetImportView.swift", "Zisla/PetSelectionView.swift", "ZislaKit/PetMediaImporter.swift"].map {
            try String(contentsOf: package.appendingPathComponent("Sources/" + $0), encoding: .utf8)
        }.joined(separator: "\n") + String(settingsSource[petContent.lowerBound..<removePet.lowerBound])
        let expression = try NSRegularExpression(pattern: #"(?:AppLocalization\.(?:text|string|format)\(|AppLocalized(?:Format)?Text\(|title: |detail: |\? |: )"([^"]*[\p{Han}][^"]*)""#)
        let keys = Set(expression.matches(in: sources, range: NSRange(sources.startIndex..., in: sources)).compactMap {
            Range($0.range(at: 1), in: sources).map { String(sources[$0]) }
        })
        #expect(Set(["宠物模式", "固定宠物", "随机轮换", "切换间隔", "每天随机", "自定义", "随机范围", "选择宠物", "全选", "全不选", "导入宠物", "移除"]).isSubset(of: keys))
        #expect(AppLanguage.allCases.count == 17)
        let placeholders = try NSRegularExpression(pattern: #"%(?:\d+\$)?(?:ld|@)"#)
        let localization = package.appendingPathComponent("Resources/Localization")
        let table = try #require(NSDictionary(contentsOf: localization.appendingPathComponent(language.rawValue + ".lproj/Localizable.strings")) as? [String: String])
        let english = try #require(NSDictionary(contentsOf: localization.appendingPathComponent("en.lproj/Localizable.strings")) as? [String: String])
        for key in keys {
            let value = try #require(table[key], "Missing \(key) in \(language.rawValue)")
            #expect(!value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            #expect(AppLocalization.string(key, language: language) == value)
            let expectedPlaceholders = placeholders.matches(in: key, range: NSRange(key.startIndex..., in: key)).map {
                (key as NSString).substring(with: $0.range)
            }.sorted()
            let actualPlaceholders = placeholders.matches(in: value, range: NSRange(value.startIndex..., in: value)).map {
                (value as NSString).substring(with: $0.range)
            }.sorted()
            #expect(actualPlaceholders == expectedPlaceholders, "Mismatched placeholders for \(key) in \(language.rawValue)")
            if language != .english, language != .simplifiedChinese, language != .traditionalChinese {
                #expect(value != english[key])
            }
        }
        #expect(AppLocalization.string("导入宠物", language: .english) == "Import Pet")
        #expect(AppLocalization.string("导入宠物", language: .arabic) == "استيراد حيوان أليف")
        #expect(AppLocalization.string("移除", language: .english) == "Remove")
        #expect(AppLocalization.string("全不选", language: .english) == "Deselect All")
        #expect(AppLocalization.string("全不选", language: .simplifiedChinese) == "全不选")
    }

    @Test
    func petCatalogAndManagementStayInlineInSettings() throws {
        let sources = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Sources/Zisla")
        let settings = try String(contentsOf: sources.appendingPathComponent("SettingsView.swift"), encoding: .utf8)
        let start = try #require(settings.range(of: "private var petContent:"))
        let end = try #require(settings.range(of: "static func removePet("))
        let content = String(settings[start.lowerBound..<end.lowerBound])
        #expect(!content.contains("isPetSelectionPresented"), "The pet catalog must be visible without opening a sheet")
        #expect(!content.contains("Picker(AppLocalization.text(\"当前宠物\")"), "Pet selection must not be collapsed into a menu")
        #expect(content.contains("onImport: choosePetMedia"), "Import must be available inside the pet catalog")
        #expect(content.contains("onRemove:"), "Removal must be available inside the pet catalog")
        let mode = try #require(content.range(of: "title: \"宠物模式\""))
        let randomMode = try #require(content.range(of: "if !isFixed {"))
        let interval = try #require(content.range(of: "title: \"切换间隔\""))
        let duration = try #require(content.range(of: "DurationIntervalControl(interval:"))
        let side = try #require(content.range(of: "title: \"在岛的哪一侧\""))
        let current = try #require(content.range(of: "title: \"当前宠物\""))
        #expect(mode.lowerBound < randomMode.lowerBound && randomMode.lowerBound < interval.lowerBound,
                "Rotation Interval must follow Pet Mode and remain restricted to random mode")
        #expect(interval.lowerBound < duration.lowerBound && duration.lowerBound < side.lowerBound,
                "The custom duration controls must stay with Rotation Interval above the side selector")
        #expect(side.lowerBound < current.lowerBound, "The side selector must stay above the pet catalog")
    }
}

private final class PetRemovalFileManager: FileManager, @unchecked Sendable {
    override func trashItem(at url: URL, resultingItemURL _: AutoreleasingUnsafeMutablePointer<NSURL?>?) throws {
        let trash = url.deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("trash", isDirectory: true)
        try createDirectory(at: trash, withIntermediateDirectories: true)
        let destination = trash.appendingPathComponent(url.lastPathComponent)
        try moveItem(at: url, to: destination)
    }
}
