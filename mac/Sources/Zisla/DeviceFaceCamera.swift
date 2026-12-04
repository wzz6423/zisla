import AppKit
@preconcurrency import AVFoundation
import CoreImage
import CoreML
import Vision
import ZislaCore

enum DeviceFaceFrame: Sendable {
    case observation(FaceChallenge.Observation, capturedAt: ContinuousClock.Instant)
    case failure(String)
}

@MainActor
protocol DeviceFaceCamera: AnyObject {
    var isAuthorized: Bool { get }
    var previewSession: AVCaptureSession? { get }
    func requestAuthorization(_ reply: @escaping @MainActor @Sendable (Bool) -> Void)
    func start(_ observe: @escaping @MainActor @Sendable (DeviceFaceFrame) -> Void)
    func stop()
}

@MainActor
final class LocalDeviceFaceCamera: DeviceFaceCamera {
    private let capture = FaceCapture()
    private let lifecycle = CameraSessionLifecycle()
    private var observers: [NSObjectProtocol] = []

    var isAuthorized: Bool { AVCaptureDevice.authorizationStatus(for: .video) == .authorized }
    var previewSession: AVCaptureSession? { capture.session }

    func requestAuthorization(_ reply: @escaping @MainActor @Sendable (Bool) -> Void) {
        if AVCaptureDevice.authorizationStatus(for: .video) == .notDetermined {
            CameraAuthorization.requestVideoAccess { granted in
                Task { @MainActor in reply(granted) }
            }
        } else {
            reply(isAuthorized)
        }
    }

    func start(_ observe: @escaping @MainActor @Sendable (DeviceFaceFrame) -> Void) {
        let generation = lifecycle.next()
        let report: @Sendable (DeviceFaceFrame) -> Void = { [weak self] frame in
            Task { @MainActor in
                guard self?.lifecycle.isCurrent(generation) == true else { return }
                observe(frame)
            }
        }
        guard isAuthorized else {
            report(.failure("未获得摄像头权限"))
            return
        }
        startCapture(generation: generation, report)
    }

    private func startCapture(generation: Int, _ report: @escaping @Sendable (DeviceFaceFrame) -> Void) {
        let center = NotificationCenter.default
        observers = [AVCaptureSession.runtimeErrorNotification, AVCaptureSession.wasInterruptedNotification].map { name in
            center.addObserver(forName: name, object: capture.session, queue: .main) { _ in
                report(.failure("无法开启摄像头"))
            }
        }
        capture.start(report, isCurrent: { [lifecycle] in lifecycle.isCurrent(generation) })
    }

    func stop() {
        _ = lifecycle.next()
        observers.forEach { NotificationCenter.default.removeObserver($0) }
        observers.removeAll()
        capture.stop()
    }
}

