@preconcurrency import AVFoundation
import Foundation
import LipflowKit
import os

internal protocol LipReadingCaptureSessionDriver: AnyObject, Sendable {
    func start(delegate: AVCaptureVideoDataOutputSampleBufferDelegate, sampleQueue: DispatchQueue)
    func stop()
}

private final class AVCaptureSessionDriver: LipReadingCaptureSessionDriver, @unchecked Sendable {
    private let session = AVCaptureSession()

    func start(delegate: AVCaptureVideoDataOutputSampleBufferDelegate, sampleQueue: DispatchQueue) {
        guard !session.isRunning else { return }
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
        guard session.canAddOutput(output) else { return }
        output.setSampleBufferDelegate(delegate, queue: sampleQueue)

        session.beginConfiguration()
        if session.canSetSessionPreset(.vga640x480) {
            session.sessionPreset = .vga640x480
        }
        session.addInput(input)
        session.addOutput(output)
        session.commitConfiguration()
        session.startRunning()
    }

    func stop() {
        if session.isRunning {
            session.stopRunning()
        }
        for output in session.outputs {
            (output as? AVCaptureVideoDataOutput)?.setSampleBufferDelegate(nil, queue: nil)
            session.removeOutput(output)
        }
        for input in session.inputs {
            session.removeInput(input)
        }
    }
}

/// Captures camera frames using separate session-control and sample-delivery serial queues,
/// and builds 25 fps aligned mouth crops.
public final class LipReadingCaptureSession: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, @unchecked Sendable {
    private static let maximumCaptureDuration: Double = 20
    private static let minimumEffectiveFPS: Double = 15

    private let sessionQueue: DispatchQueue
    private let sampleQueue: DispatchQueue
    private let driver: any LipReadingCaptureSessionDriver
    private let acceptingFrames = OSAllocatedUnfairLock(initialState: true)
    private let tracker = FaceTracker()
    private var frames: [GrayFrame] = []
    private var anchors: [Anchors?] = []
    private var times: [Double] = []
    private var firstTimestamp: Double?
    private var expired = false

    var bufferedFrameCount: Int {
        frames.count
    }

    public override init() {
        sessionQueue = DispatchQueue(label: "dev.wzz.zisla.lip-reading.session", qos: .userInitiated)
        sampleQueue = DispatchQueue(label: "dev.wzz.zisla.lip-reading.samples", qos: .userInitiated)
        driver = AVCaptureSessionDriver()
        super.init()
    }

    init(
        driver: any LipReadingCaptureSessionDriver,
        sessionQueue: DispatchQueue,
        sampleQueue: DispatchQueue
    ) {
        self.driver = driver
        self.sessionQueue = sessionQueue
        self.sampleQueue = sampleQueue
        super.init()
    }

    public func start() {
        sessionQueue.async { [weak self] in
            self?.startOnSessionQueue()
        }
    }

    public func stopAndExtractCrops() async -> [UInt8]? {
        acceptingFrames.withLock { $0 = false }
        return await withCheckedContinuation { continuation in
            sessionQueue.async { [self] in
                driver.stop()
                sampleQueue.async { [self] in
                    let crops = buildCropsOnSampleQueue()
                    clearBuffersOnSampleQueue()
                    continuation.resume(returning: crops)
                }
            }
        }
    }

    public func cancel() {
        acceptingFrames.withLock { $0 = false }
        let driver = driver
        let sampleQueue = sampleQueue
        // Capture driver directly so stop() still runs if the caller immediately drops self.
        sessionQueue.async { [weak self] in
            driver.stop()
            sampleQueue.async { [weak self] in
                self?.clearBuffersOnSampleQueue()
            }
        }
    }

    private func startOnSessionQueue() {
        guard acceptingFrames.withLock({ $0 }) else { return }
        driver.start(delegate: self, sampleQueue: sampleQueue)
    }

    private func clearBuffersOnSampleQueue() {
        frames.removeAll()
        anchors.removeAll()
        times.removeAll()
        firstTimestamp = nil
    }

    private func buildCropsOnSampleQueue() -> [UInt8]? {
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
        processSample(
            presentationTime: CMSampleBufferGetPresentationTimeStamp(sampleBuffer).seconds,
            pixelBuffer: CMSampleBufferGetImageBuffer(sampleBuffer)
        )
    }

    func processSample(presentationTime: Double, pixelBuffer: CVPixelBuffer?) {
        guard acceptingFrames.withLock({ $0 }), !expired else { return }
        guard presentationTime.isFinite else { return }
        let startTime = firstTimestamp ?? presentationTime
        firstTimestamp = startTime
        if presentationTime - startTime > Self.maximumCaptureDuration {
            expired = true
            acceptingFrames.withLock { $0 = false }
            clearBuffersOnSampleQueue()
            let driver = driver
            // Must dispatch off sampleQueue because AVCaptureSession.stopRunning() drains it synchronously.
            sessionQueue.async {
                driver.stop()
            }
            return
        }
        guard let pixelBuffer else { return }
        let observation = tracker.detect(pixelBuffer)
        guard let gray = GrayFrame(pixelBuffer: pixelBuffer, box: observation?.faceBox) else { return }
        frames.append(gray)
        anchors.append(observation?.anchors)
        times.append(presentationTime - startTime)
    }
}
