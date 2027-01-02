import AppKit
import CoreGraphics
import Foundation
import Testing
import ZislaCore
@testable import ZislaKit
@testable import Zisla

private struct GlideEmptyTestSecretStore: AIAgentSecretStoring {
    func secret(for _: String) throws -> String? { nil }
    func setSecret(_: String, for _: String) throws {}
    func removeSecret(for _: String) throws {}
}

struct GlideInputPickerPredictionTests {
    private static func makeWindowInfo(for window: GlideWindow) -> [[String: Any]] {
        [[
            kCGWindowOwnerPID as String: NSNumber(value: window.pid),
            kCGWindowLayer as String: 0,
            kCGWindowNumber as String: NSNumber(value: window.id),
            kCGWindowAlpha as String: 1,
            kCGWindowBounds as String: [
                "X": window.bounds.minX,
                "Y": window.bounds.minY,
                "Width": window.bounds.width,
                "Height": window.bounds.height,
            ],
        ]]
    }

    @Test @MainActor
    func foregroundFallbackThrowsChangedAndNeverWarpsOrDeliversWhenActivationFails() async {
        let bounds = CGRect(x: 100, y: 200, width: 800, height: 600)
        let window = GlideWindow(pid: 100_001, id: 17, bounds: bounds)
        let saved = CGPoint(x: 20, y: 30)
        let targetPoint = CGPoint(x: 500, y: 500)
        let targetQuartz = GlideStep.location(targetPoint, in: bounds)
        var warpedPoints: [CGPoint] = []
        var deliveredEvents: [CGEventType] = []

        do {
            try await GlideInput.postForegroundFallback(
                .click(targetPoint, count: 1),
                in: window,
                windowElement: AXUIElementCreateApplication(window.pid),
                hasAccess: { true },
                validateWindow: { _ in AXUIElementCreateApplication(window.pid) },
                currentCursor: { saved },
                warpCursor: { warpedPoints.append($0) },
                activate: { _, _ in false },
                isAppActive: { _ in false },
                windowInfo: { _ in Self.makeWindowInfo(for: window) },
                deliver: { deliveredEvents.append($0.type) },
                sleep: { _ in }
            )
            Issue.record("Expected GlideError.changed when target app fails to activate")
        } catch let error as GlideError {
            #expect(error == .changed)
        } catch {
            Issue.record("Expected GlideError.changed, got \(error)")
        }

        #expect(deliveredEvents.isEmpty)
        #expect(!warpedPoints.contains(targetQuartz))
    }

    @Test @MainActor
    func foregroundFallbackReleasesMouseUpBeforeRestoringCursorWhenCancelledAfterMouseDown() async throws {
        let bounds = CGRect(x: 100, y: 200, width: 800, height: 600)
        let window = GlideWindow(pid: 100_001, id: 19, bounds: bounds)
        let saved = CGPoint(x: 20, y: 30)
        let targetPoint = CGPoint(x: 500, y: 500)
        var trace: [String] = []
        var lastDelivered: CGEventType?

        do {
            try await GlideInput.postForegroundFallback(
                .click(targetPoint, count: 1),
                in: window,
                windowElement: AXUIElementCreateApplication(window.pid),
                hasAccess: { true },
                validateWindow: { _ in AXUIElementCreateApplication(window.pid) },
                currentCursor: { saved },
                warpCursor: { point in
                    trace.append("warp:\(Int(point.x.rounded())),\(Int(point.y.rounded()))")
                },
                activate: { _, _ in true },
                isAppActive: { _ in true },
                windowInfo: { _ in Self.makeWindowInfo(for: window) },
                deliver: { event in
                    lastDelivered = event.type
                    trace.append("event:\(event.type.rawValue)")
                },
                sleep: { _ in
                    if lastDelivered == .leftMouseDown {
                        throw CancellationError()
                    }
                }
            )
            Issue.record("Expected CancellationError during leftMouseDown sleep")
        } catch is CancellationError {
            // Expected cancellation path.
        } catch {
            Issue.record("Expected CancellationError, got \(error)")
        }

        let downEntry = "event:\(CGEventType.leftMouseDown.rawValue)"
        let upEntry = "event:\(CGEventType.leftMouseUp.rawValue)"
        let restoreEntry = "warp:\(Int(saved.x.rounded())),\(Int(saved.y.rounded()))"
        let downIndex = try #require(trace.firstIndex(of: downEntry))
        let upIndex = try #require(trace.firstIndex(of: upEntry))
        let restoreIndex = try #require(trace.lastIndex(of: restoreEntry))
        #expect(downIndex < upIndex)
        #expect(upIndex < restoreIndex)
    }

