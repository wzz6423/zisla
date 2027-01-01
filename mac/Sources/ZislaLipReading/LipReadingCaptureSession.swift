@preconcurrency import AVFoundation
import Foundation
import LipflowKit
import os

internal protocol LipReadingCaptureSessionDriver: AnyObject, Sendable {
    func start(delegate: AVCaptureVideoDataOutputSampleBufferDelegate, sampleQueue: DispatchQueue)
    func startAndReportRunning(delegate: AVCaptureVideoDataOutputSampleBufferDelegate, sampleQueue: DispatchQueue) -> Bool
    func stop()
}

extension LipReadingCaptureSessionDriver {
    func startAndReportRunning(delegate: AVCaptureVideoDataOutputSampleBufferDelegate, sampleQueue: DispatchQueue) -> Bool {
        start(delegate: delegate, sampleQueue: sampleQueue)
        return true
    }
}

private final class AVCaptureSessionDriver: LipReadingCaptureSessionDriver, @unchecked Sendable {
    private let session = AVCaptureSession()
    private let deviceProvider: @Sendable () -> AVCaptureDevice?

    init(deviceProvider: @escaping @Sendable () -> AVCaptureDevice? = LipReadingCaptureSession.defaultCamera) {
        self.deviceProvider = deviceProvider
    }

    func start(delegate: AVCaptureVideoDataOutputSampleBufferDelegate, sampleQueue: DispatchQueue) {
        _ = startAndReportRunning(delegate: delegate, sampleQueue: sampleQueue)
    }

    func startAndReportRunning(delegate: AVCaptureVideoDataOutputSampleBufferDelegate, sampleQueue: DispatchQueue) -> Bool {
        if session.isRunning { return true }
        guard let camera = deviceProvider(),
              let input = try? AVCaptureDeviceInput(device: camera),
              session.canAddInput(input) else {
            return false
        }
        let output = AVCaptureVideoDataOutput()
        output.alwaysDiscardsLateVideoFrames = true
        output.videoSettings = [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarFullRange,
        ]
        guard session.canAddOutput(output) else { return false }
        output.setSampleBufferDelegate(delegate, queue: sampleQueue)

        session.beginConfiguration()
        if session.canSetSessionPreset(.vga640x480) {
            session.sessionPreset = .vga640x480
        }
        session.addInput(input)
        session.addOutput(output)
        session.commitConfiguration()
        session.startRunning()
        return session.isRunning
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
    public static let maximumCaptureDuration: Double = Double(LipReadingONNXSession.maximumFrames - 1) / Resample.modelFPS
    public static let minimumFrameInterval: Double = 1.0 / 40.0
    private static let minimumEffectiveFPS: Double = 15

    private struct LifecycleState {
        var acceptingFrames = true
        var stopScheduled = false
    }

    private let sessionQueue: DispatchQueue
    private let sampleQueue: DispatchQueue
    private let driver: any LipReadingCaptureSessionDriver
    private let rollingWindowDuration: Double?
    private let lifecycle = OSAllocatedUnfairLock(initialState: LifecycleState())
    private let detectFace: (CVPixelBuffer) -> (faceBox: FaceBox?, anchors: Anchors?)
    private var frames: [GrayFrame] = []
    private var anchors: [Anchors?] = []
    private var times: [Double] = []
    private var firstTimestamp: Double?
    private var lastAcceptedRelativeTime: Double?
    private var expired = false

    var bufferedFrameCount: Int {
        frames.count
    }

    public convenience override init() {
        self.init(deviceProvider: LipReadingCaptureSession.defaultCamera)
    }

    public init(
        deviceProvider: @escaping @Sendable () -> AVCaptureDevice?,
        rollingWindowDuration: Double? = nil
    ) {
        sessionQueue = DispatchQueue(label: "dev.wzz.zisla.lip-reading.session", qos: .userInitiated)
        sampleQueue = DispatchQueue(label: "dev.wzz.zisla.lip-reading.samples", qos: .userInitiated)
        driver = AVCaptureSessionDriver(deviceProvider: deviceProvider)
        self.rollingWindowDuration = rollingWindowDuration
        let tracker = FaceTracker()
        detectFace = { pixelBuffer in
            let observation = tracker.detect(pixelBuffer)
            return (observation?.faceBox, observation?.anchors)
        }
        super.init()
    }

    init(
        driver: any LipReadingCaptureSessionDriver,
        sessionQueue: DispatchQueue,
        sampleQueue: DispatchQueue,
        rollingWindowDuration: Double? = nil,
        detectFace: ((CVPixelBuffer) -> (faceBox: FaceBox?, anchors: Anchors?))? = nil
    ) {
        self.driver = driver
        self.sessionQueue = sessionQueue
        self.sampleQueue = sampleQueue
        self.rollingWindowDuration = rollingWindowDuration
        if let detectFace {
            self.detectFace = detectFace
        } else {
            let tracker = FaceTracker()
            self.detectFace = { pixelBuffer in
                let observation = tracker.detect(pixelBuffer)
                return (observation?.faceBox, observation?.anchors)
            }
        }
        super.init()
    }

    deinit {
        scheduleStopIfNeeded()
    }

    public static func defaultCamera() -> AVCaptureDevice? {
        AVCaptureDevice.userPreferredCamera
            ?? AVCaptureDevice.systemPreferredCamera
            ?? AVCaptureDevice.default(for: .video)
            ?? AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .unspecified)
    }

