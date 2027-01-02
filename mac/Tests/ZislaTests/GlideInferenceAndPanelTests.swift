import AppKit
import CoreGraphics
import Foundation
import os
import Testing
import ZislaCore
@testable import ZislaKit
@testable import Zisla

struct GlideInferenceAndPanelTests {
    @Test(.timeLimit(.minutes(1)))
    func prepareDuringInFlightStepDoesNotReuseBusyWorker() async throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("zisla-glide-prepare-step-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let stubURL = dir.appendingPathComponent("stub.sh")
        let logURL = dir.appendingPathComponent("worker.log")
        let readyURL = dir.appendingPathComponent("slow-ready")
        let releaseURL = dir.appendingPathComponent("slow-release")
        let script = #"""
        #!/bin/sh
        root="$2"
        log="$root/worker.log"
        while IFS= read -r line; do
          case "$line" in
            *'"task":"slow-step"'*)
              printf 'start:slow:%s\n' "$$" >> "$log"
              printf 'ready\n' > "$root/slow-ready"
              while [ ! -f "$root/slow-release" ]; do sleep 0.01; done
              printf '%s\n' "{\"step\":\"[\\\"done\\\",\\\"slow:pid=$$\\\",false]\",\"history\":\"\",\"complete\":false}"
              ;;
            *'"task":"fast-step"'*)
              printf 'start:fast:%s\n' "$$" >> "$log"
              printf '%s\n' "{\"step\":\"[\\\"done\\\",\\\"fast:pid=$$\\\",false]\",\"history\":\"\",\"complete\":false}"
              ;;
          esac
        done
        """#
        try Data(script.utf8).write(to: stubURL)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: stubURL.path)

        let inference = GlideInference()
        let slowRequest = GlideInferenceRequest(
            task: "slow-step",
            app: "Music",
            bundleID: "test.music",
            elements: [],
            image: URL(fileURLWithPath: "/window.jpg"),
            done: [],
            mode: .step
        )
        let fastRequest = GlideInferenceRequest(
            task: "fast-step",
            app: "Music",
            bundleID: "test.music",
            elements: [],
            image: URL(fileURLWithPath: "/window.jpg"),
            done: [],
            mode: .step
        )

        let slowTask = Task {
            try await inference.exchange(slowRequest, executable: stubURL, root: dir, timeout: .seconds(5))
        }
        let slowReady = await waitForFile(readyURL, timeout: .seconds(2))
        #expect(slowReady)

        await inference.prepare(executable: stubURL, root: dir)

        let fastTask = Task {
            try await inference.exchange(fastRequest, executable: stubURL, root: dir, timeout: .seconds(5))
        }
        // Release the blocked slow worker after a brief delay so a buggy reuse cannot stall for the full timeout.
        let releaser = Task {
            try? await Task.sleep(for: .milliseconds(150))
            if !Task.isCancelled {
                try? Data("go\n".utf8).write(to: releaseURL)
            }
        }

        let fastReply = try await fastTask.value
        releaser.cancel()
        try? Data("go\n".utf8).write(to: releaseURL)

        let logLines = (try? String(contentsOf: logURL, encoding: .utf8))?
            .split(separator: "\n")
            .map(String.init) ?? []
        let slowPID = try #require(
            logLines.first(where: { $0.hasPrefix("start:slow:") })
                .map { String($0.dropFirst("start:slow:".count)) }
        )

        #expect(fastReply.step?.contains("fast:pid=") == true)
        #expect(fastReply.step?.contains("fast:pid=\(slowPID)") == false)
        let fastLogLines = logLines.filter { $0.hasPrefix("start:fast:") }
        #expect(!fastLogLines.isEmpty)
        #expect(!fastLogLines.contains("start:fast:\(slowPID)"))

        do {
            let slowReply = try await slowTask.value
            #expect(slowReply.step?.contains("slow:pid=\(slowPID)") == true)
        } catch {
            // A superseded worker terminates cleanly instead of sharing its pipe concurrently.
        }

        await inference.stop()
        try? FileManager.default.removeItem(at: dir)
    }

    @Test(.timeLimit(.minutes(1)))
    func prepareWithShortIdleDurationDoesNotKillInFlightPredictOrDeadlockStep() async throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("zisla-glide-idle-predict-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let stubURL = dir.appendingPathComponent("stub.sh")
        let readyURL = dir.appendingPathComponent("predict-ready")
        let script = #"""
        #!/bin/sh
        root="$2"
        while IFS= read -r line; do
          case "$line" in
            *'"mode":"predict"'*)
              printf 'ready\n' > "$root/predict-ready"
              sleep 0.25
              printf '{"step":null,"history":"","complete":false,"prediction":"pid=%s"}\n' "$$"
              ;;
            *)
              printf '%s\n' "{\"step\":\"[\\\"done\\\",\\\"pid=$$\\\",false]\",\"history\":\"\",\"complete\":false}"
              ;;
          esac
        done
        """#
        try Data(script.utf8).write(to: stubURL)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: stubURL.path)

        let inference = GlideInference(idleDuration: .milliseconds(80))
        let predictRequest = GlideInferenceRequest(
            task: "",
            app: "Music",
            bundleID: "test.music",
            elements: [],
            image: nil,
            done: [],
            mode: .predict
        )
        let stepRequest = GlideInferenceRequest(
            task: "play",
            app: "Music",
            bundleID: "test.music",
            elements: [],
            image: URL(fileURLWithPath: "/window.jpg"),
            done: [],
            mode: .step
        )

        let predictTask = Task {
            try await inference.exchange(predictRequest, executable: stubURL, root: dir, timeout: .seconds(2))
        }
        let predictReady = await waitForFile(readyURL, timeout: .seconds(2))
        #expect(predictReady)

        await inference.prepare(executable: stubURL, root: dir)
        try await Task.sleep(for: .milliseconds(160))

        let stepTask = Task {
            try await inference.exchange(stepRequest, executable: stubURL, root: dir, timeout: .seconds(2))
        }
        let watchdog = Task {
            try? await Task.sleep(for: .seconds(1))
            if !Task.isCancelled {
                Issue.record("step exchange deadlocked waiting for an in-flight predict killed by unloadIfIdle")
                stepTask.cancel()
            }
        }

        let stepResult = await stepTask.result
        watchdog.cancel()
        let predictResult = await predictTask.result

        let predictReply = try predictResult.get()
        let stepReply = try stepResult.get()
        let predictPID = try #require(predictReply.prediction)
        #expect(predictPID.hasPrefix("pid="))
        #expect(stepReply.step?.contains(predictPID) == true)

        await inference.stop()
        try? FileManager.default.removeItem(at: dir)
    }

    @Test(.timeLimit(.minutes(1))) @MainActor
    func staleBackdropSampleDeferDoesNotClearNewGenerationLock() async throws {
        let suite = "glide-backdrop-generation-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent(suite)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let store = AIAgentStore(
            storageURL: tempDir.appendingPathComponent("models.json"),
            secretStore: EmptySecretStore()
        )
        let language = AppLanguageStore(defaults: defaults)
        let settings = FeatureSettingsStore(defaults: defaults)
        settings.settings.islandVisualStyle = .transparent
        settings.settings.appearanceMode = .light
        let plugin = GlidePlugin(store: store, language: language, defaults: defaults)
        defer { plugin.shutdown() }

        let screen = CGRect(x: -100_400, y: -100_400, width: 1000, height: 1000)
        let anchor = CGRect(x: -100_000, y: -99_948, width: 240, height: 32)
        let frame1 = CGRect(x: -100_000, y: -100_000, width: 240, height: 42)
        let frame2 = CGRect(x: -100_020, y: -100_000, width: 240, height: 42)
        let rect2 = try #require(GlideBackdropLuminance.displayLocalSourceRect(panelFrame: frame2, screenFrame: screen))

        let gate = BackdropSampleGate(trackedRect: rect2)
        defer { gate.resumeAll(returning: nil) }

        let controller = GlideSidePanelController(
            reduceMotion: { true },
            reduceTransparency: { false },
            sampleBackdropLuminance: { sourceRect, _ in
                await gate.enterAndWait(sourceRect: sourceRect)
            }
        )
        defer { controller.hideImmediately() }

        controller.show(
            plugin: plugin,
            settingsStore: settings,
            languageStore: language,
            frame: frame1,
            anchorFrame: anchor,
            screenFrame: screen,
            displayID: 1,
            allowsKeyWindow: false,
            focusInput: false
        )
        let gen1Entered = await gate.waitForCall(1)
        #expect(gen1Entered)

        controller.show(
            plugin: plugin,
            settingsStore: settings,
            languageStore: language,
            frame: frame2,
            anchorFrame: anchor,
            screenFrame: screen,
            displayID: 1,
            allowsKeyWindow: false,
            focusInput: false
        )
        let gen2Entered = await gate.waitForCall(2)
        #expect(gen2Entered)

        // Release stale Generation 1 so its defer runs while Generation 2 is still blocked.
        gate.resume(callID: 1, returning: 0.1)
        try await Task.sleep(for: .milliseconds(30))

        NSWorkspace.shared.notificationCenter.post(
            name: NSWorkspace.didActivateApplicationNotification,
            object: nil
        )
        try await Task.sleep(for: .milliseconds(50))

        let whileBlocked = gate.snapshot()
        #expect(whileBlocked.trackedCalls == 1)
        #expect(whileBlocked.trackedMaxConcurrent == 1)

        // Release Generation 2 and confirm the queued follow-up runs sequentially.
        gate.resume(callID: 2, returning: 0.9)
        let followUpEntered = await gate.waitForCall(3)
        #expect(followUpEntered)
        let afterFollowUp = gate.snapshot()
        #expect(afterFollowUp.trackedCalls == 2)
        #expect(afterFollowUp.trackedMaxConcurrent == 1)

        gate.resume(callID: 3, returning: 0.9)
        for _ in 0..<50 where controller.currentBackdropIsLight != true {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(controller.currentBackdropIsLight == true)
    }

    @Test
    func backdropLuminanceStatsMatchesSolidImages() throws {
        let black = try makeSolidImage(red: 0, green: 0, blue: 0)
        let blackStats = try #require(GlideBackdropLuminance.luminanceStats(of: black))
        #expect(blackStats.p10 <= 0.001)
        #expect(blackStats.median <= 0.001)
        #expect(blackStats.p90 <= 0.001)
        #expect(blackStats.minAlpha == 255)

        let white = try makeSolidImage(red: 255, green: 255, blue: 255)
        let whiteStats = try #require(GlideBackdropLuminance.luminanceStats(of: white))
        #expect(whiteStats.p10 >= 0.999)
        #expect(whiteStats.median >= 0.999)
        #expect(whiteStats.p90 >= 0.999)
        #expect(whiteStats.minAlpha == 255)

        let gray = try makeSolidImage(red: 128, green: 128, blue: 128)
        let grayStats = try #require(GlideBackdropLuminance.luminanceStats(of: gray))
        let expectedGray = 128.0 / 255.0
        #expect(abs(grayStats.p10 - expectedGray) < 0.01)
        #expect(abs(grayStats.median - expectedGray) < 0.01)
        #expect(abs(grayStats.p90 - expectedGray) < 0.01)
        #expect(grayStats.minAlpha == 255)

        let transparent = try makeSolidImage(red: 0, green: 0, blue: 0, alpha: 0)
        #expect(GlideBackdropLuminance.luminanceStats(of: transparent) == nil)
    }
}

private func waitForFile(_ url: URL, timeout: Duration) async -> Bool {
    let deadline = ContinuousClock.now + timeout
    while ContinuousClock.now < deadline {
        if FileManager.default.fileExists(atPath: url.path) {
            return true
        }
        try? await Task.sleep(for: .milliseconds(5))
    }
    return FileManager.default.fileExists(atPath: url.path)
}

private func makeSolidImage(red: UInt8, green: UInt8, blue: UInt8, alpha: UInt8 = 255) throws -> CGImage {
    let width = 48
    let height = 16
    let colorSpace = try #require(CGColorSpace(name: CGColorSpace.sRGB))
    let context = try #require(CGContext(
        data: nil,
        width: width,
        height: height,
        bitsPerComponent: 8,
        bytesPerRow: width * 4,
        space: colorSpace,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ))
    let baseAddress = try #require(context.data)
    let buffer = baseAddress.assumingMemoryBound(to: UInt8.self)
    let bytesPerRow = context.bytesPerRow
    for row in 0..<height {
        let rowOffset = row * bytesPerRow
        for col in 0..<width {
            let index = rowOffset + col * 4
            buffer[index] = red
            buffer[index + 1] = green
            buffer[index + 2] = blue
            buffer[index + 3] = alpha
        }
    }
    return try #require(context.makeImage())
}

private struct EmptySecretStore: AIAgentSecretStoring {
    func secret(for reference: String) throws -> String? { nil }
    func setSecret(_ secret: String, for reference: String) throws {}
    func removeSecret(for reference: String) throws {}
}

private final class BackdropSampleGate: Sendable {
    struct Snapshot: Sendable {
        let trackedCalls: Int
        let trackedMaxConcurrent: Int
    }

    private struct State {
        var totalCalls = 0
        var trackedCalls = 0
        var trackedActive = 0
        var trackedMaxConcurrent = 0
        var continuations: [Int: CheckedContinuation<Double?, Never>] = [:]
        var callWaiters: [Int: CheckedContinuation<Void, Never>] = [:]
    }

    private let trackedRect: CGRect
    private let state = OSAllocatedUnfairLock(initialState: State())

    init(trackedRect: CGRect) {
        self.trackedRect = trackedRect
    }

    func enterAndWait(sourceRect: CGRect) async -> Double? {
        let isTracked = sourceRect == trackedRect
        let value: Double? = await withCheckedContinuation { continuation in
            let waiterToResume: CheckedContinuation<Void, Never>? = state.withLock { current in
                current.totalCalls += 1
                let callID = current.totalCalls
                if isTracked {
                    current.trackedCalls += 1
                    current.trackedActive += 1
                    current.trackedMaxConcurrent = max(current.trackedMaxConcurrent, current.trackedActive)
                }
                current.continuations[callID] = continuation
                return current.callWaiters.removeValue(forKey: callID)
            }
            waiterToResume?.resume()
        }
        if isTracked {
            state.withLock { current in
                current.trackedActive -= 1
            }
        }
        return value
    }

    func waitForCall(_ targetCallID: Int) async -> Bool {
        await withCheckedContinuation { continuation in
            let alreadyEntered = state.withLock { current -> Bool in
                if current.totalCalls >= targetCallID {
                    return true
                }
                current.callWaiters[targetCallID] = continuation
                return false
            }
            if alreadyEntered {
                continuation.resume()
            }
        }
        return true
    }

    func resume(callID: Int, returning value: Double?) {
        let continuation = state.withLock { current in
            current.continuations.removeValue(forKey: callID)
        }
        continuation?.resume(returning: value)
    }

    func resumeAll(returning value: Double?) {
        let pending = state.withLock { current -> ([CheckedContinuation<Double?, Never>], [CheckedContinuation<Void, Never>]) in
            let samples = Array(current.continuations.values)
            let waiters = Array(current.callWaiters.values)
            current.continuations.removeAll()
            current.callWaiters.removeAll()
            return (samples, waiters)
        }
        for continuation in pending.0 {
            continuation.resume(returning: value)
        }
        for waiter in pending.1 {
            waiter.resume()
        }
    }

    func snapshot() -> Snapshot {
        state.withLock { current in
            Snapshot(
                trackedCalls: current.trackedCalls,
                trackedMaxConcurrent: current.trackedMaxConcurrent
            )
        }
    }
}