    @Test @MainActor
    func foregroundFallbackDoesNotDuplicateMouseUpWhenCancelledBetweenDoubleClicks() async {
        let bounds = CGRect(x: 100, y: 200, width: 800, height: 600)
        let window = GlideWindow(pid: 100_001, id: 23, bounds: bounds)
        let saved = CGPoint(x: 20, y: 30)
        let targetPoint = CGPoint(x: 500, y: 500)
        var delivered: [CGEventType] = []

        do {
            try await GlideInput.postForegroundFallback(
                .click(targetPoint, count: 2),
                in: window,
                windowElement: AXUIElementCreateApplication(window.pid),
                hasAccess: { true },
                validateWindow: { _ in AXUIElementCreateApplication(window.pid) },
                currentCursor: { saved },
                warpCursor: { _ in },
                activate: { _, _ in true },
                isAppActive: { _ in true },
                windowInfo: { _ in Self.makeWindowInfo(for: window) },
                deliver: { delivered.append($0.type) },
                sleep: { _ in
                    if delivered.last == .leftMouseUp {
                        throw CancellationError()
                    }
                }
            )
            Issue.record("Expected CancellationError after first leftMouseUp")
        } catch is CancellationError {
            // Expected cancellation path.
        } catch {
            Issue.record("Expected CancellationError, got \(error)")
        }

        #expect(delivered.filter { $0 == .leftMouseDown }.count == 1)
        #expect(delivered.filter { $0 == .leftMouseUp }.count == 1)
    }

    @Test
    func pickerDirectLabelExcludesValuesForSecureAndTextInputRoles() {
        var readAttributes: [String] = []
        let secretLabel = GlidePicker.directLabel(role: "AXSecureTextField", subrole: nil) { name in
            readAttributes.append(name)
            return name == kAXValueAttribute ? "super-secret" : "   "
        }
        #expect(secretLabel == nil)
        #expect(!readAttributes.contains(kAXValueAttribute))
        #expect(!readAttributes.contains("AXPlaceholderValue"))

        readAttributes.removeAll()
        let subroleSecret = GlidePicker.directLabel(role: kAXTextFieldRole, subrole: kAXSecureTextFieldSubrole) { name in
            readAttributes.append(name)
            return name == kAXValueAttribute ? "pin-1234" : nil
        }
        #expect(subroleSecret == nil)
        #expect(!readAttributes.contains(kAXValueAttribute))
        #expect(!readAttributes.contains("AXPlaceholderValue"))

        for role in [kAXTextFieldRole, kAXTextAreaRole, kAXComboBoxRole, "AXSearchField"] {
            readAttributes.removeAll()
            let empty = GlidePicker.directLabel(role: role, subrole: nil) { name in
                readAttributes.append(name)
                return name == kAXValueAttribute ? "private draft text" : nil
            }
            #expect(empty == nil)
            #expect(!readAttributes.contains(kAXValueAttribute))

            readAttributes.removeAll()
            let placeholder = GlidePicker.directLabel(role: role, subrole: nil) { name in
                readAttributes.append(name)
                switch name {
                case "AXPlaceholderValue": return "Search songs"
                case kAXValueAttribute: return "private query"
                default: return " "
                }
            }
            #expect(placeholder == "Search songs")
            #expect(!readAttributes.contains(kAXValueAttribute))

            readAttributes.removeAll()
            let titled = GlidePicker.directLabel(role: role, subrole: nil) { name in
                readAttributes.append(name)
                switch name {
                case kAXTitleAttribute: return "Email"
                case kAXValueAttribute: return "user@example.com"
                default: return nil
                }
            }
            #expect(titled == "Email")
            #expect(!readAttributes.contains(kAXValueAttribute))
        }

        for role in [kAXButtonRole, kAXStaticTextRole] {
            readAttributes.removeAll()
            let label = GlidePicker.directLabel(role: role, subrole: nil) { name in
                readAttributes.append(name)
                return name == kAXValueAttribute ? "Play" : "  "
            }
            #expect(label == "Play")
            #expect(readAttributes.contains(kAXValueAttribute))
        }
    }

