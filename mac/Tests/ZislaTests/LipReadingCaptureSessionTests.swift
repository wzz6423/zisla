import AVFoundation
import CoreVideo
import Foundation
import os
import Testing

@testable import ZislaLipReading

struct LipReadingCaptureSessionTests {
    @Test(.timeLimit(.minutes(1)))
    func expiryOnSampleQueueStopsOffSampleQueueWithoutDeadlockAndClearsBuffers() throws {
        let sessionQueue = DispatchQueue(label: "test.lip-reading.session.expiry")
        let sampleQueue = DispatchQueue(label: "test.lip-reading.samples.expiry")
        let driver = FakeCaptureDriver(sampleQueue: sampleQueue)
        let session = LipReadingCaptureSession(
            driver: driver,
            sessionQueue: sessionQueue,
            sampleQueue: sampleQueue
        )

        session.start()
        #expect(driver.waitForStart())

        let frameCountAfterFirst = try sampleQueue.sync {
            let buffer = try Self.makePixelBuffer()
            session.processSample(presentationTime: 10.0, pixelBuffer: buffer)
            return session.bufferedFrameCount
        }
        #expect(frameCountAfterFirst == 1)

        let frameCountAfterExpiry = try sampleQueue.sync {
            let buffer = try Self.makePixelBuffer()
            session.processSample(presentationTime: 30.1, pixelBuffer: buffer)
            return session.bufferedFrameCount
        }
        #expect(frameCountAfterExpiry == 0)
        #expect(driver.waitForStop(count: 1))
        #expect(driver.stopCallCount == 1)

        let frameCountAfterLateFrame = try sampleQueue.sync {
            let buffer = try Self.makePixelBuffer()
            session.processSample(presentationTime: 30.2, pixelBuffer: buffer)
            return session.bufferedFrameCount
        }
        #expect(frameCountAfterLateFrame == 0)
    }

    @Test(.timeLimit(.minutes(1)))
    func expiredCaptureReturnsNilFromStopAndExtractCrops() async throws {
        let sessionQueue = DispatchQueue(label: "test.lip-reading.session.expiry-crops")
        let sampleQueue = DispatchQueue(label: "test.lip-reading.samples.expiry-crops")
        let driver = FakeCaptureDriver(sampleQueue: sampleQueue)
        let session = LipReadingCaptureSession(
            driver: driver,
            sessionQueue: sessionQueue,
            sampleQueue: sampleQueue
        )

        session.start()
        #expect(driver.waitForStart())

        try sampleQueue.sync {
            let buffer = try Self.makePixelBuffer()
            session.processSample(presentationTime: 0.0, pixelBuffer: buffer)
            session.processSample(presentationTime: 20.1, pixelBuffer: buffer)
        }
        #expect(driver.waitForStop(count: 1))

        let crops = await session.stopAndExtractCrops()
        #expect(crops == nil)
        #expect(sampleQueue.sync { session.bufferedFrameCount } == 0)
    }

    @Test(.timeLimit(.minutes(1)))
    func stopAndExtractCropsStopsDriverOffSampleQueueWhileCallbackIsInFlight() async throws {
        let sessionQueue = DispatchQueue(label: "test.lip-reading.session.stop")
        let sampleQueue = DispatchQueue(label: "test.lip-reading.samples.stop")
        let stopEntered = Signal()
        let driver = FakeCaptureDriver(sampleQueue: sampleQueue) {
            stopEntered.fire()
        }
        let session = LipReadingCaptureSession(
            driver: driver,
            sessionQueue: sessionQueue,
            sampleQueue: sampleQueue
        )

        session.start()
        #expect(driver.waitForStart())

        let initialCount = try sampleQueue.sync {
            let buffer = try Self.makePixelBuffer()
            session.processSample(presentationTime: 0.0, pixelBuffer: buffer)
            return session.bufferedFrameCount
        }
        #expect(initialCount == 1)

        let inFlightEntered = Signal()
        let releaseInFlight = Signal()
        let countDuringInFlight = OSAllocatedUnfairLock<Int?>(initialState: nil)
        sampleQueue.async {
            inFlightEntered.fire()
            _ = releaseInFlight.wait()
            if let buffer = try? Self.makePixelBuffer() {
                session.processSample(presentationTime: 0.1, pixelBuffer: buffer)
            }
            countDuringInFlight.withLock { $0 = session.bufferedFrameCount }
        }

        #expect(inFlightEntered.wait())
        let stopTask = Task {
            await session.stopAndExtractCrops()
        }
        // Wait until stop() begins on sessionQueue while sampleQueue is still occupied.
        #expect(stopEntered.wait())
        releaseInFlight.fire()

        let crops = await stopTask.value
        #expect(crops == nil)
        #expect(countDuringInFlight.withLock { $0 } == 1)
        #expect(driver.stopCallCount == 1)
        #expect(sampleQueue.sync { session.bufferedFrameCount } == 0)
    }

