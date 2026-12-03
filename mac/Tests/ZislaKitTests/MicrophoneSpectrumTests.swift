import AVFoundation
import Testing

@testable import ZislaKit

struct MicrophoneSpectrumTests {
    @Test
    func deniedPermissionNeverStartsTheInput() async {
        let queue = DispatchQueue(label: "fixture.microphone.denied")
        let input = SpectrumInputFixture()
        let events = SpectrumCaptureEvents()
        let capture = MicrophoneAudioSpectrumCapture(input: input, authorized: { false }, queue: queue)
        capture.start(onFrame: { events.frame($0) }, onFailure: { events.fail() })
        await drained(queue)
        #expect(input.starts == 0 && !input.active)
        #expect(events.failures == 1)
        #expect(events.frames == 0)
        capture.stop()
        await drained(queue)
    }

    @Test
    func failedStartupReleasesPartialInputAndAReplacementCanStart() async {
        let queue = DispatchQueue(label: "fixture.microphone.failure")
        let input = SpectrumInputFixture()
        input.fails = true
        let events = SpectrumCaptureEvents()
        let capture = MicrophoneAudioSpectrumCapture(input: input, authorized: { true }, queue: queue)
        capture.start(onFrame: { events.frame($0) }, onFailure: { events.fail() })
        await drained(queue)
        #expect(!input.active)
        #expect(events.failures == 1)
        input.fails = false
        capture.start(onFrame: { events.frame($0) }, onFailure: { events.fail() })
        await drained(queue)
        #expect(input.active)
        #expect(input.starts == 2)
        capture.stop()
        await drained(queue)
        #expect(!input.active)
    }

    @Test
    func changingInputsReleasesTheOldEngineAndStaleChangesCannotStopItsReplacement() async throws {
        let queue = DispatchQueue(label: "fixture.microphone.reconfiguration")
        let input = SpectrumInputFixture()
        let events = SpectrumCaptureEvents()
        let capture = MicrophoneAudioSpectrumCapture(input: input, authorized: { true }, queue: queue)
        capture.start(onFrame: { events.frame($0) }, onFailure: { events.fail() })
        await drained(queue)
        let staleChange = try #require(input.change)
        staleChange()
        await drained(queue)
        #expect(!input.active && events.failures == 1)
        capture.start(onFrame: { events.frame($0) }, onFailure: { events.fail() })
        await drained(queue)
        staleChange()
        await drained(queue)
        #expect(input.active)
        #expect(events.failures == 1)
        capture.stop()
        await drained(queue)
        input.change?()
        await drained(queue)
        #expect(!input.active && events.failures == 1)
    }

    @Test(arguments: [false, true])
    func realPCMProducesFrequencyLevelsWithoutSavingAudio(interleaved: Bool) throws {
        let format = try #require(AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 48_000,
                                                channels: 2, interleaved: interleaved))
        let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 4_096))
        buffer.frameLength = 4_096
        let channels = try #require(buffer.floatChannelData)
        for frame in 0..<Int(buffer.frameLength) {
            let sample = Float(sin(2 * Double.pi * 700 * Double(frame) / format.sampleRate) * 0.5)
            if interleaved {
                channels[0][frame * 2] = sample
                channels[0][frame * 2 + 1] = sample
            } else {
                channels[0][frame] = sample
                channels[1][frame] = sample
            }
        }
        let processor = MicrophoneSpectrumProcessor()
        let result = try #require(processor.process(buffer, at: 1))
        #expect(result.rootMeanSquare > 0.3 && result.rootMeanSquare < 0.4)
        let levels = try #require(result.levels)
        #expect(levels.count == 7)
        #expect(levels.contains { $0 > 0.7 })
        #expect(processor.process(buffer, at: 1.01) == nil)
        #expect(processor.process(buffer, at: 1.06) != nil)
    }

    @Test
    func emptyAndNonFinitePCMKeepTheMeterSilent() throws {
        let format = try #require(AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 48_000,
                                                channels: 1, interleaved: false))
        let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 4_096))
        let processor = MicrophoneSpectrumProcessor()
        #expect(processor.process(buffer, at: 0) == nil)
        buffer.frameLength = 4_096
        let samples = try #require(buffer.floatChannelData?[0])
        for index in 0..<4_096 { samples[index] = index.isMultiple(of: 2) ? .nan : .infinity }
        let frame = try #require(processor.process(buffer, at: 1))
        #expect(frame.rootMeanSquare == 0)
        #expect(frame.levels?.allSatisfy { $0 == 0 } == true)
        for index in 0..<4_096 { samples[index] = 0 }
        #expect(processor.process(buffer, at: 2)?.rootMeanSquare == 0)
    }

    private func drained(_ queue: DispatchQueue) async {
        await withCheckedContinuation { continuation in queue.async { continuation.resume() } }
    }
}

private final class SpectrumInputFixture: MicrophoneSpectrumInput, @unchecked Sendable {
    var active = false
    var fails = false
    var starts = 0
    var change: (@Sendable () -> Void)?
    func start(onBuffer: @escaping @Sendable (AVAudioPCMBuffer) -> Void,
               onConfigurationChange: @escaping @Sendable () -> Void) throws {
        active = true
        starts += 1
        change = onConfigurationChange
        if fails { throw Failure.unavailable }
    }
    func stop() { active = false }
    private enum Failure: Error { case unavailable }
}

private final class SpectrumCaptureEvents: @unchecked Sendable {
    private let lock = NSLock()
    private var failureCount = 0
    private var frameCount = 0
    var failures: Int { lock.withLock { failureCount } }
    var frames: Int { lock.withLock { frameCount } }
    func fail() { lock.withLock { failureCount += 1 } }
    func frame(_ frame: AudioSpectrumFrame) { lock.withLock { frameCount += 1 } }
}
