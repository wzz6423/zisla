import AppKit
import Carbon.HIToolbox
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

struct GlideObservation: Sendable {
    let jpeg: Data
    let axContext: String
    let appName: String
    let bundleID: String
    var elements: [GlideInferenceRequest.Element] = []

    init(jpeg: Data, axContext: String, appName: String = "", bundleID: String = "") {
        self.jpeg = jpeg
        self.axContext = axContext
        self.appName = appName
        self.bundleID = bundleID
    }

    @MainActor
    func clickStep(
        for plan: GlideClickPlan,
        recognize: (Data) async throws -> [ScreenshotRecognizedFragment] = Self.recognizeLabels
    ) async throws -> GlideStep {
        if plan.point != nil || plan.label.isEmpty || plan.remaining == 0 || elements.contains(where: { $0.label == plan.label }) {
            return try GlideStep(clicks: plan, elements: elements)
        }
        let matches = try await recognize(jpeg).filter { $0.text.trimmingCharacters(in: .whitespacesAndNewlines) == plan.label }
        try Task.checkCancellation()
        guard matches.count == 1, let box = matches.first?.boundingBox, !box.isEmpty,
              CGRect(x: 0, y: 0, width: 1, height: 1).contains(box) else { throw GlideError.unresolved }
        let point = CGPoint(x: min(999, (box.midX * 1000).rounded()), y: min(999, ((1 - box.midY) * 1000).rounded()))
        guard !elements.contains(where: { $0.inputFrame?.contains(point) == true }) else { throw GlideError.unresolved }
        return try GlideStep(clicks: plan, elements: elements, visualPoint: point)
    }

    private static func recognizeLabels(_ jpeg: Data) async throws -> [ScreenshotRecognizedFragment] {
        guard let image = NSBitmapImageRep(data: jpeg)?.cgImage else { throw GlideError.unresolved }
        let operation = ScreenshotRecognitionOperation()
        return try await withTaskCancellationHandler {
            try operation.recognize(image, usesLanguageCorrection: false)
        } onCancel: {
            operation.cancel()
        }
    }
}

/// Dense 256x160 luma change gate informed by Freefall (MIT, walidboulanouar/freefall).
/// Detects even small text or label updates on a 1280px frame without polling CPU between turns.
struct GlideFrameGate: Sendable {
    static let cols = 256
    static let rows = 160
    var threshold: Int
    private(set) var last: [UInt8]?

    init(threshold: Int = 6) {
        self.threshold = threshold
    }

    static func grid(of image: CGImage) -> [UInt8]? {
        guard let context = CGContext(
            data: nil,
            width: cols,
            height: rows,
            bitsPerComponent: 8,
            bytesPerRow: cols,
            space: CGColorSpaceCreateDeviceGray(),
            bitmapInfo: CGImageAlphaInfo.none.rawValue
        ), let bytes = context.data else { return nil }
        context.interpolationQuality = .low
        context.draw(image, in: CGRect(x: 0, y: 0, width: cols, height: rows))
        return Array(UnsafeBufferPointer(start: bytes.assumingMemoryBound(to: UInt8.self), count: cols * rows))
    }

    mutating func hasChanged(_ grid: [UInt8]) -> Bool {
        guard let previous = last, previous.count == grid.count else {
            last = grid
            return true
        }
        var changedCount = 0
        for i in 0..<grid.count where abs(Int(grid[i]) - Int(previous[i])) > threshold {
            changedCount += 1
            if changedCount >= 4 {
                last = grid
                return true
            }
        }
        return false
    }

    mutating func reset() {
        last = nil
    }
}

@MainActor
final class GlideScreen {
    private(set) var display: CGDirectDisplayID
    private let application: NSRunningApplication?
    private(set) var window: GlideWindow?
    var bounds: CGRect { window?.bounds ?? .zero }
    private var frames = GlideFrames()
    var onWindowMoved: ((GlideWindow) -> Void)?
    private var stream: SCStream?
    private var observation: CGImage?
    private var gate = GlideFrameGate()
    private var focusedIdentity: CFHashCode?
    private(set) var frontAppName = ""
    private(set) var frontBundleID = ""

