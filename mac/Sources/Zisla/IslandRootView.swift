import AppKit
import ZislaCore
import ZislaKit
import SwiftUI

struct IslandRootView: View {
    @ObservedObject var model: AppModel
    @ObservedObject var petController: IslandPetController
    @ObservedObject private var settingsStore: FeatureSettingsStore
    @ObservedObject private var voiceInput: VoiceInputController
    @ObservedObject private var backgroundSounds: SystemBackgroundSoundService
    @ObservedObject private var resultSweep: AIResultSweepController
    @ObservedObject private var systemAppearance = SystemAppearanceObserver.shared
    @ObservedObject private var glide: GlidePlugin
    @ObservedObject private var mirroredNotifications: MirroredNotificationInbox
    var onPointerEntered: () -> Void
    var onPointerExited: () -> Void
    var onPinChanged: (Bool) -> Void
    var onTransientInteractionChanged: (Bool) -> Void
    var onSettingsRequested: () -> Void
    var onSettingsSectionRequested: (SettingsSection) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.locale) private var locale
    @StateObject private var dropState = IslandDropState()
    @StateObject private var cleanupPanelPresentation = SystemCleanupPanelPresentationState()
    @State private var mailSelection = MailSelection()
    @State private var pageEntryOffset: CGFloat = 0
    @State private var wasExpanded = false
    @State private var wasCompactSurface = false
    @State private var lastCompactSurfaceSize: CGSize?
    @State private var recyclingCompactSurfaceSize: CGSize?
    @State private var compactRecycleTask: Task<Void, Never>?
    @State private var expandedPetRecycleTask: Task<Void, Never>?
    @State private var sceneryTransit: IslandSceneryTransitTransition?
    @State private var sceneryTransitSequence: Int = 0
    @State private var sceneryTransitTask: Task<Void, Never>?

    private var islandLayoutStyle: IslandLayoutStyle {
        model.islandScreenLayout?.style ?? settingsStore.settings.islandLayoutStyle
    }

    private var islandPlacementMode: IslandPlacementMode {
        model.islandScreenLayout?.placementMode ?? settingsStore.settings.islandPlacement.mode
    }

    init(
        model: AppModel,
        petController: IslandPetController,
        onPointerEntered: @escaping () -> Void,
        onPointerExited: @escaping () -> Void,
        onPinChanged: @escaping (Bool) -> Void,
        onTransientInteractionChanged: @escaping (Bool) -> Void,
        onSettingsRequested: @escaping () -> Void,
        onSettingsSectionRequested: @escaping (SettingsSection) -> Void
    ) {
        _model = ObservedObject(wrappedValue: model)
        _petController = ObservedObject(wrappedValue: petController)
        _settingsStore = ObservedObject(wrappedValue: model.settingsStore)
        _voiceInput = ObservedObject(wrappedValue: model.voiceInput)
        _backgroundSounds = ObservedObject(wrappedValue: model.backgroundSounds)
        _resultSweep = ObservedObject(wrappedValue: model.aiResultSweep)
        _glide = ObservedObject(wrappedValue: model.glide)
        _mirroredNotifications = ObservedObject(wrappedValue: model.mirroredNotificationInbox)
        self.onPointerEntered = onPointerEntered
        self.onPointerExited = onPointerExited
        self.onPinChanged = onPinChanged
        self.onTransientInteractionChanged = onTransientInteractionChanged
        self.onSettingsRequested = onSettingsRequested
        self.onSettingsSectionRequested = onSettingsSectionRequested
    }

    var body: some View {
        GeometryReader { proxy in
            let contentTopInset = Self.contentTopInset(
                layoutStyle: islandLayoutStyle,
                screenLayout: model.islandScreenLayout
            )
            let fittedSurfaceSize = IslandSurfaceTransform.fittingSize(
                contentSize: layout.panelSize,
                availableSize: proxy.size
            )
            let isRecyclingCompactSurface = isIslandCollapsed && !usesCompactSurface
                && !reduceMotion && (wasCompactSurface || recyclingCompactSurfaceSize != nil)
            let isCompactOrRecycling = usesCompactSurface || isRecyclingCompactSurface
            let reservesPetSlot = !isIslandToolPresented
                && model.settingsStore.settings.petEnabled
                && !isCompactOrRecycling
                && islandLayoutStyle == .notch
            let petSlotWidth = reservesPetSlot
                ? min(
                    ExpandedPetLayout.sideSlotWidth,
                    max(0, proxy.size.width - fittedSurfaceSize.width)
                )
                : 0
            let panelSize = CGSize(
                width: fittedSurfaceSize.width + petSlotWidth,
                height: fittedSurfaceSize.height
            )
            let petCenterOffsetX = petSlotWidth / 2
                * (settingsStore.settings.petSide == .right ? 1 : -1)
            let notchCenterOffsetX = islandLayoutStyle == .notch ? model.islandScreenLayout.map {
                $0.collapsedFrame.midX - $0.expandedFrame.midX
            } ?? -petCenterOffsetX : 0
            let surfaceSize = Self.notchSurfaceSize(
                fittedSurfaceSize, panelWidth: panelSize.width, petSlotWidth: petSlotWidth,
                petSide: settingsStore.settings.petSide, notchCenterOffsetX: notchCenterOffsetX
            )
            let expandedPetIsRecycling = Self.keepsExpandedPetDuringRecycle(
                wasCollapsed: !wasExpanded,
                isCollapsed: isIslandCollapsed,
                petEnabled: model.settingsStore.settings.petEnabled,
                reduceMotion: reduceMotion,
                isToolPresented: isIslandToolPresented
            )
            let expandedPetRecycleOffset = expandedPetIsRecycling
                ? Self.expandedPetRecycleOffset(
                    layout: model.islandScreenLayout,
                    panelSize: panelSize,
                    side: settingsStore.settings.petSide,
                    petAspectRatio: petController.sprite.map { $0.frameSize.width / $0.frameSize.height } ?? 1
                ) ?? .zero
                : .zero
            let voiceRecordingGeometry = VoiceRecordingIslandGeometry(
                collapsedSize: model.collapsedIslandSize,
                availableSize: surfaceSize,
                edge: model.islandEdge
            )
            let activeSurfaceAlignment = islandSurfaceAlignment(isCompactOrRecycling: isCompactOrRecycling)
            let activeContainerAlignment = Self.containerAlignment(
                layoutStyle: islandLayoutStyle,
                surfaceAlignment: activeSurfaceAlignment
            )
            let renderedSurfaceSize: CGSize = if usesCompactGlide {
                surfaceSize
            } else if usesCompactSurface {
                voiceRecordingGeometry.surfaceSize
            } else if isRecyclingCompactSurface {
                recyclingCompactSurfaceSize ?? lastCompactSurfaceSize ?? voiceRecordingGeometry.surfaceSize
            } else {
                surfaceSize
            }
            let surfacePlacementAnimation: Animation? = if !isIslandCollapsed {
                wasCompactSurface
                    ? ZislaMotion.islandReveal
                    : (wasExpanded ? ZislaMotion.surfaceResize : nil)
            } else if usesCompactSurface && wasExpanded {
                ZislaMotion.islandRecycle
            } else {
                nil
            }

            ZStack(alignment: .top) {
                if showsTransferHints {
                    transferLayout {
                        transferShoulder(
                            symbol: "square.and.arrow.up",
                            title: "共享",
                            detail: hintDetail,
                            color: .zislaInfo,
                            targeted: dropState.shareTargeted
                        ) {
                            shareDetectedLink()
                        }
                        .onDrop(
                            of: TransferDropDelegate.supportedTypes,
                            delegate: TransferDropDelegate(isTargeted: $dropState.shareTargeted) {
                                model.share($0)
                            }
                        )
                        .contextMenu {
                            Button(AppLocalization.text("粘贴并共享")) {
                                model.shareFromPasteboard()
                            }
                            .keyboardShortcut("v", modifiers: .command)
                        }
                        .onPasteCommand(of: TransferDropDelegate.supportedContentTypes) { _ in
                            model.shareFromPasteboard()
                        }

                        if !model.islandEdge.isVertical {
                            Spacer(minLength: max(0, surfaceSize.width - 216))
                        }

                        transferShoulder(
                            symbol: "tray.and.arrow.down.fill",
                            title: "中转",
                            detail: hintDetail,
                            color: .green,
                            targeted: dropState.shelfTargeted
                        ) {
                            model.prepareDetectedLink()
                        }
                        .shelfDropTarget(isTargeted: $dropState.shelfTargeted) {
                            model.receiveShelfDropItems($0)
                        }
                    }
                    .frame(width: surfaceSize.width)
                    .padding(model.islandEdge == .bottom ? .bottom : .top, model.islandEdge.isVertical ? 16 : 62)
                    .transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.92)))
                    .zIndex(0)
                }

                IslandSurface(
                    isCollapsed: isIslandCollapsed,
                    collapsedSize: model.collapsedIslandSize,
                    expandedSize: renderedSurfaceSize,
                    visualStyle: settingsStore.settings.islandVisualStyle,
                    notchBackground: model.islandScreenLayout?.notchBackground ?? settingsStore.settings.islandNotchBackground,
                    usesCompactGlassSurface: usesCompactSurface,
                    showsLiquidMetalRim: usesCompactGlide,
                    resultSweep: model.aiResultSweep,
                    layoutStyle: islandLayoutStyle,
                    collapsedFrame: pillCollapsedFrame(in: renderedSurfaceSize, panelSize: proxy.size, direction: .leftToRight),
                    edge: model.islandEdge,
                    contentTopInset: contentTopInset,
                    scenery: resolvedSceneryConfiguration
                ) {
                    IslandToolContentTransition(
                        isToolPresented: isIslandToolPresented,
                        toolContent: {
                            Group {
                                if model.isMirrorPresented {
                                    DeferredMount {
                                        CameraMirrorView(onClose: model.dismissMirror)
                                            .frame(width: surfaceSize.width, height: surfaceSize.height)
                                    }
                                } else if model.isTeleprompterPresented {
                                    DeferredMount {
                                        TeleprompterView(
                                            lipReading: model.lipReading,
                                            settingsStore: settingsStore,
                                            onClose: model.dismissTeleprompter
                                        )
                                        .frame(width: surfaceSize.width, height: surfaceSize.height)
                                    }
                                } else {
                                    DeferredMount {
                                        GlideIslandView(plugin: glide, session: glide.session, voice: glide.voice,
                                                        topBarHeight: model.collapsedIslandSize.height)
                                            .frame(width: surfaceSize.width, height: surfaceSize.height, alignment: .top)
                                    }
                                }
                            }
                        },
                        islandContent: {
                            ZStack(alignment: .top) {
                                VStack(spacing: 0) {
                                    if voiceInput.isCapturingInput {
                                        VoiceTranscriptionView(
                                            isRecording: voiceInput.isRecording,
                                            transcript: voiceInput.transcript,
                                            errorDescription: voiceInput.errorDescription,
                                            geometry: voiceRecordingGeometry,
                                            keepsIconsAdjacent: islandLayoutStyle == .pill
                                                && islandPlacementMode == .custom,
                                            isLipOnly: voiceInput.activeRecognitionMode == .lipOnly,
                                            audioLevel: CGFloat(voiceInput.audioLevel),
                                            translationTargetLanguage: voiceInput.translationTargetLanguage
                                        )
                                        .frame(height: layout.islandSize.height, alignment: .top)
                                    } else if showsCompactTransientNotice, let notice = model.transientMessage {
                                        if let presentation = customTransientPresentation {
                                            if let frame = pillCollapsedFrame(in: renderedSurfaceSize, panelSize: proxy.size, direction: layoutDirection) {
                                                CompactPillStatusContent(presentation: presentation, text: presentation.text,
                                                                         edge: model.islandEdge, visualizationStyle: settingsStore.settings.mediaVisualizationStyle,
                                                                         item: nil, date: .now)
                                                    .frame(width: frame.width, height: frame.height)
                                                    .position(x: frame.midX, y: frame.midY)
                                            }
                                        } else {
                                            TransientNoticeView(message: notice, geometry: voiceRecordingGeometry)
                                                .frame(height: layout.islandSize.height, alignment: .top)
                                        }
                                    } else if !isIslandCollapsed {
                                        // Keep the top shell fixed so module changes replace only the functional area below.
                                        NowPlayingHeader(model: model)
                                            .padding(.horizontal, 14)
                                            .padding(.top, contentTopInset)
                                            .padding(.bottom, 4)
                                            .environment(\.colorScheme, .dark)

                                        toolRail
                                            .transaction { transaction in
                                                transaction.animation = nil
                                            }
                                            .padding(.horizontal, 12)
                                            .padding(.bottom, 7)
                                            .environment(\.colorScheme, .dark)
                                            .background {
                                                IslandModuleNavigationShortcuts { direction in
                                                    model.selectAdjacentModule(in: direction, isRightToLeft: layoutDirection == .rightToLeft)
                                                }
                                            }

                                        ZStack {
                                            Group {
                                                if let activeModule {
                                                    DeferredMount(animation: ZislaMotion.moduleSwitch, entryOffset: pageEntryOffset) {
                                                        switch activeModule {
                                                        case .dashboard:
                                                            IslandDashboardView(model: model)
                                                        case .shelf:
                                                            ShelfModuleView(model: model)
                                                        case .clipboard:
                                                            ClipboardHistoryModuleView(model: model)
                                                        case .aiMonitor:
                                                            AIProgressModuleView(monitor: model.aiMonitor,
                                                                                 displayedBalanceProviders: model.settingsStore.settings.aiAccountBalanceDisplayedProviders,
                                                                                 monitoredBalanceProviders: model.settingsStore.settings.aiAccountBalanceMonitoredProviders,
                                                                                 monitoredAntigravityGroups: model.settingsStore.settings.aiAccountBalanceMonitoredAntigravityGroups,
                                                                                 displayedAntigravityGroups: model.settingsStore.settings.aiAccountBalanceDisplayedAntigravityGroups,
                                                                                 monitoredGeminiSources: model.settingsStore.settings.aiAccountBalanceMonitoredGeminiSources,
                                                                                 displayedGeminiSources: model.settingsStore.settings.aiAccountBalanceDisplayedGeminiSources,
                                                                                 inlineInteractionEnabled: model.settingsStore.settings.aiTaskInlineInteractionEnabled
                                                                                     || AITaskInlineApprovalDebug.isEnabled,
                                                                                 language: model.languageStore.language)
                                                        case .download:
                                                            DownloadModuleView(model: model)
                                                        case .agenda:
                                                            AgendaModuleView(model: model, calendar: model.calendar)
                                                        case .mail:
                                                            MailModuleView(
                                                                model: model,
                                                                selection: $mailSelection,
                                                                onTransientInteractionChanged: onTransientInteractionChanged
                                                            )
                                                        case .quickNotes:
                                                            QuickNoteModuleView(model: model)
                                                        case .agentChat:
                                                            AgentChatView(plugin: model.agentChat, model: model)
                                                        case .orbit:
                                                            AgentChatView(plugin: model.orbit, model: model)
                                                        case .devPorts:
                                                            DevPortsModuleView(plugin: model.devPorts)
                                                        case .shortcutsPanel:
                                                            ShortcutsPanelModuleView(
                                                                plugin: model.shortcutsPanel,
                                                                onOpenSettings: {
                                                                    onSettingsSectionRequested(.shortcutsPanel)
                                                                }
                                                            )
                                                        case .markdownVault:
                                                            MarkdownVaultModuleView(
                                                                plugin: model.markdownVault,
                                                                model: model,
                                                                onOpenSettings: { onSettingsSectionRequested(.markdownVault) },
                                                                onTransientInteractionChanged: onTransientInteractionChanged
                                                            )
                                                        case .volumeMixer:
                                                            ApplicationVolumeMixerModuleView(
                                                                service: model.applicationVolumes,
                                                                controls: model.systemAVControls,
                                                                settingsStore: model.settingsStore
                                                            )
                                                        case .toolbox:
                                                            ToolboxModuleView(model: model)
                                                        case .system, .battery:
                                                            SystemMonitorView(
                                                                service: model.systemMonitor,
                                                                batteryMonitor: model.battery,
                                                                networkMonitor: model.networkBattery,
                                                                bluetoothControls: model.bluetoothAudioControl,
                                                                showsSystemMonitor: settingsStore.settings.systemMonitorEnabled,
                                                                showsBatteryMonitor: settingsStore.settings.systemMonitorEnabled,
                                                                onCleanupRequested: cleanupPanelPresentation.present,
                                                                onTransientMessage: { model.transientMessage = $0 }
                                                            )
                                                        case .lockScreen:
                                                            LockScreenModuleView(model: model)
                                                        case .keyboardSound:
                                                            KeyboardSoundModuleView(model: model)
                                                        }
                                                    }
                                                } else {
                                                    ContentUnavailableView {
                                                        Label(AppLocalization.text("没有启用模块"), systemImage: "rectangle.slash")
                                                    }
                                                }
                                            }
                                            .padding(.horizontal, IslandSurfaceGeometry.moduleInset)
                                            .padding(.top, IslandSurfaceGeometry.moduleInset)
                                            .padding(.bottom, IslandSurfaceGeometry.moduleInset)
                                            .frame(
                                                maxWidth: .infinity,
                                                maxHeight: .infinity,
                                                alignment: .top
                                            )
                                            .clipShape(
                                                UnevenRoundedRectangle(
                                                    cornerRadii: .init(
                                                        topLeading: 0,
                                                        bottomLeading: IslandSurfaceGeometry.moduleOuterBottomCornerRadius,
                                                        bottomTrailing: IslandSurfaceGeometry.moduleOuterBottomCornerRadius,
                                                        topTrailing: 0
                                                    ),
                                                    style: .continuous
                                                )
                                            )
                                            .id(activeModule?.rawValue)
                                            .transition(
                                                reduceMotion
                                                    ? .identity
                                                    : .asymmetric(insertion: .identity, removal: .opacity)
                                            )
                                        }
                                        .animation(reduceMotion ? nil : ZislaMotion.moduleSwitch, value: activeModule)
                                        .onChange(of: activeModule, initial: true) { old, new in
                                            pageEntryOffset = Self.entryOffset(
                                                from: old, to: new, in: enabledModules,
                                                direction: layoutDirection, isExpanded: !isIslandCollapsed
                                            )
                                        }
                                        // Lower modules sit on dark frosted glass, so force dark mode for legible light text.
                                        .environment(\.colorScheme, .dark)
                                    }
                                }

                                if !isIslandCollapsed {
                                    uptimeIndicator
                                }
                            }
                            // Must be top-aligned: module pages carry incompressible minimum heights, so
                            // while the panel is still at the previous module's smaller size this stack is
                            // taller than `surfaceSize`. Default centering would push the whole chrome above
                            // the surface (-87pt for dashboard → mail) and slide it back down as the resize
                            // spring runs — read as the page dropping in from the top. Top alignment keeps
                            // the crown at y=0 and lets only the module region below overflow into the mask.
                            .frame(width: surfaceSize.width, height: surfaceSize.height, alignment: .top)
                            .overlay(alignment: .bottom) {
                                if showsTransientNotice, !isIslandCollapsed, let notice = model.transientMessage {
                                    transientNoticeBar(notice)
                                        .transition(
                                            reduceMotion
                                                ? .opacity
                                                : .move(edge: .bottom).combined(with: .opacity)
                                        )
                                }
                            }
                            .animation(
                                reduceMotion ? nil : .snappy(duration: 0.22),
                                value: model.transientMessage
                            )
                        }
                    )
                }
                .modifier(IslandSurfacePlacement(
                    surfaceSize: renderedSurfaceSize,
                    panelSize: panelSize,
                    alignment: activeContainerAlignment,
                    offsetX: notchCenterOffsetX,
                    animation: surfacePlacementAnimation
                ))
                .environment(\.colorScheme, .dark)
                .environment(\.islandVisualStyle, settingsStore.settings.islandVisualStyle)
                .environment(\.islandSurfaceTone, systemAppearance.surfaceTone(for: settingsStore.settings.appearanceMode))
                .environment(\.islandControlStyle, settingsStore.settings.islandControlStyle)
                .environment(\.mediaVisualizationStyle, settingsStore.settings.mediaVisualizationStyle)
                .contentShape(IslandSilhouette(
                    topCornerRadius: islandLayoutStyle == .pill
                        ? IslandSurfaceGeometry.expandedBottomCornerRadius : 0
                ))
                .onHover { hovering in
                    if hovering { onPointerEntered() } else { onPointerExited() }
                }
                .opacity(hidesIslandSurface ? 0 : 1)
                // Keep the dissolve on the surface so sibling overlays do not participate in the
                // recycle fade. The parent transaction below only suppresses structural layout motion.
                .animation(
                    reduceMotion || !hidesIslandSurface ? nil : ZislaMotion.islandRecycleFade,
                    value: hidesIslandSurface
                )
                .zIndex(1)

                if petSlotWidth == ExpandedPetLayout.sideSlotWidth, (!isIslandCollapsed || wasExpanded) {
                    expandedPetOverlay
                        .frame(
                            width: panelSize.width,
                            height: surfaceSize.height,
                            alignment: expandedPetAlignment
                        )
                        .offset(x: expandedPetRecycleOffset.width, y: expandedPetRecycleOffset.height)
                        .animation(reduceMotion ? nil : ZislaMotion.islandRecycle, value: expandedPetIsRecycling)
                        .environment(\.layoutDirection, .leftToRight)
                        .zIndex(2)
                }

            }
            // A collapse removes the expanded content in the same transaction that starts the
            // fold. Keep that structural change synchronous; otherwise SwiftUI also interpolates
            // the parent stack's layout and the whole island drifts while the mask folds.
            .transaction { transaction in
                if isIslandCollapsed {
                    transaction.animation = nil
                }
            }
            .frame(
                width: isRecyclingCompactSurface ? renderedSurfaceSize.width : panelSize.width,
                height: isRecyclingCompactSurface ? renderedSurfaceSize.height : surfaceSize.height,
                alignment: activeSurfaceAlignment
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: activeContainerAlignment)
            .onChange(of: usesCompactSurface) { oldCompact, newCompact in
                wasCompactSurface = newCompact
                compactRecycleTask?.cancel()
                compactRecycleTask = nil
                if newCompact {
                    lastCompactSurfaceSize = usesCompactGlide ? surfaceSize : voiceRecordingGeometry.surfaceSize
                    recyclingCompactSurfaceSize = nil
                } else if oldCompact, isIslandCollapsed, !reduceMotion {
                    recyclingCompactSurfaceSize = lastCompactSurfaceSize ?? voiceRecordingGeometry.surfaceSize
                    compactRecycleTask = Task { @MainActor in
                        try? await Task.sleep(for: ZislaMotion.islandRecycleSettleDelay)
                        guard !Task.isCancelled else { return }
                        recyclingCompactSurfaceSize = nil
                        compactRecycleTask = nil
                    }
                } else if !isIslandCollapsed {
                    recyclingCompactSurfaceSize = nil
                }
            }
            .onChange(of: voiceRecordingGeometry.surfaceSize) { _, newSize in
                if usesCompactSurface && !usesCompactGlide {
                    lastCompactSurfaceSize = newSize
                }
            }
            .onChange(of: surfaceSize) { _, newSize in
                if usesCompactGlide {
                    lastCompactSurfaceSize = newSize
                }
            }
            .onAppear {
                wasExpanded = !isIslandCollapsed
                wasCompactSurface = usesCompactSurface
                if usesCompactSurface {
                    lastCompactSurfaceSize = usesCompactGlide ? surfaceSize : voiceRecordingGeometry.surfaceSize
                }
            }
            .onDisappear {
                compactRecycleTask?.cancel()
                compactRecycleTask = nil
                expandedPetRecycleTask?.cancel()
                expandedPetRecycleTask = nil
                sceneryTransitTask?.cancel()
                sceneryTransitTask = nil
                sceneryTransit = nil
            }
        }
        .background {
            SystemCleanupPanelPresenter(
                presentationState: cleanupPanelPresentation,
                service: model.systemMonitor
            )
            if #available(macOS 15.0, *) {
                ClipboardSystemTranslationView(bridge: model.voiceSystemTranslation)
            }
        }
        .clipped()
        .ignoresSafeArea(edges: .top)
        .animation(reduceMotion ? nil : .snappy(duration: 0.2), value: showsTransferHints)
        .animation(reduceMotion || isIslandCollapsed ? nil : ZislaMotion.surfaceResize, value: glide.hasDetailRow)
        .animation(reduceMotion || isIslandCollapsed ? nil : ZislaMotion.surfaceResize, value: glide.presentationMode)
        .onChange(of: isIslandCollapsed) { wasCollapsed, collapsed in
            if collapsed { pageEntryOffset = 0 }
            expandedPetRecycleTask?.cancel()
            expandedPetRecycleTask = nil
            if !collapsed {
                wasExpanded = true
            } else if Self.keepsExpandedPetDuringRecycle(
                wasCollapsed: wasCollapsed,
                isCollapsed: collapsed,
                petEnabled: model.settingsStore.settings.petEnabled,
                reduceMotion: reduceMotion
            ) {
                expandedPetRecycleTask = Task { @MainActor in
                    try? await Task.sleep(for: ZislaMotion.islandRecycleSettleDelay)
                    guard !Task.isCancelled else { return }
                    withTransaction(Transaction(animation: nil)) {
                        wasExpanded = false
                    }
                    expandedPetRecycleTask = nil
                }
            } else {
                wasExpanded = false
            }
            if !collapsed {
                compactRecycleTask?.cancel()
                compactRecycleTask = nil
                recyclingCompactSurfaceSize = nil
            }
        }
        .onChange(of: activeSceneryRegion) { oldRegion, newRegion in
            if let oldRegion, let newRegion, oldRegion != newRegion {
                triggerIslandSceneryTransit(for: newRegion)
            } else if newRegion == nil {
                sceneryTransitTask?.cancel()
                sceneryTransitTask = nil
                sceneryTransit = nil
            }
        }
    }

    nonisolated static func keepsExpandedPetDuringRecycle(
        wasCollapsed: Bool, isCollapsed: Bool, petEnabled: Bool, reduceMotion: Bool,
        isToolPresented: Bool = false
    ) -> Bool {
        !wasCollapsed && isCollapsed && petEnabled && !reduceMotion && !isToolPresented
    }

    nonisolated static func expandedPetRecycleOffset(
        layout: ScreenOverlayLayout?, panelSize: CGSize, side: PetSide,
        petAspectRatio: CGFloat
    ) -> CGSize? {
        guard let layout, layout.style == .notch,
              let target = CollapsedPetLayout.petFrame(for: layout, petAspectRatio: petAspectRatio, side: side) else {
            return nil
        }
        let start = CGPoint(
            x: side == .right ? panelSize.width - ExpandedPetLayout.outerInset - ExpandedPetLayout.size / 2
                : ExpandedPetLayout.outerInset + ExpandedPetLayout.size / 2,
            y: ExpandedPetLayout.topInset + ExpandedPetLayout.size / 2
        )
        let destination = CGPoint(x: target.midX - layout.expandedFrame.minX,
                                  y: layout.expandedFrame.maxY - target.midY)
        return CGSize(width: destination.x - start.x, height: destination.y - start.y)
    }

    private var showsGlideInMainIsland: Bool {
        glide.isPresented && glide.islandPlacement == .inPlace
    }

    private var usesCompactGlide: Bool {
        showsGlideInMainIsland
            && !model.isMirrorPresented && !model.isTeleprompterPresented
    }

    private var usesCompactSurface: Bool {
        usesCompactGlide
            || voiceInput.isCapturingInput
            || (showsCompactTransientNotice && customTransientPresentation == nil)
    }

    private var isIslandToolPresented: Bool {
        model.isMirrorPresented || model.isTeleprompterPresented || showsGlideInMainIsland
    }

    nonisolated static func showsNavMonitorStrip(systemMonitorEnabled: Bool, activeModule: IslandModule?) -> Bool {
        systemMonitorEnabled && activeModule != .system && activeModule != .battery
    }

    nonisolated static func showsClearMirroredNotificationsButton(
        activeModule: IslandModule?,
        hasMirroredNotifications: Bool
    ) -> Bool {
        activeModule == .dashboard && hasMirroredNotifications
    }

    nonisolated static func shouldResolveScenery(
        sceneryEnabled: Bool,
        hasDebugOverride: Bool,
        isToolPresented: Bool,
        isCollapsed: Bool,
        usesCompactSurface: Bool
    ) -> Bool {
        (sceneryEnabled || hasDebugOverride)
            && !isToolPresented
            && !isCollapsed
            && !usesCompactSurface
    }

    private var isSceneryActive: Bool {
        Self.shouldResolveScenery(
            sceneryEnabled: settingsStore.settings.islandSceneryEnabled,
            hasDebugOverride: IslandSceneryDebug.activeOverride != nil,
            isToolPresented: isIslandToolPresented,
            isCollapsed: isIslandCollapsed,
            usesCompactSurface: usesCompactSurface
        )
    }

    private var activeSceneryRegion: AppLanguage? {
        guard isSceneryActive else { return nil }
        return model.languageStore.language
    }

    private var resolvedSceneryConfiguration: IslandSceneryConfiguration? {
        guard isSceneryActive else { return nil }
        let snapshot = IslandSceneryDebug.resolve(
            date: Date(),
            currentLanguage: model.languageStore.language,
            override: IslandSceneryDebug.activeOverride
        )
        let artwork = IslandSceneryAssetCatalog.resolveArtwork(for: snapshot)
        let liveWeather: SettingsWeatherEffectKind = IslandSceneryDebug.activeOverride != nil
            ? .none
            : SettingsWeatherEffectKind.resolveLiveWeather(
                from: model.weather,
                weatherEnabled: settingsStore.settings.weatherEnabled,
                sceneryEnabled: settingsStore.settings.islandSceneryEnabled,
                weatherDebugOverride: SettingsWeatherDebug.overrideEffect
            )
        return IslandSceneryConfiguration(
            snapshot: snapshot,
            artwork: artwork,
            transitTransition: sceneryTransit,
            liveWeather: liveWeather
        )
    }

    private func triggerIslandSceneryTransit(for language: AppLanguage) {
        sceneryTransitTask?.cancel()
        sceneryTransitSequence += 1
        guard let artwork = IslandSceneryAssetCatalog.resolveTransit(
            for: language,
            seed: "island|\(language.rawValue)|\(sceneryTransitSequence)"
        ) else {
            sceneryTransit = nil
            return
        }
        let duration: TimeInterval = reduceMotion ? 1.2 : 2.4
        let next = IslandSceneryTransitTransition(artwork: artwork, startedAt: Date(), duration: duration)
        sceneryTransit = next
        sceneryTransitTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(Int(duration * 1000)))
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.22)) {
                if sceneryTransit?.id == next.id {
                    sceneryTransit = nil
                }
            }
        }
    }

    private var toolRail: some View {
        HStack(spacing: 12) {
            ModuleSelector(
                modules: model.enabledIslandModules,
                selectedModule: model.selectedModule.navigationTarget,
                onSelect: { model.selectModule($0) }
            )
            .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 8) {
                if Self.showsClearMirroredNotificationsButton(
                    activeModule: activeModule,
                    hasMirroredNotifications: !mirroredNotifications.isEmpty
                ) {
                    IconButton(
                        symbol: "trash",
                        help: AppLocalization.text("清除全部通知")
                    ) {
                        model.clearMirroredSystemNotifications()
                    }
                    .accessibilityIdentifier("dashboard.notifications.clear-all")
                }
                if Self.showsNavMonitorStrip(systemMonitorEnabled: settingsStore.settings.systemMonitorEnabled, activeModule: activeModule) {
                    NavMonitorStrip(monitor: model.systemMonitor) {
                        model.selectModule(.system)
                    }
                }
                BackgroundSoundControl(
                    service: backgroundSounds,
                    selectedSound: settingsStore.settings.systemBackgroundSound,
                    onToggle: model.toggleBackgroundSound,
                    onSelect: model.selectBackgroundSound
                )
                IconButton(
                    symbol: model.isPinned ? "pin.fill" : "pin",
                    help: model.isPinned ? AppLocalization.text("取消固定") : AppLocalization.text("固定灵动岛"),
                    isActive: model.isPinned
                ) {
                    model.isPinned.toggle()
                    onPinChanged(model.isPinned)
                }
                IconButton(symbol: "gearshape.fill", help: AppLocalization.text("设置")) {
                    onSettingsRequested()
                }
            }
            .fixedSize(horizontal: true, vertical: false)
        }
        .frame(height: 30)
    }

    private var isIslandCollapsed: Bool {
        (!model.isIslandVisible && !isIslandToolPresented)
            || (voiceInput.isCapturingInput && !isIslandToolPresented)
    }

    private var hidesIslandSurface: Bool {
        Self.hidesIslandSurface(
            isOnboardingActive: model.isFirstLaunchOnboardingActive,
            isIslandVisible: model.isIslandVisible,
            isCapturingInput: voiceInput.isCapturingInput,
            showsTransientNotice: showsTransientNotice,
            isMirrorPresented: model.isMirrorPresented,
            isTeleprompterPresented: model.isTeleprompterPresented,
            isGlidePresented: showsGlideInMainIsland
        )
    }

    nonisolated static func hidesIslandSurface(
        isOnboardingActive: Bool,
        isIslandVisible: Bool,
        isCapturingInput: Bool,
        showsTransientNotice: Bool,
        isMirrorPresented: Bool,
        isTeleprompterPresented: Bool,
        isGlidePresented: Bool = false
    ) -> Bool {
        !isOnboardingActive && !isIslandVisible && !isCapturingInput
            && !showsTransientNotice && !isMirrorPresented && !isTeleprompterPresented && !isGlidePresented
    }

    private var showsTransientNotice: Bool {
        let message = model.isIslandVisible ? model.transientMessage
            : AIResultSweepController.presentationMessage(model.transientMessage, sweep: resultSweep.current)
        return message != nil
            && !voiceInput.isCapturingInput
            && !isIslandToolPresented
    }

    /// While the island is idle the notice borrows the voice-recording surface — pill plus one row.
    /// Expanded panels keep their own layout and take the notice as a bottom bar instead, so a result
    /// message never rips away the module the user is working in.
    private var showsCompactTransientNotice: Bool {
        showsTransientNotice && !model.isIslandVisible
    }

    private var customTransientPresentation: CompactPillStatusPresentation? {
        guard showsCompactTransientNotice,
              islandLayoutStyle == .pill,
              islandPlacementMode == .custom,
              let message = model.transientMessage else { return nil }
        return CompactPillStatusContent.transientPresentation(message: message)
    }

    nonisolated static func contentTopInset(
        layoutStyle: IslandLayoutStyle, screenLayout: ScreenOverlayLayout?
    ) -> CGFloat {
        guard layoutStyle == .pill,
              let screenLayout,
              screenLayout.centerOcclusionWidth > 0 else { return ExpandedPetLayout.contentTopInset }
        return screenLayout.collapsedFrame.height + 12
    }

    private func pillCollapsedFrame(in surface: CGSize, panelSize: CGSize, direction: LayoutDirection) -> CGRect? {
        guard islandLayoutStyle == .pill,
              let layout = model.islandScreenLayout else { return nil }
        return Self.pillCollapsedFrame(for: layout, in: surface, panelSize: panelSize, direction: direction)
    }

    nonisolated static func pillCollapsedFrame(
        for layout: ScreenOverlayLayout, in surface: CGSize, panelSize: CGSize, direction: LayoutDirection
    ) -> CGRect {
        let frame = layout.collapsedFrameInExpandedTopLeading
        let offset = CGPoint(
            x: layout.edge == .right ? panelSize.width - surface.width :
                layout.edge == .left ? 0 : (panelSize.width - surface.width) / 2,
            y: layout.edge == .bottom || (layout.edge.isVertical && layout.collapsedFrame.midY < layout.screenFrame.midY)
                ? panelSize.height - surface.height : 0
        )
        let local = frame.offsetBy(dx: -offset.x, dy: -offset.y)
        guard direction == .rightToLeft else { return local }
        return CGRect(x: surface.width - local.maxX, y: local.minY, width: local.width, height: local.height)
    }

    private var transferLayout: AnyLayout {
        model.islandEdge.isVertical
            ? AnyLayout(VStackLayout(spacing: 6))
            : AnyLayout(HStackLayout(spacing: 0))
    }

    @ViewBuilder
    private var expandedPetOverlay: some View {
        if model.settingsStore.settings.petEnabled,
           let sprite = petController.sprite {
            IslandPetView(
                sprite: sprite,
                behavior: petController.behavior,
                side: model.settingsStore.settings.petSide,
                size: CGSize(width: ExpandedPetLayout.size, height: ExpandedPetLayout.size)
            )
            .padding(.top, ExpandedPetLayout.topInset)
            .padding(
                model.settingsStore.settings.petSide == .right ? .trailing : .leading,
                ExpandedPetLayout.outerInset
            )
        }
    }

    private var uptimeIndicator: some View {
        TimelineView(.periodic(from: .now, by: 60)) { _ in
            Text(SystemUptime.displayText(for: ProcessInfo.processInfo.systemUptime))
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .foregroundStyle(.white.opacity(0.92))
                .monospacedDigit()
                .fixedSize()
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: uptimeAlignment)
                .padding(.top, 10)
                .padding(.trailing, 24)
        }
        .allowsHitTesting(false)
    }

    private var uptimeAlignment: Alignment {
        .topTrailing
    }

    private var expandedPetAlignment: Alignment {
        model.settingsStore.settings.petSide == .right ? .topTrailing : .topLeading
    }

    /// Matches `reservesPetSlot`: the surface keeps hugging the same panel edge while collapsed, so
    /// the recycle fold starts exactly where the expanded surface stood.
    private func islandSurfaceAlignment(isCompactOrRecycling: Bool) -> Alignment {
        if islandLayoutStyle == .pill {
            let sideAnchorsAtTop = model.islandScreenLayout.map {
                $0.collapsedFrame.midY >= $0.screenFrame.midY
            } ?? true
            return Self.pillAlignment(edge: model.islandEdge, direction: layoutDirection, sideAnchorsAtTop: sideAnchorsAtTop)
        }
        guard model.settingsStore.settings.petEnabled, !isIslandToolPresented else { return .top }
        return Self.notchAlignment(
            petSide: model.settingsStore.settings.petSide,
            usesCompactSurface: isCompactOrRecycling
        )
    }

    nonisolated static func notchSurfaceSize(
        _ size: CGSize, panelWidth: CGFloat, petSlotWidth: CGFloat,
        petSide: PetSide, notchCenterOffsetX: CGFloat
    ) -> CGSize {
        let occupiedSideOffset = petSide == .right ? notchCenterOffsetX : -notchCenterOffsetX
        let availableWidth = petSlotWidth > 0
            ? panelWidth - 2 * (petSlotWidth + occupiedSideOffset) : size.width
        return IslandSurfaceTransform.fittingSize(
            contentSize: size, availableSize: CGSize(width: availableWidth, height: size.height)
        )
    }

    nonisolated static func containerAlignment(
        layoutStyle: IslandLayoutStyle,
        surfaceAlignment: Alignment
    ) -> Alignment {
        layoutStyle == .pill ? surfaceAlignment : .top
    }

    nonisolated static func notchAlignment(petSide: PetSide, usesCompactSurface: Bool) -> Alignment {
        // Compact rows have no pet slot but can still occupy the previous module's wider panel.
        guard !usesCompactSurface else { return .top }
        return petSide == .right ? .topLeading : .topTrailing
    }

    nonisolated static func pillAlignment(
        edge: IslandEdge, direction: LayoutDirection, sideAnchorsAtTop: Bool
    ) -> Alignment {
        switch edge {
        case .top: .top
        case .bottom: .bottom
        case .left: sideAnchorsAtTop
            ? (direction == .leftToRight ? .topLeading : .topTrailing)
            : (direction == .leftToRight ? .bottomLeading : .bottomTrailing)
        case .right: sideAnchorsAtTop
            ? (direction == .leftToRight ? .topTrailing : .topLeading)
            : (direction == .leftToRight ? .bottomTrailing : .bottomLeading)
        }
    }

    private var showsTransferHints: Bool {
        !model.isIslandVisible && (model.isExternalDragging || model.detectedLink != nil)
    }

    private var hintDetail: String {
        model.detectedLink == nil ? "接收中" : "已识别链接"
    }

    private var enabledModules: [IslandModule] {
        model.enabledIslandModules
    }

    private var activeModule: IslandModule? {
        enabledModules.first(where: { $0 == model.selectedModule.navigationTarget }) ?? enabledModules.first
    }

    static func entryOffset(
        from source: IslandModule?, to destination: IslandModule?, in modules: [IslandModule],
        direction: LayoutDirection, isExpanded: Bool = true
    ) -> CGFloat {
        guard isExpanded, let source, let destination, source != destination,
              let from = modules.firstIndex(of: source), let to = modules.firstIndex(of: destination) else { return 0 }
        return (to > from) == (direction == .leftToRight) ? 7 : -7
    }

    private var layout: IslandModuleLayout {
        if model.isMirrorPresented {
            return .mirror
        }
        if model.isTeleprompterPresented {
            return .teleprompter
        }
        if showsGlideInMainIsland {
            return IslandModuleLayout.glide(
                collapsedSize: model.collapsedIslandSize,
                mode: glide.presentationMode,
                hasDetail: glide.hasDetailRow
            )
        }
        if voiceInput.isCapturingInput || (showsCompactTransientNotice && customTransientPresentation == nil) {
            return IslandModuleLayout.compactSurface(
                collapsedSize: model.collapsedIslandSize,
                overflowWidth: model.collapsedOverflowWidth,
                edge: model.islandEdge,
                locale: locale
            )
        }
        guard let activeModule else { return .standard }
        return IslandModuleLayout.resolved(
            for: activeModule,
            dashboardCardCount: model.dashboardCardCount,
            contentTopInset: Self.contentTopInset(
                layoutStyle: islandLayoutStyle,
                screenLayout: model.islandScreenLayout
            ),
            controlStyle: settingsStore.settings.islandControlStyle
        )
    }

    /// Expanded panels keep their module; the notice rides the surface's bottom edge for a few seconds.
    private func transientNoticeBar(_ message: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(Color.zislaError)
                .accessibilityHidden(true)

            // No `scrollProgress`: an external position would pin an overflowing notice at the end of
            // its travel, hiding the head. The automatic pass reads head to tail once instead, and the
            // dismissal timer is derived from the same metrics so it outlives the pass.
            MarqueeText(
                message,
                font: TransientNoticeMetrics.font,
                textColor: .white.opacity(0.9),
                fontWeight: TransientNoticeMetrics.fontWeight,
                pointsPerSecond: TransientNoticeMetrics.pointsPerSecond,
                repeats: false
            )
        }
        .padding(.horizontal, 10)
        .frame(height: VoiceRecordingIslandGeometry.transcriptRowHeight + 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            .black.opacity(0.62),
            in: RoundedRectangle(cornerRadius: 8, style: .continuous)
        )
        .padding(.horizontal, IslandSurfaceGeometry.moduleInset)
        .padding(.bottom, IslandSurfaceGeometry.moduleInset)
        .environment(\.colorScheme, .dark)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(message)
    }

    private func shareDetectedLink() {
        if let url = model.detectedLink {
            model.share([.link(url)])
        } else {
            model.shareFromPasteboard()
        }
    }

    private func transferShoulder(
        symbol: String,
        title: String,
        detail: String,
        color: Color,
        targeted: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: symbol)
                    .font(.system(size: 16, weight: .semibold))
                    .frame(width: 24, height: 24)

                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(.system(size: 11, weight: .bold))
                    Text(detail)
                        .font(.islandMicro())
                        .foregroundStyle(.secondary)
                        .fitsSingleLine()
                }
            }
            .foregroundStyle(targeted ? color : .primary)
            .frame(width: 108, height: 52)
            .background(shoulderBackground(targeted: targeted))
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(color.opacity(targeted ? 0.9 : 0.24), lineWidth: 1)
            }
            .overlay(alignment: .top) {
                Rectangle()
                    .fill(color.opacity(targeted ? 1 : 0.34))
                    .frame(height: 2)
            }
        }
        .buttonStyle(PressableStyle(hoverScale: 1.02, pressedScale: 0.97))
        .help("\(title)：\(detail)")
    }

    private func shoulderBackground(targeted: Bool) -> Color {
        Color.black.opacity(targeted ? 0.96 : 0.86)
    }
}

