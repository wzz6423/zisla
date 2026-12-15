import AppKit
import AVFoundation
import Combine
import CoreMedia
import CoreVideo
import CoreImage
import ScreenCaptureKit
import ZislaCore
import ZislaKit

@MainActor
final class ScreenRecordingNativeCapture: ScreenRecordingCaptureSession {
    private let configuration: RecordingCaptureConfiguration
    private let directory: URL
    private let onFailure: @Sendable (Error) -> Void
    private var streams: [SCStream] = []
    private var runningStreams: [SCStream] = []
    private var bridge: ScreenRecordingCaptureBridge?
    private var hardware: ScreenRecordingCaptureHardware?
    private var camera: (any ScreenRecordingCameraPreviewSession)?
    private var writer: ScreenRecordingCaptureWriter?
    private var files: ScreenRecordingCaptureFiles?
    private var pointer: ScreenRecordingCapturePointer?
    private var startTask: Task<Double, Error>?
    private var stopTask: Task<ScreenRecordingResult, Error>?
    private var cancelTask: Task<Error?, Never>?
    private var cancelled = false
    private var width = 0
    private var height = 0
    private var onMonitoringFailure: @Sendable (Error) -> Void = { _ in }
    private var displayStream: SCStream?
    private var captureDisplayID: CGDirectDisplayID?
    private var exceptedWindowIDs: Set<CGWindowID> = []
    private var islandWindowObserver: AnyCancellable?
    private var filterUpdateTask: Task<Void, Never>?
    private var filterUpdatePending = false

    init(configuration: RecordingCaptureConfiguration, directory: URL, onFailure: @escaping @Sendable (Error) -> Void) {
        self.configuration = configuration
        self.directory = directory
        self.onFailure = onFailure
    }

