import Foundation
import Testing

@testable import ZislaKit

@MainActor
struct MediaRemoteAdapterWatchdogTests {
    @Test
    func adapterEnvironmentIncludesParentLifecycleKey() {
        let environment = MediaRemoteAdapterClient.parentLifecycleEnvironment()

        #expect(environment[MediaRemoteAdapterClient.parentLifecycleEnvironmentKey] == "1")
        #expect(environment.count >= ProcessInfo.processInfo.environment.count)
    }

    @Test
    func stopTerminatesInFlightAndCancelsQueuedSequenceCommands() async throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("zisla-adapter-cancel-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let startedURL = tempDir.appendingPathComponent("started")
        let secondStepURL = tempDir.appendingPathComponent("second-step")
        let queuedSeqURL = tempDir.appendingPathComponent("queued-sequence")
        let launchCount = LockedCounter()

        let client = MediaRemoteAdapterClient(makeCommandProcess: { arguments in
            launchCount.increment()
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/bin/sh")
            switch arguments.first {
            case "block":
                process.arguments = ["-c", "touch \"$1\"; exec /bin/sleep 10", "--", startedURL.path]
            case "second":
                process.arguments = ["-c", "touch \"$1\"", "--", secondStepURL.path]
            case "queued":
                process.arguments = ["-c", "touch \"$1\"", "--", queuedSeqURL.path]
            default:
                process.arguments = ["-c", "exit 0"]
            }
            return process
        })

        var firstResult: Bool?
        var secondResult: Bool?
        #expect(client.runSequence([["block"], ["second"]]) { succeeded in
            firstResult = succeeded
        })
        #expect(client.runSequence([["queued"]]) { succeeded in
            secondResult = succeeded
        })

        for _ in 0..<200 where !FileManager.default.fileExists(atPath: startedURL.path) {
            try? await Task.sleep(for: .milliseconds(10))
        }
        #expect(FileManager.default.fileExists(atPath: startedURL.path))

        let stopStart = ContinuousClock.now
        client.stop()

        for _ in 0..<300 where firstResult == nil || secondResult == nil {
            try? await Task.sleep(for: .milliseconds(10))
        }
        let elapsed = stopStart.duration(to: .now)

        #expect(firstResult == false)
        #expect(secondResult == false)
        #expect(elapsed < .seconds(3))
        #expect(!FileManager.default.fileExists(atPath: secondStepURL.path))
        #expect(!FileManager.default.fileExists(atPath: queuedSeqURL.path))
        #expect(launchCount.value == 1)
    }

    @Test
    func streamConsumerPreservesSplitChunksRapidPlaybackOrderAndEOFCleanup() async {
        let (stream, continuation) = AsyncStream.makeStream(of: Data.self)
        var received: [(title: String?, playing: Bool?)] = []
        let consumer = MediaRemoteAdapterClient.startStreamConsumer(stream: stream) { event in
            received.append((event.payload.title, event.payload.playing))
        }

        var expected: [(title: String?, playing: Bool?)] = []
        for index in 0..<80 {
            let playing = index.isMultiple(of: 2)
            let title = "第\(index)话 喵"
            let line = """
            {"type":"data","diff":false,"payload":{"title":"\(title)","playing":\(playing)}}
            """ + "\n"
            expected.append((title, playing))
            let bytes = Array(line.utf8)
            if index.isMultiple(of: 3) {
                // Split mid-UTF-8 multibyte sequence as well as mid-JSON field.
                let firstSplit = min(bytes.count, 57)
                let secondSplit = min(bytes.count, firstSplit + 7)
                continuation.yield(Data(bytes[..<firstSplit]))
                continuation.yield(Data(bytes[firstSplit..<secondSplit]))
                continuation.yield(Data(bytes[secondSplit...]))
            } else {
                continuation.yield(Data(bytes))
            }
        }
        // Trailing unterminated frame must be dropped cleanly on EOF.
        continuation.yield(Data(#"{"type":"data","diff":false,"payload":{"title":"truncated","playing":true}}"#.utf8))
        continuation.finish()

        await consumer.value

        #expect(received.count == expected.count)
        for (actual, wanted) in zip(received, expected) {
            #expect(actual.title == wanted.title)
            #expect(actual.playing == wanted.playing)
        }
    }
}

private final class LockedCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var count = 0

    var value: Int {
        lock.lock()
        defer { lock.unlock() }
        return count
    }

    func increment() {
        lock.lock()
        count += 1
        lock.unlock()
    }
}