enum ExpandedPetLayout {
    static let size: CGFloat = 30
    static let topInset: CGFloat = 8
    static let contentTopInset = IslandDashboardLayout.contentTopInset
    static let outerInset: CGFloat = 6
    static let islandGap: CGFloat = 8
    static let sideSlotWidth = size + outerInset + islandGap

    static func panelSize(for surfaceSize: CGSize, includesPet: Bool) -> CGSize {
        guard includesPet else { return surfaceSize }
        return CGSize(width: surfaceSize.width + sideSlotWidth, height: surfaceSize.height)
    }
}

struct CollapsedPetView: View {
    @ObservedObject var model: AppModel
    @ObservedObject var petController: IslandPetController
    var isOnPhysicalNotch: Bool
    var screenLayout: ScreenOverlayLayout? = nil
    var compactBarFrame: CGRect? = nil
    var panelFrame: CGRect? = nil
    var frameAnimation: Animation? = nil
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { _ in
            if model.settingsStore.settings.petEnabled,
               let sprite = petController.sprite,
               let screenLayout {
                Self.petContent(
                    sprite: sprite,
                    behavior: petController.behavior,
                    layout: screenLayout,
                    compactBarFrame: compactBarFrame ?? screenLayout.collapsedFrame,
                    panelFrame: panelFrame,
                    side: model.settingsStore.settings.petSide,
                    frameAnimation: reduceMotion ? nil : frameAnimation
                )
            }
        }
    }

    @ViewBuilder
    static func petContent(
        sprite: PetSprite,
        behavior: PetBehaviorController,
        layout: ScreenOverlayLayout,
        compactBarFrame: CGRect?,
        panelFrame: CGRect? = nil,
        side: PetSide,
        frameAnimation: Animation? = nil
    ) -> some View {
        let targetBar = compactBarFrame ?? layout.collapsedFrame
        let aspectRatio = sprite.frameSize.width / sprite.frameSize.height
        let container = panelFrame ?? CollapsedPetLayout.frame(
            for: layout,
            compactBarFrame: targetBar,
            petAspectRatio: aspectRatio
        )
        if let frame = CollapsedPetLayout.petFrame(
            for: layout,
            compactBarFrame: targetBar,
            petAspectRatio: aspectRatio,
            side: side
        ) {
            CompactStatusBarSurface(frame: frame, panelFrame: container) { size in
                IslandPetView(sprite: sprite, behavior: behavior, side: side, size: size)
            }
            .animation(frameAnimation, value: targetBar)
            .environment(\.layoutDirection, .leftToRight)
        }
    }

    @ViewBuilder
    static func pillPet(sprite: PetSprite, behavior: PetBehaviorController, layout: ScreenOverlayLayout,
                        compactBarFrame: CGRect?, side: PetSide) -> some View {
        petContent(sprite: sprite, behavior: behavior, layout: layout, compactBarFrame: compactBarFrame, side: side)
    }
}