    init(display: CGDirectDisplayID, application: NSRunningApplication? = nil, expectedWindow: GlideWindow? = nil) {
        self.display = display
        self.application = application
        window = expectedWindow
    }

    static func configuration(for bounds: CGRect) -> SCStreamConfiguration {
        let ratio = min(1, 1280 / max(bounds.width, bounds.height))
        let config = ScreenshotCaptureService.streamConfiguration(
            width: max(1, Int((bounds.width * ratio).rounded())),
            height: max(1, Int((bounds.height * ratio).rounded())), includeHDR: false
        )
        config.minimumFrameInterval = CMTime(value: 1, timescale: 8)
        config.queueDepth = 2
        config.ignoreShadowsSingleWindow = true
        if #available(macOS 14.2, *) { config.includeChildWindows = false }
        config.pixelFormat = kCVPixelFormatType_32BGRA
        return config
    }

    private func start() async throws {
        guard let application, !application.isTerminated else { throw GlideError.changed }
        guard CGPreflightScreenCaptureAccess() || CGRequestScreenCaptureAccess() else { throw GlideError.screen }
        guard AccessibilityPermission.isTrusted || AccessibilityPermission.promptIfNeeded() else { throw GlideError.control }
        let target = try GlideWindow.resolve(pid: application.processIdentifier, windowID: window?.id).window
        if let window, window != target { throw GlideError.changed }
        try GlideInput.checkSecureInput(in: target)
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false)
        try Task.checkCancellation()
        guard !application.isTerminated, let captured = content.windows.first(where: {
            target.matches(pid: $0.owningApplication?.processID, id: $0.windowID, layer: $0.windowLayer, frame: $0.frame)
        }) else { throw GlideError.changed }
        window = target
        display = target.displayID ?? display
        let filter = SCContentFilter(desktopIndependentWindow: captured)
        let stream = SCStream(filter: filter, configuration: Self.configuration(for: bounds), delegate: frames)
        try stream.addStreamOutput(frames, type: .screen, sampleHandlerQueue: DispatchQueue(label: GlidePlugin.id))
        self.stream = stream
        try await stream.startCapture()
        for _ in 0..<150 {
            if try frames.latest() != nil { return }
            try await Task.sleep(for: .milliseconds(20))
        }
        throw GlideError.changed
    }

    func stop() {
        stream?.stopCapture(completionHandler: nil)
        stream = nil
        observation = nil
        focusedIdentity = nil
        frontAppName = ""
        frontBundleID = ""
        gate.reset()
    }

    func refreshObservation() {
        if let frame = try? frames.latest() {
            observation = frame
            focusedIdentity = window?.focusedElement.map { CFHash($0) }
        }
    }

    private func current(checkSecureInput: Bool) throws -> CGImage {
        guard CGPreflightScreenCaptureAccess() else { throw GlideError.screen }
        guard AccessibilityPermission.isTrusted, CGPreflightPostEventAccess() else { throw GlideError.control }
        guard let window, application?.isTerminated == false, CGDisplayIsActive(display) != 0,
              let frame = try frames.latest() else { throw GlideError.changed }
        if checkSecureInput {
            _ = try window.validate()
            try GlideInput.checkSecureInput(in: window)
        } else if IsSecureEventInputEnabled() {
            throw GlideError.secure
        }
        return frame
    }

    func capture(waitForChange: Bool = false) async throws -> Data {
        try await captureObservation(waitForChange: waitForChange, accessibility: GlideAccessibility()).jpeg
    }

    func captureObservation(waitForChange: Bool = false, accessibility: GlideAccessibility) async throws -> GlideObservation {
        do {
            return try await readObservation(waitForChange: waitForChange, accessibility: accessibility)
        } catch GlideError.changed {
            try Task.checkCancellation()
            guard waitForChange, let window, application?.isTerminated == false else { throw GlideError.changed }
            let current = try GlideWindow.resolve(pid: window.pid, windowID: window.id).window
            try rebindForObservation(to: current)
            accessibility.clear()
            return try await readObservation(waitForChange: false, accessibility: accessibility)
        }
    }

    func rebindForObservation(to current: GlideWindow) throws {
        try Task.checkCancellation()
        guard let window, window.pid == current.pid, window.id == current.id, window.bounds != current.bounds
        else { throw GlideError.changed }
        stop()
        // Callbacks from the old stream can still arrive after stopCapture returns.
        frames = GlideFrames()
        self.window = current
        onWindowMoved?(current)
    }

    private func readObservation(waitForChange: Bool, accessibility: GlideAccessibility) async throws -> GlideObservation {
        if stream == nil { try await start() }
        try Task.checkCancellation()
        var frame = try current(checkSecureInput: false)
        if waitForChange {
            for _ in 0..<12 {
                if frame !== observation, let grid = GlideFrameGate.grid(of: frame), gate.hasChanged(grid) {
                    break
                }
                try await Task.sleep(for: .milliseconds(60))
                try Task.checkCancellation()
                frame = try current(checkSecureInput: false)
            }
        } else if let grid = GlideFrameGate.grid(of: frame) {
            _ = gate.hasChanged(grid)
        }
        guard let window, let application else { throw GlideError.changed }
        let appName = application.localizedName ?? ""
        let bundleID = application.bundleIdentifier ?? ""
        let snapshot = try await accessibility.capture(in: window, name: appName)
        try Task.checkCancellation()
        _ = try current(checkSecureInput: true)
        frontAppName = appName
        frontBundleID = bundleID
        focusedIdentity = window.focusedElement.map { CFHash($0) }
        observation = frame
        let data = try await Self.encode(frame, secureRects: snapshot.secureRects, bounds: bounds)
        var result = GlideObservation(jpeg: data, axContext: snapshot.promptSummary, appName: appName, bundleID: bundleID)
        result.elements = snapshot.elements.compactMap { item in
            guard !item.isSecure else { return nil }
            return .init(id: item.index, role: item.axRole, label: item.title, x: Int(item.center.x), y: Int(item.center.y),
                         inputFrame: item.inputFrame)
        }
        return result
    }

    nonisolated static func encode(_ frame: CGImage, secureRects: [CGRect], bounds: CGRect) async throws -> Data {
        try Task.checkCancellation()
        let masked = maskSecureFields(in: frame, secureRects: secureRects, displayBounds: bounds)
        guard let data = NSBitmapImageRep(cgImage: masked).representation(using: .jpeg, properties: [.compressionFactor: 0.66])
        else { throw GlideError.changed }
        return data
    }

    /// Draws a red crosshair on a copy of the frame sent to vision models so misses can self-calibrate next turn.
    nonisolated static func annotatePointerMarker(in jpeg: Data, at point: CGPoint) -> Data {
        guard point.x.isFinite, point.y.isFinite,
              (0...999).contains(point.x), (0...999).contains(point.y),
              let rep = NSBitmapImageRep(data: jpeg), let image = rep.cgImage,
              let colorSpace = image.colorSpace ?? CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(
                  data: nil,
                  width: image.width,
                  height: image.height,
                  bitsPerComponent: 8,
                  bytesPerRow: 0,
                  space: colorSpace,
                  bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
              ) else { return jpeg }
        let width = CGFloat(image.width)
        let height = CGFloat(image.height)
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        let cx = point.x / 1000 * width
        let cy = height - point.y / 1000 * height
        let arm = max(12, min(28, min(width, height) * 0.025))
        let radius = max(6, arm * 0.45)

        context.setLineCap(.round)
        context.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.9))
        context.setLineWidth(4.5)
        context.addEllipse(in: CGRect(x: cx - radius, y: cy - radius, width: radius * 2, height: radius * 2))
        context.move(to: CGPoint(x: cx - arm, y: cy))
        context.addLine(to: CGPoint(x: cx + arm, y: cy))
        context.move(to: CGPoint(x: cx, y: cy - arm))
        context.addLine(to: CGPoint(x: cx, y: cy + arm))
        context.strokePath()

        context.setStrokeColor(CGColor(red: 0.95, green: 0.18, blue: 0.18, alpha: 0.95))
        context.setLineWidth(2.2)
        context.addEllipse(in: CGRect(x: cx - radius, y: cy - radius, width: radius * 2, height: radius * 2))
        context.move(to: CGPoint(x: cx - arm, y: cy))
        context.addLine(to: CGPoint(x: cx + arm, y: cy))
        context.move(to: CGPoint(x: cx, y: cy - arm))
        context.addLine(to: CGPoint(x: cx, y: cy + arm))
        context.strokePath()

        guard let annotated = context.makeImage(),
              let data = NSBitmapImageRep(cgImage: annotated).representation(using: .jpeg, properties: [.compressionFactor: 0.72])
        else { return jpeg }
        return data
    }

    /// Blacks out password field bounds locally before JPEG encoding (informed by Freefall SecureFieldMask).
    nonisolated static func maskSecureFields(in image: CGImage, secureRects: [CGRect], displayBounds: CGRect) -> CGImage {
        guard !secureRects.isEmpty, displayBounds.width > 0, displayBounds.height > 0 else { return image }
        let pixelWidth = CGFloat(image.width)
        let pixelHeight = CGFloat(image.height)
        let mapped: [CGRect] = secureRects.compactMap { rect in
            let clipped = rect.intersection(displayBounds)
            guard !clipped.isNull, !clipped.isEmpty else { return nil }
            let sx = pixelWidth / displayBounds.width
            let sy = pixelHeight / displayBounds.height
            let x = (clipped.minX - displayBounds.minX) * sx
            // CoreGraphics origin is bottom-left while Quartz display coordinates are top-left.
            let y = pixelHeight - (clipped.maxY - displayBounds.minY) * sy
            return CGRect(x: x, y: y, width: clipped.width * sx, height: clipped.height * sy).insetBy(dx: -2, dy: -2)
        }
        guard !mapped.isEmpty,
              let colorSpace = image.colorSpace ?? CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(
                  data: nil,
                  width: image.width,
                  height: image.height,
                  bitsPerComponent: 8,
                  bytesPerRow: 0,
                  space: colorSpace,
                  bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
              ) else { return image }
        context.draw(image, in: CGRect(x: 0, y: 0, width: pixelWidth, height: pixelHeight))
        context.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: 1))
        for rect in mapped { context.fill(rect) }
        return context.makeImage() ?? image
    }

    func target(for action: GlideStep.Action, accessibility: GlideAccessibility) throws -> GlideTarget {
        let latest = try current(checkSecureInput: true)
        guard let window, let observation else { throw GlideError.changed }
        switch action {
        case .press(let id), .fill(let id, _):
            return try accessibility.target(for: id, in: window)
        default:
            if let point = action.start, !Self.matches(observation, latest, at: point) { throw GlideError.changed }
            let resolved = try GlideInput.target(action, in: window)
            guard Self.matchesCapturedFocus(action: action, captured: focusedIdentity, current: resolved.identity) else {
                throw GlideError.changed
            }
            return resolved
        }
    }

    @discardableResult
    func perform(_ action: GlideStep.Action, accessibility: GlideAccessibility,
                 replacing previous: GlideSearchEntry? = nil) async throws -> GlideTarget {
        try Task.checkCancellation()
        guard let window else { throw GlideError.changed }
        let resolved = try target(for: action, accessibility: accessibility)
        if let previous {
            switch action {
            case .type(let text), .fill(_, let text):
                try await GlideInput.replaceSearch(previous, with: text, target: resolved, in: window)
                return resolved
            default: throw GlideError.invalidStep
            }
        }
        switch action {
        case .press(let id):
            try await accessibility.press(id: id, in: window)
        case .fill(let id, let text):
            try await accessibility.fill(id: id, text: text, in: window)
        default:
            try await GlideInput.post(action, in: window)
        }
        return resolved
    }

    nonisolated static func matchesCapturedFocus(action: GlideStep.Action, captured: CFHashCode?, current: CFHashCode) -> Bool {
        switch action {
        case .type:
            guard let captured else { return false }
            return captured == current
        case .key:
            guard let captured else { return true }
            return captured == current
        default:
            return true
        }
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
