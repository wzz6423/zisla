import AppKit
// Ensure AppDelegate's NSApplicationDelegate conformance resolves CKShareMetadata from CloudKit rather than CoreData.
import CloudKit
import Combine
import ObjectiveC.runtime
import ZislaCore
import ZislaKit
import SwiftUI

@main
enum ZislaMain {
    @MainActor
    static func main() {
        let application = ZislaApplication.shared
        let delegate = AppDelegate()
        application.delegate = delegate
        application.run()
    }
}

enum SettingsWindowLayout {
    static let standardWidth: CGFloat = 960
    static let wideWidth: CGFloat = 1120
    static let height: CGFloat = 680

    static func preferredContentWidth(for section: SettingsSection) -> CGFloat {
        preferredContentWidth(prefersWideLayout: section.prefersWideLayout)
    }

    static func preferredContentWidth(prefersWideLayout: Bool) -> CGFloat {
        prefersWideLayout ? wideWidth : standardWidth
    }

    static func shouldAnimateTransition(reduceMotion: Bool, isWindowVisible: Bool) -> Bool {
        !reduceMotion && isWindowVisible
    }

    /// Expands or contracts symmetrically around the current horizontal center while staying on screen.
    static func targetFrame(
        from currentFrame: CGRect,
        targetWidth: CGFloat,
        visibleFrame: CGRect?
    ) -> CGRect {
        var originX = currentFrame.midX - targetWidth / 2
        if let visibleFrame {
            if visibleFrame.width >= targetWidth {
                originX = min(max(originX, visibleFrame.minX), visibleFrame.maxX - targetWidth)
            } else {
                originX = visibleFrame.midX - targetWidth / 2
            }
        }
        return CGRect(
            x: originX,
            y: currentFrame.origin.y,
            width: targetWidth,
            height: currentFrame.height
        )
    }
}

/// Near-critically damped spring driving display-synced Settings window width transitions so heavy
/// SwiftUI page mounts cannot consume the initial frames of the resize animation.
struct SettingsWindowFrameSpring {
    static let response: Double = 0.34
    static let dampingRatio: Double = 0.88
    static let maxStepDuration: Double = 1.0 / 30.0
    static let initialStepDuration: Double = 1.0 / 60.0

    private(set) var currentWidth: CGFloat
    private(set) var currentCenterX: CGFloat
    private(set) var widthVelocity: CGFloat = 0
    private(set) var centerVelocity: CGFloat = 0
    private(set) var targetWidth: CGFloat
    private(set) var targetCenterX: CGFloat

    init(frame: CGRect, targetFrame: CGRect) {
        currentWidth = frame.width
        currentCenterX = frame.midX
        targetWidth = targetFrame.width
        targetCenterX = targetFrame.midX
    }

    mutating func retarget(to targetFrame: CGRect) {
        targetWidth = targetFrame.width
        targetCenterX = targetFrame.midX
    }

    @discardableResult
    mutating func step(deltaTime rawDeltaTime: Double) -> Bool {
        let dt = min(max(rawDeltaTime, 1.0 / 240.0), Self.maxStepDuration)
        let omega = 2.0 * Double.pi / Self.response
        let stiffness = omega * omega
        let damping = 2.0 * Self.dampingRatio * omega
        let subSteps = 4
        let h = dt / Double(subSteps)

        var wx = Double(currentWidth - targetWidth)
        var wv = Double(widthVelocity)
        var cx = Double(currentCenterX - targetCenterX)
        var cv = Double(centerVelocity)

        for _ in 0..<subSteps {
            let wa = -stiffness * wx - damping * wv
            wv += wa * h
            wx += wv * h

            let ca = -stiffness * cx - damping * cv
            cv += ca * h
            cx += cv * h
        }

        currentWidth = targetWidth + CGFloat(wx)
        widthVelocity = CGFloat(wv)
        currentCenterX = targetCenterX + CGFloat(cx)
        centerVelocity = CGFloat(cv)

        let settled = abs(wx) < 0.35 && abs(wv) < 3.0 && abs(cx) < 0.35 && abs(cv) < 3.0
        if settled {
            currentWidth = targetWidth
            currentCenterX = targetCenterX
            widthVelocity = 0
            centerVelocity = 0
        }
        return settled
    }

    func interpolatedFrame(
        originY: CGFloat,
        height: CGFloat,
        backingScale: CGFloat = 1
    ) -> CGRect {
        let scale = max(backingScale, 1)
        let width = (currentWidth * scale).rounded() / scale
        let originX = ((currentCenterX - width / 2) * scale).rounded() / scale
        return CGRect(x: originX, y: originY, width: width, height: height)
    }
}

@MainActor
private final class SettingsWindowDisplayLinkProxy: NSObject {
    weak var window: SettingsWindow?

    init(window: SettingsWindow) {
        self.window = window
    }

    @objc func step(_ link: CADisplayLink) {
        guard let window else {
            link.invalidate()
            return
        }
        window.stepLayoutAnimation(timestamp: link.timestamp)
    }
}

@MainActor
final class SettingsWindow: NSWindow {
    private var layoutCancellable: AnyCancellable?
    private var layoutDisplayLink: CADisplayLink?
    private var layoutSpring: SettingsWindowFrameSpring?
    private var layoutTargetFrame: CGRect?
    private var lastDisplayLinkTimestamp: CFTimeInterval?
    private var targetLayoutWidth: CGFloat?
    private(set) var lastLayoutTransitionAnimated = false

    private var isAnimatingLayoutWidth: Bool {
        layoutDisplayLink != nil
    }

    func bindLayoutWidth(
        to input: SettingsInput,
        fallbackScreen: @escaping @MainActor () -> NSScreen? = { nil },
        reduceMotion: @escaping @MainActor () -> Bool = {
            NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        }
    ) {
        layoutCancellable = input.$selection
            .map(\.prefersWideLayout)
            .removeDuplicates()
            .dropFirst()
            .sink { [weak self] prefersWide in
                guard let self else { return }
                self.applyPreferredContentWidth(
                    SettingsWindowLayout.preferredContentWidth(prefersWideLayout: prefersWide),
                    animated: !reduceMotion(),
                    fallbackScreen: fallbackScreen()
                )
            }
    }

    func unbindLayoutWidth() {
        layoutCancellable = nil
        stopLayoutAnimation()
    }

    func applyPreferredContentWidth(
        _ contentWidth: CGFloat,
        animated: Bool,
        fallbackScreen: NSScreen? = nil
    ) {
        let targetWidth = frameRect(
            forContentRect: CGRect(
                origin: .zero,
                size: CGSize(width: contentWidth, height: SettingsWindowLayout.height)
            )
        ).size.width
        if let targetLayoutWidth,
           abs(targetLayoutWidth - targetWidth) < 0.5 {
            if abs(frame.width - targetWidth) < 0.5 && !isAnimatingLayoutWidth {
                return
            }
            if animated && isAnimatingLayoutWidth {
                return
            }
        }
        let wasAnimating = isAnimatingLayoutWidth
        targetLayoutWidth = targetWidth
        if !wasAnimating && abs(frame.width - targetWidth) < 0.5 {
            return
        }

        let visibleFrame = (screen ?? fallbackScreen)?.visibleFrame
        let referenceFrame: CGRect
        if let spring = layoutSpring {
            referenceFrame = CGRect(
                x: spring.currentCenterX - spring.currentWidth / 2,
                y: frame.origin.y,
                width: spring.currentWidth,
                height: frame.height
            )
        } else {
            referenceFrame = frame
        }
        let nextFrame = SettingsWindowLayout.targetFrame(
            from: referenceFrame,
            targetWidth: targetWidth,
            visibleFrame: visibleFrame
        )
        let shouldAnimate = SettingsWindowLayout.shouldAnimateTransition(
            reduceMotion: !animated,
            isWindowVisible: isVisible
        )
        lastLayoutTransitionAnimated = shouldAnimate

        if shouldAnimate {
            layoutTargetFrame = nextFrame
            if layoutSpring != nil {
                layoutSpring?.retarget(to: nextFrame)
            } else {
                layoutSpring = SettingsWindowFrameSpring(frame: frame, targetFrame: nextFrame)
                lastDisplayLinkTimestamp = nil
                let proxy = SettingsWindowDisplayLinkProxy(window: self)
                let link = displayLink(target: proxy, selector: #selector(SettingsWindowDisplayLinkProxy.step(_:)))
                link.add(to: .main, forMode: .common)
                layoutDisplayLink = link
            }
        } else {
            stopLayoutAnimation()
            setFrame(nextFrame, display: true, animate: false)
        }
    }

    fileprivate func stepLayoutAnimation(timestamp: CFTimeInterval) {
        guard var spring = layoutSpring, let targetFrame = layoutTargetFrame else {
            stopLayoutAnimation()
            return
        }
        let dt = lastDisplayLinkTimestamp.map { timestamp - $0 } ?? SettingsWindowFrameSpring.initialStepDuration
        lastDisplayLinkTimestamp = timestamp

        let settled = spring.step(deltaTime: dt)
        layoutSpring = spring

        let nextFrame: CGRect
        if settled {
            nextFrame = CGRect(
                x: targetFrame.origin.x,
                y: frame.origin.y,
                width: targetFrame.width,
                height: frame.height
            )
            stopLayoutAnimation()
        } else {
            nextFrame = spring.interpolatedFrame(
                originY: frame.origin.y,
                height: frame.height,
                backingScale: backingScaleFactor
            )
        }
        setFrame(nextFrame, display: true, animate: false)
    }

    private func stopLayoutAnimation() {
        layoutDisplayLink?.invalidate()
        layoutDisplayLink = nil
        layoutSpring = nil
        layoutTargetFrame = nil
        lastDisplayLinkTimestamp = nil
    }

    override func close() {
        stopLayoutAnimation()
        super.close()
    }

    override func performClose(_ sender: Any?) {
        close()
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if let recorder = firstResponder as? HotkeyRecorderButton, recorder.isRecording {
            return recorder.performKeyEquivalent(with: event)
        }
        return TextEditingCommands.performKeyEquivalent(with: event, in: self)
            || super.performKeyEquivalent(with: event)
    }
}

@MainActor
final class QuickNotesEditorWindow: NSWindow {
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        TextEditingCommands.performKeyEquivalent(with: event, in: self)
            || super.performKeyEquivalent(with: event)
    }
}

enum ScreenshotModalSession {
    @MainActor
    static func dismissForSelectionPresentation(
        modalWindow: NSWindow? = NSApp.modalWindow,
        abortModal: () -> Void = { NSApp.abortModal() }
    ) {
        guard modalWindow != nil else { return }
        abortModal()
    }
}

@MainActor
private final class ScreenshotModalDismissTarget: NSObject {
    weak var window: NSWindow?

    init(window: NSWindow) {
        self.window = window
    }

    @objc func close(_ sender: Any?) {
        window?.close()
    }
}

@MainActor
private var screenshotModalDismissTargetKey: UInt8 = 0

struct ScreenshotModalWindowSnapshot {
    let image: CGImage
    let screenFrame: CGRect
    let modalWindow: NSWindow?

    @MainActor
    static func capture(from modalWindow: NSWindow? = NSApp.modalWindow) -> Self? {
        guard let modalWindow,
              modalWindow.isVisible,
              let contentView = modalWindow.contentView
        else {
            return nil
        }

        modalWindow.isReleasedWhenClosed = false
        let snapshotView = contentView.superview ?? contentView
        guard let bitmap = snapshotView.bitmapImageRepForCachingDisplay(in: snapshotView.bounds) else {
            return nil
        }
        snapshotView.cacheDisplay(in: snapshotView.bounds, to: bitmap)
        guard let image = bitmap.cgImage else { return nil }

        return Self(
            image: image,
            screenFrame: modalWindow.frame,
            modalWindow: modalWindow
        )
    }

    @MainActor
    func restore() {
        guard let modalWindow else { return }
        if let result = modalWindow as? ScreenshotRecognitionResultPanel, result.didFinish { return }
        modalWindow.isReleasedWhenClosed = false
        modalWindow.windowController?.showWindow(nil)
        Self.bindDismissAction(toUpdateCancelButtonIn: modalWindow)
        modalWindow.level = WindowPlacement.modalWindowLevel
        modalWindow.alphaValue = 1
        modalWindow.makeKeyAndOrderFront(nil)
    }

    @MainActor
    private static func bindDismissAction(toUpdateCancelButtonIn window: NSWindow) {
        guard let contentView = window.contentView else { return }
        var pendingViews = ArraySlice(contentView.subviews)
        while let view = pendingViews.popFirst() {
            if let button = view as? NSButton {
                let title = button.title.trimmingCharacters(in: .whitespacesAndNewlines)
                if title == "取消更新" || title == "Cancel Update" {
                    let target = ScreenshotModalDismissTarget(window: window)
                    objc_setAssociatedObject(
                        button,
                        &screenshotModalDismissTargetKey,
                        target,
                        .OBJC_ASSOCIATION_RETAIN_NONATOMIC
                    )
                    button.target = target
                    button.action = #selector(ScreenshotModalDismissTarget.close(_:))
                    return
                }
            }
            pendingViews.append(contentsOf: view.subviews)
        }
    }

    @MainActor
    func restoreAfterModalDismissal() {
        restore()
        DispatchQueue.main.async { [self] in
            restore()
        }
    }

    func composited(
        over capture: (image: NSImage, cgImage: CGImage, hdrCGImage: CGImage?),
        on screen: NSScreen
    ) -> (image: NSImage, cgImage: CGImage, hdrCGImage: CGImage?) {
        guard screen.frame.contains(screenFrame),
              capture.cgImage.width > 0,
              capture.cgImage.height > 0,
              screen.frame.width > 0,
              screen.frame.height > 0
        else {
            return capture
        }

        let modalFrame = Self.localTopLeftFrame(for: screenFrame, on: screen.frame)
        guard let compositedImage = Self.composite(
            image,
            in: modalFrame,
            over: capture.cgImage,
            screenSize: screen.frame.size
        ) else {
            return capture
        }

        return (
            NSImage(cgImage: compositedImage, size: screen.frame.size),
            compositedImage,
            capture.hdrCGImage.flatMap {
                Self.composite(image, in: modalFrame, over: $0, screenSize: screen.frame.size)
            }
        )
    }

    static func composite(
        _ modalImage: CGImage,
        in modalFrame: CGRect,
        over captureImage: CGImage,
        screenSize: CGSize
    ) -> CGImage? {
        guard captureImage.width > 0,
              captureImage.height > 0,
              screenSize.width > 0,
              screenSize.height > 0
        else {
            return nil
        }

        let scaleX = CGFloat(captureImage.width) / screenSize.width
        let scaleY = CGFloat(captureImage.height) / screenSize.height
        let drawFrame = CGRect(
            x: modalFrame.minX * scaleX,
            y: CGFloat(captureImage.height) - modalFrame.maxY * scaleY,
            width: modalFrame.width * scaleX,
            height: modalFrame.height * scaleY
        )
        guard let context = ScreenshotImageRendering.bitmapContext(
            width: captureImage.width, height: captureImage.height, matching: captureImage
        ) else {
            return nil
        }

        context.interpolationQuality = .high
        context.draw(
            captureImage,
            in: CGRect(x: 0, y: 0, width: captureImage.width, height: captureImage.height)
        )
        context.draw(modalImage, in: drawFrame)
        guard let composited = context.makeImage() else { return nil }
        return ScreenshotImageRendering.preservingHeadroom(composited, from: captureImage)
    }

    static func localTopLeftFrame(for modalFrame: CGRect, on screenFrame: CGRect) -> CGRect {
        let normalized = modalFrame.standardized
        return CGRect(
            x: normalized.minX - screenFrame.minX,
            y: screenFrame.maxY - normalized.maxY,
            width: normalized.width,
            height: normalized.height
        )
    }
}

enum SystemMonitorMemoryPresentation {
    static func usageRatio(usedBytes: UInt64, totalBytes: UInt64) -> Double? {
        guard totalBytes > 0 else { return nil }
        return SystemMonitorMath.memoryPressureRatio(
            usedBytes: usedBytes,
            totalBytes: totalBytes
        )
    }

    static func usageText(usedBytes: UInt64, totalBytes: UInt64) -> String {
        guard let ratio = usageRatio(usedBytes: usedBytes, totalBytes: totalBytes) else {
            return "--"
        }
        return "\(Int((ratio * 100).rounded()))%"
    }
}

enum SystemMonitorMenuBarPresentation {
    static func label(for metric: SystemMonitorMenuBarMetric) -> String {
        switch metric {
        case .cpu: "CPU"
        case .gpu: "GPU"
        case .memory: "Memory"
        case .disk: "Disk"
        case .network: "Network"
        case .fan: "Fans"
        }
    }

    static func detailedFanValue(_ rpm: [Double]) -> String? {
        let readings = fanReadings(rpm)
        return readings.isEmpty ? nil : readings.joined(separator: "  ")
    }

