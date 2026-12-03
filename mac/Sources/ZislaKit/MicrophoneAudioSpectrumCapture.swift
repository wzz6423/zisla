import Accelerate
import AVFoundation

protocol MicrophoneSpectrumInput: AnyObject, Sendable {
    func start(onBuffer: @escaping @Sendable (AVAudioPCMBuffer) -> Void,
               onConfigurationChange: @escaping @Sendable () -> Void) throws
    func stop()
}

final class MicrophoneAudioSpectrumCapture: AudioSpectrumCapturing, @unchecked Sendable {
    private let queue: DispatchQueue
    private let input: any MicrophoneSpectrumInput
    private let authorized: @Sendable () -> Bool
    private var generation: UInt64 = 0

    init(input: any MicrophoneSpectrumInput = MicrophoneSpectrumEngine(),
         authorized: @escaping @Sendable () -> Bool = { AVCaptureDevice.authorizationStatus(for: .audio) == .authorized },
         queue: DispatchQueue = DispatchQueue(label: "dev.wzz.zisla.microphone-spectrum")) {
        self.input = input
        self.authorized = authorized
        self.queue = queue
    }

    func setAnalysisMode(_ mode: AudioSpectrumAnalysisMode) {}

    func start(onFrame: @escaping @Sendable (AudioSpectrumFrame) -> Void,
               onFailure: @escaping @Sendable () -> Void) {
        queue.async { [self] in
            generation &+= 1
            let attempt = generation
            input.stop()
            guard authorized() else {
                onFailure()
                return
            }
            let processor = MicrophoneSpectrumProcessor()
            do {
                try input.start(onBuffer: { buffer in
                    if let frame = processor.process(buffer, at: ProcessInfo.processInfo.systemUptime) { onFrame(frame) }
                }, onConfigurationChange: { [weak self] in
                    self?.queue.async { [weak self] in
                        guard let self, self.generation == attempt else { return }
                        self.input.stop()
                        onFailure()
                    }
                })
            } catch {
                input.stop()
                onFailure()
            }
        }
    }

    func stop() {
        queue.async { [self] in
            generation &+= 1
            input.stop()
        }
    }
}

final class MicrophoneSpectrumEngine: MicrophoneSpectrumInput, @unchecked Sendable {
    private var engine: AVAudioEngine?
    private var configurationObserver: NSObjectProtocol?

    func start(onBuffer: @escaping @Sendable (AVAudioPCMBuffer) -> Void,
               onConfigurationChange: @escaping @Sendable () -> Void) throws {
        let engine = AVAudioEngine()
        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else { throw InputError.unavailable }
        input.installTap(onBus: 0, bufferSize: 4_096, format: nil) { buffer, _ in onBuffer(buffer) }
        self.engine = engine
        configurationObserver = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange, object: engine, queue: nil
        ) { _ in onConfigurationChange() }
        engine.prepare()
        try engine.start()
    }

    func stop() {
        if let configurationObserver { NotificationCenter.default.removeObserver(configurationObserver) }
        configurationObserver = nil
        engine?.stop()
        engine?.inputNode.removeTap(onBus: 0)
        engine = nil
    }

    private enum InputError: Error { case unavailable }
}

final class MicrophoneSpectrumProcessor: @unchecked Sendable {
    private let analyzer = AudioFrequencyAnalyzer()
    private var lastAnalysisTime: TimeInterval = -.infinity

    func process(_ buffer: AVAudioPCMBuffer, at time: TimeInterval) -> AudioSpectrumFrame? {
        guard time - lastAnalysisTime >= AudioSpectrumAnalysisMode.visualization.minimumInterval,
              buffer.frameLength > 0, buffer.format.sampleRate > 0,
              let channels = buffer.floatChannelData else { return nil }
        lastAnalysisTime = time
        var mono = Array(repeating: Float.zero, count: min(Int(buffer.frameLength), analyzer.fftSize))
        let channelCount = Int(buffer.format.channelCount)
        for frame in mono.indices {
            for channel in 0..<channelCount {
                let value = buffer.format.isInterleaved ? channels[0][frame * channelCount + channel] : channels[channel][frame]
                mono[frame] += value.isFinite ? value / Float(channelCount) : 0
            }
        }
        var rms: Float = 0
        vDSP_rmsqv(mono, 1, &rms, vDSP_Length(mono.count))
        return AudioSpectrumFrame(levels: analyzer.process(samples: mono, sampleRate: buffer.format.sampleRate), rootMeanSquare: rms)
    }
}