    static func sources() async throws -> [RecordingCaptureSource] {
        guard CGPreflightScreenCaptureAccess() else { throw ScreenRecordingCaptureError.permission(.screen) }
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false)
        let windowAlphas = (CGWindowListCopyWindowInfo(.optionAll, kCGNullWindowID) as? [[String: Any]])?
            .reduce(into: [CGWindowID: Double]()) { alphas, window in
                if let identifier = (window[kCGWindowNumber as String] as? NSNumber)?.uint32Value,
                   let alpha = (window[kCGWindowAlpha as String] as? NSNumber)?.doubleValue {
                    alphas[identifier] = alpha
                }
            }
        return content.displays.map { display in
            let screen = NSScreen.screens.first { ScreenshotCaptureService.displayID(for: $0) == display.displayID }
            return RecordingCaptureSource(id: display.displayID,
                                          name: screen?.localizedName ?? AppLocalization.text("显示器"),
                                          mode: .display, frame: recordRect(display.frame))
        } + content.windows.sorted { first, second in
            first.title?.isEmpty == false && second.title?.isEmpty != false
        }.compactMap { window in
            let processIdentifier = window.owningApplication?.processID
            let applicationPolicy = processIdentifier.flatMap { NSRunningApplication(processIdentifier: $0) }?.activationPolicy
            guard includesWindow(frame: window.frame, layer: window.windowLayer,
                                 processIdentifier: processIdentifier, isRegularApplication: applicationPolicy == .regular,
                                 isOnScreen: window.isOnScreen, isActive: window.isActive,
                                 alpha: windowAlphas?[window.windowID]) else { return nil }
            let application = window.owningApplication?.applicationName ?? AppLocalization.text("窗口")
            let name = window.title.flatMap { $0.isEmpty ? nil : $0 }.map { "\(application) — \($0)" } ?? application
            return RecordingCaptureSource(id: window.windowID, name: name, mode: .window, frame: recordRect(window.frame))
        }
    }

    nonisolated static func includesWindow(frame: CGRect, layer: Int, processIdentifier: pid_t?, isRegularApplication: Bool,
                                           isOnScreen: Bool, isActive: Bool, alpha: Double?) -> Bool {
        isRegularApplication && layer == 0 && frame.width > 1 && frame.height > 1 && processIdentifier != getpid()
            && (isOnScreen || isActive) && (alpha ?? 1) > 0.01
    }

    static func devices() -> ScreenRecordingDeviceCatalog {
        ScreenRecordingDeviceCatalog(cameras: devices(for: .video).map { RecordingDevice(id: $0.uniqueID, name: $0.localizedName) },
                                     microphones: devices(for: .audio).map { RecordingDevice(id: $0.uniqueID, name: $0.localizedName) })
    }

    nonisolated static func requestAccess(for mediaType: AVMediaType) async -> Bool {
        switch AVCaptureDevice.authorizationStatus(for: mediaType) {
        case .authorized: return true
        case .notDetermined:
            return await withCheckedContinuation { continuation in
                AVCaptureDevice.requestAccess(for: mediaType) { continuation.resume(returning: $0) }
            }
        case .denied, .restricted: return false
        @unknown default: return false
        }
    }

    func useCameraPreview(_ preview: any ScreenRecordingCameraPreviewSession) {
        camera = preview
    }

    func setMicrophoneMonitoring(_ enabled: Bool) { writer?.setMicrophoneMonitoring(enabled) }
    func setMonitoringFailureHandler(_ handler: @escaping @Sendable (Error) -> Void) { onMonitoringFailure = handler }

    func start() async throws -> Double {
        guard !cancelled else { throw CancellationError() }
        guard startTask == nil, writer == nil else { throw ScreenRecordingCaptureError.alreadyRecording }
        let task = Task { try await self.prepareAndStart() }
        startTask = task
        do {
            let epoch = try await task.value
            startTask = nil
            return epoch
        } catch {
            startTask = nil
            throw error
        }
    }

    func setPaused(_ paused: Bool, atHostTime time: Double) async {
        guard !cancelled, stopTask == nil else { return }
        pointer?.setPaused(paused, at: time)
        await writer?.setPaused(paused, at: time)
    }

    func stop(atHostTime time: Double) async throws -> ScreenRecordingResult {
        if let task = stopTask { return try await task.value }
        guard !cancelled, let writer, let files else { throw ScreenRecordingCaptureError.notRecording }
        let pointers = pointer?.stop(at: time) ?? []
        pointer = nil
        let task = Task {
            await writer.seal(at: time)
            if let failure = await self.stopInputs() { throw failure }
            try self.requireActive()
            let duration = try await writer.finish()
            try self.requireActive()
            let result = try await ScreenRecordingCaptureMedia.finalizedResult(
                ScreenRecordingResult(videoFile: files.screenName,
                                      cameraFile: self.configuration.camera ? files.cameraName : nil,
                                      microphoneFile: self.configuration.microphone ? files.microphoneName : nil,
                                      duration: duration, width: self.width, height: self.height, pointers: pointers,
                                      rawCameraFile: self.configuration.camera && self.configuration.portraitEffects.isEnabled ? files.rawCameraName : nil,
                                      rawMicrophoneFile: self.configuration.microphone && self.configuration.voiceEffects.isEnabled ? files.rawMicrophoneName : nil,
                                      portraitEffects: self.configuration.camera && self.configuration.portraitEffects.isEnabled ? self.configuration.portraitEffects : nil,
                                      voiceEffects: self.configuration.microphone && self.configuration.voiceEffects.isEnabled ? self.configuration.voiceEffects : nil),
                videoURL: files.url(for: files.screenName)
            )
            try self.requireActive()
            var names = [files.screenName]
            if self.configuration.microphone { names.append(files.microphoneName) }
            if self.configuration.camera { names.append(files.cameraName) }
            if self.configuration.camera && self.configuration.portraitEffects.isEnabled { names.append(files.rawCameraName) }
            if self.configuration.microphone && self.configuration.voiceEffects.isEnabled { names.append(files.rawMicrophoneName) }
            do { try files.publish(names) } catch { throw ScreenRecordingCaptureError.saveFailed(error.localizedDescription) }
            self.writer = nil
            self.bridge = nil
            self.hardware = nil
            self.camera = nil
            return result
        }
        stopTask = task
        return try await task.value
    }

    func cancel() async -> Error? {
        if let task = cancelTask { return await task.value }
        cancelled = true
        startTask?.cancel()
        stopTask?.cancel()
        _ = pointer?.stop(at: CMClockGetTime(CMClockGetHostTimeClock()).seconds)
        pointer = nil
        let task = Task {
            self.bridge?.deactivate()
            await self.writer?.cancel()
            if let task = self.startTask { _ = await task.result }
            if let task = self.stopTask { _ = await task.result }
            let inputError = await self.stopInputs()
            await self.writer?.cancel()
            let fileError = self.files?.discard()
            self.writer = nil
            self.bridge = nil
            self.hardware = nil
            self.camera = nil
            self.files = nil
            return fileError ?? inputError
        }
        cancelTask = task
        return await task.value
    }

    private func prepareAndStart() async throws -> Double {
        let content = try await SCShareableContent.excludingDesktopWindows(
            false,
            onScreenWindowsOnly: configuration.mode != .window && !configuration.includesIsland && configuration.teleprompterWindowID == nil
        )
        try requireActive()
        let filter: SCContentFilter
        let captureFrame: CGRect
        let sourceRect: CGRect?
        let systemAudioDisplay: SCDisplay?
        switch configuration.mode {
        case .display, .region:
            guard let display = content.displays.first(where: { $0.displayID == configuration.sourceID }) else {
                throw ScreenRecordingCaptureError.invalidSource
            }
            let built = try displayFilter(for: display, content: content)
            filter = built.filter
            exceptedWindowIDs = built.exceptedWindowIDs
            captureDisplayID = display.displayID
            if configuration.mode == .region {
                guard let region = configuration.region else { throw ScreenRecordingCaptureError.invalidRegion }
                captureFrame = try ScreenRecordingCaptureGeometry.region(region, in: display.frame)
                sourceRect = CGRect(x: region.x, y: region.y, width: region.width, height: region.height)
            } else { captureFrame = display.frame; sourceRect = nil }
            systemAudioDisplay = nil
        case .window:
            guard let window = content.windows.first(where: { $0.windowID == configuration.sourceID }) else {
                throw ScreenRecordingCaptureError.invalidSource
            }
            filter = SCContentFilter(desktopIndependentWindow: window)
            captureFrame = window.frame
            sourceRect = nil
            exceptedWindowIDs = []
            captureDisplayID = nil
            systemAudioDisplay = configuration.systemAudio ? content.displays.max(by: {
                $0.frame.intersection(window.frame).size.area < $1.frame.intersection(window.frame).size.area
            }) : nil
            if configuration.systemAudio, systemAudioDisplay == nil { throw ScreenRecordingCaptureError.invalidSource }
        }
        let size = sourceRect?.size ?? filter.contentRect.size
        let dimensions = try ScreenRecordingCaptureGeometry.pixelDimensions(size: size, scale: CGFloat(filter.pointPixelScale))
        width = dimensions.width
        height = dimensions.height
        let files = try ScreenRecordingCaptureFiles(directory: directory)
        self.files = files
        let writer = ScreenRecordingCaptureWriter(files: files, configuration: configuration, width: width, height: height,
                                                  onFailure: onFailure, onMonitoringFailure: onMonitoringFailure)
        self.writer = writer
        let bridge = ScreenRecordingCaptureBridge(writer: writer, onFailure: onFailure)
        self.bridge = bridge

        let streamConfiguration = Self.streamConfiguration(width: width, height: height, frameRate: configuration.frameRate,
                                                           includeHDR: configuration.preservesHDR)
        streamConfiguration.capturesAudio = configuration.systemAudio && systemAudioDisplay == nil
        if let sourceRect { streamConfiguration.sourceRect = sourceRect }
        let stream = SCStream(filter: filter, configuration: streamConfiguration, delegate: bridge)
        displayStream = configuration.mode == .window ? nil : stream
        try stream.addStreamOutput(bridge, type: .screen, sampleHandlerQueue: bridge.sampleQueue)
        if streamConfiguration.capturesAudio {
            try stream.addStreamOutput(bridge, type: .audio, sampleHandlerQueue: bridge.sampleQueue)
        }
        streams.append(stream)
        if let display = systemAudioDisplay {
            let audioConfiguration = Self.streamConfiguration(width: 2, height: 2, frameRate: 1)
            audioConfiguration.capturesAudio = true
            let audioFilter = SCContentFilter(display: display, excludingApplications: [], exceptingWindows: [])
            let audioStream = SCStream(filter: audioFilter, configuration: audioConfiguration, delegate: bridge)
            try audioStream.addStreamOutput(bridge, type: .audio, sampleHandlerQueue: bridge.sampleQueue)
            streams.append(audioStream)
        }
        camera?.attach(to: bridge)
        if configuration.microphone {
            let hardware = ScreenRecordingCaptureHardware(configuration: configuration, bridge: bridge)
            self.hardware = hardware
            try await hardware.start()
            try requireActive()
        }
        for stream in streams {
            try requireActive()
            try await stream.startCapture()
            runningStreams.append(stream)
            try requireActive()
        }
        if configuration.mode != .window && configuration.includesIsland {
            startObservingDynamicIslandWindows()
            if !Self.exceptedWindowIDs(configuration: configuration, windows: NSApp.windows).isSubset(of: exceptedWindowIDs) {
                scheduleIslandFilterUpdate()
            }
        }
        let epoch = try await writer.waitForFirstFrame()
        try requireActive()
        let pointer = ScreenRecordingCapturePointer(frame: captureFrame, windowID: configuration.mode == .window ? configuration.sourceID : nil,
                                                    frameRate: configuration.frameRate)
        self.pointer = pointer
        pointer.start(at: epoch)
        return epoch
    }

    private func requireActive() throws {
        try Task.checkCancellation()
        guard !cancelled else { throw CancellationError() }
    }

    private func stopInputs() async -> Error? {
        islandWindowObserver = nil
        filterUpdatePending = false
        filterUpdateTask?.cancel()
        filterUpdateTask = nil
        displayStream = nil
        captureDisplayID = nil
        exceptedWindowIDs.removeAll()
        bridge?.deactivate()
        let inputs = runningStreams
        runningStreams.removeAll()
        streams.removeAll()
        var error: Error?
        for stream in inputs {
            do { try await stream.stopCapture() } catch let failure { error = failure }
        }
        await hardware?.stop()
        await camera?.stop()
        return error
    }

    static func exceptedWindowIDs(configuration: RecordingCaptureConfiguration, windows: [NSWindow]) -> Set<CGWindowID> {
        guard configuration.mode != .window else { return [] }
        return Set(windows.compactMap { window in
            guard window.windowNumber > 0 else { return nil }
            let identifier = CGWindowID(window.windowNumber)
            if configuration.includesIsland, (window as? IslandPanel)?.isDynamicIsland == true { return identifier }
            if window is ScreenRecordingTeleprompterPanel, identifier == configuration.teleprompterWindowID { return identifier }
            return nil
        })
    }

    static func validateDisplayFilter(hasHostApplication: Bool, teleprompterWindowID: CGWindowID?,
                                      exceptedWindowIDs: Set<CGWindowID>) throws {
        guard hasHostApplication else { throw ScreenRecordingCaptureError.invalidSource }
        if let teleprompterWindowID, !exceptedWindowIDs.contains(teleprompterWindowID) {
            throw ScreenRecordingCaptureError.invalidSource
        }
    }

    private func displayFilter(
        for display: SCDisplay,
        content: SCShareableContent
    ) throws -> (filter: SCContentFilter, exceptedWindowIDs: Set<CGWindowID>) {
        let excludedApplications = content.applications.filter { $0.processID == getpid() }
        let targetIDs = Self.exceptedWindowIDs(configuration: configuration, windows: NSApp.windows)
        let exceptingWindows = targetIDs.isEmpty
            ? []
            : content.windows.filter { targetIDs.contains($0.windowID) }
        let identifiers = Set(exceptingWindows.map(\.windowID))
        try Self.validateDisplayFilter(hasHostApplication: !excludedApplications.isEmpty,
                                       teleprompterWindowID: configuration.teleprompterWindowID,
                                       exceptedWindowIDs: identifiers)
        let filter = SCContentFilter(
            display: display,
            excludingApplications: excludedApplications,
            exceptingWindows: exceptingWindows
        )
        return (filter, identifiers)
    }

    private func startObservingDynamicIslandWindows() {
        islandWindowObserver = NotificationCenter.default.publisher(for: IslandPanel.didOrderFrontNotification)
            .receive(on: RunLoop.main)
            .sink { [weak self] notification in
                guard let self, let panel = notification.object as? IslandPanel,
                      panel.isDynamicIsland, panel.windowNumber > 0 else { return }
                let windowID = CGWindowID(panel.windowNumber)
                guard !self.exceptedWindowIDs.contains(windowID) else { return }
                self.scheduleIslandFilterUpdate()
            }
    }

    private func scheduleIslandFilterUpdate() {
        guard !cancelled, configuration.includesIsland, displayStream != nil, captureDisplayID != nil else { return }
        if filterUpdateTask != nil {
            filterUpdatePending = true
            return
        }
        filterUpdateTask = Task { @MainActor [weak self] in
            guard let self else { return }
            defer { self.filterUpdateTask = nil }
            repeat {
                self.filterUpdatePending = false
                guard !self.cancelled, !Task.isCancelled,
                      let stream = self.displayStream,
                      let displayID = self.captureDisplayID else { return }
                do {
                    let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false)
                    guard !self.cancelled, !Task.isCancelled, self.displayStream === stream,
                          let display = content.displays.first(where: { $0.displayID == displayID }) else { return }
                    let built = try self.displayFilter(for: display, content: content)
                    guard built.exceptedWindowIDs != self.exceptedWindowIDs else { continue }
                    try await stream.updateContentFilter(built.filter)
                    guard !self.cancelled, !Task.isCancelled, self.displayStream === stream else { return }
                    self.exceptedWindowIDs = built.exceptedWindowIDs
                } catch {
                    if Task.isCancelled || self.cancelled { return }
                }
            } while self.filterUpdatePending
        }
    }

    static func streamConfiguration(width: Int, height: Int, frameRate: Int, includeHDR: Bool = false) -> SCStreamConfiguration {
        let value: SCStreamConfiguration
        if #available(macOS 15.0, *), includeHDR && ScreenshotCaptureService.supportsHDRCapture {
            value = SCStreamConfiguration(preset: .captureHDRStreamLocalDisplay)
        } else {
            value = SCStreamConfiguration()
            value.pixelFormat = kCVPixelFormatType_32BGRA
            value.colorSpaceName = CGColorSpace.sRGB
        }
        value.width = width
        value.height = height
        value.minimumFrameInterval = CMTime(value: 1, timescale: Int32(frameRate))
        value.queueDepth = 5
        value.showsCursor = false
        value.captureResolution = .best
        value.ignoreShadowsSingleWindow = true
        value.sampleRate = 48_000
        value.channelCount = 2
        value.excludesCurrentProcessAudio = true
        return value
    }

    nonisolated static func devices(for mediaType: AVMediaType) -> [AVCaptureDevice] {
        let types: [AVCaptureDevice.DeviceType] = mediaType == .audio
            ? [.microphone, .external] : [.builtInWideAngleCamera, .external, .continuityCamera]
        return AVCaptureDevice.DiscoverySession(deviceTypes: types, mediaType: mediaType, position: .unspecified).devices
    }

    private static func recordRect(_ rect: CGRect) -> RecordingRect {
        RecordingRect(x: rect.minX, y: rect.minY, width: rect.width, height: rect.height)
    }
}