    @Test(.timeLimit(.minutes(1)))
    func cancelStopsDriverOffSampleQueueClearsBuffersAndIgnoresLateFrames() throws {
        let sessionQueue = DispatchQueue(label: "test.lip-reading.session.cancel")
        let sampleQueue = DispatchQueue(label: "test.lip-reading.samples.cancel")
        let driver = FakeCaptureDriver(sampleQueue: sampleQueue)
        let session = LipReadingCaptureSession(
            driver: driver,
            sessionQueue: sessionQueue,
            sampleQueue: sampleQueue
        )

        session.start()
        #expect(driver.waitForStart())

        let initialCount = try sampleQueue.sync {
            let buffer = try Self.makePixelBuffer()
            session.processSample(presentationTime: 0.0, pixelBuffer: buffer)
            return session.bufferedFrameCount
        }
        #expect(initialCount == 1)

        let sessionQueueBlocked = Signal()
        let releaseSessionQueue = Signal()
        sessionQueue.async {
            sessionQueueBlocked.fire()
            _ = releaseSessionQueue.wait()
        }
        #expect(sessionQueueBlocked.wait())

        session.cancel()

        // Frames arriving before sessionQueue drains stop() must already be ignored.
        let countBeforeStopRuns = try sampleQueue.sync {
            let buffer = try Self.makePixelBuffer()
            session.processSample(presentationTime: 0.1, pixelBuffer: buffer)
            return session.bufferedFrameCount
        }
        #expect(countBeforeStopRuns == 1)

        releaseSessionQueue.fire()
        #expect(driver.waitForStop(count: 1))
        #expect(driver.stopCallCount == 1)
        #expect(sampleQueue.sync { session.bufferedFrameCount } == 0)

        let countAfterStop = try sampleQueue.sync {
            let buffer = try Self.makePixelBuffer()
            session.processSample(presentationTime: 0.2, pixelBuffer: buffer)
            return session.bufferedFrameCount
        }
        #expect(countAfterStop == 0)
    }

    @Test(.timeLimit(.minutes(1)))
    func cancelBeforeQueuedStartPreventsStart() {
        let sessionQueue = DispatchQueue(label: "test.lip-reading.session.cancel-before-start")
        let sampleQueue = DispatchQueue(label: "test.lip-reading.samples.cancel-before-start")
        let driver = FakeCaptureDriver(sampleQueue: sampleQueue)
        let session = LipReadingCaptureSession(
            driver: driver,
            sessionQueue: sessionQueue,
            sampleQueue: sampleQueue
        )

        let sessionQueueBlocked = Signal()
        let releaseSessionQueue = Signal()
        sessionQueue.async {
            sessionQueueBlocked.fire()
            _ = releaseSessionQueue.wait()
        }
        #expect(sessionQueueBlocked.wait())

        session.start()
        session.cancel()
        releaseSessionQueue.fire()

        sessionQueue.sync {}
        sampleQueue.sync {}
        #expect(driver.startCallCount == 0)
        #expect(driver.stopCallCount == 1)
    }

