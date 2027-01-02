import AVFAudio

// AVAudioConverter invokes its input block synchronously on the calling thread,
// while older macOS SDKs annotate AVAudioConverterInputBlock as @Sendable.
final class SinglePCMBufferConverterInput: @unchecked Sendable {
    private let buffer: AVAudioPCMBuffer
    private var providedInput = false
    private(set) var didReachEnd = false

    init(buffer: AVAudioPCMBuffer) {
        self.buffer = buffer
    }

    func nextBuffer(_ inputStatus: UnsafeMutablePointer<AVAudioConverterInputStatus>) -> AVAudioBuffer? {
        if providedInput {
            didReachEnd = true
            inputStatus.pointee = .endOfStream
            return nil
        }
        providedInput = true
        inputStatus.pointee = .haveData
        return buffer
    }
}