enum ScreenRecordingCaptureMedia {
    static func finalizedResult(_ result: ScreenRecordingResult, videoURL: URL) async throws -> ScreenRecordingResult {
        let asset = AVURLAsset(url: videoURL)
        guard let track = try await asset.loadTracks(withMediaType: .video).first else {
            throw ScreenRecordingCaptureError.noScreenFrames
        }
        let end = try await RecordingExportMedia.availableRange(of: track).end.seconds
        withExtendedLifetime(asset) {}
        let duration = min(result.duration, end)
        guard end.isFinite, duration.isFinite, duration > 0 else { throw ScreenRecordingCaptureError.noScreenFrames }
        var finalized = result
        finalized.duration = duration
        finalized.pointers = result.pointers.filter { $0.time <= duration }
        return finalized
    }
}

private extension CGSize {
    var area: CGFloat { width * height }
}

final class ScreenRecordingCaptureBridge: NSObject, SCStreamOutput, SCStreamDelegate,
    AVCaptureAudioDataOutputSampleBufferDelegate, @unchecked Sendable {
    let sampleQueue = DispatchQueue(label: "dev.wzz.zisla.recording.samples", qos: .userInitiated)
    private let writer: ScreenRecordingCaptureWriter
    private let onFailure: @Sendable (Error) -> Void
    private let lock = NSLock()
    private var active = true
    private var hardwareClock: CMClock?

    init(writer: ScreenRecordingCaptureWriter, onFailure: @escaping @Sendable (Error) -> Void) {
        self.writer = writer
        self.onFailure = onFailure
    }

    func setHardwareClock(_ clock: CMClock?) {
        lock.lock()
        hardwareClock = clock
        lock.unlock()
    }

    func deactivate() {
        lock.lock()
        active = false
        lock.unlock()
    }

    func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of type: SCStreamOutputType) {
        if type == .screen {
            guard let attachments = CMSampleBufferGetSampleAttachmentsArray(sampleBuffer, createIfNecessary: false) as? [[SCStreamFrameInfo: Any]],
                  let status = attachments.first?[.status] as? Int, status == SCFrameStatus.complete.rawValue,
                  CMSampleBufferGetImageBuffer(sampleBuffer) != nil else { return }
        }
        guard type == .screen || type == .audio else { return }
        receive(sampleBuffer, kind: type == .screen ? .screen : .systemAudio, clock: nil)
    }

    func stream(_ stream: SCStream, didStopWithError error: Error) {
        lock.lock()
        let active = active
        lock.unlock()
        if active { onFailure(ScreenRecordingCaptureError.captureFailed(error.localizedDescription)) }
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        lock.lock()
        let clock = hardwareClock
        lock.unlock()
        guard let clock else { return }
        receive(sampleBuffer, kind: .microphone, clock: clock)
    }

    func receive(_ sample: CMSampleBuffer, kind: ScreenRecordingSampleKind, clock: CMClock?) {
        lock.lock()
        let active = active
        lock.unlock()
        guard active else { return }
        let timestamp = CMSampleBufferGetPresentationTimeStamp(sample)
        let hostTime = clock.map { CMSyncConvertTime(timestamp, from: $0, to: CMClockGetHostTimeClock()) } ?? timestamp
        writer.receive(ScreenRecordingCaptureSample(buffer: sample, kind: kind, hostTime: hostTime.seconds))
    }

    func reportHardwareFailure(_ error: Error) {
        lock.lock()
        let active = active
        lock.unlock()
        if active { onFailure(error) }
    }
}