    @Test(.timeLimit(.minutes(1))) @MainActor
    func postTaskIdleTransitionPredictsUsingCompletedTargetApplicationWithoutOverride() async throws {
        final class StubRunningApplication: NSRunningApplication, @unchecked Sendable {
            private let stubName: String
            private let stubBundleID: String
            private let stubPID: pid_t

            init(name: String, bundleID: String, pid: pid_t) {
                stubName = name
                stubBundleID = bundleID
                stubPID = pid
                super.init()
            }

            override var localizedName: String? { stubName }
            override var bundleIdentifier: String? { stubBundleID }
            override var processIdentifier: pid_t { stubPID }
            override var isTerminated: Bool { false }
        }

        actor Recorder {
            var calls: [(appName: String, bundleID: String)] = []
            func record(appName: String, bundleID: String) {
                calls.append((appName, bundleID))
            }
            func snapshot() -> [(appName: String, bundleID: String)] { calls }
        }

        let suite = "glide-post-task-prediction-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(suite)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let monitor = AIStateMonitor(directoryURL: directory, activityDetectors: [])
        let store = AIAgentStore(
            storageURL: directory.appendingPathComponent("models.json"),
            secretStore: GlideEmptyTestSecretStore()
        )
        let gemmaUUID = try #require(UUID(uuidString: "9CF581B1-E5D2-45EC-90B2-278C95D36D8B"))
        store.upsertLocalModel(AIAgentLocalModel(
            id: gemmaUUID,
            name: GlideGemma.name,
            endpoint: AIEndpoint(name: "Mock", baseURL: "http://127.0.0.1:1234", isEnabled: true),
            modelName: GlideGemma.name,
            isEnabled: true
        ))

        let recorder = Recorder()
        let plugin = GlidePlugin(
            store: store,
            language: AppLanguageStore(defaults: defaults),
            defaults: defaults,
            isGemmaInstalled: { true },
            secureInputEnabled: { false },
            predictionTarget: nil,
            localModelPredictor: { appName, bundleID, _, _ in
                await recorder.record(appName: appName, bundleID: bundleID)
                return "打开歌词"
            }
        )
        defer {
            plugin.shutdown()
            monitor.stop()
            defaults.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(at: directory)
        }

        plugin.session = GlideSession(
            runtime: {
                GlideRuntime(
                    capture: { Data([0x01]) },
                    plan: { _ in #"["done","Done",false]"# },
                    target: { _ in throw GlideError.unresolved },
                    perform: { _ in },
                    finish: {}
                )
            },
            highlight: { _ in }
        )
        plugin.options.enabled = true
        plugin.options.model = GlideGemma.reference
        plugin.start(monitor: monitor)
        try #require(plugin.preview(""))

        let completedApp = StubRunningApplication(name: "Music", bundleID: "com.example.music", pid: 42_424)
        plugin.targetApplication = completedApp
        plugin.lastCompletedCommand = "打开播放列表"
        plugin.session.submit("打开播放列表")
        await plugin.session.task?.value
        for _ in 0..<200 {
            if !plugin.predictedAction.isEmpty, !(await recorder.snapshot()).isEmpty {
                break
            }
            try await Task.sleep(for: .milliseconds(5))
        }

        let calls = await recorder.snapshot()
        #expect(calls.count == 1)
        #expect(calls.first?.appName == "Music")
        #expect(calls.first?.bundleID == "com.example.music")
        #expect(plugin.predictedAction == "打开歌词")
    }

    @Test(.timeLimit(.minutes(1))) @MainActor
    func closeCancelsInFlightPredictionTask() async throws {
        actor Gate {
            private var startedContinuation: CheckedContinuation<Void, Never>?
            private var cancelledContinuation: CheckedContinuation<Bool, Never>?
            private var isStarted = false
            private var isCancelled = false

            func markStarted() {
                isStarted = true
                startedContinuation?.resume()
                startedContinuation = nil
            }

            func waitUntilStarted() async {
                if isStarted { return }
                await withCheckedContinuation { startedContinuation = $0 }
            }

            func markCancelled() {
                isCancelled = true
                cancelledContinuation?.resume(returning: true)
                cancelledContinuation = nil
            }

            func waitUntilCancelled() async -> Bool {
                if isCancelled { return true }
                return await withCheckedContinuation { continuation in
                    cancelledContinuation = continuation
                    Task {
                        try? await Task.sleep(for: .milliseconds(250))
                        self.finishIfPending()
                    }
                }
            }

            private func finishIfPending() {
                if let pending = cancelledContinuation {
                    cancelledContinuation = nil
                    pending.resume(returning: isCancelled)
                }
            }
        }

        let suite = "glide-cancel-prediction-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(suite)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let store = AIAgentStore(
            storageURL: directory.appendingPathComponent("models.json"),
            secretStore: GlideEmptyTestSecretStore()
        )
        let gemmaUUID = try #require(UUID(uuidString: "9CF581B1-E5D2-45EC-90B2-278C95D36D8B"))
        store.upsertLocalModel(AIAgentLocalModel(
            id: gemmaUUID,
            name: GlideGemma.name,
            endpoint: AIEndpoint(name: "Mock", baseURL: "http://127.0.0.1:1234", isEnabled: true),
            modelName: GlideGemma.name,
            isEnabled: true
        ))

        let gate = Gate()
        let plugin = GlidePlugin(
            store: store,
            language: AppLanguageStore(defaults: defaults),
            defaults: defaults,
            isGemmaInstalled: { true },
            secureInputEnabled: { false },
            predictionTarget: { ("Music", "com.example.music") },
            localModelPredictor: { _, _, _, _ in
                await gate.markStarted()
                return await withTaskCancellationHandler {
                    while !Task.isCancelled {
                        do {
                            try await Task.sleep(for: .seconds(2))
                        } catch {
                            break
                        }
                    }
                    return nil
                } onCancel: {
                    Task { await gate.markCancelled() }
                }
            }
        )
        defer {
            plugin.shutdown()
            defaults.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(at: directory)
        }

        plugin.options.enabled = true
        plugin.options.model = GlideGemma.reference
        plugin.lastCompletedCommand = "打开播放列表"
        try #require(plugin.preview(""))
        await gate.waitUntilStarted()

        plugin.close()
        let wasCancelled = await gate.waitUntilCancelled()
        #expect(wasCancelled)
        #expect(plugin.predictedAction.isEmpty)
    }

