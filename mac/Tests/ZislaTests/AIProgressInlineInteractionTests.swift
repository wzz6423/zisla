import AppKit
import Foundation
import SwiftUI
import Testing
import ZislaCore
@testable import Zisla
@testable import ZislaKit

@Suite(.serialized)
struct AIProgressInlineInteractionTests {
    @Test
    @MainActor
    func gatesInlineInteractionToExternalBlockedTasksWhenEnabled() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let blocked = AIProgressTask(id: "gemini-session-1", provider: .gemini, title: "Gemini", progress: nil, status: .blocked, updatedAt: now)
        let running = AIProgressTask(id: "gemini-session-2", provider: .gemini, title: "Gemini", progress: nil, status: .running, updatedAt: now)
        let queued = AIProgressTask(id: "gemini-session-3", provider: .gemini, title: "Gemini", progress: nil, status: .queued, updatedAt: now)
        let errored = AIProgressTask(id: "gemini-session-4", provider: .gemini, title: "Gemini", progress: nil, status: .error, updatedAt: now)

        #expect(!AIProgressModuleView.supportsInlineInteraction(for: blocked, enabled: false))
        #expect(AIProgressModuleView.supportsInlineInteraction(for: blocked, enabled: true))
        #expect(!AIProgressModuleView.supportsInlineInteraction(for: running, enabled: true))
        #expect(!AIProgressModuleView.supportsInlineInteraction(for: queued, enabled: true))
        #expect(!AIProgressModuleView.supportsInlineInteraction(for: errored, enabled: true))