final class ScreenRecordingCaptureHardware: @unchecked Sendable {
    private let queue = DispatchQueue(label: "dev.wzz.zisla.recording.devices", qos: .userInitiated)
    private let configuration: RecordingCaptureConfiguration
    private let bridge: ScreenRecordingCaptureBridge
    private let session = AVCaptureSession()
    private var observers: [NSObjectProtocol] = []
    private var cancelled = false

    init(configuration: RecordingCaptureConfiguration, bridge: ScreenRecordingCaptureBridge) {
        self.configuration = configuration
        self.bridge = bridge
    }

    func start() async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            queue.async { [self] in
                do {
                    guard !self.cancelled else { throw CancellationError() }
                    try self.configure()
                    self.session.startRunning()
                    self.bridge.setHardwareClock(self.session.synchronizationClock)
                    guard self.session.isRunning, self.session.synchronizationClock != nil else {
                        throw ScreenRecordingCaptureError.deviceUnavailable
                    }
                    for notification in [AVCaptureSession.runtimeErrorNotification, AVCaptureSession.wasInterruptedNotification] {
                        self.observers.append(NotificationCenter.default.addObserver(forName: notification, object: self.session, queue: nil) { [weak self] _ in
                            self?.bridge.reportHardwareFailure(ScreenRecordingCaptureError.deviceUnavailable)
                        })
                    }
                    continuation.resume()
                } catch { continuation.resume(throwing: error) }
            }
        }
    }

    func stop() async {
        await withCheckedContinuation { continuation in
            queue.async {
                self.cancelled = true
                for observer in self.observers { NotificationCenter.default.removeObserver(observer) }
                self.observers.removeAll()
                if self.session.isRunning { self.session.stopRunning() }
                for output in self.session.outputs {
                    (output as? AVCaptureVideoDataOutput)?.setSampleBufferDelegate(nil, queue: nil)
                    (output as? AVCaptureAudioDataOutput)?.setSampleBufferDelegate(nil, queue: nil)
                    self.session.removeOutput(output)
                }
                for input in self.session.inputs { self.session.removeInput(input) }
                self.bridge.setHardwareClock(nil)
                continuation.resume()
            }
        }
    }

    private func configure() throws {
        session.beginConfiguration()
        defer { session.commitConfiguration() }
        if configuration.microphone {
            try addDevice(mediaType: .audio, identifier: configuration.microphoneID)
            let output = AVCaptureAudioDataOutput()
            output.setSampleBufferDelegate(bridge, queue: bridge.sampleQueue)
            guard session.canAddOutput(output) else { throw ScreenRecordingCaptureError.deviceUnavailable }
            session.addOutput(output)
        }
    }

    private func addDevice(mediaType: AVMediaType, identifier: String?) throws {
        let device: AVCaptureDevice?
        if let identifier { device = ScreenRecordingNativeCapture.devices(for: mediaType).first { $0.uniqueID == identifier } }
        else { device = AVCaptureDevice.default(for: mediaType) }
        guard let device else { throw ScreenRecordingCaptureError.deviceUnavailable }
        let input = try AVCaptureDeviceInput(device: device)
        guard session.canAddInput(input) else { throw ScreenRecordingCaptureError.deviceUnavailable }
        session.addInput(input)
    }
}

