@preconcurrency import AVFoundation
import Foundation
import LipflowKit

/// Captures camera frames on a private serial queue and builds 25 fps aligned mouth crops.
public final class LipReadingCaptureSession: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, @unchecked Sendable {
    private static let maximumCaptureDuration: Double = 20
    private static let minimumEffectiveFPS: Double = 15

    private let queue = DispatchQueue(label: "dev.wzz.zisla.lip-reading.capture", qos: .userInitiated)
    private let session = AVCaptureSession()
    private let tracker = FaceTracker()
    private var frames: [GrayFrame] = []
    private var anchors: [Anchors?] = []
    private var times: [Double] = []
    private var firstTimestamp: Double?
    private var stopped = false
    private var expired = false

    public override init() {
        super.init()
    }

    public func start() {
        queue.async { [weak self] in
            self?.startOnQueue()
        }
    }

    public func stopAndExtractCrops() async -> [UInt8]? {
        await withCheckedContinuation { continuation in
            queue.async { [self] in
                stopSessionOnQueue()
                let crops = buildCropsOnQueue()
                clearBuffersOnQueue()
                continuation.resume(returning: crops)
            }
        }
    }

    public func cancel() {
        queue.async { [self] in
            stopSessionOnQueue()
            clearBuffersOnQueue()
        }
    }

    private func startOnQueue() {
        guard !stopped, !session.isRunning else { return }
        guard let camera = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .unspecified)
            ?? AVCaptureDevice.default(for: .video),
            let input = try? AVCaptureDeviceInput(device: camera),
            session.canAddInput(input) else {
            return
        }
        let output = AVCaptureVideoDataOutput()
        output.alwaysDiscardsLateVideoFrames = true
        output.videoSettings = [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarFullRange,
        ]
        output.setSampleBufferDelegate(self, queue: queue)
        guard session.canAddOutput(output) else { return }

        session.beginConfiguration()
        if session.canSetSessionPreset(.vga640x480) {
            session.sessionPreset = .vga640x480
        }
        session.addInput(input)
        session.addOutput(output)
        session.commitConfiguration()
        session.startRunning()
    }

    private func stopSessionOnQueue() {
        stopped = true
        if session.isRunning {
            session.stopRunning()
        }
    }

    private func clearBuffersOnQueue() {
        frames.removeAll()
        anchors.removeAll()
        times.removeAll()
        firstTimestamp = nil
    }

    private func buildCropsOnQueue() -> [UInt8]? {
        guard !expired,
              let start = times.first,
              let end = times.last,
              end > start,
              Double(frames.count) >= (end - start) * Self.minimumEffectiveFPS else {
            return nil
        }
        return MouthCrops.make(times: times, frames: frames, anchors: anchors)
    }

    public func captureOutput(
        _: AVCaptureOutput,
        didOutput sampleBuffer: CMSampleBuffer,
        from _: AVCaptureConnection
    ) {
        guard !stopped, !expired else { return }
        let presentationTime = CMSampleBufferGetPresentationTimeStamp(sampleBuffer).seconds
        guard presentationTime.isFinite else { return }
        let startTime = firstTimestamp ?? presentationTime
        firstTimestamp = startTime
        if presentationTime - startTime > Self.maximumCaptureDuration {
            expired = true
            stopSessionOnQueue()
            clearBuffersOnQueue()
            return
        }
        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        let observation = tracker.detect(pixelBuffer)
        guard let gray = GrayFrame(pixelBuffer: pixelBuffer, box: observation?.faceBox) else { return }
        frames.append(gray)
        anchors.append(observation?.anchors)
        times.append(presentationTime - startTime)
    }
}