    static func compactFanRows(_ rpm: [Double]) -> [String] {
        let readings = fanReadings(rpm)
        guard !readings.isEmpty else { return [] }

        var rows = ["", ""]
        for (index, reading) in readings.enumerated() {
            let rowIndex = index % 2
            rows[rowIndex] += rows[rowIndex].isEmpty ? reading : "   \(reading)"
        }
        return rows.filter { !$0.isEmpty }
    }

    private static func fanReadings(_ rpm: [Double]) -> [String] {
        rpm.enumerated().map { index, speed in
            let label = switch index {
            case 0: "L"
            case 1: "R"
            default: "F\(index + 1)"
            }
            return "\(label) \(Int(speed.rounded()))"
        }
    }
}

enum PersistentPetNoticePolicy {
    static func compactFrame(for layout: ScreenOverlayLayout, notices: [IslandNotice],
                             settings: FeatureSettings, browserDownloadCount: Int,
                             mediaItem: NowPlayingSnapshot? = nil) -> CGRect {
        guard layout.style != .pill, settings.sideNoticesEnabled else { return layout.collapsedFrame }
        return SideNoticeLayoutEngine().compactBarFrame(
            for: layout, notices: CollapsedIslandBubbles.mainNotices(from: notices, settings: settings), settings: settings,
            browserDownloadCount: settings.showsBrowserDownloadProgress ? browserDownloadCount : 0,
            mediaItem: mediaItem
        ) ?? layout.collapsedFrame
    }