struct VoiceTranscriptionView: View {
    let isRecording: Bool
    let transcript: String
    let errorDescription: String?
    let geometry: VoiceRecordingIslandGeometry
    let keepsIconsAdjacent: Bool
    var isLipOnly: Bool = false
    var audioLevel: CGFloat = 0
    var translationTargetLanguage: VoiceTranslationTargetLanguage? = nil
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.locale) private var locale

    var body: some View {
        let iconLayout = geometry.edge.isVertical
            ? AnyLayout(VStackLayout(spacing: 8))
            : AnyLayout(HStackLayout(spacing: keepsIconsAdjacent ? 8 : 0))
        ZStack {
            VoiceGlowOverlay(
                level: audioLevel,
                isRecording: isRecording,
                edge: geometry.edge
            )

            iconLayout {
                if let translationTargetLanguage {
                    HStack(spacing: 3) {
                        Image(systemName: "globe")
                            .font(.system(size: 11, weight: .semibold))
                        Text(translationTargetLanguage.shortCode)
                            .font(.system(size: 9, weight: .bold, design: .rounded))
                            .lineLimit(1)
                    }
                    .foregroundStyle(isRecording ? Color.zislaInfo : .white.opacity(0.55))
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(
                        isRecording
                            ? AppLocalization.format("正在录音并直译为 %@", locale: locale, [translationTargetLanguage.nativeDisplayName])
                            : AppLocalization.format("正在准备直译为 %@", locale: locale, [translationTargetLanguage.nativeDisplayName])
                    )
                } else {
                    Image(systemName: isLipOnly ? "mouth.fill" : "mic.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(isRecording ? Color.zislaError : .white.opacity(0.45))
                        .accessibilityLabel(
                            isLipOnly
                                ? (isRecording ? AppLocalization.text("正在唇读识别") : AppLocalization.text("正在准备唇读识别"))
                                : (isRecording ? AppLocalization.text("正在录音") : AppLocalization.text("正在准备录音"))
                        )
                }

                if !keepsIconsAdjacent { Spacer(minLength: 12) }

                Image(systemName: "waveform")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.9))
                    .symbolEffect(
                        .variableColor.iterative,
                        options: .repeating,
                        isActive: !reduceMotion
                    )
                    .accessibilityHidden(true)
            }
            .padding(geometry.edge.isVertical ? .vertical : .horizontal, 12)
            .frame(
                width: geometry.topRowFrame.width,
                height: geometry.topRowFrame.height
            )
            .position(x: geometry.topRowFrame.midX, y: geometry.topRowFrame.midY)

            MarqueeText(
                transcriptOrPlaceholder,
                font: .system(size: 10.5),
                textColor: .white.opacity(0.72),
                fontWeight: .medium,
                scrollDirection: layoutDirection == .rightToLeft ? .right : .left,
                repeats: false,
                scrollProgress: followsTranscript ? 1 : nil,
                clipsOverflowWhenStatic: followsTranscript,
                viewportHeight: geometry.transcriptRowFrame.height
            )
            .environment(\.layoutDirection, layoutDirection)
            .padding(.horizontal, TransientNoticeMetrics.rowHorizontalPadding)
            .frame(
                width: geometry.transcriptRowFrame.width,
                height: geometry.transcriptRowFrame.height,
                alignment: .leading
            )
            .position(x: geometry.transcriptRowFrame.midX, y: geometry.transcriptRowFrame.midY)
        }
        .frame(width: geometry.surfaceSize.width, height: geometry.surfaceSize.height)
        // Row frames use screen coordinates while each label retains its reading direction.
        .environment(\.layoutDirection, .leftToRight)
    }

    private var followsTranscript: Bool {
        errorDescription == nil && isRecording
            && !transcript.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var transcriptOrPlaceholder: String {
        if let errorDescription { return errorDescription }
        // Only a live take may put text here. The surface opens on the keypress, so while the engine
        // spins up the row stays a bare ellipsis rather than claiming to listen.
        guard isRecording else { return "…" }
        let text = transcript.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty {
            if let translationTargetLanguage {
                return AppLocalization.format("正在直译为 %@…", locale: locale, [translationTargetLanguage.nativeDisplayName])
            }
            return AppLocalization.string(isLipOnly ? "正在唇读识别…" : "正在聆听…", locale: locale)
        }
        return text
    }
}

