import AppKit
import Carbon.HIToolbox
import ImageIO
import OSLog
import ScreenCaptureKit
import UniformTypeIdentifiers
import VideoToolbox
import ZislaKit

// Keep only the newest complete frame lazily so background capture stays cheap during inference.
private final class GlideFrames: NSObject, SCStreamOutput, SCStreamDelegate, @unchecked Sendable {
    private let lock = NSLock()
    private var pendingBuffer: CVPixelBuffer?
    private var cachedImage: CGImage?
    private var generation: UInt64 = 0
    private var waiters: [UUID: CheckedContinuation<UInt64, Never>] = [:]
    private var stopped = false

    func latestSnapshot() throws -> (image: CGImage, generation: UInt64)? {
        let taken: (image: CGImage?, buffer: CVPixelBuffer?, generation: UInt64) = try lock.withLock {
            guard !stopped else { throw GlideError.changed }
            if let cachedImage {
                return (cachedImage, nil, generation)
            }
            guard let buffer = pendingBuffer else { return (nil, nil, generation) }
            // Release the CVPixelBuffer before VT conversion so SCStream can recycle its IOSurface immediately.
            pendingBuffer = nil
            return (nil, buffer, generation)
        }
        if let image = taken.image {
            return (image, taken.generation)
        }
        guard let buffer = taken.buffer else { return nil }
        var next: CGImage?
        VTCreateCGImageFromCVPixelBuffer(buffer, options: nil, imageOut: &next)
        guard let image = next else { return nil }
        lock.withLock {
            if generation == taken.generation {
                cachedImage = image
            }
        }
        return (image, taken.generation)
    }

    func latest() throws -> CGImage? {
        try latestSnapshot()?.image
    }

    func waitForNextFrame(after seenGeneration: UInt64, timeout: Duration) async throws -> UInt64 {
        let id = UUID()
        let timeoutTask = Task { [weak self] in
            try? await Task.sleep(for: timeout)
            guard !Task.isCancelled else { return }
            self?.resumeWaiter(id: id)
        }
        defer { timeoutTask.cancel() }
        return try await withTaskCancellationHandler {
            let current = await withCheckedContinuation { (continuation: CheckedContinuation<UInt64, Never>) in
                let immediate: UInt64? = lock.withLock {
                    if stopped || generation != seenGeneration {
                        return generation
                    }
                    waiters[id] = continuation
                    return nil
                }
                if let immediate {
                    continuation.resume(returning: immediate)
                }
            }
            try Task.checkCancellation()
            return current
        } onCancel: { [weak self] in
            self?.resumeWaiter(id: id)
        }
    }

    private func resumeWaiter(id: UUID) {
        let (continuation, current): (CheckedContinuation<UInt64, Never>?, UInt64) = lock.withLock {
            (waiters.removeValue(forKey: id), generation)
        }
        continuation?.resume(returning: current)
    }

    func stream(_ stream: SCStream, didStopWithError error: Error) {
        let (pending, current): ([CheckedContinuation<UInt64, Never>], UInt64) = lock.withLock {
            stopped = true
            pendingBuffer = nil
            let list = Array(waiters.values)
            waiters.removeAll()
            return (list, generation)
        }
        for waiter in pending { waiter.resume(returning: current) }
    }

