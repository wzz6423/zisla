import AppKit
import CoreGraphics
import Foundation
import SwiftUI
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
        #expect(!pin.isAlwaysOnTop)

        pin.isAlwaysOnTop = true
        try store.update(pin)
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
    func aSavedPinWithoutAnAlwaysOnTopSettingStaysOnTheDesktop() throws {
        let id = UUID()
        let oldRecord = Data("""
        {"id":"\(id.uuidString)","source":{"quickNote":{"_0":"note-id"}}}
        """.utf8)
        let pin = try JSONDecoder().decode(DesktopPin.self, from: oldRecord)
        #expect(pin.id == id)
        #expect(pin.source == .quickNote("note-id"))
        #expect(!pin.isAlwaysOnTop)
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

    @Test
    func previewUsesTheDesktopLayerBelowRegularWindows() {
        #expect(DesktopPinPanel.desktopLevel.rawValue > Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)
        #expect(DesktopPinPanel.desktopLevel.rawValue < NSWindow.Level.normal.rawValue)
    }

    @Test
    func alwaysOnTopSwitchesWindowLayersAndSurvivesLosingEditorFocus() throws {
        _ = NSApplication.shared
        let id = UUID()
        let language = AppLanguageStore(defaults: try #require(UserDefaults(suiteName: "DesktopPinTests.\(id)")))
        let window = DesktopPinWindow(
            id: id, sourceTitle: "中转站", sourceSymbol: "tray.full", languageStore: language,
            initialFrame: CGRect(origin: CGPoint(x: 100, y: 100), size: DesktopPinWindow.size),
            focus: {}, edit: {}, save: {}, toggleAlwaysOnTop: {}, unpin: {}
        )
        defer {
            window.close()
            DesktopPinWindow.removeSavedFrame(for: id)
        }
        let panel = window.panel
        let desktopSpaces = panel.collectionBehavior
        #expect(panel.level == DesktopPinPanel.desktopLevel)
        window.setAlwaysOnTop(true)
        #expect(window.isAlwaysOnTop)
        #expect(panel.level.rawValue > NSWindow.Level.floating.rawValue)
        #expect(panel.collectionBehavior.contains([.canJoinAllSpaces, .fullScreenAuxiliary, .canJoinAllApplications]))
        #expect(!panel.isKeyWindow && !panel.isVisible)

        panel.isEditing = true
        window.windowDidBecomeKey(Notification(name: NSWindow.didBecomeKeyNotification, object: panel))
        #expect(panel.level == WindowPlacement.modalWindowLevel)
        window.windowDidResignKey(Notification(name: NSWindow.didResignKeyNotification, object: panel))
        #expect(panel.level == IslandPanel.onTopLevel)

        window.setAlwaysOnTop(false)
        #expect(!window.isAlwaysOnTop)
        #expect(panel.level == DesktopPinPanel.desktopLevel)
        #expect(panel.collectionBehavior == desktopSpaces)
    }

    @Test
    func newPinsUseSeparateSlotsOnTheRightSideOfTheDisplay() {
        let screen = CGRect(x: -1_200, y: -100, width: 1_200, height: 750)
        let size = DesktopPinWindow.size
        let first = DesktopPinWindow.initialFrame(in: screen, occupied: [])
        #expect(first.maxX == screen.maxX - 24)
        #expect(first.maxY == screen.maxY - 24)
        let second = DesktopPinWindow.initialFrame(in: screen, occupied: [first])
        #expect(second.minX == first.minX)
        #expect(second.minY == first.minY - size.height - 12)
        #expect(!first.intersects(second))

        let third = DesktopPinWindow.initialFrame(in: screen, occupied: [first, second])
        let fourth = DesktopPinWindow.initialFrame(in: screen, occupied: [first, second, third])
        #expect(screen.contains(fourth))
        #expect(fourth.minX < first.minX)
        #expect(![first, second, third].contains { $0.intersects(fourth) })
    }

    @Test
    func draggingFromTheHeaderKeepsTheOriginalPointerOffset() throws {
        let panel = makePanel()
        defer { panel.close() }
        let original = panel.frame.origin
        var phases: [DesktopPinPanel.Interaction] = []
        panel.onInteractionChanged = { phases.append($0) }

        #expect(try pointer(.leftMouseDown, x: 70, y: 155, in: panel))
        #expect(panel.interaction == .pressed)
        #expect(try pointer(.leftMouseDragged, x: 72, y: 156, in: panel))
        #expect(panel.frame.origin == original)

        #expect(try pointer(.leftMouseDragged, x: 110, y: 200, in: panel))
        #expect(panel.interaction == .dragging)
        #expect(panel.frame.origin == CGPoint(x: original.x + 40, y: original.y + 45))
        let nextPointer = CGPoint(x: original.x + 160, y: original.y + 180)
        #expect(try pointer(.leftMouseDragged, x: 100, y: 40, in: panel, screenPoint: nextPointer))
        #expect(panel.frame.origin == CGPoint(x: original.x + 90, y: original.y + 25))

        #expect(try pointer(.leftMouseUp, x: 300, y: 200, in: panel))
        #expect(panel.interaction == .idle)
        #expect(phases == [.pressed, .dragging, .idle])
    }

    @Test
    func headerFeedbackClearsAndTheContentAndButtonsKeepTheirEvents() throws {
        let panel = makePanel()
        defer { panel.close() }
        let original = panel.frame.origin

        #expect(try pointer(.leftMouseDown, x: 70, y: 155, in: panel))
        #expect(panel.interaction.scale < 1)
        #expect(try pointer(.leftMouseUp, x: 70, y: 155, in: panel))
        #expect(panel.interaction == .idle)
        #expect(panel.frame.origin == original)

        #expect(!(try pointer(.leftMouseDown, x: 251, y: 155, in: panel)))
        #expect(!(try pointer(.leftMouseDown, x: 70, y: 80, in: panel)))
        #expect(!(try pointer(.leftMouseDragged, x: 100, y: 80, in: panel)))
        #expect(panel.frame.origin == original)
        panel.isEditing = true
        #expect(!(try pointer(.leftMouseDown, x: 70, y: 80, in: panel)))
        #expect(try pointer(.leftMouseDown, x: 70, y: 155, in: panel))
        panel.cancelInteraction()
        #expect(!(try pointer(.leftMouseDragged, x: 100, y: 125, in: panel)))
        #expect(panel.interaction == .idle)
        #expect(panel.frame.origin == original)
    }

    @Test
    func previewTextCanBecomeTheResponderForSelectionAndCopy() async throws {
        _ = NSApplication.shared
        let id = UUID()
        let defaults = try #require(UserDefaults(suiteName: "DesktopPinTests.\(id)"))
        let window = DesktopPinWindow(
            id: id, sourceTitle: "剪贴板历史", sourceSymbol: "clipboard",
            languageStore: AppLanguageStore(defaults: defaults),
            initialFrame: CGRect(origin: CGPoint(x: 100, y: 100), size: DesktopPinWindow.size),
            focus: {}, edit: {}, save: {}, toggleAlwaysOnTop: {}, unpin: {}
        )
        defer {
            window.close()
            DesktopPinWindow.removeSavedFrame(for: id)
        }
        let text = "Selectable desktop pin text"
        window.preview = .text(text, editable: true)
        let panel = window.panel
        let host = installCard(in: window, reduceTransparency: true)
        await layout(host)

        let textView = try #require(descendants(of: host).first {
            $0.needsPanelToBecomeKey && $0.responds(to: #selector(NSText.copy(_:)))
        })
        #expect(panel.becomesKeyOnlyIfNeeded)
        #expect(panel.canBecomeKey)
        #expect(panel.makeFirstResponder(textView))
        let selectAll = try #require(NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: .command, timestamp: 0,
            windowNumber: panel.windowNumber, context: nil, characters: "a", charactersIgnoringModifiers: "a",
            isARepeat: false, keyCode: 0
        ))
        #expect(panel.performKeyEquivalent(with: selectAll))
        #expect(textView.accessibilitySelectedText() == text)
        #expect(panel.level == DesktopPinPanel.desktopLevel)
        #expect(!panel.isKeyWindow && !panel.isVisible)
    }

    @Test
    func clickingAnImagePinKeepsItsColorsUntilReturningToAnApp() async throws {
        _ = NSApplication.shared
        let id = UUID()
        let suite = "DesktopPinTests.\(id)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        weak var clickedWindow: DesktopPinWindow?
        let window = DesktopPinWindow(
            id: id, sourceTitle: "剪贴板历史", sourceSymbol: "clipboard",
            languageStore: AppLanguageStore(defaults: defaults),
            initialFrame: CGRect(origin: CGPoint(x: 100, y: 100), size: DesktopPinWindow.size),
            focus: { clickedWindow?.setFocus(.pin(id)) },
            edit: {}, save: {}, toggleAlwaysOnTop: {}, unpin: {}
        )
        clickedWindow = window
        defer {
            window.close()
            DesktopPinWindow.removeSavedFrame(for: id)
            defaults.removePersistentDomain(forName: suite)
        }
        let image = NSImage(size: CGSize(width: 32, height: 32), flipped: false) { rect in
            NSColor.white.setFill()
            rect.fill()
            NSColor.red.setFill()
            CGRect(x: rect.minX, y: rect.minY, width: rect.width / 2, height: rect.height).fill()
            return true
        }
        window.preview = .image(nil, image: image)
        let host = installCard(in: window, reduceTransparency: true)
        let (mutedRed, mutedWhite) = try await previewColors(in: host)
        #expect(abs(mutedRed.redComponent - mutedRed.greenComponent) < 0.08)
        #expect(mutedWhite.redComponent - mutedRed.redComponent > 0.1)

        let down = try mouseEvent(.leftMouseDown, x: 144, y: 80, in: window.panel)
        let up = try mouseEvent(.leftMouseUp, x: 144, y: 80, in: window.panel)
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            window.panel.sendEvent(down)
            window.panel.sendEvent(up)
        }
        #expect(window.interaction == .idle)
        let (selected, _) = try await previewColors(in: host)
        #expect(selected.redComponent - selected.greenComponent > 0.4)

        withTransaction(transaction) {
            let focus = DesktopPinFocus.outsideClick(windowNumber: 12, level: NSWindow.Level.normal.rawValue)
            window.setFocus(focus)
        }
        let (returned, _) = try await previewColors(in: host)
        #expect(abs(returned.redComponent - returned.greenComponent) < 0.08)
    }

    @Test(arguments: [false, true])
    func pinUsesGlassOnlyWhenTheDesktopLosesFocus(reduceTransparency: Bool) async throws {
        _ = NSApplication.shared
        let id = UUID()
        let language = AppLanguageStore(defaults: try #require(UserDefaults(suiteName: "DesktopPinTests.\(id)")))
        let window = DesktopPinWindow(
            id: id, sourceTitle: "剪贴板历史", sourceSymbol: "clipboard", languageStore: language,
            initialFrame: CGRect(origin: CGPoint(x: 100, y: 100), size: DesktopPinWindow.size),
            focus: {}, edit: {}, save: {}, toggleAlwaysOnTop: {}, unpin: {}
        )
        defer {
            window.close()
            DesktopPinWindow.removeSavedFrame(for: id)
        }
        let host = installCard(in: window, reduceTransparency: reduceTransparency)
        await layout(host)

        func verifyBackdrop(expected: Bool) throws {
            let views = descendants(of: host)
            if #available(macOS 26.0, *) {
                let glass = views.compactMap { $0 as? NSGlassEffectView }.first
                if expected {
                    let effect = try #require(glass)
                    #expect(effect.style == .clear)
                    #expect(effect.contentView?.window === window.panel)
                } else {
                    #expect(glass == nil)
                }
            } else {
                let frosted = views.compactMap { $0 as? NSVisualEffectView }.first { $0.blendingMode == .behindWindow }
                #expect((frosted != nil) == expected)
                if expected { #expect(frosted?.state == .active) }
            }
        }

        try verifyBackdrop(expected: !reduceTransparency)
        #expect(!window.panel.isKeyWindow && !window.panel.isVisible)

        window.setFocus(.pin(UUID()))
        await layout(host)
        try verifyBackdrop(expected: false)

        window.setFocus(.desktop)
        await layout(host)
        try verifyBackdrop(expected: false)

        window.setFocus(.application)
        await layout(host)
        try verifyBackdrop(expected: !reduceTransparency)
    }

    @Test
    func desktopClicksRestoreEveryPinWhileAnAppWindowDimsThem() {
        let first = UUID()
        let other = UUID()
        let selected = DesktopPinFocus.pin(first)
        #expect(selected.emphasizes(first))
        #expect(!selected.emphasizes(other))
        #expect(!selected.followingActivation(of: "com.apple.Safari").emphasizes(first))

        let desktop = DesktopPinFocus.outsideClick(windowNumber: 0, level: nil)
        #expect(desktop.emphasizes(first) && desktop.emphasizes(other))
        #expect(desktop.followingActivation(of: "com.apple.finder") == desktop)
        #expect(desktop.followingActivation(of: "com.apple.WindowManager") == desktop)
        #expect(!desktop.followingActivation(of: "com.apple.Safari").emphasizes(first))

        let icons = Int(CGWindowLevelForKey(.desktopIconWindow))
        #expect(DesktopPinFocus.outsideClick(windowNumber: 12, level: icons + 1) == desktop)
        #expect(!DesktopPinFocus.outsideClick(windowNumber: 12, level: 0).emphasizes(first))
        #expect(!DesktopPinFocus.outsideClick(windowNumber: 12, level: nil).emphasizes(first))
    }

    private func installCard(in window: DesktopPinWindow, reduceTransparency: Bool) -> NSView {
        let card = DesktopPinCard(window: window, sourceTitle: "剪贴板历史", sourceSymbol: "clipboard",
                                  edit: {}, save: {}, toggleAlwaysOnTop: {}, unpin: {})
        let host = NSHostingView(rootView: card
            .environment(\._accessibilityReduceTransparency, reduceTransparency)
            .environment(\._accessibilityReduceMotion, true))
        host.sizingOptions = []
        window.panel.contentView = host
        return host
    }

    private func previewColors(in host: NSView) async throws -> (NSColor, NSColor) {
        await layout(host)
        let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: bitmap)
        func pixel(at x: Int) throws -> NSColor {
            try #require(bitmap.colorAt(x: x, y: bitmap.pixelsHigh / 2)?.usingColorSpace(.sRGB))
        }
        return try (pixel(at: bitmap.pixelsWide * 5 / 12), pixel(at: bitmap.pixelsWide * 7 / 12))
    }

    private func layout(_ host: NSView) async {
        for _ in 0..<3 {
            host.layoutSubtreeIfNeeded()
            await withCheckedContinuation { continuation in DispatchQueue.main.async { continuation.resume() } }
        }
    }

    private func descendants(of view: NSView) -> [NSView] {
        view.subviews.flatMap { [$0] + descendants(of: $0) }
    }

    private func makePanel() -> DesktopPinPanel {
        _ = NSApplication.shared
        let panel = DesktopPinPanel(contentRect: CGRect(x: 100, y: 100, width: 296, height: 188),
                                    styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isReleasedWhenClosed = false
        let content = NSView(frame: CGRect(origin: .zero, size: panel.frame.size))
        let header = NSView(frame: CGRect(x: 12, y: 144, width: 216, height: 24))
        content.addSubview(header)
        panel.contentView = content
        panel.headerRegion = header
        return panel
    }

    private func pointer(_ type: NSEvent.EventType, x: CGFloat, y: CGFloat, in panel: DesktopPinPanel, screenPoint: CGPoint? = nil) throws -> Bool {
        let event = try mouseEvent(type, x: x, y: y, in: panel)
        return panel.handlePointerEvent(event) { screenPoint ?? panel.convertPoint(toScreen: event.locationInWindow) }
    }

    private func mouseEvent(_ type: NSEvent.EventType, x: CGFloat, y: CGFloat, in panel: DesktopPinPanel) throws -> NSEvent {
        try #require(NSEvent.mouseEvent(with: type, location: CGPoint(x: x, y: y), modifierFlags: [],
                                        timestamp: 0, windowNumber: panel.windowNumber, context: nil,
                                        eventNumber: 0, clickCount: 1, pressure: 1))
    }
}

struct DesktopPinLocalizationTests {
    @Test(arguments: AppLanguage.allCases)
    func translatesAllDesktopPinLabels(language: AppLanguage) throws {
        let keys = ["桌面固定", "固定到桌面", "原内容已不可用", "原内容已修改，请重新编辑", "请输入文本", "编辑日程", "始终置顶", "取消置顶"]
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