/// Mirrors `VoiceTranscriptionView`: the collapsed pill keeps a warning glyph while the message
/// scrolls in the row protruding underneath it.
struct TransientNoticeView: View {
    let message: String
    let geometry: VoiceRecordingIslandGeometry
    @Environment(\.layoutDirection) private var layoutDirection

    var body: some View {
        ZStack {
            HStack {
                if geometry.edge.isVertical { Spacer(minLength: 0) }
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Color.zislaError)
                    .accessibilityHidden(true)
                Spacer(minLength: geometry.edge.isVertical ? 0 : 12)
            }
            .padding(.horizontal, geometry.edge.isVertical ? 0 : 12)
            .frame(width: geometry.topRowFrame.width, height: geometry.topRowFrame.height)
            .position(x: geometry.topRowFrame.midX, y: geometry.topRowFrame.midY)

            // See `transientNoticeBar`: the notice scrolls itself once, so it must not take an external
            // `scrollProgress`, which would show only the tail of a long error.
            MarqueeText(
                message,
                font: TransientNoticeMetrics.font,
                textColor: .white.opacity(0.82),
                fontWeight: TransientNoticeMetrics.fontWeight,
                pointsPerSecond: TransientNoticeMetrics.pointsPerSecond,
                scrollDirection: layoutDirection == .rightToLeft ? .right : .left,
                repeats: false,
                viewportHeight: geometry.transcriptRowFrame.height
            )
            .environment(\.layoutDirection, layoutDirection)
            .padding(.horizontal, TransientNoticeMetrics.rowHorizontalPadding)
            .frame(
                width: geometry.transcriptRowFrame.width,
                height: geometry.transcriptRowFrame.height,
                alignment: .leading
            )
            .position(x: geometry.transcriptRowFrame.midX, y: geometry.transcriptRowFrame.midY)
        }
        .frame(width: geometry.surfaceSize.width, height: geometry.surfaceSize.height)
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(message)
    }
}

