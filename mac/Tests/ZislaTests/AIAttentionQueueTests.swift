import AppKit
import SwiftUI
import Testing
import ZislaCore

@testable import Zisla

@MainActor
struct AIAttentionQueueTests {
    @Test
    func waitingTasksStayFirstAndPreserveRecencyAndExistingSessionLinks() throws {
        let session = try #require(URL(string: "codex://threads/attention-fixture"))
        let tasks = [
            task("queued", .queued, 40),
            task("blocked-older", .blocked, 20),
            task("error", .error, 50),
            task("blocked-newer", .blocked, 30, sessionURL: session),
            task("running", .running, 60),
            task("succeeded", .succeeded, 70),
            task("failed", .failed, 80),
        ]
        let enabled = AIAttentionQueue.tasksForList(tasks, prioritizesAttention: true)
        #expect(enabled.attention.map(\.id) == ["blocked-newer", "blocked-older"])
        #expect(enabled.attention.map(\.sessionURL) == [session, nil])
        #expect(enabled.other.map(\.id) == ["running", "error", "queued"])

        let disabled = AIAttentionQueue.tasksForList(tasks, prioritizesAttention: false)
        #expect(disabled.attention.isEmpty)
        #expect(disabled.other.map(\.id) == ["running", "error", "queued", "blocked-newer", "blocked-older"])
    }

    @Test
    func countRequiresBothSwitchesAndStopsCountingResolvedTasks() {
        var settings = FeatureSettings.default
        var newer = task("newer", .blocked, 20)
        let older = task("older", .blocked, 10)
        let error = task("error", .error, 30)
        #expect(AIAttentionQueue.count(in: [newer, older, error], settings: settings) == 0)
        settings.aiAttentionQueueEnabled = true
        #expect(AIAttentionQueue.count(in: [newer, older, error], settings: settings) == 2)
        settings.aiProgressEnabled = false
        #expect(AIAttentionQueue.count(in: [newer, older, error], settings: settings) == 0)
        settings.aiProgressEnabled = true

        newer.status = .running
        #expect(AIAttentionQueue.count(in: [newer, older, error], settings: settings) == 1)
        #expect(AIAttentionQueue.count(in: [newer, error], settings: settings) == 0)
        let after = AIAttentionQueue.tasksForList([newer, error], prioritizesAttention: true)
        #expect(after.attention.isEmpty)
        #expect(after.other.map(\.status) == [.error, .running])
    }

    @Test
    func sessionRowUsesOnlyItsSuppliedRoute() async throws {
        _ = NSApplication.shared
        let releaseAccessibility = EnhancedAccessibilityTestScope.acquire()
        defer { releaseAccessibility() }
        let session = try #require(URL(string: "codex://threads/attention-fixture"))
        var opened: [URL] = []
        let host = NSHostingView(rootView: TaskProgressRow(task: task("waiting", .blocked, 1, sessionURL: session),
                                                           openSession: { opened.append($0) }))
        let panel = NSPanel(contentRect: CGRect(x: -100_000, y: -100_000, width: 360, height: 54),
                            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isReleasedWhenClosed = false
        panel.contentView = host
        panel.orderFrontRegardless()
        defer { panel.close() }

        func sessionButton() -> NSObject? {
            let role = NSSelectorFromString("accessibilityRole")
            return accessibilityObjects(in: host).first {
                $0.responds(to: role)
                    && $0.value(forKey: "accessibilityRole") as? String == NSAccessibility.Role.button.rawValue
            }
        }

        await settle(host)
        let linkedRow = try #require(sessionButton())
        let action = NSSelectorFromString("accessibilityPerformPress")
        try #require(linkedRow.responds(to: action))
        _ = linkedRow.perform(action)
        #expect(opened == [session])

        host.rootView.task.sessionURL = nil
        await settle(host)
        #expect(sessionButton() == nil)
        #expect(opened == [session])
        #expect(!panel.isKeyWindow)
    }

    @Test
    func everyLanguageTranslatesTheActualSettingsAndBadgeKeys() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let settings = try String(contentsOf: root.appendingPathComponent("Sources/Zisla/SettingsView.swift"), encoding: .utf8)
        let badge = try String(contentsOf: root.appendingPathComponent("Sources/Zisla/CompactAIAttentionBadge.swift"), encoding: .utf8)
        let toggle = try #require(settings.firstMatch(
            of: /featureToggle\("([^"]+)", detail: "([^"]+)",\s+symbol: "[^"]+", keyPath: \\.aiAttentionQueueEnabled\)/
        ))
        let label = try #require(badge.firstMatch(of: /accessibilityLabel\(AppLocalization.text\("([^"]+)", badge.count\)\)/))
        let keys = [String(toggle.1), String(toggle.2), String(label.1)]
        for language in AppLanguage.allCases {
            let url = root.appendingPathComponent("Resources/Localization/\(language.rawValue).lproj/Localizable.strings")
            let table = try #require(NSDictionary(contentsOf: url) as? [String: String])
            for key in keys {
                let translation = try #require(table[key], "\(language.rawValue): \(key)")
                #expect(!translation.isEmpty)
                #expect(key.components(separatedBy: "%ld").count == translation.components(separatedBy: "%ld").count)
                if language != .simplifiedChinese { #expect(key != translation) }
                #expect(AppLocalization.string(key, language: language) == translation)
            }
        }
        #expect(AppLocalization.string(keys[0], language: .english) == "Needs My Attention")
        #expect(AppLocalization.string(keys[0], language: .traditionalChinese) == "待我處理")
    }

    private func task(_ id: String, _ status: AIProgressStatus, _ time: TimeInterval, sessionURL: URL? = nil) -> AIProgressTask {
        AIProgressTask(id: id, provider: .codex, title: id, progress: nil, status: status,
                       updatedAt: Date(timeIntervalSince1970: time), sessionURL: sessionURL)
    }

    private func settle(_ host: NSView) async {
        for _ in 0..<4 {
            host.layoutSubtreeIfNeeded()
            await withCheckedContinuation { continuation in DispatchQueue.main.async { continuation.resume() } }
        }
    }

    private func accessibilityObjects(in host: NSView) -> [NSObject] {
        let children = NSSelectorFromString("accessibilityChildren")
        func collect(_ object: NSObject) -> [NSObject] {
            guard object.responds(to: children) else { return [object] }
            return [object] + (object.value(forKey: "accessibilityChildren") as? [NSObject] ?? []).flatMap(collect)
        }
        return (host.accessibilityChildren() as? [NSObject] ?? []).flatMap(collect)
    }
}