        for pluginID in [GlidePlugin.id, AgentChatPlugin.id, AgentChatPlugin.orbitID] {
            let owned = AIProgressTask(id: pluginID, provider: .harness, title: "Plugin", progress: nil, status: .blocked, updatedAt: now)
            #expect(!AIProgressModuleView.supportsInlineInteraction(for: owned, enabled: true))
        }
    }

    @Test(arguments: [AppLanguage.simplifiedChinese, .english, .arabic])
    @MainActor
    func inlineControlsRespectDefaultOffSwitchAndSubmitWithoutOpeningSessionURL(language: AppLanguage) async throws {
        let releaseAccessibility = EnhancedAccessibilityTestScope.acquire()
        defer { releaseAccessibility() }

        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("zisla-inline-ui-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let repository = AIStateRepository(directoryURL: directory)
        let blockedTask = AIProgressTask(
            id: "gemini-session-ui",
            provider: .gemini,
            title: "Gemini",
            detail: "gemini-2.5-pro",
            progress: nil,
            status: .blocked,
            updatedAt: now,
            sessionURL: URL(string: "zisla-nonexistent-scheme://session/ui"),
            startedAt: now.addingTimeInterval(-30)
        )
        try repository.upsert(blockedTask)

        let monitor = AIStateMonitor(directoryURL: directory, activityDetectors: [], now: { now })
        defer { monitor.stop() }
        monitor.reload(includeUsageSamples: false)

        let allowLabel = AppLocalization.format("允许 %@", locale: language.locale, [blockedTask.title])
        let denyLabel = AppLocalization.format("拒绝 %@", locale: language.locale, [blockedTask.title])
        let replyLabel = AppLocalization.string("回复或补充说明…", locale: language.locale)
        let sendLabel = AppLocalization.string("发送快捷回复", locale: language.locale)

        func makeHost(enabled: Bool) -> (NSHostingView<AnyView>, NSWindow) {
            let host = NSHostingView(rootView: AnyView(
                AIProgressModuleView(
                    monitor: monitor,
                    monitoredBalanceProviders: [],
                    inlineInteractionEnabled: enabled,
                    language: language
                )
                .environment(\.colorScheme, .dark)
                .environment(\.locale, language.locale)
                .environment(\.layoutDirection, language.isRightToLeft ? .rightToLeft : .leftToRight)
            ))
            host.sizingOptions = []
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 752, height: 220),
                styleMask: .borderless,
                backing: .buffered,
                defer: false
            )
            window.isReleasedWhenClosed = false
            window.contentView = host
            return (host, window)
        }

        func settle(_ host: NSView) async {
            for _ in 0..<8 {
                host.layoutSubtreeIfNeeded()
                host.displayIfNeeded()
                await withCheckedContinuation { continuation in
                    DispatchQueue.main.async { continuation.resume() }
                }
            }
        }

        func descendants(in view: NSView) -> [NSView] {
            var result = view.subviews
            if let table = view as? NSTableView, table.numberOfRows > 0, table.numberOfColumns > 0 {
                for row in 0..<table.numberOfRows {
                    if let cell = table.view(atColumn: 0, row: row, makeIfNecessary: true) {
                        result.append(cell)
                    }
                }
            }
            return result.flatMap { [$0] + descendants(in: $0) }
        }

        func allAccessibilityObjects(in host: NSView) -> [NSObject] {
            var seen = Set<ObjectIdentifier>()
            var result: [NSObject] = []
            func visit(_ object: NSObject) {
                guard seen.insert(ObjectIdentifier(object)).inserted else { return }
                result.append(object)
                for child in value(object, "accessibilityChildren") as? [NSObject] ?? [] {
                    visit(child)
                }
            }
            visit(host)
            for subview in descendants(in: host) {
                visit(subview)
            }
            return result
        }

        func findObject(in host: NSView, label: String, role: NSAccessibility.Role? = nil) -> NSObject? {
            allAccessibilityObjects(in: host).first { object in
                (role == nil || value(object, "accessibilityRole") as? String == role?.rawValue)
                    && ["accessibilityLabel", "accessibilityValue", "accessibilityTitle"].contains {
                        value(object, $0) as? String == label
                    }
            }
        }

        // Disabled (default): no inline approval or reply controls are exposed.
        let (offHost, offWindow) = makeHost(enabled: false)
        await settle(offHost)
        #expect(findObject(in: offHost, label: allowLabel, role: .button) == nil)
        #expect(findObject(in: offHost, label: denyLabel, role: .button) == nil)
        #expect(findObject(in: offHost, label: sendLabel, role: .button) == nil)
        offWindow.contentView = nil
        offWindow.close()

        // Enabled: Allow, Deny, Quick Reply, and Send are exposed and remain inside bounds.
        let (onHost, onWindow) = makeHost(enabled: true)
        defer { onWindow.contentView = nil; onWindow.close() }
        await settle(onHost)

        let allowButton = try #require(findObject(in: onHost, label: allowLabel, role: .button))
        let denyButton = try #require(findObject(in: onHost, label: denyLabel, role: .button))
        let sendButton = try #require(findObject(in: onHost, label: sendLabel, role: .button))
        let replyField = try #require(findObject(in: onHost, label: replyLabel))
        let openSessionHelp = AppLocalization.format("在 %@ 中打开会话", locale: language.locale, [blockedTask.title])
        let sessionButton = try #require(allAccessibilityObjects(in: onHost).first { object in
            value(object, "accessibilityRole") as? String == NSAccessibility.Role.button.rawValue
                && value(object, "accessibilityHelp") as? String == openSessionHelp
        })
        let sessionButtonDescendants = Set(accessibilityObjects(sessionButton).map(ObjectIdentifier.init))
        #expect(!sessionButtonDescendants.contains(ObjectIdentifier(allowButton)))
        #expect(!sessionButtonDescendants.contains(ObjectIdentifier(denyButton)))
        #expect(!sessionButtonDescendants.contains(ObjectIdentifier(sendButton)))
        for object in [allowButton, denyButton, sendButton, replyField] {
            let element = try #require(object as? any NSAccessibilityElementProtocol)
            let rect = onWindow.convertFromScreen(element.accessibilityFrame())
            #expect(rect.minX >= -1 && rect.maxX <= onWindow.frame.width + 1)
        }

        func waitUntil(_ condition: @MainActor () -> Bool) async {
            for _ in 0..<200 {
                if condition() { return }
                onHost.layoutSubtreeIfNeeded()
                onHost.displayIfNeeded()
                try? await Task.sleep(for: .milliseconds(10))
            }
        }

        let press = NSSelectorFromString("accessibilityPerformPress")
        try #require(allowButton.responds(to: press))
        _ = allowButton.perform(press)
        await waitUntil { monitor.pendingTaskResponses[blockedTask.id]?.decision == .allow }
        #expect(monitor.pendingTaskResponses[blockedTask.id]?.decision == .allow)
        #expect(try repository.loadTaskResponses(taskID: blockedTask.id).last?.decision == .allow)
        await settle(onHost)
        #expect(findObject(in: onHost, label: AppLocalization.string("已允许", locale: language.locale)) != nil)

        try #require(denyButton.responds(to: press))
        _ = denyButton.perform(press)
        await waitUntil { monitor.pendingTaskResponses[blockedTask.id]?.decision == .deny }
        #expect(monitor.pendingTaskResponses[blockedTask.id]?.decision == .deny)
        #expect(try repository.loadTaskResponses(taskID: blockedTask.id).last?.decision == .deny)
        await settle(onHost)
        #expect(findObject(in: onHost, label: AppLocalization.string("已拒绝", locale: language.locale)) != nil)
    }

    @Test
    @MainActor
    func taskProgressRowQuickReplyClearsDraftOnSuccessAndPreservesDraftOnFailure() async throws {
        let releaseAccessibility = EnhancedAccessibilityTestScope.acquire()
        defer { releaseAccessibility() }

        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let task = AIProgressTask(
            id: "gemini-session-reply",
            provider: .gemini,
            title: "Gemini",
            detail: "gemini-2.5-pro",
            progress: nil,
            status: .blocked,
            updatedAt: now
        )
        let locale = AppLanguage.english.locale

        @MainActor
        final class RowHostState: ObservableObject {
            @Published var pendingResponse: AITaskResponse?
            var submissions: [(AITaskResponseDecision, String?)] = []
            var shouldFail = false
            var latestPending: AITaskResponse?
        }
        let hostState = RowHostState()

        struct RowContainer: View {
            @ObservedObject var state: RowHostState
            let task: AIProgressTask
            let locale: Locale
            let submit: @MainActor (AITaskResponseDecision, String?) async throws -> AITaskResponse

            var body: some View {
                TaskProgressRow(
                    task: task,
                    showsInlineInteraction: true,
                    pendingResponse: state.pendingResponse,
                    locale: locale,
                    onSubmitResponse: submit
                )
                .environment(\.colorScheme, .dark)
                .environment(\.locale, locale)
            }
        }

        let host = NSHostingView(rootView: RowContainer(
            state: hostState,
            task: task,
            locale: locale,
            submit: { decision, message in
                hostState.submissions.append((decision, message))
                if hostState.shouldFail {
                    throw AIStateRepositoryError.storageFailure("disk full")
                }
                let response = AITaskResponse(
                    taskID: task.id,
                    provider: task.provider,
                    decision: decision,
                    message: message,
                    createdAt: now
                )
                hostState.latestPending = response
                hostState.pendingResponse = response
                return response
            }
        ))
        host.sizingOptions = []
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 380, height: 140),
            styleMask: .borderless,
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        window.contentView = host
        defer { window.contentView = nil; window.close() }

        func settle() async {
            for _ in 0..<8 {
                host.layoutSubtreeIfNeeded()
                await withCheckedContinuation { continuation in
                    DispatchQueue.main.async { continuation.resume() }
                }
            }
        }

        func findObject(label: String, role: NSAccessibility.Role? = nil) -> NSObject? {
            accessibilityObjects(host).first { object in
                (role == nil || value(object, "accessibilityRole") as? String == role?.rawValue)
                    && ["accessibilityLabel", "accessibilityValue", "accessibilityTitle"].contains {
                        value(object, $0) as? String == label
                    }
            }
        }

        func descendants(in view: NSView) -> [NSView] {
            view.subviews.flatMap { [$0] + descendants(in: $0) }
        }

        await settle()
        let textField = try #require(descendants(in: host).compactMap { $0 as? NSTextField }.first { $0.isEditable })
        let sendLabel = AppLocalization.string("发送快捷回复", locale: locale)
        let press = NSSelectorFromString("accessibilityPerformPress")

        // Success path: submits trimmed reply, clears draft, and displays queued status badge.
        textField.stringValue = "  Run unit tests  "
        NotificationCenter.default.post(name: NSControl.textDidChangeNotification, object: textField)
        await settle()

        let sendButton = try #require(findObject(label: sendLabel, role: .button))
        try #require(sendButton.responds(to: press))
        _ = sendButton.perform(press)
        for _ in 0..<20 where hostState.latestPending == nil {
            await settle()
        }
        #expect(hostState.submissions.count == 1)
        #expect(hostState.submissions[0].0 == .reply)
        #expect(hostState.submissions[0].1 == "Run unit tests")
        #expect(textField.stringValue.isEmpty)
        await settle()
        #expect(findObject(label: AppLocalization.string("已回复", locale: locale)) != nil)

        // Failure path: surfaces error badge and preserves typed draft text.
        hostState.shouldFail = true
        textField.stringValue = "Keep this draft"
        NotificationCenter.default.post(name: NSControl.textDidChangeNotification, object: textField)
        await settle()

        let retrySendButton = try #require(findObject(label: sendLabel, role: .button))
        try #require(retrySendButton.responds(to: press))
        _ = retrySendButton.perform(press)
        for _ in 0..<20 where hostState.submissions.count < 2 {
            await settle()
        }
        await settle()
        #expect(hostState.submissions.count == 2)
        #expect(hostState.submissions[1].0 == .reply)
        #expect(hostState.submissions[1].1 == "Keep this draft")
        #expect(textField.stringValue == "Keep this draft")
        #expect(findObject(label: AppLocalization.string("发送失败", locale: locale)) != nil)
    }

    @Test(arguments: AppLanguage.allCases, [false, true])
    func settingsSearchTracksInlineInteractionVisibility(language: AppLanguage, aiEnabled: Bool) {
        let settings = FeatureSettings(aiProgressEnabled: aiEnabled)
        let title = "AI 岛内审批与快捷回复"
        let matches = SettingsSearchIndex.results(
            for: AppLocalization.string(title, language: language),
            settings: settings,
            locale: language.locale
        ).filter { $0.section == .ai && $0.anchor == .row(title) }
        #expect(matches.count == (aiEnabled ? 1 : 0))
    }

    @Test
    func everyLanguageTranslatesInlineApprovalKeysWithMatchingPlaceholders() throws {
        let keys = [
            "AI 岛内审批与快捷回复",
            "在灵动岛 AI 任务行允许、拒绝或回复等待中的任务，并通过 zislactl hook 在本机回传；默认关闭，不读取对话正文",
            "允许",
            "拒绝",
            "回复或补充说明…",
            "发送快捷回复",
            "已允许",
            "已拒绝",
            "已回复",
            "已写入本机 zislactl hook 队列，等待工具读取",
            "发送失败",
            "允许 %@",
            "拒绝 %@",
            "无法读取 AI 任务响应",
        ]
        #expect(AppLanguage.allCases.count == 17)
        for language in AppLanguage.allCases {
            let table = try #require(stringsTable(for: language))
            for key in keys {
                let value = try #require(table[key], "\(language.rawValue) missing \(key)")
                #expect(!value.isEmpty)
                #expect(placeholders(in: value) == placeholders(in: key), "\(language.rawValue) placeholder mismatch for \(key)")
                #expect(AppLocalization.string(key, locale: language.locale) == value)
                if language != .simplifiedChinese {
                    #expect(value != key, "\(language.rawValue) left \(key) untranslated")
                }
            }
        }
        #expect(AppLocalization.string("允许", locale: Locale(identifier: "en")) == "Allow")
        #expect(AppLocalization.string("拒绝", locale: Locale(identifier: "ar")) == "رفض")
    }

    private func stringsTable(for language: AppLanguage) -> [String: String]? {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Resources/Localization/\(language.rawValue).lproj/Localizable.strings")
        return NSDictionary(contentsOf: url) as? [String: String]
    }

    private func placeholders(in text: String) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: #"%(?:ld|@|\d*\.?\d*[fd])"#) else { return [] }
        return regex.matches(in: text, range: NSRange(text.startIndex..., in: text))
            .compactMap { Range($0.range, in: text).map { String(text[$0]) } }
            .sorted()
    }

    @MainActor
    private func value(_ object: NSObject, _ key: String) -> Any? {
        object.responds(to: NSSelectorFromString(key)) ? object.value(forKey: key) : nil
    }

    @MainActor
    private func accessibilityObjects(_ object: NSObject) -> [NSObject] {
        [object] + (value(object, "accessibilityChildren") as? [NSObject] ?? []).flatMap(accessibilityObjects)
    }
}
