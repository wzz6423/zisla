import AppKit
import Combine
import SkyLightWindow
import ZislaCore
import ZislaKit
import SwiftUI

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
    private var isPlacementSelectionActive = false
    private var transientMessage: String?
    private var statusIcons: [IslandStatusIcon] = []
    private var aiAttentionCount = 0
    private var availableStatusIcons: [IslandStatusIcon] {
        statusIcons.filter { !$0.isSystemMonitor || settingsStore.settings.systemMonitorEnabled }
    }
    var onCompactLayoutChanged: ((CGDirectDisplayID, Bool, CGFloat?, CGFloat?, CGSize?) -> Void)?
    var onJoinMeeting: ((String) -> Void)?
    var onOpenAIAttention: ((CGPoint) -> Void)?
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
    }

    func setDisplayIDs(_ displayIDs: Set<UInt32>) {
        guard configuredDisplayIDs != displayIDs else { return }
        configuredDisplayIDs = displayIDs
        updatePanels()
    }

    func setAIAttentionCount(_ count: Int) {
        guard aiAttentionCount != count else { return }
        aiAttentionCount = count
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
        if let displayID { panelsByDisplayID[displayID]?.orderOut() }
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
        transientMessage = presented ? message : nil
        suppression.isTransientNoticePresented = presented
        suppression.transientDisplayID = presented ? displayID : nil
        updatePanels()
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

    private func updatePanels(on displayID: CGDirectDisplayID? = nil, rejoiningActiveSpace: Bool = false) {
        guard !isStopped else { return }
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
            guard let settings = settingsStore.settings.islandSettings(for: currentSnapshot, displayCount: snapshots.count) else { continue }
            let panels = panels(for: currentSnapshot.displayID)
            let snapshot = Self.snapshotPreservingPhysicalNotch(
                currentSnapshot,
                lastPhysicalSnapshot: &panels.lastPhysicalSnapshot
            )
            let displayState = panels.displayState
            let noticesEnabled = noticeDisplayIDs.contains(snapshot.displayID)
            displayState.update(\.noticesEnabled, to: noticesEnabled)
            displayState.update(\.islandLayoutStyle, to: settings.islandLayoutStyle)
            displayState.update(\.systemMonitorAvailable, to: availableStatusIcons.contains(where: \.isSystemMonitor))
            displayState.update(\.hidesVoiceProcessingIndicator, to: hidesVoiceProcessingIndicator(
                on: snapshot.displayID
            ))
            var compactNotices = (noticesEnabled ? resultSweep.presentationNotices(from: queue.left + queue.right) : []).filter {
                $0.id != AIAccountBalanceNoticeController.pinnedID || settings.supportsStatusIconsInIsland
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
            onCompactLayoutChanged?(snapshot.displayID, configuration.expandsForDetailedStatus,
                                    configuration.compactStatusLength, configuration.compactStatusSideWidth,
                                    configuration.statusIconSize)
            if isScreenshotActive || isPlacementSelectionActive || suppression.scoped(to: snapshot.displayID).hidesNotices {
                panels.orderOut()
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
                isSweeping: isSweeping, displayCount: snapshots.count, showsAIAttention: noticesEnabled
            )
            let compactBarFrame = presentation?.frame
                ?? (screenLayout.style == .pill ? screenLayout.collapsedFrame : layoutEngine.compactBarFrame(for: snapshot))
            displayState.update(\.compactWingsEnabled, to: false)
            displayState.update(\.compactWingHeight, to: screenLayout.edge.isVertical ? compactBarFrame.width : compactBarFrame.height)
            displayState.update(\.reserveCompactWing, to: false)
            updateCompactBar(
                screen: snapshot,
                settings: settings,
                presentation: presentation,
                notices: compactNotices,
                panels: panels,
                rejoiningActiveSpace: rejoiningActiveSpace,
                presentsNewCompactStatus: presentsNewCompactStatus,
                at: date
            )
            updatePanel(
                side: .left,
                notices: noticesEnabled ? queue.left : [],
                screen: snapshot,
                panels: panels,
                rejoiningActiveSpace: rejoiningActiveSpace,
                presentsNewCompactStatus: presentsNewCompactStatus,
                configuration: configuration
            )
            updatePanel(
                side: .right,
                notices: noticesEnabled ? queue.right : [],
                screen: snapshot,
                panels: panels,
                rejoiningActiveSpace: rejoiningActiveSpace,
                presentsNewCompactStatus: presentsNewCompactStatus,
                configuration: configuration
            )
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
        let notices = (noticesEnabled ? notices : []).filter {
            $0.id != AIAccountBalanceNoticeController.pinnedID || settings.supportsStatusIconsInIsland
        }
        let isSweeping = noticesEnabled && resultSweep.current != nil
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
        let sizing = layoutEngine.compactBarSizing(
            for: statusHidden && !isSweeping ? [] : notices, settings: settings,
            browserDownloadCount: settings.showsBrowserDownloadProgress
                ? browserDownloads.snapshots.count : 0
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
        guard let settings = settingsStore.settings.islandSettings(for: snapshot, displayCount: snapshots.count) else { return nil }
        let noticesEnabled = resolvedDisplayIDs(from: Set(snapshots.map(\.displayID))).contains(snapshot.displayID)
            || configuredDisplayIDs.isEmpty
        let notices = (noticesEnabled ? notices : []).filter {
            $0.id != AIAccountBalanceNoticeController.pinnedID || settings.supportsStatusIconsInIsland
        }
        let configuration = compactConfiguration(for: notices, at: date, statusHidden: statusHidden, settings: settings,
                                                 displayID: snapshot.displayID, noticesEnabled: noticesEnabled)
        let layout = ScreenLayoutEngine(configuration: configuration).layout(for: snapshot)
        let isSweeping = noticesEnabled && resultSweep.current != nil
        return compactBarPresentation(
            for: snapshot, layout: layout, configuration: configuration, settings: settings,
            notices: statusHidden && !isSweeping ? [] : notices, isSweeping: isSweeping,
            displayCount: snapshots.count, showsAIAttention: noticesEnabled
        )?.frame
    }

    private struct CompactBarPresentation {
        let frame: CGRect
        let isIdleNotch: Bool
        var aiAttentionBadge: CompactAIAttentionBadge?
    }

    private func compactBarPresentation(
        for snapshot: ScreenSnapshot, layout: ScreenOverlayLayout, configuration: ScreenLayoutConfiguration,
        settings: FeatureSettings, notices: [IslandNotice], isSweeping: Bool, displayCount: Int,
        showsAIAttention: Bool
    ) -> CompactBarPresentation? {
        let status = regularCompactBarPresentation(for: snapshot, layout: layout, configuration: configuration,
                                                   settings: settings, notices: notices,
                                                   isSweeping: isSweeping, displayCount: displayCount)
        guard showsAIAttention, aiAttentionCount > 0 else { return status }
        let bounds = layout.placementMode == .custom ? layout.placementBounds : snapshot.frame
        let placement = CompactAIAttentionBadge.place(count: aiAttentionCount, nextTo: status?.frame ?? layout.collapsedFrame,
                                                      along: layout.edge, in: bounds)
        return CompactBarPresentation(frame: placement.frame, isIdleNotch: status?.isIdleNotch ?? true,
                                      aiAttentionBadge: placement.badge)
    }

    private func regularCompactBarPresentation(
        for snapshot: ScreenSnapshot, layout: ScreenOverlayLayout, configuration: ScreenLayoutConfiguration,
        settings: FeatureSettings, notices: [IslandNotice], isSweeping: Bool, displayCount: Int
    ) -> CompactBarPresentation? {
        if layout.style == .pill {
            if !settings.supportsHidingIdleIsland || isSweeping || configuration.compactStatusLength != nil {
                return CompactBarPresentation(frame: layout.collapsedFrame, isIdleNotch: false)
            }
        } else {
            let statusFrame = layoutEngine.compactBarFrame(
                for: snapshot, notices: notices, settings: settings,
                browserDownloadCount: settings.showsBrowserDownloadProgress ? browserDownloads.snapshots.count : 0
            )
            if let frame = Self.resultSweepFrame(
                statusFrame: statusFrame,
                idleFrame: layoutEngine.compactBarFrame(for: snapshot),
                hasPhysicalNotch: layout.topology.hasPhysicalNotch,
                isSweeping: isSweeping
            ) {
                return CompactBarPresentation(frame: frame, isIdleNotch: false)
            }
        }
        guard settings.showsIdleIsland(displayCount: displayCount) else { return nil }
        return CompactBarPresentation(frame: layout.collapsedFrame, isIdleNotch: true)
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
        let compactStatusIDs = Set(notices.filter(Self.isCompactNotice).map(\.id))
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
        let settings: FeatureSettings
        if let snapshot = snapshots.first(where: { $0.displayID == displayID }) {
            guard let resolved = settingsStore.settings.islandSettings(for: snapshot, displayCount: snapshots.count) else { return }
            settings = resolved
        } else {
            settings = settingsStore.settings
        }
        let displayState = panelsByDisplayID[displayID]?.displayState
        let noticesEnabled = resolvedDisplayIDs(from: Set(snapshots.map(\.displayID))).contains(displayID)
            || configuredDisplayIDs.isEmpty
        var notices = resultSweep.presentationNotices(from: queue.left + queue.right)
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
    ) {
        let displayState = panels.displayState
        let showsCompactBar = presentation != nil
        let badge = presentation?.aiAttentionBadge
        let badgeVisibilityChanged = (displayState.aiAttentionBadge != nil) != (badge != nil)
        displayState.update(\.aiAttentionBadge, to: badge)
        guard showsCompactBar || (panels.compactBar?.isVisible == true && !displayState.isIdleNotch) else {
            panels.hideCompactBar()
            return
        }
        let isIdleNotch = presentation?.isIdleNotch == true
        displayState.update(\.isIdleNotch, to: isIdleNotch)
        let visibilityChanged = panels.showsCompactBar != showsCompactBar
        panels.showsCompactBar = showsCompactBar
        let configuration = settings.islandScreenConfiguration
        let layout = ScreenLayoutEngine(configuration: configuration).layout(for: snapshot)
        let frame = presentation?.frame ?? layout.collapsedFrame
        let targetPanelFrame = frame.integral
        if layout.topology.hasPhysicalNotch {
            displayState.update(\.compactBarCenterInset, to: layout.topology.anchorFrame.width)
        }
        let panel = ensureCompactBarPanel(in: panels)
        if !panel.isVisible {
            let anchor = layout.collapsedFrame
            let canvas = reduceMotion() ? targetPanelFrame : anchor.union(frame).integral
            displayState.compactLayout = CompactStatusBarLayout(frame: anchor, panelFrame: canvas, animation: nil)
            panel.setFrame(canvas, display: true)
            panel.contentView?.layoutSubtreeIfNeeded()
            panels.compactConfiguration = configuration
            panels.compactScreenFrame = snapshot.frame
        }
        let information = FloatingIslandInformationLayout(
            notices: displayState.compactStatusHidden ? [] : notices, icons: displayState.statusIcons,
            settings: settings, item: media.snapshot, at: date
        )
        panel.ignoresMouseEvents = badge == nil && (isIdleNotch || Self.compactPanelIgnoresMouseEvents(
            statusIcons: displayState.statusIcons, information: information
        ))
        panel.level = isScreenshotActive ? IslandPanel.onBottomLevel : IslandPanel.onTopLevel
        if settings.islandLayoutStyle == .pill && !settings.islandCollapsedOnTop {
            panel.level = IslandPanel.onBottomLevel
        }
        if displayState.compactLayout?.frame != frame
            || panels.compactConfiguration != configuration || panels.compactScreenFrame != snapshot.frame
            || presentsNewCompactStatus || visibilityChanged {
            panels.compactResizeTask?.cancel()
            panels.compactResizeTask = nil
            let animated = !reduceMotion()
                && !badgeVisibilityChanged
                && panels.compactConfiguration == configuration
                && panels.compactScreenFrame == snapshot.frame
            if !showsCompactBar && !animated {
                panels.hideCompactBar()
                return
            }
            let panelFrame = animated ? panel.frame.union(frame).integral : targetPanelFrame
            let previous = displayState.compactLayout?.frame ?? panel.frame
            let isGrowing = displayState.islandEdge.isVertical
                ? frame.height > previous.height : frame.width > previous.width
            displayState.compactLayout = CompactStatusBarLayout(
                frame: frame, panelFrame: panelFrame,
                animation: animated ? (isGrowing ? ZislaMotion.islandReveal : ZislaMotion.islandRecycle) : nil
            )
            panels.compactConfiguration = configuration
            panels.compactScreenFrame = snapshot.frame
            if panel.frame != panelFrame { panel.setFrame(panelFrame, display: true) }
            if panelFrame != targetPanelFrame || !showsCompactBar {
                panels.compactResizeTask = Task { @MainActor [weak panels, weak panel, waitForCompactResize] in
                    try? await waitForCompactResize(ZislaMotion.islandRecycleSettleDelay)
                    guard !Task.isCancelled, let panels, let panel else { return }
                    guard showsCompactBar else {
                        panels.hideCompactBar()
                        return
                    }
                    panels.displayState.compactLayout = CompactStatusBarLayout(
                        frame: frame, panelFrame: targetPanelFrame, animation: nil
                    )
                    panel.setFrame(targetPanelFrame, display: true)
                    panels.compactResizeTask = nil
                }
            }
        }
        if Self.shouldOrderPanelFront(
            isVisible: panel.isVisible,
            rejoiningActiveSpace: rejoiningActiveSpace,
            presentsNewCompactStatus: presentsNewCompactStatus
        ) {
            panel.orderFrontRegardless()
        }
    }

    private func updatePanel(
        side: NoticeSide,
        notices: [IslandNotice],
        screen snapshot: ScreenSnapshot,
        panels: DisplayPanels,
        rejoiningActiveSpace: Bool,
        presentsNewCompactStatus: Bool,
        configuration: ScreenLayoutConfiguration
    ) {
        let displayState = panels.displayState
        let notices = displayState.hidesVoiceProcessingIndicator
            ? Self.noticesWithoutVoiceProcessing(notices)
            : notices
        guard !notices.isEmpty || displayState.reserveCompactWing else {
            panel(for: side, in: panels)?.orderOut(nil)
            return
        }
        let presentation = layoutEngine.presentation(
            for: notices,
            compactWingsEnabled: displayState.compactWingsEnabled,
            compactWingHeight: max(1, displayState.compactWingHeight),
            reserveCompactWing: displayState.reserveCompactWing
        )
        guard presentation.panelSize != .zero else {
            panel(for: side, in: panels)?.orderOut(nil)
            return
        }
        let panel = ensurePanel(for: side, in: panels)
        panel.level = isScreenshotActive ? IslandPanel.onBottomLevel : IslandPanel.onTopLevel
        let frame = layoutEngine.frame(
            side: side, presentation: presentation, screen: snapshot, configuration: configuration
        )
        if panel.frame != frame {
            panel.setFrame(frame, display: true)
        }
        if Self.shouldOrderPanelFront(
            isVisible: panel.isVisible,
            rejoiningActiveSpace: rejoiningActiveSpace,
            presentsNewCompactStatus: presentsNewCompactStatus
        ) {
            panel.orderFrontRegardless()
        }
    }

    private func ensurePanel(for side: NoticeSide, in panels: DisplayPanels) -> IslandPanel {
        if let panel = panel(for: side, in: panels) { return panel }
        let rootView = SideNoticeRootView(
            queue: queue,
            displayState: panels.displayState,
            side: side
        )
        let hostingView = NSHostingView(
            rootView: AppLanguageEnvironment(languageStore: languageStore, content: rootView)
        )
        hostingView.sizingOptions = []
        let panel = IslandPanel(
            contentView: hostingView,
            frame: CGRect(x: 0, y: 0, width: 40, height: 34)
        )
        if side == .left { panels.left = panel } else { panels.right = panel }
        return panel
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
            onOpenAIAttention: { [weak self, weak panels] in
                guard let panels, panels.compactBar?.isVisible == true,
                      let badge = panels.displayState.aiAttentionBadge,
                      let frame = panels.displayState.compactLayout?.frame else { return }
                let button = badge.divide(frame, flipped: false).badge
                self?.onOpenAIAttention?(CGPoint(x: button.midX, y: button.midY))
            }
        )
        let hostingView = NSHostingView(
            rootView: AppLanguageEnvironment(languageStore: languageStore, content: rootView)
        )
        hostingView.sizingOptions = []
        let panel = IslandPanel(
            contentView: hostingView,
            frame: CGRect(x: 0, y: 0, width: 240, height: 34)
        )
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
        } == true
        return !statusIcons.isEmpty && !showsControls && information?.countdowns.isEmpty != false
    }

    func hasVisibleAIAttention(on displayID: CGDirectDisplayID) -> Bool {
        guard let panels = panelsByDisplayID[displayID] else { return false }
        return panels.compactBar?.isVisible == true && panels.displayState.aiAttentionBadge != nil
    }

    func containsCompactAIAttentionControl(at point: CGPoint) -> Bool {
        panelsByDisplayID.values.contains { panels in
            guard panels.compactBar?.isVisible == true,
                  let badge = panels.displayState.aiAttentionBadge,
                  let frame = panels.displayState.compactLayout?.frame else { return false }
            return badge.divide(frame, flipped: false).badge.contains(point)
        }
    }

    func containsCompactPomodoroControl(at point: CGPoint) -> Bool {
        panelsByDisplayID.values.contains { panels in
            guard let panel = panels.compactBar, panel.isVisible, !panel.ignoresMouseEvents,
                  let content = panel.contentView else { return false }
            @MainActor func containsControl(in view: NSView) -> Bool {
                if let region = view as? CompactPomodoroControlRegionView {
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

    /// Keeps both quota forms on the compact panel path and shares transient classification with its sizing engine.
    static func isCompactNotice(_ notice: IslandNotice) -> Bool {
        notice.id.hasPrefix("ai-active-")
            || AIAccountBalanceNoticeController.isBalanceNotice(notice)
            || notice.id.hasPrefix("update-available-")
            || notice.id.hasPrefix("media-active-")
            || notice.id.hasPrefix("background-sound-")
            || notice.id.hasPrefix("focus-countdown-")
            || notice.id.hasPrefix(MeetingCountdown.noticePrefix)
            || notice.id.hasPrefix("focus-mode-")
            || notice.id.hasPrefix("mail-notification-")
            || SideNoticeLayoutEngine.isTransientCompactNotice(notice)
            || notice.id.hasPrefix("toolbox-reminder-")
            || notice.id.hasPrefix("browser-download-")
            || notice.id.hasPrefix("video-download-")
            || notice.id.hasPrefix("voice-processing-")
            || notice.id.hasPrefix("screen-recording-operation-")
    }

    private func panel(for side: NoticeSide, in panels: DisplayPanels) -> IslandPanel? {
        side == .left ? panels.left : panels.right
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
    var left: IslandPanel?
    var right: IslandPanel?
    var compactBar: IslandPanel?
    var compactConfiguration: ScreenLayoutConfiguration?
    var compactScreenFrame: CGRect?
    var showsCompactBar = false
    var compactResizeTask: Task<Void, Never>?

    func hideCompactBar() {
        compactResizeTask?.cancel()
        compactResizeTask = nil
        showsCompactBar = false
        compactBar?.orderOut(nil)
        displayState.compactLayout = nil
    }

    func orderOut() {
        left?.orderOut(nil)
        right?.orderOut(nil)
        hideCompactBar()
    }
}