private final class FaceCapture: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, @unchecked Sendable {
    let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "dev.wzz.zisla.device-face")
    private let output = AVCaptureVideoDataOutput()
    private let rectangles = VNDetectFaceRectanglesRequest()
    private let landmarks = VNDetectFaceLandmarksRequest()
    // Keep the embedding alignment used by existing enrollments while obtaining eye point confidence.
    private let eyeLandmarks: VNDetectFaceLandmarksRequest = {
        let request = VNDetectFaceLandmarksRequest()
        request.revision = VNDetectFaceLandmarksRequestRevision3
        request.constellation = .constellation76Points
        return request
    }()
    private var report: (@Sendable (DeviceFaceFrame) -> Void)?
    private var model: FaceEmbeddingModel?
    private var lastTime = CMTime.invalid

    func start(_ report: @escaping @Sendable (DeviceFaceFrame) -> Void, isCurrent: @escaping @Sendable () -> Bool) {
        queue.async {
            guard isCurrent() else { return }
            do {
                if self.model == nil { self.model = try FaceEmbeddingModel() }
            } catch {
                report(.failure("无法完成摄像头校验"))
                return
            }
            guard isCurrent() else { return }
            guard let device = AVCaptureDevice.default(for: .video),
                  let input = try? AVCaptureDeviceInput(device: device) else {
                report(.failure("无法开启摄像头"))
                return
            }
            self.session.beginConfiguration()
            if self.session.canSetSessionPreset(.vga640x480) { self.session.sessionPreset = .vga640x480 }
            guard self.session.canAddInput(input), self.session.canAddOutput(self.output) else {
                self.session.commitConfiguration()
                report(.failure("无法开启摄像头"))
                return
            }
            self.report = report
            self.lastTime = .invalid
            self.rectangles.revision = VNDetectFaceRectanglesRequestRevision3
            self.output.alwaysDiscardsLateVideoFrames = true
            self.output.setSampleBufferDelegate(self, queue: self.queue)
            self.session.addInput(input)
            self.session.addOutput(self.output)
            self.session.commitConfiguration()
            guard isCurrent() else { return }
            self.session.startRunning()
            if !self.session.isRunning { report(.failure("无法开启摄像头")) }
        }
    }

    func stop() {
        queue.async {
            self.report = nil
            self.output.setSampleBufferDelegate(nil, queue: nil)
            if self.session.isRunning { self.session.stopRunning() }
            self.session.beginConfiguration()
            for output in self.session.outputs { self.session.removeOutput(output) }
            for input in self.session.inputs { self.session.removeInput(input) }
            self.session.commitConfiguration()
        }
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput buffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard let report, let model, let pixels = CMSampleBufferGetImageBuffer(buffer) else { return }
        let time = CMSampleBufferGetPresentationTimeStamp(buffer)
        if lastTime.isValid, CMTimeGetSeconds(time - lastTime) < 0.15 { return }
        guard let captureClock = session.synchronizationClock else { return }
        let hostClock = CMClockGetHostTimeClock()
        let hostTime = CMSyncConvertTime(time, from: captureClock, to: hostClock)
        let age = CMTimeGetSeconds(CMClockGetTime(hostClock) - hostTime)
        guard (0...0.75).contains(age) else { return }
        let capturedAt = ContinuousClock.now.advanced(by: .seconds(-age))
        lastTime = time
        let handler = VNImageRequestHandler(cvPixelBuffer: pixels, orientation: .up)
        do {
            try handler.perform([rectangles])
            let faces = rectangles.results ?? []
            if faces.count > 1 {
                report(.observation(.multipleFaces, capturedAt: capturedAt))
                return
            }
            guard let face = faces.first, face.confidence >= 0.75, face.boundingBox.width >= 0.18,
                  let yaw = face.yaw?.doubleValue, let pitch = face.pitch?.doubleValue,
                  // Vision observes the unmirrored capture; only CameraPreview mirrors the image.
                  let pose = FacePose(yaw: yaw, pitch: pitch) else {
                report(.observation(.noUsableFace, capturedAt: capturedAt))
                return
            }
            landmarks.inputFaceObservations = [face]
            if pose == .straight {
                eyeLandmarks.inputFaceObservations = [face]
                try handler.perform([landmarks, eyeLandmarks])
            } else {
                try handler.perform([landmarks])
            }
            guard let observation = landmarks.results?.first else {
                report(.observation(.noUsableFace, capturedAt: capturedAt))
                return
            }
            let embedding = try model.embedding(of: pixels, face: observation)
            let maskedEmbedding = try model.embedding(of: pixels, face: observation, eyesOnly: true)
            guard embedding != nil || maskedEmbedding != nil else {
                report(.observation(.noUsableFace, capturedAt: capturedAt))
                return
            }
            let eyes = pose == .straight ? EyeGeometry.measure(eyeLandmarks.results?.first?.landmarks, in: pixels) : nil
            report(.observation(.face(pose, embedding ?? [], eyes: eyes, maskedVector: maskedEmbedding), capturedAt: capturedAt))
        } catch {
            report(.failure("无法完成摄像头校验"))
        }
    }
}

