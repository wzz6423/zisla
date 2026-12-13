import AppKit
import SwiftUI
import Testing
import ZislaCore
import ZislaKit
@testable import Zisla

@MainActor
@Suite(.serialized)
struct AIAccountBalanceCookieInputTests {
    @Test(arguments: AppLanguage.allCases)
    func websiteTitleAndActionsFitOneLineWithoutClipping(language: AppLanguage) async throws {
        let releaseAccessibility = EnhancedAccessibilityTestScope.acquire()
        defer { releaseAccessibility() }
        let previousLanguage = UserDefaults.standard.object(forKey: AppLocalization.defaultsKey)
        UserDefaults.standard.set(language.rawValue, forKey: AppLocalization.defaultsKey)
        defer { UserDefaults.standard.set(previousLanguage, forKey: AppLocalization.defaultsKey) }
        for website in [AIAccountBalanceWebsite.qoder, .qoderChina, .geminiApp] {
            let input = AIAccountBalanceCookieInputModel(website: website, importCookie: { _ in }, saveCookie: { _, _, _ in })
            let row = AIAccountBalanceCookieInput(input: input, didChange: {})
                .environment(\.locale, language.locale)
                .environment(\.layoutDirection, language.isRightToLeft ? .rightToLeft : .leftToRight)
                .frame(width: 680)
            let host = NSHostingView(rootView: row)
            host.sizingOptions = []
            let window = NSWindow(contentRect: CGRect(x: -100_000, y: -100_000, width: 680, height: 80),
                                  styleMask: .borderless, backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.contentView = host
            defer { window.contentView = nil; window.close() }
            for _ in 0..<5 {
                host.layoutSubtreeIfNeeded()
                await withCheckedContinuation { continuation in DispatchQueue.main.async { continuation.resume() } }
            }
            let objects = accessibilityObjects(host)
            let labels = [website.title, "从默认浏览器导入", "保存", "清除"].map { AppLocalization.string($0, language: language) }
            let frames = try labels.map { label in
                let element = try #require(objects.first { object in
                    ["accessibilityLabel", "accessibilityValue", "accessibilityTitle"].contains {
                        value(object, $0) as? String == label
                    }
                } as? any NSAccessibilityElementProtocol, "Missing credential control: \(label)")
                return element.accessibilityFrame()
            }
            let bounds = window.convertToScreen(host.convert(host.bounds, to: nil))
            let field = try #require(objects.first { value($0, "accessibilityRole") as? String == NSAccessibility.Role.textField.rawValue }
                as? any NSAccessibilityElementProtocol, "Missing secure cookie input")
            let fieldFrame = field.accessibilityFrame()
            #expect(fieldFrame.width >= 24, "The cookie input must retain usable width")
            for frame in frames + [fieldFrame] {
                #expect(frame.width > 0 && bounds.insetBy(dx: -1, dy: -1).contains(frame))
                #expect(abs(frame.midY - frames[0].midY) < 3, "The website title and all actions must share one line")
            }
            let titleWidth = NSAttributedString(string: labels[0], attributes: [.font: NSFont.systemFont(ofSize: 12, weight: .medium)]).size().width
            #expect(frames[0].width >= titleWidth - 1, "The complete website title must remain visible")
            #expect(!window.isVisible)
        }
    }

    @Test func credentialScrollEffectChangesEdgeRenderingAndHonorsReducedMotion() async throws {
        let active = try await renderCookieRow(scrolling: true, reduceMotion: false)
        let inactive = try await renderCookieRow(scrolling: false, reduceMotion: false)
        #expect(active != inactive, "Expanded credential rows must respond to the settings viewport edge")
        let reduced = try await renderCookieRow(scrolling: true, reduceMotion: true)
        let reducedReference = try await renderCookieRow(scrolling: false, reduceMotion: true)
        #expect(reduced == reducedReference, "Reduced motion must disable the credential scroll effect")
    }

    @Test func credentialTitlesArePlainAndDoNotConstrainTheGeminiAccount() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let source = try String(contentsOf: root.appendingPathComponent("Sources/Zisla/AIAccountBalanceCookieInput.swift"), encoding: .utf8)
        #expect(source.contains(".buttonStyle(.plain)"))
        #expect(!source.contains(".frame(width: 100"))
        #expect(!source.contains("请在默认浏览器登录 Gemini App 使用的同一 Google 账号"))
    }
    @Test func failedImportRetainsManualInputAndDoesNotRefreshOrExposeDependencyDetails() async {
        let input = AIAccountBalanceCookieInputModel(website: .qoder, importCookie: { _ in
            throw AIAccountBalanceBrowserCookieError.accessFailed
        }, saveCookie: { _, _, _ in Issue.record("Import must not save manual input") })
        input.cookie = "manual=fixture-private"
        var refreshes = 0
        await input.perform(.importBrowser, didChange: { refreshes += 1 })
        #expect(input.cookie == "manual=fixture-private")
        #expect(input.statusKey == AIAccountBalanceBrowserCookieError.accessFailed.statusKey)
        #expect(!input.isSaving && refreshes == 0)
    }

    @Test(arguments: [AIAccountBalanceCookieInputModel.Action.save, .remove, .importBrowser])
    func successfulMutationClearsManualInputAndRefreshesOnlyAfterPersistence(action: AIAccountBalanceCookieInputModel.Action) async {
        let calls = BalanceInputCalls()
        let input = AIAccountBalanceCookieInputModel(website: .qoderChina, importCookie: { website in calls.add("import:" + website.rawValue) },
                                                     saveCookie: { value, website, removing in
                                                         #expect(value == "manual=fixture")
                                                         calls.add((removing ? "remove:" : "save:") + website.rawValue)
                                                     })
        input.cookie = "manual=fixture"
        var refreshes = 0
        await input.perform(action, didChange: {
            #expect(calls.values.count == 1)
            refreshes += 1
        })
        #expect(input.cookie.isEmpty && !input.isSaving && refreshes == 1)
        #expect(input.statusKey == (action == .remove ? "额度查询凭据已清除" : "额度查询凭据已保存"))
        #expect(calls.values == [(action == .importBrowser ? "import:" : action == .remove ? "remove:" : "save:") + "qoderChina"])
    }

    @Test func storageFailureKeepsCorrectionInputAndExposesOnlyGenericStatus() async {
        let input = AIAccountBalanceCookieInputModel(website: .trae, importCookie: { _ in }, saveCookie: { _, _, _ in
            throw NSError(domain: "manual=fixture-private", code: 1)
        })
        input.cookie = "manual=fixture-private"
        await input.perform(.save, didChange: { Issue.record("Failed storage must not refresh") })
        #expect(input.cookie == "manual=fixture-private" && !input.isSaving)
        #expect(input.statusKey == "无法保存额度查询凭据，请检查 Cookie 格式或存储权限")
        #expect(input.statusKey?.contains("fixture-private") == false)
    }

    @Test func duplicateActionWhileImportIsRunningDoesNotReplaceItsStateOrSaveTheWebsite() async {
        let gate = BalanceInputGate()
        let input = AIAccountBalanceCookieInputModel(website: .zed, importCookie: { _ in gate.block() },
                                                     saveCookie: { _, _, _ in Issue.record("Duplicate action must not mutate storage") })
        input.cookie = "manual=retained"
        let first = Task { await input.perform(.importBrowser, didChange: {}) }
        await gate.waitUntilStarted()
        #expect(input.isSaving && input.statusKey == "正在读取默认浏览器 Cookie")
        await input.perform(.remove, didChange: { Issue.record("Duplicate action must not refresh") })
        #expect(input.cookie == "manual=retained" && input.isSaving)
        gate.release()
        await first.value
        #expect(!input.isSaving && input.cookie.isEmpty)
    }

    @Test(arguments: [false, true])
    func rebuildingCookieRowsSharesWebsiteBusyStateWhileOtherWebsitesRemainIndependent(failing: Bool) async throws {
        let gate = BalanceInputGate()
        let mutations = BalanceInputCalls()
        let inputs = AppModel.makeAccountBalanceCookieInputs { website in
            AIAccountBalanceCookieInputModel(website: website, importCookie: { importedWebsite in
                #expect(importedWebsite == .qoder)
                gate.block()
                if failing { throw AIAccountBalanceBrowserCookieError.accessFailed }
                mutations.add("import:" + importedWebsite.rawValue)
            }, saveCookie: { _, savedWebsite, removing in
                mutations.add((removing ? "remove:" : "save:") + savedWebsite.rawValue)
            })
        }
        let qoder = try #require(inputs[.qoder])
        let china = try #require(inputs[.qoderChina])
        #expect(qoder !== china && qoder.website == .qoder && china.website == .qoderChina)
        qoder.cookie = "manual=retained"
        var firstView: AIAccountBalanceCookieInput? = AIAccountBalanceCookieInput(input: qoder, didChange: {})
        let original = try #require(firstView?.input)
        let first = Task { await original.perform(.importBrowser, didChange: {}) }
        await gate.waitUntilStarted()
        firstView = nil
        let reopened = AIAccountBalanceCookieInput(input: try #require(inputs[.qoder]), didChange: {})
        #expect(reopened.input === original && reopened.input.isSaving)
        #expect(reopened.input.statusKey == "正在读取默认浏览器 Cookie")
        for action in [AIAccountBalanceCookieInputModel.Action.importBrowser, .save, .remove] {
            await reopened.input.perform(action, didChange: { Issue.record("A reopened row must not start another mutation") })
        }
        #expect(mutations.values.isEmpty && reopened.input.cookie == "manual=retained")
        let chinaView = AIAccountBalanceCookieInput(input: china, didChange: {})
        #expect(!chinaView.input.isSaving)
        chinaView.input.cookie = "china=manual"
        await chinaView.input.perform(.save, didChange: {})
        #expect(mutations.values == ["save:qoderChina"])
        #expect(original.isSaving && !chinaView.input.isSaving)
        gate.release()
        await first.value
        #expect(!reopened.input.isSaving)
        #expect(reopened.input.cookie == (failing ? "manual=retained" : ""))
        #expect(reopened.input.statusKey == (failing ? AIAccountBalanceBrowserCookieError.accessFailed.statusKey : "额度查询凭据已保存"))
        #expect(mutations.values == (failing ? ["save:qoderChina"] : ["save:qoderChina", "import:qoder"]))
        let reopenedAgain = AIAccountBalanceCookieInput(input: try #require(inputs[.qoder]), didChange: {})
        #expect(reopenedAgain.input === original)
        #expect(reopenedAgain.input.statusKey == reopened.input.statusKey)
    }

    private func value(_ object: NSObject, _ key: String) -> Any? {
        object.responds(to: NSSelectorFromString(key)) ? object.value(forKey: key) : nil
    }

    private func accessibilityObjects(_ object: NSObject) -> [NSObject] {
        [object] + (value(object, "accessibilityChildren") as? [NSObject] ?? []).flatMap(accessibilityObjects)
    }

    private func renderCookieRow(scrolling: Bool, reduceMotion: Bool) async throws -> Data {
        let input = AIAccountBalanceCookieInputModel(website: .qoder, importCookie: { _ in }, saveCookie: { _, _, _ in })
        let host = NSHostingView(rootView: ScrollView {
            VStack(spacing: 0) {
                AIAccountBalanceCookieInput(input: input, didChange: {})
                Color.clear.frame(height: 400)
            }
            .padding(.horizontal, 20)
            .environment(\.settingsScrollTopRecede, scrolling ? .contained : nil)
        }
        .frame(width: 680, height: 200)
        .background(.white)
        .environment(\.colorScheme, .light)
        .environment(\._accessibilityReduceMotion, reduceMotion))
        host.sizingOptions = []
        let window = NSWindow(contentRect: CGRect(x: -100_000, y: -100_000, width: 680, height: 200),
                              styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        defer { window.contentView = nil; window.close() }
        let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        for _ in 0..<16 {
            host.layoutSubtreeIfNeeded()
            host.cacheDisplay(in: host.bounds, to: bitmap)
            await withCheckedContinuation { continuation in DispatchQueue.main.async { continuation.resume() } }
        }
        let image = try #require(bitmap.cgImage)
        return try #require(image.dataProvider?.data) as Data
    }
}

private final class BalanceInputCalls: @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [String] = []
    var values: [String] { lock.withLock { storage } }
    func add(_ value: String) { lock.withLock { storage.append(value) } }
}

private final class BalanceInputGate: @unchecked Sendable {
    private let lock = NSLock()
    private let semaphore = DispatchSemaphore(value: 0)
    private var started = false
    private var continuation: CheckedContinuation<Void, Never>?

    func block() {
        let waiting = lock.withLock { () -> CheckedContinuation<Void, Never>? in
            started = true
            let waiting = continuation
            continuation = nil
            return waiting
        }
        waiting?.resume()
        semaphore.wait()
    }

    func waitUntilStarted() async {
        await withCheckedContinuation { continuation in
            let ready = lock.withLock { () -> Bool in
                if started { return true }
                self.continuation = continuation
                return false
            }
            if ready { continuation.resume() }
        }
    }

    func release() { semaphore.signal() }
}