    public static func shouldAcceptFrame(relativeTime: Double, lastAcceptedTime: Double?) -> Bool {
        guard relativeTime.isFinite, relativeTime >= 0 else { return false }
        guard let lastAcceptedTime else { return true }
        guard relativeTime > lastAcceptedTime else { return false }
        return relativeTime - lastAcceptedTime >= minimumFrameInterval
    }

    public static func buildCrops(
        times: [Double],
        frames: [GrayFrame],
        anchors: [Anchors?],
        expired: Bool = false
    ) -> [UInt8]? {
        guard !expired,
              let start = times.first,
              let end = times.last,
              end > start,
              Double(frames.count) >= (end - start) * minimumEffectiveFPS else {
            return nil
        }
        let resampledCount = Resample.indices(times: Array(times.prefix(min(times.count, frames.count, anchors.count)))).count
        guard (LipReadingONNXSession.minimumFrames...LipReadingONNXSession.maximumFrames).contains(resampledCount) else {
            return nil
        }
        return MouthCrops.make(times: times, frames: frames, anchors: anchors)
    }

    public func start() {
        sessionQueue.async { [weak self] in
            _ = self?.startOnSessionQueue()
        }
    }

    public func startAndWaitUntilRunning() async -> Bool {
        await withCheckedContinuation { continuation in
            sessionQueue.async { [self] in
                let started = startOnSessionQueue()
                continuation.resume(returning: started)
            }
        }
    }

    public func stopCapture() {
        scheduleStopIfNeeded()
    }

    public func extractCrops() async -> [UInt8]? {
        scheduleStopIfNeeded()
        return await withCheckedContinuation { continuation in
            sessionQueue.async { [self] in
                sampleQueue.async { [self] in
                    let crops = Self.buildCrops(
                        times: times,
                        frames: frames,
                        anchors: anchors,
                        expired: expired
                    )
                    clearBuffersOnSampleQueue()
                    continuation.resume(returning: crops)
                }
            }
        }
    }

    static func sliceRollingWindow(
        times: [Double],
        frames: [GrayFrame],
        anchors: [Anchors?],
        windowSeconds: Double?
    ) -> [UInt8]? {
        guard let latestTime = times.last else { return nil }
        let startIndex: Int
        if let windowSeconds {
            let cutoff = latestTime - windowSeconds
            startIndex = times.firstIndex(where: { $0 >= cutoff }) ?? 0
        } else {
            startIndex = 0
        }
        let slicedTimes = Array(times[startIndex...])
        let slicedFrames = Array(frames[startIndex...])
        let slicedAnchors = Array(anchors[startIndex...])
        return buildCrops(
            times: slicedTimes,
            frames: slicedFrames,
            anchors: slicedAnchors,
            expired: false
        )
    }

