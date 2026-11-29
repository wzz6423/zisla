import AppKit
import Foundation
import Testing
import ZislaCore
import ZislaKit

@testable import Zisla

@MainActor
struct DesktopPinTests {
    @Test
    func clipboardEditPreservesItsSourceAndSurvivesPinningAgain() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = DesktopPinStore(directory: directory)
        let item = ClipboardHistoryItem(content: .text("copied text"))
        var pin = try store.pin(.clipboard(item.id, item.content))

        pin.source = .clipboard(item.id, .text("edited desktop copy"))
        try store.update(pin)
        let reopened = DesktopPinStore(directory: directory)
        #expect(try reopened.pin(.clipboard(item.id, item.content)) == pin)
        #expect(reopened.pins == [pin])

        try reopened.remove(pin.id)
        let empty = DesktopPinStore(directory: directory)
        try empty.load()
        #expect(empty.pins.isEmpty)
        #expect(item.content == .text("copied text"))
    }

    @Test
    func writeFailureDoesNotReplaceAnExistingCopy() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = DesktopPinStore(directory: directory)
        let source = UUID()
        let original = try store.pin(.clipboard(source, .text("original")))
        let target = directory.appendingPathComponent(original.id.uuidString + ".json")
        let retainedData = try Data(contentsOf: target)
        try FileManager.default.removeItem(at: target)
        try FileManager.default.createDirectory(at: target, withIntermediateDirectories: false)

        var edited = original
        edited.source = .clipboard(source, .text("failed edit"))
        #expect(throws: (any Error).self) { try store.update(edited) }
        #expect(store.pins == [original])

        try FileManager.default.removeItem(at: target)
        try retainedData.write(to: target)
        let reopened = DesktopPinStore(directory: directory)
        try reopened.load()
        #expect(reopened.pins == [original])
    }

    @Test
    func damagedPinDoesNotDiscardOtherRecords() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let valid = try DesktopPinStore(directory: directory).pin(.shelf(UUID()))
        let damaged = directory.appendingPathComponent(UUID().uuidString + ".json")
        try Data("partial record".utf8).write(to: damaged)

        let reopened = DesktopPinStore(directory: directory)
        #expect(throws: DecodingError.self) { try reopened.load() }
        #expect(reopened.pins == [valid])
        _ = try reopened.pin(.quickNote("note-id"))
        #expect(try Data(contentsOf: damaged) == Data("partial record".utf8))
    }

    @Test
    func switchHidesSourcesAndRemembersTheSavedPreference() throws {
        var settings = try JSONDecoder().decode(FeatureSettings.self, from: Data("{}".utf8))
        let agenda = try #require(CalendarItemReference(CalendarEventSnapshot(
            id: "event", title: "Review", startDate: .distantPast, endDate: .distantFuture,
            isAllDay: false, calendarTitle: "Work", sourceIdentifier: "event"
        )))
        let sources: [DesktopPinSource] = [.shelf(UUID()), .clipboard(UUID(), .text("text")), .quickNote("note"), .agenda(agenda)]
        #expect(sources.allSatisfy(DesktopPinController.EnabledSources(settings).contains))
        settings.desktopPinsEnabled = false
        let restored = try JSONDecoder().decode(FeatureSettings.self, from: JSONEncoder().encode(settings))
        #expect(!sources.contains(where: DesktopPinController.EnabledSources(restored).contains))
        settings.desktopPinsEnabled = true
        settings.clipboardHistoryEnabled = false
        #expect(sources.filter(DesktopPinController.EnabledSources(settings).contains) == [sources[0], sources[2], sources[3]])
    }

    @Test
    func longPreviewRetainsBothEndsAndWholeGraphemes() {
        let family = "👩‍👩‍👧‍👦"
        let text = "Start \(family)\n" + String(repeating: "middle ", count: 80) + "\nEnd \(family)"
        let excerpt = DesktopPinExcerpt(text)
        #expect(excerpt.head.hasPrefix("Start \(family)"))
        #expect(excerpt.tail.hasSuffix("End \(family)"))
        #expect(excerpt.head.count <= 96 && excerpt.tail.count <= 96)
        #expect(DesktopPinExcerpt("heading\ntrailer").head == "heading")
        #expect(DesktopPinExcerpt("heading\ntrailer").tail == "trailer")
    }

    @Test
    func aPinnedNoteEditorNeverFollowsTheFallbackSelection() {
        #expect(QuickNoteExpandedView.editorNoteID(pinned: "pin", selected: "pin") == "pin")
        #expect(QuickNoteExpandedView.editorNoteID(pinned: "pin", selected: "other note") == nil)
        #expect(QuickNoteExpandedView.editorNoteID(pinned: nil, selected: "other note") == "other note")
    }

    @Test
    func restoredPositionStaysWithinAnExternalScreen() {
        let bounds = CGRect(x: -1_200, y: -100, width: 1_000, height: 800)
        let offscreen = CGRect(x: -10, y: -200, width: 296, height: 188)
        #expect(DesktopPinWindow.clampedFrame(offscreen, in: bounds) == CGRect(x: -496, y: -100, width: 296, height: 188))
    }
}

struct DesktopPinLocalizationTests {
    @Test(arguments: AppLanguage.allCases)
    func translatesAllDesktopPinLabels(language: AppLanguage) throws {
        let keys = ["桌面固定", "固定到桌面", "原内容已不可用", "原内容已修改，请重新编辑", "请输入文本", "编辑日程"]
        let directory = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let file = directory.appendingPathComponent("Resources/Localization/\(language.rawValue).lproj/Localizable.strings")
        let table = try #require(NSDictionary(contentsOf: file) as? [String: String])
        for key in keys {
            let value = try #require(table[key], "\(language.rawValue): \(key)")
            #expect(!value.isEmpty)
            #expect(AppLocalization.string(key, language: language) == value)
            if language != .simplifiedChinese { #expect(value != key) }
        }
        let matches = SettingsSearchIndex.results(for: AppLocalization.string("桌面固定", language: language),
                                                  settings: .default, locale: language.locale)
        #expect(matches.contains { $0.section == .features && $0.anchor == .row("桌面固定") })
    }
}