nonisolated final class ScreenRecordingCameraCapture: NSObject, ScreenRecordingCameraPreviewSession,
    AVCaptureVideoDataOutputSampleBufferDelegate, @unchecked Sendable {
    let previewSession = AVCaptureSession()
    private let identifier: String?
    private let onFailure: ScreenRecordingCameraFailureHandler
    private let queue = DispatchQueue(label: "dev.wzz.zisla.recording.camera", qos: .userInitiated)
    private let sampleQueue = DispatchQueue(label: "dev.wzz.zisla.recording.camera-samples", qos: .userInitiated)
    private let lock = NSLock()
    private var bridge: ScreenRecordingCaptureBridge?
    private var clock: CMClock?
    private var observers: [NSObjectProtocol] = []
    private let portrait = RecordingPortraitProcessor()
    private let context = CIContext(options: [.cacheIntermediates: false])
    private var portraitEffects = RecordingPortraitEffects()
    private var onFrame: (@MainActor @Sendable (CGImage?) -> Void)?
    private var previewDeliveryPending = false

    init(identifier: String?, onFailure: @escaping ScreenRecordingCameraFailureHandler) {
        self.identifier = identifier
        self.onFailure = onFailure
    }

    func attach(to bridge: ScreenRecordingCaptureBridge) {
        lock.lock()
        self.bridge = bridge
        lock.unlock()
    }

    func setPortraitEffects(_ effects: RecordingPortraitEffects,
                            onFrame: (@MainActor @Sendable (CGImage?) -> Void)?) {
        lock.lock()
        portraitEffects = effects
        self.onFrame = onFrame
        lock.unlock()
    }

    nonisolated func start() async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            queue.async { [self] in
                do {
                    try configure()
                    for notification in [AVCaptureSession.runtimeErrorNotification, AVCaptureSession.wasInterruptedNotification] {
                        observers.append(NotificationCenter.default.addObserver(forName: notification, object: previewSession, queue: nil) { [onFailure] _ in
                            Task { @MainActor in await onFailure(ScreenRecordingCaptureError.deviceUnavailable) }
                        })
                    }
                    previewSession.startRunning()
                    guard previewSession.isRunning, let clock = previewSession.synchronizationClock else {
                        throw ScreenRecordingCaptureError.deviceUnavailable
                    }
                    lock.lock()
                    self.clock = clock
                    lock.unlock()
                    continuation.resume()
                } catch {
                    stopSession()
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    nonisolated func stop() async {
        await withCheckedContinuation { continuation in
            queue.async { [self] in
                stopSession()
                continuation.resume()
            }
        }
    }

    nonisolated func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        lock.lock()
        let bridge = bridge
        let clock = clock
        let effects = portraitEffects
        let frameHandler = onFrame
        let deliver = effects.isEnabled && !previewDeliveryPending && frameHandler != nil
        if deliver { previewDeliveryPending = true }
        lock.unlock()
        if let bridge, let clock { bridge.receive(sampleBuffer, kind: .camera, clock: clock) }
        if deliver, let frameHandler {
            do {
                guard let buffer = sampleBuffer.imageBuffer else { throw ScreenRecordingCaptureError.noCameraFrames }
                let source = CIImage(cvPixelBuffer: buffer)
                let scale = min(1, 640 / max(source.extent.width, source.extent.height))
                let image = try portrait.apply(source.transformed(by: .init(scaleX: scale, y: scale)), effects: effects,
                                               sourceTime: sampleBuffer.presentationTimeStamp.seconds)
                guard let frame = context.createCGImage(image, from: image.extent) else {
                    throw ScreenRecordingCaptureError.writerUnavailable
                }
                Task { @MainActor [self] in
                    frameHandler(frame)
                    completePreviewDelivery()
                }
            } catch {
                completePreviewDelivery()
                Task { @MainActor [onFailure] in await onFailure(error) }
            }
        }
    }

    private func completePreviewDelivery() {
        lock.lock()
        previewDeliveryPending = false
        lock.unlock()
    }

    nonisolated private func configure() throws {
        let device: AVCaptureDevice?
        if let identifier { device = ScreenRecordingNativeCapture.devices(for: .video).first { $0.uniqueID == identifier } }
        else { device = AVCaptureDevice.default(for: .video) }
        guard let device else { throw ScreenRecordingCaptureError.deviceUnavailable }
        let input = try AVCaptureDeviceInput(device: device)
        previewSession.beginConfiguration()
        defer { previewSession.commitConfiguration() }
        guard previewSession.canAddInput(input) else { throw ScreenRecordingCaptureError.deviceUnavailable }
        previewSession.addInput(input)
        let output = AVCaptureVideoDataOutput()
        output.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
        output.alwaysDiscardsLateVideoFrames = true
        output.setSampleBufferDelegate(self, queue: sampleQueue)
        guard previewSession.canAddOutput(output) else { throw ScreenRecordingCaptureError.deviceUnavailable }
        previewSession.addOutput(output)
    }

    nonisolated private func stopSession() {
        lock.lock()
        bridge = nil
        clock = nil
        onFrame = nil
        lock.unlock()
        for observer in observers { NotificationCenter.default.removeObserver(observer) }
        observers.removeAll()
        if previewSession.isRunning { previewSession.stopRunning() }
        for output in previewSession.outputs {
            (output as? AVCaptureVideoDataOutput)?.setSampleBufferDelegate(nil, queue: nil)
            previewSession.removeOutput(output)
        }
        for input in previewSession.inputs { previewSession.removeInput(input) }
    }
}

@MainActor
final class ScreenRecordingCapturePointer {
    private var frame: CGRect
    private let windowID: UInt32?
    private let frameRate: Int
    private var timeline = ScreenRecordingCaptureTimeline()
    private var records: [RecordingPointer] = []
    private var timer: Timer?
    private var monitors: [Any] = []
    private var lastButtons = 0
    private let geometryQueue = DispatchQueue(label: "dev.wzz.zisla.recording.pointer-geometry", qos: .utility)
    private var geometryGeneration = UUID()
    private var geometryPending = false
    private var nextGeometryTime: Double = 0

    init(frame: CGRect, windowID: UInt32?, frameRate: Int) {
        self.frame = frame
        self.windowID = windowID
        self.frameRate = frameRate
    }

    func start(at epoch: Double) {
        geometryGeneration = UUID()
        timeline.begin(at: epoch)
        sample()
        timer = Timer.scheduledTimer(withTimeInterval: 1 / Double(frameRate), repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in self?.sample() }
        }
        let handler: @Sendable (NSEvent) -> Void = { [weak self] event in
            let point = event.cgEvent?.location
            let time = event.timestamp
            let kind: RecordingPointerKind = event.type == .rightMouseDown ? .rightClick : .leftClick
            Task { @MainActor [weak self] in
                if let point { self?.append(point: point, hostTime: time, kind: kind) }
            }
        }
        monitors = Self.installEventMonitors(
            global: { NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown], handler: handler) },
            local: { NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown], handler: { event in
                handler(event)
                return event
            }) }
        )
    }

    static func installEventMonitors(global: () -> Any?, local: () -> Any?) -> [Any] {
        // A local-only monitor cannot observe clicks in the application being recorded.
        guard let global = global() else { return [] }
        var monitors = [global]
        if let local = local() { monitors.append(local) }
        return monitors
    }

    func setPaused(_ paused: Bool, at time: Double) {
        if paused { timeline.pause(at: time) } else { timeline.resume(at: time) }
    }

    func stop(at time: Double) -> [RecordingPointer] {
        geometryGeneration = UUID()
        timer?.invalidate()
        timer = nil
        for monitor in monitors { NSEvent.removeMonitor(monitor) }
        monitors.removeAll()
        let duration = timeline.elapsed(at: time)
        timeline = ScreenRecordingCaptureTimeline()
        let result = records.filter { $0.time <= duration }.sorted { $0.time < $1.time }
        records.removeAll()
        return result
    }

    private func sample() {
        guard timeline.pausedAt == nil else { return }
        let now = CMClockGetTime(CMClockGetHostTimeClock()).seconds
        refreshWindowFrame(at: now)
        let point = WindowPreviewLayout.quartzPoint(for: NSEvent.mouseLocation,
                                                    mainScreenTop: CGDisplayBounds(CGMainDisplayID()).height)
        append(point: point, hostTime: now, kind: .move)
        let buttons = NSEvent.pressedMouseButtons
        if monitors.isEmpty {
            if buttons & 1 != 0, lastButtons & 1 == 0 { append(point: point, hostTime: now, kind: .leftClick) }
            if buttons & 2 != 0, lastButtons & 2 == 0 { append(point: point, hostTime: now, kind: .rightClick) }
        }
        lastButtons = buttons
    }

    private func refreshWindowFrame(at time: Double) {
        guard let windowID, !geometryPending, time >= nextGeometryTime else { return }
        geometryPending = true
        nextGeometryTime = time + 0.25
        let generation = geometryGeneration
        geometryQueue.async { [weak self] in
            let descriptions = CGWindowListCopyWindowInfo([.optionIncludingWindow], windowID) as? [[String: Any]]
            let bounds = descriptions?.first?[kCGWindowBounds as String] as? NSDictionary
            let current = bounds.flatMap { CGRect(dictionaryRepresentation: $0 as CFDictionary) }
            Task { @MainActor [weak self] in
                guard let self, self.geometryGeneration == generation else { return }
                self.geometryPending = false
                if let current { self.frame = current }
            }
        }
    }

    private func append(point: CGPoint, hostTime: Double, kind: RecordingPointerKind) {
        guard let time = timeline.time(for: hostTime), records.count < 4_000_000,
              let normalized = ScreenRecordingCaptureGeometry.normalizedPointer(point, in: frame) else { return }
        records.append(RecordingPointer(time: time, x: normalized.x, y: normalized.y, kind: kind))
    }
}