    /// Returns mouth crops for the trailing window without stopping capture or clearing the rolling buffer.
    public func snapshotCrops(windowSeconds: Double? = nil) async -> [UInt8]? {
        let defaultWindow = rollingWindowDuration
        return await withCheckedContinuation { continuation in
            sampleQueue.async { [self] in
                guard lifecycle.withLock({ $0.acceptingFrames }) else {
                    continuation.resume(returning: nil)
                    return
                }
                continuation.resume(returning: Self.sliceRollingWindow(
                    times: times,
                    frames: frames,
                    anchors: anchors,
                    windowSeconds: windowSeconds ?? defaultWindow
                ))
            }
        }
    }

    public func stopAndExtractCrops() async -> [UInt8]? {
        await extractCrops()
    }

    public func cancel() {
        scheduleStopIfNeeded()
        let sampleQueue = sampleQueue
        sessionQueue.async { [weak self] in
            sampleQueue.async { [weak self] in
                self?.clearBuffersOnSampleQueue()
            }
        }
    }

    private func scheduleStopIfNeeded() {
        let shouldSchedule = lifecycle.withLock { state -> Bool in
            state.acceptingFrames = false
            if state.stopScheduled {
                return false
            }
            state.stopScheduled = true
            return true
        }
        guard shouldSchedule else { return }
        let driver = driver
        // Capture driver directly so stop() still runs if the caller immediately drops self.
        sessionQueue.async {
            driver.stop()
        }
    }

    private func startOnSessionQueue() -> Bool {
        guard lifecycle.withLock({ $0.acceptingFrames }) else { return false }
        let started = driver.startAndReportRunning(delegate: self, sampleQueue: sampleQueue)
        return started && lifecycle.withLock { $0.acceptingFrames }
    }

    private func clearBuffersOnSampleQueue() {
        frames.removeAll()
        anchors.removeAll()
        times.removeAll()
        firstTimestamp = nil
        lastAcceptedRelativeTime = nil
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
        guard lifecycle.withLock({ $0.acceptingFrames }), !expired else { return }
        guard presentationTime.isFinite else { return }
        guard let pixelBuffer else { return }

        if rollingWindowDuration == nil,
           let startTime = firstTimestamp,
           presentationTime - startTime > Self.maximumCaptureDuration {
            expired = true
            clearBuffersOnSampleQueue()
            // Must dispatch off sampleQueue because AVCaptureSession.stopRunning() drains it synchronously.
            scheduleStopIfNeeded()
            return
        }

        let relativeTime = firstTimestamp.map { presentationTime - $0 } ?? 0
        guard Self.shouldAcceptFrame(relativeTime: relativeTime, lastAcceptedTime: lastAcceptedRelativeTime) else {
            return
        }

        let detection = detectFace(pixelBuffer)
        guard let gray = GrayFrame(pixelBuffer: pixelBuffer, box: detection.faceBox) else { return }
        guard lifecycle.withLock({ $0.acceptingFrames }), !expired else { return }
        if firstTimestamp == nil {
            firstTimestamp = presentationTime
        }
        lastAcceptedRelativeTime = relativeTime
        frames.append(gray)
        anchors.append(detection.anchors)
        times.append(relativeTime)
        if let rollingWindowDuration {
            pruneRollingWindowOnSampleQueue(latestRelativeTime: relativeTime, windowDuration: rollingWindowDuration)
        }
    }

    private func pruneRollingWindowOnSampleQueue(latestRelativeTime: Double, windowDuration: Double) {
        let cutoff = latestRelativeTime - windowDuration
        var dropCount = 0
        while dropCount < times.count, times[dropCount] < cutoff {
            dropCount += 1
        }
        if dropCount > 0 {
            frames.removeFirst(dropCount)
            anchors.removeFirst(dropCount)
            times.removeFirst(dropCount)
        }
    }
}
