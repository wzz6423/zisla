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

        for provider in AIProvider.allCases {
            let task = AIProgressTask(
                id: "\(provider.rawValue)-session-1",
                provider: provider,
                title: provider.rawValue,
                progress: nil,
                status: .blocked,
                updatedAt: now
            )
            #expect(AIProgressModuleView.supportsInlineInteraction(for: task, enabled: true))
        }

        for pluginID in [GlidePlugin.id, AgentChatPlugin.id, AgentChatPlugin.orbitID, LipReadingPlugin.id] {
            let owned = AIProgressTask(id: pluginID, provider: .harness, title: "Plugin", progress: nil, status: .blocked, updatedAt: now)
            #expect(!AIProgressModuleView.supportsInlineInteraction(for: owned, enabled: true))
        }

        let allowResponse = AITaskResponse(taskID: blocked.id, provider: .gemini, decision: .allow, createdAt: now)
        let denyResponse = AITaskResponse(taskID: blocked.id, provider: .gemini, decision: .deny, createdAt: now)
        let replyResponse = AITaskResponse(taskID: blocked.id, provider: .gemini, decision: .reply, message: "Hold on", createdAt: now)
        #expect(!AIProgressModuleView.supportsInlineInteraction(for: blocked, enabled: true, pendingResponse: allowResponse))
        #expect(!AIProgressModuleView.supportsInlineInteraction(for: blocked, enabled: true, pendingResponse: denyResponse))
        #expect(AIProgressModuleView.supportsInlineInteraction(for: blocked, enabled: true, pendingResponse: replyResponse))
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
        let secondBlockedTask = AIProgressTask(
            id: "claude-session-ui",
            provider: .claude,
            title: "Claude Code",
            detail: "claude-sonnet-4",
            progress: nil,
            status: .blocked,
            updatedAt: now.addingTimeInterval(-1),
            startedAt: now.addingTimeInterval(-20)
        )
        try repository.upsert(blockedTask)
        try repository.upsert(secondBlockedTask)

        let monitor = AIStateMonitor(directoryURL: directory, activityDetectors: [], now: { now })
        defer { monitor.stop() }
        monitor.reload(includeUsageSamples: false)

        let allowLabel = AppLocalization.format("允许 %@", locale: language.locale, [blockedTask.title])
        let denyLabel = AppLocalization.format("拒绝 %@", locale: language.locale, [blockedTask.title])
        let secondAllowLabel = AppLocalization.format("允许 %@", locale: language.locale, [secondBlockedTask.title])
        let secondDenyLabel = AppLocalization.format("拒绝 %@", locale: language.locale, [secondBlockedTask.title])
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
                contentRect: NSRect(x: 0, y: 0, width: 752, height: 260),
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

        func findObjects(in host: NSView, label: String, role: NSAccessibility.Role? = nil) -> [NSObject] {
            allAccessibilityObjects(in: host).filter { object in
                (role == nil || value(object, "accessibilityRole") as? String == role?.rawValue)
                    && ["accessibilityLabel", "accessibilityValue", "accessibilityTitle"].contains {
                        value(object, $0) as? String == label
                    }
            }
        }

        func findObject(in host: NSView, label: String, role: NSAccessibility.Role? = nil) -> NSObject? {
            findObjects(in: host, label: label, role: role).first
        }

        // Disabled (default): no inline approval or reply controls are exposed.
        let (offHost, offWindow) = makeHost(enabled: false)
        await settle(offHost)
        #expect(findObject(in: offHost, label: allowLabel, role: .button) == nil)
        #expect(findObject(in: offHost, label: denyLabel, role: .button) == nil)
        #expect(findObject(in: offHost, label: sendLabel, role: .button) == nil)
        offWindow.contentView = nil
        offWindow.close()

        // Enabled: Reply, Send, Allow, and Deny share one compact row in order and stay within bounds.
        let (onHost, onWindow) = makeHost(enabled: true)
        defer { onWindow.contentView = nil; onWindow.close() }
        await settle(onHost)

        let allowButton = try #require(findObject(in: onHost, label: allowLabel, role: .button))
        let denyButton = try #require(findObject(in: onHost, label: denyLabel, role: .button))
        let allowRect = onWindow.convertFromScreen(try #require(allowButton as? any NSAccessibilityElementProtocol).accessibilityFrame())
        let denyRect = onWindow.convertFromScreen(try #require(denyButton as? any NSAccessibilityElementProtocol).accessibilityFrame())
        let sendButton = try #require(findObjects(in: onHost, label: sendLabel, role: .button).first { object in
            guard let element = object as? any NSAccessibilityElementProtocol else { return false }
            let rect = onWindow.convertFromScreen(element.accessibilityFrame())
            return abs(rect.midY - allowRect.midY) < 6
        })
        let replyField = try #require(findObjects(in: onHost, label: replyLabel, role: .textField).first { object in
            guard let element = object as? any NSAccessibilityElementProtocol else { return false }
            let rect = onWindow.convertFromScreen(element.accessibilityFrame())
            return abs(rect.midY - allowRect.midY) < 6
        })
        let sendRect = onWindow.convertFromScreen(try #require(sendButton as? any NSAccessibilityElementProtocol).accessibilityFrame())
        let replyRect = onWindow.convertFromScreen(try #require(replyField as? any NSAccessibilityElementProtocol).accessibilityFrame())
        let openSessionHelp = AppLocalization.format("在 %@ 中打开会话", locale: language.locale, [blockedTask.title])
        let sessionButton = try #require(allAccessibilityObjects(in: onHost).first { object in
            value(object, "accessibilityRole") as? String == NSAccessibility.Role.button.rawValue
                && value(object, "accessibilityHelp") as? String == openSessionHelp
        })
        let sessionButtonDescendants = Set(accessibilityObjects(sessionButton).map(ObjectIdentifier.init))
        #expect(!sessionButtonDescendants.contains(ObjectIdentifier(allowButton)))
        #expect(!sessionButtonDescendants.contains(ObjectIdentifier(denyButton)))
        #expect(!sessionButtonDescendants.contains(ObjectIdentifier(sendButton)))
        for rect in [replyRect, sendRect, allowRect, denyRect] {
            #expect(rect.minX >= -1 && rect.maxX <= onWindow.frame.width + 1)
            #expect(abs(rect.midY - allowRect.midY) < 4)
        }
        if language.isRightToLeft {
            #expect(denyRect.midX < allowRect.midX)
            #expect(allowRect.midX < sendRect.midX)
            #expect(sendRect.midX < replyRect.midX)
        } else {
            #expect(replyRect.midX < sendRect.midX)
            #expect(sendRect.midX < allowRect.midX)
            #expect(allowRect.midX < denyRect.midX)
        }

        func waitUntil(_ condition: @MainActor () -> Bool) async {
            for _ in 0..<200 {
                if condition() { return }
                onHost.layoutSubtreeIfNeeded()
                onHost.displayIfNeeded()
                try? await Task.sleep(for: .milliseconds(10))
            }
        }

        func hasAccessibleText(in host: NSView, text: String) -> Bool {
            allAccessibilityObjects(in: host).contains { object in
                ["accessibilityLabel", "accessibilityValue", "accessibilityTitle"].contains { key in
                    guard let candidate = value(object, key) as? String else { return false }
                    return candidate == text || candidate.contains(text)
                }
            }
        }

        let press = NSSelectorFromString("accessibilityPerformPress")
        let allowedBadge = AppLocalization.string("已允许", locale: language.locale)
        let deniedBadge = AppLocalization.string("已拒绝", locale: language.locale)
        #expect(!hasAccessibleText(in: onHost, text: allowedBadge))
        #expect(!hasAccessibleText(in: onHost, text: deniedBadge))

        // Allowing Gemini writes the hook response and dismisses Gemini's inline bar while leaving Claude's intact.
        try #require(allowButton.responds(to: press))
        _ = allowButton.perform(press)
        await waitUntil { monitor.pendingTaskResponses[blockedTask.id]?.decision == .allow }
        #expect(monitor.pendingTaskResponses[blockedTask.id]?.decision == .allow)
        #expect(try repository.loadTaskResponses(taskID: blockedTask.id).last?.decision == .allow)
        await settle(onHost)
        #expect(hasAccessibleText(in: onHost, text: allowedBadge))
        #expect(findObject(in: onHost, label: allowLabel, role: .button) == nil)
        #expect(findObject(in: onHost, label: denyLabel, role: .button) == nil)
        #expect(findObject(in: onHost, label: secondAllowLabel, role: .button) != nil)

        // Denying Claude Code writes the hook response and dismisses the remaining inline bar.
        let secondDenyButton = try #require(findObject(in: onHost, label: secondDenyLabel, role: .button))
        try #require(secondDenyButton.responds(to: press))
        _ = secondDenyButton.perform(press)
        await waitUntil { monitor.pendingTaskResponses[secondBlockedTask.id]?.decision == .deny }
        #expect(monitor.pendingTaskResponses[secondBlockedTask.id]?.decision == .deny)
        #expect(try repository.loadTaskResponses(taskID: secondBlockedTask.id).last?.decision == .deny)
        await settle(onHost)
        #expect(hasAccessibleText(in: onHost, text: deniedBadge))
        #expect(findObject(in: onHost, label: secondAllowLabel, role: .button) == nil)
        #expect(findObject(in: onHost, label: secondDenyLabel, role: .button) == nil)
        #expect(findObject(in: onHost, label: sendLabel, role: .button) == nil)

        // Once a task resumes running, any unconsumed allow/deny badge clears immediately.
        var resumedTask = blockedTask
        resumedTask.status = .running
        try repository.upsert(resumedTask)
        monitor.reload(includeUsageSamples: false)
        await waitUntil { monitor.state.tasks.first(where: { $0.id == blockedTask.id })?.status == .running }
        await settle(onHost)
        #expect(!hasAccessibleText(in: onHost, text: allowedBadge))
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
            contentRect: NSRect(x: 0, y: 0, width: 380, height: 160),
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
                host.displayIfNeeded()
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
        let textView = try #require(descendants(in: host).compactMap { $0 as? NSTextView }.first { $0.isEditable })
        let scrollView = try #require(textView.enclosingScrollView)
        let placeholderLabel = AppLocalization.string("回复或补充说明…", locale: locale)
        let sendLabel = AppLocalization.string("发送快捷回复", locale: locale)
        let press = NSSelectorFromString("accessibilityPerformPress")

        // Transparent composer surface: focusing never paints an opaque AppKit field background.
        #expect(!textView.drawsBackground)
        #expect(textView.backgroundColor == .clear)
        #expect(textView.focusRingType == .none)
        #expect(!scrollView.drawsBackground)
        #expect(!scrollView.contentView.drawsBackground)
        #expect(scrollView.focusRingType == .none)
        #expect(window.makeFirstResponder(textView))
        await settle()
        #expect(!textView.drawsBackground)
        #expect(findObject(label: placeholderLabel, role: .staticText) != nil)

        // Active IME composition hides the placeholder so Pinyin/kana never overlaps it.
        textView.setMarkedText("ni", selectedRange: NSRange(location: 2, length: 0), replacementRange: NSRange(location: NSNotFound, length: 0))
        await settle()
        #expect(findObject(label: placeholderLabel, role: .staticText) == nil)
        textView.unmarkText()
        textView.string = ""
        NotificationCenter.default.post(name: NSText.didChangeNotification, object: textView)
        await settle()
        #expect(findObject(label: placeholderLabel, role: .staticText) != nil)

        // Pressing Escape resigns focus cleanly from the inline reply input.
        textView.doCommand(by: #selector(NSResponder.cancelOperation(_:)))
        await settle()
        #expect(window.firstResponder !== textView)

        // Empty draft keeps the Glider send button disabled and prevents empty submissions.
        let idleSendButton = try #require(findObject(label: sendLabel, role: .button))
        #expect(value(idleSendButton, "isAccessibilityEnabled") as? Bool == false)

        // Success path: submits trimmed reply via Glider send button, clears draft, and displays queued status badge.
        textView.string = "  Run unit tests  "
        NotificationCenter.default.post(name: NSText.didChangeNotification, object: textView)
        await settle()

        let sendButton = try #require(findObject(label: sendLabel, role: .button))
        #expect(value(sendButton, "isAccessibilityEnabled") as? Bool == true)
        try #require(sendButton.responds(to: press))
        _ = sendButton.perform(press)
        for _ in 0..<20 where hostState.latestPending == nil {
            await settle()
        }
        #expect(hostState.submissions.count == 1)
        #expect(hostState.submissions[0].0 == .reply)
        #expect(hostState.submissions[0].1 == "Run unit tests")
        #expect(textView.string.isEmpty)
        await settle()
        #expect(findObject(label: AppLocalization.string("已回复", locale: locale)) != nil)

        // Pressing Return submits directly and clears draft.
        textView.string = "Continue with release"
        NotificationCenter.default.post(name: NSText.didChangeNotification, object: textView)
        await settle()
        textView.doCommand(by: #selector(NSResponder.insertNewline(_:)))
        for _ in 0..<20 where hostState.submissions.count < 2 {
            await settle()
        }
        await settle()
        #expect(hostState.submissions.count == 2)
        #expect(hostState.submissions[1].0 == .reply)
        #expect(hostState.submissions[1].1 == "Continue with release")
        #expect(textView.string.isEmpty)

        // Failure path: surfaces error badge and preserves typed draft text.
        hostState.shouldFail = true
        textView.string = "Keep this draft"
        NotificationCenter.default.post(name: NSText.didChangeNotification, object: textView)
        await settle()

        let retrySendButton = try #require(findObject(label: sendLabel, role: .button))
        try #require(retrySendButton.responds(to: press))
        _ = retrySendButton.perform(press)
        for _ in 0..<20 where hostState.submissions.count < 3 {
            await settle()
        }
        await settle()
        #expect(hostState.submissions.count == 3)
        #expect(hostState.submissions[2].0 == .reply)
        #expect(hostState.submissions[2].1 == "Keep this draft")
        #expect(textView.string == "Keep this draft")
        #expect(findObject(label: AppLocalization.string("发送失败", locale: locale)) != nil)
    }

    @Test
    @MainActor
    func taskProgressRowResetsDraftAndErrorWhenInlineBarHidesAndReappears() async throws {
        let releaseAccessibility = EnhancedAccessibilityTestScope.acquire()
        defer { releaseAccessibility() }

        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let task = AIProgressTask(
            id: "gemini-session-cycle",
            provider: .gemini,
            title: "Gemini",
            detail: "gemini-2.5-pro",
            progress: nil,
            status: .blocked,
            updatedAt: now
        )
        let locale = AppLanguage.english.locale

        @MainActor
        final class CycleState: ObservableObject {
            @Published var showsInlineInteraction = true
            var shouldFail = true
            var submissions: [(AITaskResponseDecision, String?)] = []
        }
        let state = CycleState()

        struct CycleContainer: View {
            @ObservedObject var state: CycleState
            let task: AIProgressTask
            let locale: Locale
            let submit: @MainActor (AITaskResponseDecision, String?) async throws -> AITaskResponse

            var body: some View {
                TaskProgressRow(
                    task: task,
                    showsInlineInteraction: state.showsInlineInteraction,
                    pendingResponse: nil,
                    locale: locale,
                    onSubmitResponse: submit
                )
                .environment(\.colorScheme, .dark)
                .environment(\.locale, locale)
            }
        }

        let host = NSHostingView(rootView: CycleContainer(
            state: state,
            task: task,
            locale: locale,
            submit: { decision, message in
                state.submissions.append((decision, message))
                if state.shouldFail {
                    throw AIStateRepositoryError.storageFailure("disk full")
                }
                return AITaskResponse(taskID: task.id, provider: task.provider, decision: decision, message: message, createdAt: now)
            }
        ))
        host.sizingOptions = []
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 380, height: 160),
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
                host.displayIfNeeded()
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

        let sendLabel = AppLocalization.string("发送快捷回复", locale: locale)
        let allowLabel = AppLocalization.format("允许 %@", locale: locale, [task.title])
        let failedLabel = AppLocalization.string("发送失败", locale: locale)
        let press = NSSelectorFromString("accessibilityPerformPress")

        await settle()
        let firstTextView = try #require(descendants(in: host).compactMap { $0 as? NSTextView }.first { $0.isEditable })
        firstTextView.string = "abandoned draft"
        NotificationCenter.default.post(name: NSText.didChangeNotification, object: firstTextView)
        await settle()

        let sendButton = try #require(findObject(label: sendLabel, role: .button))
        try #require(sendButton.responds(to: press))
        _ = sendButton.perform(press)
        for _ in 0..<20 where state.submissions.isEmpty {
            await settle()
        }
        await settle()
        #expect(state.submissions.count == 1)
        #expect(findObject(label: failedLabel) != nil)

        state.showsInlineInteraction = false
        await settle()
        #expect(findObject(label: sendLabel, role: .button) == nil)
        #expect(findObject(label: failedLabel) == nil)

        state.shouldFail = false
        state.showsInlineInteraction = true
        await settle()
        let secondTextView = try #require(descendants(in: host).compactMap { $0 as? NSTextView }.first { $0.isEditable })
        #expect(secondTextView.string.isEmpty)
        #expect(findObject(label: failedLabel) == nil)

        let allowButton = try #require(findObject(label: allowLabel, role: .button))
        try #require(allowButton.responds(to: press))
        _ = allowButton.perform(press)
        for _ in 0..<20 where state.submissions.count < 2 {
            await settle()
        }
        #expect(state.submissions.count == 2)
        #expect(state.submissions[1].0 == .allow)
        #expect(state.submissions[1].1 == nil)
    }

    @Test
    @MainActor
    func taskProgressRowSanitizesCarriageReturnAndDisablesOversizeReplyWithoutBlockingAllow() async throws {
        let releaseAccessibility = EnhancedAccessibilityTestScope.acquire()
        defer { releaseAccessibility() }

        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let task = AIProgressTask(
            id: "gemini-session-sanitize",
            provider: .gemini,
            title: "Gemini",
            detail: "gemini-2.5-pro",
            progress: nil,
            status: .blocked,
            updatedAt: now
        )
        let locale = AppLanguage.english.locale

        @MainActor
        final class SubmitRecorder {
            var submissions: [(AITaskResponseDecision, String?)] = []
        }
        let recorder = SubmitRecorder()

        let host = NSHostingView(rootView: TaskProgressRow(
            task: task,
            showsInlineInteraction: true,
            pendingResponse: nil,
            locale: locale,
            onSubmitResponse: { decision, message in
                recorder.submissions.append((decision, message))
                let response = AITaskResponse(taskID: task.id, provider: task.provider, decision: decision, message: message, createdAt: now)
                #expect(response.isValid)
                return response
            }
        )
        .environment(\.colorScheme, .dark)
        .environment(\.locale, locale))
        host.sizingOptions = []
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 380, height: 160),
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
                host.displayIfNeeded()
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

        let sendLabel = AppLocalization.string("发送快捷回复", locale: locale)
        let allowLabel = AppLocalization.format("允许 %@", locale: locale, [task.title])
        let press = NSSelectorFromString("accessibilityPerformPress")

        await settle()
        let textView = try #require(descendants(in: host).compactMap { $0 as? NSTextView }.first { $0.isEditable })

        textView.string = "line1\rline2"
        NotificationCenter.default.post(name: NSText.didChangeNotification, object: textView)
        await settle()
        #expect(textView.string == "line1 line2")

        let sendButton = try #require(findObject(label: sendLabel, role: .button))
        #expect(value(sendButton, "isAccessibilityEnabled") as? Bool == true)
        try #require(sendButton.responds(to: press))
        _ = sendButton.perform(press)
        for _ in 0..<20 where recorder.submissions.isEmpty {
            await settle()
        }
        await settle()
        #expect(recorder.submissions.count == 1)
        #expect(recorder.submissions[0].0 == .reply)
        #expect(recorder.submissions[0].1 == "line1 line2")
        #expect(textView.string.isEmpty)

        textView.string = String(repeating: "a", count: AITaskResponse.maximumMessageBytes + 1)
        NotificationCenter.default.post(name: NSText.didChangeNotification, object: textView)
        await settle()

        let oversizeSendButton = try #require(findObject(label: sendLabel, role: .button))
        #expect(value(oversizeSendButton, "isAccessibilityEnabled") as? Bool == false)

        let allowButton = try #require(findObject(label: allowLabel, role: .button))
        try #require(allowButton.responds(to: press))
        _ = allowButton.perform(press)
        for _ in 0..<20 where recorder.submissions.count < 2 {
            await settle()
        }
        #expect(recorder.submissions.count == 2)
        #expect(recorder.submissions[1].0 == .allow)
        #expect(recorder.submissions[1].1 == nil)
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
