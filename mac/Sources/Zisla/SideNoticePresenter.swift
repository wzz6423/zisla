import AppKit
import Combine
import SkyLightWindow
import ZislaCore
import ZislaKit
import SwiftUI

struct CollapsedPetAnchor: Equatable {
    let targetCompactFrame: CGRect
    let panelCompactFrame: CGRect
    let animation: Animation?
}

@MainActor
final class SideNoticePresenter {
    private let queue: SideNoticeQueue
    private let resultSweep: AIResultSweepController
    private let media: NowPlayingService
    private let pomodoro: PomodoroService
    private let browserDownloads: BrowserDownloadMonitor
    private let settingsStore: FeatureSettingsStore
    private let languageStore: AppLanguageStore
    private let layoutEngine = SideNoticeLayoutEngine()
    private let screenSnapshotProvider: @MainActor () -> [ScreenSnapshot]
    private var panelsByDisplayID: [CGDirectDisplayID: DisplayPanels] = [:]
    private var cancellables: Set<AnyCancellable> = []
    private var configuredDisplayIDs: Set<UInt32>
    private var suppression = SideNoticeSuppression()
    private var isScreenshotActive = false
    private var isScreenshotCaptureInProgress = false
    private var isPlacementSelectionActive = false
    private var transientMessage: String?
    private var transientMessageCreatedAt: Date?
    private var systemAVHUDDisplayID: UInt32?
    private var microphoneMutedDisplayID: UInt32?
    private var debugBubblesVisible = !CollapsedIslandBubbleDebug.loops
    private var statusIcons: [IslandStatusIcon] = []
    private var availableStatusIcons: [IslandStatusIcon] {
        statusIcons.filter { !$0.isSystemMonitor || settingsStore.settings.systemMonitorEnabled }
    }
    var onCompactLayoutChanged: ((CGDirectDisplayID, Bool, CGFloat?, CGFloat?, CGSize?) -> Void)?
    var onJoinMeeting: ((String) -> Void)?
    var onOpenIMNotifications: (() -> Void)?
    var onOpenNoticeApp: ((String) -> Void)?
    var onBubbleLayoutChanged: (() -> Void)?
    var isCompactPanelOccluded: (NSWindow, CGPoint) -> Bool = { panel, point in
        SideNoticePresenter.isWindowOccluded(
            windowNumber: panel.windowNumber,
            at: point,
            mainScreenMaxY: NSScreen.screens.first?.frame.maxY ?? 0
        )
    }
    private var isStopped = false
    private let now: () -> Date
    private let reduceMotion: () -> Bool
    private let waitForCompactResize: (Duration) async throws -> Void
    /// Display where the last voice recording happened; the post-recording processing indicator stays scoped to it.
    private var voiceProcessingDisplayID: UInt32?