    static func notices(
        _ notices: [IslandNotice],
        isVoiceRecording: Bool,
        voiceDisplayID: UInt32?,
        displayID: UInt32,
        noticesEnabled: Bool = true
    ) -> [IslandNotice] {
        guard noticesEnabled else { return [] }
        if isVoiceRecording, voiceDisplayID == nil || voiceDisplayID == displayID { return [] }
        guard let voiceDisplayID, voiceDisplayID != displayID else { return notices }
        return notices.filter { !$0.id.hasPrefix("voice-processing-") }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate, NSMenuDelegate {
    private var hasExistingInstallation = false
    private var onboardingController: FirstLaunchOnboardingController?
    private var onboardingLifecycle: FirstLaunchOnboardingLifecycle?
    private var runningModel: AppModel?
    private var isTerminating = false
    private var overlayCoordinator: OverlayCoordinator?
    private var fileShelfShakeController: FileShelfShakeController?
    private var islandPlacementController: IslandPlacementController?
    private var contextNoteController: ContextNoteController?
    private var commandPalette: CommandPaletteController?
    private var lockScreenOverlayController: LockScreenOverlayController?
    private var noticePresenter: SideNoticePresenter?
    private var islandGestureMonitor: IslandGestureMonitor?
    private var glideSidePanelController: GlideSidePanelController?
    private var glideInMainIsland = false
    private var wasGlidePresented = false
    private var lastGlideMode = GlidePresentationMode.composer
    private let systemAVHUDPresenter = SystemAVHUDPresenter()
    private var isClipboardPresentationActive = false
    private var petController: IslandPetController?
    private var lidCloseController: LidCloseController?
    /// Set once the screenshot session's frame has been captured with the lid
    /// close overlay in it and the overlay has stepped off the screen; the
    /// overlay returns when the session ends.
    private var isLidOverlaySuspendedForScreenshotSession = false
    private var statusItem: NSStatusItem?
    private var clipboardPasteQueueMenuItem: NSMenuItem?
    private var monitorStatusItems: [SystemMonitorMenuBarMetric: NSStatusItem] = [:]
    private var monitorStatusItemStyles: [SystemMonitorMenuBarMetric: SystemMonitorMenuBarDisplayStyle] = [:]
    private var monitorStatusTitles: [SystemMonitorMenuBarMetric: String] = [:]
    private struct MergedMonitorRenderKey: Equatable {
        let rows: [String]
        let style: SystemMonitorMenuBarDisplayStyle
    }
    struct CombinedMonitorRenderKey: Equatable {
        let battery: MenuBarIconBatteryStatus
        let wifi: MenuBarIconWiFiState
        let bars: Int
        let indicator: Double
        let headphones: MenuBarIconHeadphoneStatus?
        let headphoneOptions: SystemMonitorHeadphoneOptions
        let usesWhiteForeground: Bool
        let configuration: SystemMonitorCombinedIconAppearance

        init(status: MenuBarIconStatus, usesWhiteForeground: Bool, configuration: SystemMonitorCombinedIconAppearance) {
            battery = status.battery
            wifi = status.wifi.state
            bars = MenuBarIconMappings.wifiBars(rssi: status.wifi.rssi)
            switch configuration.indicatorStyle {
            case .dots:
                indicator = Double(MenuBarIconMappings.volumeSteps(scalar: status.volume.scalar, isMuted: status.volume.isMuted) ?? 0)
            case .arc:
                indicator = status.volume.isMuted ? 0 : status.volume.scalar ?? 0
            }
            headphones = status.headphones
            headphoneOptions = status.headphoneOptions
            self.usesWhiteForeground = usesWhiteForeground
            self.configuration = configuration
        }
    }
    private var mergedMonitorStatusItem: NSStatusItem?
    private var lastMergedMonitorRenderKey: MergedMonitorRenderKey?
    private var combinedMonitorStatusItem: NSStatusItem?
    private var lastCombinedMonitorRenderKey: CombinedMonitorRenderKey?
    private var combinedIconLevels = MenuBarSystemLevels()
    private var combinedIconReadTask: Task<Void, Never>?
    private var lastMonitorStatusRefreshAt = Date.distantPast
    private var settingsWindowController: NSWindowController?
    private var settingsInput: SettingsInput?
    private var settingsWindowScreen: NSScreen?
    private var quickNotesEditorController: NSWindowController?
    private var quickNotesEditorTargetID: String?
    private var screenshotSelectionController: ScreenshotSelectionController?
    private var screenshotEditorController: ScreenshotEditorWindowController?
    private var additionalScreenshotEditors: [ScreenshotEditorWindowController] = []
    private var screenshotHotkeyManager = GlobalHotkeyManager()
    private var screenshotLongHotkeyManager = GlobalHotkeyManager()
    private var screenRecordingController: ScreenRecordingStudioController?
    private var recordingHotkeyManagers: [RecordingShortcutAction: GlobalHotkeyManager] = [:]
    private var pendingScreenshotPin = false
    private var isScreenshotSessionActive = false
    private var isScreenshotLiveCaptureActive = false
    private var screenshotSnapTargetProcessTracker = ScreenshotSnapTargetProcessTracker()
    private var lastExternalScreenshotApplication: NSRunningApplication?
    private var systemScreenshotMonitor: SystemScreenshotMonitor?
    private var cancellables: Set<AnyCancellable> = []
    private var effectiveAppearanceObservation: NSKeyValueObservation?
    private var textEditingMonitor: Any?
    private var currentApplicationIconTheme: ApplicationIconTheme?
    private var expandedSizeUpdateTask: Task<Void, Never>?
    private var islandClipboardHandoffTask: Task<Void, Never>?
    private var persistentPetRecycleTask: Task<Void, Never>?
    /// Last panel size actually applied to the coordinator; basis for the two-phase
    /// (union → target) resize that keeps the SwiftUI surface spring unclipped.
    private var lastAppliedPanelGeometry: ExpandedPanelGeometry?
    /// Latest module size held while voice recording uses its compact surface.
    private(set) var voiceRecordingSavedPanelGeometry: ExpandedPanelGeometry?
    /// Module panel size waiting for the compact surface fold to finish before it is applied.
    private var pendingCompactPanelRestore: ExpandedPanelGeometry?
    /// Display where the last voice recording happened; scopes the post-recording processing indicator.
    private var voiceRecordingDisplayID: UInt32?

    func applicationDidFinishLaunching(_ notification: Notification) {
        LegacyAppDataMigration.migrateUserDefaults()
        guard acquireSingleInstance() else {
            ApplicationTermination.request()
            return
        }
        NSApp.setActivationPolicy(.accessory)
        configureTextEditingCommands()
        WindowPlacement.installTransientWindowPromotion()
        let defaults = UserDefaults.standard
        let hasExistingInstallation = [
            "feature-settings-v1", "keyboardVolumeCurveVersion",
            "download-directory-bookmark",
        ].contains { defaults.object(forKey: $0) != nil }
        self.hasExistingInstallation = hasExistingInstallation
        var onboardingEnvironment = ProcessInfo.processInfo.environment
        #if DEBUG
            if MediaProcessingDebugState.isActive { onboardingEnvironment["ZISLA_FIRST"] = "0" }
        #endif
        let state = FirstLaunchOnboardingState(environment: onboardingEnvironment, hasExistingInstallation: hasExistingInstallation)
        let lifecycle = FirstLaunchOnboardingLifecycle(state: state) { [weak self] in
            self?.startNormalApplication()
        }
        onboardingLifecycle = lifecycle
        if lifecycle.begin() {
            let controller = FirstLaunchOnboardingController { [weak self] completed in
                guard let self else { return }
                self.onboardingController?.close()
                self.onboardingController = nil
                self.onboardingLifecycle?.finish(completed: completed)
                self.runningModel?.setFirstLaunchOnboardingActive(false)
                self.updateOverlayRuntime()
            }
            onboardingController = controller
            controller.show()
        }
    }

    private func startNormalApplication() {
        guard !isTerminating, runningModel == nil else { return }
        let model = AppModel.shared
        runningModel = model
        model.setFirstLaunchOnboardingActive(onboardingLifecycle?.isPresenting == true)
        model.start(hasExistingInstallation: hasExistingInstallation)
        configureApplicationIconUpdates(model: model)
        let lockScreenOverlayController = LockScreenOverlayController(model: model)
        self.lockScreenOverlayController = lockScreenOverlayController
        let lidCloseController = LidCloseController(settingsStore: model.settingsStore)
        self.lidCloseController = lidCloseController
        lidCloseController.start()

        let petController = IslandPetController(settingsStore: model.settingsStore, aiMonitor: model.aiMonitor)
        self.petController = petController
        if model.settingsStore.settings.petEnabled {
            petController.start()
        }

        let rootView = IslandRootView(
            model: model,
            petController: petController,
            onPointerEntered: { [weak self] in
                self?.overlayCoordinator?.handlePointer(at: NSEvent.mouseLocation)
            },
            onPointerExited: { [weak self] in
                self?.overlayCoordinator?.handlePointer(at: NSEvent.mouseLocation)
            },
            onPinChanged: { [weak self] pinned in
                self?.overlayCoordinator?.setPinned(pinned)
            },
            onTransientInteractionChanged: { [weak self] visible in
                self?.overlayCoordinator?.setTransientInteractionVisible(visible)
            },
            onSettingsRequested: { [weak self] in
                self?.showSettings()
            },
            onSettingsSectionRequested: { [weak self] section in
                self?.showSettingsSection(section)
            }
        )
        .environment(\.islandTransientWindowChanged) { [weak self] id, window, anchor in
            self?.overlayCoordinator?.setTransientInteractionWindow(window, anchor: anchor, id: id)
        }
        .environment(\.islandMenuTracking) { [weak self] menu, anchor, show in
            if let coordinator = self?.overlayCoordinator {
                coordinator.withAttachedMenuTracking(menu, from: anchor, show: show)
            } else {
                show()
            }
        }
        let hostingView = IslandMenuTrackingHostingView(
            rootView: AppLanguageEnvironment(languageStore: model.languageStore, content: rootView)
        )
        hostingView.onWillOpenMenu = { [weak self] menu, anchor in
            self?.overlayCoordinator?.beginAttachedMenuTracking(menu, from: anchor)
        }
        hostingView.onDidCloseMenu = { [weak self] menu in
            self?.overlayCoordinator?.endAttachedMenuTracking(menu)
        }
        hostingView.sizingOptions = []
        let initialPanelGeometry = Self.expandedPanelGeometry(
            module: model.selectedModule,
            isMirrorPresented: model.isMirrorPresented,
            isTeleprompterPresented: model.isTeleprompterPresented,
            isGlidePresented: model.glide.isPresented && model.glide.islandPlacement == .inPlace,
            dashboardCardCount: model.dashboardCardCount,
            includesPet: model.settingsStore.settings.petEnabled,
            petSide: model.settingsStore.settings.petSide,
            layoutStyle: model.settingsStore.settings.islandLayoutStyle,
            controlStyle: model.settingsStore.settings.islandControlStyle
        )
        lastAppliedPanelGeometry = initialPanelGeometry
        let engine = ScreenLayoutEngine(configuration: ScreenLayoutConfiguration(
            simulatedIslandSize: CGSize(width: 240, height: 34),
            expandedSize: initialPanelGeometry.size,
            expandedCenterOffsetX: initialPanelGeometry.centerOffsetX,
            horizontalMargin: 12,
            layoutStyle: model.settingsStore.settings.islandLayoutStyle,
            placement: model.settingsStore.settings.islandPlacement,
            pillSize: CGSize(width: model.settingsStore.settings.islandPillWidth, height: model.settingsStore.settings.islandPillHeight),
            edgeInset: model.settingsStore.settings.islandEdgeInset,
            displaySettings: model.settingsStore.settings.islandDisplaySettings
        ))
        let persistentPetAnchor = { [weak self] (layout: ScreenOverlayLayout) -> CollapsedPetAnchor in
            let settings = CollapsedIslandBubbleDebug.settings(model.settingsStore.settings.islandSettings(for: layout))
            if let anchor = self?.noticePresenter?.petAnchor(
                on: layout.displayID,
                for: layout,
                configuration: settings.islandScreenConfiguration
            ) {
                return anchor
            }
            let notices = PersistentPetNoticePolicy.notices(
                model.aiResultSweep.presentationNotices(from: model.notices.left + model.notices.right),
                isVoiceRecording: model.voiceInput.isCapturingInput,
                voiceDisplayID: self?.voiceRecordingDisplayID, displayID: layout.displayID,
                noticesEnabled: model.settingsStore.settings.resolvedActivityNoticeDisplayIDs(
                    from: Set(NSScreen.screens.compactMap(ScreenSnapshot.init(screen:)).map(\.displayID))
                ).contains(layout.displayID)
            )
            let frame = PersistentPetNoticePolicy.compactFrame(for: layout, notices: notices, settings: settings,
                                                               browserDownloadCount: model.browserDownloads.snapshots.count,
                                                               mediaItem: model.media.snapshot)
            return CollapsedPetAnchor(targetCompactFrame: frame, panelCompactFrame: frame, animation: nil)
        }
        let persistentPetPanelFrame = { [weak petController] (layout: ScreenOverlayLayout, anchor: CollapsedPetAnchor) -> CGRect in
            CollapsedPetLayout.frame(
                for: layout,
                compactBarFrame: anchor.panelCompactFrame,
                petAspectRatio: petController?.sprite.map { $0.frameSize.width / $0.frameSize.height } ?? 1
            )
        }
        let persistentPetRootView = { (layout: ScreenOverlayLayout) in
            let anchor = persistentPetAnchor(layout)
            return AppLanguageEnvironment(languageStore: model.languageStore, content: CollapsedPetView(
                model: model, petController: petController,
                isOnPhysicalNotch: layout.topology.hasPhysicalNotch, screenLayout: layout,
                compactBarFrame: anchor.targetCompactFrame,
                panelFrame: persistentPetPanelFrame(layout, anchor),
                frameAnimation: anchor.animation
            ))
        }
        let coordinator = OverlayCoordinator(
            contentView: hostingView,
            layoutEngine: engine,
            persistentContentViewProvider: { layout in
                let persistentPetHostingView = NSHostingView(rootView: persistentPetRootView(layout))
                persistentPetHostingView.sizingOptions = []
                return persistentPetHostingView
            },
            persistentPanelFrameProvider: { layout in
                persistentPetPanelFrame(layout, persistentPetAnchor(layout))
            },
            persistentContentViewUpdater: { contentView, layout in
                let hostingView = contentView as! NSHostingView<AppLanguageEnvironment<CollapsedPetView>>
                hostingView.rootView = persistentPetRootView(layout)
            }
        )
        coordinator.onVisibilityChanged = { [weak self, weak coordinator] visible in
            let wasVisible = model.isIslandVisible
            if visible && !wasVisible {
                self?.contextNoteController?.prepareShelfCapture(at: NSEvent.mouseLocation)
            }
            model.isIslandVisible = visible
            if visible {
                self?.islandClipboardHandoffTask?.cancel()
                self?.islandClipboardHandoffTask = nil
                self?.persistentPetRecycleTask?.cancel()
                self?.persistentPetRecycleTask = nil
                coordinator?.setPersistentContentVisible(model.settingsStore.settings.petEnabled)
                model.islandDidReexpand()
                self?.noticePresenter?.setExpandedIslandDisplayID(model.islandScreenLayout?.displayID)
            } else if wasVisible {
                model.islandDidBeginRecycling()
                if model.settingsStore.settings.petEnabled,
                   model.settingsStore.settings.islandLayoutStyle == .notch,
                   !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
                    coordinator?.setPersistentContentVisible(false)
                    self?.persistentPetRecycleTask?.cancel()
                    self?.persistentPetRecycleTask = Task { @MainActor [weak self, weak coordinator] in
                        try? await Task.sleep(for: ZislaMotion.islandRecycleSettleDelay)
                        guard !Task.isCancelled, let self, let coordinator else { return }
                        coordinator.setPersistentContentVisible(model.settingsStore.settings.petEnabled)
                        self.persistentPetRecycleTask = nil
                    }
                }
                self?.islandClipboardHandoffTask?.cancel()
                self?.islandClipboardHandoffTask = Task { @MainActor [weak self] in
                    try? await Task.sleep(for: ZislaMotion.islandRecycleSettleDelay)
                    guard !Task.isCancelled else { return }
                    model.islandDidFinishRecycling()
                    self?.noticePresenter?.setExpandedIslandDisplayID(nil)
                    self?.islandClipboardHandoffTask = nil
                }
            } else if self?.islandClipboardHandoffTask == nil {
                self?.noticePresenter?.setExpandedIslandDisplayID(nil)
            }
            if visible {
                self?.flushCompactPanelRestore(on: self?.overlayCoordinator)
                model.clipboardAssistant.dismiss(animated: false)
                model.refreshForExpansion()
            }
        }
        coordinator.onDraggingChanged = { dragging in
            if model.isExternalDragging != dragging {
                model.isExternalDragging = dragging
            }
            if dragging, model.settingsStore.settings.fileShelfEnabled {
                model.selectModule(.shelf)
            }
        }
        coordinator.onCollapsedSizeChanged = { size in
            if model.collapsedIslandSize != size {
                model.collapsedIslandSize = size
            }
        }
        coordinator.onActiveDisplayHasPhysicalNotchChanged = { hasPhysicalNotch in
            if model.isIslandOnPhysicalNotch != hasPhysicalNotch {
                model.isIslandOnPhysicalNotch = hasPhysicalNotch
            }
        }
        coordinator.onActiveLayoutChanged = { [weak self] layout in
            model.islandScreenLayout = layout
            if model.isIslandVisible { self?.noticePresenter?.setExpandedIslandDisplayID(layout?.displayID) }
            if let displayID = layout?.displayID { self?.noticePresenter?.publishCompactLayout(on: displayID) }
        }
        coordinator.onPinnedChanged = { pinned in
            if model.isPinned != pinned {
                model.isPinned = pinned
            }
        }
        model.onChooseIslandPlacement = { [weak self, weak coordinator] displayID in
            guard let self else { return }
            let target = displayID.flatMap { id in
                NSScreen.screens.compactMap(ScreenSnapshot.init(screen:)).first { $0.displayID == id }
            }
            if displayID != nil, target == nil { return }
            let displaySettings = target.map { model.settingsStore.settings.islandDisplaySettings(for: $0.persistentID) }
            let selector = self.islandPlacementController ?? IslandPlacementController()
            guard !selector.isSelecting else { return }
            self.islandPlacementController = selector
            model.clearUserCareMessage()
            coordinator?.setHoverActivationSuspended(true)
            self.noticePresenter?.setPlacementSelectionActive(true)
            selector.show(
                initialPlacement: displaySettings?.placement ?? model.settingsStore.settings.islandPlacement,
                configuration: model.settingsStore.settings.islandScreenConfiguration,
                displayID: displayID,
                completion: { [weak self, weak coordinator] placement in
                    if let target, var displaySettings {
                        displaySettings.placement = placement
                        model.settingsStore.settings.islandDisplaySettings[target.persistentID] = displaySettings
                    } else {
                        model.settingsStore.settings.islandPlacement = placement
                    }
                    coordinator?.setHoverActivationSuspended(false)
                    self?.noticePresenter?.setPlacementSelectionActive(false)
                },
                onCancel: { [weak self, weak coordinator] in
                    coordinator?.setHoverActivationSuspended(false)
                    self?.noticePresenter?.setPlacementSelectionActive(false)
                }
            )
        }
        Self.expandedPanelGeometries(
            presentation: Publishers.CombineLatest(
                Publishers.CombineLatest4(
                    model.$selectedModule,
                    model.$isMirrorPresented,
                    model.$isTeleprompterPresented,
                    model.$dashboardCardCount
                ),
                model.glide.$isPresented.combineLatest(model.glide.$islandPlacement)
                    .map { $0 && $1 == .inPlace }
            )
            .map { base, glide in (base.0, base.1, base.2, base.3, glide) }
            .eraseToAnyPublisher(),
            settings: model.settingsStore.$settings
                .removeDuplicates().eraseToAnyPublisher(),
            screenLayout: model.$islandScreenLayout.eraseToAnyPublisher()
        )
        .sink { [weak self, weak coordinator] geometry in
            self?.updateExpandedPanelSize(
                geometry,
                duringVoiceRecording: model.voiceInput.isCapturingInput,
                coordinator: coordinator
            )
        }
        .store(in: &cancellables)
        model.glide.hostWindow = { [weak self, weak coordinator, weak model] in
            if model?.glide.isPresented == true, model?.glide.islandPlacement == .belowIsland {
                return self?.glideSidePanelController?.panel
            }
            return coordinator?.activePanelWindow
        }
        model.glide.onWillDismiss = { [weak self, weak coordinator, weak model] in
            self?.glideSidePanelController?.hide()
            coordinator?.releaseKeyboardFocus()
            guard let self, !self.isTerminating, let coordinator, let model, self.glideInMainIsland else { return }
            self.glideInMainIsland = false
            guard !model.isPinned, !model.isMirrorPresented, !model.isTeleprompterPresented else { return }
            self.foldGlidePanel(on: coordinator, restoring: Self.expandedPanelGeometry(for: model, isGlidePresented: false))
        }
        Publishers.CombineLatest3(
            model.$isMirrorPresented,
            model.$isTeleprompterPresented,
            model.glide.$isPresented
        )
        .sink { [weak self, weak coordinator, weak model] isMirrorPresented, isTeleprompterPresented, isGlidePresented in
            Task { @MainActor [weak self] in
                guard let self, !self.isTerminating, let model,
                      isGlidePresented == model.glide.isPresented else { return }
                if isTeleprompterPresented {
                    coordinator?.start()
                    coordinator?.selectActiveDisplay(at: model.teleprompterPresentationPoint ?? NSEvent.mouseLocation)
                }
                self.syncGlidePresentation()
                if !isGlidePresented {
                    coordinator?.setPinned(isMirrorPresented || isTeleprompterPresented || model.isPinned)
                }
            }
        }
        .store(in: &cancellables)
        Publishers.MergeMany([
            model.glide.$presentationMode.map { _ in () }.eraseToAnyPublisher(),
            model.glide.$hasDetailRow.map { _ in () }.eraseToAnyPublisher(),
            model.glide.$selectedTarget.map { _ in () }.eraseToAnyPublisher(),
            model.$selectedModule.map { _ in () }.eraseToAnyPublisher(),
            model.$dashboardCardCount.map { _ in () }.eraseToAnyPublisher(),
            model.$isIslandVisible.map { _ in () }.eraseToAnyPublisher(),
            model.$transientMessage.map { _ in () }.eraseToAnyPublisher(),
            model.voiceInput.isCapturingInputPublisher.map { _ in () }.eraseToAnyPublisher(),
            model.notices.$left.map { _ in () }.eraseToAnyPublisher(),
            model.notices.$right.map { _ in () }.eraseToAnyPublisher(),
            model.aiResultSweep.$current.map { _ in () }.eraseToAnyPublisher(),
            NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)
                .map { _ in () }.eraseToAnyPublisher(),
        ])
        .sink { [weak self] in
            Task { @MainActor [weak self] in
                guard let self, self.runningModel?.glide.isPresented == true else { return }
                self.syncGlidePresentation()
            }
        }
        .store(in: &cancellables)
        overlayCoordinator = coordinator
        fileShelfShakeController = FileShelfShakeController(
            settingsStore: model.settingsStore,
            languageStore: model.languageStore,
            presetActions: model.shelfContextActions,
            onPresetDrop: { model.performShelfDropPreset($0, from: .drop($1)) },
            onItems: { model.receiveShelfDropItems($0) },
            onShare: { [weak self] items, anchor in
                let generation = self?.fileShelfShakeController?.sharingGeneration
                model.share(items, from: anchor) { [weak self] in
                    self?.fileShelfShakeController?.sharingDidEnd(for: generation)
                }
            }
        )
        contextNoteController = ContextNoteController(
            settingsStore: model.settingsStore, languageStore: model.languageStore, shelf: model.shelf,
            canInteract: { !model.isIslandVisible && !model.voiceInput.isRecording && !model.voiceInput.isPreparing },
            onReminder: { model.presentContextNoteReminder($0, at: $1) },
            onCaptureFailure: { point in
                let message = AppLocalization.text("无法识别当前位置，请检查辅助功能权限")
                model.clipboardAssistant.presentation.notchBackground = model.settingsStore.settings.islandNotchBackground
                model.clipboardAssistant.presentation.appearanceMode = model.settingsStore.settings.appearanceMode
                model.clipboardAssistant.present(ClipboardAssistantDetection(kind: .text, title: message, fullContent: message),
                                                 visualStyle: model.settingsStore.settings.islandVisualStyle, at: point)
            },
            onSaved: { [weak coordinator] _, point, screenshotError in
                model.contextNoteEditor.hide()
                model.contextNoteDidSave(isNew: true, screenshotError: screenshotError)
                if model.transientMessage != nil {
                    coordinator?.setTransientNoticePresented(true, at: point)
                }
                model.selectModule(.shelf)
            }
        )
        contextNoteController?.start()
        model.onBeginContextNote = { [weak self] in
            guard let draft = self?.contextNoteController?.makeShelfDraft(at: NSEvent.mouseLocation) else {
                AccessibilityPermission.promptIfNeeded()
                model.transientMessage = AppLocalization.text("无法识别当前位置，请检查辅助功能权限")
                return
            }
            model.contextNoteEditor.hide()
            model.selectedShelfCategory = .all
            model.contextNoteEditor.begin(draft)
            model.selectModule(.shelf)
        }
        model.onContextNoteSaved = { [weak self] item in self?.contextNoteController?.didSaveNote(item) }
        lockScreenOverlayController.onScreenLockedChanged = { [weak self, weak coordinator] locked in
            model.glide.setScreenLocked(locked)
            model.dailyBriefing.setScreenLocked(locked)
            model.desktopPins.setScreenLocked(locked)
            coordinator?.setScreenLocked(locked)
            self?.fileShelfShakeController?.setScreenLocked(locked)
            self?.contextNoteController?.setScreenLocked(locked)
            self?.noticePresenter?.setScreenLocked(locked)
            model.systemAVControls.suspend(locked)
            self?.updateSystemAVHUD()
            model.clipboardAssistant.setScreenLocked(locked)
            if locked {
                self?.commandPalette?.dismiss()
                model.clearUserCareMessage()
                self?.lidCloseController?.stop()
            } else {
                self?.lidCloseController?.start()
            }
        }
        lockScreenOverlayController.start()
        model.onVoiceInputWillStart = { [weak coordinator] in
            guard let coordinator, coordinator.isRunning else { return }
            coordinator.setVoiceRecording(true, at: NSEvent.mouseLocation)
        }
        model.clipboardAssistant.onPresentationChanged = { [weak self, weak coordinator] visible in
            if visible { model.clearUserCareMessage() }
            let displayID = model.clipboardAssistant.presentationDisplayID
            coordinator?.setHoverActivationSuspended(visible, on: displayID)
            self?.noticePresenter?.setClipboardAssistantVisible(visible, on: displayID)
            self?.isClipboardPresentationActive = visible
            if visible { model.systemAVControls.clearHUD() }
            self?.updateSystemAVHUD()
        }
        coordinator.setPersistentContentVisible(model.settingsStore.settings.petEnabled)
        coordinator.setCollapsedOnTop(model.settingsStore.settings.islandCollapsedOnTop)
        updateOverlayRuntime()
        // Mount the island content now so the first reveal animates instead of snapping in.
        coordinator.prewarmPanel()
        if ProcessInfo.processInfo.environment["ZISLA_VISUAL_TEST_SHOW"] == "1" {
            coordinator.start()
            model.isPinned = true
            coordinator.setPinned(true)
        }
        noticePresenter = SideNoticePresenter(
            queue: model.notices,
            resultSweep: model.aiResultSweep,
            media: model.media,
            pomodoro: model.pomodoro,
            browserDownloads: model.browserDownloads,
            settingsStore: model.settingsStore,
            languageStore: model.languageStore,
            displayIDs: model.settingsStore.settings.activityNoticeDisplayIDs,
            isScreenLocked: lockScreenOverlayController.isScreenLocked
        )
        if model.isIslandVisible { noticePresenter?.setExpandedIslandDisplayID(coordinator.activeDisplayID) }
        noticePresenter?.onJoinMeeting = { model.joinMeetingNotice($0) }
        noticePresenter?.onOpenNoticeApp = { model.openMirroredNotificationApplication(bundleIdentifier: $0) }
        noticePresenter?.onBubbleLayoutChanged = { [weak coordinator] in coordinator?.refreshPersistentPanels() }
        coordinator.collapsedControlContainsPoint = { [weak self] point in
            self?.noticePresenter?.containsCompactControl(at: point) == true
        }
        model.userCarePresentationAllowed = { [weak self, weak coordinator] in
            guard let self else { return false }
            return coordinator?.isRunning == true
                && !self.isTerminating && !self.isScreenshotSessionActive
                && self.lockScreenOverlayController?.isScreenLocked != true
                && self.islandPlacementController?.isSelecting != true
                && self.onboardingLifecycle?.isPresenting != true
        }
        noticePresenter?.onCompactLayoutChanged = { [weak self, weak coordinator] displayID, expanded, length, sideWidth, iconSize in
            coordinator?.updateCompactStatus(
                for: displayID,
                expandsForDetailedStatus: expanded,
                compactStatusLength: length,
                compactStatusSideWidth: sideWidth,
                statusIconSize: iconSize
            )
            if self?.runningModel?.glide.isPresented == true {
                self?.syncGlidePresentation()
            }
        }
        let gestureMonitor = IslandGestureMonitor(
            settingsProvider: { [weak model] in model?.settingsStore.settings ?? .default },
            isRightToLeftProvider: { [weak model] in model?.languageStore.language.isRightToLeft == true },
            canHandleGesture: { [weak self, weak model] in
                guard let self, let model else { return false }
                return !self.isTerminating
                    && !self.isScreenshotSessionActive
                    && self.lockScreenOverlayController?.isScreenLocked != true
                    && self.islandPlacementController?.isSelecting != true
                    && self.onboardingLifecycle?.isPresenting != true
                    && !model.voiceInput.isCapturingInput
                    && !model.isMirrorPresented
                    && !model.isTeleprompterPresented
                    && !model.glide.isPresented
            },
            expandedWindowProvider: { [weak coordinator] in coordinator?.activePanelWindow },
            expandedHeaderHeightProvider: { [weak model] in
                let style = model?.islandScreenLayout?.style ?? model?.settingsStore.settings.islandLayoutStyle ?? .notch
                return IslandRootView.contentTopInset(layoutStyle: style, screenLayout: model?.islandScreenLayout)
                    + IslandDashboardLayout.mediaHeaderHeight
                    + IslandDashboardLayout.toolbarHeight
                    + IslandDashboardLayout.toolbarBottomInset
            },
            isExpandedProvider: { [weak model] in model?.isIslandVisible == true },
            compactWindowProvider: { [weak self] window in
                self?.noticePresenter?.containsCompactPanel(window) == true
            },
            collapsedContextProvider: { [weak self, weak coordinator, weak model] point in
                guard let model else { return nil }
                if !model.isIslandVisible,
                   self?.systemAVHUDPresenter.visibleFrame?.contains(point) == true {
                    return IslandGestureHitContext(
                        target: IslandGestureTarget(
                            zone: .collapsed,
                            hasDismissibleNotice: true
                        ),
                        dismissalIDs: [],
                        dismissesAppTransientMessage: false,
                        dismissesSystemAVHUD: true,
                        pointerLocation: point
                    )
                }
                if let hit = self?.noticePresenter?.compactGestureTarget(at: point) {
                    return hit
                }
                return IslandGestureHitContext.collapsedTransientMessageContext(
                    at: point,
                    activeLayout: coordinator?.activeLayout,
                    hasTransientMessage: model.transientMessage != nil,
                    isIslandVisible: model.isIslandVisible
                )
            },
            onAction: { [weak self, weak model] action, context in
                guard let self, let model else { return }
                switch action {
                case let .switchModule(step):
                    model.selectAdjacentModule(in: step == .next ? .next : .previous, isRightToLeft: false)
                case let .mediaTrack(step):
                    _ = model.media.send(step == .next ? .next : .previous)
                case .dismissNotice:
                    if context.dismissesSystemAVHUD {
                        model.systemAVControls.clearHUD()
                    } else if !context.dismissalIDs.isEmpty {
                        self.noticePresenter?.dismissNotices(ids: context.dismissalIDs)
                    } else if context.dismissesAppTransientMessage {
                        model.transientMessage = nil
                    }
                }
            }
        )
        gestureMonitor.setEnabled(model.settingsStore.settings.hasAnyIslandGestureEnabled)
        islandGestureMonitor = gestureMonitor
        observeSystemAVHUD(model)
        configureMainMenu()
        registerScreenshotHotkeys()
        model.onScreenRecordingRequested = { [weak self] in self?.showScreenRecording() }
        model.onSettingsRequested = { [weak self] section in
            guard let self else { return }
            if let section {
                let input = self.settingsInput ?? SettingsInput()
                input.select(section)
                self.settingsInput = input
            }
            self.showSettings()
        }
        model.onShelfVideosRequested = { [weak self] urls, libraryOnly in
            guard let self else { throw ShelfContextActionError.studioUnavailable }
            try await recordingStudio().importShelfVideos(urls, libraryOnly: libraryOnly)
        }
        model.onShelfImagesRequested = { [weak self, weak model] urls, operation in
            guard let self, let model else { throw ShelfContextActionError.imageToolsUnavailable }
            let input = settingsInput ?? SettingsInput()
            guard !input.imageRecognition.isProcessing else {
                throw ShelfContextActionError.imageToolsUnavailable
            }
            try input.imageTools.receiveShelfInputs(urls, shelf: model.shelf)
            input.imageRecognition.clear()
            input.select(.imageTools, searchTarget: .imageOperation(operation))
            settingsInput = input
            showSettings()
        }
        registerRecordingHotkeys()
        commandPalette = CommandPaletteController(
            settingsStore: model.settingsStore, languageStore: model.languageStore, agent: model.aiAgent,
            enabledPlugins: { [weak model] in model?.enabledPluginSections ?? [] },
            canPresent: { [weak self, weak model] in
                guard let self, let model else { return false }
                return !self.isTerminating && !self.isScreenshotSessionActive
                    && self.lockScreenOverlayController?.isScreenLocked != true
                    && self.islandPlacementController?.isSelecting != true
                    && !model.voiceInput.isCapturingInput
            },
            perform: { [weak self, weak model] action in
                guard let model else { return }
                self?.performCommandPaletteAction(action, model: model)
            },
            feedback: { [weak model] message in model?.transientMessage = message },
            registrationResult: { [weak self] result in
                self?.reportGlobalHotkeyRegistration(result, actionName: AppLocalization.text("命令面板"))
            }
        )
        model.glide.start(monitor: model.aiMonitor)
        startSystemScreenshotMonitoring()
        syncAppStatusItem()
        syncMonitorStatusItems(force: true)

        model.languageStore.$language
            .removeDuplicates()
            .dropFirst()
            .sink { [weak self] _ in
                self?.refreshLocalizedChrome()
            }
            .store(in: &cancellables)

        model.systemMonitor.$snapshot
            .sink { [weak self] _ in
                Task { @MainActor [weak self] in self?.syncMonitorStatusItems() }
            }
            .store(in: &cancellables)

        model.battery.$snapshot
            .map(MenuBarIconBatteryStatus.init)
            .removeDuplicates()
            .sink { [weak self] _ in
                Task { @MainActor [weak self] in self?.syncMonitorStatusItems(force: true) }
            }
            .store(in: &cancellables)

        model.audioOutput.$selectedDevice
            .sink { [weak self] _ in
                Task { @MainActor [weak self] in self?.syncMonitorStatusItems(force: true) }
            }
            .store(in: &cancellables)

        NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)
            .sink { [weak self] _ in
                Task { @MainActor [weak self] in self?.syncMonitorStatusItems(force: true) }
            }
            .store(in: &cancellables)