@MainActor
private final class IslandDropState: ObservableObject {
    @Published var shareTargeted = false
    @Published var shelfTargeted = false
}

private struct BackgroundSoundControl: View {
    @ObservedObject var service: SystemBackgroundSoundService
    let selectedSound: SystemBackgroundSound
    let onToggle: () -> Void
    let onSelect: (SystemBackgroundSound) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.islandControlStyle) private var controlStyle
    @State private var isHovered = false

    var body: some View {
        HStack(spacing: 0) {
            Button(action: onToggle) {
                HStack(spacing: 0) {
                    if controlStyle == .skeuomorphic && !service.isDownloading(selectedSound) {
                        MechanicalSoundWaveIcon(
                            isPlaying: service.isPlaying,
                            isHovered: isHovered
                        )
                    } else {
                        IconButtonLabel(
                            symbol: service.isDownloading(selectedSound)
                                ? "arrow.down.circle"
                                : (service.isPlaying ? "waveform" : "waveform.slash"),
                            isActive: service.isPlaying,
                            size: .compact,
                            // The shared capsule below provides the control surface.
                            showsActiveBackground: false,
                            showsInactiveBackground: false
                        )
                    }

                    Text(controlTitle)
                        .font(.islandMicro(weight: .semibold))
                        .foregroundStyle(.primary)
                        .fitsSingleLine(0.7)
                        .padding(.leading, 2)
                        .padding(.trailing, 4)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(PressableStyle())
            .help(toggleHelp)
            .accessibilityLabel(toggleHelp)

            Menu {
                ForEach(service.availableSounds, id: \.self) { sound in
                    if service.downloadState(for: sound) == .queued {
                        Button {} label: {
                            Label(AppLocalization.text("等待下载 %@…", AppLocalization.text(sound.title)), systemImage: "clock")
                        }
                        .disabled(true)
                    } else if service.isDownloading(sound) {
                        Button {} label: {
                            Label(AppLocalization.text("正在下载 %@…", AppLocalization.text(sound.title)), systemImage: "arrow.down.circle")
                        }
                        .disabled(true)
                    } else if service.isInstalled(sound) {
                        Button {
                            onSelect(sound)
                        } label: {
                            Label(
                                AppLocalization.text(sound.title),
                                systemImage: sound == selectedSound ? "checkmark" : "waveform"
                            )
                        }
                    } else {
                        Button {
                            onSelect(sound)
                        } label: {
                            let title = service.downloadState(for: sound) == nil
                                ? AppLocalization.text("%@（下载）", AppLocalization.text(sound.title))
                                : AppLocalization.text("%@（重试下载）", AppLocalization.text(sound.title))
                            Label(title, systemImage: "arrow.down.circle")
                        }
                    }
                }
            } label: {
                Image(systemName: "chevron.down.circle")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.92))
                    .frame(width: 19, height: 24)
                    .contentShape(Rectangle())
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .help(AppLocalization.text("选择背景音：%@", AppLocalization.text(selectedSound.title)))
            .accessibilityLabel(AppLocalization.text("选择背景音：%@", AppLocalization.text(selectedSound.title)))
            .onHover { hovering in
                if hovering { service.refresh() }
            }
        }
        .padding(.leading, 2)
        .padding(.trailing, 6)
        .frame(height: 28)
        .background { ControlGlassBackground(isCapsule: true, selected: service.isPlaying) }
        .onHover { hovering in
            isHovered = hovering
        }
        .animation(reduceMotion ? nil : ZislaMotion.selection, value: service.isPlaying)
    }

    private var controlTitle: String {
        guard service.isPlaying, let playing = service.playingSound else {
            return AppLocalization.text("背景音")
        }
        return AppLocalization.text(playing.title)
    }

    private var isSelectedSoundQueued: Bool {
        service.downloadState(for: selectedSound) == .queued
    }

    private var toggleHelp: String {
        if isSelectedSoundQueued { return AppLocalization.text("背景音等待下载，点击取消") }
        if service.isDownloading(selectedSound) { return AppLocalization.text("正在下载背景音，点击取消") }
        return service.isPlaying ? AppLocalization.text("关闭背景音") : AppLocalization.text("开启背景音")
    }
}

