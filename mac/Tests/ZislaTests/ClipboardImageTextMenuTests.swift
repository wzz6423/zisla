import AppKit
import Foundation
import SwiftUI
import Testing
import ZislaCore
@testable import Zisla
@testable import ZislaKit

@MainActor
@Suite(.serialized, .timeLimit(.minutes(1)))
struct ClipboardImageTextMenuTests {
    @Test(arguments: [AppLanguage.simplifiedChinese, .english, .arabic])
    func headerFiltersLeaveRoomForTheLensAndDragToHistory(language: AppLanguage) async throws {
        let fixture = try Fixture(language: language, content: .text("sample"))
        defer { fixture.close() }
        await fixture.store.waitUntilLoaded()
        var feedback: [NSHapticFeedbackManager.FeedbackPattern] = []
        let host = fixture.host(haptic: { feedback.append($0) })
        await settle(host)
        let frames = try ClipboardFilter.allCases.map { filter in
            let help = AppLocalization.text("只看%@", AppLocalization.text(filter.title))
            let button = try fixture.button(help, in: host)
            return try #require(button as? any NSAccessibilityElementProtocol).accessibilityFrame()
        }
        let bounds = frames.reduce(CGRect.null) { $0.union($1) }
        let panel = fixture.window.frame
        #expect(abs(bounds.midX - panel.midX) < 1)
        #expect(panel.maxY - bounds.maxY >= 5)
        let trash = try fixture.button("清空历史（保留常用）", in: host)
        let trashFrame = try #require(trash as? any NSAccessibilityElementProtocol).accessibilityFrame()
        #expect(abs(bounds.midY - trashFrame.midY) < 1)

        for (type, frame) in [(NSEvent.EventType.leftMouseDown, frames[0]), (.leftMouseDragged, frames[1]),
                              (.leftMouseDragged, frames[2]), (.leftMouseUp, frames[2])] {
            let point = fixture.window.convertPoint(fromScreen: CGPoint(x: frame.midX, y: frame.midY))
            let event = try #require(NSEvent.mouseEvent(with: type, location: point, modifierFlags: [],
                                                        timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: fixture.window.windowNumber,
                                                        context: nil, eventNumber: 1, clickCount: 1, pressure: type == .leftMouseUp ? 0 : 1))
            fixture.window.sendEvent(event)
            await settle(host)
            if type != .leftMouseUp {
                #expect(fixture.store.currentQuery.scope == .all)
                #expect(feedback.isEmpty)
            }
        }
        await fixture.store.waitUntilLoaded()
        #expect(fixture.store.displayedQuery.scope == .history)
        #expect(feedback == [.alignment])
    }

    @Test(arguments: [AppLanguage.simplifiedChinese, .english, .arabic])
    func imageMenuDispatchesRecognitionAndTextCopyWhileNormalCopyKeepsImage(language: AppLanguage) async throws {
        let fixture = try Fixture(language: language)
        defer { fixture.close() }
        await fixture.store.waitUntilLoaded()
        let item = try #require(fixture.store.items.first)
        var copied: ClipboardHistoryItem?
        var recognized: UUID?
        var textCopied: UUID?
        var feedback: [NSHapticFeedbackManager.FeedbackPattern] = []
        let host = fixture.host(copyItem: { copied = $0; return true }, recognizeImageText: { recognized = $0.id },
                                copyImageText: { textCopied = $0.id }, haptic: { feedback.append($0) })
        await settle(host)
        let menu = try fixture.contextMenu(in: host)
        let titles = menu.items.map(\.title)
        #expect(titles.contains(AppLocalization.string("识别图片文字", language: language)))
        #expect(titles.contains(AppLocalization.string("复制图片文字", language: language)))
        #expect(!titles.contains(AppLocalization.string("取消图片文字识别", language: language)))
        try activate("识别图片文字", in: menu, language: language)
        #expect(recognized == item.id && textCopied == nil && copied == nil)
        try activate("复制图片文字", in: menu, language: language)
        #expect(textCopied == item.id && copied == nil)
        #expect(feedback.isEmpty)
        try activate("复制", in: menu, language: language)
        #expect(feedback == [.generic])
        #expect(copied == item)
        #expect(copied?.content == .image(Data([1])))
        #expect(fixture.store.items == [item])
    }

    @Test
    func mouseCopiesOnlyOnTheSecondClickAndLeavesRowActionsIndependent() async throws {
        let fixture = try Fixture(language: .english, content: .text("sample"))
        defer { fixture.close() }
        await fixture.store.waitUntilLoaded()
        var writes = 0
        var feedback: [NSHapticFeedbackManager.FeedbackPattern] = []
        let host = fixture.host(copyItem: { _ in writes += 1; return true }, haptic: { feedback.append($0) })
        await settle(host)
        let button = try fixture.button("复制到剪贴板", in: host)
        try fixture.click(button, count: 1)
        await settle(host)
        #expect(writes == 0 && feedback.isEmpty)
        try fixture.click(button, count: 2)
        await settle(host)
        #expect(writes == 1 && feedback == [.generic])
        #expect(button.value(forKey: "accessibilityHelp") as? String == AppLocalization.string("已复制到剪贴板", language: .english))

        try fixture.click(fixture.button("设为常用", in: host))
        await settle(host)
        #expect(fixture.store.pinnedItems.count == 1)
        #expect(fixture.pinConfirmation(in: host) == AppLocalization.string("设为常用", language: .english))
        try fixture.click(fixture.button("删除", in: host))
        await settle(host)
        #expect(fixture.store.items.isEmpty)
        #expect(writes == 1 && feedback == [.generic, .generic])
    }

    @Test(arguments: [false, true])
    func unpinningReplacesPinFeedbackEvenWhenTheLastFavoriteDisappears(reduceMotion: Bool) async throws {
        let fixture = try Fixture(language: .english, content: .text("sample"))
        defer { fixture.close() }
        await fixture.store.waitUntilLoaded()
        let item = try #require(fixture.store.items.first)
        var feedback: [NSHapticFeedbackManager.FeedbackPattern] = []
        let host = fixture.host(reduceMotion: reduceMotion, haptic: { feedback.append($0) })
        await settle(host)
        try activate("设为常用", in: fixture.contextMenu(in: host), language: .english)
        await settle(host)
        #expect(fixture.store.pinnedItems.map(\.id) == [item.id])
        #expect(fixture.pinConfirmation(in: host) == AppLocalization.string("设为常用", language: .english))
        #expect(try fixture.contextMenu(in: host).items.map(\.title)
            .contains(AppLocalization.string("移出常用", language: .english)))

        let filter = try #require(fixture.objects(in: host).first {
            $0.responds(to: NSSelectorFromString("accessibilityHelp"))
                && $0.value(forKey: "accessibilityHelp") as? String == AppLocalization.text("只看%@", AppLocalization.text("常用"))
        })
        try fixture.click(filter)
        await settle(host)
        await fixture.store.waitUntilLoaded()
        await settle(host)
        #expect(fixture.store.displayedQuery.scope == .pinned)
        #expect(fixture.store.pinnedItems.map(\.id) == [item.id])
        try fixture.click(fixture.button("移出常用", in: host))
        await settle(host)
        #expect(fixture.store.items.isEmpty)
        #expect(feedback == [.generic, .generic])
        #expect(fixture.pinConfirmation(in: host) == AppLocalization.string("移出常用", language: .english))

        fixture.store.flushPendingChanges()
        #expect(fixture.store.errorDescription == nil)
        let database = ClipboardHistoryDatabase(storageURL: fixture.storageURL)
        let history = try await database.loadPage(scope: .history, searchText: "", category: .all, offset: 0, limit: 10)
        let favorites = try await database.loadPage(scope: .pinned, searchText: "", category: .all, offset: 0, limit: 10)
        #expect(history.items.map(\.id) == [item.id])
        #expect(history.items.first?.content == item.content)
        #expect(favorites.items.isEmpty)
    }

    @Test
    func stalePinActionDoesNotConfirmAnItemThatWasRemoved() async throws {
        let fixture = try Fixture(language: .english, content: .text("sample"))
        defer { fixture.close() }
        await fixture.store.waitUntilLoaded()
        let item = try #require(fixture.store.items.first)
        var feedback: [NSHapticFeedbackManager.FeedbackPattern] = []
        let host = fixture.host(haptic: { feedback.append($0) })
        await settle(host)
        let menu = try fixture.contextMenu(in: host)

        fixture.store.remove(id: item.id)
        await settle(host)
        try activate("设为常用", in: menu, language: .english)
        await settle(host)

        #expect(fixture.store.items.isEmpty)
        #expect(feedback.isEmpty)
        #expect(fixture.pinConfirmation(in: host) == nil)
    }

    @Test(arguments: AppLanguage.allCases)
    func emptyHistoryUsesTheRequestedLanguage(language: AppLanguage) async throws {
        let fixture = try Fixture(language: language, content: .text("sample"))
        defer { fixture.close() }
        await fixture.store.waitUntilLoaded()
        fixture.store.removeAllHistory()
        fixture.store.flushPendingChanges()
        let host = fixture.host()
        await settle(host)
        let labels = fixture.objects(in: host).flatMap { object in
            ["accessibilityValue", "accessibilityLabel"].compactMap { key in
                object.responds(to: NSSelectorFromString(key)) ? object.value(forKey: key) as? String : nil
            }
        }

        #expect(fixture.store.items.isEmpty && fixture.store.errorDescription == nil)
        for key in ["还没有剪贴板历史", "复制内容后会自动记录"] {
            #expect(labels.contains(AppLocalization.string(key, language: language)),
                    "The empty history must render \(key) in \(language.rawValue)")
        }
    }

    @Test(arguments: [false, true])
    func copyFeedbackFollowsTheWriteResultEvenAfterRepeatedClicks(reduceMotion: Bool) async throws {
        let fixture = try Fixture(language: .english, content: .text("sample"))
        defer { fixture.close() }
        await fixture.store.waitUntilLoaded()
        var writes = 0
        var feedback: [NSHapticFeedbackManager.FeedbackPattern] = []
        let host = fixture.host(copyItem: { _ in
            writes += 1
            return writes == 2 || writes == 3
        }, reduceMotion: reduceMotion, haptic: { feedback.append($0) })
        await settle(host)
        let menu = try fixture.contextMenu(in: host)
        try activate("复制", in: menu, language: .english)
        #expect(feedback.isEmpty)
        let button = try fixture.button("复制到剪贴板", in: host)
        let press = NSSelectorFromString("accessibilityPerformPress")
        try #require(button.responds(to: press))
        for success in [true, true, false] {
            _ = button.perform(press)
            await settle(host)
            let key = success ? "已复制到剪贴板" : "复制到剪贴板"
            #expect(button.value(forKey: "accessibilityHelp") as? String == AppLocalization.string(key, language: .english))
        }
        #expect(writes == 4)
        #expect(feedback == [.generic, .generic])
        try activate("设为常用", in: menu, language: .english)
        #expect(fixture.store.items.first?.isPinned == true)
        #expect(feedback == [.generic, .generic, .generic])
        try activate("设为常用", in: menu, language: .english)
        #expect(feedback.count == 3, "A stale menu action must not confirm a no-op")
    }

    @Test
    func processingImageMenuOnlyOffersCancellationAndCancellationDiscardsLateResult() async throws {
        let gate = MenuRecognitionGate()
        let fixture = try Fixture(language: .english, recognizer: { try await gate.recognize($0) })
        defer { fixture.close() }
        await fixture.store.waitUntilLoaded()
        let item = try #require(fixture.store.items.first)
        let recognition = Task { try await fixture.store.recognizeImageText(id: item.id) }
        await gate.waitUntilStarted()
        let host = fixture.host()
        await settle(host)
        let menu = try fixture.contextMenu(in: host)
        #expect(menu.items.map(\.title).contains("Cancel image text recognition"))
        #expect(!menu.items.map(\.title).contains("Recognize image text"))
        #expect(!menu.items.map(\.title).contains("Copy image text"))
        try activate("取消图片文字识别", in: menu, language: .english)
        await #expect(throws: CancellationError.self) { try await recognition.value }
        await gate.finish()
        await fixture.store.waitUntilImageRecognitionFinished()
        #expect(fixture.store.items.first?.recognizedImageText == nil)
        #expect(fixture.store.imageRecognitionStates.isEmpty)
    }

    @Test
    func textRowsDoNotOfferImageActionsOrTranslateUserText() async throws {
        let fixture = try Fixture(language: .english, content: .text("删除"))
        defer { fixture.close() }
        await fixture.store.waitUntilLoaded()
        let host = fixture.host()
        await settle(host)
        let menu = try fixture.contextMenu(in: host)
        #expect(!menu.items.map(\.title).contains("Recognize image text"))
        #expect(!menu.items.map(\.title).contains("Copy image text"))
        let labels = fixture.objects(in: host).flatMap { object in
            ["accessibilityValue", "accessibilityLabel"].compactMap { key in
                object.responds(to: NSSelectorFromString(key)) ? object.value(forKey: key) as? String : nil
            }
        }
        #expect(labels.contains { $0.contains("删除") }, "The copy button must keep user-authored text: \(labels)")
    }

    private func activate(_ key: String, in menu: NSMenu, language: AppLanguage) throws {
        let item = try #require(menu.items.first { $0.title == AppLocalization.string(key, language: language) })
        let action = try #require(item.action)
        #expect(NSApp.sendAction(action, to: item.target, from: item))
    }

    private func settle(_ host: NSView) async {
        for _ in 0..<4 {
            host.layoutSubtreeIfNeeded()
            await withCheckedContinuation { continuation in DispatchQueue.main.async { continuation.resume() } }
        }
    }

    @MainActor
    private final class Fixture {
        let root: URL
        let storageURL: URL
        let store: ClipboardHistoryStore
        let window: NSPanel
        let language: AppLanguage
        let previousArguments: [String: Any]
        let releaseAccessibility: () -> Void

        init(language: AppLanguage, content: ClipboardHistoryContent = .image(Data([1])), recognizer: (@Sendable (Data) async throws -> String)? = nil) throws {
            self.language = language
            root = FileManager.default.temporaryDirectory.appendingPathComponent("zisla-image-menu-" + UUID().uuidString)
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
            storageURL = root.appendingPathComponent("history.sqlite")
            try ClipboardHistoryDatabase(storageURL: storageURL).flush([.upsert(ClipboardHistoryItem(content: content), capacity: nil)])
            store = ClipboardHistoryStore(storageURL: storageURL, persistenceDelay: .seconds(60), imageTextRecognizer: recognizer)
            previousArguments = UserDefaults.standard.volatileDomain(forName: UserDefaults.argumentDomain)
            var arguments = previousArguments
            arguments[AppLocalization.defaultsKey] = language.rawValue
            UserDefaults.standard.setVolatileDomain(arguments, forName: UserDefaults.argumentDomain)
            releaseAccessibility = EnhancedAccessibilityTestScope.acquire()
            window = NSPanel(contentRect: NSRect(x: -100_000, y: -100_000, width: 620, height: 440),
                             styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
        }

        func host(copyItem: @escaping (ClipboardHistoryItem) -> Bool = { _ in false },
                  recognizeImageText: @escaping (ClipboardHistoryItem) -> Void = { _ in },
                  copyImageText: @escaping (ClipboardHistoryItem) -> Void = { _ in },
                  reduceMotion: Bool = false,
                  haptic: @escaping @MainActor (NSHapticFeedbackManager.FeedbackPattern) -> Void = { _ in }) -> NSView {
            let host = NSHostingView(rootView: ClipboardHistoryModuleView(store: store, copyItem: copyItem,
                                                                          copyImageText: copyImageText, recognizeImageText: recognizeImageText, sendToQuickNote: { _ in })
                    .frame(width: 620, height: 440)
                    .environment(\.islandHaptic, haptic)
                    .environment(\._accessibilityReduceMotion, reduceMotion)
                    .environment(\.locale, language.locale)
                    .environment(\.layoutDirection, language.isRightToLeft ? .rightToLeft : .leftToRight))
            host.sizingOptions = []
            window.contentView = host
            window.orderFrontRegardless()
            return host
        }

        func objects(in object: NSObject) -> [NSObject] {
            let children = object.responds(to: NSSelectorFromString("accessibilityChildren"))
                ? object.value(forKey: "accessibilityChildren") as? [NSObject] ?? [] : []
            return [object] + children.flatMap { objects(in: $0) }
        }

        func button(_ help: String, in host: NSView) throws -> NSObject {
            let values = objects(in: host).flatMap { object in
                ["accessibilityLabel", "accessibilityHelp", "accessibilityValue"].compactMap { key in
                    object.responds(to: NSSelectorFromString(key)) ? object.value(forKey: key) as? String : nil
                }
            }
            return try #require(objects(in: host).first {
                $0.responds(to: NSSelectorFromString("accessibilityHelp"))
                    && $0.value(forKey: "accessibilityHelp") as? String == AppLocalization.string(help, language: language)
            }, "Missing \(help); visible accessibility values: \(values)")
        }

        func pinConfirmation(in host: NSView) -> String? {
            objects(in: host).first {
                $0.responds(to: NSSelectorFromString("accessibilityIdentifier"))
                    && $0.value(forKey: "accessibilityIdentifier") as? String == "clipboardHistory.pinConfirmation"
            }?.value(forKey: "accessibilityLabel") as? String
        }

        func click(_ button: NSObject, count: Int = 1) throws {
            let frame = try #require(button as? any NSAccessibilityElementProtocol).accessibilityFrame()
            let point = window.convertPoint(fromScreen: CGPoint(x: frame.midX, y: frame.midY))
            for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                let event = try #require(NSEvent.mouseEvent(with: type, location: point, modifierFlags: [],
                                                            timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                                                            context: nil, eventNumber: count, clickCount: count, pressure: type == .leftMouseDown ? 1 : 0))
                window.sendEvent(event)
            }
        }

        func contextMenu(in host: NSView) throws -> NSMenu {
            let copy = try button("复制到剪贴板", in: host)
            let frame = try #require(copy as? any NSAccessibilityElementProtocol).accessibilityFrame()
            let point = window.convertPoint(fromScreen: CGPoint(x: frame.minX + 20, y: frame.midY))
            let event = try #require(NSEvent.mouseEvent(with: .rightMouseDown, location: point, modifierFlags: [],
                                                        timestamp: 0, windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1))
            var target = host.hitTest(host.convert(point, from: nil))
            while let view = target {
                if let menu = view.menu(for: event) { return menu }
                target = view.superview
            }
            Issue.record("Clipboard image rows must expose their native context menu")
            throw CocoaError(.featureUnsupported)
        }

        func close() {
            store.cancelImageRecognition()
            store.flushPendingChanges()
            window.contentView = nil
            window.close()
            releaseAccessibility()
            UserDefaults.standard.setVolatileDomain(previousArguments, forName: UserDefaults.argumentDomain)
            try? FileManager.default.removeItem(at: root)
        }
    }
}

private actor MenuRecognitionGate {
    private var continuation: CheckedContinuation<String, any Error>?
    private var started: CheckedContinuation<Void, Never>?
    private var running = false

    func recognize(_ data: Data) async throws -> String {
        running = true
        started?.resume()
        started = nil
        return try await withCheckedThrowingContinuation { continuation = $0 }
    }

    func waitUntilStarted() async {
        if running { return }
        await withCheckedContinuation { started = $0 }
    }

    func finish() {
        continuation?.resume(returning: "late menu result")
        continuation = nil
    }
}