enum EyeGeometry {
    static func measure(_ landmarks: VNFaceLandmarks2D?, in pixels: CVPixelBuffer) -> FaceChallenge.EyeOpenness? {
        let size = CGSize(width: CVPixelBufferGetWidth(pixels), height: CVPixelBufferGetHeight(pixels))
        guard let landmarks, landmarks.confidence >= 0.75,
              let left = landmarks.leftEye, let right = landmarks.rightEye,
              let leftOpening = opening(points: left.pointsInImage(imageSize: size), precision: left.precisionEstimatesPerPoint),
              let rightOpening = opening(points: right.pointsInImage(imageSize: size), precision: right.precisionEstimatesPerPoint) else { return nil }
        return FaceChallenge.EyeOpenness(left: leftOpening, right: rightOpening)
    }

    static func opening(points: [CGPoint], precision: [Float]?) -> Double? {
        guard points.count >= 6, let precision, precision.count == points.count,
              precision.allSatisfy({ $0 >= 0 && $0.isFinite }),
              points.allSatisfy({ $0.x.isFinite && $0.y.isFinite }) else { return nil }
        var longestChord = CGPoint.zero
        var widthSquared: CGFloat = 0
        for (index, point) in points.enumerated() {
            for other in points.dropFirst(index + 1) {
                let delta = CGPoint(x: other.x - point.x, y: other.y - point.y)
                let squaredDistance = delta.x * delta.x + delta.y * delta.y
                if squaredDistance > widthSquared {
                    longestChord = delta
                    widthSquared = squaredDistance
                }
            }
        }
        guard widthSquared >= 64 else { return nil }
        // Project perpendicular to the eyelid chord to avoid treating head roll as an opening.
        let projections = points.map { longestChord.x * $0.y - longestChord.y * $0.x }
        guard let low = projections.min(), let high = projections.max() else { return nil }
        return Double((high - low) / widthSquared)
    }
}

final class FaceEmbeddingModel {
    private enum ModelError: Error { case unavailable }

    private let context = CIContext()
    private let model: MLModel
    private let alignedPixels: CVPixelBuffer

    init() throws {
        let compiled = Bundle.main.url(forResource: "SFace", withExtension: "mlmodelc")
        if let compiled {
            model = try MLModel(contentsOf: compiled)
        } else {
            #if SWIFT_PACKAGE && !SWIFT_MODULE_RESOURCE_BUNDLE_UNAVAILABLE
                guard let source = Bundle.module.url(
                    forResource: "SFace", withExtension: "mlpackage", subdirectory: "Authentication"
                ) else { throw ModelError.unavailable }
                let temporary = try MLModel.compileModel(at: source)
                defer { try? FileManager.default.removeItem(at: temporary) }
                model = try MLModel(contentsOf: temporary)
            #else
                throw ModelError.unavailable
            #endif
        }

        var buffer: CVPixelBuffer?
        guard CVPixelBufferCreate(nil, 112, 112, kCVPixelFormatType_32BGRA, nil, &buffer) == kCVReturnSuccess,
              let buffer else { throw ModelError.unavailable }
        alignedPixels = buffer
    }

    func embedding(of pixels: CVPixelBuffer, face: VNFaceObservation, eyesOnly: Bool = false) throws -> [Float]? {
        guard let transform = Self.alignment(face: face, width: CVPixelBufferGetWidth(pixels),
                                             height: CVPixelBufferGetHeight(pixels), eyesOnly: eyesOnly) else { return nil }
        context.render(
            CIImage(cvPixelBuffer: pixels).transformed(by: transform),
            to: alignedPixels,
            bounds: CGRect(x: 0, y: 0, width: 112, height: 112),
            colorSpace: CGColorSpace(name: CGColorSpace.sRGB)
        )
        return try predict(pixels: alignedPixels)
    }