/// Compact navigation-bar monitor showing percentages above CPU, GPU, RAM, and disk labels.
/// It appears only when system monitoring is enabled, opens that module when tapped, and changes percentages
/// to orange or red when they exceed thresholds.
private struct NavMonitorStrip: View {
    @ObservedObject var monitor: SystemMonitorService
    var onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 4) {
                metricCell(label: "CPU", ratio: cpuRatio)
                metricCell(label: "GPU", ratio: gpuRatio)
                metricCell(label: "RAM", ratio: memRatio)
                metricCell(label: "Disk", ratio: diskRatio)
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 4)
            .background { ControlGlassBackground(isCapsule: true) }
            .clipShape(Capsule())
        }
        .buttonStyle(PressableStyle(hoverScale: 1.025, pressedScale: 0.97))
        .help(AppLocalization.text("系统监控实时读数 — 点按查看详情"))
    }

    private func metricCell(label: String, ratio: Double?) -> some View {
        VStack(spacing: 0) {
            Text(percent(ratio))
                .font(.system(size: 9, weight: .semibold, design: .rounded))
                .foregroundStyle(tint(ratio))
                .monospacedDigit()
                .modifier(IslandReadingMotion(value: ratio))
                .lineLimit(1)
                .fixedSize()
            Text(label)
                .font(.islandMicro())
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .fixedSize()
        }
    }

    // MARK: - Ratios

    private var cpuRatio: Double? {
        monitor.snapshot?.cpu.usage
    }

    private var gpuRatio: Double? {
        if case let .available(metrics) = monitor.snapshot?.gpu {
            return metrics.usage
        }
        return nil
    }

    private var memRatio: Double? {
        guard let mem = monitor.snapshot?.memory, mem.totalBytes > 0 else { return nil }
        return Double(mem.usedBytes) / Double(mem.totalBytes)
    }

    private var diskRatio: Double? {
        guard let disk = monitor.snapshot?.disk, disk.totalBytes > 0 else { return nil }
        return Double(disk.usedBytes) / Double(disk.totalBytes)
    }

    // MARK: - Formatters

    private func percent(_ value: Double?) -> String {
        guard let value else { return "--" }
        return "\(Int((value * 100).rounded()))%"
    }

    private func tint(_ ratio: Double?) -> Color {
        guard let ratio else { return .secondary }
        if ratio > 0.9 { return .zislaError }
        if ratio > 0.75 { return .zislaWarning }
        return .primary
    }
}