    init(
        queue: SideNoticeQueue,
        resultSweep: AIResultSweepController,
        media: NowPlayingService,
        pomodoro: PomodoroService,
        browserDownloads: BrowserDownloadMonitor,
        settingsStore: FeatureSettingsStore,
        languageStore: AppLanguageStore,
        displayIDs: Set<UInt32> = [],
        isScreenLocked: Bool = false,
        now: @escaping () -> Date = Date.init,
        reduceMotion: @escaping () -> Bool = { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion },
        waitForCompactResize: @escaping (Duration) async throws -> Void = { try await Task.sleep(for: $0) },
        screenSnapshotProvider: @escaping @MainActor () -> [ScreenSnapshot] = {
            NSScreen.screens.compactMap(ScreenSnapshot.init(screen:))
        }
    ) {
        self.queue = queue
        self.resultSweep = resultSweep
        self.media = media
        self.pomodoro = pomodoro
        self.browserDownloads = browserDownloads
        self.settingsStore = settingsStore
        self.languageStore = languageStore
        self.screenSnapshotProvider = screenSnapshotProvider
        self.now = now
        self.reduceMotion = reduceMotion
        self.waitForCompactResize = waitForCompactResize
        configuredDisplayIDs = displayIDs
        suppression.isScreenLocked = isScreenLocked
        queue.$left
            .combineLatest(queue.$right)
            .sink { [weak self] _, _ in
                Task { @MainActor [weak self] in
                    self?.updatePanels()
                }
            }
            .store(in: &cancellables)
        resultSweep.$current
            .sink { [weak self] _ in
                Task { @MainActor [weak self] in self?.updatePanels() }
            }
            .store(in: &cancellables)
        browserDownloads.$snapshots
            .map(\.count)
            .removeDuplicates()
            .sink { [weak self] _ in
                Task { @MainActor [weak self] in self?.updatePanels() }
            }
            .store(in: &cancellables)
        media.$snapshot
            .map { $0?.hasSyncedLyrics }
            .removeDuplicates()
            .dropFirst()
            .sink { [weak self] _ in
                Task { @MainActor [weak self] in self?.updatePanels() }
            }
            .store(in: &cancellables)
        // A settings change can switch the winning compact status and its required width.
        settingsStore.$settings
            .removeDuplicates()
            .sink { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.updatePanels()
                }
            }
            .store(in: &cancellables)
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(screenParametersChanged),
            name: NSApplication.didChangeScreenParametersNotification,
            object: nil
        )
        NSWorkspace.shared.notificationCenter.addObserver(
            self,
            selector: #selector(activeSpaceDidChange),
            name: NSWorkspace.activeSpaceDidChangeNotification,
            object: NSWorkspace.shared
        )
        if CollapsedIslandBubbleDebug.loops {
            Timer.publish(every: 1.5, on: .main, in: .common).autoconnect()
                .sink { [weak self] _ in
                    Task { @MainActor [weak self] in
                        guard let self, !isStopped, !isScreenshotCaptureInProgress else { return }
                        debugBubblesVisible.toggle()
                        updatePanels()
                    }
                }
                .store(in: &cancellables)
        }
    }

    func setDisplayIDs(_ displayIDs: Set<UInt32>) {
        guard configuredDisplayIDs != displayIDs else { return }
        configuredDisplayIDs = displayIDs
        updatePanels()
    }

    func setStatusIcons(_ icons: [IslandStatusIcon]) {
        statusIcons = icons
        updatePanels()
    }

    /// Records which display the voice session belongs to. `nil` keeps the legacy behavior of
    /// showing the processing indicator on every display.
    func setVoiceProcessingDisplayID(_ displayID: UInt32?) {
        guard voiceProcessingDisplayID != displayID else { return }
        voiceProcessingDisplayID = displayID
        updatePanels()
    }

    func stop() {
        isStopped = true
        NotificationCenter.default.removeObserver(
            self,
            name: NSApplication.didChangeScreenParametersNotification,
            object: nil
        )
        NSWorkspace.shared.notificationCenter.removeObserver(
            self,
            name: NSWorkspace.activeSpaceDidChangeNotification,
            object: NSWorkspace.shared
        )
        hideAllPanels()
        panelsByDisplayID.removeAll()
        cancellables.removeAll()
    }

    func setExpandedIslandDisplayID(_ displayID: CGDirectDisplayID?) {
        let previousDisplayID = suppression.islandDisplayID
        guard previousDisplayID != displayID else { return }
        suppression.islandDisplayID = displayID
        suppression.isIslandExpanded = displayID != nil
        guard !isScreenshotCaptureInProgress else { return }
        if let displayID, let panels = panelsByDisplayID[displayID] {
            let displayState = panels.displayState
            let returning = displayState.recyclingBubbles + displayState.bubbles
            if !reduceMotion(), !returning.isEmpty {
                panels.cancelCompactResize()
                displayState.animatesBubbles = true
                displayState.isRecyclingIntoExpandedIsland = true
                displayState.update(\.recyclingBubbles, to: returning)
                displayState.update(\.bubbles, to: [])
                panels.compactBar?.ignoresMouseEvents = true
                panels.compactBar?.level = NSWindow.Level(rawValue: IslandPanel.onTopLevel.rawValue + 1)
                panels.bubbleDismissTask = Task { @MainActor [weak panels, waitForCompactResize] in
                    try? await waitForCompactResize(ZislaMotion.islandBubbleSettleDelay)
                    guard !Task.isCancelled else { return }
                    panels?.orderOut()
                }
            } else {
                panels.orderOut()
            }
        }
        if let previousDisplayID { updatePanels(on: previousDisplayID) }
    }

    func setPlacementSelectionActive(_ active: Bool) {
        isPlacementSelectionActive = active
        updatePanels()
    }

    func setVoiceRecording(_ recording: Bool, on displayID: UInt32? = nil) {
        updateSuppression {
            $0.isVoiceRecording = recording
            $0.voiceDisplayID = recording ? displayID : nil
        }
    }

    /// A transient message borrows the collapsed pill the way recording does, so the status wings
    /// give way instead of crowding the row that just replaced them.
    func setTransientNoticePresented(_ presented: Bool, message: String? = nil, on displayID: UInt32? = nil) {
        if transientMessage != message { transientMessageCreatedAt = message.map { _ in now() } }
        transientMessage = message
        suppression.isTransientNoticePresented = presented
        suppression.transientDisplayID = presented ? displayID : nil
        updatePanels()
    }

    func prefersSystemAVHUD(createdAt: Date, on displayID: UInt32, settings: FeatureSettings) -> Bool {
        let state = panelsByDisplayID[displayID]?.displayState
        let noticesEnabled = settings.sideNoticesEnabled && state?.noticesEnabled != false
        let isSweeping = noticesEnabled && resultSweep.current != nil
        var notices = noticesEnabled && state?.compactStatusHidden != true
            ? resultSweep.presentationNotices(from: queue.left + queue.right).filter {
                ($0.id != AIAccountBalanceNoticeController.pinnedID || settings.supportsStatusIconsInIsland
                    || settings.collapsedIslandBubblesEnabled)
                    && (state?.hidesVoiceProcessingIndicator != true || !$0.id.hasPrefix("voice-processing-"))
            } : []
        if suppression.isTransientNoticePresented, let transientMessageCreatedAt,
           suppression.transientDisplayID == nil || suppression.transientDisplayID == displayID {
            notices.append(IslandNotice(id: "island-transient-message", title: "", createdAt: transientMessageCreatedAt))
        }
        return SystemAVHUD.isSelected(createdAt: createdAt, notices: notices, settings: settings,
                                      systemMonitorAvailable: !isSweeping && availableStatusIcons.contains(where: \.isSystemMonitor))
    }

    func setSystemAVHUDDisplayID(_ displayID: UInt32?, microphoneMutedOn muteDisplayID: UInt32? = nil) {
        guard systemAVHUDDisplayID != displayID || microphoneMutedDisplayID != muteDisplayID else { return }
        systemAVHUDDisplayID = displayID
        microphoneMutedDisplayID = muteDisplayID
        updatePanels()
    }

    func occupiedCompactFrame(on displayID: CGDirectDisplayID) -> CGRect? {
        panelsByDisplayID[displayID]?.occupiedFrame
    }

    func compactBarFrame(on displayID: CGDirectDisplayID) -> CGRect? {
        panelsByDisplayID[displayID]?.displayState.compactLayout?.frame
    }

    func petAnchor(
        on displayID: CGDirectDisplayID,
        for layout: ScreenOverlayLayout,
        configuration: ScreenLayoutConfiguration
    ) -> CollapsedPetAnchor? {
        guard let panels = panelsByDisplayID[displayID] else { return nil }
        if let anchor = panels.petAnchor {
            guard panels.compactConfiguration == configuration,
                  panels.compactScreenFrame == layout.screenFrame else {
                return nil
            }
            return anchor
        }
        return CollapsedPetAnchor(
            targetCompactFrame: layout.collapsedFrame,
            panelCompactFrame: layout.collapsedFrame,
            animation: nil
        )
    }

    func hasOtherCompactContent(on displayID: CGDirectDisplayID, excludingNoticeIDs: Set<String>) -> Bool {
        let snapshots = screenSnapshotProvider()
        guard let snapshot = snapshots.first(where: { $0.displayID == displayID }),
              let resolved = settingsStore.settings.islandSettings(for: snapshot, displayCount: snapshots.count) else {
            return false
        }
        let settings = CollapsedIslandBubbleDebug.settings(resolved)
        let onNoticeDisplay = resolvedDisplayIDs(from: Set(snapshots.map(\.displayID))).contains(displayID)
            || configuredDisplayIDs.isEmpty
        let noticesEnabled = settings.sideNoticesEnabled && onNoticeDisplay
        let allNotices = noticesEnabled
            ? CollapsedIslandBubbleDebug.notices(
                resultSweep.presentationNotices(from: queue.left + queue.right),
                settings: settings,
                showBubbles: debugBubblesVisible
            )
            : []
        let otherNotices = allNotices.filter { !excludingNoticeIDs.contains($0.id) }
        if !otherNotices.isEmpty { return true }
        if noticesEnabled && resultSweep.current != nil { return true }
        if settings.showsBrowserDownloadProgress && !browserDownloads.snapshots.isEmpty { return true }
        if let displayState = panelsByDisplayID[displayID]?.displayState {
            if !displayState.isIdleNotch { return true }
            if displayState.bubbles.contains(where: { bubble in
                bubble.presentation.dismissalIDs.isEmpty
                    || !bubble.presentation.dismissalIDs.allSatisfy(excludingNoticeIDs.contains)
            }) {
                return true
            }
        }
        return false
    }

    /// The clipboard assistant takes over the notch row, so notices give way while it is up.
    func setClipboardAssistantVisible(_ visible: Bool, on displayID: UInt32? = nil) {
        updateSuppression {
            $0.isClipboardAssistantVisible = visible
            $0.clipboardDisplayID = visible ? displayID : nil
        }
    }

    func setScreenLocked(_ locked: Bool) {
        updateSuppression { $0.isScreenLocked = locked }
    }

    private func updateSuppression(_ mutate: (inout SideNoticeSuppression) -> Void) {
        var updated = suppression
        mutate(&updated)
        guard updated != suppression else { return }
        suppression = updated
        updatePanels()
    }

    func setScreenshotActive(_ active: Bool) {
        guard isScreenshotActive != active else { return }
        isScreenshotActive = active
        if active {
            hideAllPanels()
        } else {
            updatePanels()
        }
    }

    func setScreenshotCaptureInProgress(_ active: Bool) {
        guard isScreenshotCaptureInProgress != active else { return }
        isScreenshotCaptureInProgress = active
        if active {
            for panels in panelsByDisplayID.values {
                panels.cancelCompactResize()
                panels.bubbleDismissTask?.cancel()
                panels.bubbleDismissTask = nil
            }
        } else {
            updatePanels()
        }
    }

    private func updatePanels(on displayID: CGDirectDisplayID? = nil, rejoiningActiveSpace: Bool = false) {
        guard !isStopped else { return }
        if isScreenshotCaptureInProgress {
            if suppression.isScreenLocked { hideAllPanels() }
            return
        }
        let snapshots = screenSnapshotProvider()
        guard !snapshots.isEmpty else {
            hideAllPanels()
            panelsByDisplayID.removeAll()
            return
        }

        let connectedDisplayIDs = Set(snapshots.map { UInt32($0.displayID) })
        let visibleDisplayIDs = Set(snapshots.compactMap { snapshot in
            settingsStore.settings.islandSettings(for: snapshot, displayCount: snapshots.count) == nil
                ? nil : UInt32(snapshot.displayID)
        })
        let noticeDisplayIDs = resolvedDisplayIDs(from: connectedDisplayIDs)
        removePanels(except: visibleDisplayIDs)
        let date = now()

        for currentSnapshot in snapshots where visibleDisplayIDs.contains(UInt32(currentSnapshot.displayID)) {
            if let displayID, currentSnapshot.displayID != displayID { continue }
            guard let resolvedSettings = settingsStore.settings.islandSettings(for: currentSnapshot, displayCount: snapshots.count) else { continue }
            let settings = CollapsedIslandBubbleDebug.settings(resolvedSettings)
            let panels = panels(for: currentSnapshot.displayID)
            let snapshot = Self.snapshotPreservingPhysicalNotch(
                currentSnapshot,
                lastPhysicalSnapshot: &panels.lastPhysicalSnapshot
            )
            let displayState = panels.displayState
            let noticesEnabled = settings.sideNoticesEnabled && noticeDisplayIDs.contains(snapshot.displayID)
            displayState.update(\.noticesEnabled, to: noticesEnabled)
            displayState.update(\.islandLayoutStyle, to: settings.islandLayoutStyle)
            displayState.update(\.notchBackground, to: settings.islandNotchBackground)
            displayState.update(\.systemMonitorAvailable, to: availableStatusIcons.contains(where: \.isSystemMonitor))
            displayState.update(\.hidesVoiceProcessingIndicator, to: hidesVoiceProcessingIndicator(
                on: snapshot.displayID
            ))
            var compactNotices = (noticesEnabled ? CollapsedIslandBubbleDebug.notices(
                resultSweep.presentationNotices(from: queue.left + queue.right), settings: settings, showBubbles: debugBubblesVisible
            ) : []).filter {
                $0.id != AIAccountBalanceNoticeController.pinnedID || settings.supportsStatusIconsInIsland
                    || settings.collapsedIslandBubblesEnabled
            }
            if displayState.hidesVoiceProcessingIndicator {
                compactNotices = Self.noticesWithoutVoiceProcessing(compactNotices)
            }
            let presentsNewCompactStatus = Self.updateCompactVisibility(
                notices: compactNotices, settings: settings, displayState: displayState
            )
            let configuration = compactConfiguration(
                for: compactNotices, at: date, statusHidden: displayState.compactStatusHidden, settings: settings,
                displayID: snapshot.displayID, noticesEnabled: noticesEnabled
            )
            let screenLayout = ScreenLayoutEngine(configuration: configuration).layout(for: snapshot)
            displayState.update(\.statusIcons, to: configuration.statusIconSize == nil || (noticesEnabled && resultSweep.current != nil)
                ? [] : availableStatusIcons)
            let scopedSuppression = suppression.scoped(to: snapshot.displayID)
            if isScreenshotActive || isPlacementSelectionActive || systemAVHUDDisplayID == snapshot.displayID
                || scopedSuppression.isScreenLocked || scopedSuppression.isVoiceRecording
                || scopedSuppression.isClipboardAssistantVisible || scopedSuppression.isTransientNoticePresented {
                panels.orderOut()
                onCompactLayoutChanged?(snapshot.displayID, configuration.expandsForDetailedStatus,
                                        configuration.compactStatusLength, configuration.compactStatusSideWidth,
                                        configuration.statusIconSize)
                continue
            }
            if scopedSuppression.isIslandExpanded {
                if panels.bubbleDismissTask == nil { panels.orderOut() }
                onCompactLayoutChanged?(snapshot.displayID, configuration.expandsForDetailedStatus,
                                        configuration.compactStatusLength, configuration.compactStatusSideWidth,
                                        configuration.statusIconSize)
                continue
            }
            displayState.update(\.islandEdge, to: screenLayout.edge)
            displayState.update(\.placementMode, to: screenLayout.placementMode)
            displayState.update(\.compactBarCenterInset, to: screenLayout.style == .pill
                ? (screenLayout.placementMode == .camera
                    ? max(ScreenLayoutConfiguration.cameraPillCenterWidth, screenLayout.centerOcclusionWidth)
                    : screenLayout.centerOcclusionWidth) : screenLayout.topology.hasPhysicalNotch
                ? screenLayout.collapsedFrame.width : 0)
            let isSweeping = noticesEnabled && resultSweep.current != nil
            let presentation = compactBarPresentation(
                for: snapshot, layout: screenLayout, configuration: configuration, settings: settings,
                notices: displayState.compactStatusHidden && !isSweeping ? [] : compactNotices,
                isSweeping: isSweeping, displayCount: snapshots.count,
                microphoneMuted: microphoneMutedDisplayID == snapshot.displayID
            )
            let compactBarFrame = presentation?.frame
                ?? (screenLayout.style == .pill ? screenLayout.collapsedFrame : layoutEngine.compactBarFrame(for: snapshot))
            displayState.update(\.compactWingHeight, to: screenLayout.edge.isVertical ? compactBarFrame.width : compactBarFrame.height)
            let refreshesPetAnchor = updateCompactBar(
                screen: snapshot,
                settings: settings,
                presentation: presentation,
                notices: compactNotices,
                panels: panels,
                rejoiningActiveSpace: rejoiningActiveSpace,
                presentsNewCompactStatus: presentsNewCompactStatus,
                at: date
            )
            onCompactLayoutChanged?(snapshot.displayID, configuration.expandsForDetailedStatus,
                                    configuration.compactStatusLength, configuration.compactStatusSideWidth,
                                    configuration.statusIconSize)
            if refreshesPetAnchor {
                onBubbleLayoutChanged?()
            }
        }
    }

    static func snapshotPreservingPhysicalNotch(
        _ snapshot: ScreenSnapshot,
        lastPhysicalSnapshot: inout ScreenSnapshot?
    ) -> ScreenSnapshot {
        if ScreenLayoutEngine().layout(for: snapshot).topology.hasPhysicalNotch {
            lastPhysicalSnapshot = snapshot
            return snapshot
        }
        guard snapshot.auxiliaryTopLeftArea == nil || snapshot.auxiliaryTopRightArea == nil,
              let lastPhysicalSnapshot,
              lastPhysicalSnapshot.displayID == snapshot.displayID,
              lastPhysicalSnapshot.frame == snapshot.frame
        else {
            return snapshot
        }
        var resolved = snapshot
        resolved.auxiliaryTopLeftArea = lastPhysicalSnapshot.auxiliaryTopLeftArea
        resolved.auxiliaryTopRightArea = lastPhysicalSnapshot.auxiliaryTopRightArea
        return resolved
    }

    private func hidesVoiceProcessingIndicator(on displayID: CGDirectDisplayID) -> Bool {
        guard let voiceProcessingDisplayID else { return false }
        return UInt32(displayID) != voiceProcessingDisplayID
    }

    private static func noticesWithoutVoiceProcessing(_ notices: [IslandNotice]) -> [IslandNotice] {
        notices.filter { !$0.id.hasPrefix("voice-processing-") }
    }

    func compactConfiguration(
        for notices: [IslandNotice], at date: Date, statusHidden: Bool = false,
        settings: FeatureSettings? = nil, displayID: UInt32? = nil, noticesEnabled: Bool = true
    ) -> ScreenLayoutConfiguration {
        let settings = settings ?? settingsStore.settings
        let suppression = displayID.map { self.suppression.scoped(to: $0) } ?? self.suppression
        let candidates = (settings.sideNoticesEnabled && noticesEnabled ? notices : []).filter {
            $0.id != AIAccountBalanceNoticeController.pinnedID || settings.supportsStatusIconsInIsland
                || settings.collapsedIslandBubblesEnabled
        }
        let notices = CollapsedIslandBubbles.mainNotices(from: candidates, settings: settings)
        let isSweeping = settings.sideNoticesEnabled && noticesEnabled && resultSweep.current != nil
        var configuration = settings.islandScreenConfiguration
        if configuration.layoutStyle == .pill, configuration.placement.mode == .custom,
           suppression.isTransientNoticePresented, let transientMessage {
            configuration.compactStatusLength = CompactPillStatusContent.transientPresentation(message: transientMessage)
                .length(thickness: max(configuration.pillSize.height, CompactPillStatusPresentation.minimumThickness),
                        edge: configuration.placement.edge)
            return configuration
        }
        if let information = FloatingIslandInformationLayout(
            notices: statusHidden ? [] : notices, icons: availableStatusIcons,
            settings: settings, item: media.snapshot, at: date
        ), !suppression.isVoiceRecording, !suppression.isTransientNoticePresented, !isSweeping {
            configuration.statusIconSize = information.size
            return configuration
        }
        let systemMonitorAvailable = !isSweeping && availableStatusIcons.contains(where: \.isSystemMonitor)
        let sizing = layoutEngine.compactBarSizing(
            for: statusHidden && !isSweeping ? [] : notices, settings: settings,
            browserDownloadCount: settings.showsBrowserDownloadProgress
                ? browserDownloads.snapshots.count : 0,
            systemMonitorAvailable: systemMonitorAvailable,
            mediaItem: media.snapshot
        )
        configuration.expandsForDetailedStatus = sizing?.expandsForDetailedStatus == true
        configuration.compactStatusLength = sizing?.customPillLength
        configuration.compactStatusSideWidth = sizing?.compactStatusSideWidth
        if configuration.layoutStyle == .pill, configuration.placement.mode == .custom,
           let presentation = sizing?.customPillPresentation {
            let text = CompactPillStatusContent.displayText(
                for: presentation, settings: settings, item: media.snapshot, at: date
            )
            configuration.compactStatusLength = presentation.length(
                thickness: max(configuration.pillSize.height, CompactPillStatusPresentation.minimumThickness),
                edge: configuration.placement.edge, text: text, item: media.snapshot
            )
        }
        let selectedPriority = SideNoticeLayoutEngine.selectedCompactStatusPriority(
            for: statusHidden ? [] : notices, settings: settings,
            systemMonitorAvailable: availableStatusIcons.contains(where: \.isSystemMonitor)
        )
        if settings.effectiveStatusIconDestination == .island,
           sizing == nil || (selectedPriority == .systemMonitor && sizing?.customPillPresentation?.priority != nil),
           !suppression.isVoiceRecording, !suppression.isTransientNoticePresented, !isSweeping {
            configuration.statusIconSize = IslandStatusIconLayout.size(icons: availableStatusIcons,
                                                                       edge: configuration.placement.edge)
            configuration.expandsForDetailedStatus = false
            configuration.compactStatusLength = nil
        }
        return configuration
    }

    func compactFrame(
        for snapshot: ScreenSnapshot, notices: [IslandNotice], at date: Date = .now,
        statusHidden: Bool = false
    ) -> CGRect? {
        let snapshots = screenSnapshotProvider()
        guard let resolved = settingsStore.settings.islandSettings(for: snapshot, displayCount: snapshots.count) else { return nil }
        let settings = CollapsedIslandBubbleDebug.settings(resolved)
        let onNoticeDisplay = resolvedDisplayIDs(from: Set(snapshots.map(\.displayID))).contains(snapshot.displayID)
            || configuredDisplayIDs.isEmpty
        let noticesEnabled = settings.sideNoticesEnabled && onNoticeDisplay
        let notices = (noticesEnabled ? CollapsedIslandBubbleDebug.notices(
            notices, settings: settings, showBubbles: debugBubblesVisible
        ) : []).filter {
            $0.id != AIAccountBalanceNoticeController.pinnedID || settings.supportsStatusIconsInIsland
                || settings.collapsedIslandBubblesEnabled
        }
        let configuration = compactConfiguration(for: notices, at: date, statusHidden: statusHidden, settings: settings,
                                                 displayID: snapshot.displayID, noticesEnabled: noticesEnabled)
        let layout = ScreenLayoutEngine(configuration: configuration).layout(for: snapshot)
        let isSweeping = noticesEnabled && resultSweep.current != nil
        let presentation = compactBarPresentation(
            for: snapshot, layout: layout, configuration: configuration, settings: settings,
            notices: statusHidden && !isSweeping ? [] : notices,
            isSweeping: isSweeping, displayCount: snapshots.count,
            microphoneMuted: microphoneMutedDisplayID == snapshot.displayID
        )
        return presentation?.occupiedFrame
    }

    private struct CompactBarPresentation {
        let frame: CGRect
        let isIdleNotch: Bool
        let bubbles: CollapsedIslandBubbles

        var occupiedFrame: CGRect { bubbles.contentFrame(around: frame) }
    }

    private func compactBarPresentation(
        for snapshot: ScreenSnapshot, layout: ScreenOverlayLayout, configuration: ScreenLayoutConfiguration,
        settings: FeatureSettings, notices: [IslandNotice], isSweeping: Bool, displayCount: Int,
        microphoneMuted: Bool
    ) -> CompactBarPresentation? {
        let bubbles = CollapsedIslandBubbles(notices: notices, settings: settings,
                                             browserDownloadCount: browserDownloads.snapshots.count,
                                             microphoneMuted: microphoneMuted)
        let notices = bubbles.mainNotices
        if layout.style == .pill {
            if !settings.supportsHidingIdleIsland || isSweeping || configuration.compactStatusLength != nil {
                return CompactBarPresentation(frame: layout.collapsedFrame, isIdleNotch: false, bubbles: bubbles)
            }
        } else {
            let statusFrame = layoutEngine.compactBarFrame(
                for: snapshot, notices: notices, settings: settings,
                browserDownloadCount: settings.showsBrowserDownloadProgress ? browserDownloads.snapshots.count : 0,
                systemMonitorAvailable: !isSweeping && availableStatusIcons.contains(where: \.isSystemMonitor),
                mediaItem: media.snapshot
            )
            if let frame = Self.resultSweepFrame(
                statusFrame: statusFrame,
                idleFrame: layoutEngine.compactBarFrame(for: snapshot),
                hasPhysicalNotch: layout.topology.hasPhysicalNotch,
                isSweeping: isSweeping
            ) {
                return CompactBarPresentation(frame: frame, isIdleNotch: false, bubbles: bubbles)
            }
        }
        guard !bubbles.items.isEmpty || settings.showsIdleIsland(displayCount: displayCount) else { return nil }
        return CompactBarPresentation(frame: layout.collapsedFrame, isIdleNotch: true, bubbles: bubbles)
    }

    static func resultSweepFrame(
        statusFrame: CGRect?,
        idleFrame: CGRect,
        hasPhysicalNotch: Bool,
        isSweeping: Bool
    ) -> CGRect? {
        guard isSweeping else { return statusFrame }
        let frame = statusFrame ?? idleFrame
        // Leave a visible strip beneath the hardware notch so the sweep crosses the center too.
        let height = hasPhysicalNotch ? max(frame.height, idleFrame.height + 2) : frame.height
        return CGRect(x: frame.minX, y: frame.maxY - height, width: frame.width, height: height)
    }

    static func updateCompactVisibility(
        notices: [IslandNotice], settings: FeatureSettings, displayState: SideNoticeDisplayState
    ) -> Bool {
        let compactStatusIDs = Set(notices.map(\.id))
        let presentsNewCompactStatus = !compactStatusIDs.isSubset(of: displayState.compactStatusIDs)
        if compactStatusIDs != displayState.compactStatusIDs {
            displayState.compactStatusIDs = compactStatusIDs
            displayState.compactStatusHidden = false
        }
        if CompactStatusVisibilityPolicy.mustRemainVisible(
            notices: notices,
            selectedNotice: SideNoticeLayoutEngine().compactBarSizing(for: notices, settings: settings)?.customPillPresentation?.notice,
            activityDuration: settings.activityNoticeDisplayDuration,
            focusDuration: settings.focusModeNoticeDisplayDuration
        ) {
            displayState.compactStatusHidden = false
        }
        return presentsNewCompactStatus
    }

    func publishCompactLayout(on displayID: CGDirectDisplayID) {
        let snapshots = screenSnapshotProvider()
        let resolvedSettings: FeatureSettings
        if let snapshot = snapshots.first(where: { $0.displayID == displayID }) {
            guard let resolved = settingsStore.settings.islandSettings(for: snapshot, displayCount: snapshots.count) else { return }
            resolvedSettings = resolved
        } else {
            resolvedSettings = settingsStore.settings
        }
        let settings = CollapsedIslandBubbleDebug.settings(resolvedSettings)
        let displayState = panelsByDisplayID[displayID]?.displayState
        let noticesEnabled = resolvedDisplayIDs(from: Set(snapshots.map(\.displayID))).contains(displayID)
            || configuredDisplayIDs.isEmpty
        var notices = CollapsedIslandBubbleDebug.notices(resultSweep.presentationNotices(from: queue.left + queue.right),
                                                         settings: settings, showBubbles: debugBubblesVisible)
        if hidesVoiceProcessingIndicator(on: displayID) {
            notices = Self.noticesWithoutVoiceProcessing(notices)
        }
        let configuration = compactConfiguration(
            for: notices, at: now(), statusHidden: displayState?.compactStatusHidden == true, settings: settings,
            displayID: displayID, noticesEnabled: noticesEnabled
        )
        onCompactLayoutChanged?(displayID, configuration.expandsForDetailedStatus, configuration.compactStatusLength,
                                configuration.compactStatusSideWidth,
                                configuration.statusIconSize)
    }

    private func updateCompactBar(
        screen snapshot: ScreenSnapshot,
        settings: FeatureSettings,
        presentation: CompactBarPresentation?,
        notices: [IslandNotice],
        panels: DisplayPanels,
        rejoiningActiveSpace: Bool,
        presentsNewCompactStatus: Bool,
        at date: Date
    ) -> Bool {
        let displayState = panels.displayState
        panels.bubbleDismissTask?.cancel()
        panels.bubbleDismissTask = nil
        displayState.update(\.isRecyclingIntoExpandedIsland, to: false)
        let showsCompactBar = presentation != nil
        if !showsCompactBar {
            if panels.targetCompactFrame == nil, panels.compactResizeTask != nil { return false }
            guard panels.compactBar?.isVisible == true,
                  !displayState.isIdleNotch || !displayState.bubbles.isEmpty || !displayState.recyclingBubbles.isEmpty else {
                panels.hideCompactBar()
                return false
            }
        }
        let isIdleNotch = presentation?.isIdleNotch ?? displayState.isIdleNotch
        displayState.update(\.isIdleNotch, to: isIdleNotch)
        let configuration = settings.islandScreenConfiguration
        let layout = ScreenLayoutEngine(configuration: configuration).layout(for: snapshot)
        let frame = presentation?.frame ?? layout.collapsedFrame
        let desiredFrame = presentation?.occupiedFrame.integral
        let targetOccupiedFrame = desiredFrame ?? frame.integral
        // Keep the SkyLight-delegated compact bar strictly bounded to the island and active
        // side capsules so it never covers the macOS menu bar to the left or right.
        let targetPanelFrame = targetOccupiedFrame
        let bubbles = presentation?.bubbles.items ?? []
        let previousBubbles = displayState.bubbles
        let reducesMotion = reduceMotion()
        if layout.topology.hasPhysicalNotch {
            displayState.update(\.compactBarCenterInset, to: layout.topology.anchorFrame.width)
        }
        let panel = ensureCompactBarPanel(in: panels)
        let previousCanvas = displayState.compactLayout?.panelFrame
        let previousOccupiedFrame = panels.occupiedFrame
        let previousPetAnchor = panels.petAnchor
        if !panel.isVisible {
            let anchor = layout.collapsedFrame
            let canvas = reducesMotion ? targetPanelFrame : anchor.union(targetPanelFrame).integral
            displayState.compactLayout = CompactStatusBarLayout(frame: anchor, panelFrame: canvas, animation: nil)
            panel.resize(to: canvas, animated: false)
            panel.contentView?.layoutSubtreeIfNeeded()
            panels.compactConfiguration = configuration
            panels.compactScreenFrame = snapshot.frame
        }
        let information = FloatingIslandInformationLayout(
            notices: displayState.compactStatusHidden ? [] : notices, icons: displayState.statusIcons,
            settings: settings, item: media.snapshot, at: date
        )
        let hasInteractiveBubble = bubbles.contains {
            !$0.presentation.dismissalIDs.isEmpty
                || $0.presentation.priority == .focusCountdown
                || $0.presentation.priority == .meeting
        }
        panel.ignoresMouseEvents = !showsCompactBar || (!hasInteractiveBubble
            && (isIdleNotch || Self.compactPanelIgnoresMouseEvents(
                statusIcons: displayState.statusIcons, information: information
            )))
        panel.level = isScreenshotActive ? IslandPanel.onBottomLevel : IslandPanel.onTopLevel
        if settings.islandLayoutStyle == .pill && !settings.islandCollapsedOnTop {
            panel.level = IslandPanel.onBottomLevel
        }
        let removedBubbles = previousBubbles.filter { previous in !bubbles.contains { $0.side == previous.side } }
        if displayState.compactLayout?.frame != frame || panels.targetCompactFrame != desiredFrame
            || panels.compactConfiguration != configuration || panels.compactScreenFrame != snapshot.frame
            || (panels.compactResizeTask == nil && (panel.frame != targetPanelFrame || !displayState.recyclingBubbles.isEmpty)) {
            panels.cancelCompactResize()
            panels.targetCompactFrame = desiredFrame
            let animated = !reducesMotion
                && panels.compactConfiguration == configuration
                && panels.compactScreenFrame == snapshot.frame
            let nextRetained = animated ? (displayState.recyclingBubbles + removedBubbles).filter { removed in
                !bubbles.contains { $0.side == removed.side }
            } : []
            if !showsCompactBar && !animated {
                panels.hideCompactBar()
                return !previousBubbles.isEmpty || previousPetAnchor != nil
            }
            let panelFrame = animated ? panel.frame.union(targetPanelFrame).integral : targetPanelFrame
            panels.occupiedFrame = animated ? (previousOccupiedFrame ?? targetOccupiedFrame).union(targetOccupiedFrame)
                : targetOccupiedFrame
            let targetPetFrame = presentation?.occupiedFrame ?? frame
            let previousPetTarget = previousPetAnchor?.targetCompactFrame ?? layout.collapsedFrame
            let previousPetCanvas = previousPetAnchor?.panelCompactFrame ?? layout.collapsedFrame
            let petCanvas = animated ? previousPetCanvas.union(targetPetFrame) : targetPetFrame
            let previous = displayState.compactLayout?.frame ?? panel.frame
            let isGrowing = displayState.islandEdge.isVertical
                ? frame.height > previous.height : frame.width > previous.width
            let petAnimation: Animation?
            if !animated || targetPetFrame == previousPetTarget {
                petAnimation = nil
            } else if frame == previous, Set(previousBubbles.map(\.side)) != Set(bubbles.map(\.side)) {
                petAnimation = ZislaMotion.islandBubble
            } else {
                let grows = frame != previous ? isGrowing : (displayState.islandEdge.isVertical
                    ? targetPetFrame.height > previousPetTarget.height
                    : targetPetFrame.width > previousPetTarget.width)
                petAnimation = grows ? ZislaMotion.islandReveal : ZislaMotion.islandRecycle
            }
            panels.petAnchor = CollapsedPetAnchor(
                targetCompactFrame: targetPetFrame,
                panelCompactFrame: petCanvas,
                animation: petAnimation
            )
            displayState.compactLayout = CompactStatusBarLayout(
                frame: frame, panelFrame: panelFrame,
                animation: animated ? (isGrowing ? ZislaMotion.islandReveal : ZislaMotion.islandRecycle) : nil
            )
            panels.compactConfiguration = configuration
            panels.compactScreenFrame = snapshot.frame
            panel.resize(to: panelFrame, animated: false)
            displayState.update(\.recyclingBubbles, to: nextRetained)
            displayState.animatesBubbles = animated
            if panelFrame != targetPanelFrame || !showsCompactBar || !nextRetained.isEmpty
                || panels.occupiedFrame != targetOccupiedFrame {
                let delay = nextRetained.isEmpty ? ZislaMotion.islandRecycleSettleDelay : ZislaMotion.islandBubbleSettleDelay
                panels.compactResizeTask = Task { @MainActor [weak self, weak panels, weak panel, waitForCompactResize] in
                    try? await waitForCompactResize(delay)
                    guard !Task.isCancelled, let panels, let panel else { return }
                    panels.compactResizeTask = nil
                    panels.displayState.update(\.recyclingBubbles, to: [])
                    if showsCompactBar {
                        panels.occupiedFrame = targetOccupiedFrame
                        panels.petAnchor = CollapsedPetAnchor(
                            targetCompactFrame: targetPetFrame,
                            panelCompactFrame: targetPetFrame,
                            animation: nil
                        )
                        panels.displayState.compactLayout = CompactStatusBarLayout(
                            frame: frame, panelFrame: targetPanelFrame, animation: nil
                        )
                        panel.resize(to: targetPanelFrame, animated: false)
                    } else {
                        panels.hideCompactBar()
                    }
                    self?.onBubbleLayoutChanged?()
                }
            }
        }
        displayState.update(\.recyclingBubbles, to: displayState.recyclingBubbles.filter { removed in
            !bubbles.contains { $0.side == removed.side }
        })
        displayState.update(\.bubbles, to: bubbles)
        if Self.shouldOrderPanelFront(
            isVisible: panel.isVisible,
            rejoiningActiveSpace: rejoiningActiveSpace,
            presentsNewCompactStatus: presentsNewCompactStatus
        ) {
            panel.orderFrontRegardless()
        }
        return panels.petAnchor != previousPetAnchor
            || ((previousCanvas != displayState.compactLayout?.panelFrame || previousOccupiedFrame != panels.occupiedFrame)
                && (!previousBubbles.isEmpty || !bubbles.isEmpty))
    }

    private func ensureCompactBarPanel(in panels: DisplayPanels) -> IslandPanel {
        if let compactBar = panels.compactBar { return compactBar }
        let rootView = CompactStatusBarView(
            queue: queue,
            displayState: panels.displayState,
            media: media,
            browserDownloads: browserDownloads,
            settingsStore: settingsStore,
            resultSweep: resultSweep,
            pomodoro: pomodoro,
            onStatusHidden: { [weak self] in self?.updatePanels() },
            onCompactLengthChanged: { [weak self] _ in self?.updatePanels() },
            onJoinMeeting: { [weak self] in self?.onJoinMeeting?($0) },
            onOpenIMNotifications: { [weak self] in self?.onOpenIMNotifications?() },
            onOpenNoticeApp: { [weak self] in self?.onOpenNoticeApp?($0) }
        )
        let hostingView = NSHostingView(
            rootView: AppLanguageEnvironment(languageStore: languageStore, content: rootView)
        )
        hostingView.sizingOptions = []
        let panel = IslandPanel(
            contentView: hostingView,
            frame: CGRect(x: 0, y: 0, width: 240, height: 34)
        )
        panel.isDynamicIsland = true
        panel.ignoresMouseEvents = true
        panel.avoidsAppActivation = true
        SkyLightOperator.shared.delegateWindow(panel)
        panels.compactBar = panel
        return panel
    }

    static func shouldOrderPanelFront(
        isVisible: Bool,
        rejoiningActiveSpace: Bool,
        presentsNewCompactStatus: Bool
    ) -> Bool {
        !isVisible || rejoiningActiveSpace || presentsNewCompactStatus
    }

    static func compactPanelIgnoresMouseEvents(
        statusIcons: [IslandStatusIcon], information: FloatingIslandInformationLayout?
    ) -> Bool {
        let showsControls = information?.primary.contains {
            $0.presentation.priority == .focusCountdown || $0.presentation.priority == .meeting
                || !$0.presentation.dismissalIDs.isEmpty
        } == true
        return !statusIcons.isEmpty && !showsControls && information?.countdowns.isEmpty != false
    }

    func containsCompactControl(at point: CGPoint) -> Bool {
        panelsByDisplayID.values.contains { panels in
            guard let panel = panels.compactBar, panel.isVisible, !panel.ignoresMouseEvents,
                  let content = panel.contentView else { return false }
            @MainActor func containsControl(in view: NSView) -> Bool {
                if let region = view as? CompactIslandControlRegionView {
                    // SwiftUI snaps representable frames to pixels, leaving half-pixel seams at trigger boundaries.
                    let frame = panel.convertToScreen(view.convert(view.bounds, to: nil))
                        .insetBy(dx: -region.pixelAlignmentInset, dy: -region.pixelAlignmentInset)
                    return point.x >= frame.minX && point.x <= frame.maxX
                        && point.y >= frame.minY && point.y <= frame.maxY
                }
                return view.subviews.contains(where: containsControl)
            }
            return containsControl(in: content)
        }
    }

    func containsCompactPanel(_ window: NSWindow) -> Bool {
        panelsByDisplayID.values.contains { $0.compactBar === window }
    }

    func compactGestureTarget(at point: CGPoint) -> IslandGestureHitContext? {
        guard let (displayID, panels) = panelsByDisplayID.first(where: { _, panels in
            guard let panel = panels.compactBar, panel.isVisible else { return false }
            guard (panels.occupiedFrame ?? panel.frame).contains(point) else { return false }
            if panel.level.rawValue < IslandPanel.onTopLevel.rawValue,
               isCompactPanelOccluded(panel, point) {
                return false
            }
            return true
        }), let panel = panels.compactBar else {
            return nil
        }
        let snapshots = screenSnapshotProvider()
        let displayState = panels.displayState
        let mainFrame = displayState.compactLayout?.frame ?? panel.frame
        let resolvedSettings: FeatureSettings
        if let snapshot = snapshots.first(where: { $0.displayID == displayID }),
           let resolved = settingsStore.settings.islandSettings(for: snapshot, displayCount: snapshots.count) {
            resolvedSettings = CollapsedIslandBubbleDebug.settings(resolved)
        } else {
            resolvedSettings = CollapsedIslandBubbleDebug.settings(settingsStore.settings)
        }
        let scopedNotices: [IslandNotice]
        let notices: [IslandNotice]
        if displayState.noticesEnabled && !displayState.compactStatusHidden {
            let raw = CollapsedIslandBubbleDebug.notices(
                resultSweep.presentationNotices(from: queue.left + queue.right),
                settings: resolvedSettings,
                showBubbles: debugBubblesVisible
            ).filter {
                $0.id != AIAccountBalanceNoticeController.pinnedID || resolvedSettings.supportsStatusIconsInIsland
                    || resolvedSettings.collapsedIslandBubblesEnabled
            }
            scopedNotices = displayState.hidesVoiceProcessingIndicator ? Self.noticesWithoutVoiceProcessing(raw) : raw
            notices = CollapsedIslandBubbles.mainNotices(from: scopedNotices, settings: resolvedSettings)
        } else {
            scopedNotices = []
            notices = []
        }

        for bubble in displayState.bubbles {
            let originX = bubble.side == .left
                ? mainFrame.minX - CollapsedIslandBubbles.gap - bubble.width
                : mainFrame.maxX + CollapsedIslandBubbles.gap
            let bubbleFrame = CGRect(x: originX, y: mainFrame.minY, width: bubble.width, height: mainFrame.height)
            guard bubbleFrame.contains(point) else { continue }
            let dismissalIDs = Self.gestureDismissalIDs(for: bubble.presentation, in: scopedNotices)
            return IslandGestureHitContext(
                target: IslandGestureTarget(
                    zone: .collapsed,
                    hasDismissibleNotice: !dismissalIDs.isEmpty
                ),
                dismissalIDs: dismissalIDs,
                dismissesAppTransientMessage: false,
                pointerLocation: point
            )
        }

        let selectedPriority = SideNoticeLayoutEngine.selectedCompactStatusPriority(
            for: notices,
            settings: resolvedSettings,
            systemMonitorAvailable: displayState.systemMonitorAvailable
        )
        let info = FloatingIslandInformationLayout(
            notices: notices,
            icons: displayState.statusIcons,
            settings: resolvedSettings,
            item: media.snapshot,
            at: now()
        )
        let dismissalIDs: [String]
        let hasMediaControls: Bool
        if let info {
            if let status = info.status(at: point, in: mainFrame) {
                dismissalIDs = Self.gestureDismissalIDs(for: status.presentation, in: notices)
                hasMediaControls = status.presentation.isMedia && media.snapshot?.supportsControls == true
            } else {
                dismissalIDs = []
                hasMediaControls = false
            }
        } else {
            if selectedPriority == .transient,
               let presentation = SideNoticeLayoutEngine.transientCompactPresentation(for: notices) {
                dismissalIDs = Self.gestureDismissalIDs(for: presentation, in: notices)
            } else if let selectedPriority,
                      let presentation = SideNoticeLayoutEngine().compactPillPresentations(for: notices, settings: resolvedSettings)
                          .first(where: { $0.priority == selectedPriority }) {
                dismissalIDs = Self.gestureDismissalIDs(for: presentation, in: notices)
            } else {
                dismissalIDs = []
            }
            let hasMediaNotice = notices.contains { $0.id.hasPrefix("media-active-") }
            hasMediaControls = selectedPriority == .media
                && hasMediaNotice
                && media.snapshot?.supportsControls == true
        }

        return IslandGestureHitContext(
            target: IslandGestureTarget(
                zone: .collapsed,
                hasDismissibleNotice: !dismissalIDs.isEmpty,
                hasMediaControls: hasMediaControls
            ),
            dismissalIDs: dismissalIDs,
            dismissesAppTransientMessage: false,
            pointerLocation: point
        )
    }

    static func isWindowOccluded(
        windowNumber: Int,
        at point: CGPoint,
        mainScreenMaxY: CGFloat,
        windowInfoProvider: (Int) -> [[String: Any]]? = { windowNumber in
            CGWindowListCopyWindowInfo(
                [.optionOnScreenAboveWindow, .excludeDesktopElements],
                CGWindowID(windowNumber)
            ) as? [[String: Any]]
        }
    ) -> Bool {
        guard windowNumber > 0, let windows = windowInfoProvider(windowNumber) else { return false }
        let quartzPoint = WindowPreviewLayout.quartzPoint(for: point, mainScreenTop: mainScreenMaxY)
        return windows.contains { info in
            let alpha = info[kCGWindowAlpha as String] as? Double ?? 1
            guard alpha > 0,
                  let layer = info[kCGWindowLayer as String] as? Int,
                  layer >= 0,
                  let bounds = info[kCGWindowBounds as String] as? [String: Any],
                  let rect = CGRect(dictionaryRepresentation: bounds as CFDictionary)
            else { return false }
            return rect.contains(quartzPoint)
        }
    }

    static func gestureDismissalIDs(
        for presentation: CompactPillStatusPresentation,
        in notices: [IslandNotice]
    ) -> [String] {
        if !presentation.dismissalIDs.isEmpty {
            return presentation.dismissalIDs
        }
        let notice = presentation.notice
        if notice.style == .headphone
            || notice.id.hasPrefix("focus-transition")
            || LowBatteryNoticeController.isLowBatteryNotice(notice)
            || AIAccountBalance.isLowBalanceNotice(notice) {
            return [notice.id]
        }
        if notice.id.hasPrefix("toolbox-reminder-") {
            let ids = notices.filter { $0.id.hasPrefix("toolbox-reminder-") }.map(\.id)
            return ids.isEmpty ? [notice.id] : ids
        }
        if notice.id.hasPrefix("mail-notification-") || notice.id.hasPrefix("update-available-") {
            if let pairPrefix = pairedNoticePrefix(for: notice.id) {
                let ids = notices.filter { $0.id.hasPrefix(pairPrefix) }.map(\.id)
                if !ids.isEmpty { return ids }
            }
            return [notice.id]
        }
        return []
    }

    private static func pairedNoticePrefix(for id: String) -> String? {
        for suffix in ["-left", "-right"] where id.hasSuffix(suffix) {
            return String(id.dropLast(suffix.count)) + "-"
        }
        return nil
    }

    func dismissNotices(ids: [String]) {
        guard !ids.isEmpty else { return }
        for id in ids { queue.remove(id: id) }
        updatePanels()
    }

    private func panels(for displayID: CGDirectDisplayID) -> DisplayPanels {
        if let panels = panelsByDisplayID[displayID] { return panels }
        let panels = DisplayPanels()
        panelsByDisplayID[displayID] = panels
        return panels
    }

    private func resolvedDisplayIDs(from connectedDisplayIDs: Set<UInt32>) -> Set<UInt32> {
        let selected = configuredDisplayIDs.intersection(connectedDisplayIDs)
        return selected.isEmpty ? connectedDisplayIDs : selected
    }

    private func removePanels(except displayIDs: Set<UInt32>) {
        let removedIDs = panelsByDisplayID.keys.filter { !displayIDs.contains(UInt32($0)) }
        for displayID in removedIDs {
            panelsByDisplayID.removeValue(forKey: displayID)?.orderOut()
        }
    }

    private func hideAllPanels() {
        for panels in panelsByDisplayID.values {
            panels.orderOut()
        }
    }

    @objc private func screenParametersChanged(_ notification: Notification) {
        updatePanels()
    }

    @objc private func activeSpaceDidChange(_ notification: Notification) {
        updatePanels(rejoiningActiveSpace: true)
    }
}

@MainActor
private final class DisplayPanels {
    let displayState = SideNoticeDisplayState()
    var lastPhysicalSnapshot: ScreenSnapshot?
    var compactBar: IslandPanel?
    var compactConfiguration: ScreenLayoutConfiguration?
    var compactScreenFrame: CGRect?
    var targetCompactFrame: CGRect?
    var occupiedFrame: CGRect?
    var petAnchor: CollapsedPetAnchor?
    var compactResizeTask: Task<Void, Never>?
    var bubbleDismissTask: Task<Void, Never>?

    func cancelCompactResize() {
        compactResizeTask?.cancel()
        compactResizeTask = nil
    }

    func hideCompactBar() {
        cancelCompactResize()
        targetCompactFrame = nil
        occupiedFrame = nil
        petAnchor = nil
        compactBar?.orderOut(nil)
        displayState.update(\.compactLayout, to: nil)
        displayState.update(\.bubbles, to: [])
        displayState.update(\.recyclingBubbles, to: [])
        displayState.update(\.isRecyclingIntoExpandedIsland, to: false)
    }

    func orderOut() {
        bubbleDismissTask?.cancel()
        bubbleDismissTask = nil
        hideCompactBar()
    }
}