    @Test
    func pickerHoverLabelStopsAtSharedDeadlineAndAvoidsDescendantWalkOnAncestors() {
        let start = ContinuousClock.now
        let deadline = start + .milliseconds(80)
        var current = start

        // Deadline expired before descendantText: stops immediately with fallback.
        var descendantCalls = 0
        var parentCalls = 0
        let expiredBeforeDescendant = GlidePicker.resolveHoverLabel(
            element: 0,
            fallback: "Safari",
            deadline: deadline,
            now: { current },
            directLabelOf: { _ in
                current = deadline
                return nil
            },
            descendantTextOf: { _ in
                descendantCalls += 1
                return "Should not run"
            },
            parentOf: { _ in
                parentCalls += 1
                return 1
            },
            ownLabelOf: { _ in "Ancestor" }
        )
        #expect(expiredBeforeDescendant == "Safari")
        #expect(descendantCalls == 0)
        #expect(parentCalls == 0)

        // Deadline expires after hop 1: stops before hops 2 and 3.
        current = start
        descendantCalls = 0
        parentCalls = 0
        var ownLabelCalls: [Int] = []
        let expiredMidWalk = GlidePicker.resolveHoverLabel(
            element: 0,
            fallback: "Safari",
            deadline: deadline,
            now: { current },
            directLabelOf: { _ in nil },
            descendantTextOf: { _ in
                descendantCalls += 1
                return ""
            },
            parentOf: { node in
                parentCalls += 1
                return node + 1
            },
            ownLabelOf: { node in
                ownLabelCalls.append(node)
                current = deadline
                return nil
            }
        )
        #expect(expiredMidWalk == "Safari")
        #expect(descendantCalls == 1)
        #expect(ownLabelCalls == [1])
        #expect(parentCalls == 1)

        // Deadline expires during parentOf: skips ownLabelOf on that ancestor.
        current = start
        descendantCalls = 0
        ownLabelCalls = []
        let expiredDuringParent = GlidePicker.resolveHoverLabel(
            element: 0,
            fallback: "Safari",
            deadline: deadline,
            now: { current },
            directLabelOf: { _ in nil },
            descendantTextOf: { _ in
                descendantCalls += 1
                return ""
            },
            parentOf: { node in
                current = deadline
                return node + 1
            },
            ownLabelOf: { node in
                ownLabelCalls.append(node)
                return "Should not run"
            }
        )
        #expect(expiredDuringParent == "Safari")
        #expect(descendantCalls == 1)
        #expect(ownLabelCalls.isEmpty)

        // Non-expired walk calls descendantText only on the hit element and uses ancestor own labels.
        current = start
        descendantCalls = 0
        ownLabelCalls = []
        let ancestorResolved = GlidePicker.resolveHoverLabel(
            element: 0,
            fallback: "Safari",
            deadline: deadline,
            now: { current },
            directLabelOf: { _ in nil },
            descendantTextOf: { _ in
                descendantCalls += 1
                return "   "
            },
            parentOf: { node in node < 3 ? node + 1 : nil },
            ownLabelOf: { node in
                ownLabelCalls.append(node)
                return node == 2 ? "Toolbar" : nil
            }
        )
        #expect(ancestorResolved == "Toolbar")
        #expect(descendantCalls == 1)
        #expect(ownLabelCalls == [1, 2])
    }