        model.$systemMonitorHeadphoneTransient
            .sink { [weak self] _ in
                Task { @MainActor [weak self] in self?.syncMonitorStatusItems(force: true) }
            }
            .store(in: &cancellables)

        model.settingsStore.$settings
            .map { [$0.hoverActivationEnabled, $0.userCareEnabled] }
            .removeDuplicates()
            .sink { [weak self] _ in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    self.updateOverlayRuntime()
                }
            }
            .store(in: &cancellables)

        model.settingsStore.$settings
            .map(\.islandCollapsedOnTop)
            .removeDuplicates()
            .sink { [weak self] onTop in
                Task { @MainActor [weak self] in
                    self?.overlayCoordinator?.setCollapsedOnTop(onTop)
                }
            }
            .store(in: &cancellables)

        model.settingsStore.$settings
            .map(\.hasAnyIslandGestureEnabled)
            .removeDuplicates()
            .sink { [weak self] enabled in
                Task { @MainActor [weak self] in
                    self?.islandGestureMonitor?.setEnabled(enabled)
                }
            }
            .store(in: &cancellables)

        model.settingsStore.$settings
            .map(\.islandVisualStyle)
            .removeDuplicates()
            .sink { [weak self] style in
                Task { @MainActor [weak self] in
                    self?.overlayCoordinator?.setKeepsNativeGlassActive(style == .transparent)
                }
            }
            .store(in: &cancellables)

        model.settingsStore.$settings
            .map(\.islandScreenConfiguration)
            .removeDuplicates()
            .sink { [weak coordinator] configuration in
                Task { @MainActor in
                    coordinator?.updatePlacement(
                        layoutStyle: configuration.layoutStyle,
                        placement: configuration.placement,
                        pillSize: configuration.pillSize,
                        edgeInset: configuration.edgeInset,
                        displaySettings: configuration.displaySettings
                    )
                }
            }
            .store(in: &cancellables)

        model.settingsStore.$settings
            .removeDuplicates {
                $0.screenshotEnabled == $1.screenshotEnabled
                    && $0.screenshotHotkey == $1.screenshotHotkey
                    && $0.screenshotLongHotkey == $1.screenshotLongHotkey
            }
            .dropFirst()
            .sink { [weak self] settings in
                self?.registerScreenshotHotkeys(settings: settings)
            }
            .store(in: &cancellables)

        model.$voiceInputInputMonitoringAccessGranted
            .removeDuplicates()
            .dropFirst()
            .sink { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.registerScreenshotHotkeys()
                    self?.registerRecordingHotkeys()
                }
            }
            .store(in: &cancellables)

        model.settingsStore.$settings
            .removeDuplicates {
                $0.screenRecordingEnabled == $1.screenRecordingEnabled
                    && $0.screenRecordingHotkeys == $1.screenRecordingHotkeys
                    && $0.screenshotEnabled == $1.screenshotEnabled
                    && $0.screenshotHotkey == $1.screenshotHotkey
                    && $0.screenshotLongHotkey == $1.screenshotLongHotkey
                    && $0.voiceInputEnabled == $1.voiceInputEnabled
                    && $0.activeVoiceInputBindings == $1.activeVoiceInputBindings
                    && $0.clipboardAssistantEnabled == $1.clipboardAssistantEnabled
                    && $0.clipboardAssistantTriggerConfiguration == $1.clipboardAssistantTriggerConfiguration
                    && $0.clipboardAssistantDismissConfiguration == $1.clipboardAssistantDismissConfiguration
            }
            .dropFirst()
            .sink { [weak self] settings in self?.registerRecordingHotkeys(settings: settings) }
            .store(in: &cancellables)

        model.settingsStore.$settings
            .map(\.petEnabled)
            .removeDuplicates()
            .sink { [weak self, weak coordinator] enabled in
                Task { @MainActor [weak self] in
                    guard let self, !self.isTerminating else { return }
                    coordinator?.setPersistentContentVisible(enabled)
                    if enabled {
                        self.petController?.start()
                    } else {
                        self.petController?.stop()
                    }
                    self.updateOverlayRuntime()
                }
            }
            .store(in: &cancellables)

        Publishers.MergeMany(
            model.settingsStore.$settings.map { _ in () }.eraseToAnyPublisher(),
            petController.$sprite.map { _ in () }.eraseToAnyPublisher()
        )
        .sink { [weak coordinator] _ in
            Task { @MainActor in
                coordinator?.refreshPersistentPanels()
            }
        }
        .store(in: &cancellables)

        model.$isSharingPickerVisible
            .removeDuplicates()
            .sink { [weak coordinator] visible in
                Task { @MainActor in
                    coordinator?.setTransientInteractionVisible(visible)
                }
            }
            .store(in: &cancellables)

        model.settingsStore.$settings
            .sink { [weak self] settings in
                Task { @MainActor [weak self] in
                    self?.noticePresenter?.setDisplayIDs(settings.activityNoticeDisplayIDs)
                    self?.syncAppStatusItem()
                    self?.syncMonitorStatusItems(force: true)
                }
            }
            .store(in: &cancellables)

        // Every page accepts navigation after a deliberate click; only pinned text surfaces claim focus automatically.
        Publishers.CombineLatest4(
            model.$selectedModule,
            model.$isIslandVisible,
            model.$isTeleprompterPresented,
            model.glide.$isPresented.combineLatest(model.glide.$presentationMode, model.glide.$islandPlacement)
        )
        .sink { [weak coordinator] module, visible, isTeleprompterPresented, glide in
            Task { @MainActor in
                let mainGlide = glide.0 && glide.2 == .inPlace
                let voiceOnly = mainGlide && glide.1 == .voiceOnly
                coordinator?.setAllowsKeyWindow(
                    visible && !voiceOnly,
                    focusesKeyboardInputSurface: module.allowsIslandKeyboardFocus || isTeleprompterPresented || mainGlide
                )
            }
        }
        .store(in: &cancellables)

        // Voice recording: expand the island to one row and show live transcription below.
        // Capture starts → save current panel size, switch to compact size, expand the island.
        // Capture ends → restore panel size and collapse the island.
        // Driven by the combined capture flag rather than `$isRecording`: the surface has to be on
        // screen from the keypress, and the dictation engine needs up to a second to start recording.
        model.voiceInput.isCapturingInputPublisher
            .sink { [weak self] recording in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    if recording {
                        self.commandPalette?.dismiss()
                        let model = AppModel.shared
                        self.voiceRecordingSavedPanelGeometry = Self.expandedPanelGeometry(
                            for: model, isGlidePresented: model.glide.isPresented && model.glide.islandPlacement == .inPlace
                        )
                        // Direct resize (no two-phase): recording swaps layout instantly by design.
                        self.expandedSizeUpdateTask?.cancel()
                        self.pendingCompactPanelRestore = nil
                        self.overlayCoordinator?.setVoiceRecording(true)
                        let voiceDisplayID = self.overlayCoordinator?.activeDisplayID
                        self.voiceRecordingDisplayID = voiceDisplayID
                        self.noticePresenter?.setVoiceRecording(true, on: voiceDisplayID)
                        self.noticePresenter?.setVoiceProcessingDisplayID(voiceDisplayID)
                        // Read the collapsed pill metrics only after `setVoiceRecording` resolved the
                        // active display: before the island has ever been presented they still hold
                        // the launch defaults, which sizes the first take's surface wrong.
                        let recordingSize = IslandModuleLayout.compactSurface(
                            collapsedSize: model.collapsedIslandSize,
                            overflowWidth: model.collapsedOverflowWidth,
                            edge: model.islandEdge
                        ).panelSize
                        self.overlayCoordinator?.updateExpandedSize(recordingSize)
                        self.lastAppliedPanelGeometry = ExpandedPanelGeometry(size: recordingSize)
                    } else {
                        let model = AppModel.shared
                        self.overlayCoordinator?.setVoiceRecording(false)
                        if let saved = self.voiceRecordingSavedPanelGeometry {
                            self.voiceRecordingSavedPanelGeometry = nil
                            self.scheduleCompactPanelRestore(saved)
                        }
                        self.overlayCoordinator?.setPinned(model.isPinned)
                        self.noticePresenter?.setVoiceRecording(false)
                    }
                }
            }
            .store(in: &cancellables)

        // A collapsed transient message occupies the pill exactly like recording, so the status
        // wings and the pet panel give way for it too. The conditions mirror the view's own
        // `showsCompactTransientNotice`: an expanded panel keeps the message as a bottom bar with the
        // wings already suppressed by the expansion, and the mirror and teleprompter swallow it
        // entirely — suppressing anything for a message that never renders would be a regression.
        Self.compactTransientNoticePresentations(
            presentation: Publishers.CombineLatest(
                model.$transientMessage
                    .combineLatest(model.$isIslandVisible, model.$isMirrorPresented, model.$isTeleprompterPresented),
                model.glide.$isPresented.combineLatest(model.glide.$islandPlacement)
                    .map { $0 && $1 == .inPlace }
            )
            .map { base, isGlide in (base.0, base.1, base.2, base.3 || isGlide) }
            .eraseToAnyPublisher(),
            sweep: model.aiResultSweep.$current.eraseToAnyPublisher()
        )
        .combineLatest(model.$islandScreenLayout.map { $0?.displayID }.removeDuplicates())
        .sink { [weak self, weak coordinator] presentation, displayID in
            Task { @MainActor [weak self, weak coordinator] in
                self?.noticePresenter?.setTransientNoticePresented(presentation.isPresented, message: presentation.message, on: displayID)
                coordinator?.setTransientNoticePresented(presentation.isPresented)
                self?.updateSystemAVHUD()
            }
        }
        .store(in: &cancellables)

        // Disk-cleanup panels should remain above the collapsed island without becoming a global topmost window.
        model.$islandCollapseRequested
            .removeDuplicates()
            .filter { $0 }
            .sink { [weak coordinator] _ in
                Task { @MainActor in
                    coordinator?.collapseImmediately()
                    AppModel.shared.isPinned = false
                    AppModel.shared.islandCollapseRequested = false
                }
            }
            .store(in: &cancellables)

        // Clipboard assistant actions that land in an island module run while the island is still
        // collapsed; expanding here spares the user from hovering the notch themselves.
        model.$islandExpansionRequested
            .removeDuplicates()
            .filter { $0 }
            .sink { [weak coordinator] _ in
                Task { @MainActor in
                    coordinator?.showExpanded(at: NSEvent.mouseLocation)
                    AppModel.shared.refreshForExpansion()
                    AppModel.shared.islandExpansionRequested = false
                }
            }
            .store(in: &cancellables)

        #if DEBUG
            if MediaProcessingDebugState.isActive {
                let input = SettingsInput()
                input.select(MediaProcessingDebugState.settingSection, searchTarget: .imageOperation(.compress))
                settingsInput = input
                showSettings()
            }
        #endif
    }

    /// Typing statistics buffer in memory for up to 750ms, so the last keystrokes only survive
    /// if the flush completes before the process goes away. `applicationWillTerminate` is too
    /// late for that — it cannot await anything — hence the `.terminateLater` handshake here.
    func applicationShouldTerminate(
        _ application: NSApplication
    ) -> NSApplication.TerminateReply {
        let reply: NSApplication.TerminateReply
        if let screenRecordingController, !screenRecordingController.prepareToTerminate() {
            reply = .terminateCancel
        } else if let runningModel {
            reply = runningModel.keyboardSound.applicationShouldTerminate(application)
        } else {
            reply = .terminateNow
        }
        ApplicationTermination.receivedTerminationReply(reply)
        return reply
    }

    func applicationWillTerminate(_ notification: Notification) {
        isTerminating = true
        if let textEditingMonitor { NSEvent.removeMonitor(textEditingMonitor) }
        textEditingMonitor = nil
        onboardingLifecycle?.terminate()
        onboardingController?.close()
        onboardingController = nil
        guard let runningModel else { return }
        combinedIconReadTask?.cancel()
        expandedSizeUpdateTask?.cancel()
        fileShelfShakeController?.stop()
        islandPlacementController?.cancel()
        runningModel.onChooseIslandPlacement = nil
        contextNoteController?.stop()
        commandPalette?.stop()
        commandPalette = nil
        runningModel.agentChat.stopAll()
        runningModel.agentChat.flushPendingChanges()
        runningModel.orbit.stopAll()
        runningModel.orbit.flushPendingChanges()
        runningModel.glide.shutdown()
        runningModel.markdownVault.shutdown()
        glideSidePanelController?.hideImmediately()
        glideSidePanelController = nil
        lockScreenOverlayController?.stop()
        lidCloseController?.stop()
        systemScreenshotMonitor?.stop()
        systemScreenshotMonitor = nil
        runningModel.stop()
        systemAVHUDPresenter.hide()
        screenshotHotkeyManager.unregister()
        screenshotLongHotkeyManager.unregister()
        recordingHotkeyManagers.values.forEach { $0.unregister() }
        recordingHotkeyManagers.removeAll()
        screenRecordingController?.shutdown()
        screenRecordingController = nil
        runningModel.onScreenRecordingRequested = nil
        runningModel.onSettingsRequested = nil
        runningModel.onShelfVideosRequested = nil
        runningModel.onShelfImagesRequested = nil
        setScreenshotSessionActive(false)
        screenshotSelectionController?.cancel()
        screenshotEditorController?.close()
        let editorsToClose = additionalScreenshotEditors
        editorsToClose.forEach { $0.close() }
        screenshotEditorController = nil
        additionalScreenshotEditors.removeAll()
        noticePresenter?.stop()
        islandGestureMonitor?.stop()
        islandGestureMonitor = nil
        petController?.stop()
        overlayCoordinator?.stop()
        islandClipboardHandoffTask?.cancel()
        persistentPetRecycleTask?.cancel()
    }

    private func observeSystemAVHUD(_ model: AppModel) {
        model.systemAVControls.canPresentHUD = { [weak self, weak model] displayID in
            guard let self, let model, let layout = self.systemAVHUDLayout(for: displayID) else { return false }
            return self.noticePresenter?.prefersSystemAVHUD(
                createdAt: .now, on: layout.displayID, settings: model.settingsStore.settings.islandSettings(for: layout)
            ) == true
        }
        let updates = [
            model.systemAVControls.$hud.map { _ in () }.eraseToAnyPublisher(),
            model.$isIslandVisible.map { _ in () }.eraseToAnyPublisher(),
            model.$islandScreenLayout.map { _ in () }.eraseToAnyPublisher(),
            model.$isMirrorPresented.map { _ in () }.eraseToAnyPublisher(),
            model.$isTeleprompterPresented.map { _ in () }.eraseToAnyPublisher(),
            model.glide.$isPresented.map { _ in () }.eraseToAnyPublisher(),
            model.$isFirstLaunchOnboardingActive.map { _ in () }.eraseToAnyPublisher(),
            model.notices.$left.map { _ in () }.eraseToAnyPublisher(),
            model.notices.$right.map { _ in () }.eraseToAnyPublisher(),
            model.settingsStore.$settings.map { _ in () }.eraseToAnyPublisher(),
            model.aiResultSweep.$current.map { _ in () }.eraseToAnyPublisher(),
            model.$islandHasSystemMonitorIcons.removeDuplicates().map { _ in () }.eraseToAnyPublisher(),
            model.voiceInput.isCapturingInputPublisher.map { _ in () }.eraseToAnyPublisher(),
            NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)
                .map { _ in () }.eraseToAnyPublisher()
        ]
        Publishers.MergeMany(updates)
            .sink { [weak self] in
                Task { @MainActor [weak self] in self?.updateSystemAVHUD() }
            }
            .store(in: &cancellables)
    }

    private func systemAVHUDLayout(for displayID: CGDirectDisplayID?) -> ScreenOverlayLayout? {
        guard let model = runningModel, !isTerminating, !isScreenshotSessionActive, !isClipboardPresentationActive,
              lockScreenOverlayController?.isScreenLocked != true, islandPlacementController?.isSelecting != true,
              !model.voiceInput.isCapturingInput, !model.isMirrorPresented, !model.isTeleprompterPresented,
              !(model.glide.isPresented && model.glide.islandPlacement == .inPlace),
              !model.isFirstLaunchOnboardingActive else { return nil }
        let layouts = overlayCoordinator?.layouts(for: NSScreen.screens.compactMap(ScreenSnapshot.init(screen:)),
                                                  configuration: model.settingsStore.settings.islandScreenConfiguration) ?? []
        if let displayID { return layouts.first { $0.displayID == displayID } }
        let point = NSEvent.mouseLocation
        return layouts.first { $0.screenFrame.contains(point) }
            ?? layouts.first { $0.displayID == overlayCoordinator?.activeDisplayID } ?? layouts.first
    }

    private func updateSystemAVHUD() {
        guard !isScreenshotLiveCaptureActive else { return }
        guard let model = runningModel else { return }
        var hudDisplayID: UInt32?
        var muteBubbleDisplayID: UInt32?
        defer {
            noticePresenter?.setSystemAVHUDDisplayID(hudDisplayID, microphoneMutedOn: muteBubbleDisplayID)
            overlayCoordinator?.setSystemAVHUDDisplayID(hudDisplayID)
        }
        guard let hud = model.systemAVControls.hud else {
            systemAVHUDPresenter.hide()
            return
        }
        guard let layout = systemAVHUDLayout(for: hud.displayID) else {
            model.systemAVControls.clearHUD()
            systemAVHUDPresenter.hide()
            return
        }
        let settings = model.settingsStore.settings.islandSettings(for: layout)
        guard noticePresenter?.prefersSystemAVHUD(createdAt: hud.createdAt, on: layout.displayID, settings: settings) == true else {
            systemAVHUDPresenter.hide()
            return
        }
        if hud.value == .microphoneMuted(true),
           CollapsedIslandBubbles.isEnabled(in: CollapsedIslandBubbleDebug.settings(settings)) {
            muteBubbleDisplayID = layout.displayID
            systemAVHUDPresenter.hide()
            return
        }
        hudDisplayID = layout.displayID
        systemAVHUDPresenter.show(
            hud, layout: layout, settings: settings, languageStore: model.languageStore
        )
    }

    private func updateOverlayRuntime() {
        guard !isTerminating, let model = runningModel, let coordinator = overlayCoordinator else { return }
        let settings = model.settingsStore.settings
        let policy = FirstLaunchOnboardingRuntimePolicy(
            isOnboardingActive: onboardingLifecycle?.isPresenting == true,
            hoverActivationEnabled: settings.hoverActivationEnabled,
            petEnabled: settings.petEnabled,
            isPinned: model.isPinned || model.isMirrorPresented || model.isTeleprompterPresented
                || (model.glide.isPresented && model.glide.islandPlacement == .inPlace)
        )
        coordinator.setCollapsedOnTop(settings.islandCollapsedOnTop)
        if policy.shouldRun || settings.userCareEnabled {
            coordinator.start()
            coordinator.setOnboardingActive(policy.isOnboardingActive)
        } else {
            coordinator.setOnboardingActive(false)
            coordinator.stop()
        }
    }

    private func syncGlidePresentation() {
        guard !isTerminating, let model = runningModel else { return }
        let presented = model.glide.isPresented
        let mode = model.glide.presentationMode
        let justPresented = presented && !wasGlidePresented
        let switchedToComposer = presented && lastGlideMode == .voiceOnly && mode == .composer
        wasGlidePresented = presented
        lastGlideMode = mode

        guard presented else {
            glideSidePanelController?.hide()
            if glideInMainIsland {
                glideInMainIsland = false
                if let coordinator = overlayCoordinator,
                   !model.isPinned, !model.isMirrorPresented, !model.isTeleprompterPresented {
                    foldGlidePanel(on: coordinator, restoring: Self.expandedPanelGeometry(for: model, isGlidePresented: false))
                }
            }
            return
        }

        guard let coordinator = overlayCoordinator else { return }
        let anchorPoint = model.glide.presentationPoint ?? NSEvent.mouseLocation
        let screens = NSScreen.screens.compactMap(ScreenSnapshot.init(screen:))
        let layouts = coordinator.layouts(for: screens, configuration: model.settingsStore.settings.islandScreenConfiguration)
        guard let layout = layouts.first(where: { $0.screenFrame.contains(anchorPoint) })
            ?? layouts.first(where: { $0.displayID == coordinator.activeDisplayID })
            ?? layouts.first else { return }
        let displayID = layout.displayID
        let excluding: Set<String> = [GlidePlugin.id, "ai-active-harness-\(GlidePlugin.id)"]
        let hasExpandedOther = model.isMirrorPresented || model.isTeleprompterPresented
            || (model.isIslandVisible && !glideInMainIsland)
            || model.voiceInput.isCapturingInput
            || model.transientMessage != nil
        let hasCompactOther = noticePresenter?.hasOtherCompactContent(on: displayID, excludingNoticeIDs: excluding) == true
        let targetPlacement = GlideSidePanelLayout.placement(hasOtherIslandContent: hasExpandedOther || hasCompactOther)

        if targetPlacement == .belowIsland {
            let wasInMain = glideInMainIsland
            glideInMainIsland = false
            model.glide.updateIslandPlacement(.belowIsland)
            if wasInMain {
                coordinator.releaseKeyboardFocus()
                if !model.isPinned, !model.isMirrorPresented, !model.isTeleprompterPresented {
                    foldGlidePanel(on: coordinator, restoring: Self.expandedPanelGeometry(for: model, isGlidePresented: false))
                } else {
                    coordinator.setPinned(model.isPinned || model.isMirrorPresented || model.isTeleprompterPresented)
                }
            }
            let sideSize = GlideSidePanelLayout.panelSize(
                for: layout,
                compactBarFrame: noticePresenter?.compactBarFrame(on: displayID),
                hasSelectedTarget: model.glide.selectedTarget != nil
            )
            let isExpanded = (model.isIslandVisible && !wasInMain) || model.isMirrorPresented || model.isTeleprompterPresented
            let islandFrame = GlideSidePanelLayout.anchorFrame(
                for: layout,
                isIslandExpanded: isExpanded,
                activeLayout: coordinator.activeLayout,
                occupiedCompactFrame: noticePresenter?.occupiedCompactFrame(on: displayID),
                panelWidth: sideSize.width
            )
            let sideFrame = GlideSidePanelLayout.frame(
                panelSize: sideSize,
                islandFrame: islandFrame,
                screenFrame: layout.screenFrame
            )
            if glideSidePanelController == nil {
                glideSidePanelController = GlideSidePanelController()
            }
            let allowsKey = mode != .voiceOnly
            glideSidePanelController?.show(
                plugin: model.glide,
                settingsStore: model.settingsStore,
                languageStore: model.languageStore,
                frame: sideFrame,
                anchorFrame: islandFrame,
                screenFrame: layout.screenFrame,
                displayID: displayID,
                allowsKeyWindow: allowsKey,
                focusInput: allowsKey && (justPresented || switchedToComposer)
            )
        } else {
            glideSidePanelController?.hide()
            let wasInMain = glideInMainIsland
            glideInMainIsland = true
            model.glide.updateIslandPlacement(.inPlace)
            if !wasInMain || lastAppliedPanelGeometry?.size != IslandModuleLayout.glide.panelSize {
                prepareGlidePanel(on: coordinator)
            }
            coordinator.start()
            coordinator.selectActiveDisplay(at: anchorPoint)
            coordinator.setPinned(true)
        }
    }

    func prepareGlidePanel(on coordinator: OverlayCoordinator) {
        pendingCompactPanelRestore = nil
        expandedSizeUpdateTask?.cancel()
        let size = IslandModuleLayout.glide.panelSize
        coordinator.updateExpandedSize(size)
        lastAppliedPanelGeometry = ExpandedPanelGeometry(size: size)
    }

    func foldGlidePanel(on coordinator: OverlayCoordinator, restoring geometry: ExpandedPanelGeometry) {
        // Fold with the tool still mounted so the underlying module never gets an expanded frame.
        coordinator.collapseImmediately()
        scheduleCompactPanelRestore(geometry)
    }

    /// Keeps the compact panel size until the pill folds back into the notch.
    ///
    /// The module panel is wider than the compact surface and reserves a pet slot on one side, so
    /// restoring it re-offsets the surface from the panel center. That offset is compensated by the
    /// reveal mask's collapsed center offset — but the two run on different clocks (`surfaceResize`
    /// for the layout, `islandRecycle` for the fold), so applying it while the fold is on screen
    /// drags the pill sideways before it reaches the notch.
    private func scheduleCompactPanelRestore(_ geometry: ExpandedPanelGeometry) {
        pendingCompactPanelRestore = geometry
        expandedSizeUpdateTask?.cancel()
        expandedSizeUpdateTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: ZislaMotion.islandRecycleSettleDelay)
            guard !Task.isCancelled, let self else { return }
            self.expandedSizeUpdateTask = nil
            self.flushCompactPanelRestore(on: self.overlayCoordinator)
        }
    }

    /// Applies the deferred size early: whatever just expanded the island needs the full panel frame
    /// now, and there is no fold left to protect.
    func flushCompactPanelRestore(on coordinator: OverlayCoordinator?) {
        guard let geometry = pendingCompactPanelRestore else { return }
        pendingCompactPanelRestore = nil
        coordinator?.updateExpandedSize(geometry.size, centerOffsetX: geometry.centerOffsetX)
        lastAppliedPanelGeometry = geometry
    }

    func updateExpandedPanelSize(
        _ geometry: ExpandedPanelGeometry, duringVoiceRecording recording: Bool, coordinator: OverlayCoordinator?
    ) {
        if recording {
            voiceRecordingSavedPanelGeometry = geometry
            return
        }
        if pendingCompactPanelRestore != nil {
            pendingCompactPanelRestore = geometry
            return
        }
        scheduleExpandedSizeUpdate(geometry, coordinator: coordinator)
    }

    private func scheduleExpandedSizeUpdate(
        _ geometry: ExpandedPanelGeometry,
        coordinator: OverlayCoordinator?
    ) {
        expandedSizeUpdateTask?.cancel()
        expandedSizeUpdateTask = Task { @MainActor [weak self, weak coordinator] in
            // Defer module button event handling to the next run-loop turn before resizing the NSPanel
            // frame, avoiding a spurious "mouse exited" AppKit hit-test triggered mid-click.
            // For rapid module switches, only the last size is applied.
            await Task.yield()
            guard !Task.isCancelled, let coordinator else { return }
            // Two-phase resize: the panel window itself never animates (see IslandPanel.resize),
            // so first grow it to the union of current and target sizes, giving the SwiftUI
            // surface spring full drawing room in both directions. Once the spring has settled,
            // tighten the panel down to the exact target so pointer tracking stays accurate.
            let current = self?.lastAppliedPanelGeometry
            let union = ExpandedPanelGeometry(
                size: CGSize(
                    width: max(geometry.size.width, current?.size.width ?? 0),
                    height: max(geometry.size.height, current?.size.height ?? 0)
                ),
                centerOffsetX: geometry.centerOffsetX
            )
            if union != current {
                coordinator.updateExpandedSize(union.size, centerOffsetX: union.centerOffsetX)
                self?.lastAppliedPanelGeometry = union
            }
            if union != geometry {
                try? await Task.sleep(for: ZislaMotion.surfaceResizeSettleDelay)
                guard !Task.isCancelled else { return }
                coordinator.updateExpandedSize(geometry.size, centerOffsetX: geometry.centerOffsetX)
                self?.lastAppliedPanelGeometry = geometry
            }
            self?.expandedSizeUpdateTask = nil
        }
    }

    nonisolated static func expandedPanelSize(
        module: IslandModule,
        isMirrorPresented: Bool,
        isTeleprompterPresented: Bool,
        isGlidePresented: Bool = false,
        dashboardCardCount: Int,
        includesPet: Bool,
        layoutStyle: IslandLayoutStyle = .notch,
        contentTopInset: CGFloat = IslandDashboardLayout.contentTopInset,
        controlStyle: IslandControlStyle = .flat
    ) -> IslandModuleLayout {
        if isMirrorPresented { return .mirror }
        if isTeleprompterPresented { return .teleprompter }
        if isGlidePresented { return .glide }
        let layout = IslandModuleLayout.resolved(
            for: module,
            dashboardCardCount: dashboardCardCount,
            contentTopInset: contentTopInset,
            controlStyle: controlStyle
        )
        return IslandModuleLayout(
            islandSize: layout.islandSize,
            panelSize: ExpandedPetLayout.panelSize(
                for: layout.panelSize,
                includesPet: includesPet && layoutStyle == .notch
            )
        )
    }

    nonisolated static func compactTransientNoticePresentations(
        presentation: AnyPublisher<(String?, Bool, Bool, Bool), Never>,
        sweep: AnyPublisher<AIResultSweep?, Never>
    ) -> AnyPublisher<(message: String?, isPresented: Bool), Never> {
        presentation.combineLatest(sweep)
            .map { state, sweep in
                let (message, islandVisible, mirror, teleprompter) = state
                let visibleMessage = islandVisible || mirror || teleprompter
                    ? nil : AIResultSweepController.presentationMessage(message, sweep: sweep)
                return (message: message, isPresented: visibleMessage != nil)
            }
            .removeDuplicates { $0.message == $1.message && $0.isPresented == $1.isPresented }
            .eraseToAnyPublisher()
    }

    struct ExpandedPanelGeometry: Equatable {
        let size: CGSize
        var centerOffsetX: CGFloat = 0
    }

    private static func expandedPanelGeometry(for model: AppModel, isGlidePresented: Bool) -> ExpandedPanelGeometry {
        let settings = model.settingsStore.settings
        let style = model.islandScreenLayout?.style ?? settings.islandLayoutStyle
        return expandedPanelGeometry(
            module: model.selectedModule,
            isMirrorPresented: model.isMirrorPresented,
            isTeleprompterPresented: model.isTeleprompterPresented,
            isGlidePresented: isGlidePresented,
            dashboardCardCount: model.dashboardCardCount,
            includesPet: settings.petEnabled,
            petSide: settings.petSide,
            layoutStyle: style,
            contentTopInset: IslandRootView.contentTopInset(layoutStyle: style, screenLayout: model.islandScreenLayout),
            controlStyle: settings.islandControlStyle
        )
    }

    nonisolated static func expandedPanelGeometry(
        module: IslandModule,
        isMirrorPresented: Bool,
        isTeleprompterPresented: Bool,
        isGlidePresented: Bool = false,
        dashboardCardCount: Int,
        includesPet: Bool,
        petSide: PetSide,
        layoutStyle: IslandLayoutStyle = .notch,
        contentTopInset: CGFloat = IslandDashboardLayout.contentTopInset,
        controlStyle: IslandControlStyle = .flat
    ) -> ExpandedPanelGeometry {
        let layout = expandedPanelSize(
            module: module, isMirrorPresented: isMirrorPresented,
            isTeleprompterPresented: isTeleprompterPresented, isGlidePresented: isGlidePresented,
            dashboardCardCount: dashboardCardCount,
            includesPet: includesPet, layoutStyle: layoutStyle,
            contentTopInset: contentTopInset, controlStyle: controlStyle
        )
        return ExpandedPanelGeometry(
            size: layout.panelSize,
            centerOffsetX: (layout.panelSize.width - layout.islandSize.width) / 2
                * (petSide == .right ? 1 : -1)
        )
    }

    nonisolated static func expandedPanelGeometries(
        presentation: AnyPublisher<(IslandModule, Bool, Bool, Int), Never>,
        settings: AnyPublisher<FeatureSettings, Never>,
        screenLayout: AnyPublisher<ScreenOverlayLayout?, Never>
    ) -> AnyPublisher<ExpandedPanelGeometry, Never> {
        expandedPanelGeometries(
            presentation: presentation.map { ($0.0, $0.1, $0.2, $0.3, false) }.eraseToAnyPublisher(),
            settings: settings,
            screenLayout: screenLayout
        )
    }

    nonisolated static func expandedPanelGeometries(
        presentation: AnyPublisher<(IslandModule, Bool, Bool, Int, Bool), Never>,
        settings: AnyPublisher<FeatureSettings, Never>,
        screenLayout: AnyPublisher<ScreenOverlayLayout?, Never>
    ) -> AnyPublisher<ExpandedPanelGeometry, Never> {
        Publishers.CombineLatest3(presentation, settings, screenLayout)
            .map { state, settings, layout in
                let (module, mirror, teleprompter, cardCount, glide) = state
                return Self.expandedPanelGeometry(
                    module: module, isMirrorPresented: mirror,
                    isTeleprompterPresented: teleprompter, isGlidePresented: glide,
                    dashboardCardCount: cardCount,
                    includesPet: settings.petEnabled, petSide: settings.petSide,
                    layoutStyle: layout?.style ?? settings.islandLayoutStyle,
                    contentTopInset: IslandRootView.contentTopInset(
                        layoutStyle: layout?.style ?? settings.islandLayoutStyle, screenLayout: layout
                    ),
                    controlStyle: settings.islandControlStyle
                )
            }
            .removeDuplicates()
            .eraseToAnyPublisher()
    }

    func configureTextEditingCommands() {
        textEditingMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            TextEditingCommands.handle(event)
        }
    }

    private func configureMainMenu() {
        let mainMenu = NSMenu()

        let applicationMenuItem = NSMenuItem(title: "zisla", action: nil, keyEquivalent: "")
        let applicationMenu = NSMenu(title: "zisla")
        let quitItem = applicationMenu.addItem(
            withTitle: localized("退出 zisla"),
            action: #selector(quit),
            keyEquivalent: "q"
        )
        quitItem.target = self
        quitItem.keyEquivalentModifierMask = .command
        let screenshotItem = applicationMenu.insertItem(
            withTitle: localized("截图"),
            action: #selector(startScreenshot),
            keyEquivalent: "",
            at: 0
        )
        screenshotItem.target = self
        let pinItem = applicationMenu.insertItem(
            withTitle: localized("钉图"),
            action: #selector(startPinnedScreenshot),
            keyEquivalent: "",
            at: 1
        )
        pinItem.target = self
        applicationMenuItem.submenu = applicationMenu
        mainMenu.addItem(applicationMenuItem)

        let recordingMenuItem = NSMenuItem(title: localized("录屏"), action: nil, keyEquivalent: "")
        let recordingMenu = NSMenu(title: localized("录屏"))
        for action in RecordingShortcutAction.allCases {
            let item = recordingMenu.addItem(withTitle: localized(action.title),
                                             action: #selector(performRecordingMenuAction(_:)), keyEquivalent: "")
            item.tag = action.rawValue
            item.target = self
        }
        recordingMenuItem.submenu = recordingMenu
        mainMenu.addItem(recordingMenuItem)

        let windowMenuItem = NSMenuItem(title: localized("窗口"), action: nil, keyEquivalent: "")
        let windowMenu = NSMenu(title: localized("窗口"))
        let minimizeItem = windowMenu.addItem(
            withTitle: localized("最小化"),
            action: #selector(NSWindow.miniaturize(_:)),
            keyEquivalent: "m"
        )
        minimizeItem.keyEquivalentModifierMask = .command
        let closeItem = windowMenu.addItem(
            withTitle: localized("关闭窗口"),
            action: #selector(NSWindow.performClose(_:)),
            keyEquivalent: "w"
        )
        closeItem.keyEquivalentModifierMask = .command
        windowMenuItem.submenu = windowMenu
        mainMenu.addItem(windowMenuItem)

        NSApp.mainMenu = mainMenu
    }

    private func configureApplicationIconUpdates(model: AppModel) {
        model.settingsStore.$settings
            .map(\.appearanceMode)
            .removeDuplicates()
            .sink { [weak self] mode in
                Task { @MainActor [weak self] in
                    self?.syncApplicationIcon(mode: mode)
                }
            }
            .store(in: &cancellables)

        effectiveAppearanceObservation = NSApp.observe(
            \.effectiveAppearance,
            options: [.initial, .new]
        ) { [weak self, weak model] _, _ in
            Task { @MainActor [weak self, weak model] in
                guard let model else { return }
                self?.syncApplicationIcon(mode: model.settingsStore.settings.appearanceMode)
                self?.syncMonitorStatusItems(force: true)
            }
        }
    }

    private func syncApplicationIcon(mode: AppearanceMode) {
        let systemIsDark = NSApp.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        let theme = ApplicationIconTheme.resolve(mode: mode, systemIsDark: systemIsDark)
        guard currentApplicationIconTheme != theme else { return }
        let resourceName = theme == .night ? "AppIconNight" : "AppIcon"
        guard let url = Bundle.main.url(forResource: resourceName, withExtension: "icns"),
              let image = NSImage(contentsOf: url)
        else { return }
        currentApplicationIconTheme = theme
        NSApp.applicationIconImage = image
        syncStatusItemImage()
    }

    private func syncStatusItemImage() {
        guard let image = NSApp.applicationIconImage?.copy() as? NSImage else { return }
        image.size = NSSize(width: 18, height: 18)
        image.isTemplate = false
        statusItem?.button?.image = image
    }

    private func syncAppStatusItem() {
        guard AppModel.shared.settingsStore.settings.menuBarAppIconEnabled else {
            if let statusItem {
                NSStatusBar.system.removeStatusItem(statusItem)
                self.statusItem = nil
            }
            return
        }
        guard statusItem == nil else { return }
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "capsule.inset.filled", accessibilityDescription: "zisla")
        let menu = NSMenu()
        menu.addItem(withTitle: localized("显示灵动岛"), action: #selector(showIsland), keyEquivalent: "")
        menu.addItem(withTitle: localized("截图"), action: #selector(startScreenshot), keyEquivalent: "")
        let queueItem = NSMenuItem(title: localized("剪贴板顺序粘贴"), action: nil, keyEquivalent: "")
        queueItem.submenu = NSMenu()
        menu.addItem(queueItem)
        clipboardPasteQueueMenuItem = queueItem
        menu.delegate = self
        menu.addItem(withTitle: localized("录屏工作室"), action: #selector(showScreenRecording), keyEquivalent: "")
        menu.addItem(withTitle: localized("系统监控"), action: #selector(showSystemMonitor), keyEquivalent: "")
        menu.addItem(withTitle: localized("设置..."), action: #selector(showSettings), keyEquivalent: ",")
        menu.addItem(withTitle: localized("检查更新"), action: #selector(checkUpdates), keyEquivalent: "")
        menu.addItem(.separator())
        menu.addItem(withTitle: localized("退出 zisla"), action: #selector(quit), keyEquivalent: "q")
        menu.items.forEach { $0.target = self }
        item.menu = menu
        statusItem = item
        syncStatusItemImage()
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        let model = AppModel.shared
        let settings = model.settingsStore.settings
        guard menu === statusItem?.menu, let queueItem = clipboardPasteQueueMenuItem,
              let queueMenu = queueItem.submenu else { return }
        queueItem.isHidden = !settings.clipboardPasteQueueEnabled
        guard !queueItem.isHidden else { return }

        let queue = model.clipboardPasteQueue
        queueMenu.removeAllItems()
        let locale = model.languageStore.language.locale
        queueMenu.addItem(withTitle: ClipboardPasteQueuePresentation.stateText(queue.state, locale: locale),
                          action: nil, keyEquivalent: "")
        if let feedback = queue.feedback {
            queueMenu.addItem(withTitle: localized(ClipboardPasteQueuePresentation.feedbackKey(feedback)),
                              action: nil, keyEquivalent: "")
        }
        queueMenu.addItem(.separator())
        switch queue.state {
        case .idle:
            queueMenu.addItem(withTitle: localized("开始收集"), action: #selector(startClipboardPasteQueue), keyEquivalent: "")
        case .collecting:
            queueMenu.addItem(withTitle: localized("完成收集"), action: #selector(finishClipboardPasteQueue), keyEquivalent: "")
            queueMenu.addItem(withTitle: localized("取消队列"), action: #selector(cancelClipboardPasteQueue), keyEquivalent: "")
        case .ready:
            queueMenu.addItem(withTitle: localized("粘贴下一项"), action: #selector(pasteNextClipboardQueueItem), keyEquivalent: "")
            queueMenu.addItem(withTitle: localized("取消队列"), action: #selector(cancelClipboardPasteQueue), keyEquivalent: "")
        case .pasting:
            queueMenu.addItem(withTitle: localized("取消队列"), action: #selector(cancelClipboardPasteQueue), keyEquivalent: "")
        }
        if queue.feedback == .permissionRequired {
            queueMenu.addItem(withTitle: localized("打开系统设置"), action: #selector(openClipboardPasteQueuePermissions), keyEquivalent: "")
        }
        queueMenu.items.forEach { $0.target = self }
    }

    @objc private func startClipboardPasteQueue() { AppModel.shared.clipboardPasteQueue.start() }

    @objc private func finishClipboardPasteQueue() { AppModel.shared.clipboardPasteQueue.finish() }

    @objc private func cancelClipboardPasteQueue() { AppModel.shared.clipboardPasteQueue.cancel() }

    @objc private func pasteNextClipboardQueueItem() { AppModel.shared.pasteNextClipboardQueueItem() }

    @objc private func openClipboardPasteQueuePermissions() { AppModel.shared.openAssistantAccessibilitySettings() }

    private func syncMonitorStatusItems(force: Bool = false) {
        let now = Date()
        guard force || now.timeIntervalSince(lastMonitorStatusRefreshAt) >= 2 else { return }
        lastMonitorStatusRefreshAt = now
        let settings = AppModel.shared.settingsStore.settings
        let selected = settings.systemMonitorEnabled && settings.systemMonitorMenuBarLayout.individualEnabled
            ? settings.systemMonitorMenuBarMetrics : []
        syncMergedMonitorStatusItem(settings: settings)
        syncCombinedMonitorStatusItem(settings: settings)
        for metric in monitorStatusItems.keys.filter({ !selected.contains($0) }) {
            if let item = monitorStatusItems.removeValue(forKey: metric) {
                NSStatusBar.system.removeStatusItem(item)
            }
            monitorStatusItemStyles.removeValue(forKey: metric)
            monitorStatusTitles.removeValue(forKey: metric)
        }
        for metric in SystemMonitorMenuBarMetric.allCases where selected.contains(metric) {
            let item: NSStatusItem
            if let existing = monitorStatusItems[metric] {
                item = existing
            } else {
                item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
                item.button?.target = self
                item.button?.action = #selector(showSystemMonitor)
                monitorStatusItems[metric] = item
            }
            let style = settings.systemMonitorMenuBarDisplayStyle
            if monitorStatusItemStyles[metric] != style {
                configureMonitorStatusItem(item, metric: metric, style: style)
                monitorStatusItemStyles[metric] = style
                monitorStatusTitles.removeValue(forKey: metric)
                item.button?.toolTip = "\(SystemMonitorMenuBarPresentation.label(for: metric)): \(localized("点击打开系统监控"))"
            }
            let title = monitorStatusTitle(
                for: metric,
                snapshot: AppModel.shared.systemMonitor.snapshot,
                style: style
            )
            if style == .compact {
                let itemWidth = compactMonitorStatusItemWidth(for: metric, value: title)
                item.length = itemWidth
                if monitorStatusTitles[metric] != title {
                    item.button?.image = compactMonitorStatusImage(
                        value: title,
                        metric: metric,
                        itemWidth: itemWidth
                    )
                }
            } else {
                item.length = NSStatusItem.variableLength
                if monitorStatusTitles[metric] != title {
                    item.button?.title = title
                }
            }
            monitorStatusTitles[metric] = title
        }
        syncIslandStatusIcons()
    }

    private func syncIslandStatusIcons() {
        let settings = AppModel.shared.settingsStore.settings
        let metrics = SystemMonitorMenuBarMetric.allCases.compactMap { metric -> (SystemMonitorMenuBarMetric, NSStatusItem, String)? in
            guard let item = monitorStatusItems[metric] else { return nil }
            return (metric, item, monitorStatusTitle(for: metric, snapshot: AppModel.shared.systemMonitor.snapshot,
                                                     style: settings.systemMonitorMenuBarDisplayStyle))
        }
        let readings = SystemMonitorMenuBarRows.normalized(top: settings.systemMonitorMenuBarTopRow,
                                                           bottom: settings.systemMonitorMenuBarBottomRow).joined().map { metric in
            IslandStatusIcon.Reading(metric: metric,
                                     text: SystemMonitorCombinedMenuBarPresentation.value(metric, snapshot: AppModel.shared.systemMonitor.snapshot))
        }
        let displayIDs = NSScreen.screens.compactMap { ScreenSnapshot(screen: $0)?.persistentID }
        let destination = settings.supportsStatusIconsInIsland(on: displayIDs) ? settings.statusIconDestination : .menuBar
        let icons = IslandStatusIconRouting.update(destination: destination,
                                                   application: statusItem, metrics: metrics, stacked: mergedMonitorStatusItem, readings: readings,
                                                   combined: combinedMonitorStatusItem, style: settings.systemMonitorMenuBarDisplayStyle,
                                                   islandAppIconEnabled: settings.islandAppIconEnabled)
        let hasSystemMonitorIcons = icons.contains(where: \.isSystemMonitor)
        if AppModel.shared.islandHasSystemMonitorIcons != hasSystemMonitorIcons {
            AppModel.shared.islandHasSystemMonitorIcons = hasSystemMonitorIcons
        }
        noticePresenter?.setStatusIcons(icons)
    }

    private func syncMergedMonitorStatusItem(settings: FeatureSettings) {
        guard settings.systemMonitorEnabled, settings.systemMonitorMenuBarLayout.stackedEnabled else {
            if let item = mergedMonitorStatusItem {
                NSStatusBar.system.removeStatusItem(item)
                mergedMonitorStatusItem = nil
            }
            lastMergedMonitorRenderKey = nil
            return
        }
        if mergedMonitorStatusItem == nil {
            let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
            item.button?.target = self
            item.button?.action = #selector(showSystemMonitor)
            item.button?.imagePosition = .imageOnly
            item.button?.imageScaling = .scaleNone
            mergedMonitorStatusItem = item
            lastMergedMonitorRenderKey = nil
        }
        let rows = SystemMonitorCombinedMenuBarPresentation.rows(
            top: settings.systemMonitorMenuBarTopRow,
            bottom: settings.systemMonitorMenuBarBottomRow,
            snapshot: AppModel.shared.systemMonitor.snapshot,
            style: settings.systemMonitorMenuBarDisplayStyle
        )
        let renderKey = MergedMonitorRenderKey(rows: rows, style: settings.systemMonitorMenuBarDisplayStyle)
        if lastMergedMonitorRenderKey != renderKey {
            if let image = SystemMonitorMenuBarImageRenderer.stacked(rows: rows, style: settings.systemMonitorMenuBarDisplayStyle) {
                mergedMonitorStatusItem?.length = image.size.width + 2
                mergedMonitorStatusItem?.button?.image = image
                lastMergedMonitorRenderKey = renderKey
            }
        }
        let detailedRows = SystemMonitorCombinedMenuBarPresentation.rows(
            top: settings.systemMonitorMenuBarTopRow,
            bottom: settings.systemMonitorMenuBarBottomRow,
            snapshot: AppModel.shared.systemMonitor.snapshot,
            style: .detailed
        )
        mergedMonitorStatusItem?.button?.toolTip = detailedRows.joined(separator: "\n") + "\n" + localized("点击打开系统监控")
    }

    private func syncCombinedMonitorStatusItem(settings: FeatureSettings) {
        guard settings.systemMonitorEnabled, settings.systemMonitorMenuBarCombinedIconEnabled else {
            if let item = combinedMonitorStatusItem {
                NSStatusBar.system.removeStatusItem(item)
                combinedMonitorStatusItem = nil
            }
            lastCombinedMonitorRenderKey = nil
            combinedIconReadTask?.cancel()
            combinedIconReadTask = nil
            combinedIconLevels = MenuBarSystemLevels()
            return
        }
        if combinedMonitorStatusItem == nil {
            let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
            item.button?.target = self
            item.button?.action = #selector(showSystemMonitor)
            item.button?.imagePosition = .imageOnly
            combinedMonitorStatusItem = item
            lastCombinedMonitorRenderKey = nil
        }
        updateCombinedMonitorStatusImage(metric: settings.systemMonitorMenuBarCombinedIconMetric)
        guard combinedIconReadTask == nil else { return }
        let metric = settings.systemMonitorMenuBarCombinedIconMetric
        combinedIconReadTask = Task { [weak self] in
            let levels = await Task.detached(priority: .utility) {
                MenuBarSystemLevelReader.read(includeVolume: metric == .volume, includeBrightness: metric == .brightness)
            }.value
            guard !Task.isCancelled, let self else { return }
            self.combinedIconReadTask = nil
            let current = AppModel.shared.settingsStore.settings
            guard current.systemMonitorEnabled, current.systemMonitorMenuBarCombinedIconEnabled,
                  current.systemMonitorMenuBarCombinedIconMetric == metric else { return }
            self.combinedIconLevels = levels
            self.updateCombinedMonitorStatusImage(metric: metric)
            self.syncIslandStatusIcons()
        }
    }

    private func updateCombinedMonitorStatusImage(metric: SystemMonitorCombinedIconMetric) {
        guard let button = combinedMonitorStatusItem?.button else { return }
        let settings = AppModel.shared.settingsStore.settings
        let battery = AppModel.shared.battery.snapshot
        let audioOutput = AppModel.shared.audioOutput
        let connection = AppModel.shared.systemMonitorHeadphoneTransient.connection
        var headphoneOptions = settings.systemMonitorMenuBarHeadphoneOptions
        headphoneOptions.replacesNetworkIcon = headphoneOptions.replacesNetworkIcon && connection != nil
        let headphones = (connection?.device ?? audioOutput.selectedDevice).flatMap { device -> MenuBarIconHeadphoneStatus? in
            guard device.isHeadphones, device.isBluetoothAudio else { return nil }
            return MenuBarIconHeadphoneStatus(
                device: device,
                productID: connection?.productID,
                isVolumeMetric: metric == .volume && audioOutput.selectedDevice?.isBluetoothAudio == true
            )
        }
        let level = SystemMonitorCombinedMenuBarPresentation.level(
            metric: metric, snapshot: AppModel.shared.systemMonitor.snapshot, levels: combinedIconLevels
        )
        let usesWhiteForeground = settings.effectiveStatusIconDestination == .island
        let renderKey = CombinedMonitorRenderKey(
            status: MenuBarIconStatus(
                battery: battery, wifi: combinedIconLevels.wifi, level: level,
                headphones: headphones, headphoneOptions: headphoneOptions
            ),
            usesWhiteForeground: usesWhiteForeground,
            configuration: settings.systemMonitorMenuBarCombinedIconAppearance
        )
        if lastCombinedMonitorRenderKey != renderKey {
            if let image = SystemMonitorMenuBarImageRenderer.combinedIcon(
                battery: battery, wifi: combinedIconLevels.wifi, level: level,
                foreground: usesWhiteForeground ? .white : nil,
                configuration: settings.systemMonitorMenuBarCombinedIconAppearance,
                headphones: headphones,
                headphoneOptions: headphoneOptions
            ) {
                button.image = image
                lastCombinedMonitorRenderKey = renderKey
            }
        }
        let wifiValue: String
        switch combinedIconLevels.wifi {
        case .unavailable: wifiValue = localized("不可用")
        case .off: wifiValue = localized("关闭")
        case .disconnected: wifiValue = localized("未连接")
        case .personalHotspot: wifiValue = localized("个人热点")
        case let .connected(strength): wifiValue = SystemMonitorCombinedMenuBarPresentation.percent(strength)
        }
        let tooltip = [
            "\(localized("本机电池")): \(SystemMonitorCombinedMenuBarPresentation.percent(battery?.level))",
            "Wi-Fi: \(wifiValue)",
            "\(localized(metric.menuTitle)): \(SystemMonitorCombinedMenuBarPresentation.percent(level))",
            localized("点击打开系统监控")
        ].joined(separator: "\n")
        button.toolTip = tooltip
        button.image?.accessibilityDescription = tooltip
    }

    private func configureMonitorStatusItem(
        _ item: NSStatusItem,
        metric: SystemMonitorMenuBarMetric,
        style: SystemMonitorMenuBarDisplayStyle
    ) {
        guard let button = item.button else { return }
        switch style {
        case .detailed:
            button.image = NSImage(
                systemSymbolName: metric.symbolName,
                accessibilityDescription: SystemMonitorMenuBarPresentation.label(for: metric)
            )
            button.imagePosition = .imageLeading
            button.alignment = .natural
            button.font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium)
            button.cell?.wraps = false
        case .compact:
            button.image = nil
            button.imagePosition = .imageOnly
            button.imageScaling = .scaleNone
            button.title = ""
            button.cell?.wraps = false
        }
    }

    private func monitorStatusTitle(
        for metric: SystemMonitorMenuBarMetric,
        snapshot: SystemMetricsSnapshot?,
        style: SystemMonitorMenuBarDisplayStyle
    ) -> String {
        if style == .compact {
            return compactMonitorStatusValue(for: metric, snapshot: snapshot)
        }
        let label = SystemMonitorMenuBarPresentation.label(for: metric)
        guard let snapshot else { return "\(label) --" }
        switch metric {
        case .cpu:
            return "\(label) \(percent(snapshot.cpu.usage))"
        case .gpu:
            guard case let .available(gpu) = snapshot.gpu else { return "\(label) --" }
            return "\(label) \(percent(gpu.usage))"
        case .memory:
            let usage = SystemMonitorMemoryPresentation.usageText(
                usedBytes: snapshot.memory.usedBytes,
                totalBytes: snapshot.memory.totalBytes
            )
            return "\(label) \(usage)"
        case .disk:
            guard snapshot.disk.totalBytes > 0 else { return "\(label) --" }
            let usage = Double(snapshot.disk.usedBytes) / Double(snapshot.disk.totalBytes)
            return "\(label) \(percent(usage))"
        case .network:
            return "\(label) ↓\(rateText(snapshot.network.receiveBytesPerSecond)) ↑\(rateText(snapshot.network.sendBytesPerSecond))"
        case .fan:
            guard case let .available(rpm, _) = snapshot.fan,
                  let value = SystemMonitorMenuBarPresentation.detailedFanValue(rpm)
            else { return "\(label) --" }
            return "\(label) \(value)"
        }
    }

    private func compactMonitorStatusValue(
        for metric: SystemMonitorMenuBarMetric,
        snapshot: SystemMetricsSnapshot?
    ) -> String {
        guard let snapshot else { return "--" }
        switch metric {
        case .cpu:
            return percent(snapshot.cpu.usage)
        case .gpu:
            guard case let .available(gpu) = snapshot.gpu else { return "--" }
            return percent(gpu.usage)
        case .memory:
            return SystemMonitorMemoryPresentation.usageText(
                usedBytes: snapshot.memory.usedBytes,
                totalBytes: snapshot.memory.totalBytes
            )
        case .disk:
            guard snapshot.disk.totalBytes > 0 else { return "--" }
            return percent(Double(snapshot.disk.usedBytes) / Double(snapshot.disk.totalBytes))
        case .network:
            return "↓\(rateText(snapshot.network.receiveBytesPerSecond))"
        case .fan:
            guard case let .available(rpm, _) = snapshot.fan else { return "--" }
            let rows = SystemMonitorMenuBarPresentation.compactFanRows(rpm)
            return rows.isEmpty ? "--" : rows.joined(separator: "\n")
        }
    }

    private func compactMonitorStatusLabel(for metric: SystemMonitorMenuBarMetric) -> String {
        SystemMonitorMenuBarPresentation.label(for: metric)
    }

    private func localized(_ key: String) -> String {
        AppLocalization.string(key, language: AppModel.shared.languageStore.language)
    }

    private func refreshLocalizedChrome() {
        configureMainMenu()
        if let statusItem {
            NSStatusBar.system.removeStatusItem(statusItem)
            self.statusItem = nil
        }
        syncAppStatusItem()
        monitorStatusItemStyles.removeAll()
        monitorStatusTitles.removeAll()
        lastMergedMonitorRenderKey = nil
        lastCombinedMonitorRenderKey = nil
        syncMonitorStatusItems(force: true)
        settingsWindowController?.window?.title = localized("zisla 设置")
        quickNotesEditorController?.window?.title = localized("随记 · 编辑")
    }

    private func compactMonitorStatusItemWidth(
        for metric: SystemMonitorMenuBarMetric,
        value: String
    ) -> CGFloat {
        let valueFont = metric == .fan
            ? NSFont.monospacedDigitSystemFont(ofSize: 9, weight: .medium)
            : NSFont.monospacedDigitSystemFont(ofSize: 10, weight: .medium)
        let valueWidth = value
            .split(separator: "\n", omittingEmptySubsequences: false)
            .map { ($0 as NSString).size(withAttributes: [.font: valueFont]).width }
            .max() ?? 0

        if metric == .fan {
            return max(32, ceil(valueWidth) + 6)
        }

        let labelWidth = (compactMonitorStatusLabel(for: metric) as NSString).size(
            withAttributes: [.font: NSFont.systemFont(ofSize: 8, weight: .semibold)]
        ).width
        let minimumWidth: CGFloat
        switch metric {
        case .cpu, .gpu, .memory, .disk:
            minimumWidth = 28
        case .network:
            minimumWidth = 52
        case .fan:
            minimumWidth = 40
        }
        return max(minimumWidth, ceil(max(valueWidth, labelWidth)) + 6)
    }

    private func compactMonitorStatusImage(
        value: String,
        metric: SystemMonitorMenuBarMetric,
        itemWidth: CGFloat
    ) -> NSImage? {
        let size = NSSize(width: itemWidth - 4, height: 22)
        guard let representation = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: Int(size.width * 2),
            pixelsHigh: Int(size.height * 2),
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bitmapFormat: [],
            bytesPerRow: 0,
            bitsPerPixel: 0
        ), let context = NSGraphicsContext(bitmapImageRep: representation) else {
            return nil
        }
        representation.size = size

        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        paragraph.lineBreakMode = .byClipping

        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        context.cgContext.scaleBy(x: 2, y: 2)

        if metric == .fan {
            let rows = value.split(separator: "\n", omittingEmptySubsequences: false)
            let font = NSFont.monospacedDigitSystemFont(ofSize: 9, weight: .medium)
            for (index, row) in rows.prefix(2).enumerated() {
                let y: CGFloat = rows.count == 1 && value == "--" ? 6 : (index == 0 ? 11 : 1)
                (row as NSString).draw(
                    in: NSRect(x: 0, y: y, width: size.width, height: 10),
                    withAttributes: [
                        .font: font,
                        .foregroundColor: NSColor.black,
                        .paragraphStyle: paragraph,
                    ]
                )
            }
        } else {
            (value as NSString).draw(
                in: NSRect(x: 0, y: 10, width: size.width, height: 12),
                withAttributes: [
                    .font: NSFont.monospacedDigitSystemFont(ofSize: 10, weight: .medium),
                    .foregroundColor: NSColor.black,
                    .paragraphStyle: paragraph,
                ]
            )
            (compactMonitorStatusLabel(for: metric) as NSString).draw(
                in: NSRect(x: 0, y: 1, width: size.width, height: 10),
                withAttributes: [
                    .font: NSFont.systemFont(ofSize: 8, weight: .semibold),
                    .foregroundColor: NSColor.black,
                    .paragraphStyle: paragraph,
                ]
            )
        }

        context.flushGraphics()
        NSGraphicsContext.restoreGraphicsState()

        let image = NSImage(size: size)
        image.addRepresentation(representation)
        image.isTemplate = true
        image.accessibilityDescription = SystemMonitorMenuBarPresentation.label(for: metric)
        return image
    }

    private func percent(_ value: Double) -> String {
        "\(Int((min(1, max(0, value)) * 100).rounded()))%"
    }

    private func rateText(_ bytesPerSecond: Double) -> String {
        ByteCountFormatter.string(fromByteCount: Int64(max(0, bytesPerSecond)), countStyle: .file) + "/s"
    }

    @objc private func showIsland() {
        let model = AppModel.shared
        guard !model.voiceInput.isRecording, !model.voiceInput.isPreparing else { return }
        overlayCoordinator?.start()
        model.isPinned = true
        overlayCoordinator?.setPinned(true)
        model.refreshForExpansion()
    }

    @objc private func startScreenshot() {
        guard AppModel.shared.settingsStore.settings.screenshotEnabled else { return }
        beginScreenshot(pinAfterCapture: false)
    }

    @objc private func startPinnedScreenshot() {
        let editors = [screenshotEditorController].compactMap { $0 } + additionalScreenshotEditors
        if let editor = editors.last(where: { !$0.isPinnedPresentation }) ?? editors.last {
            editor.togglePinned()
            return
        }
        if screenshotSelectionController != nil {
            pendingScreenshotPin = true
            return
        }
        guard AppModel.shared.settingsStore.settings.screenshotEnabled else { return }
        beginScreenshot(pinAfterCapture: true)
    }

    private func beginScreenshot(pinAfterCapture: Bool, startLongCaptureAfterSelection: Bool = false) {
        guard AppModel.shared.settingsStore.settings.screenshotEnabled else { return }
        guard screenshotSelectionController == nil else { return }
        let editors = [screenshotEditorController].compactMap { $0 } + additionalScreenshotEditors
        guard !ScreenshotHotkeyContext.isScreenshotSessionActive(
            selecting: false,
            editorPinnedStates: editors.map(\.isPinnedPresentation)
        ) else { return }
        pendingScreenshotPin = pinAfterCapture
        let currentProcess = ProcessInfo.processInfo.processIdentifier
        let frontmostApplication = NSWorkspace.shared.frontmostApplication
        if frontmostApplication?.processIdentifier != currentProcess {
            lastExternalScreenshotApplication = frontmostApplication
        }
        let capturedApplication = frontmostApplication?.processIdentifier == currentProcess
            ? lastExternalScreenshotApplication
            : frontmostApplication
        let capturedProcessIdentifier = screenshotSnapTargetProcessTracker.target(
            frontmost: frontmostApplication?.processIdentifier,
            currentProcess: currentProcess
        )
        let sourceApplication = capturedApplication
            ?? capturedProcessIdentifier.flatMap { NSRunningApplication(processIdentifier: $0) }
        let sourceSnapshot = ScreenshotSourceSnapshot(
            applicationName: sourceApplication?.localizedName,
            bundleIdentifier: sourceApplication?.bundleIdentifier,
            processIdentifier: sourceApplication?.processIdentifier ?? capturedProcessIdentifier
        )
        let screens = NSScreen.screens
        let preferredScreen = WindowPlacement.screenUnderMouse()
        let captureScreens: [NSScreen]
        if let preferredScreen {
            captureScreens = [preferredScreen] + screens.filter { $0 !== preferredScreen }
        } else {
            captureScreens = screens
        }
        guard !captureScreens.isEmpty else {
            pendingScreenshotPin = false
            return
        }

        let modalWindowSnapshot = ScreenshotModalWindowSnapshot.capture()
        setScreenshotLiveCaptureActive(true)
        ScreenshotModalSession.dismissForSelectionPresentation()
        modalWindowSnapshot?.restoreAfterModalDismissal()
        setScreenshotSessionActive(true)
        updateScreenshotHotkeyContext(selecting: true)
        let clipboardAssistantSnapshot = ScreenshotModalWindowSnapshot.capture(
            from: AppModel.shared.clipboardAssistant.windowForFrameUpdate
        )

        let controller = ScreenshotSelectionController(
            capturedProcessIdentifier: capturedProcessIdentifier,
            captureScreen: { screen in
                let capture = try await ScreenshotCaptureService.capture(screen: screen, includeHDR: true)
                let captureWithAssistant = clipboardAssistantSnapshot?.composited(
                    over: capture,
                    on: screen
                ) ?? capture
                // The frame keeps the fold; with it taken, the overlay steps
                // off the screen so the selection panels can present at once
                // instead of waiting underneath it for the effect to end. It
                // returns when the session ends.
                if !self.isLidOverlaySuspendedForScreenshotSession {
                    self.lidCloseController?.setOverlayHiddenForScreenshotSession(true)
                    self.isLidOverlaySuspendedForScreenshotSession = true
                }
                return modalWindowSnapshot?.composited(over: captureWithAssistant, on: screen)
                    ?? captureWithAssistant
            }
        )
        screenshotSelectionController = controller
        controller.onSelectionWillPresent = { [weak self, weak controller] in
            guard let self, let controller, self.screenshotSelectionController === controller else { return }
            // Keep the live glass in the captured frames, then give focus to the selection panels.
            self.commandPalette?.dismiss()
            self.setScreenshotFrozenPresentationActive(true)
            AppModel.shared.clipboardAssistant.setScreenshotSelectionActive(true)
            self.setScreenshotLiveCaptureActive(false)
            await Task.yield()
        }
        controller.onCaptured = { [weak self] result in
            guard let self else { return }
            self.screenshotSelectionController = nil
            let shouldPin = self.pendingScreenshotPin
            self.pendingScreenshotPin = false
            var editor: ScreenshotEditorWindowController!
            editor = ScreenshotEditorWindowController(
                image: result.image,
                screenImage: result.screenImage,
                screenCGImage: result.screenCGImage,
                hdrScreenCGImage: result.hdrScreenCGImage,
                screen: result.screen,
                captureRect: result.selectionRect,
                capturedApplication: capturedApplication,
                sourceSnapshot: sourceSnapshot,
                onClose: { [weak self] in
                    guard let self else { return }
                    if self.screenshotEditorController === editor {
                        self.screenshotEditorController = nil
                    } else {
                        self.additionalScreenshotEditors.removeAll { $0 === editor }
                    }
                    modalWindowSnapshot?.restoreAfterModalDismissal()
                    self.endScreenshotSessionIfNeeded()
                },
                pinnedToolbarVisible: AppModel.shared.settingsStore.settings.screenshotPinnedToolbarVisible
            )
            if self.screenshotEditorController == nil {
                self.screenshotEditorController = editor
            } else {
                self.additionalScreenshotEditors.append(editor)
            }
            editor.onHotkeyContextChanged = { [weak self] in self?.endScreenshotSessionIfNeeded() }
            modalWindowSnapshot?.restore()
            editor.present()
            if shouldPin {
                editor.setPinned(true)
            } else if startLongCaptureAfterSelection {
                editor.captureNextScreen()
            }
        }
        controller.onCancelled = { [weak self] in
            guard let self else { return }
            self.commandPalette?.dismiss()
            self.screenshotSelectionController = nil
            self.setScreenshotLiveCaptureActive(false)
            AppModel.shared.clipboardAssistant.setScreenshotSelectionActive(false)
            self.pendingScreenshotPin = false
            modalWindowSnapshot?.restore()
            self.endScreenshotSessionIfNeeded()
        }
        Task { @MainActor [weak self] in
            guard let self else { return }
            guard self.screenshotSelectionController === controller else { return }
            await controller.start(on: captureScreens)
        }
    }

    private func setScreenshotSessionActive(_ active: Bool) {
        AppModel.shared.clipboardAssistant.setScreenshotActive(active)
        fileShelfShakeController?.setScreenshotActive(active)
        contextNoteController?.setScreenshotActive(active)
        guard isScreenshotSessionActive != active else { return }
        isScreenshotSessionActive = active
        if active {
            AppModel.shared.clearUserCareMessage()
            AppModel.shared.systemAVControls.clearHUD()
        }
        updateSystemAVHUD()
        if !active {
            setScreenshotLiveCaptureActive(false)
            setScreenshotFrozenPresentationActive(false)
        }
    }

    private func setScreenshotLiveCaptureActive(_ active: Bool) {
        isScreenshotLiveCaptureActive = active
        overlayCoordinator?.setScreenshotCaptureInProgress(active)
        noticePresenter?.setScreenshotCaptureInProgress(active)
        if !active { updateSystemAVHUD() }
    }

    private func setScreenshotFrozenPresentationActive(_ active: Bool) {
        overlayCoordinator?.setScreenshotActive(active)
        noticePresenter?.setScreenshotActive(active)
    }

    private func endScreenshotSessionIfNeeded() {
        updateScreenshotHotkeyContext()
        guard isScreenshotSessionActive else { return }
        let editors = [screenshotEditorController].compactMap { $0 } + additionalScreenshotEditors
        guard !ScreenshotHotkeyContext.isScreenshotSessionActive(
            selecting: screenshotSelectionController != nil,
            editorPinnedStates: editors.map(\.isPinnedPresentation)
        ) else { return }
        setScreenshotSessionActive(false)
        if isLidOverlaySuspendedForScreenshotSession {
            isLidOverlaySuspendedForScreenshotSession = false
            lidCloseController?.setOverlayHiddenForScreenshotSession(false)
        }
    }

    @objc private func showScreenRecording() {
        guard AppModel.shared.settingsStore.settings.screenRecordingEnabled else { return }
        recordingStudio().presentCaptureControls()
    }

    private func recordingStudio() -> ScreenRecordingStudioController {
        if let screenRecordingController { return screenRecordingController }
        let controller = ScreenRecordingStudioController(appModel: AppModel.shared)
        screenRecordingController = controller
        return controller
    }

    @objc private func performRecordingMenuAction(_ sender: NSMenuItem) {
        guard let action = RecordingShortcutAction(rawValue: sender.tag) else { return }
        performRecordingAction(action)
    }

    private func performRecordingAction(_ action: RecordingShortcutAction) {
        guard AppModel.shared.settingsStore.settings.screenRecordingEnabled
            || action == .pause || action == .stop else { return }
        if action == .pause || action == .stop { screenRecordingController?.perform(action); return }
        recordingStudio().perform(action)
    }

    private func registerRecordingHotkeys(settings: FeatureSettings = AppModel.shared.settingsStore.settings) {
        recordingHotkeyManagers.values.forEach { $0.unregister() }
        recordingHotkeyManagers.removeAll()
        guard settings.screenRecordingEnabled else { return }
        for action in RecordingShortcutAction.allCases {
            let hotkey = settings.screenRecordingHotkey(for: action)
            if let conflict = settings.recordingShortcutConflict(for: hotkey, excluding: action) {
                AppModel.shared.transientMessage = AppLocalization.text("%@快捷键与%@冲突，请修改其中一个",
                                                                        AppLocalization.text(action.title), AppLocalization.text(conflict))
                continue
            }
            let manager = GlobalHotkeyManager()
            let result = manager.register(hotkey: hotkey,
                                          onKeyDown: { [weak self] in self?.performRecordingAction(action) }, onKeyUp: {})
            recordingHotkeyManagers[action] = manager
            reportGlobalHotkeyRegistration(result, actionName: AppLocalization.text(action.title))
        }
    }

    private func registerScreenshotHotkeys(settings: FeatureSettings = AppModel.shared.settingsStore.settings) {
        screenshotHotkeyManager.unregister()
        screenshotLongHotkeyManager.unregister()
        guard settings.screenshotEnabled else { return }
        ScreenshotRecognitionWarmUp.shared.start()
        let captureResult = screenshotHotkeyManager.register(
            hotkey: settings.screenshotHotkey,
            onKeyDown: { [weak self] in self?.startScreenshot() },
            onKeyUp: {}
        )
        reportGlobalHotkeyRegistration(captureResult, actionName: AppLocalization.text("截图"))

        guard !settings.screenshotLongHotkey.conflicts(with: settings.screenshotHotkey)
        else { return }
        let longResult = screenshotLongHotkeyManager.register(
            hotkey: settings.screenshotLongHotkey,
            onKeyDown: { [weak self] in
                self?.beginScreenshot(pinAfterCapture: false, startLongCaptureAfterSelection: true)
            },
            onKeyUp: {}
        )
        reportGlobalHotkeyRegistration(longResult, actionName: AppLocalization.text("长截图"))
    }

    private func updateScreenshotHotkeyContext(selecting: Bool? = nil) {
        let editors = [screenshotEditorController].compactMap { $0 } + additionalScreenshotEditors
        ScreenshotHotkeyContext.update(
            selecting: selecting ?? (screenshotSelectionController != nil),
            editors: editors,
            globalManagers: [screenshotHotkeyManager, screenshotLongHotkeyManager]
        )
    }

    private func reportGlobalHotkeyRegistration(
        _ result: GlobalHotkeyRegistrationResult,
        actionName: String
    ) {
        switch result {
        case .registered:
            break
        case .inputMonitoringPermissionRequired:
            AppModel.shared.transientMessage = AppLocalization.text("%@快捷键需要输入监控权限", actionName)
        case .registrationFailed:
            AppModel.shared.transientMessage = AppLocalization.text("%@快捷键与系统或其他应用冲突，未能启用", actionName)
        }
    }

    private func startSystemScreenshotMonitoring() {
        let monitor = SystemScreenshotMonitor()
        monitor.onSystemScreenshotStateChanged = { [weak self] isActive in
            AppModel.shared.clipboardAssistant.setSystemScreenshotActive(isActive)
            self?.contextNoteController?.setSystemScreenshotActive(isActive)
        }
        monitor.start()
        systemScreenshotMonitor = monitor
    }

    @objc private func showSystemMonitor() {
        let model = AppModel.shared
        guard !model.voiceInput.isRecording, !model.voiceInput.isPreparing else { return }
        model.selectSystemMonitor()
        overlayCoordinator?.showExpanded(at: NSEvent.mouseLocation)
        model.refreshForExpansion()
    }

    private func performCommandPaletteAction(_ action: CommandPaletteCommand.Action, model: AppModel) {
        switch action {
        case .module(let module):
            if module == .system { model.selectSystemMonitor() }
            else { model.selectModule(module) }
            model.islandExpansionRequested = true
        case .settings:
            showSettings()
        case let .section(section, anchor):
            showSettingsSection(section, searchTarget: anchor)
        case .toggle(let keyPath):
            model.settingsStore.settings[keyPath: keyPath].toggle()
        case .screenshot:
            startScreenshot()
        case .recording:
            model.presentScreenRecording()
        case .notesEditor:
            openQuickNotesEditor()
        case .teleprompter:
            model.presentTeleprompter()
        case .mirror:
            model.islandExpansionRequested = true
            model.presentMirror()
        case .keepDisplayAwake:
            guard model.settingsStore.settings.toolboxEnabled else { return }
            model.selectModule(.toolbox)
            model.islandExpansionRequested = true
        case .shortcut, .cliProfile:
            break
        }
    }

    private func showSettingsSection(_ section: SettingsSection, searchTarget: SettingsSearchAnchor? = nil) {
        let input = settingsInput ?? SettingsInput()
        input.select(section, searchTarget: searchTarget)
        settingsInput = input
        showSettings()
    }

    @objc private func showSettings() {
        guard let runningModel, let petController else {
            onboardingController?.show()
            return
        }
        let targetScreen = WindowPlacement.screenUnderMouse()
        if settingsWindowController == nil {
            let input = settingsInput ?? SettingsInput()
            settingsInput = input
            let rootView = SettingsView(model: runningModel, petController: petController, input: input)
            let initialWidth = SettingsWindowLayout.preferredContentWidth(for: input.selection)
            let window = SettingsWindow(
                contentRect: CGRect(x: 0, y: 0, width: initialWidth, height: SettingsWindowLayout.height),
                styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView],
                backing: .buffered,
                defer: false
            )
            window.title = localized("zisla 设置")
            window.toolbarStyle = .unified
            window.titleVisibility = .hidden
            window.titlebarAppearsTransparent = true
            window.isReleasedWhenClosed = false
            // Disable hosting-view sizing constraints so AppKit owns the animated 960 <-> 1120 transition
            // without SwiftUI animating a narrower split view inside an already-snapped window.
            let hostingView = NSHostingView(
                rootView: AppLanguageEnvironment(
                    languageStore: AppModel.shared.languageStore,
                    content: rootView
                )
            )
            hostingView.sizingOptions = []
            window.contentView = hostingView
            window.bindLayoutWidth(
                to: input,
                fallbackScreen: { [weak self] in self?.settingsWindowScreen }
            )
            window.delegate = self
            let controller = NSWindowController(window: window)
            controller.shouldCascadeWindows = false
            settingsWindowController = controller
        }
        settingsWindowScreen = targetScreen
        NSApp.activate(ignoringOtherApps: true)
        settingsWindowController?.showWindow(nil)
        if let window = settingsWindowController?.window {
            if let settingsWindow = window as? SettingsWindow, let input = settingsInput {
                settingsWindow.applyPreferredContentWidth(
                    SettingsWindowLayout.preferredContentWidth(for: input.selection),
                    animated: false,
                    fallbackScreen: targetScreen
                )
            }
            WindowPlacement.center(window, on: targetScreen)
            window.makeKeyAndOrderFront(nil)
        }
    }

    func windowWillClose(_ notification: Notification) {
        if let window = notification.object as? SettingsWindow {
            window.unbindLayoutWidth()
            let input = settingsInput
            settingsInput = nil
            if let input {
                input.imageTools.cancelAndDiscard(after: input.imageRecognition.cancel())
            }
            settingsWindowController = nil
            settingsWindowScreen = nil
        } else if let window = notification.object as? QuickNotesEditorWindow {
            window.contentView = nil
            quickNotesEditorController = nil
            quickNotesEditorTargetID = nil
        }
    }

    @objc private func checkUpdates() {
        let model = AppModel.shared
        performCommandPaletteAction(.section(.updates, nil), model: model)
        model.checkForUpdates(manual: true)
    }

    func openQuickNotesEditor(pinnedNoteID: String? = nil) {
        let targetScreen = WindowPlacement.screenUnderMouse()
        if quickNotesEditorTargetID != pinnedNoteID { quickNotesEditorController?.close() }
        if quickNotesEditorController == nil {
            let rootView = QuickNoteExpandedView(model: AppModel.shared, pinnedNoteID: pinnedNoteID)
            let window = QuickNotesEditorWindow(
                contentRect: CGRect(x: 0, y: 0, width: 860, height: 580),
                styleMask: [.titled, .closable, .miniaturizable, .resizable],
                backing: .buffered,
                defer: false
            )
            window.title = localized("随记 · 编辑")
            window.isOpaque = false
            window.backgroundColor = .clear
            window.titlebarAppearsTransparent = true
            window.isReleasedWhenClosed = false
            window.minSize = NSSize(width: 640, height: 460)
            let hostingView = NSHostingView(
                rootView: AppLanguageEnvironment(
                    languageStore: AppModel.shared.languageStore,
                    content: rootView
                )
            )
            hostingView.wantsLayer = true
            hostingView.layer?.backgroundColor = NSColor.clear.cgColor
            window.contentView = hostingView
            window.delegate = self
            quickNotesEditorController = NSWindowController(window: window)
            quickNotesEditorTargetID = pinnedNoteID
        }
        if let window = quickNotesEditorController?.window {
            WindowPlacement.center(window, on: targetScreen)
        }
        quickNotesEditorController?.showWindow(nil)
        quickNotesEditorController?.window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    @objc private func quit() {
        ApplicationTermination.request()
    }

    /// A menu-bar app can otherwise be launched repeatedly from Xcode or
    /// `swift run`, leaving duplicate event monitors and duplicate side panels.
    private func acquireSingleInstance() -> Bool {
        if ProcessInfo.processInfo.environment["ZISLA_VISUAL_TEST_ALLOW_MULTIPLE"] == "1" {
            return true
        }
        let current = NSRunningApplication.current
        let currentBundleID = Bundle.main.bundleIdentifier
        let currentExecutable = current.executableURL?.standardizedFileURL
        let processName = ProcessInfo.processInfo.processName
        let applicationName = Bundle.main.object(
            forInfoDictionaryKey: "CFBundleDisplayName"
        ) as? String ?? processName

        let peer = NSWorkspace.shared.runningApplications.first { application in
            guard application.processIdentifier != current.processIdentifier else { return false }
            if let currentBundleID, application.bundleIdentifier == currentBundleID {
                return true
            }
            if let currentExecutable,
               application.executableURL?.standardizedFileURL == currentExecutable {
                return true
            }
            return application.localizedName == applicationName
        }
        guard let peer else { return true }
        peer.activate(options: [.activateAllWindows])
        return false
    }
}