    func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of type: SCStreamOutputType) {
        guard let info = CMSampleBufferGetSampleAttachmentsArray(sampleBuffer, createIfNecessary: false) as? [[SCStreamFrameInfo: Any]],
              info.first?[.status] as? Int == SCFrameStatus.complete.rawValue,
              let buffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        let (pending, current): ([CheckedContinuation<UInt64, Never>], UInt64) = lock.withLock {
            pendingBuffer = buffer
            cachedImage = nil
            generation &+= 1
            let list = Array(waiters.values)
            waiters.removeAll()
            return (list, generation)
        }
        for waiter in pending { waiter.resume(returning: current) }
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

/// Dense 128x80 luma change gate informed by Freefall (MIT, walidboulanouar/freefall).
/// Detects small text or label updates on a 1280px frame with 4x fewer pixels than 256x160.
struct GlideFrameGate: Sendable {
    static let cols = 128
    static let rows = 80
    var threshold: Int
    private(set) var last: [UInt8]?

    init(threshold: Int = 6) {
        self.threshold = threshold
    }

    nonisolated static func grid(of image: CGImage) -> [UInt8]? {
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

    mutating func hasChanged(_ grid: [UInt8], minChangedCells: Int = 4) -> Bool {
        guard let previous = last, previous.count == grid.count else {
            last = grid
            return true
        }
        let targetCount = max(1, minChangedCells)
        var changedCount = 0
        for i in 0..<grid.count where abs(Int(grid[i]) - Int(previous[i])) > threshold {
            changedCount += 1
            if changedCount >= targetCount {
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

struct GlideFrameChangeWait: Sendable {
    private var lastChange: ContinuousClock.Instant?

    mutating func observe(change: Bool, at now: ContinuousClock.Instant = .now) -> Bool {
        if change { lastChange = now }
        guard let lastChange else { return false }
        return now - lastChange >= .milliseconds(60)
    }
}

@MainActor
final class GlideScreen {
    private static let logger = Logger(subsystem: "dev.wzz.zisla", category: "Glide")
    private(set) var display: CGDirectDisplayID
    private let application: NSRunningApplication?
    private(set) var window: GlideWindow?
    private var windowElement: AXUIElement?
    var bounds: CGRect { window?.bounds ?? .zero }
    private var frames = GlideFrames()
    var onWindowMoved: ((GlideWindow) -> Void)?
    private var stream: SCStream?
    private var observation: CGImage?
    private var gate = GlideFrameGate()
    private var focusedIdentity: CFHashCode?
    private var requiresForegroundDelivery = false
    private(set) var frontAppName = ""
    private(set) var frontBundleID = ""
    var targetBundleID: String? { application?.bundleIdentifier ?? (frontBundleID.isEmpty ? nil : frontBundleID) }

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
        config.captureResolution = .nominal
        config.minimumFrameInterval = CMTime(value: 1, timescale: 12)
        config.queueDepth = 3
        config.ignoreShadowsSingleWindow = true
        if #available(macOS 14.2, *) { config.includeChildWindows = false }
        config.pixelFormat = kCVPixelFormatType_32BGRA
        return config
    }

    static func startStream<Stream>(
        _ stream: Stream,
        startCapture: @MainActor (Stream) async throws -> Void,
        waitForFirstFrame: () async throws -> Bool,
        stopCapture: (Stream) -> Void
    ) async throws -> Stream {
        do {
            try await startCapture(stream)
            guard try await waitForFirstFrame() else {
                throw GlideError.changed
            }
            return stream
        } catch {
            stopCapture(stream)
            throw error
        }
    }

    private func start() async throws {
        guard let application, !application.isTerminated else { throw GlideError.changed }
        guard CGPreflightScreenCaptureAccess() || CGRequestScreenCaptureAccess() else { throw GlideError.screen }
        guard AccessibilityPermission.isTrusted || AccessibilityPermission.promptIfNeeded() else { throw GlideError.control }
        let (target, element) = try GlideWindow.resolve(pid: application.processIdentifier, windowID: window?.id)
        if let window, (window.pid != target.pid || window.id != target.id) { throw GlideError.changed }
        try GlideInput.checkSecureInput(in: target)
        let onScreen = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        try Task.checkCancellation()
        var match = onScreen.windows.first {
            target.matches(pid: $0.owningApplication?.processID, id: $0.windowID, layer: $0.windowLayer, frame: $0.frame)
        }
        if match == nil {
            let allWindows = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false)
            try Task.checkCancellation()
            match = allWindows.windows.first {
                target.matches(pid: $0.owningApplication?.processID, id: $0.windowID, layer: $0.windowLayer, frame: $0.frame)
            }
        }
        guard !application.isTerminated, let captured = match else { throw GlideError.changed }
        window = target
        windowElement = element
        display = target.displayID ?? display
        let filter = SCContentFilter(desktopIndependentWindow: captured)
        let candidate = SCStream(filter: filter, configuration: Self.configuration(for: bounds), delegate: frames)
        try candidate.addStreamOutput(frames, type: .screen, sampleHandlerQueue: DispatchQueue(label: GlidePlugin.id))
        let activeFrames = frames
        stream = try await Self.startStream(
            candidate,
            startCapture: { try await $0.startCapture() },
            waitForFirstFrame: {
                _ = try await activeFrames.waitForNextFrame(after: 0, timeout: .seconds(3))
                return try activeFrames.latestSnapshot() != nil
            },
            stopCapture: { $0.stopCapture(completionHandler: nil) }
        )
    }

    func stop() {
        stream?.stopCapture(completionHandler: nil)
        stream = nil
        windowElement = nil
        observation = nil
        focusedIdentity = nil
        requiresForegroundDelivery = false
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

    static func waitForWindowAction(
        attempts: Int = 6,
        delay: Duration = .milliseconds(60),
        sleep: (Duration) async throws -> Void,
        check: () -> Bool
    ) async throws -> Bool {
        for _ in 0..<max(1, attempts) {
            try await sleep(delay)
            try Task.checkCancellation()
            if check() { return true }
        }
        return false
    }

    nonisolated static func isClosedOutcome(
        appTerminated: Bool,
        windowInfo: [[String: Any]]?,
        axWindowValid: () -> Bool
    ) -> Bool {
        if appTerminated { return true }
        // A failed window query is not evidence of a close.
        guard let windowInfo else { return false }
        if windowInfo.isEmpty { return true }
        // Closed AppKit windows can linger off-screen in CGWindowList after disappearing from AX.
        let isOnScreen = windowInfo.contains { ($0[kCGWindowIsOnscreen as String] as? NSNumber)?.boolValue == true }
        return !isOnScreen && !axWindowValid()
    }

    func windowActionConfirmed(_ button: GlideWindowButton) -> Bool {
        guard let window, let application else { return false }
        switch button {
        case .close:
            let windowInfo = CGWindowListCopyWindowInfo(.optionIncludingWindow, window.id) as? [[String: Any]]
            return Self.isClosedOutcome(
                appTerminated: application.isTerminated,
                windowInfo: windowInfo,
                axWindowValid: { (try? window.validate()) != nil }
            )
        case .minimize:
            guard !application.isTerminated else { return false }
            var axMinimized: Bool?
            if let windowElement {
                var value: CFTypeRef?
                if AXUIElementCopyAttributeValue(windowElement, kAXMinimizedAttribute as CFString, &value) == .success {
                    axMinimized = value as? Bool
                }
            }
            return GlideLaunchCommand.isMinimizedOutcome(
                axMinimized: axMinimized,
                windowID: window.id,
                onScreenWindowIDs: GlideLaunchCommand.onScreenWindowIDs()
            )
        }
    }

    private func currentSnapshot(checkSecureInput: Bool) throws -> (image: CGImage, generation: UInt64) {
        guard CGPreflightScreenCaptureAccess() else { throw GlideError.screen }
        guard AccessibilityPermission.isTrusted, CGPreflightPostEventAccess() else { throw GlideError.control }
        guard let window, application?.isTerminated == false, CGDisplayIsActive(display) != 0,
              let snapshot = try frames.latestSnapshot() else { throw GlideError.changed }
        if checkSecureInput {
            _ = try window.validate()
            try GlideInput.checkSecureInput(in: window)
        } else if IsSecureEventInputEnabled() {
            throw GlideError.secure
        }
        return snapshot
    }

    private func current(checkSecureInput: Bool) throws -> CGImage {
        try currentSnapshot(checkSecureInput: checkSecureInput).image
    }

    func capture(waitForChange: Bool = false) async throws -> Data {
        try await captureObservation(waitForChange: waitForChange, accessibility: GlideAccessibility()).jpeg
    }

    func captureObservation(
        waitForChange: Bool = false,
        accessibility: GlideAccessibility,
        selectionRect: CGRect? = nil,
        pointerMarker: CGPoint? = nil,
        maxLongEdge: CGFloat? = nil
    ) async throws -> GlideObservation {
        do {
            return try await readObservation(
                waitForChange: waitForChange,
                accessibility: accessibility,
                selectionRect: selectionRect,
                pointerMarker: pointerMarker,
                maxLongEdge: maxLongEdge
            )
        } catch GlideError.changed {
            try Task.checkCancellation()
            guard waitForChange, let window, application?.isTerminated == false else { throw GlideError.changed }
            let current = try GlideWindow.resolve(pid: window.pid, windowID: window.id).window
            try rebindForObservation(to: current)
            accessibility.clear()
            return try await readObservation(
                waitForChange: false,
                accessibility: accessibility,
                selectionRect: selectionRect,
                pointerMarker: pointerMarker,
                maxLongEdge: maxLongEdge
            )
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

    private func readObservation(
        waitForChange: Bool,
        accessibility: GlideAccessibility,
        selectionRect: CGRect?,
        pointerMarker: CGPoint?,
        maxLongEdge: CGFloat?
    ) async throws -> GlideObservation {
        if stream == nil { try await start() }
        try Task.checkCancellation()
        var currentSnap = try currentSnapshot(checkSecureInput: false)
        var frame = currentSnap.image
        if waitForChange {
            var changeWait = GlideFrameChangeWait()
            let deadline = ContinuousClock.now + .milliseconds(240)
            var lastSampledGeneration: UInt64?
            while true {
                let changed: Bool
                if lastSampledGeneration != currentSnap.generation {
                    lastSampledGeneration = currentSnap.generation
                    let sampledFrame = frame
                    let grid = await Task.detached(priority: .userInitiated) {
                        GlideFrameGate.grid(of: sampledFrame)
                    }.value
                    changed = grid.map { gate.hasChanged($0) } == true
                } else {
                    changed = false
                }
                if changeWait.observe(change: changed) || ContinuousClock.now >= deadline { break }
                let remaining = max(.milliseconds(10), min(.milliseconds(60), deadline - ContinuousClock.now))
                _ = try await frames.waitForNextFrame(after: currentSnap.generation, timeout: remaining)
                try Task.checkCancellation()
                currentSnap = try currentSnapshot(checkSecureInput: false)
                frame = currentSnap.image
            }
        } else {
            let capturedFrame = frame
            if let grid = await Task.detached(priority: .userInitiated, operation: {
                GlideFrameGate.grid(of: capturedFrame)
            }).value {
                _ = gate.hasChanged(grid)
            }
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
        let data = try await Self.encode(
            frame,
            secureRects: snapshot.secureRects,
            bounds: bounds,
            selectionRect: selectionRect,
            pointerMarker: pointerMarker,
            maxLongEdge: maxLongEdge
        )
        var result = GlideObservation(jpeg: data, axContext: snapshot.promptSummary, appName: appName, bundleID: bundleID)
        result.elements = snapshot.elements.compactMap { item in
            guard !item.isSecure else { return nil }
            return .init(
                id: item.index,
                role: item.axRole,
                label: item.title,
                x: Int(item.center.x),
                y: Int(item.center.y),
                inputFrame: item.inputFrame,
                isSelected: item.isSelected ? true : nil,
                isFocused: item.isFocused ? true : nil,
                frame: item.frame
            )
        }
        return result
    }

    nonisolated static func encodeJPEG(_ image: CGImage, quality: CGFloat) throws -> Data {
        let output = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(
            output,
            UTType.jpeg.identifier as CFString,
            1,
            nil
        ) else {
            throw GlideError.changed
        }
        CGImageDestinationAddImage(
            destination,
            image,
            [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary
        )
        guard CGImageDestinationFinalize(destination) else {
            throw GlideError.changed
        }
        return output as Data
    }

    nonisolated static func encode(
        _ frame: CGImage,
        secureRects: [CGRect],
        bounds: CGRect,
        selectionRect: CGRect? = nil,
        pointerMarker: CGPoint? = nil,
        maxLongEdge: CGFloat? = nil,
        quality: CGFloat = 0.66
    ) async throws -> Data {
        try Task.checkCancellation()
        let rendered = renderObservationImage(
            frame,
            secureRects: secureRects,
            bounds: bounds,
            selectionRect: selectionRect,
            pointerMarker: pointerMarker,
            maxLongEdge: maxLongEdge
        )
        return try encodeJPEG(rendered, quality: quality)
    }

    /// Renders optional downscaling, password redaction, selection box, and crosshair marker in one CGContext pass.
    nonisolated static func renderObservationImage(
        _ frame: CGImage,
        secureRects: [CGRect],
        bounds: CGRect,
        selectionRect: CGRect? = nil,
        pointerMarker: CGPoint? = nil,
        maxLongEdge: CGFloat? = nil
    ) -> CGImage {
        let srcWidth = CGFloat(frame.width)
        let srcHeight = CGFloat(frame.height)
        guard srcWidth > 0, srcHeight > 0 else { return frame }

        let targetSize: CGSize
        if let maxLongEdge, maxLongEdge > 0, max(srcWidth, srcHeight) > maxLongEdge {
            let ratio = maxLongEdge / max(srcWidth, srcHeight)
            targetSize = CGSize(
                width: max(1, (srcWidth * ratio).rounded()),
                height: max(1, (srcHeight * ratio).rounded())
            )
        } else {
            targetSize = CGSize(width: srcWidth, height: srcHeight)
        }
        let needsScale = targetSize.width != srcWidth || targetSize.height != srcHeight

        let mappedSecure: [CGRect] = (bounds.width > 0 && bounds.height > 0) ? secureRects.compactMap { rect in
            let clipped = rect.intersection(bounds)
            guard !clipped.isNull, !clipped.isEmpty else { return nil }
            let sx = targetSize.width / bounds.width
            let sy = targetSize.height / bounds.height
            let x = (clipped.minX - bounds.minX) * sx
            // CoreGraphics origin is bottom-left while Quartz display coordinates are top-left.
            let y = targetSize.height - (clipped.maxY - bounds.minY) * sy
            return CGRect(x: x, y: y, width: clipped.width * sx, height: clipped.height * sy).insetBy(dx: -2, dy: -2)
        } : []

        let validSelection: CGRect? = selectionRect.flatMap { rect in
            guard rect.width > 0, rect.height > 0,
                  rect.minX.isFinite, rect.minY.isFinite, rect.width.isFinite, rect.height.isFinite else { return nil }
            let clipped = rect.intersection(CGRect(x: 0, y: 0, width: 999, height: 999))
            return clipped.isNull || clipped.isEmpty ? nil : clipped
        }

        let validPointer: CGPoint? = pointerMarker.flatMap { point in
            guard point.x.isFinite, point.y.isFinite,
                  (0...999).contains(point.x), (0...999).contains(point.y) else { return nil }
            return point
        }

        guard needsScale || !mappedSecure.isEmpty || validSelection != nil || validPointer != nil,
              let colorSpace = frame.colorSpace ?? CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(
                  data: nil,
                  width: Int(targetSize.width),
                  height: Int(targetSize.height),
                  bitsPerComponent: 8,
                  bytesPerRow: 0,
                  space: colorSpace,
                  bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
              ) else {
            return frame
        }

        context.interpolationQuality = needsScale ? .medium : .default
        context.draw(frame, in: CGRect(origin: .zero, size: targetSize))

        if !mappedSecure.isEmpty {
            context.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: 1))
            for rect in mappedSecure { context.fill(rect) }
        }

        if let sel = validSelection {
            let x = sel.minX / 1000 * targetSize.width
            let w = max(6, sel.width / 1000 * targetSize.width)
            let h = max(6, sel.height / 1000 * targetSize.height)
            let y = targetSize.height - (sel.minY / 1000 * targetSize.height) - h
            let box = CGRect(x: x, y: y, width: w, height: h)
            let radius = min(6, min(w, h) * 0.18)
            let path = CGPath(roundedRect: box, cornerWidth: radius, cornerHeight: radius, transform: nil)
            context.saveGState()
            context.setFillColor(CGColor(red: 0.12, green: 0.56, blue: 1.0, alpha: 0.10))
            context.addPath(path)
            context.fillPath()
            context.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.9))
            context.setLineWidth(4.0)
            context.addPath(path)
            context.strokePath()
            context.setStrokeColor(CGColor(red: 0.10, green: 0.54, blue: 1.0, alpha: 0.95))
            context.setLineWidth(2.0)
            context.addPath(path)
            context.strokePath()
            context.restoreGState()
        }

        if let point = validPointer {
            let cx = point.x / 1000 * targetSize.width
            let cy = targetSize.height - point.y / 1000 * targetSize.height
            let arm = max(12, min(28, min(targetSize.width, targetSize.height) * 0.025))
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
        }

        return context.makeImage() ?? frame
    }

    /// Draws a red crosshair on a copy of the frame sent to vision models so misses can self-calibrate next turn.
    nonisolated static func annotatePointerMarker(in jpeg: Data, at point: CGPoint) -> Data {
        guard point.x.isFinite, point.y.isFinite,
              (0...999).contains(point.x), (0...999).contains(point.y),
              let source = CGImageSourceCreateWithData(jpeg as CFData, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return jpeg }
        let rendered = renderObservationImage(image, secureRects: [], bounds: .zero, pointerMarker: point)
        return (try? encodeJPEG(rendered, quality: 0.72)) ?? jpeg
    }

    /// Blacks out password field bounds locally before JPEG encoding (informed by Freefall SecureFieldMask).
    nonisolated static func maskSecureFields(in image: CGImage, secureRects: [CGRect], displayBounds: CGRect) -> CGImage {
        renderObservationImage(image, secureRects: secureRects, bounds: displayBounds)
    }

    func target(for action: GlideStep.Action, accessibility: GlideAccessibility) async throws -> GlideTarget {
        let latest = try current(checkSecureInput: true)
        guard let window, let observation else { throw GlideError.changed }
        switch action {
        case .press(let id), .fill(let id, _):
            do {
                return try accessibility.target(for: id, in: window)
            } catch GlideError.changed {
                let rebound = try await accessibility.reResolve(id: id, in: window, appName: frontAppName)
                Self.logger.notice("targetReResolved stage=\(action.logName, privacy: .public) pid=\(rebound.pid) role=\"\(Self.sanitizeLogField(rebound.role), privacy: .public)\" label=\"\(Self.sanitizeLogField(rebound.label), privacy: .public)\"")
                return rebound
            }
        default:
            let resolved = try GlideInput.target(action, in: window)
            if resolved.requiresReview, let point = action.start, !Self.matches(observation, latest, at: point) {
                Self.logger.notice("targetChanged stage=\(action.logName, privacy: .public) reason=reviewDrift pid=\(resolved.pid)")
                throw GlideError.changed
            }
            guard Self.matchesCapturedFocus(action: action, captured: focusedIdentity, current: resolved.identity) else {
                Self.logger.notice("targetChanged stage=\(action.logName, privacy: .public) reason=focus pid=\(resolved.pid)")
                throw GlideError.changed
            }
            return resolved
        }
    }

    nonisolated static func hasVisibleFrameChange(
        before: CGImage?,
        after: CGImage?,
        threshold: Int = 6,
        minChangedCells: Int = 4
    ) -> Bool {
        guard let before, let after,
              var beforeGrid = GlideFrameGate.grid(of: before),
              let afterGrid = GlideFrameGate.grid(of: after) else { return true }
        var gate = GlideFrameGate(threshold: threshold)
        _ = gate.hasChanged(beforeGrid)
        beforeGrid.removeAll(keepingCapacity: false)
        return gate.hasChanged(afterGrid, minChangedCells: minChangedCells)
    }

    /// Detects visible change beyond an input's own area, such as live results, ignoring the typed text, caret and focus ring.
    nonisolated static func hasFrameChange(
        before: CGImage,
        after: CGImage,
        outside field: CGRect,
        threshold: Int = 24,
        minChangedCells: Int = 48
    ) -> Bool {
        guard let beforeGrid = GlideFrameGate.grid(of: before),
              let afterGrid = GlideFrameGate.grid(of: after) else { return false }
        let cellWidth = 1000 / CGFloat(GlideFrameGate.cols)
        let cellHeight = 1000 / CGFloat(GlideFrameGate.rows)
        let excluded = field.insetBy(dx: -2 * cellWidth, dy: -2 * cellHeight)
        var changedCount = 0
        for row in 0..<GlideFrameGate.rows {
            let y = CGFloat(row) * cellHeight
            for col in 0..<GlideFrameGate.cols {
                let cellRect = CGRect(x: CGFloat(col) * cellWidth, y: y, width: cellWidth, height: cellHeight)
                if excluded.intersects(cellRect) { continue }
                let index = row * GlideFrameGate.cols + col
                if abs(Int(afterGrid[index]) - Int(beforeGrid[index])) > threshold {
                    changedCount += 1
                    if changedCount >= minChangedCells { return true }
                }
            }
        }
        return false
    }

    private func waitForChange(outside field: CGRect, from before: CGImage) async throws -> Bool {
        for _ in 0..<8 {
            try await Task.sleep(for: .milliseconds(60))
            if let latest = try? frames.latest(),
               Self.hasFrameChange(before: before, after: latest, outside: field) {
                return true
            }
        }
        return false
    }

    nonisolated static func didBackgroundClickTakeEffect(
        observation: CGImage?,
        before: CGImage?,
        after: CGImage?,
        at point: CGPoint?,
        stateChanged: Bool,
        windowButton: GlideWindowButton?,
        windowActionConfirmed: Bool
    ) -> Bool {
        if windowButton != nil {
            return windowActionConfirmed
        }
        if stateChanged {
            return true
        }
        guard let before, let after else { return false }
        if let point, Self.hasSubstantialLocalChange(before, after, at: point) {
            return true
        }
        // If the window already had ambient motion before clicking (video, timer, spinner, live log),
        // whole-frame pixel diffs cannot distinguish our click from ongoing animation.
        if let observation, Self.hasVisibleFrameChange(before: observation, after: before, minChangedCells: 4) {
            return false
        }
        return Self.hasVisibleFrameChange(before: before, after: after, threshold: 32, minChangedCells: 24)
    }

    nonisolated private static func sanitizeLogField(_ value: String) -> String {
        let cleaned = value
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "\r", with: " ")
            .replacingOccurrences(of: "\"", with: "'")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return String(cleaned.prefix(48))
    }

    private func logStep(
        action: GlideStep.Action,
        target: GlideTarget,
        point: CGPoint?,
        fgFallback: Bool,
        bgCheck: String
    ) {
        let coords = point.map { "(\(Int($0.x.rounded())),\(Int($0.y.rounded())))" } ?? "none"
        Self.logger.notice("step action=\(action.logName, privacy: .public) pid=\(target.pid) app=\"\(Self.sanitizeLogField(self.frontAppName), privacy: .public)\" role=\"\(Self.sanitizeLogField(target.role), privacy: .public)\" label=\"\(Self.sanitizeLogField(target.label), privacy: .public)\" point=\(coords, privacy: .public) fgFallback=\(fgFallback ? "true" : "false", privacy: .public) bgCheck=\(bgCheck, privacy: .public)")
    }

    nonisolated static func shouldAttemptForegroundFallback(action: GlideStep.Action, target: GlideTarget) -> Bool {
        if target.requiresReview { return false }
        if case .key(let key) = action,
           GlideStep.destructiveKeys.contains(key) || key == .enter || key == .space {
            return false
        }
        return !GlideStep.isHighImpact(action: action, target: target)
    }

    @discardableResult
    func perform(_ action: GlideStep.Action, accessibility: GlideAccessibility,
                 replacing previous: GlideSearchEntry? = nil) async throws -> GlideTarget {
        try Task.checkCancellation()
        guard let window else { throw GlideError.changed }
        let resolved = try await target(for: action, accessibility: accessibility)
        if let previous {
            switch action {
            case .type(let text), .fill(_, let text):
                try await GlideInput.replaceSearch(previous, with: text, target: resolved, in: window)
                logStep(action: action, target: resolved, point: nil, fgFallback: false, bgCheck: "replace")
                return resolved
            default: throw GlideError.invalidStep
            }
        }
        let canForegroundFallback = Self.shouldAttemptForegroundFallback(action: action, target: resolved)
        var didForegroundFallback = false
        var bgCheck = "n/a"
        var loggedPoint = action.start
        switch action {
        case .press(let id):
            let beforeFrame = try? frames.latest()
            let beforeState = accessibility.controlState(for: id)
            let fallbackPoint = accessibility.latest?.element(id: id)?.info.center
            loggedPoint = fallbackPoint
            let fallbackAction = fallbackPoint.map { GlideStep.Action.click($0, count: 1) }
            if requiresForegroundDelivery && canForegroundFallback {
                let didAXPress = try await accessibility.press(id: id, in: window, allowBackgroundClickFallback: false)
                if !didAXPress, let fallbackAction {
                    didForegroundFallback = true
                    try await GlideInput.postForegroundFallback(fallbackAction, in: window, windowElement: windowElement)
                }
                bgCheck = didAXPress ? "ax" : "forcedFg"
            } else {
                let didAXPress = try await accessibility.press(id: id, in: window, allowBackgroundClickFallback: true)
                let needsVerification = !didAXPress || resolved.windowButton != nil
                if !needsVerification {
                    bgCheck = "ax"
                } else if let fallbackAction {
                    let confirmedBefore: Bool
                    if let button = resolved.windowButton {
                        confirmedBefore = try await Self.waitForWindowAction(
                            sleep: { try await Task.sleep(for: $0) },
                            check: { self.windowActionConfirmed(button) }
                        )
                        if confirmedBefore {
                            bgCheck = "btn"
                            logStep(action: action, target: resolved, point: loggedPoint, fgFallback: false, bgCheck: bgCheck)
                            return resolved
                        }
                    } else {
                        try await Task.sleep(for: .milliseconds(120))
                        confirmedBefore = false
                    }
                    let afterFrame = try? frames.latest()
                    let afterState = accessibility.controlState(for: id)
                    let stateChanged = GlideAccessibility.ControlState.hasMeaningfulChange(
                        from: beforeState,
                        to: afterState,
                        role: resolved.role
                    )
                    if !Self.didBackgroundClickTakeEffect(
                        observation: observation,
                        before: beforeFrame,
                        after: afterFrame,
                        at: fallbackPoint,
                        stateChanged: stateChanged,
                        windowButton: resolved.windowButton,
                        windowActionConfirmed: confirmedBefore
                    ) {
                        if canForegroundFallback {
                            bgCheck = "fallback"
                            didForegroundFallback = true
                            try await GlideInput.postForegroundFallback(fallbackAction, in: window, windowElement: windowElement)
                            try await Task.sleep(for: .milliseconds(120))
                            let confirmedAfter = resolved.windowButton.map { windowActionConfirmed($0) } ?? false
                            let postFrame = try? frames.latest()
                            let postState = accessibility.controlState(for: id)
                            let postStateChanged = GlideAccessibility.ControlState.hasMeaningfulChange(
                                from: beforeState,
                                to: postState,
                                role: resolved.role
                            )
                            if Self.didBackgroundClickTakeEffect(
                                observation: observation,
                                before: beforeFrame,
                                after: postFrame,
                                at: fallbackPoint,
                                stateChanged: postStateChanged,
                                windowButton: resolved.windowButton,
                                windowActionConfirmed: confirmedAfter
                            ) {
                                requiresForegroundDelivery = true
                            }
                        } else {
                            bgCheck = "fgBlocked"
                        }
                    } else {
                        bgCheck = stateChanged ? "state" : "pixels"
                    }
                }
            }
        case .fill(let id, let text):
            loggedPoint = accessibility.latest?.element(id: id)?.info.center
            let liveField = accessibility.liveResultsFrame(id: id)
            let beforeFrame = try? frames.latest()
            try await accessibility.fill(id: id, text: text, in: window)
            if let liveField, let beforeFrame {
                let reacted = try await waitForChange(outside: liveField, from: beforeFrame)
                if !reacted {
                    bgCheck = "retype"
                    let typed = try await accessibility.retype(
                        id: id,
                        text: text,
                        in: window,
                        foreground: false,
                        windowElement: windowElement
                    )
                    if !typed {
                        didForegroundFallback = true
                        _ = try await accessibility.retype(
                            id: id,
                            text: text,
                            in: window,
                            foreground: true,
                            windowElement: windowElement
                        )
                    }
                }
            }
        case .click(let point, let count):
            if requiresForegroundDelivery && canForegroundFallback {
                didForegroundFallback = true
                bgCheck = "forcedFg"
                try await GlideInput.postForegroundFallback(action, in: window, windowElement: windowElement)
            } else {
                let beforeFrame = try? frames.latest()
                let beforeLabel = resolved.label
                let didAXPress = count == 1 && GlideInput.tryAccessibilityPress(at: point, in: window)
                if !didAXPress {
                    try await GlideInput.post(action, in: window)
                }
                if beforeFrame != nil || resolved.windowButton != nil {
                    try await Task.sleep(for: .milliseconds(120))
                    let confirmedBefore = resolved.windowButton.map { windowActionConfirmed($0) } ?? false
                    if resolved.windowButton != nil && confirmedBefore {
                        bgCheck = "btn"
                        logStep(action: action, target: resolved, point: loggedPoint, fgFallback: false, bgCheck: bgCheck)
                        return resolved
                    }
                    let afterFrame = try? frames.latest()
                    let afterLabel = (try? GlideInput.target(action, in: window))?.label
                    let stateChanged = !beforeLabel.isEmpty
                        && afterLabel != nil
                        && !afterLabel!.isEmpty
                        && afterLabel != beforeLabel
                    if !Self.didBackgroundClickTakeEffect(
                        observation: observation,
                        before: beforeFrame,
                        after: afterFrame,
                        at: point,
                        stateChanged: stateChanged,
                        windowButton: resolved.windowButton,
                        windowActionConfirmed: confirmedBefore
                    ) {
                        if canForegroundFallback {
                            bgCheck = "fallback"
                            didForegroundFallback = true
                            try await GlideInput.postForegroundFallback(action, in: window, windowElement: windowElement)
                            try await Task.sleep(for: .milliseconds(120))
                            let confirmedAfter = resolved.windowButton.map { windowActionConfirmed($0) } ?? false
                            let postFrame = try? frames.latest()
                            let postLabel = (try? GlideInput.target(action, in: window))?.label
                            let postStateChanged = !beforeLabel.isEmpty
                                && postLabel != nil
                                && !postLabel!.isEmpty
                                && postLabel != beforeLabel
                            if Self.didBackgroundClickTakeEffect(
                                observation: observation,
                                before: beforeFrame,
                                after: postFrame,
                                at: point,
                                stateChanged: postStateChanged,
                                windowButton: resolved.windowButton,
                                windowActionConfirmed: confirmedAfter
                            ) {
                                requiresForegroundDelivery = true
                            }
                        } else {
                            bgCheck = "fgBlocked"
                        }
                    } else {
                        bgCheck = stateChanged ? "state" : "pixels"
                    }
                } else if didAXPress {
                    bgCheck = "ax"
                }
            }
        case .key:
            if requiresForegroundDelivery && canForegroundFallback {
                didForegroundFallback = true
                bgCheck = "forcedFg"
                try await GlideInput.postForegroundFallback(action, in: window, windowElement: windowElement)
            } else {
                let beforeFrame = try? frames.latest()
                try await GlideInput.post(action, in: window)
                if beforeFrame != nil {
                    try await Task.sleep(for: .milliseconds(120))
                    let afterFrame = try? frames.latest()
                    if !Self.hasVisibleFrameChange(before: beforeFrame, after: afterFrame) {
                        if canForegroundFallback {
                            bgCheck = "fallback"
                            didForegroundFallback = true
                            try await GlideInput.postForegroundFallback(action, in: window, windowElement: windowElement)
                            try await Task.sleep(for: .milliseconds(120))
                            if Self.hasVisibleFrameChange(before: beforeFrame, after: try? frames.latest()) {
                                requiresForegroundDelivery = true
                            }
                        } else {
                            bgCheck = "fgBlocked"
                        }
                    } else {
                        bgCheck = "pixels"
                    }
                }
            }
        default:
            try await GlideInput.post(action, in: window)
        }
        logStep(action: action, target: resolved, point: loggedPoint, fgFallback: didForegroundFallback, bgCheck: bgCheck)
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

    nonisolated private static func patchMeanAbsDiff(_ previous: CGImage, _ current: CGImage, at point: CGPoint) -> Int? {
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
        guard let a = patch(previous), let b = patch(current) else { return nil }
        return zip(a, b).reduce(0) { $0 + abs(Int($1.0) - Int($1.1)) }
    }

    /// Higher local threshold for background-click verification so hover tints or focus rings do not skip foreground fallback.
    nonisolated static func hasSubstantialLocalChange(_ previous: CGImage, _ current: CGImage, at point: CGPoint, minMeanDiff: Int = 36) -> Bool {
        guard previous !== current, let total = patchMeanAbsDiff(previous, current, at: point) else { return false }
        return total >= 64 * minMeanDiff
    }

    // A dialog or a page transition can replace a target while the model is responding.
    nonisolated static func matches(_ previous: CGImage, _ current: CGImage, at point: CGPoint) -> Bool {
        guard previous !== current else { return true }
        guard let total = patchMeanAbsDiff(previous, current, at: point) else { return false }
        return total < 64 * 12
    }
}