    @Test(.timeLimit(.minutes(1)))
    func cancelStopsDriverEvenWhenCallerReleasesSessionImmediately() {
        let sessionQueue = DispatchQueue(label: "test.lip-reading.session.cancel-release")
        let sampleQueue = DispatchQueue(label: "test.lip-reading.samples.cancel-release")
        let driver = FakeCaptureDriver(sampleQueue: sampleQueue)
        let sessionQueueBlocked = Signal()
        let releaseSessionQueue = Signal()
        weak var weakSession: LipReadingCaptureSession?

        do {
            let session = LipReadingCaptureSession(
                driver: driver,
                sessionQueue: sessionQueue,
                sampleQueue: sampleQueue
            )
            weakSession = session
            session.start()
            #expect(driver.waitForStart())

            sessionQueue.async {
                sessionQueueBlocked.fire()
                _ = releaseSessionQueue.wait()
            }
            #expect(sessionQueueBlocked.wait())
            session.cancel()
        }

        // cancel() must not retain self while sessionQueue is still blocked.
        #expect(weakSession == nil)
        releaseSessionQueue.fire()
        #expect(driver.waitForStop(count: 1))
        #expect(driver.stopCallCount == 1)
    }

    private static func makePixelBuffer(width: Int = 16, height: Int = 16) throws -> CVPixelBuffer {
        var pixelBuffer: CVPixelBuffer?
        let status = CVPixelBufferCreate(
            kCFAllocatorDefault,
            width,
            height,
            kCVPixelFormatType_420YpCbCr8BiPlanarFullRange,
            nil,
            &pixelBuffer
        )
        try #require(status == kCVReturnSuccess)
        return try #require(pixelBuffer)
    }
}

private final class Signal: @unchecked Sendable {
    private let semaphore = DispatchSemaphore(value: 0)

    func fire() {
        semaphore.signal()
    }

    func wait(timeout: DispatchTimeInterval = .seconds(5)) -> Bool {
        semaphore.wait(timeout: .now() + timeout) == .success
    }
}

private final class FakeCaptureDriver: LipReadingCaptureSessionDriver, @unchecked Sendable {
    private struct State {
        var startCallCount = 0
        var stopCallCount = 0
    }

    private let sampleQueue: DispatchQueue
    private let onStopEntered: (@Sendable () -> Void)?
    private let state = OSAllocatedUnfairLock(initialState: State())
    private let started = DispatchSemaphore(value: 0)
    private let stopped = DispatchSemaphore(value: 0)

    init(
        sampleQueue: DispatchQueue,
        onStopEntered: (@Sendable () -> Void)? = nil
    ) {
        self.sampleQueue = sampleQueue
        self.onStopEntered = onStopEntered
    }

    var startCallCount: Int {
        state.withLock { $0.startCallCount }
    }

    var stopCallCount: Int {
        state.withLock { $0.stopCallCount }
    }

    func start(delegate _: AVCaptureVideoDataOutputSampleBufferDelegate, sampleQueue _: DispatchQueue) {
        state.withLock { $0.startCallCount += 1 }
        started.signal()
    }

    func stop() {
        onStopEntered?()
        // Replicate AVFoundation's contract: stopRunning() must run off the sample delegate queue
        // and synchronously drain in-flight delegate callbacks before returning.
        dispatchPrecondition(condition: .notOnQueue(sampleQueue))
        sampleQueue.sync {}
        state.withLock { $0.stopCallCount += 1 }
        stopped.signal()
    }

    func waitForStart(timeout: DispatchTimeInterval = .seconds(5)) -> Bool {
        started.wait(timeout: .now() + timeout) == .success
    }

    func waitForStop(count: Int, timeout: DispatchTimeInterval = .seconds(5)) -> Bool {
        let deadline = DispatchTime.now() + timeout
        for _ in 0..<count {
            if stopped.wait(timeout: deadline) != .success {
                return false
            }
        }
        return true
    }
}