struct ModuleSelector: View {
    let modules: [IslandModule]
    let selectedModule: IslandModule
    let onSelect: (IslandModule) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var selectionNamespace

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 2) {
                    ForEach(modules) { module in
                        let isSelected = selectedModule == module
                        Button {
                            onSelect(module)
                        } label: {
                            IconButtonLabel(
                                symbol: module.symbol,
                                isActive: isSelected,
                                activeColor: .primary,
                                size: .compact,
                                dimmedWhenInactive: true,
                                // The moving focus lens below provides the active surface.
                                showsActiveBackground: false,
                                showsInactiveBackground: false
                            )
                        }
                        .frame(width: 28, height: 30)
                        .buttonStyle(PressableStyle(hoverScale: 1.08))
                        .background {
                            if isSelected {
                                MotionFocusLens(cornerRadius: 8)
                                    .matchedGeometryEffect(id: "module-selection", in: selectionNamespace)
                            }
                        }
                        .help(AppLocalization.text(module.title))
                        .id(module)
                    }
                }
                .animation(reduceMotion ? nil : ZislaMotion.selection, value: selectedModule)
            }
            .frame(height: 30)
            .clipped()
            .onAppear {
                proxy.scrollTo(selectedModule, anchor: .center)
            }
            .onChange(of: selectedModule) { _, next in
                if reduceMotion {
                    proxy.scrollTo(next, anchor: .center)
                } else {
                    withAnimation(ZislaMotion.selection) {
                        proxy.scrollTo(next, anchor: .center)
                    }
                }
            }
        }
    }
}