    @Test(.timeLimit(.minutes(1)))
    func pickerHoverCoalescerSkipsSupersededPointsAndDropsCancelledResults() {
        final class Recorder: @unchecked Sendable {
            private let lock = NSLock()
            var resolved: [CGPoint] = []
            var delivered: [CGPoint] = []
            func recordResolved(_ point: CGPoint) { lock.withLock { resolved.append(point) } }
            func recordDelivered(_ point: CGPoint) { lock.withLock { delivered.append(point) } }
            func snapshot() -> (resolved: [CGPoint], delivered: [CGPoint]) {
                lock.withLock { (resolved, delivered) }
            }
        }

        let recorder = Recorder()
        let firstEntered = DispatchSemaphore(value: 0)
        let releaseFirst = DispatchSemaphore(value: 0)
        let finalDelivered = DispatchSemaphore(value: 0)
        let cancelEntered = DispatchSemaphore(value: 0)
        let releaseCancel = DispatchSemaphore(value: 0)
        let cancelFinished = DispatchSemaphore(value: 0)

        let p1 = CGPoint(x: 1, y: 1)
        let p2 = CGPoint(x: 2, y: 2)
        let p3 = CGPoint(x: 3, y: 3)
        let p4 = CGPoint(x: 4, y: 4)
        let p5 = CGPoint(x: 5, y: 5)

        let queue = DispatchQueue(label: "glide.picker.coalescer.test")
        let coalescer = GlidePickerHoverCoalescer<CGPoint>(
            queue: queue,
            resolve: { point in
                recorder.recordResolved(point)
                if point == p1 {
                    firstEntered.signal()
                    _ = releaseFirst.wait(timeout: .now() + 2)
                } else if point == p5 {
                    cancelEntered.signal()
                    _ = releaseCancel.wait(timeout: .now() + 2)
                    cancelFinished.signal()
                }
                return point
            },
            deliver: { point, _ in
                if let point {
                    recorder.recordDelivered(point)
                    if point == p4 { finalDelivered.signal() }
                }
            }
        )

        coalescer.submit(p1)
        #expect(firstEntered.wait(timeout: .now() + 2) == .success)
        coalescer.submit(p2)
        coalescer.submit(p3)
        coalescer.submit(p4)
        releaseFirst.signal()
        #expect(finalDelivered.wait(timeout: .now() + 2) == .success)

        let afterCoalesce = recorder.snapshot()
        #expect(afterCoalesce.resolved == [p1, p4])
        #expect(afterCoalesce.delivered == [p4])

        coalescer.submit(p5)
        #expect(cancelEntered.wait(timeout: .now() + 2) == .success)
        coalescer.cancel()
        releaseCancel.signal()
        #expect(cancelFinished.wait(timeout: .now() + 2) == .success)
        // Drain one barrier behind the finished resolve call to confirm no stale delivery ran.
        let flushed = DispatchSemaphore(value: 0)
        queue.async { flushed.signal() }
        #expect(flushed.wait(timeout: .now() + 1) == .success)

        let afterCancel = recorder.snapshot()
        #expect(afterCancel.resolved == [p1, p4, p5])
        #expect(afterCancel.delivered == [p4])
    }

    @Test @MainActor
    func pickerBeginWithZeroValidDisplaysCompletesNilWithoutMonitorsOrCursorPush() {
        let picker = GlidePicker()
        var completions: [GlideSelection?] = []
        var pushCount = 0
        var popCount = 0

        picker.begin(
            screens: Array(NSScreen.screens.prefix(1)),
            displayID: { _ in nil },
            pushCursor: { pushCount += 1 },
            popCursor: { popCount += 1 },
            onComplete: { completions.append($0) }
        )

        #expect(completions.count == 1)
        #expect(completions[0] == nil)
        #expect(!picker.isActive)
        #expect(!picker.hasKeyMonitors)
        #expect(pushCount == 0)
        #expect(popCount == 0)

        picker.cancel(notify: false)
        #expect(popCount == 0)
    }
}
