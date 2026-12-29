import AVFoundation
import Foundation
import Speech
import Testing

@testable import Zisla

struct VoiceInputControllerAudioTapTests {
    @Test
    func audioTapFormatRefreshDetectsInputDeviceChanges() throws {
        let preparedFormat = try #require(AVAudioFormat(
            standardFormatWithSampleRate: 24_000,
            channels: 1
        ))
        let liveFormat = try #require(AVAudioFormat(
            standardFormatWithSampleRate: 48_000,
            channels: 1
        ))
        let unchangedFormat = try #require(AVAudioFormat(
            standardFormatWithSampleRate: 24_000,
            channels: 1
        ))

        #expect(VoiceInputController.audioTapFormatNeedsRefresh(
            preparedFormat: preparedFormat,
            liveFormat: liveFormat
        ))
        #expect(!VoiceInputController.audioTapFormatNeedsRefresh(
            preparedFormat: preparedFormat,
            liveFormat: unchangedFormat
        ))
    }

    @MainActor
    @Test
    func liveDictationForwardsAudioWithoutARecordingFile() throws {
        let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 16_000, channels: 1))
        let (url, file) = try VoiceInputController(transcriptOnly: true).makeRecordingFile(recordingID: UUID(), format: format)
        #expect(url == nil && file == nil)
        let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 128))
        buffer.frameLength = 128
        let probe = AudioBufferProbe()
        let handler = VoiceInputController.makeAudioTapHandler(
            recordingFile: file, recordingID: UUID(), onBuffer: { probe.record($0) },
            onWriteFailure: { _, _ in Issue.record("Live dictation must not write audio") }
        )
        handler(buffer, AVAudioTime(hostTime: 0))
        #expect(probe.frameLength == 128)
    }

    @MainActor
    @Test
    func productionAudioTapHandlerForwardsBufferAndWritesRecording() async throws {
        let format = try #require(AVAudioFormat(
            standardFormatWithSampleRate: 16_000,
            channels: 1
        ))
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("zisla-voice-tap-forward-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let recordingFile = try AVAudioFile(
            forWriting: directory.appendingPathComponent("recording.caf"),
            settings: format.settings
        )
        let probe = AudioBufferProbe()
        let handler = VoiceInputController.makeAudioTapHandler(
            recordingFile: recordingFile,
            recordingID: UUID(),
            onBuffer: { probe.record($0) }
        ) { _, _ in
            Issue.record("Unexpected audio write failure")
        }

        await Task.detached {
            let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 1_024)!
            buffer.frameLength = 1_024
            handler(buffer, AVAudioTime(hostTime: 0))
        }.value

        #expect(recordingFile.length == 1_024)
        #expect(probe.frameLength == 1_024)
    }

    @MainActor
    @Test
    func productionAudioTapHandlerReportsNonZeroLevelForSpeechBuffer() async throws {
        let format = try #require(AVAudioFormat(
            standardFormatWithSampleRate: 16_000,
            channels: 1
        ))
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("zisla-voice-tap-level-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let recordingFile = try AVAudioFile(
            forWriting: directory.appendingPathComponent("recording.caf"),
            settings: format.settings
        )
        let bufferProbe = AudioBufferProbe()
        let levelProbe = AudioLevelProbe()
        let handler = VoiceInputController.makeAudioTapHandler(
            recordingFile: recordingFile,
            recordingID: UUID(),
            onBuffer: { bufferProbe.record($0) },
            onLevel: { levelProbe.record($0) }
        ) { _, _ in
            Issue.record("Unexpected audio write failure")
        }

        await Task.detached {
            let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 512)!
            buffer.frameLength = 512
            if let samples = buffer.floatChannelData?[0] {
                for index in 0..<512 { samples[index] = 0.25 }
            }
            handler(buffer, AVAudioTime(hostTime: 0))
        }.value

        #expect(recordingFile.length == 512)
        #expect(bufferProbe.frameLength == 512)
        #expect(levelProbe.level > 0.5)
    }

}

private final class AudioLevelProbe: @unchecked Sendable {
    private let lock = NSLock()
    private var recordedLevel: Float = 0

    var level: Float {
        lock.lock()
        defer { lock.unlock() }
        return recordedLevel
    }

    func record(_ value: Float) {
        lock.lock()
        recordedLevel = value
        lock.unlock()
    }
}

private final class AudioBufferProbe: @unchecked Sendable {
    private let lock = NSLock()
    private var recordedFrameLength = 0

    var frameLength: Int {
        lock.lock()
        defer { lock.unlock() }
        return recordedFrameLength
    }

    func record(_ buffer: AVAudioPCMBuffer) {
        lock.lock()
        recordedFrameLength = Int(buffer.frameLength)
        lock.unlock()
    }
}