    func predict(pixels: CVPixelBuffer) throws -> [Float] {
        let provider = try MLDictionaryFeatureProvider(dictionary: ["face": MLFeatureValue(pixelBuffer: pixels)])
        let prediction = try model.prediction(from: provider)
        guard let values = prediction.featureValue(for: "embedding")?.multiArrayValue,
              values.count == FaceTemplate.size else { throw ModelError.unavailable }
        return (0..<values.count).map { values[$0].floatValue }
    }

    private static func alignment(face: VNFaceObservation, width: Int, height: Int, eyesOnly: Bool = false) -> CGAffineTransform? {
        guard let landmarks = face.landmarks, let leftEye = center(landmarks.leftEye),
              let rightEye = center(landmarks.rightEye) else { return nil }
        let eyes = [leftEye, rightEye].sorted { $0.x < $1.x }
        return alignment(eyes: eyes, nose: landmarks.noseCrest?.normalizedPoints.last,
                         mouth: landmarks.outerLips?.normalizedPoints, box: face.boundingBox,
                         width: width, height: height, eyesOnly: eyesOnly)
    }

    static func alignment(eyes: [CGPoint], nose: CGPoint?, mouth: [CGPoint]?, box: CGRect,
                          width: Int, height: Int, eyesOnly: Bool) -> CGAffineTransform? {
        var points = eyes
        // Masked appearances use the visible eyes, without requiring hidden nose or mouth landmarks.
        if !eyesOnly {
            guard let nose, let mouth,
                  let leftMouth = mouth.min(by: { $0.x < $1.x }),
                  let rightMouth = mouth.max(by: { $0.x < $1.x }) else { return nil }
            points += [nose, leftMouth, rightMouth]
        }
        let source = points.map { point in
            CGPoint(x: (box.minX + point.x * box.width) * CGFloat(width),
                    y: (box.minY + point.y * box.height) * CGFloat(height))
        }
        // These are the SFace training crop landmarks in Core Image's bottom-left coordinates.
        let target = [
            CGPoint(x: 38.2946, y: 112 - 51.6963), CGPoint(x: 73.5318, y: 112 - 51.5014),
            CGPoint(x: 56.0252, y: 112 - 71.7366),
            CGPoint(x: 41.5493, y: 112 - 92.3655), CGPoint(x: 70.7299, y: 112 - 92.2041),
        ]
        return fitSimilarity(source: source, target: Array(target.prefix(source.count)))
    }

    private static func center(_ landmark: VNFaceLandmarkRegion2D?) -> CGPoint? {
        guard let points = landmark?.normalizedPoints, !points.isEmpty else { return nil }
        return center(points)
    }

    private static func center(_ points: [CGPoint]) -> CGPoint {
        let sum = points.reduce(CGPoint.zero) { CGPoint(x: $0.x + $1.x, y: $0.y + $1.y) }
        return CGPoint(x: sum.x / CGFloat(points.count), y: sum.y / CGFloat(points.count))
    }

    private static func fitSimilarity(source: [CGPoint], target: [CGPoint]) -> CGAffineTransform? {
        let sourceCenter = center(source)
        let targetCenter = center(target)
        var real: CGFloat = 0
        var imaginary: CGFloat = 0
        var squaredLength: CGFloat = 0
        for (pixel, aligned) in zip(source, target) {
            let x = pixel.x - sourceCenter.x
            let y = pixel.y - sourceCenter.y
            let u = aligned.x - targetCenter.x
            let v = aligned.y - targetCenter.y
            real += x * u + y * v
            imaginary += x * v - y * u
            squaredLength += x * x + y * y
        }
        guard squaredLength > 0 else { return nil }
        let a = real / squaredLength
        let b = imaginary / squaredLength
        return CGAffineTransform(a: a, b: b, c: -b, d: a,
                                 tx: targetCenter.x - a * sourceCenter.x + b * sourceCenter.y,
                                 ty: targetCenter.y - b * sourceCenter.x - a * sourceCenter.y)
    }
}
