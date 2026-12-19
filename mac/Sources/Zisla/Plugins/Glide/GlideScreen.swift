import AppKit
import ScreenCaptureKit
import VideoToolbox
import ZislaKit

// Keep only the newest complete frame while a model request is in flight.
private final class GlideFrames: NSObject, SCStreamOutput, SCStreamDelegate, @unchecked Sendable {
    private let lock = NSLock()
    private var image: CGImage?
    private var stopped = false

    func latest() throws -> CGImage? {
        try lock.withLock {
            guard !stopped else { throw GlideError.changed }
            return image
        }
    }

    func stream(_ stream: SCStream, didStopWithError error: Error) {
        lock.withLock { stopped = true }
    }

    func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of type: SCStreamOutputType) {
        guard let info = CMSampleBufferGetSampleAttachmentsArray(sampleBuffer, createIfNecessary: false) as? [[SCStreamFrameInfo: Any]],
              info.first?[.status] as? Int == SCFrameStatus.complete.rawValue,
              let buffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        var next: CGImage?
        VTCreateCGImageFromCVPixelBuffer(buffer, options: nil, imageOut: &next)
        lock.withLock { image = next }
    }
}

@MainActor
final class GlideScreen {
    let display: CGDirectDisplayID
    let bounds: CGRect
    private let frames = GlideFrames()
    private var stream: SCStream?
    private var observation: CGImage?
    private var focus: pid_t?

    init(display: CGDirectDisplayID) {
        self.display = display
        bounds = CGDisplayBounds(display)
    }

    static func configuration(for bounds: CGRect) -> SCStreamConfiguration {
        let ratio = min(1, 1440 / max(bounds.width, bounds.height))
        let config = ScreenshotCaptureService.streamConfiguration(
            width: max(1, Int((bounds.width * ratio).rounded())),
            height: max(1, Int((bounds.height * ratio).rounded())), includeHDR: false
        )
        config.minimumFrameInterval = CMTime(value: 1, timescale: 10)
        config.queueDepth = 4
        config.pixelFormat = kCVPixelFormatType_32BGRA
        return config
    }

    private func start() async throws {
        guard CGPreflightScreenCaptureAccess() || CGRequestScreenCaptureAccess() else { throw GlideError.screen }
        guard AccessibilityPermission.isTrusted || AccessibilityPermission.promptIfNeeded() else { throw GlideError.control }
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        try Task.checkCancellation()
        guard let screen = content.displays.first(where: { $0.displayID == display }) else { throw GlideError.changed }
        let ownApps = content.applications.filter { $0.processID == getpid() }
        let filter = SCContentFilter(display: screen, excludingApplications: ownApps, exceptingWindows: [])
        let stream = SCStream(filter: filter, configuration: Self.configuration(for: bounds), delegate: frames)
        try stream.addStreamOutput(frames, type: .screen, sampleHandlerQueue: DispatchQueue(label: GlidePlugin.id))
        self.stream = stream
        try await stream.startCapture()
        for _ in 0..<60 {
            if try frames.latest() != nil { return }
            try await Task.sleep(for: .milliseconds(50))
        }
        throw GlideError.changed
    }

    func stop() {
        stream?.stopCapture(completionHandler: nil)
        stream = nil
        observation = nil
    }

    private func current() throws -> CGImage {
        guard CGPreflightScreenCaptureAccess() else { throw GlideError.screen }
        guard AccessibilityPermission.isTrusted, CGPreflightPostEventAccess() else { throw GlideError.control }
        try GlideInput.checkSecureInput()
        guard CGDisplayIsActive(display) != 0, CGDisplayBounds(display) == bounds,
              let frame = try frames.latest() else { throw GlideError.changed }
        return frame
    }

    func capture() async throws -> Data {
        if stream == nil { try await start() }
        try Task.checkCancellation()
        let frame = try current()
        focus = NSWorkspace.shared.frontmostApplication?.processIdentifier
        observation = frame
        guard let data = NSBitmapImageRep(cgImage: frame).representation(using: .jpeg, properties: [.compressionFactor: 0.78])
        else { throw GlideError.changed }
        return data
    }

    func target(for action: GlideStep.Action) throws -> GlideTarget {
        let latest = try current()
        guard let observation, focus == NSWorkspace.shared.frontmostApplication?.processIdentifier else { throw GlideError.changed }
        if let point = action.start, !Self.matches(observation, latest, at: point) { throw GlideError.changed }
        return try GlideInput.target(action, in: bounds)
    }

    // A dialog or a page transition can replace a target while the model is responding.
    static func matches(_ previous: CGImage, _ current: CGImage, at point: CGPoint) -> Bool {
        guard previous !== current else { return true }
        func patch(_ image: CGImage) -> [UInt8]? {
            let size = CGSize(width: image.width, height: image.height)
            let center = GlideStep.location(point, in: CGRect(origin: .zero, size: size))
            guard let crop = image.cropping(to: CGRect(x: center.x - 16, y: center.y - 16, width: 32, height: 32)),
                  let context = CGContext(data: nil, width: 8, height: 8, bitsPerComponent: 8, bytesPerRow: 8,
                                          space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue),
                  let bytes = context.data else { return nil }
            context.draw(crop, in: CGRect(x: 0, y: 0, width: 8, height: 8))
            return Array(UnsafeBufferPointer(start: bytes.assumingMemoryBound(to: UInt8.self), count: 64))
        }
        guard let a = patch(previous), let b = patch(current) else { return false }
        return zip(a, b).reduce(0) { $0 + abs(Int($1.0) - Int($1.1)) } < 64 * 12
    }
}
