import AppKit
import AVFoundation
import ZislaCore
import ZislaKit
import ZislaLipReading
import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    let model: AppModel
    private let petController: IslandPetController
    @ObservedObject private var settingsStore: FeatureSettingsStore
    @ObservedObject private var languageStore: AppLanguageStore
    @ObservedObject private var agentChat: AgentChatPlugin
    @ObservedObject private var orbit: AgentChatPlugin
    @ObservedObject private var glide: GlidePlugin
    @ObservedObject private var lipReading: LipReadingPlugin
    @ObservedObject private var devPorts: DevPortsPlugin
    @ObservedObject private var shortcutsPanel: ShortcutsPanelPlugin
    @ObservedObject private var scrollReverser: ScrollReverserPlugin
    @ObservedObject private var markdownVault: MarkdownVaultPlugin
    private let aiMonitor: AIStateMonitor
    private let clipboardAssistant: ClipboardAssistantController
    private let immediateCleanup: ImmediateCleanupController
    @StateObject private var input: SettingsInput
    @StateObject private var launchAtLogin = LaunchAtLoginController()
    @StateObject private var networkProxyMonitor = NetworkProxyAvailabilityMonitor()
    @StateObject private var historyPanelPresentation = SystemMetricsHistoryPanelPresentationState()
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.locale) private var locale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var searchFieldFocused: Bool
    @FocusState private var settingsSearchFieldFocused: Bool
    @State private var draggedWeatherLocationID: String?
    @State private var draggedModuleOrder: IslandModuleOrder?
    @State private var draggedCompactStatusPriority: CompactStatusPriority?
    @State private var activityNoticeScreens = NSScreen.screens
    @State private var sectionSwitchDirection: CGFloat = 1
    @State private var pendingRecommendedToolAction: RecommendedToolAction?
    @StateObject private var pluginLibrary = PluginLibrary()
    @State private var pluginFilter = PluginDirectoryFilter.all
    @State private var pluginQuery = ""
    @State private var isVoiceHistoryClearConfirmationPresented = false
    @State private var isVoiceHistoryBatchDeleteConfirmationPresented = false
    @State private var voiceHistorySelectionMode = false
    @State private var selectedVoiceHistoryIDs: Set<UUID> = []
    @State private var customVoiceHotword = ""
    @State private var localVoiceHardware: LocalVoiceHardware?
    @State private var screenshotHotkeyValidationMessage: String?
    @State private var recordingHotkeyValidationMessage: String?
    @State private var voiceHotkeyValidationMessage: String?
    @State private var commandPaletteHotkeyValidationMessage: String?
    @State private var assistantHotkeyValidationMessage: String?
    @State private var expandedClipboardAssistantKind: ClipboardAssistantKind?
    @State private var petEntries: [PetLibrary.Entry] = []
    @State private var currentPetID: String?
    @State private var petImportSource: PetImportSource?
    @State private var petPendingRemoval: PetLibrary.Entry?
    @State private var petRemovalError: String?
    @State private var languageSwitchPresentation: LanguageSwitchPresentation?
    @State private var languageLandmarkRotation = LanguageSwitchLandmarkRotation()
    @State private var languageHeadingMorphIntensity: CGFloat = 0
    @State private var languageMorphIntensity: CGFloat = 0
    @State private var settingsWeatherEffect: SettingsWeatherEffectKind = .none
    @State private var settingsInputDecoration: SettingsWeatherEffectKind = .none
    @State private var languageSwitchTask: Task<Void, Never>?
    @State private var languageTransitSequence: Int = 0
    @State private var sceneryRegionTransit: IslandSceneryTransitTransition?
    @State private var sceneryRegionTransitTask: Task<Void, Never>?
    @StateObject private var aiUsageHistoryBox: SettingsAIUsageHistoryBox
    @StateObject private var aiUsageHistoryPresentation = SystemMetricsHistoryPanelPresentationState()
    @StateObject private var localModelServerActions = LocalModelServerActionsState()

    private var aiUsageHistory: AIUsageHistoryController {
        aiUsageHistoryBox.controller
    }

    init(model: AppModel, petController: IslandPetController, input: SettingsInput = SettingsInput()) {
        self.model = model
        self.petController = petController
        _input = StateObject(wrappedValue: input)
        _settingsStore = ObservedObject(wrappedValue: model.settingsStore)
        _languageStore = ObservedObject(wrappedValue: model.languageStore)
        _agentChat = ObservedObject(wrappedValue: model.agentChat)
        _orbit = ObservedObject(wrappedValue: model.orbit)
        _glide = ObservedObject(wrappedValue: model.glide)
        _lipReading = ObservedObject(wrappedValue: model.lipReading)
        _devPorts = ObservedObject(wrappedValue: model.devPorts)
        _shortcutsPanel = ObservedObject(wrappedValue: model.shortcutsPanel)
        _scrollReverser = ObservedObject(wrappedValue: model.scrollReverser)
        _markdownVault = ObservedObject(wrappedValue: model.markdownVault)
        aiMonitor = model.aiMonitor
        clipboardAssistant = model.clipboardAssistant
        immediateCleanup = model.immediateCleanup
        let initialScenery = IslandSceneryDebug.resolve(
            date: Date(),
            currentLanguage: model.languageStore.language,
            override: IslandSceneryDebug.activeOverride
        )
        _settingsWeatherEffect = State(initialValue: SettingsWeatherEffectKind.resolveLiveWeather(
            from: model.weather,
            weatherEnabled: model.settingsStore.settings.weatherEnabled,
            sceneryEnabled: model.settingsStore.settings.islandSceneryEnabled,
            weatherDebugOverride: SettingsWeatherDebug.overrideEffect
        ))
        _settingsInputDecoration = State(initialValue: SettingsWeatherEffectKind.resolveInputDecoration(
            from: model.weather,
            weatherEnabled: model.settingsStore.settings.weatherEnabled,
            scenerySeason: initialScenery.season,
            sceneryFestival: initialScenery.festival,
            sceneryEnabled: model.settingsStore.settings.islandSceneryEnabled,
            sceneryDebugOverride: IslandSceneryDebug.activeOverride,
            weatherDebugOverride: SettingsWeatherDebug.overrideEffect
        ))
        _aiUsageHistoryBox = StateObject(wrappedValue: SettingsAIUsageHistoryBox(monitor: model.aiMonitor))
    }

    private var enabledPluginSections: Set<SettingsSection> {
        model.enabledPluginSections
    }

    var body: some View {
        SettingsSplitView(
            input: input,
            settings: settingsStore.settings,
            enabledPluginSections: enabledPluginSections,
            onNavigate: navigateSettingsHistory
        ) {
            SettingsSidebar(
                input: input, settings: settingsStore.settings,
                enabledPluginSections: enabledPluginSections,
                appVersion: appVersion,
                settingsSearchFieldFocused: $settingsSearchFieldFocused,
                onSelect: { selectSettingsSection($0) },
                onSubmitSearch: {
                    if let result = settingsSearchResults.first {
                        openSettingsSearchResult(result)
                    }
                }
            )
        } detail: {
            detail
        }
        .environment(\.islandControlStyle, settingsStore.settings.islandControlStyle)
        .environment(\.islandVisualStyle, settingsStore.settings.islandVisualStyle)
        .environment(\.settingsWeatherEffect, settingsWeatherEffect)
        .environment(\.settingsInputDecoration, settingsInputDecoration)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(nsColor: .windowBackgroundColor))
        .background(AIUsageHistoryPanelPresenter(presentationState: aiUsageHistoryPresentation,
                                                 controller: aiUsageHistory, languageStore: model.languageStore))
        .background(
            SystemMetricsHistoryPanelPresenter(
                presentationState: historyPanelPresentation,
                service: model.systemMonitor
            )
        )
        .onAppear {
            launchAtLogin.refresh()
            model.refreshVoiceInputInputMonitoringAccess()
            model.refreshAssistantAccessibility()
            model.aiMonitor.refreshAvailableProviders()
            refreshSettingsWeatherEffect()
            ensureSelectionIsVisible()
            applyPluginSearchTarget(input.searchTarget)
        }
        .onReceive(model.$weatherSnapshotsByLocationID) { snapshots in
            refreshSettingsWeatherEffect(snapshots: snapshots)
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            launchAtLogin.refresh()
            model.refreshVoiceInputInputMonitoringAccess()
            model.refreshAssistantAccessibility()
            model.backgroundSounds.refresh()
            refreshSettingsWeatherEffect()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)) { _ in
            activityNoticeScreens = NSScreen.screens
        }
        .onChange(of: settingsStore.settings) { _, newSettings in
            refreshSettingsWeatherEffect(settings: newSettings)
            ensureSelectionIsVisible()
            applyPluginSearchTarget(input.searchTarget)
        }
        .onChange(of: languageStore.language) { _, newLanguage in
            refreshSettingsWeatherEffect(language: newLanguage)
            handleLanguageChange(to: newLanguage)
        }
        .onChange(of: enabledPluginSections) { _, _ in
            ensureSelectionIsVisible()
            applyPluginSearchTarget(input.searchTarget)
        }
        .onChange(of: input.searchTarget) { _, target in
            applyPluginSearchTarget(target)
        }
        .onChange(of: input.selection) { _, _ in
            applyPluginSearchTarget(input.searchTarget)
        }
        .onDisappear {
            languageSwitchTask?.cancel()
            languageSwitchTask = nil
            sceneryRegionTransitTask?.cancel()
            sceneryRegionTransitTask = nil
            sceneryRegionTransit = nil
            languageHeadingMorphIntensity = 0
            languageMorphIntensity = 0
        }
        .sheet(item: $petImportSource) { source in
            PetImportView(sourceURL: source.url) { entry in
                if settingsStore.settings.petSelectionMode == .fixed {
                    settingsStore.settings.petID = entry.id
                }
                NotificationCenter.default.post(name: .petLibraryDidChange, object: nil)
            }
        }
        .alert(
            pendingRecommendedToolAction?.title ?? "",
            isPresented: Binding(
                get: { pendingRecommendedToolAction != nil },
                set: { if !$0 { pendingRecommendedToolAction = nil } }
            )
        ) {
            Button(AppLocalization.text("取消"), role: .cancel) {
                pendingRecommendedToolAction = nil
            }
            Button(AppLocalization.text("继续")) {
                guard let action = pendingRecommendedToolAction else { return }
                pendingRecommendedToolAction = nil
                Task { await performRecommendedToolAction(action) }
            }
        } message: {
            Text(recommendedToolActionMessage)
        }
        .alert(AppLocalization.text("清空所有语音记录？"), isPresented: $isVoiceHistoryClearConfirmationPresented) {
            Button(AppLocalization.text("取消"), role: .cancel) {}
            Button(AppLocalization.text("清空"), role: .destructive) {
                model.removeAllVoiceRecordings()
            }
        } message: {
            Text(AppLocalization.text("本机保存的识别文本和原始录音文件都会被删除，但累计统计数据（总字词、时长等）会保留。此操作无法撤销。"))
        }
        .alert(AppLocalization.text("删除选中的语音记录？"), isPresented: $isVoiceHistoryBatchDeleteConfirmationPresented) {
            Button(AppLocalization.text("取消"), role: .cancel) {}
            Button(AppLocalization.text("删除"), role: .destructive) {
                deleteSelectedVoiceHistoryEntries()
            }
        } message: {
            Text(AppLocalization.text("选中的识别文本和原始录音文件都会被删除，但累计统计数据（总字词、时长等）会保留。此操作无法撤销。"))
        }
    }

    private func navigateSettingsHistory(backward: Bool) {
        sectionSwitchDirection = backward ? -1 : 1
        withAnimation(reduceMotion ? nil : ZislaMotion.settingsPageSwitch) {
            input.navigate(backward: backward, settings: settingsStore.settings, enabledPlugins: enabledPluginSections)
        }
        settingsSearchFieldFocused = false
    }

    private var settingsSearchResults: [SettingsSearchItem] {
        SettingsSearchIndex.results(for: input.settingsQuery, settings: settingsStore.settings, locale: locale,
                                    displayCount: activityNoticeDisplays.count,
                                    displayIDs: activityNoticeDisplays.map(\.persistentID),
                                    availableProviders: aiMonitor.availableProviders,
                                    enabledPlugins: enabledPluginSections)
    }

    private var searchResultsContent: some View {
        let results = settingsSearchResults
        return VStack(alignment: .leading, spacing: 16) {
            AppLocalizedText("搜索结果")
                .font(.system(size: 20, weight: .semibold))
                .settingsScrollTopRecede(topZone: SettingsScrollTopRecede.headingTopZone, exitMargin: 32, anchor: .leading)
            if results.isEmpty {
                AppLocalizedText("未找到设置项")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            } else {
                LazyVStack(spacing: 2) {
                    ForEach(results) { result in
                        Button {
                            openSettingsSearchResult(result)
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: result.section.symbol)
                                    .font(.system(size: SettingsSection.badgeSymbolFontSize(for: result.section.symbol, base: 14, maxExtent: 20), weight: .medium))
                                    .foregroundStyle(result.section.iconColor)
                                    .frame(width: 24)
                                VStack(alignment: .leading, spacing: 3) {
                                    AppLocalizedText(result.title)
                                        .font(.system(size: 11, weight: .medium))
                                    AppLocalizedText(result.section.title)
                                        .font(.system(size: 10))
                                        .foregroundStyle(.secondary)
                                }
                                Spacer(minLength: 8)
                                Image(systemName: "chevron.forward")
                                    .font(.system(size: 9, weight: .semibold))
                                    .foregroundStyle(.tertiary)
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 9)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(PressableStyle(hoverScale: 1.018, pressedScale: 0.965))
                        .settingsScrollTopRecede(topZone: 60)
                    }
                }
            }
        }
    }

    private var detail: some View {
        SettingsSearchScrollView(
            target: input.searchTarget?.localized(locale: locale),
            resetID: input.isSearching ? input.settingsQuery : "",
            scrollsContent: input.isSearching || input.selection != .audioTools
        ) {
            VStack(alignment: .leading, spacing: 22) {
                if input.isSearching {
                    AnyView(searchResultsContent)
                } else {
                    Group {
                        if input.selection == .plugins {
                            ZStack {
                                HStack {
                                    AppLocalizedText(input.selection.title)
                                        .font(.system(size: 23, weight: .semibold))
                                        .id(input.selection.rawValue)
                                        .transition(.opacity)
                                    Spacer(minLength: 0)
                                }
                                PluginDirectoryFilterSelector(selection: $pluginFilter)
                            }
                            .frame(maxWidth: .infinity)
                        } else if input.selection == .glide {
                            VStack(alignment: .leading, spacing: 5) {
                                AppLocalizedText(input.selection.title)
                                    .font(.system(size: 23, weight: .semibold))
                                AppLocalizedText("按 ⌘D 切换语音，按一次 Esc 关闭 Glider 并停止任务。")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .id(input.selection.rawValue)
                            .transition(.opacity)
                        } else {
                            HStack(alignment: .center, spacing: 12) {
                                AppLocalizedText(input.selection.title)
                                    .font(.system(size: 23, weight: .semibold))
                                    .id(input.selection.rawValue)
                                    .transition(.opacity)
                                if input.selection == .updates {
                                    Spacer(minLength: 8)
                                    githubStarGuideButton
                                }
                            }
                        }
                    }
                    .settingsScrollTopRecede(topZone: SettingsScrollTopRecede.headingTopZone, exitMargin: 32, anchor: .leading)
                    .modifier(LanguageSwitchTextMorph(intensity: reduceMotion ? 0 : languageHeadingMorphIntensity))
                    DeferredMount {
                        selectedContent
                            .id(input.selection)
                            .transition(.opacity)
                    }
                }
            }
            .padding(.horizontal, 26)
            .padding(.vertical, 24)
            .frame(maxWidth: .infinity, alignment: .leading)
            .modifier(LanguageSwitchTextMorph(intensity: reduceMotion ? 0 : languageMorphIntensity))
        }
        .buttonStyle(SettingsTintedButtonStyle())
        .textFieldStyle(SettingsGlassTextFieldStyle())
        .overlay(alignment: .bottom) {
            SettingsWeatherAmbientOverlay(height: SettingsWeatherGeometry.ambientBandHeight, particleCount: 12)
        }
        .animation(reduceMotion ? nil : ZislaMotion.settingsPageSwitch, value: input.selection)
    }

    private func refreshSettingsWeatherEffect(
        snapshots: [String: WeatherSnapshot]? = nil,
        settings: FeatureSettings? = nil,
        language: AppLanguage? = nil
    ) {
        let activeSettings = settings ?? settingsStore.settings
        let activeLanguage = language ?? languageStore.language
        let snapshot = snapshots.map { model.weatherLocations.orderedSnapshots($0).first } ?? model.weather
        let scenery = IslandSceneryDebug.resolve(
            date: Date(),
            currentLanguage: activeLanguage,
            override: IslandSceneryDebug.activeOverride
        )
        let nextWeather = SettingsWeatherEffectKind.resolveLiveWeather(
            from: snapshot,
            weatherEnabled: activeSettings.weatherEnabled,
            sceneryEnabled: activeSettings.islandSceneryEnabled,
            weatherDebugOverride: SettingsWeatherDebug.overrideEffect
        )
        let nextInput = SettingsWeatherEffectKind.resolveInputDecoration(
            from: snapshot,
            weatherEnabled: activeSettings.weatherEnabled,
            scenerySeason: scenery.season,
            sceneryFestival: scenery.festival,
            sceneryEnabled: activeSettings.islandSceneryEnabled,
            sceneryDebugOverride: IslandSceneryDebug.activeOverride,
            weatherDebugOverride: SettingsWeatherDebug.overrideEffect
        )
        if nextWeather != settingsWeatherEffect {
            settingsWeatherEffect = nextWeather
        }
        if nextInput != settingsInputDecoration {
            settingsInputDecoration = nextInput
        }
    }

    private func selectSettingsSection(_ section: SettingsSection, searchTarget: SettingsSearchAnchor? = nil) {
        if let currentIndex = SettingsSection.allCases.firstIndex(of: input.selection),
           let targetIndex = SettingsSection.allCases.firstIndex(of: section) {
            sectionSwitchDirection = targetIndex > currentIndex ? 1 : -1
        }
        if reduceMotion {
            input.select(section, searchTarget: searchTarget)
        } else {
            withAnimation(ZislaMotion.settingsPageSwitch) {
                input.select(section, searchTarget: searchTarget)
            }
        }
    }

    private func openSettingsSearchResult(_ result: SettingsSearchItem) {
        selectSettingsSection(result.section, searchTarget: result.anchor)
        settingsSearchFieldFocused = false
    }

    private func ensureSelectionIsVisible() {
        guard !input.selection.isVisible(settings: settingsStore.settings, enabledPlugins: enabledPluginSections) else { return }
        selectSettingsSection(input.selection.group == .plugins ? .plugins : .features)
    }

    private func handleLanguageChange(to language: AppLanguage) {
        languageSwitchTask?.cancel()
        languageTransitSequence += 1
        let variant = languageLandmarkRotation.nextVariant(
            for: language,
            from: LanguageSwitchLandmarkCatalog.variants(for: language)
        )
        let image = variant.flatMap { NSImage(contentsOf: $0.url) }
        let transitArtwork = IslandSceneryAssetCatalog.resolveTransit(
            for: language,
            seed: "\(language.rawValue)|\(languageTransitSequence)"
        )
        let nextPresentation = LanguageSwitchPresentation(
            language: language,
            startedAt: Date(),
            artworkVariant: variant,
            artworkImage: image,
            transitArtwork: transitArtwork
        )
        withAnimation(reduceMotion ? .easeInOut(duration: 0.18) : .smooth(duration: 0.24)) {
            languageSwitchPresentation = nextPresentation
        }
        if settingsStore.settings.islandSceneryEnabled {
            triggerSceneryRegionTransit(for: language)
        }
        if reduceMotion {
            languageHeadingMorphIntensity = 0
            languageMorphIntensity = 0
        } else {
            withAnimation(.easeOut(duration: 0.13)) {
                languageHeadingMorphIntensity = 1
                languageMorphIntensity = 1
            }
        }
        let duration = reduceMotion
            ? LanguageSwitchSceneryTimeline.reducedMotionDuration
            : LanguageSwitchSceneryTimeline.totalDuration
        languageSwitchTask = Task { @MainActor in
            var elapsedMs = 0
            if !reduceMotion {
                try? await Task.sleep(for: .milliseconds(110))
                guard !Task.isCancelled else { return }
                elapsedMs = 110
                withAnimation(.easeOut(duration: 0.34)) {
                    languageHeadingMorphIntensity = 0
                }
                try? await Task.sleep(for: .milliseconds(55))
                guard !Task.isCancelled else { return }
                elapsedMs += 55
                withAnimation(.easeOut(duration: 0.42)) {
                    languageMorphIntensity = 0
                }
            }
            let remainingMs = max(0, Int(duration * 1000) - elapsedMs)
            try? await Task.sleep(for: .milliseconds(remainingMs))
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.28)) {
                if languageSwitchPresentation?.id == nextPresentation.id {
                    languageSwitchPresentation = nil
                }
            }
        }
    }

    private func applyPluginSearchTarget(_ target: SettingsSearchAnchor?) {
        guard input.selection == .plugins, case let .row(key) = target else { return }
        if BuiltInOfficialPlugin.all.contains(where: { $0.titleKey == key }) {
            pluginFilter = .official
            pluginQuery = ""
        } else if key == "添加插件" {
            pluginFilter = .thirdParty
            pluginQuery = ""
        }
    }

    // Erase each page before WMO expands the combined SwiftUI type past the substitution limit.
    private var selectedContent: AnyView {
        switch input.selection {
        case .general:
            AnyView(generalContent)
        case .features:
            AnyView(LiveObservedSection(model.powerAssertions) {
                featuresContent
            })
        case .plugins:
            AnyView(PluginSettingsView(library: pluginLibrary, glide: glide, agentChat: agentChat, orbit: orbit,
                                       lipReading: lipReading, devPorts: devPorts, cloudShare: model.cloudShare,
                                       shortcutsPanel: shortcutsPanel, scrollReverser: scrollReverser,
                                       markdownVault: markdownVault,
                                       filter: pluginFilter, query: $pluginQuery,
                                       liveActivityEnabled: Binding(
                                           get: { settingsStore.settings.liveActivityEnabled },
                                           set: { settingsStore.settings.liveActivityEnabled = $0 }
                                       ),
                                       onOpenSettings: { selectSettingsSection($0) }))
        case .agentChat:
            AnyView(LumaSettingsView(plugin: agentChat))
        case .orbit:
            AnyView(OrbitSettingsView(plugin: orbit))
        case .glide:
            AnyView(GlideSettingsView(plugin: glide, store: model.aiAgent.store))
        case .lipReading:
            AnyView(LipReadingSettingsView(plugin: lipReading))
        case .devPorts:
            AnyView(DevPortsSettingsView(plugin: devPorts, settingsStore: settingsStore))
        case .cloudShare:
            AnyView(CloudShareSettingsView(plugin: model.cloudShare))
        case .shortcutsPanel:
            AnyView(ShortcutsPanelSettingsView(plugin: shortcutsPanel))
        case .liveActivity:
            AnyView(LiveActivitySettingsView(server: model.liveActivityServer))
        case .scrollReverser:
            AnyView(ScrollReverserSettingsView(plugin: scrollReverser))
        case .markdownVault:
            AnyView(MarkdownVaultSettingsView(plugin: markdownVault))
        case .keyboardSound:
            AnyView(LiveObservedSection(model.keyboardSound) {
                keyboardSoundContent
            })
        case .clipboardAssistant:
            AnyView(LiveObservedSection(model) {
                LiveObservedSection(clipboardAssistant) {
                    featuresContent
                }
            })
        case .screenshot, .recording:
            AnyView(featuresContent)
        case .pdfTools:
            AnyView(PDFToolsModuleView(model: model, initialOperation: input.selectedPDFOperation)
                .id(input.selectedPDFOperation))
        case .imageTools:
            AnyView(ImageToolsModuleView(tools: model.managedTools, saveLocations: model.saveLocations,
                                         settingsStore: settingsStore, store: input.imageTools,
                                         recognition: input.imageRecognition,
                                         operation: Binding(get: { input.selectedImageOperation }, set: { input.selectImageOperation($0) }),
                                         pending: $input.imageOptions))
        case .audioTools:
            AnyView(AudioToolsModuleView(initialOperation: input.selectedAudioOperation)
                .id(input.selectedAudioOperation))
        case .info:
            AnyView(LiveObservedSection(model) {
                LiveObservedSection(aiMonitor) {
                    infoContent
                }
            })
        case .dailyBriefing:
            AnyView(dailyBriefingContent)
        case .notifications:
            AnyView(notificationsContent)
        case .workflow:
            AnyView(workflowContent)
        case .systemAV:
            AnyView(SystemAVSettingsView(
                service: model.systemAVControls, mixer: model.applicationVolumes, settingsStore: settingsStore
            ))
        case .mail:
            AnyView(LiveObservedSection(model) {
                mailContent
            })
        case .ai:
            AnyView(LiveObservedSection(model) {
                LiveObservedSection(aiMonitor) {
                    aiContent
                }
            })
        case .voice:
            AnyView(LiveObservedSection(model) {
                voiceContent
            })
        case .pet:
            AnyView(petContent)
        case .download:
            AnyView(LiveObservedSection(model.managedTools) {
                downloadContent
            })
        case .saveLocations:
            AnyView(LiveObservedSection(model) {
                saveLocationsContent
            })
        case .scheduledCleanup:
            AnyView(LiveObservedSection(immediateCleanup) {
                scheduledCleanupContent
            })
        case .networkProxy:
            AnyView(networkProxyContent)
        case .weather:
            AnyView(LiveObservedSection(model) {
                weatherContent
            })
        case .informationOthers:
            AnyView(LiveObservedSection(model) {
                LiveObservedSection(clipboardAssistant) {
                    VStack(alignment: .leading, spacing: 20) {
                        systemNotificationMirrorSettings
                        otherSettingsContent
                        commandPaletteSettings
                        clipboardPasteQueueControls
                    }
                }
            })
        case .permissions:
            AnyView(PermissionsSettingsView())
        case .updates:
            AnyView(LiveObservedSection(model) {
                LiveObservedSection(model.updateHistory) {
                    updatesContent
                }
            })
        case .recommendations:
            AnyView(LiveObservedSection(model.managedTools) {
                recommendationsContent
            })
        }
    }

    private var otherSettingsContent: some View {
        settingsGroup("中转站") {
            featureToggle(
                "晃动唤出中转窗口",
                detail: "拖拽文件时晃动鼠标，在旁边显示中转窗口",
                symbol: "cursorarrow.motionlines",
                keyPath: \.fileShelfShakeEnabled
            )
            .disabled(!settingsStore.settings.fileShelfEnabled)
            rowDivider
            featureToggle(
                "投放预设",
                detail: "把文件拖到预设，或选中中转站的文件后点按预设",
                symbol: "tray.and.arrow.up",
                keyPath: \.shelfDropPresetsEnabled
            )
            .disabled(!settingsStore.settings.fileShelfEnabled)
            if settingsStore.settings.fileShelfEnabled && settingsStore.settings.shelfDropPresetsEnabled {
                ShelfDropPresetSettings(presets: $settingsStore.settings.shelfDropPresets)
            }
            rowDivider
            featureToggle("局域网快传", detail: "在中转站为所选文件生成限时下载链接",
                          symbol: "qrcode", keyPath: \.shelfLANTransferEnabled)
                .disabled(!settingsStore.settings.fileShelfEnabled)
        }
    }

    private var systemNotificationMirrorSettings: some View {
        settingsGroup("侧翼通知") {
            settingRow(
                symbol: SystemNotificationMirror.fallbackSymbolName,
                title: "系统通知镜像",
                detail: "将其他应用的系统通知横幅镜像到灵动岛",
                detailLineLimit: 2
            ) {
                Self.systemNotificationMirroringToggle(settings: Binding(
                    get: { model.settingsStore.settings },
                    set: { model.settingsStore.settings = $0 }
                )) {
                    model.refreshAssistantAccessibility()
                    if !model.assistantAccessibilityGranted {
                        selectSettingsSection(.permissions, searchTarget: .row(OnboardingPermissionID.accessibility.titleKey))
                    }
                }
            }
            if model.settingsStore.settings.systemNotificationMirroringActive, !model.assistantAccessibilityGranted {
                rowDivider
                settingRow(symbol: "hand.raised", title: "辅助功能", detail: "", isNested: true) {
                    Button {
                        selectSettingsSection(.permissions, searchTarget: .row(OnboardingPermissionID.accessibility.titleKey))
                    } label: { AppLocalizedText("权限") }
                }
            }
        }
    }

    private var scheduledCleanupContent: some View {
        VStack(alignment: .leading, spacing: 20) {
            if settingsStore.settings.systemMonitorEnabled {
                settingsGroup("系统历史") {
                    settingRow(
                        symbol: "chart.xyaxis.line",
                        title: "记录历史",
                        detail: "按分钟记录 CPU、GPU、内存、硬盘、风扇与网络，可随时查看趋势并导出表格"
                    ) {
                        Toggle(
                            "",
                            isOn: Binding(
                                get: { model.settingsStore.settings.systemMetricsHistoryEnabled },
                                set: { model.settingsStore.settings.systemMetricsHistoryEnabled = $0 }
                            )
                        )
                        .labelsHidden()
                        .toggleStyle(.switch)
                    }
                    SystemMetricsHistorySettingsActions(
                        service: model.systemMonitor,
                        onViewHistory: historyPanelPresentation.present
                    )
                    .padding(.leading, 46)
                    .padding(.trailing, 4)
                    .padding(.bottom, 10)
                }
                .settingsSearchAnchor(SettingsSearchAnchor.group(AppLocalization.string("系统历史", locale: locale)))
            }

            if settingsStore.settings.systemMonitorEnabled {
                settingsGroup("电源模式") {
                    featureToggle("自动切换电源模式", detail: "", symbol: "bolt.fill", keyPath: \.automaticPowerModeEnabled)
                    if settingsStore.settings.automaticPowerModeEnabled {
                        rowDivider
                        settingRow(
                            symbol: "powerplug.fill",
                            title: "插电默认模式",
                            detail: ""
                        ) {
                            Picker(AppLocalization.string("插电默认模式", locale: locale), selection: Binding(
                                get: { settingsStore.settings.powerAdapterDefaultMode },
                                set: { settingsStore.settings.powerAdapterDefaultMode = $0 }
                            )) {
                                ForEach(BatteryPowerMode.allCases, id: \.rawValue) { mode in
                                    AppLocalizedText(mode.menuTitle).tag(mode)
                                }
                            }
                            .labelsHidden()
                            .settingsGlassMenuPicker()
                            .keepsIntrinsicWidth()
                        }
                        rowDivider
                        settingRow(
                            symbol: "battery.100percent",
                            title: "脱电默认模式",
                            detail: ""
                        ) {
                            Picker(AppLocalization.string("脱电默认模式", locale: locale), selection: Binding(
                                get: { settingsStore.settings.batteryDefaultMode },
                                set: { settingsStore.settings.batteryDefaultMode = $0 }
                            )) {
                                ForEach(BatteryPowerMode.allCases, id: \.rawValue) { mode in
                                    AppLocalizedText(mode.menuTitle).tag(mode)
                                }
                            }
                            .labelsHidden()
                            .settingsGlassMenuPicker()
                            .keepsIntrinsicWidth()
                        }
                        rowDivider
                        featureToggle(
                            "20%及以下固定省电",
                            detail: "电量不高于20%时保持省电，插电也不切换；超过20%后恢复对应默认模式",
                            symbol: "battery.25percent",
                            keyPath: \.lowBatteryPowerModeEnabled
                        )
                    }
                }
            }
            settingsGroup("清理") {
                if model.settingsStore.settings.systemMonitorEnabled {
                    settingRow(
                        symbol: "calendar.badge.clock",
                        title: "自动清理系统垃圾",
                        detail: "按所选间隔移入废纸篓；清空废纸篓后将永久删除"
                    ) {
                        Picker(AppLocalization.string("自动清理系统垃圾", locale: locale), selection: Binding(
                            get: { model.settingsStore.settings.systemCleanupPolicy },
                            set: { model.settingsStore.settings.systemCleanupPolicy = $0 }
                        )) {
                            ForEach(VoiceRecordingCleanupPolicy.allCases, id: \.self) { policy in
                                AppLocalizedText(policy.menuTitle).tag(policy)
                            }
                        }
                        .labelsHidden()
                        .settingsGlassMenuPicker()
                        .keepsIntrinsicWidth()
                    }
                    rowDivider
                    settingRow(symbol: "line.3.horizontal.decrease.circle", title: "清理范围", detail: "", isNested: true) {
                        Picker(AppLocalization.string("清理范围", locale: locale), selection: Binding(
                            get: { model.settingsStore.settings.systemCleanupScope },
                            set: { model.settingsStore.settings.systemCleanupScope = $0 }
                        )) {
                            ForEach(SystemCleanupScope.allCases, id: \.self) { scope in
                                AppLocalizedText(scope.menuTitle).tag(scope)
                            }
                        }
                        .labelsHidden()
                        .settingsGlassMenuPicker()
                        .keepsIntrinsicWidth()
                    }
                    rowDivider
                }
                settingRow(
                    symbol: "trash.fill",
                    title: "定时倾倒废纸篓",
                    detail: "按所选间隔永久删除废纸篓中的所有项目，无法恢复"
                ) {
                    Picker(AppLocalization.string("定时倾倒废纸篓", locale: locale), selection: Binding(
                        get: { settingsStore.settings.trashCleanupPolicy },
                        set: { input.requestTrashCleanupPolicy($0, settings: &settingsStore.settings) }
                    )) {
                        ForEach(VoiceRecordingCleanupPolicy.allCases, id: \.self) { policy in
                            AppLocalizedText(policy.menuTitle).tag(policy)
                        }
                    }
                    .labelsHidden()
                    .settingsGlassMenuPicker()
                    .keepsIntrinsicWidth()
                }
                rowDivider
                settingRow(
                    symbol: "calendar.badge.clock",
                    title: "自动删除剪贴板历史",
                    detail: "按所选周期删除过期历史，常用项目继续保留"
                ) {
                    Picker(
                        AppLocalization.string("自动删除剪贴板历史", locale: locale),
                        selection: Binding(
                            get: { model.settingsStore.settings.clipboardHistoryCleanupPolicy },
                            set: { model.settingsStore.settings.clipboardHistoryCleanupPolicy = $0 }
                        )
                    ) {
                        ForEach(VoiceRecordingCleanupPolicy.allCases, id: \.self) { policy in
                            AppLocalizedText(policy.menuTitle).tag(policy)
                        }
                    }
                    .labelsHidden()
                    .settingsGlassMenuPicker()
                    .keepsIntrinsicWidth()
                }
                .disabled(!model.settingsStore.settings.clipboardHistoryEnabled)
                rowDivider
                settingRow(
                    symbol: "calendar.badge.clock",
                    title: "自动清理录音",
                    detail: "按所选周期删除过期音频，文字记录继续保留"
                ) {
                    Picker(
                        AppLocalization.string("自动清理录音", locale: locale),
                        selection: Binding(
                            get: { model.settingsStore.settings.voiceRecordingCleanupPolicy },
                            set: { model.settingsStore.settings.voiceRecordingCleanupPolicy = $0 }
                        )
                    ) {
                        ForEach(VoiceRecordingCleanupPolicy.allCases, id: \.self) { policy in
                            AppLocalizedText(policy.menuTitle).tag(policy)
                        }
                    }
                    .labelsHidden()
                    .settingsGlassMenuPicker()
                    .keepsIntrinsicWidth()
                }
            }
            if !immediateCleanup.errors.isEmpty {
                Text(immediateCleanup.errors.joined(separator: "\n"))
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }
        }
        .alert(AppLocalization.string("启用定时倾倒废纸篓？", locale: locale), isPresented: Binding(
            get: { input.pendingTrashCleanupPolicy != nil },
            set: { if !$0 { input.pendingTrashCleanupPolicy = nil } }
        )) {
            Button(AppLocalization.string("取消", locale: locale), role: .cancel) {
                input.pendingTrashCleanupPolicy = nil
            }
            Button(AppLocalization.string("启用", locale: locale), role: .destructive) {
                input.confirmTrashCleanupPolicy(settings: &settingsStore.settings)
            }
        } message: {
            AppLocalizedText("按所选间隔永久删除废纸篓中的所有项目，无法恢复")
        }
    }

    private var workflowContent: some View {
        VStack(alignment: .leading, spacing: 20) {
            settingsGroup("系统信息") {
                settingRow(
                    symbol: "music.note.list",
                    title: "播放来源",
                    detail: model.settingsStore.settings.mediaSource.detail
                ) {
                    Picker(
                        "",
                        selection: Binding(
                            get: { model.settingsStore.settings.mediaSource },
                            set: { model.settingsStore.settings.mediaSource = $0 }
                        )
                    ) {
                        ForEach(MediaSourcePreference.allCases, id: \.self) { source in
                            AppLocalizedText(source.title).tag(source)
                        }
                    }
                    .labelsHidden()
                    .settingsGlassMenuPicker()
                    .keepsIntrinsicWidth()
                    .disabled(!model.settingsStore.settings.mediaEnabled)
                }
                rowDivider
                settingRow(
                    symbol: "text.quote",
                    title: "歌词与歌曲信息",
                    detail: "详细模式：图标、歌名、歌手与滚动歌词；关闭为简略模式（仅图标与音浪）"
                ) {
                    Toggle(
                        "",
                        isOn: Binding(
                            get: { model.settingsStore.settings.mediaShowLyricsAndInfo },
                            set: { model.settingsStore.settings.mediaShowLyricsAndInfo = $0 }
                        )
                    )
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .disabled(!model.settingsStore.settings.mediaEnabled)
                }
                rowDivider
                settingRow(
                    symbol: "rectangle.topthird.inset.filled",
                    title: "收起态音乐样式",
                    detail: model.settingsStore.settings.mediaCompactStyle.detail
                ) {
                    Picker(
                        "",
                        selection: Binding(
                            get: { model.settingsStore.settings.mediaCompactStyle },
                            set: { model.settingsStore.settings.mediaCompactStyle = $0 }
                        )
                    ) {
                        ForEach(MediaCompactStyle.allCases, id: \.self) { style in
                            AppLocalizedText(style.title).tag(style)
                        }
                    }
                    .labelsHidden()
                    .settingsGlassMenuPicker()
                    .keepsIntrinsicWidth()
                    .disabled(!model.settingsStore.settings.mediaEnabled)
                }
                rowDivider
                settingRow(symbol: "waveform", title: "音乐动效", detail: "音浪或随音乐节奏呼吸的专辑光晕") {
                    Picker("", selection: Binding(
                        get: { settingsStore.settings.mediaVisualizationStyle },
                        set: { settingsStore.settings.mediaVisualizationStyle = $0 }
                    )) {
                        ForEach(MediaVisualizationStyle.allCases, id: \.self) { style in
                            AppLocalizedText(style.title).tag(style)
                        }
                    }
                    .labelsHidden()
                    .settingsGlassMenuPicker()
                    .disabled(!settingsStore.settings.mediaEnabled)
                }
                rowDivider
                settingRow(
                    symbol: "gobackward.15",
                    title: "快进快退步长",
                    detail: "在媒体控制中显示快退与快进按钮，并设置每次跳转的秒数"
                ) {
                    Picker(
                        "",
                        selection: Binding(
                            get: { settingsStore.settings.mediaSeekStep },
                            set: { settingsStore.settings.mediaSeekStep = $0 }
                        )
                    ) {
                        ForEach(MediaSeekStep.allCases, id: \.self) { step in
                            AppLocalizedText(step.title).tag(step)
                        }
                    }
                    .labelsHidden()
                    .settingsGlassMenuPicker()
                    .keepsIntrinsicWidth()
                    .disabled(!settingsStore.settings.mediaEnabled)
                }
                if supportsCustomIsland {
                    rowDivider
                    settingRow(symbol: "menubar.rectangle", title: "机器监控状态显示位置", detail: "") {
                        IslandOutlinedPicker(
                            selection: Binding(get: { settingsStore.settings.statusIconDestination },
                                               set: { settingsStore.settings.statusIconDestination = $0 }),
                            options: Array(StatusIconDestination.allCases),
                            title: { $0.menuTitle },
                            selectionID: "status-icon-destination-selection",
                            fontSize: 9,
                            height: SettingsControlMetrics.height(for: .regular)
                        )
                    }
                }
                if model.settingsStore.settings.systemMonitorEnabled {
                    rowDivider
                    settingRow(
                        symbol: "menubar.rectangle",
                        title: "常驻监控图标",
                        detail: ""
                    ) {
                        EmptyView()
                    }
                    rowDivider
                    Toggle(isOn: $settingsStore.settings.systemMonitorMenuBarLayout.individualEnabled) {
                        AppLocalizedText("独立")
                    }
                    .toggleStyle(.switch)
                    .font(.system(size: 10))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.leading, 4)
                    .padding(.vertical, 6)
                    if model.settingsStore.settings.systemMonitorMenuBarLayout.individualEnabled {
                        rowDivider.padding(.leading, 20)
                        settingRow(
                            symbol: "rectangle.compress.vertical",
                            title: "监控样式",
                            detail: "",
                            isNested: true
                        ) {
                            IslandOutlinedPicker(
                                selection: Binding(
                                    get: { model.settingsStore.settings.systemMonitorMenuBarDisplayStyle },
                                    set: { model.settingsStore.settings.systemMonitorMenuBarDisplayStyle = $0 }
                                ),
                                options: Array(SystemMonitorMenuBarDisplayStyle.allCases),
                                title: { $0.menuTitle },
                                selectionID: "system-monitor-menu-bar-display-style-selection",
                                fontSize: 9,
                                height: SettingsControlMetrics.height(for: .regular)
                            )
                        }
                        ForEach(SystemMonitorMenuBarMetric.allCases, id: \.self) { metric in
                            rowDivider.padding(.leading, 20)
                            settingRow(
                                symbol: metric.symbolName,
                                title: metric.menuTitle,
                                detail: "",
                                isNested: true
                            ) {
                                Toggle("", isOn: systemMonitorMenuBarBinding(for: metric))
                                    .labelsHidden()
                                    .toggleStyle(.switch)
                            }
                        }
                    }
                    rowDivider
                    SystemMonitorMenuBarSettingsView(settingsStore: model.settingsStore)
                        .settingsSearchAnchor(SettingsSearchAnchor.group("settings-search-monitor-layout"))
                }
            }
        }
    }

    private var featuresContent: some View {
        VStack(alignment: .leading, spacing: 20) {
            if input.selection == .features {
                settingsGroup("推荐") {
                    featureToggle(
                        "显示推荐工具",
                        detail: "",
                        symbol: "sparkles",
                        keyPath: \.recommendedToolsEnabled
                    )
                    if model.settingsStore.settings.recommendedToolsEnabled {
                        rowDivider
                        featureToggle(
                            "自动更新推荐工具",
                            detail: "每天更新已安装的推荐工具；不会安装未安装的工具",
                            symbol: "arrow.triangle.2.circlepath",
                            keyPath: \.recommendedToolsAutomaticUpdatesEnabled
                        )
                    }
                    rowDivider
                    featureToggle(
                        "自动更新依赖组件",
                        detail: "每天更新已安装的依赖组件",
                        symbol: "arrow.triangle.2.circlepath",
                        keyPath: \.dependencyToolsAutomaticUpdatesEnabled
                    )
                }
            }
            if input.selection == .features {
                settingsGroup("媒体与文件") {
                    featureToggle("每日简报", detail: "", symbol: "doc.richtext", keyPath: \.dailyBriefing.enabled)
                    rowDivider
                    featureToggle("媒体播放", detail: "", symbol: "play.square.fill", keyPath: \.mediaEnabled)
                    rowDivider
                    featureToggle(
                        AppLocalization.text("Mac 未使用时关闭背景音"),
                        detail: "锁屏、屏保启动或显示器休眠时，自动关闭背景音",
                        symbol: "lock.display",
                        keyPath: \.systemBackgroundSoundStopsWhenUnused
                    )
                    rowDivider
                    featureToggle("中转站", detail: "暂存文件并调用 AirDrop 或系统分享", symbol: "tray.full.fill", keyPath: \.fileShelfEnabled)
                    rowDivider
                    featureToggle("链接下载", detail: "", symbol: "arrow.down.circle.fill", keyPath: \.downloaderEnabled)
                    rowDivider
                    featureToggle("剪贴板历史", detail: "仅本机保存文本和图片", symbol: "clipboard", keyPath: \.clipboardHistoryEnabled)
                    rowDivider
                    featureToggle("剪贴板顺序粘贴", detail: "依次收集复制的文字、图片和文件", symbol: "list.bullet.clipboard", keyPath: \.clipboardPasteQueueEnabled)
                }
            }

            if input.selection == .features {
                settingsGroup("快捷操作") {
                    featureToggle(
                        "快捷操作",
                        detail: "复制、浏览器下载或 AirDrop 接收完成后显示下一步操作",
                        symbol: "sparkles.rectangle.stack",
                        keyPath: \.clipboardAssistantEnabled
                    )
                }
            }
            if input.selection == .clipboardAssistant {
                settingsGroup("快捷操作") {
                    settingRow(
                        symbol: "keyboard",
                        title: "快速触发快捷键",
                        detail: clipboardAssistantHotkeyDetail
                    ) {
                        HStack(spacing: 4) {
                            HotkeyRecorder(
                                hotkey: Binding(
                                    get: { model.settingsStore.settings.clipboardAssistantTriggerConfiguration.hotkey },
                                    set: { newValue in
                                        if let newValue,
                                           let message = recordingConflictMessage(for: newValue, actionName: "快捷操作") {
                                            assistantHotkeyValidationMessage = message
                                            return
                                        }
                                        if let newValue,
                                           let conflict = Self.conflictingScreenshotAction(
                                               forGlobalHotkey: newValue, in: model.settingsStore.settings
                                           ) {
                                            assistantHotkeyValidationMessage = screenshotConflictMessage(
                                                actionName: "快捷操作", conflict: conflict
                                            )
                                            return
                                        }
                                        assistantHotkeyValidationMessage = nil
                                        model.settingsStore.settings.clipboardAssistantTriggerConfiguration =
                                            newValue.map(ClipboardAssistantTriggerConfiguration.hotkey) ?? .none
                                    }
                                )
                            )
                            if model.settingsStore.settings.clipboardAssistantTriggerConfiguration.hotkey != nil {
                                Button {
                                    assistantHotkeyValidationMessage = nil
                                    model.settingsStore.settings.clipboardAssistantTriggerConfiguration = .none
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .foregroundStyle(.secondary)
                                }
                                .buttonStyle(.plain)
                                .help(loc("清除快捷键"))
                            }
                        }
                    }
                    rowDivider
                    settingRow(
                        symbol: "xmark.rectangle",
                        title: "关闭弹窗快捷键",
                        detail: clipboardAssistantDismissHotkeyDetail
                    ) {
                        HStack(spacing: 4) {
                            HotkeyRecorder(
                                hotkey: Binding(
                                    get: { model.settingsStore.settings.clipboardAssistantDismissConfiguration.hotkey },
                                    set: { newValue in
                                        if let newValue,
                                           let message = recordingConflictMessage(for: newValue, actionName: "关闭弹窗快捷键") {
                                            assistantHotkeyValidationMessage = message
                                            return
                                        }
                                        assistantHotkeyValidationMessage = nil
                                        model.settingsStore.settings.clipboardAssistantDismissConfiguration =
                                            newValue.map(ClipboardAssistantTriggerConfiguration.hotkey) ?? .none
                                    }
                                )
                            )
                            if model.settingsStore.settings.clipboardAssistantDismissConfiguration.hotkey != nil {
                                Button {
                                    model.settingsStore.settings.clipboardAssistantDismissConfiguration = .none
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .foregroundStyle(.secondary)
                                }
                                .buttonStyle(.plain)
                                .help(loc("清除快捷键"))
                            }
                        }
                    }
                    if let feedbackKey = Self.clipboardAssistantDismissFeedbackKey(
                        in: model.settingsStore.settings,
                        registrationFeedback: clipboardAssistant.dismissShortcutFeedbackKey
                    ) {
                        Label(loc(feedbackKey), systemImage: "exclamationmark.triangle.fill")
                            .font(.system(size: 10))
                            .foregroundStyle(Color.zislaWarning)
                            .frame(maxWidth: .infinity, minHeight: 34, alignment: .leading)
                    }
                    rowDivider
                    settingRow(
                        symbol: "computermouse",
                        title: "鼠标侧键",
                        detail: "提示可见时按下侧键触发主动作"
                    ) {
                        Picker(
                            "",
                            selection: Binding(
                                get: { ClipboardAssistantMouseTriggerOption(
                                    buttonNumber: model.settingsStore.settings.clipboardAssistantMouseButton
                                ) },
                                set: { model.settingsStore.settings.clipboardAssistantMouseButton = $0.buttonNumber }
                            )
                        ) {
                            ForEach(ClipboardAssistantMouseTriggerOption.allCases, id: \.self) { option in
                                AppLocalizedText(option.label).tag(option)
                            }
                        }
                        .labelsHidden()
                        .settingsGlassMenuPicker()
                        .keepsIntrinsicWidth()
                    }
                    rowDivider
                    settingRow(
                        symbol: "hand.tap",
                        title: "鼠标手势快速复制",
                        detail: "按住左键点右键复制选中文本，默认关闭"
                    ) {
                        Toggle("", isOn: Binding(
                            get: { model.settingsStore.settings.clipboardAssistantMouseGestureEnabled },
                            set: { model.settingsStore.settings.clipboardAssistantMouseGestureEnabled = $0 }
                        ))
                        .labelsHidden()
                        .toggleStyle(.switch)
                    }
                    rowDivider
                    featureToggle(
                        "轻量提醒模式",
                        detail: "提示更简洁，点击整条执行主动作",
                        symbol: "sparkle",
                        keyPath: \.clipboardAssistantLightweightMode
                    )
                    rowDivider
                    settingRow(
                        symbol: "timer",
                        title: "存在时长",
                        detail: "提示自动关闭前的时间；永不则仅手动关闭"
                    ) {
                        Picker(
                            "",
                            selection: Binding(
                                get: { model.settingsStore.settings.clipboardAssistantDisplayDuration },
                                set: { model.settingsStore.settings.clipboardAssistantDisplayDuration = $0 }
                            )
                        ) {
                            ForEach(ClipboardAssistantDisplayDuration.allCases, id: \.self) { duration in
                                AppLocalizedText(duration.menuTitle).tag(duration)
                            }
                        }
                        .labelsHidden()
                        .settingsGlassMenuPicker()
                        .keepsIntrinsicWidth()
                    }
                    rowDivider
                    featureToggle(
                        AppLocalization.text("每次保存文件时选择位置"),
                        detail: "关闭时保存到“下载”中的默认下载目录",
                        symbol: "folder",
                        keyPath: \.clipboardAssistantPromptsForImageSaveLocation
                    )
                    rowDivider
                    settingRow(
                        symbol: "magnifyingglass.circle",
                        title: "搜索引擎",
                        detail: ""
                    ) {
                        Picker(
                            "",
                            selection: Binding(
                                get: { model.settingsStore.settings.clipboardAssistantSearchEngine },
                                set: { model.settingsStore.settings.clipboardAssistantSearchEngine = $0 }
                            )
                        ) {
                            ForEach(ClipboardAssistantSearchEngine.allCases, id: \.self) { engine in
                                AppLocalizedText(engine.displayName).tag(engine)
                            }
                        }
                        .labelsHidden()
                        .settingsGlassMenuPicker()
                        .keepsIntrinsicWidth()
                    }
                    if model.settingsStore.settings.clipboardAssistantSearchEngine == .custom {
                        rowDivider
                        settingRow(
                            symbol: "link",
                            title: "自定义搜索网址",
                            detail: "使用 {query} 填入搜索词；未使用时自动添加 q 参数",
                            detailLineLimit: 2,
                            isNested: true
                        ) {
                            TextField(
                                "https://example.com/search?q={query}",
                                text: Binding(
                                    get: { model.settingsStore.settings.clipboardAssistantCustomSearchURL },
                                    set: { model.settingsStore.settings.clipboardAssistantCustomSearchURL = $0 }
                                )
                            )
                            .textFieldStyle(SettingsGlassTextFieldStyle())
                            .font(.system(.body, design: .monospaced))
                            .frame(width: 220)
                            .accessibilityLabel(AppLocalization.text("自定义搜索网址"))
                        }
                    }
                    if let conflictMessage = assistantHotkeyValidationMessage ?? clipboardAssistantHotkeyConflictMessage {
                        rowDivider
                        Label(conflictMessage, systemImage: "exclamationmark.triangle.fill")
                            .font(.system(size: 10))
                            .foregroundStyle(Color.zislaWarning)
                            .frame(maxWidth: .infinity, minHeight: 34, alignment: .leading)
                    }
                    rowDivider
                    settingRow(
                        symbol: "app.badge.checkmark",
                        title: "应用黑名单",
                        detail: "这些应用中的复制不弹提示"
                    ) {
                        Button {
                            addApplicationToAssistantBlacklist()
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "plus")
                                AppLocalizedText("添加")
                            }
                        }
                        .buttonStyle(SettingsTintedButtonStyle())
                        .keepsIntrinsicWidth()
                    }
                    ForEach(assistantBlacklistEntries, id: \.bundleIdentifier) { entry in
                        rowDivider
                        assistantBlacklistRow(entry)
                    }
                    rowDivider
                    settingRow(
                        symbol: "slider.horizontal.3",
                        title: "识别类型",
                        detail: ""
                    ) {
                        EmptyView()
                    }
                    rowDivider
                    featureToggle(
                        AppLocalization.text("下载与 AirDrop 完成提示"),
                        detail: "完成后显示“打开文件夹”快捷操作",
                        symbol: "folder.badge.plus",
                        keyPath: \.downloadCompletionFolderActionEnabled,
                        isNested: true
                    )
                    rowDivider
                    settingRow(
                        symbol: "note.text",
                        title: "摇动鼠标记便签",
                        detail: "按住快捷键并左右摇动鼠标，在当前位置记录，返回时提醒",
                        isNested: true
                    ) {
                        Toggle("", isOn: Binding(
                            get: { model.settingsStore.settings.contextNotesEnabled },
                            set: { model.settingsStore.settings.contextNotesEnabled = $0 }
                        ))
                        .labelsHidden()
                        .toggleStyle(.switch)
                    }
                    if model.settingsStore.settings.contextNotesEnabled {
                        rowDivider
                        settingRow(symbol: "keyboard", title: "便签快捷键",
                                   detail: "默认按住 Command；可录制修饰键或组合键", isNested: true) {
                            HStack(spacing: 4) {
                                HotkeyRecorder(hotkey: Binding(
                                    get: { model.settingsStore.settings.contextNoteHoldHotkey },
                                    set: { hotkey in
                                        if let hotkey { model.settingsStore.settings.contextNoteHoldHotkey = hotkey }
                                    }
                                ))
                                Button {
                                    model.settingsStore.settings.contextNoteHoldHotkey = FeatureSettings.default.contextNoteHoldHotkey
                                } label: {
                                    AppLocalizedText("重置")
                                }
                                .buttonStyle(SettingsTintedButtonStyle())
                            }
                            .keepsIntrinsicWidth()
                        }
                        .padding(.leading, 20)
                    }
                    ForEach(ClipboardAssistantKind.allCases, id: \.self) { kind in
                        let isEnabled = model.settingsStore.settings.clipboardAssistantEnabledKinds.isEmpty
                            || model.settingsStore.settings.clipboardAssistantEnabledKinds.contains(kind)
                        let actions = Self.clipboardAssistantActionOrder(for: kind, settings: model.settingsStore.settings)
                        rowDivider
                        settingRow(
                            symbol: kind.symbolName,
                            title: assistantKindTitle(kind),
                            detail: Self.clipboardAssistantUsageExamples[kind] ?? "",
                            isNested: true
                        ) {
                            HStack(spacing: 4) {
                                if isEnabled {
                                    Menu {
                                        ForEach(actions, id: \.self) { action in
                                            Button {
                                                Self.setPrimaryClipboardAssistantAction(action, for: kind, settings: Binding(
                                                    get: { model.settingsStore.settings },
                                                    set: { model.settingsStore.settings = $0 }
                                                ))
                                            } label: {
                                                Label(
                                                    AppLocalization.text(Self.clipboardAssistantActionTitle(action, for: kind)),
                                                    systemImage: action == actions.first ? "checkmark" : action.symbolName
                                                )
                                            }
                                        }
                                    } label: {
                                        HStack(spacing: 4) {
                                            Image(systemName: "star.fill")
                                            AppLocalizedText(
                                                Self.clipboardAssistantActionTitle(actions[0], for: kind)
                                            )
                                        }
                                    }
                                    .menuStyle(.borderlessButton)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 3)
                                    .background { ControlGlassBackground(isCapsule: true) }
                                    .fixedSize()

                                    IconButton(
                                        symbol: expandedClipboardAssistantKind == kind
                                            ? "chevron.up.circle.fill"
                                            : "chevron.down.circle",
                                        help: AppLocalization.string(
                                            expandedClipboardAssistantKind == kind ? "收起" : "展开", locale: locale
                                        ),
                                        isActive: expandedClipboardAssistantKind == kind,
                                        size: .compact
                                    ) {
                                        expandedClipboardAssistantKind =
                                            expandedClipboardAssistantKind == kind ? nil : kind
                                    }
                                }
                                Toggle("", isOn: Binding(
                                    get: { isEnabled },
                                    set: { enabled in
                                        var kinds = model.settingsStore.settings.clipboardAssistantEnabledKinds
                                        if kinds.isEmpty {
                                            if enabled { return }
                                            kinds = Set(ClipboardAssistantKind.allCases)
                                        }
                                        if enabled {
                                            kinds.insert(kind)
                                        } else {
                                            kinds.remove(kind)
                                        }
                                        model.settingsStore.settings.clipboardAssistantEnabledKinds = kinds
                                    }
                                ))
                                .labelsHidden()
                                .toggleStyle(.switch)
                            }
                        }
                        if let groups = Self.clipboardAssistantExampleGroups[kind] {
                            Self.clipboardAssistantExamples(groups, language: model.languageStore.language, onCopy: copySettingsText)
                        }
                        if kind == .appCannotOpen {
                            rowDivider
                            settingRow(symbol: "macwindow.badge.plus", title: "系统打不开应用时提醒",
                                       detail: "需要辅助功能权限；通过系统窗口事件提醒，不定时扫描",
                                       detailLineLimit: 2, isNested: true) {
                                Self.applicationOpenFailureMonitoringToggle(settings: Binding(
                                    get: { model.settingsStore.settings },
                                    set: { model.settingsStore.settings = $0 }
                                )) {
                                    model.refreshAssistantAccessibility()
                                    if !model.assistantAccessibilityGranted {
                                        selectSettingsSection(.permissions, searchTarget: .row(OnboardingPermissionID.accessibility.titleKey))
                                    }
                                }
                            }
                            if model.settingsStore.settings.applicationOpenFailureMonitoringEnabled, !model.assistantAccessibilityGranted {
                                rowDivider
                                settingRow(symbol: "hand.raised", title: "辅助功能", detail: "", isNested: true) {
                                    Button {
                                        selectSettingsSection(.permissions, searchTarget: .row(OnboardingPermissionID.accessibility.titleKey))
                                    } label: { AppLocalizedText("权限") }
                                }
                            }
                        }
                        if kind == .savedContentMatch {
                            savedContentMatchPriorityRow(isEnabled: isEnabled)
                        }
                        if isEnabled, expandedClipboardAssistantKind == kind {
                            VStack(spacing: 0) {
                                ForEach(Array(actions.enumerated()), id: \.element) { offset, action in
                                    rowDivider
                                    settingRow(
                                        symbol: action.symbolName,
                                        title: Self.clipboardAssistantActionTitle(action, for: kind),
                                        detail: "",
                                        isNested: true,
                                        isDefaultAction: offset == 0
                                    ) {
                                        HStack(spacing: 4) {
                                            IconButton(
                                                symbol: "arrow.up",
                                                help: AppLocalization.text("上移%@", AppLocalization.text(Self.clipboardAssistantActionTitle(action, for: kind))),
                                                size: .compact
                                            ) {
                                                Self.moveClipboardAssistantAction(action, for: kind, by: -1, settings: Binding(
                                                    get: { model.settingsStore.settings },
                                                    set: { model.settingsStore.settings = $0 }
                                                ))
                                            }
                                            .disabled(offset == 0)

                                            IconButton(
                                                symbol: "arrow.down",
                                                help: AppLocalization.text("下移%@", AppLocalization.text(Self.clipboardAssistantActionTitle(action, for: kind))),
                                                size: .compact
                                            ) {
                                                Self.moveClipboardAssistantAction(action, for: kind, by: 1, settings: Binding(
                                                    get: { model.settingsStore.settings },
                                                    set: { model.settingsStore.settings = $0 }
                                                ))
                                            }
                                            .disabled(offset == actions.count - 1)
                                        }
                                    }
                                }
                                rowDivider
                                settingRow(
                                    title: "恢复默认顺序",
                                    detail: "",
                                    isNested: true
                                ) {
                                    IconButton(
                                        symbol: "arrow.counterclockwise",
                                        help: AppLocalization.text("恢复默认顺序"),
                                        size: .compact
                                    ) {
                                        resetClipboardAssistantActionOrder(for: kind)
                                    }
                                    .disabled(actions == ClipboardAssistantActionOrder.defaults(for: kind))
                                }
                            }
                            .padding(.leading, 20)
                        }
                    }
                }
            }

            if input.selection == .features {
                settingsGroup("信息与通知") {
                    featureToggle("日历日程", detail: "", symbol: "calendar", keyPath: \.calendarEnabled)
                    rowDivider
                    featureToggle("天气", detail: "", symbol: "cloud.sun.fill", keyPath: \.weatherEnabled)
                    rowDivider
                    featureToggle("邮件", detail: "读取已配置的 Mail.app 账户并提醒新邮件", symbol: "envelope.fill", keyPath: \.mailEnabled)
                    rowDivider
                    featureToggle("侧翼通知", detail: "", symbol: "bell.badge.fill", keyPath: \.sideNoticesEnabled)
                    rowDivider
                    featureToggle("锁屏信息", detail: "", symbol: "lock.display", keyPath: \.lockScreenInfoEnabled)
                    rowDivider
                    featureToggle("专注倒计时", detail: "", symbol: "clock", keyPath: \.focusCountdownIslandEnabled)
                        .disabled(!model.settingsStore.settings.sideNoticesEnabled)
                    rowDivider
                    featureToggle("工具箱提醒", detail: "在收起态提示番茄钟、亮屏和清洁状态", symbol: "bell.fill", keyPath: \.toolboxReminderEnabled)
                        .disabled(!model.settingsStore.settings.toolboxEnabled || !model.settingsStore.settings.sideNoticesEnabled)
                    rowDivider
                    featureToggle(
                        "用户关怀",
                        detail: "温柔提醒休息、喝水和走动",
                        symbol: "heart.fill",
                        keyPath: \.userCareEnabled
                    )
                }

                settingsGroup("AI 与语音") {
                    featureToggle("AI 进度与用量", detail: "汇总桌面端与 CLI 工具的运行状态", symbol: "sparkles", keyPath: \.aiProgressEnabled)
                    rowDivider
                    featureToggle("语音输入", detail: "开启后可通过全局快捷键触发语音输入", symbol: "mic.fill", keyPath: \.voiceInputEnabled)
                }

                settingsGroup("窗口") {
                    featureToggle(
                        "窗口预览",
                        detail: "悬停 Dock 或使用 Command-Tab 时预览窗口；需要辅助功能和屏幕录制权限",
                        symbol: "macwindow.on.rectangle",
                        keyPath: \.windowPreviewsEnabled
                    )
                    rowDivider
                    featureToggle("桌面固定", detail: "", symbol: "pin", keyPath: \.desktopPinsEnabled)
                    rowDivider
                    featureToggle("命令面板", detail: "", symbol: "command", keyPath: \.commandPaletteEnabled)
                }

                settingsGroup("工具与监控") {
                    featureToggle("小工具", detail: "番茄钟、亮屏与屏幕清洁", symbol: "wrench.and.screwdriver.fill", keyPath: \.toolboxEnabled)
                    rowDivider
                    let powerAssertions = model.powerAssertions
                    if !settingsStore.settings.toolboxEnabled, powerAssertions.timedIdleSleepDeadline != nil {
                        settingRow(title: "限时亮屏防休眠", detail: powerAssertions.displayAwakeError ?? "", isNested: true) {
                            Button(AppLocalization.text("取消限时亮屏防休眠")) {
                                Task { await powerAssertions.cancelTimedIdleSleepPrevention() }
                            }
                            .disabled(powerAssertions.isChangingDisplayAwake)
                        }
                        rowDivider
                    }
                    featureToggle("随记", detail: "Markdown 随手记，可发送到系统备忘录", symbol: "note.text", keyPath: \.quickNotesEnabled)
                    rowDivider
                    featureToggle("PDF 工具", detail: "", symbol: "doc.text.fill", keyPath: \.pdfToolsEnabled)
                    rowDivider
                    featureToggle("图片工具", detail: "", symbol: "photo.stack.fill", keyPath: \.imageToolsEnabled)
                    rowDivider
                    featureToggle("音频工具", detail: "", symbol: "waveform.circle.fill", keyPath: \.audioToolsEnabled)
                    rowDivider
                    featureToggle("系统状态与清理", detail: "监控系统资源与电池，并安全清理缓存和日志", symbol: "gauge.with.dots.needle.67percent", keyPath: \.systemMonitorEnabled)
                    rowDivider
                    featureToggle("键盘音效", detail: "全局播放键盘音效并记录输入统计", symbol: "keyboard.badge.ellipsis", keyPath: \.keyboardEnabled)
                    rowDivider
                    featureToggle("合盖动画", detail: "合上兼容 MacBook 屏幕时显示景深过渡动画", symbol: "laptopcomputer.and.iphone", keyPath: \.lidCloseAnimationEnabled)
                    rowDivider
                    lidClosePreviewRow()
                    rowDivider
                    featureToggle("应用音量混音器", detail: "", symbol: "slider.horizontal.3", keyPath: \.volumeMixerEnabled)
                }
            }

            if input.selection == .features {
                settingsGroup("截图与录屏") {
                    featureToggle(
                        AppLocalization.text("启用截图"),
                        detail: "",
                        symbol: "camera.viewfinder",
                        keyPath: \.screenshotEnabled
                    )
                    rowDivider
                    featureToggle("启用录屏", detail: "",
                                  symbol: "record.circle", keyPath: \.screenRecordingEnabled)
                }
            }

            if input.selection == .recording {
                settingsGroup("录屏") {
                    featureToggle("启用录屏", detail: "",
                                  symbol: "record.circle", keyPath: \.screenRecordingEnabled)
                    rowDivider
                    featureToggle("录制 Zisla 灵动岛", detail: "",
                                  symbol: "rectangle.topthird.inset.filled", keyPath: \.screenRecordingIncludesIsland)
                    rowDivider
                    settingRow(symbol: "rectangle.stack", title: "录屏工作室", detail: "") {
                        Button(AppLocalization.text("打开")) { model.presentScreenRecording() }
                    }
                    ForEach(RecordingShortcutAction.allCases) { action in
                        rowDivider
                        settingRow(symbol: "keyboard", title: action.title, detail: "") {
                            HotkeyRecorder(hotkey: Binding(
                                get: { model.settingsStore.settings.screenRecordingHotkey(for: action) },
                                set: { if let value = $0 { updateRecordingHotkey(value, action: action) } }
                            ))
                        }
                    }
                    rowDivider
                    HStack {
                        Spacer()
                        Button(AppLocalization.text("恢复默认快捷键")) {
                            model.settingsStore.settings.screenRecordingHotkeys.removeAll()
                            recordingHotkeyValidationMessage = nil
                        }
                    }
                    .padding(.vertical, 4)
                    if let message = recordingHotkeyValidationMessage ?? currentRecordingHotkeyConflict {
                        rowDivider
                        Label(message, systemImage: "exclamationmark.triangle.fill")
                            .font(.caption).foregroundStyle(Color.zislaWarning)
                    }
                }
            }

            if input.selection == .screenshot {
                settingsGroup("截图") {
                    settingRow(
                        symbol: "camera.fill",
                        title: "截图快捷键",
                        detail: ""
                    ) {
                        HotkeyRecorder(
                            hotkey: Binding(
                                get: { model.settingsStore.settings.screenshotHotkey },
                                set: { newValue in
                                    guard let newValue else { return }
                                    updateScreenshotHotkey(newValue, action: .capture)
                                }
                            )
                        )
                    }
                    rowDivider
                    settingRow(
                        symbol: "rectangle.on.rectangle",
                        title: "长截图",
                        detail: ""
                    ) {
                        HotkeyRecorder(
                            hotkey: Binding(
                                get: { model.settingsStore.settings.screenshotLongHotkey },
                                set: { newValue in
                                    guard let newValue else { return }
                                    updateScreenshotHotkey(newValue, action: .longCapture)
                                }
                            )
                        )
                    }
                    rowDivider
                    featureToggle(
                        AppLocalization.text("显示钉图控制条"),
                        detail: "隐藏后仍支持快捷键、手势和鼠标操作",
                        symbol: "rectangle.bottomhalf.inset.filled",
                        keyPath: \.screenshotPinnedToolbarVisible
                    )
                    rowDivider
                    settingRow(
                        symbol: "cursorarrow.motionlines",
                        title: "鼠标操作",
                        detail: "按住图片拖动位置；拖动四角调整大小",
                        detailLineLimit: 2,
                        isNested: true
                    ) {
                        EmptyView()
                    }
                    rowDivider
                    settingRow(
                        symbol: "hand.draw.fill",
                        title: "触控板手势",
                        detail: "双指捏合缩放；双指上滑增加不透明度，下滑降低不透明度",
                        detailLineLimit: 2,
                        isNested: true
                    ) {
                        EmptyView()
                    }
                    rowDivider
                    featureToggle("允许继续编辑暂存截图",
                                  detail: "开启后，原图和标注保存在本机。删除暂存截图会一并删除。",
                                  symbol: "square.and.pencil", keyPath: \.screenshotEditableStashEnabled)
                    if let message = screenshotHotkeyValidationMessage ?? currentScreenshotHotkeyConflict {
                        rowDivider
                        Label(message, systemImage: "exclamationmark.triangle.fill")
                            .font(.system(size: 10))
                            .foregroundStyle(Color.zislaWarning)
                            .frame(maxWidth: .infinity, minHeight: 34, alignment: .leading)
                    }
                }
                settingsGroup("工具") {
                    settingRow(symbol: "pin.fill", title: "钉图快捷键", detail: "") {
                        HotkeyRecorder(hotkey: Binding(
                            get: { model.settingsStore.settings.screenshotPinHotkey },
                            set: { if let value = $0 { updateScreenshotHotkey(value, action: .pin) } }
                        ))
                    }
                    rowDivider
                    settingRow(symbol: "tray.and.arrow.down", title: "暂存", detail: "") {
                        HotkeyRecorder(hotkey: Binding(
                            get: { model.settingsStore.settings.screenshotStashHotkey },
                            set: { if let value = $0 { updateScreenshotHotkey(value, action: .stash) } }
                        ))
                    }
                    rowDivider
                    ForEach(ScreenshotTool.allCases) { tool in
                        settingRow(
                            symbol: tool.symbol,
                            title: tool.title,
                            detail: ""
                        ) {
                            HotkeyRecorder(
                                hotkey: Binding(
                                    get: { model.settingsStore.settings.screenshotToolHotkeys[tool.rawValue] },
                                    set: { newValue in
                                        guard let newValue else { return }
                                        updateScreenshotHotkey(newValue, action: .tool(tool))
                                    }
                                )
                            )
                        }
                        if tool != ScreenshotTool.allCases.last {
                            rowDivider
                        }
                    }
                    rowDivider
                    settingRow(symbol: "viewfinder", title: "智能框选", detail: "") {
                        HotkeyRecorder(hotkey: Binding(
                            get: { model.settingsStore.settings.screenshotToolHotkeys[ScreenshotHotkeyDefaults.smartRegionID] },
                            set: { if let value = $0 { updateScreenshotHotkey(value, action: .smartRegion) } }
                        ))
                    }
                    rowDivider
                    settingRow(symbol: "rectangle.on.rectangle", title: "长截图", detail: "") {
                        HotkeyRecorder(hotkey: Binding(
                            get: { model.settingsStore.settings.screenshotEditorLongHotkey },
                            set: { if let value = $0 { updateScreenshotHotkey(value, action: .editorLongCapture) } }
                        ))
                    }
                    rowDivider
                    ForEach(ScreenshotEditorWindow.fixedShortcuts, id: \.title) { shortcut in
                        settingRow(symbol: shortcut.symbol, title: shortcut.title, detail: "") {
                            Text(shortcut.displayName)
                                .font(.system(size: 10, design: .monospaced))
                        }
                        if shortcut.title != "重做" { rowDivider }
                    }
                }
            }

            if input.selection == .features {
                settingsGroup("灵动岛与下载展示") {
                    featureToggle("鼠标移入展开", detail: "鼠标进入屏幕顶部感应区时显示", symbol: "cursorarrow.motionlines", keyPath: \.hoverActivationEnabled)
                    rowDivider
                    featureToggle("显示 zisla 图标", detail: "关闭后不影响已启用的监控图标", symbol: "app.badge", keyPath: \.menuBarAppIconEnabled)
                    rowDivider
                    featureToggle(AppLocalization.text("始终置顶"), detail: "收起时保持在其他窗口和菜单栏图标上方", symbol: "rectangle.topthird.inset.filled", keyPath: \.islandCollapsedOnTop)
                    rowDivider
                    featureToggle(AppLocalization.text("提示条进度光效"), detail: AppLocalization.text("在收起态提示条边沿显示播放、下载和自动关闭进度"), symbol: "chart.bar.fill", keyPath: \.collapsedProgressGlowEnabled)
                    rowDivider
                    featureToggle("收起态浮岛", detail: "在刘海和摄像头位置用两侧浮岛显示临时提示、额度和下载进度", symbol: "capsule.lefthalf.filled", keyPath: \.collapsedIslandBubblesEnabled)
                    rowDivider
                    featureToggle("浏览器下载进度", detail: "", symbol: "arrow.down.circle.fill", keyPath: \.browserDownloadIslandEnabled)
                        .disabled(!model.settingsStore.settings.sideNoticesEnabled)
                    rowDivider
                    featureToggle("原生下载进度", detail: "", symbol: "arrow.down.square.fill", keyPath: \.videoDownloadIslandEnabled)
                        .disabled(!model.settingsStore.settings.sideNoticesEnabled)
                    rowDivider
                    featureToggle(AppLocalization.text("静音 Zisla 通知"), detail: "", symbol: "bell.slash.fill", keyPath: \.notificationsMuted)
                }

                settingsGroup("宠物与更新") {
                    featureToggle("宠物", detail: "", symbol: "pawprint.fill", keyPath: \.petEnabled)
                    rowDivider
                    featureToggle(AppLocalization.text("自动检查更新"), detail: "定期检查当前安装包所属的更新通道", symbol: "arrow.triangle.2.circlepath", keyPath: \.updateChecksEnabled)
                    rowDivider
                    featureToggle(AppLocalization.text("自动下载更新"), detail: "发现新版本后下载，并在退出或重启时完成安装", symbol: "arrow.down.circle.fill", keyPath: \.automaticDownloadEnabled)
                        .disabled(!model.settingsStore.settings.updateChecksEnabled)
                }
            }
        }
    }

    private var keyboardSoundContent: some View {
        VStack(alignment: .leading, spacing: 20) {
            settingsGroup("全局音效") {
                settingRow(symbol: "waveform", title: "键盘音色", detail: "") {
                    HStack(spacing: 6) {
                        Picker("", selection: Binding(
                            get: { model.settingsStore.settings.keyboardSelectedProfileID },
                            set: { model.settingsStore.settings.keyboardSelectedProfileID = $0 }
                        )) {
                            ForEach(model.keyboardSound.keyboardProfiles) { profile in
                                Text(profile.name).tag(profile.id)
                            }
                        }
                        .labelsHidden()
                        .settingsGlassMenuPicker()
                        .keepsIntrinsicWidth()

                        IconButton(
                            symbol: "play.fill",
                            help: AppLocalization.text("试听键盘音"),
                            size: .compact
                        ) { model.keyboardSound.preview() }
                            .disabled(!model.settingsStore.settings.keyboardEnabled)
                    }
                    .disabled(!model.settingsStore.settings.keyboardEnabled)
                }
                rowDivider
                settingRow(symbol: "speaker.wave.2", title: "键盘音量", detail: "") {
                    Slider(value: Binding(
                        get: { model.settingsStore.settings.keyboardVolume },
                        set: { model.settingsStore.settings.keyboardVolume = $0 }
                    ), in: 0...1)
                        .frame(width: 150)
                        .disabled(!model.settingsStore.settings.keyboardEnabled)
                }
                rowDivider
                featureToggle("播放键盘回弹音", detail: "", symbol: "arrow.uturn.backward", keyPath: \.keyboardPlaysReleaseSound, isNested: true)
                    .disabled(!model.settingsStore.settings.keyboardEnabled)
                rowDivider
                featureToggle(AppLocalization.text("自然音高变化"), detail: "", symbol: "waveform.path.ecg", keyPath: \.keyboardUsesPitchVariation, isNested: true)
                    .disabled(!model.settingsStore.settings.keyboardEnabled)
            }

            settingsGroup("输入统计") {
                featureToggle("记录本地输入统计", detail: "仅保存字符数、按键次数、应用与时间聚合，不保存输入内容", symbol: "chart.bar.xaxis", keyPath: \.keyboardTypingStatsEnabled)
            }
        }
    }

    private var infoContent: some View {
        VStack(alignment: .leading, spacing: 20) {
            settingsGroup("灵动岛功能顺序") {
                let order = IslandModuleOrder.includingPlugins(model.settingsStore.settings.moduleOrder, enabledPlugins: enabledPluginSections)
                    .filter {
                        ($0 != .agentChat || agentChat.options.enabled)
                            && ($0 != .orbit || orbit.options.enabled)
                            && ($0 != .devPorts || devPorts.isEnabled)
                            && ($0 != .shortcutsPanel || shortcutsPanel.isEnabled)
                            && ($0 != .markdownVault || markdownVault.isEnabled)
                    }
                ForEach(Array(order.enumerated()), id: \.element) { index, module in
                    if index > 0 { rowDivider }
                    reorderSettingRow(
                        symbol: moduleOrderSymbol(for: module),
                        title: module.title
                    ) {
                        draggedModuleOrder = module
                        return NSItemProvider(object: module.rawValue as NSString)
                    }
                    .onDrop(
                        of: ReorderDropDelegate<IslandModuleOrder>.supportedTypes,
                        delegate: ReorderDropDelegate(
                            destination: module,
                            dragging: $draggedModuleOrder,
                            move: moveModuleOrder
                        )
                    )
                }
                rowDivider
                settingRow(
                    title: "恢复默认顺序",
                    detail: ""
                ) {
                    IconButton(
                        symbol: "arrow.counterclockwise",
                        help: AppLocalization.text("恢复默认顺序"),
                        size: .compact
                    ) {
                        model.settingsStore.settings.moduleOrder = IslandModuleOrder.defaultOrder
                    }
                    .disabled(order == IslandModuleOrder.includingPlugins(IslandModuleOrder.defaultOrder, enabledPlugins: enabledPluginSections))
                }
            }

            if supportsCustomIsland {
                settingsGroup("灵动岛模式") {
                    featureToggle("显示应用标识", detail: "", symbol: "app.badge", keyPath: \.islandAppIconEnabled)
                    rowDivider
                    featureToggle(
                        "展示更多信息",
                        detail: "同时展示监控、AI、音乐与状态提示，详细音乐另起一行",
                        symbol: "rectangle.stack",
                        keyPath: \.islandShowMoreInformation
                    )
                }
            }
            settingsGroup("收起态展示优先级") {
                let priorities = Self.compactStatusPriorities(settings: settingsStore.settings,
                                                              hasSystemMonitorIcons: model.islandHasSystemMonitorIcons,
                                                              displayIDs: activityNoticeDisplays.map(\.persistentID))
                ForEach(Array(priorities.enumerated()), id: \.element) { index, priority in
                    if index > 0 { rowDivider }
                    reorderSettingRow(
                        symbol: compactStatusPrioritySymbol(for: priority),
                        title: priority.title
                    ) {
                        draggedCompactStatusPriority = priority
                        return NSItemProvider(object: priority.rawValue as NSString)
                    }
                    .disabled(!model.settingsStore.settings.sideNoticesEnabled)
                    .onDrop(
                        of: ReorderDropDelegate<CompactStatusPriority>.supportedTypes,
                        delegate: ReorderDropDelegate(
                            destination: priority,
                            dragging: $draggedCompactStatusPriority,
                            move: moveCompactStatusPriority(_:to:)
                        )
                    )
                }
                rowDivider
                settingRow(
                    title: "恢复默认顺序",
                    detail: ""
                ) {
                    IconButton(
                        symbol: "arrow.counterclockwise",
                        help: AppLocalization.text("恢复默认顺序"),
                        size: .compact
                    ) {
                        model.settingsStore.settings.compactStatusPriority = CompactStatusPriority.defaultOrder
                    }
                    .disabled(
                        model.settingsStore.settings.compactStatusPriority
                            == CompactStatusPriority.defaultOrder
                    )
                }
                .disabled(!model.settingsStore.settings.sideNoticesEnabled)
            }
        }
    }

    private var dailyBriefingContent: some View {
        DailyBriefingSettingsView(model: model)
            .padding(16)
            .background(
                Color.primary.opacity(colorScheme == .dark ? 0.045 : 0.025),
                in: RoundedRectangle(cornerRadius: 14, style: .continuous)
            )
            .settingsSearchAnchor(SettingsSearchAnchor.group(AppLocalization.string("每日简报", locale: locale)))
    }

    private var notificationsContent: some View {
        VStack(alignment: .leading, spacing: 20) {
            if model.settingsStore.settings.userCareEnabled {
                settingsGroup("用户关怀") {
                    settingRow(
                        symbol: "heart.fill",
                        title: "关怀提醒间隔",
                        detail: "小时 0–99，分、秒 0–59，总时长至少 1 秒"
                    ) {
                        DurationIntervalControl(interval: Binding(
                            get: { model.settingsStore.settings.userCareReminderInterval },
                            set: { model.settingsStore.settings.userCareReminderInterval = $0 }
                        ), identifierPrefix: "user-care")
                    }
                }
            }

            settingsGroup("信息与通知") {
                if model.settingsStore.settings.lockScreenInfoEnabled {
                    LockScreenSettingsView(
                        settingsStore: model.settingsStore,
                        iconColor: { input.selection.iconColor(for: $0) }
                    )
                }
                settingRow(
                    symbol: "timer",
                    title: "活动展示",
                    detail: "播放与 AI 任务的折叠时长"
                ) {
                    Picker(
                        "",
                        selection: Binding(
                            get: { model.settingsStore.settings.activityNoticeDisplayDuration },
                            set: { model.settingsStore.settings.activityNoticeDisplayDuration = $0 }
                        )
                    ) {
                        ForEach(ActivityNoticeDisplayDuration.allCases, id: \.self) { duration in
                            AppLocalizedText(duration.menuTitle).tag(duration)
                        }
                    }
                    .labelsHidden()
                    .settingsGlassMenuPicker()
                    .keepsIntrinsicWidth()
                    .disabled(!model.settingsStore.settings.sideNoticesEnabled)
                }
                rowDivider
                idleIslandVisibilityRow
                settingRow(
                    symbol: "moon.fill",
                    title: "专注模式展示",
                    detail: "开启或切换专注模式时的显示时长"
                ) {
                    Picker(
                        "",
                        selection: Binding(
                            get: { model.settingsStore.settings.focusModeNoticeDisplayDuration },
                            set: { model.settingsStore.settings.focusModeNoticeDisplayDuration = $0 }
                        )
                    ) {
                        ForEach(FocusModeNoticeDisplayDuration.allCases, id: \.self) { duration in
                            AppLocalizedText(duration.menuTitle).tag(duration)
                        }
                    }
                    .labelsHidden()
                    .settingsGlassMenuPicker()
                    .keepsIntrinsicWidth()
                    .disabled(!model.settingsStore.settings.sideNoticesEnabled)
                }
            }

            let displays = activityNoticeDisplays
            if !displays.isEmpty {
                settingsGroup("通知显示器") {
                    ForEach(Array(displays.enumerated()), id: \.element.id) { index, display in
                        if index > 0 { rowDivider }
                        settingRow(
                            symbol: "display",
                            title: display.name,
                            detail: ""
                        ) {
                            Toggle(
                                "",
                                isOn: activityNoticeDisplayBinding(
                                    for: display.id,
                                    in: displays
                                )
                            )
                            .labelsHidden()
                            .toggleStyle(.switch)
                            .disabled(!model.settingsStore.settings.sideNoticesEnabled)
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var idleIslandVisibilityRow: some View {
        let displays = activityNoticeDisplays
        if let detail = Self.idleIslandVisibilityDetail(for: settingsStore.settings, displays: displays, locale: locale) {
            settingRow(symbol: "rectangle.topthird.inset.filled", title: "空闲时显示灵动岛", detail: detail) {
                Toggle(AppLocalization.string("空闲时显示灵动岛", locale: locale), isOn: Binding(
                    get: { settingsStore.settings.showsIdleIsland(displayCount: displays.count) },
                    set: { settingsStore.settings.idleIslandVisible = $0 }
                ))
                .labelsHidden()
                .toggleStyle(.switch)
            }
            rowDivider
        }
    }

    static func idleIslandVisibilityDetail(
        for settings: FeatureSettings, displays: [ActivityNoticeDisplay], locale: Locale
    ) -> String? {
        if displays.count > 1 {
            let affected = displays.filter { settings.supportsHidingIdleIsland(on: $0.persistentID) }
            guard !affected.isEmpty else { return nil }
            if affected.count < displays.count {
                let names = affected.map(\.name).formatted(.list(type: .and).locale(locale))
                return AppLocalization.format("仅在 %@ 生效", locale: locale, [names])
            }
        } else if !settings.supportsHidingIdleIsland {
            return nil
        }
        return AppLocalization.string("仅适用于刘海模式和摄像头位置", locale: locale)
    }

    private var mailContent: some View {
        VStack(alignment: .leading, spacing: 20) {
            settingsGroup("邮件") {
                mailAccountSettings
            }
        }
    }

    private func aiSettingsDisclosure<Content: View>(
        _ title: String,
        symbol: String,
        @ViewBuilder content: @escaping () -> Content
    ) -> some View {
        AISettingsDisclosureRow(
            title: title,
            symbol: symbol,
            color: input.selection.iconColor(for: symbol),
            locale: locale,
            content: content
        )
        .settingsSearchAnchor(SettingsSearchAnchor.group(AppLocalization.string(title, locale: locale)))
        .disabled(!settingsStore.settings.aiProgressEnabled)
    }

    private var aiAccountBalanceSettings: some View {
        let websites = AIAccountBalanceWebsite.selected(for: aiMonitor.availableProviders,
                                                        qoderRegions: Set(AIAccountBalanceQoderRegion.allCases))
        return settingsGroup("AI 进度与用量") {
            aiSettingsDisclosure("活动与用量监控", symbol: "waveform.path.ecg") {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 210), spacing: 20)], alignment: .leading, spacing: 0) {
                    ForEach(AIProvider.allCases.filter { aiMonitor.availableProviders.contains($0) }, id: \.self) { provider in
                        HStack {
                            Text(AIAccountBalanceCatalog.providerName(provider))
                            Spacer(minLength: 12)
                            Toggle(AIAccountBalanceCatalog.providerName(provider), isOn: Binding(
                                get: { settingsStore.settings.aiMonitoredProviders.contains(provider) },
                                set: { enabled in
                                    if enabled {
                                        settingsStore.settings.aiMonitoredProviders.insert(provider)
                                    } else {
                                        settingsStore.settings.aiMonitoredProviders.remove(provider)
                                    }
                                }
                            ))
                            .labelsHidden()
                            .toggleStyle(.switch)
                        }
                        .frame(maxWidth: .infinity, minHeight: 40)
                        .settingsScrollTopRecede()
                    }
                }
            }
            rowDivider
            featureToggle("低额度提醒", detail: "", symbol: "gauge.with.dots.needle.67percent", keyPath: \.aiAccountBalanceNoticeEnabled)
                .disabled(!model.settingsStore.settings.aiProgressEnabled
                    || !model.settingsStore.settings.sideNoticesEnabled)
            rowDivider
            settingRow(symbol: "rectangle.topthird.inset.filled", title: "收起态额度样式", detail: "") {
                Picker("", selection: Binding(
                    get: { model.settingsStore.settings.aiAccountBalanceCompactStyle },
                    set: { model.settingsStore.settings.aiAccountBalanceCompactStyle = $0 }
                )) {
                    ForEach(MediaCompactStyle.allCases, id: \.self) { style in AppLocalizedText(style.title).tag(style) }
                }
                .labelsHidden().settingsGlassMenuPicker().keepsIntrinsicWidth()
            }
            if settingsStore.settings.supportsPersistentAIAccountBalance(on: activityNoticeDisplays.map(\.persistentID)) {
                rowDivider
                featureToggle("常驻额度信息", detail: "", symbol: "pin", keyPath: \.aiAccountBalancePinnedInCustomIsland)
                    .disabled(!model.settingsStore.settings.aiProgressEnabled
                        || !model.settingsStore.settings.sideNoticesEnabled)
            }
            rowDivider
            aiSettingsDisclosure("各供应商额度", symbol: "chart.bar.fill") {
                ForEach(AIProvider.allCases.filter { aiMonitor.availableProviders.contains($0) }, id: \.self) { provider in
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 14) {
                            if provider == .coder || provider == .antigravity || provider == .gemini {
                                Text(AIAccountBalanceCatalog.providerName(provider))
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            } else {
                                AIAccountBalanceProviderStatus(monitor: model.aiMonitor, provider: provider,
                                                               language: model.languageStore.language)
                            }
                            if AIAccountBalanceCatalog.supportsBalanceSelection(provider) {
                                Toggle(AppLocalization.text("监控额度"), isOn: Self.balanceProviderBinding(provider, monitored: true, settings: $settingsStore.settings))
                                    .toggleStyle(.switch).fixedSize()
                                Toggle(AppLocalization.text("展示额度"), isOn: Self.balanceProviderBinding(provider, monitored: false, settings: $settingsStore.settings))
                                    .toggleStyle(.switch).fixedSize()
                            }
                        }
                        .settingsScrollTopRecede()
                        if provider == .coder {
                            Self.qoderRegionRow(settings: $settingsStore.settings, monitor: aiMonitor, language: model.languageStore.language)
                        }
                        if provider == .antigravity {
                            ForEach(AIAccountBalanceAntigravityGroup.allCases, id: \.self) { group in
                                HStack(spacing: 14) {
                                    AIAccountBalanceProviderStatus(monitor: model.aiMonitor, provider: .antigravity,
                                                                   language: model.languageStore.language, antigravityGroup: group)
                                    Toggle(AppLocalization.text("监控额度"), isOn: Self.antigravityGroupBinding(group, monitored: true,
                                                                                                            settings: $settingsStore.settings))
                                        .toggleStyle(.switch).fixedSize()
                                    Toggle(AppLocalization.text("展示额度"), isOn: Self.antigravityGroupBinding(group, monitored: false,
                                                                                                            settings: $settingsStore.settings))
                                        .toggleStyle(.switch).fixedSize()
                                }
                                .padding(.leading, 16)
                                .settingsScrollTopRecede()
                            }
                        }
                        if provider == .gemini {
                            ForEach(AIAccountBalanceGeminiSource.allCases.filter {
                                !$0.isThirdPartyUltraAgent || aiMonitor.availableGeminiSources.contains($0)
                            }, id: \.self) { source in
                                HStack(spacing: 14) {
                                    AIAccountBalanceProviderStatus(monitor: model.aiMonitor, provider: .gemini,
                                                                   language: model.languageStore.language, geminiSource: source)
                                    if source.supportsBalanceQuery {
                                        Toggle(AppLocalization.text("监控额度"), isOn: Self.geminiSourceBinding(source, monitored: true,
                                                                                                            settings: $settingsStore.settings))
                                            .toggleStyle(.switch).fixedSize()
                                        Toggle(AppLocalization.text("展示额度"), isOn: Self.geminiSourceBinding(source, monitored: false,
                                                                                                            settings: $settingsStore.settings))
                                            .toggleStyle(.switch).fixedSize()
                                    }
                                }
                                .padding(.leading, 16)
                                .settingsScrollTopRecede()
                            }
                        }
                    }
                    .font(.system(size: 11)).padding(.vertical, 4)
                }
            }
            if !websites.isEmpty {
                rowDivider
                aiSettingsDisclosure("网站额度凭据", symbol: "key.fill") {
                    AppLocalizedText("打开账户页，在开发者工具的 Network 中复制额度请求的 Cookie 请求头")
                        .font(.system(size: 11)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .topLeading)
                        .settingsScrollTopRecede(anchor: .leading)
                    ForEach(websites) { website in
                        AIAccountBalanceCookieInput(input: model.aiAccountBalanceCookieInputs[website]!, didChange: {
                            model.aiMonitor.refreshAccountBalancesAfterCredentialChange()
                            Task { await aiMonitor.refreshAccountBalanceCredentials() }
                        })
                    }
                }
            }
            rowDivider
            featureToggle("AI 任务结果扫光", detail: "任务成功时绿色、失败时红色渐变光带从左向右扫过一次", symbol: "arrow.right", keyPath: \.aiTaskResultSweepEnabled)
                .disabled(!model.settingsStore.settings.aiProgressEnabled)
            rowDivider
            featureToggle(
                "AI 岛内审批与快捷回复",
                detail: "在灵动岛 AI 任务行允许、拒绝或回复等待中的任务，并通过 zislactl hook 在本机回传；默认关闭，不读取对话正文",
                symbol: "checkmark.message",
                keyPath: \.aiTaskInlineInteractionEnabled
            )
            .disabled(!model.settingsStore.settings.aiProgressEnabled)
            rowDivider
            VStack(alignment: .leading, spacing: 0) {
                settingRow(symbol: "chart.xyaxis.line", title: "用量历史", detail: "") {
                    EmptyView()
                }
                AIUsageHistorySettingsActions(controller: aiUsageHistory, showHistory: aiUsageHistoryPresentation.present)
                    .padding(.leading, 46).padding(.trailing, 4).padding(.bottom, 10)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .settingsSearchAnchor(SettingsSearchAnchor.group(AppLocalization.string("用量历史", locale: locale)))
        }
        .task(id: settingsStore.settings.aiProgressEnabled) {
            if settingsStore.settings.aiProgressEnabled { await aiMonitor.refreshAccountBalanceCredentials() }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            aiMonitor.refreshAvailableProviders()
            if settingsStore.settings.aiProgressEnabled { Task { await aiMonitor.refreshAccountBalanceCredentials() } }
        }
    }

    private func agentChatContent(_ agentChat: AgentChatPlugin) -> some View {
        let models = AgentChatModel.available(in: model.aiAgent.store.state)
        return VStack(alignment: .leading, spacing: 20) {
            settingsGroup("官方插件") {
                settingRow(
                    symbol: agentChat.isOrbit ? IslandModule.orbit.symbol : AgentChatPlugin.symbol,
                    title: agentChat.titleKey,
                    detail: agentChat.isOrbit ? "Bot 和长期记忆保存在本机。" : "对话和归档保存在本机。"
                ) {
                    Toggle(AppLocalization.text("启用"), isOn: Binding(get: { agentChat.options.enabled }, set: { agentChat.options.enabled = $0 }))
                        .toggleStyle(.switch)
                        .labelsHidden()
                }
                Divider()
                settingRow(
                    title: agentChat.isOrbit ? "新建 Bot" : "新建对话",
                    detail: agentChat.isOrbit ? "消息、记忆和工具结果会发送给所选模型。" : "对话和工具结果会发送给所选模型。"
                ) {
                    if !models.isEmpty {
                        Picker(AppLocalization.text("选择 AI 模型"), selection: Binding(get: { agentChat.options.model }, set: { agentChat.options.model = $0 })) {
                            Text(AppLocalization.text("自动")).tag(Optional<AIModelConfigurationReference>.none)
                            if let saved = agentChat.options.model, !models.contains(where: { $0.reference == saved }) {
                                Text(AppLocalization.text("请先选择已配置的 AI 模型")).tag(Optional(saved))
                            }
                            ForEach(models, id: \.reference) { option in
                                Text(verbatim: option.title(locale: locale)).tag(Optional(option.reference))
                            }
                        }
                        .frame(maxWidth: 260)
                        .labelsHidden()
                        .settingsGlassMenuPicker()
                    } else {
                        AppLocalizedText("请先在「设置 → AI」中添加模型。")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                Divider()
                settingRow(
                    symbol: "macwindow",
                    title: "应用快照快捷键",
                    detail: LumaSettingsView.appshotHotkeyDetail(for: agentChat.appshotHotkey)
                ) {
                    HStack(spacing: 4) {
                        HotkeyRecorder(hotkey: Binding(
                            get: { agentChat.appshotHotkey },
                            set: { agentChat.appshotHotkey = $0 }
                        ))
                        if agentChat.appshotHotkey != nil {
                            Button {
                                agentChat.appshotHotkey = nil
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
                            .help(loc("清除快捷键"))
                        }
                    }
                }
                if let issue = agentChat.appshotHotkeyIssue {
                    Text(verbatim: issue)
                        .font(.caption)
                        .foregroundStyle(.orange)
                        .padding(.leading, 46)
                        .padding(.bottom, 8)
                }
            }
            if !agentChat.isOrbit {
                settingsGroup("定时任务") {
                    AgentChatAutomationsView(
                        plugin: agentChat,
                        store: model.aiAgent.store,
                        onSelectChat: nil,
                        onBack: nil
                    )
                }
            }
            if !agentChat.isOrbit && !agentChat.archived.isEmpty {
                settingsGroup("已归档的对话") {
                    ArchivedChats(plugin: agentChat)
                }
            }
        }
    }

    private var aiContent: some View {
        VStack(alignment: .leading, spacing: 20) {
            if settingsStore.settings.aiProgressEnabled { aiAccountBalanceSettings }
            settingsGroup("本地模型", headerAction: {
                AILocalModelServerHeaderActions(state: localModelServerActions)
            }) {
                AIAgentModuleView(
                    model: model,
                    configurationScope: .localModels,
                    localModelServerActions: localModelServerActions
                )
            }
            settingsGroup("远端模型与凭据") {
                AIAgentModuleView(model: model, configurationScope: .remoteModels)
                rowDivider
                AssistantGatewayRow(store: model.aiAgent.store)
                    .padding(.horizontal, 13)
                    .padding(.vertical, 8)
            }
            settingsGroup("CLI 与 Skills") {
                AIAgentModuleView(model: model, configurationScope: .tools)
                    .task {
                        await model.aiAgent.refreshSkills()
                        await model.aiAgent.refreshCLIs()
                    }
            }
        }
    }

    private var voiceContent: some View {
        VStack(alignment: .leading, spacing: 20) {
            IslandOutlinedPicker(
                selection: $input.voicePage,
                options: Array(VoiceSettingsPage.allCases),
                title: { $0.title },
                selectionID: "voice-settings-page-selection",
                fontSize: 11,
                height: 28
            )
            .frame(maxWidth: .infinity)

            switch input.voicePage {
            case .settings:
                voiceSettingsContent
            case .history:
                voiceHistoryContent
            }
        }
    }

    private var voiceSettingsContent: some View {
        VStack(alignment: .leading, spacing: 20) {
            voiceInputGroup

            settingsGroup("语音整理模型") {
                settingRow(
                    symbol: "cpu",
                    title: "使用模型",
                    detail: ""
                ) {
                    Picker(
                        "",
                        selection: Binding(
                            get: { model.selectedVoiceModelConfiguration },
                            set: { model.selectVoiceModelConfiguration($0) }
                        )
                    ) {
                        Text(AppLocalization.text("不使用模型整理")).tag(Optional<AIModelConfigurationReference>.none)
                        ForEach(model.aiAgent.store.state.localModels.filter(\.isEnabled)) { localModel in
                            let reference = AIModelConfigurationReference.local(localModel.id)
                            Text(AppLocalization.text("本地 · %@", model.voiceModelConfigurationTitle(reference)))
                                .fitsMenuItem(maxWidth: 170)
                                .tag(Optional(reference))
                        }
                        ForEach(model.aiAgent.store.state.channels.filter { $0.isEnabled && $0.officialCLI == nil }) { channel in
                            let reference = AIModelConfigurationReference.channel(channel.id)
                            Text(AppLocalization.text("远端 · %@", model.voiceModelConfigurationTitle(reference)))
                                .fitsMenuItem(maxWidth: 170)
                                .tag(Optional(reference))
                        }
                    }
                    .labelsHidden()
                    .settingsGlassMenuPicker()
                    .keepsIntrinsicWidth()
                }
                rowDivider
                settingRow(
                    symbol: "list.number",
                    title: "格式化整理",
                    detail: "将明确列举的事项整理为编号列表"
                ) {
                    Toggle(
                        "",
                        isOn: Binding(
                            get: { model.settingsStore.settings.voiceStructuredFormattingEnabled },
                            set: { model.settingsStore.settings.voiceStructuredFormattingEnabled = $0 }
                        )
                    )
                    .labelsHidden()
                    .toggleStyle(.switch)
                }
                if let configuration = model.selectedVoiceModelConfiguration {
                    rowDivider
                    settingRow(
                        symbol: configuration.source == .channel ? "server.rack" : "desktopcomputer",
                        title: model.voiceModelConfigurationTitle(configuration),
                        detail: model.voiceModelConfigurationDetail(configuration)
                    ) {
                        HStack(spacing: 8) {
                            Text(discoveryStatusText)
                                .font(.system(size: 10))
                                .foregroundStyle(.secondary)
                            Button {
                                model.discoverModels()
                            } label: {
                                if model.voiceModelDiscoveryState.isTesting {
                                    ProgressView().controlSize(.small)
                                } else {
                                    Text(AppLocalization.text("测试连接"))
                                }
                            }
                            .buttonStyle(SettingsTintedButtonStyle())
                            .keepsIntrinsicWidth()
                            .disabled(model.voiceModelDiscoveryState.isTesting)
                        }
                    }
                    if configuration.source == .local,
                       let localModel = model.aiAgent.store.localModel(id: configuration.id) {
                        rowDivider
                        voiceLocalModelRecommendation(localModel.endpoint.kind)
                    }
                    rowDivider
                    VoiceAppStyleSettingsRows(model: model)
                } else {
                    rowDivider
                    settingRow(
                        symbol: "sparkles",
                        title: "尚未选择模型",
                        detail: model.aiAgent.store.state.localModels.filter(\.isEnabled).isEmpty
                            && model.aiAgent.store.state.channels.filter { $0.isEnabled && $0.officialCLI == nil }.isEmpty
                            ? "在上方添加并启用本地或远端模型后即可选择"
                            : "选择后会对语音转写进行整理"
                    ) {
                        EmptyView()
                    }
                }
            }

            VoiceTranslationSettingsView(
                model: model,
                conflictMessage: { hotkey, excluded, actionName in
                    voiceHotkeyConflictMessage(for: hotkey, excluding: excluded, actionName: actionName)
                }
            )

            settingsGroup("本地记录") {
                settingRow(
                    symbol: "externaldrive.fill",
                    title: "保留原始录音",
                    detail: "关闭后，新录音只保留识别文本和 AI 整理文本"
                ) {
                    Toggle(
                        "",
                        isOn: Binding(
                            get: { model.settingsStore.settings.voiceRecordingRetentionEnabled },
                            set: { model.settingsStore.settings.voiceRecordingRetentionEnabled = $0 }
                        )
                    )
                    .labelsHidden()
                    .toggleStyle(.switch)
                }
                rowDivider
                settingRow(
                    symbol: "folder",
                    title: "记录目录",
                    detail: "原始音频和文字记录只保存在本机"
                ) {
                    IconButton(symbol: "folder", help: AppLocalization.text("打开语音记录目录"), size: .compact) {
                        model.openVoiceRecordingsDirectory()
                    }
                }
            }

            settingsGroup("识别词库") {
                ForEach(Array(VoiceLexicon.allCases.enumerated()), id: \.element.id) { index, lexicon in
                    if index > 0 { rowDivider }
                    settingRow(
                        symbol: lexicon.symbol,
                        title: lexicon.title,
                        detail: lexicon.detail
                    ) {
                        Toggle("", isOn: voiceLexiconBinding(for: lexicon))
                            .labelsHidden()
                            .toggleStyle(.switch)
                    }
                }
                rowDivider
                settingRow(
                    symbol: "text.badge.plus",
                    title: "自定义热词",
                    detail: "用于语音识别和语音整理模型"
                ) {
                    HStack(spacing: 6) {
                        TextField(AppLocalization.text("输入热词"), text: $customVoiceHotword)
                            .textFieldStyle(SettingsGlassTextFieldStyle())
                            .frame(width: 150)
                            .onSubmit(addCustomVoiceHotword)
                        Button(AppLocalization.text("添加"), action: addCustomVoiceHotword)
                            .keepsIntrinsicWidth()
                            .disabled(
                                customVoiceHotword.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                            )
                    }
                }
                ForEach(model.settingsStore.settings.voiceCustomHotwords, id: \.self) { hotword in
                    rowDivider
                    settingRow(
                        symbol: "text.badge.checkmark",
                        title: hotword,
                        detail: ""
                    ) {
                        IconButton(symbol: "trash", help: AppLocalization.text("删除%@", hotword), size: .compact) {
                            removeCustomVoiceHotword(hotword)
                        }
                    }
                }
            }
        }
    }

    private func voiceLocalModelRecommendation(_ endpointKind: AIEndpointKind) -> some View {
        HStack(spacing: 6) {
            Text(AppLocalization.text("本机模型建议"))
                .font(.system(size: 10, weight: .medium))

            if let hardware = localVoiceHardware {
                Text(verbatim: "·")
                    .foregroundStyle(.tertiary)
                if hardware.processor == .intel && endpointKind == .openAICompatible {
                    Text(AppLocalization.text("LM Studio 暂不支持 Intel Mac。请改用 Ollama，或手动选择其他可用服务。"))
                        .truncationMode(.tail)
                } else if let recommendation = LocalVoiceModelRecommendation.recommended(for: hardware) {
                    Text(AppLocalization.text(
                        "%@ · %.1f GiB 内存",
                        hardware.processor == .appleSilicon ? "Apple Silicon" : "Intel",
                        Double(hardware.physicalMemoryBytes) / 1_073_741_824
                    ))
                    .truncationMode(.tail)
                    Text(verbatim: "·")
                        .foregroundStyle(.tertiary)
                    Text(AppLocalization.text("建议使用 %@", recommendation.displayName))
                        .foregroundStyle(.primary)
                        .textSelection(.enabled)
                        .truncationMode(.tail)
                } else {
                    Text(AppLocalization.text("硬件信息不可用或内存不足 8 GiB，暂不自动推荐。你仍可手动选择已安装的模型。"))
                        .truncationMode(.tail)
                }
            }
        }
        .lineLimit(1)
        .font(.system(size: 10))
        .foregroundStyle(.secondary)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.leading, 38)
        .padding(.trailing, 14)
        .padding(.vertical, 10)
        .task {
            if localVoiceHardware == nil {
                localVoiceHardware = LocalVoiceHardwareReader.read()
            }
        }
    }

    private var voiceHistoryContent: some View {
        VStack(alignment: .leading, spacing: 20) {
            settingsGroup("语音记录") {
                HStack(spacing: 8) {
                    Text(AppLocalization.text("全部记录仅保存在本机"))
                        .font(.system(size: 9))
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 8)
                    if voiceHistorySelectionMode {
                        IconButton(symbol: "xmark", help: AppLocalization.text("退出选择模式"), size: .compact) {
                            voiceHistorySelectionMode = false
                            selectedVoiceHistoryIDs.removeAll()
                        }
                    } else {
                        IconButton(symbol: "checkmark.circle", help: AppLocalization.text("选择多条记录"), size: .compact) {
                            voiceHistorySelectionMode = true
                            selectedVoiceHistoryIDs.removeAll()
                        }
                        .disabled(model.voiceHistory.entries.isEmpty)
                        IconButton(symbol: "folder", help: AppLocalization.text("打开语音记录目录"), size: .compact) {
                            model.openVoiceRecordingsDirectory()
                        }
                        IconButton(symbol: "trash", help: AppLocalization.text("清空语音记录"), size: .compact) {
                            isVoiceHistoryClearConfirmationPresented = true
                        }
                        .disabled(model.voiceHistory.entries.isEmpty)
                    }
                }
                .padding(.horizontal, 4)
                .frame(minHeight: 42)

                if voiceHistorySelectionMode && !model.voiceHistory.entries.isEmpty {
                    rowDivider
                    HStack(spacing: 8) {
                        Button(selectedVoiceHistoryIDs.count == model.voiceHistory.entries.count ? AppLocalization.text("取消全选") : AppLocalization.text("全选")) {
                            if selectedVoiceHistoryIDs.count == model.voiceHistory.entries.count {
                                selectedVoiceHistoryIDs.removeAll()
                            } else {
                                selectedVoiceHistoryIDs = Set(model.voiceHistory.entries.map(\.id))
                            }
                        }
                        .buttonStyle(SettingsTintedButtonStyle())
                        .controlSize(.small)

                        Spacer(minLength: 8)

                        if !selectedVoiceHistoryIDs.isEmpty {
                            Text(AppLocalization.text("已选 %ld 条", selectedVoiceHistoryIDs.count))
                                .font(.system(size: 9))
                                .foregroundStyle(.secondary)

                            Button(AppLocalization.text("删除选中")) {
                                isVoiceHistoryBatchDeleteConfirmationPresented = true
                            }
                            .buttonStyle(SettingsTintedButtonStyle())
                            .controlSize(.small)
                            .foregroundStyle(.red)
                        }
                    }
                    .padding(.horizontal, 4)
                    .frame(minHeight: 42)
                }

                if model.voiceHistory.entries.isEmpty {
                    rowDivider
                    HStack(spacing: 8) {
                        Image(systemName: "waveform.slash")
                            .foregroundStyle(.secondary)
                        Text(AppLocalization.text("暂无语音记录"))
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, minHeight: 72)
                } else {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(model.voiceHistory.entries) { entry in
                            rowDivider
                            voiceHistoryRow(entry)
                        }
                    }
                }
            }
        }
    }

    private func voiceHistoryRow(_ entry: VoiceHistoryEntry) -> some View {
        HStack(alignment: .top, spacing: 10) {
            if voiceHistorySelectionMode {
                Toggle(entry.createdAt.formatted(date: .abbreviated, time: .shortened), isOn: Binding(
                    get: { selectedVoiceHistoryIDs.contains(entry.id) },
                    set: { selected in
                        if selected { selectedVoiceHistoryIDs.insert(entry.id) }
                        else { selectedVoiceHistoryIDs.remove(entry.id) }
                    }
                ))
                .toggleStyle(GlassCheckboxStyle(iconOnly: true))
                .frame(width: 24, height: 24)
            }

            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    Text(entry.createdAt.formatted(date: .abbreviated, time: .shortened))
                        .font(.system(size: 9, design: .monospaced))
                        .foregroundStyle(.secondary)
                    Text(AppLocalization.text("%@ · %ld 字词", VoiceHistoryFormatting.duration(entry.duration).text, entry.wordCount))
                        .font(.system(size: 9))
                        .foregroundStyle(.tertiary)
                }
                if let processed = entry.processedTranscript {
                    Text(
                        entry.translationTargetLanguage.map { target in
                            AppLocalization.text("直译（%@）：%@", target.nativeDisplayName, processed)
                        } ?? AppLocalization.text("AI 整理：%@", processed)
                    )
                    .font(.system(size: 11, weight: .medium))
                    .lineLimit(2)
                    Text(AppLocalization.text("原始识别：%@", entry.rawTranscript.isEmpty ? "未识别到文字" : entry.rawTranscript))
                        .font(.system(size: 9))
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                } else {
                    Text(entry.rawTranscript.isEmpty ? AppLocalization.text("未识别到文字") : entry.rawTranscript)
                        .font(.system(size: 11, weight: .medium))
                        .lineLimit(3)
                }
            }
            .textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)

            if !voiceHistorySelectionMode {
                HStack(spacing: 4) {
                    if model.voiceHistory.audioURL(for: entry) != nil {
                        IconButton(symbol: "play.fill", help: AppLocalization.text("播放原始录音"), size: .compact) {
                            model.playVoiceRecording(id: entry.id)
                        }
                        IconButton(symbol: "magnifyingglass", help: AppLocalization.text("在 Finder 中显示"), size: .compact) {
                            model.revealVoiceRecording(id: entry.id)
                        }
                    }
                    IconButton(symbol: "trash", help: AppLocalization.text("删除这条语音记录"), size: .compact) {
                        model.removeVoiceRecording(id: entry.id)
                    }
                }
            }
        }
        .padding(.horizontal, 4)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, minHeight: 64)
    }

    private func deleteSelectedVoiceHistoryEntries() {
        guard !selectedVoiceHistoryIDs.isEmpty else { return }
        model.removeVoiceRecordings(ids: selectedVoiceHistoryIDs)
        selectedVoiceHistoryIDs.removeAll()
        voiceHistorySelectionMode = false
    }

    private var discoveryStatusText: String {
        switch model.voiceModelDiscoveryState {
        case .idle: AppLocalization.text("尚未测试连接")
        case .testing: AppLocalization.text("正在连接…")
        case .success(let count): AppLocalization.text("已发现 %ld 个模型", count)
        case .failed(let message): message
        }
    }

    private var voiceInputGroup: some View {
        VStack(alignment: .leading, spacing: 20) {
            settingsGroup("语音输入") {
                if model.settingsStore.settings.voiceInputEnabled {
                    settingRow(
                        symbol: "character.bubble",
                        title: "识别语言",
                        detail: model.settingsStore.settings.voiceInputLanguage?.nativeDisplayName ?? "跟随系统"
                    ) {
                        Picker(
                            "",
                            selection: Binding(
                                get: { model.settingsStore.settings.voiceInputLanguage },
                                set: { model.settingsStore.settings.voiceInputLanguage = $0 }
                            )
                        ) {
                            Text(AppLocalization.text("跟随系统")).tag(Optional<AppLanguage>.none)
                            ForEach([AppLanguage.simplifiedChinese, .traditionalChinese, .english], id: \.self) { language in
                                Text(language.nativeDisplayName).tag(Optional(language))
                            }
                        }
                        .labelsHidden()
                        .settingsGlassMenuPicker()
                        .keepsIntrinsicWidth()
                    }
                    rowDivider
                    settingRow(
                        symbol: "record.circle",
                        title: "录音模式",
                        detail: model.settingsStore.settings.voiceInputMode.detail
                    ) {
                        Picker(
                            "",
                            selection: Binding(
                                get: { model.settingsStore.settings.voiceInputMode },
                                set: { model.settingsStore.settings.voiceInputMode = $0 }
                            )
                        ) {
                            ForEach(VoiceInputMode.allCases, id: \.self) { mode in
                                AppLocalizedText(mode.displayName).tag(mode)
                            }
                        }
                        .labelsHidden()
                        .settingsGlassMenuPicker()
                        .keepsIntrinsicWidth()
                    }
                    if !lipReading.isEnabled { primaryVoiceHotkeyRow }
                    rowDivider
                    settingRow(
                        symbol: "waveform.badge.mic",
                        title: "组合识别",
                        detail: "系统语音识别支持中文和英文。启用 LipSense 后，已下载且语言匹配的模型会辅助所有灵动岛和插件语音输入。未下载模型时，系统语音识别照常工作。"
                    ) {
                        if !lipReading.isEnabled {
                            Button(AppLocalization.text("打开插件")) {
                                selectSettingsSection(.plugins, searchTarget: .row(LipReadingPlugin.titleKey))
                            }
                            .buttonStyle(SettingsTintedButtonStyle())
                            .fixedSize()
                        } else if let language = LipReadingLanguage(locale: lipReading.recognitionLocale),
                                  lipReading.downloadStates[language] == .installed {
                            if AVCaptureDevice.authorizationStatus(for: .video) != .authorized {
                                Button(AppLocalization.text("摄像头权限")) {
                                    selectSettingsSection(
                                        .permissions, searchTarget: .row(OnboardingPermissionID.camera.titleKey)
                                    )
                                }
                                .buttonStyle(SettingsTintedButtonStyle())
                                .fixedSize()
                            } else {
                                AppLocalizedText("已启用")
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundStyle(.secondary)
                                    .fixedSize()
                            }
                        } else {
                            AppLocalizedText("未安装")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(.secondary)
                                .fixedSize()
                        }
                    }
                    if lipReading.isEnabled {
                        ForEach(LipReadingLanguage.allCases, id: \.self) { language in
                            rowDivider
                            lipReadingModelRow(language)
                        }
                        rowDivider
                        settingRow(
                            title: "默认识别方式",
                            detail: "主快捷键默认使用的识别方式",
                            isNested: true
                        ) {
                            Picker(
                                "",
                                selection: Binding(
                                    get: { model.settingsStore.settings.voiceLipReadingDefaultMode },
                                    set: { model.settingsStore.settings.voiceLipReadingDefaultMode = $0 }
                                )
                            ) {
                                ForEach(VoiceInputRecognitionMode.allCases, id: \.self) { mode in
                                    AppLocalizedText(mode.displayName).tag(mode)
                                }
                            }
                            .labelsHidden()
                            .settingsGlassMenuPicker()
                            .keepsIntrinsicWidth()
                        }
                        primaryVoiceHotkeyRow
                        ForEach(VoiceInputRecognitionMode.allCases, id: \.self) { mode in
                            if mode != model.settingsStore.settings.voiceLipReadingDefaultMode {
                                rowDivider
                                optionalVoiceHotkeyRow(mode)
                            }
                        }
                    }
                }
            }
        }
        .onAppear { lipReading.refreshState() }
    }

    private func lipReadingModelRow(_ language: LipReadingLanguage) -> some View {
        let state = lipReading.downloadStates[language] ?? .notInstalled
        let installed = state == .installed
        let failed: Bool = if case .failed = state {
            true
        } else {
            installed && lipReading.updateErrors[language] != nil
        }
        let title = language == .mandarin ? "LipSense（中文）" : "LipSense（英文）"
        let detail = language == .mandarin
            ? "用于中文唇语识别的本地模型和运行时。模型约 1.1 GB，仅限非商业研究使用。"
            : "用于英文唇语识别的 INT8 ONNX 模型与本地运行时，仅在本机运行。"
        return HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                AppLocalizedText(title).font(.system(size: 13, weight: .medium))
                AppLocalizedText(detail)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                if case let .failed(message) = state {
                    Text(AppLocalization.format("下载失败：%@", locale: locale, [message]))
                        .font(.system(size: 11)).foregroundStyle(.red)
                        .fixedSize(horizontal: false, vertical: true)
                } else if let message = lipReading.updateErrors[language] {
                    Text(AppLocalization.format("更新失败：%@", locale: locale, [message]))
                        .font(.system(size: 11)).foregroundStyle(.red)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .layoutPriority(1)
            Spacer(minLength: 12)
            HStack(spacing: 8) {
                UpdateProgressCapsule.modelDownload(
                    progress: state.progress,
                    installed: installed,
                    failed: failed,
                    start: { lipReading.startDownload(language) },
                    update: { lipReading.startUpdate(language) },
                    cancel: { lipReading.cancelDownload(language) }
                )
                .fixedSize()
                if installed {
                    Button(AppLocalization.string("删除", locale: locale), role: .destructive) {
                        lipReading.deleteModel(language)
                    }
                    .fixedSize()
                }
            }
        }
        .padding(.leading, 46)
        .padding(.trailing, 4)
        .frame(maxWidth: .infinity, minHeight: 56)
        .skeuomorphicHoverGroup()
        .settingsScrollTopRecede()
        .settingsSearchAnchor(.row(AppLocalization.string(title, locale: locale)))
    }

    @ViewBuilder
    private var primaryVoiceHotkeyRow: some View {
        rowDivider
        settingRow(
            symbol: "keyboard",
            title: "快捷键",
            detail: model.settingsStore.settings.voiceInputMode == .pushToTalk
                ? "按住说话、松开结束"
                : "按一下开始、再按一下结束",
            isNested: lipReading.isEnabled
        ) {
            HotkeyRecorder(
                hotkey: Binding(
                    get: { model.settingsStore.settings.voiceInputHotkeyPreset },
                    set: { newValue in
                        guard let newValue else { return }
                        updateVoiceHotkey(newValue, keyPath: \.voiceInputHotkeyPreset, actionName: "语音输入")
                    }
                ),
                allowsVoiceChord: true
            )
        }
        if let message = voiceHotkeyValidationMessage {
            Label(message, systemImage: "exclamationmark.triangle.fill")
                .font(.system(size: 10))
                .foregroundStyle(Color.zislaWarning)
                .frame(maxWidth: .infinity, minHeight: 34, alignment: .leading)
        }
    }

    private func optionalVoiceHotkeyRow(_ mode: VoiceInputRecognitionMode) -> some View {
        let title = mode.shortcutTitle
        let detail: String
        let keyPath: WritableKeyPath<FeatureSettings, VoiceInputHotkeyPreset?>
        switch mode {
        case .audioAndLip:
            detail = "按下后同时使用语音与唇读识别"
            keyPath = \.voiceCombinedHotkey
        case .voiceOnly:
            detail = "按下后仅使用麦克风语音识别"
            keyPath = \.voiceAudioOnlyHotkey
        case .lipOnly:
            detail = "按下后仅使用摄像头唇读识别，无需麦克风"
            keyPath = \.voiceLipOnlyHotkey
        }
        return settingRow(title: title, detail: detail, isNested: true) {
            HStack(spacing: 4) {
                HotkeyRecorder(
                    hotkey: Binding(
                        get: { model.settingsStore.settings[keyPath: keyPath] },
                        set: { newValue in
                            guard let newValue else {
                                voiceHotkeyValidationMessage = nil
                                model.settingsStore.settings[keyPath: keyPath] = nil
                                return
                            }
                            if let message = voiceHotkeyConflictMessage(for: newValue, excluding: title, actionName: title) {
                                voiceHotkeyValidationMessage = message
                                return
                            }
                            voiceHotkeyValidationMessage = nil
                            model.settingsStore.settings[keyPath: keyPath] = newValue
                        }
                    ),
                    allowsVoiceChord: true
                )
                if model.settingsStore.settings[keyPath: keyPath] != nil {
                    Button {
                        voiceHotkeyValidationMessage = nil
                        model.settingsStore.settings[keyPath: keyPath] = nil
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .help(loc("清除快捷键"))
                }
            }
        }
    }

    private func updateVoiceHotkey(
        _ newValue: VoiceInputHotkeyPreset,
        keyPath: WritableKeyPath<FeatureSettings, VoiceInputHotkeyPreset>,
        actionName: String
    ) {
        if let message = voiceHotkeyConflictMessage(for: newValue, excluding: actionName, actionName: actionName) {
            voiceHotkeyValidationMessage = message
            return
        }
        voiceHotkeyValidationMessage = nil
        model.settingsStore.settings[keyPath: keyPath] = newValue
    }

    private func voiceHotkeyConflictMessage(
        for newValue: VoiceInputHotkeyPreset,
        excluding currentLabel: String,
        actionName: String
    ) -> String? {
        if let message = recordingConflictMessage(for: newValue, actionName: actionName) {
            return message
        }
        if let conflict = Self.conflictingScreenshotAction(
            forGlobalHotkey: newValue, in: model.settingsStore.settings
        ) {
            return screenshotConflictMessage(actionName: actionName, conflict: conflict)
        }
        if let other = model.settingsStore.settings.activeVoiceInputHotkeys.first(where: {
            $0.label != currentLabel && newValue.conflicts(with: $0.hotkey)
        }) {
            return AppLocalization.text(
                "%@快捷键与%@冲突，未保存",
                AppLocalization.text(actionName),
                AppLocalization.text(other.label)
            )
        }
        return nil
    }

    private var petContent: some View {
        let settings = settingsStore.settings
        let isFixed = settings.petSelectionMode == .fixed
        let id = isFixed ? settings.petID : currentPetID
        let current = petEntries.first { $0.id == id }
            ?? (isFixed ? petEntries.first { $0.id == FeatureSettings.default.petID } : nil)
        return VStack(alignment: .leading, spacing: 20) {
            settingsGroup("宠物") {
                settingRow(symbol: "arrow.triangle.2.circlepath", title: "宠物模式", detail: "") {
                    IslandOutlinedPicker(
                        selection: $settingsStore.settings.petSelectionMode,
                        options: [.fixed, .randomRotation],
                        title: { $0 == .fixed ? "固定宠物" : "随机轮换" },
                        selectionID: "pet-selection-mode",
                        fontSize: 11
                    )
                    .disabled(!settings.petEnabled)
                }
                if !isFixed {
                    rowDivider
                    settingRow(symbol: "timer", title: "切换间隔", detail: "") {
                        Picker(AppLocalization.text("切换间隔"), selection: Binding(
                            get: { settingsStore.settings.petRotationInterval != nil },
                            set: { custom in settingsStore.settings.petRotationInterval = custom ? 3_600 : nil }
                        )) {
                            AppLocalizedText("每天随机").tag(false)
                            AppLocalizedText("自定义").tag(true)
                        }
                        .labelsHidden()
                        .settingsGlassMenuPicker()
                        .keepsIntrinsicWidth()
                    }
                    if let interval = settings.petRotationInterval {
                        DurationIntervalControl(interval: Binding(
                            get: { settingsStore.settings.petRotationInterval ?? interval },
                            set: { settingsStore.settings.petRotationInterval = $0 }
                        ), identifierPrefix: "pet-rotation")
                            .frame(maxWidth: .infinity, alignment: .trailing)
                            .padding(.trailing, 4)
                            .padding(.bottom, 8)
                            .help(AppLocalization.text("小时 0–99，分、秒 0–59，总时长至少 1 秒"))
                    }
                }
                rowDivider
                settingRow(
                    symbol: "arrow.left.and.right",
                    title: "在岛的哪一侧",
                    detail: ""
                ) {
                    Picker(
                        "",
                        selection: Binding(
                            get: { model.settingsStore.settings.petSide },
                            set: { model.settingsStore.settings.petSide = $0 }
                        )
                    ) {
                        Text(AppLocalization.text("左侧")).tag(PetSide.left)
                        Text(AppLocalization.text("右侧")).tag(PetSide.right)
                    }
                    .labelsHidden()
                    .settingsGlassMenuPicker()
                    .keepsIntrinsicWidth()
                    .disabled(!model.settingsStore.settings.petEnabled)
                }
                rowDivider
                settingRow(symbol: "shippingbox.fill", title: "当前宠物", detail: "") {
                    if let current {
                        Text(petDisplayLabel(current)).lineLimit(1)
                    }
                }
                PetSelectionView(
                    entries: petEntries, settings: $settingsStore.settings,
                    currentID: current?.id, displayLabel: petDisplayLabel,
                    onImport: choosePetMedia,
                    onRemove: { entry in
                        petRemovalError = nil
                        petPendingRemoval = entry
                    }
                )
                if let petRemovalError {
                    Text(AppLocalization.text("操作失败：%@", petRemovalError))
                        .font(.caption)
                        .foregroundStyle(Color.zislaError)
                        .textSelection(.enabled)
                }
            }
        }
        .onAppear { petEntries = PetLibrary.entries() }
        .onReceive(petController.$currentPetID) { currentPetID = $0 }
        .onReceive(NotificationCenter.default.publisher(for: .petLibraryDidChange)) { _ in
            petEntries = PetLibrary.entries()
        }
        .alert(
            petPendingRemoval.map { AppLocalization.text("删除“%@”？", $0.manifest.displayName) } ?? "",
            isPresented: Binding(get: { petPendingRemoval != nil }, set: { if !$0 { petPendingRemoval = nil } }),
            presenting: petPendingRemoval
        ) { entry in
            Button(AppLocalization.text("取消"), role: .cancel) {}
            Button(AppLocalization.text("移除"), role: .destructive) {
                do {
                    try Self.removePet(id: entry.id, settings: &settingsStore.settings)
                    NotificationCenter.default.post(name: .petLibraryDidChange, object: nil)
                } catch {
                    petRemovalError = error.localizedDescription
                }
            }
        }
    }

    static func removePet(
        id: String,
        settings: inout FeatureSettings,
        userPetsDirectory: URL = PetLibrary.userPetsDirectory,
        fileManager: FileManager = .default
    ) throws {
        try PetLibrary.removeImportedPet(id: id, userPetsDirectory: userPetsDirectory, fileManager: fileManager)
        if settings.petID == id { settings.petID = FeatureSettings.default.petID }
        settings.petRandomPool?.remove(id)
    }

    private func choosePetMedia() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [.image, .movie]
        panel.prompt = AppLocalization.text("选择文件")
        WindowPlacement.prepareModal(panel, on: WindowPlacement.screenUnderMouse())
        guard panel.runModal() == .OK, let url = panel.url else { return }
        petImportSource = PetImportSource(url: url)
    }

    private func systemMonitorMenuBarBinding(
        for metric: SystemMonitorMenuBarMetric
    ) -> Binding<Bool> {
        Binding(
            get: { model.settingsStore.settings.systemMonitorMenuBarMetrics.contains(metric) },
            set: { enabled in
                var selection = model.settingsStore.settings.systemMonitorMenuBarMetrics
                if enabled {
                    selection.insert(metric)
                } else {
                    selection.remove(metric)
                }
                model.settingsStore.settings.systemMonitorMenuBarMetrics = selection
            }
        )
    }

    private func voiceLexiconBinding(for lexicon: VoiceLexicon) -> Binding<Bool> {
        Binding(
            get: { model.settingsStore.settings.voiceEnabledLexicons.contains(lexicon) },
            set: { enabled in
                var selection = model.settingsStore.settings.voiceEnabledLexicons
                if enabled {
                    selection.insert(lexicon)
                } else {
                    selection.remove(lexicon)
                }
                model.settingsStore.settings.voiceEnabledLexicons = selection
            }
        )
    }

    private func addCustomVoiceHotword() {
        let newHotword = customVoiceHotword.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !newHotword.isEmpty else { return }
        let updated = VoiceLexicon.normalizedCustomTerms(
            model.settingsStore.settings.voiceCustomHotwords + [newHotword]
        )
        customVoiceHotword = ""
        guard updated != model.settingsStore.settings.voiceCustomHotwords else { return }
        model.settingsStore.settings.voiceCustomHotwords = updated
    }

    private func removeCustomVoiceHotword(_ hotword: String) {
        model.settingsStore.settings.voiceCustomHotwords.removeAll { $0 == hotword }
    }

    private func petDisplayLabel(_ entry: PetLibrary.Entry) -> String {
        switch entry.origin {
        case .builtin: AppLocalization.text(entry.manifest.displayName)
        case .imported: AppLocalization.text("%@（已导入）", entry.manifest.displayName)
        }
    }

    private var activityNoticeDisplays: [ActivityNoticeDisplay] {
        Self.activityNoticeDisplays(on: activityNoticeScreens, locale: locale)
    }

    private var supportsCustomIsland: Bool {
        settingsStore.settings.supportsStatusIconsInIsland(on: activityNoticeDisplays.map(\.persistentID))
    }

    static func activityNoticeDisplays(on screens: [NSScreen], locale: Locale) -> [ActivityNoticeDisplay] {
        let displays = screens.enumerated().compactMap { index, screen -> ActivityNoticeDisplay? in
            let key = NSDeviceDescriptionKey("NSScreenNumber")
            guard let number = screen.deviceDescription[key] as? NSNumber else { return nil }
            let name = screen.localizedName.isEmpty
                ? AppLocalization.format("显示器 %ld", locale: locale, [index + 1]) : screen.localizedName
            return ActivityNoticeDisplay(id: number.uint32Value, name: name,
                                         persistentID: ScreenSnapshot.persistentID(for: number.uint32Value))
        }
        return displays.count > 1 ? displays : []
    }

    private func activityNoticeDisplayBinding(
        for displayID: UInt32,
        in displays: [ActivityNoticeDisplay]
    ) -> Binding<Bool> {
        let connectedDisplayIDs = Set(displays.map(\.id))
        return Binding(
            get: {
                let selected = model.settingsStore.settings.activityNoticeDisplayIDs
                    .intersection(connectedDisplayIDs)
                return selected.isEmpty || selected.contains(displayID)
            },
            set: { enabled in
                var selected = model.settingsStore.settings.activityNoticeDisplayIDs
                    .intersection(connectedDisplayIDs)
                if selected.isEmpty { selected = connectedDisplayIDs }
                if enabled {
                    selected.insert(displayID)
                } else if selected.count > 1 {
                    selected.remove(displayID)
                }
                model.settingsStore.settings.activityNoticeDisplayIDs =
                    selected == connectedDisplayIDs ? [] : selected
            }
        )
    }

    private func islandDisplayBinding(for display: ActivityNoticeDisplay) -> Binding<IslandDisplaySettings> {
        Binding(
            get: { settingsStore.settings.islandDisplaySettings(for: display.persistentID) },
            set: { settingsStore.settings.islandDisplaySettings[display.persistentID] = $0 }
        )
    }

    private var islandDisplaySettingsContent: some View {
        settingsGroup("显示器模式") {
            ForEach(activityNoticeDisplays) { display in
                let binding = islandDisplayBinding(for: display)
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 12) {
                        Text(display.name)
                            .font(.system(size: 13, weight: .medium))
                            .lineLimit(2)
                        Spacer(minLength: 8)
                        Picker(AppLocalization.string("显示器模式", locale: locale), selection: binding.mode) {
                            AppLocalizedText("灵动岛模式").tag(IslandDisplayMode.pill)
                            AppLocalizedText("刘海模式").tag(IslandDisplayMode.notch)
                            AppLocalizedText("在该屏幕不显示").tag(IslandDisplayMode.hidden)
                        }
                        .labelsHidden()
                        .settingsGlassMenuPicker()
                        .accessibilityLabel(display.name)
                    }
                    if binding.wrappedValue.mode == .pill {
                        HStack(spacing: 8) {
                            AppLocalizedText("灵动岛位置")
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                            Spacer(minLength: 8)
                            Picker(AppLocalization.string("灵动岛位置", locale: locale), selection: Binding(
                                get: { binding.wrappedValue.placement.mode },
                                set: { mode in
                                    if let placement = binding.wrappedValue.placement(for: mode) {
                                        binding.wrappedValue.placement = placement
                                    } else {
                                        model.onChooseIslandPlacement?(display.id)
                                    }
                                }
                            )) {
                                AppLocalizedText("摄像头位置").tag(IslandPlacementMode.camera)
                                AppLocalizedText("其他位置").tag(IslandPlacementMode.custom)
                            }
                            .labelsHidden()
                            .settingsGlassMenuPicker()
                            .accessibilityLabel(Text(display.name) + Text(" ") + Text(AppLocalization.string("灵动岛位置", locale: locale)))
                            if binding.wrappedValue.placement.mode == .custom {
                                Button(AppLocalization.text("调整位置")) { model.onChooseIslandPlacement?(display.id) }
                            }
                        }
                    }
                    if binding.wrappedValue.mode != .hidden {
                        HStack(spacing: 8) {
                            AppLocalizedText("灵动岛收起材质")
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                            Spacer(minLength: 8)
                            IslandNotchBackgroundPicker(selection: Binding(
                                get: { binding.wrappedValue.notchBackground ?? settingsStore.settings.islandNotchBackground },
                                set: { binding.wrappedValue.notchBackground = $0 }
                            ))
                            .accessibilityLabel(Text(display.name) + Text(" ") + Text(AppLocalization.string("灵动岛收起材质", locale: locale)))
                        }
                    }
                }
                .padding(.horizontal, 4)
                .padding(.vertical, 8)
                if display.id != activityNoticeDisplays.last?.id { rowDivider }
            }
        }
    }

    enum ScreenshotHotkeyAction: Equatable {
        case capture
        case pin
        case longCapture
        case stash
        case editorLongCapture
        case smartRegion
        case tool(ScreenshotTool)

        var isGlobal: Bool { self == .capture || self == .longCapture }

        var name: String {
            switch self {
            case .capture: "截图"
            case .pin: "钉图"
            case .longCapture: "长截图"
            case .stash: "暂存"
            case .editorLongCapture: "长截图"
            case .smartRegion: "智能框选"
            case .tool(let tool): tool.title
            }
        }
    }

    static func screenshotHotkeys(in settings: FeatureSettings) -> [(ScreenshotHotkeyAction, VoiceInputHotkeyPreset)] {
        [
            (.capture, settings.screenshotHotkey),
            (.pin, settings.screenshotPinHotkey),
            (.longCapture, settings.screenshotLongHotkey),
            (.stash, settings.screenshotStashHotkey),
            (.editorLongCapture, settings.screenshotEditorLongHotkey),
        ] + ScreenshotTool.allCases.compactMap { tool in
            settings.screenshotToolHotkeys[tool.rawValue].map { (.tool(tool), $0) }
        } + (settings.screenshotToolHotkeys[ScreenshotHotkeyDefaults.smartRegionID].map { [(.smartRegion, $0)] } ?? [])
    }

    static func conflictingScreenshotAction(
        for hotkey: VoiceInputHotkeyPreset,
        action: ScreenshotHotkeyAction,
        in settings: FeatureSettings
    ) -> ScreenshotHotkeyAction? {
        screenshotHotkeys(in: settings).first {
            $0.0 != action && $0.0.isGlobal == action.isGlobal && hotkey.conflicts(with: $0.1)
        }?.0
    }

    static func conflictingScreenshotAction(
        forGlobalHotkey hotkey: VoiceInputHotkeyPreset,
        in settings: FeatureSettings
    ) -> ScreenshotHotkeyAction? {
        guard settings.screenshotEnabled else { return nil }
        return screenshotHotkeys(in: settings).first { hotkey.conflicts(with: $0.1) }?.0
    }

    private func screenshotConflictMessage(actionName: String, conflict: ScreenshotHotkeyAction) -> String {
        AppLocalization.text("%@快捷键与%@冲突，未保存",
                             AppLocalization.text(actionName), AppLocalization.text(conflict.name))
    }

    private var currentScreenshotHotkeyConflict: String? {
        let settings = model.settingsStore.settings
        let hotkeys = Self.screenshotHotkeys(in: settings)
        for (index, entry) in hotkeys.enumerated() {
            if let other = hotkeys.dropFirst(index + 1).first(where: {
                entry.0.isGlobal == $0.0.isGlobal && entry.1.conflicts(with: $0.1)
            }) {
                return AppLocalization.text(
                    "%@快捷键与%@冲突，请修改其中一个",
                    AppLocalization.text(entry.0.name),
                    AppLocalization.text(other.0.name)
                )
            }
            if let voiceConflict = settings.activeVoiceInputHotkeys.first(where: { entry.1.conflicts(with: $0.hotkey) }) {
                return AppLocalization.text(
                    "%@快捷键与%@冲突，请修改其中一个",
                    AppLocalization.text(entry.0.name),
                    AppLocalization.text(voiceConflict.label)
                )
            }
            if settings.clipboardAssistantEnabled,
               let assistantHotkey = settings.clipboardAssistantTriggerConfiguration.hotkey,
               entry.1.conflicts(with: assistantHotkey) {
                return AppLocalization.text(
                    "%@快捷键与%@冲突，请修改其中一个",
                    AppLocalization.text(entry.0.name),
                    AppLocalization.text("快速触发快捷键")
                )
            }
        }
        return nil
    }

    private var currentRecordingHotkeyConflict: String? {
        let settings = model.settingsStore.settings
        for action in RecordingShortcutAction.allCases {
            if let conflict = settings.recordingShortcutConflict(for: settings.screenRecordingHotkey(for: action), excluding: action) {
                return AppLocalization.text("%@快捷键与%@冲突，请修改其中一个",
                                            AppLocalization.text(action.title), AppLocalization.text(conflict))
            }
        }
        return nil
    }

    private func updateRecordingHotkey(_ hotkey: VoiceInputHotkeyPreset, action: RecordingShortcutAction) {
        let settings = model.settingsStore.settings
        if let conflict = settings.recordingShortcutConflict(for: hotkey, excluding: action) {
            recordingHotkeyValidationMessage = AppLocalization.text("%@快捷键与%@冲突，未保存",
                                                                    AppLocalization.text(action.title), AppLocalization.text(conflict))
            return
        }
        model.settingsStore.settings.screenRecordingHotkeys[String(action.rawValue)] = hotkey
        recordingHotkeyValidationMessage = nil
    }

    private func recordingConflictMessage(for hotkey: VoiceInputHotkeyPreset, actionName: String) -> String? {
        let settings = model.settingsStore.settings
        guard settings.screenRecordingEnabled,
              let conflict = RecordingShortcutAction.allCases.first(where: { hotkey.conflicts(with: settings.screenRecordingHotkey(for: $0)) }) else { return nil }
        return AppLocalization.text("%@快捷键与%@冲突，未保存",
                                    AppLocalization.text(actionName), AppLocalization.text(conflict.title))
    }

    private func updateScreenshotHotkey(
        _ hotkey: VoiceInputHotkeyPreset,
        action: ScreenshotHotkeyAction
    ) {
        var settings = model.settingsStore.settings
        let actionName = AppLocalization.text(action.name)
        if settings.screenRecordingEnabled,
           let conflict = RecordingShortcutAction.allCases.first(where: { hotkey.conflicts(with: settings.screenRecordingHotkey(for: $0)) }) {
            screenshotHotkeyValidationMessage = AppLocalization.text("%@快捷键与%@冲突，未保存",
                                                                     actionName, AppLocalization.text(conflict.title))
            return
        }
        if let reservedAction = ScreenshotEditorWindow.reservedAction(for: hotkey) {
            screenshotHotkeyValidationMessage = AppLocalization.text(
                "%@快捷键与%@冲突，未保存",
                actionName,
                AppLocalization.text(reservedAction)
            )
            return
        }
        if let conflict = Self.conflictingScreenshotAction(for: hotkey, action: action, in: settings) {
            screenshotHotkeyValidationMessage = AppLocalization.text(
                "%@快捷键与%@冲突，未保存",
                actionName,
                AppLocalization.text(conflict.name)
            )
            return
        }
        if settings.clipboardAssistantEnabled,
           let assistantHotkey = settings.clipboardAssistantTriggerConfiguration.hotkey,
           hotkey.conflicts(with: assistantHotkey) {
            screenshotHotkeyValidationMessage = AppLocalization.text(
                "%@快捷键与%@冲突，未保存",
                actionName,
                AppLocalization.text("快速触发快捷键")
            )
            return
        }
        if let voiceConflict = settings.activeVoiceInputHotkeys.first(where: { hotkey.conflicts(with: $0.hotkey) }) {
            screenshotHotkeyValidationMessage = AppLocalization.text(
                "%@快捷键与%@冲突，未保存", actionName, AppLocalization.text(voiceConflict.label)
            )
            return
        }
        switch action {
        case .capture:
            settings.screenshotHotkey = hotkey
        case .pin:
            settings.screenshotPinHotkey = hotkey
        case .longCapture:
            settings.screenshotLongHotkey = hotkey
        case .stash:
            settings.screenshotStashHotkey = hotkey
        case .editorLongCapture:
            settings.screenshotEditorLongHotkey = hotkey
        case .smartRegion:
            settings.screenshotToolHotkeys[ScreenshotHotkeyDefaults.smartRegionID] = hotkey
        case .tool(let tool):
            settings.screenshotToolHotkeys[tool.rawValue] = hotkey
        }
        screenshotHotkeyValidationMessage = nil
        model.settingsStore.settings = settings
    }

    private var generalContent: some View {
        VStack(alignment: .leading, spacing: 20) {
            settingsGroup("启动") {
                settingRow(
                    symbol: "power.circle.fill",
                    title: "登录时启动",
                    detail: launchAtLogin.statusMessage ?? ""
                ) {
                    Toggle(
                        "",
                        isOn: Binding(
                            get: { launchAtLogin.isEnabled },
                            set: { launchAtLogin.setEnabled($0) }
                        )
                    )
                    .labelsHidden()
                    .toggleStyle(.switch)
                }

                if launchAtLogin.showsOpenLoginItemsButton {
                    rowDivider
                    settingRow(
                        symbol: "gearshape.fill",
                        title: "需要系统批准",
                        detail: "在登录项中允许 zisla 后即可生效"
                    ) {
                        Button(AppLocalization.text("打开登录项…")) {
                            launchAtLogin.openLoginItemsSettings()
                        }
                        .buttonStyle(SettingsTintedButtonStyle())
                        .keepsIntrinsicWidth()
                    }
                }

                if let errorMessage = launchAtLogin.errorMessage {
                    rowDivider
                    HStack(spacing: 8) {
                        Image(systemName: "exclamationmark.triangle.fill")
                        Text(errorMessage)
                            .lineLimit(2)
                    }
                    .font(.system(size: 11))
                    .foregroundStyle(Color.zislaError)
                    .padding(.horizontal, 4)
                    .frame(minHeight: 36, alignment: .leading)
                }

                rowDivider
                settingRow(
                    symbol: "character.bubble",
                    title: "界面语言",
                    detail: ""
                ) {
                    Picker(
                        AppLocalization.string("界面语言", locale: locale),
                        selection: Binding(
                            get: { model.languageStore.language },
                            set: { model.languageStore.language = $0 }
                        )
                    ) {
                        ForEach(AppLanguage.allCases, id: \.self) { language in
                            Text(language.nativeDisplayName).tag(language)
                        }
                    }
                    .labelsHidden()
                    .settingsGlassMenuPicker()
                    .keepsIntrinsicWidth()
                }
            }
            .background {
                LanguageSwitchSceneryOverlay(presentation: languageSwitchPresentation)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            }

            settingsGroup("外观") {
                DraggableGlassSelector(
                    selection: $settingsStore.settings.appearanceMode,
                    options: Array(AppearanceMode.allCases),
                    selectionID: "appearance-mode-selection",
                    trackStyle: .none,
                    cornerRadius: 12,
                    trackInset: 0,
                    spacing: 10,
                    fillsWidth: true,
                    keepsIntrinsicWidth: false,
                    usesLiquidGlass: settingsStore.settings.islandVisualStyle == .transparent,
                    chromaticLensBounds: { $0 },
                    accessibilityLabel: { AppLocalization.string($0.menuTitle, locale: locale) }
                ) { mode, _ in
                    appearanceButton(mode)
                }
                .settingsSearchAnchor(.row(AppLocalization.string("界面外观", locale: locale)))
            }

            settingsGroup("灵动岛样式") {
                if activityNoticeDisplays.isEmpty {
                    settingRow(symbol: "capsule", title: "灵动岛样式", detail: "选择贴边刘海或悬浮药丸") {
                        Picker(AppLocalization.string("灵动岛样式", locale: locale), selection: Binding(
                            get: { settingsStore.settings.islandLayoutStyle },
                            set: { settingsStore.settings.islandLayoutStyle = $0 }
                        )) {
                            AppLocalizedText("刘海模式").tag(IslandLayoutStyle.notch)
                            AppLocalizedText("灵动岛模式").tag(IslandLayoutStyle.pill)
                        }
                        .labelsHidden()
                        .settingsGlassMenuPicker()
                    }
                    if settingsStore.settings.islandLayoutStyle == .pill {
                        rowDivider
                        settingRow(symbol: "viewfinder", title: "灵动岛位置", detail: "摄像头位置居中对齐菜单栏；其他位置可拖动到屏幕四边") {
                            HStack(spacing: 8) {
                                Picker(AppLocalization.string("灵动岛位置", locale: locale), selection: Binding(
                                    get: { settingsStore.settings.islandPlacement.mode },
                                    set: { mode in
                                        if let placement = settingsStore.settings.islandPlacement(for: mode) {
                                            settingsStore.settings.islandPlacement = placement
                                        } else {
                                            model.onChooseIslandPlacement?(nil)
                                        }
                                    }
                                )) {
                                    AppLocalizedText("摄像头位置").tag(IslandPlacementMode.camera)
                                    AppLocalizedText("其他位置").tag(IslandPlacementMode.custom)
                                }
                                .labelsHidden()
                                .settingsGlassMenuPicker()
                                if settingsStore.settings.islandPlacement.mode == .custom {
                                    Button(AppLocalization.text("调整位置")) { model.onChooseIslandPlacement?(nil) }
                                }
                            }
                        }
                    }
                    rowDivider
                }
                settingRow(symbol: "circle.lefthalf.filled", title: "zisla风格", detail: "") {
                    IslandOutlinedPicker(
                        selection: Binding(
                            get: { settingsStore.settings.islandControlStyle },
                            set: { settingsStore.settings.islandControlStyle = $0 }
                        ),
                        options: IslandControlStyle.allCases,
                        title: { AppLocalization.string($0.title, locale: locale) },
                        selectionID: "island-control-style"
                    )
                }
                rowDivider
                settingRow(
                    symbol: "rectangle.on.rectangle.angled",
                    title: "灵动岛展开材质",
                    detail: "",
                    detailLineLimit: nil
                ) {
                    IslandVisualStylePicker(
                        selection: Binding(
                            get: { model.settingsStore.settings.islandVisualStyle },
                            set: { model.settingsStore.settings.islandVisualStyle = $0 }
                        )
                    )
                }
                if activityNoticeDisplays.isEmpty {
                    rowDivider
                    settingRow(
                        symbol: "rectangle.topthird.inset.filled",
                        title: "灵动岛收起材质",
                        detail: ""
                    ) {
                        IslandNotchBackgroundPicker(
                            selection: Binding(
                                get: { model.settingsStore.settings.islandNotchBackground },
                                set: { model.settingsStore.settings.islandNotchBackground = $0 }
                            )
                        )
                    }
                }
                rowDivider
                settingRow(
                    symbol: "sparkles",
                    title: "四季节日城市",
                    detail: "展开灵动岛时在两侧轻柔展示当前季节、节日与界面语言对应地区插画"
                ) {
                    Toggle(
                        AppLocalization.string("四季节日城市", locale: locale),
                        isOn: Binding(
                            get: { settingsStore.settings.islandSceneryEnabled },
                            set: { settingsStore.settings.islandSceneryEnabled = $0 }
                        )
                    )
                    .labelsHidden()
                    .toggleStyle(.switch)
                }
                if settingsStore.settings.islandSceneryEnabled {
                    rowDivider
                    islandSceneryPreviewCard
                        .padding(.vertical, 8)
                }
            }
            if !activityNoticeDisplays.isEmpty {
                islandDisplaySettingsContent
            }
            IslandGestureSettingsSection(settingsStore: settingsStore, section: input.selection)
        }
    }

    private var islandSceneryPreviewCard: some View {
        let snapshot = IslandSceneryDebug.resolve(
            date: Date(),
            currentLanguage: model.languageStore.language,
            override: IslandSceneryDebug.activeOverride
        )
        let artwork = IslandSceneryAssetCatalog.resolveArtwork(for: snapshot)
        let regionKey = IslandSceneryRegion.forLanguage(snapshot.region).title
        let badgeKey = snapshot.festival?.title ?? snapshot.season.title
        return IslandScenerySettingsPreview(
            configuration: IslandSceneryConfiguration(
                snapshot: snapshot,
                artwork: artwork,
                presentation: .settingsPreview
            ),
            regionTitle: AppLocalization.string(regionKey, locale: locale),
            badgeTitle: AppLocalization.string(badgeKey, locale: locale),
            transitTransition: sceneryRegionTransit
        )
    }

    private func triggerSceneryRegionTransit(for language: AppLanguage) {
        sceneryRegionTransitTask?.cancel()
        languageTransitSequence += 1
        guard let artwork = IslandSceneryAssetCatalog.resolveTransit(
            for: language,
            seed: "preview|\(language.rawValue)|\(languageTransitSequence)"
        ) else {
            sceneryRegionTransit = nil
            return
        }
        let duration: TimeInterval = reduceMotion ? 1.2 : 2.4
        let next = IslandSceneryTransitTransition(artwork: artwork, startedAt: Date(), duration: duration)
        sceneryRegionTransit = next
        sceneryRegionTransitTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(Int(duration * 1000)))
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.22)) {
                if sceneryRegionTransit?.id == next.id {
                    sceneryRegionTransit = nil
                }
            }
        }
    }

    private func appearanceButton(_ mode: AppearanceMode) -> some View {
        VStack(spacing: 6) {
            SettingsAppearancePreview(mode: mode)
                .frame(height: SettingsAppearancePreview.previewHeight)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.16), lineWidth: 1)
                }
            AppLocalizedText(mode.menuTitle)
                .font(.system(size: 12, weight: .medium))
                .fitsLines(2)
        }
        .padding(6)
        .frame(maxWidth: .infinity)
        .foregroundStyle(Color.primary)
    }

    private var networkProxyStatusText: String {
        switch networkProxyMonitor.availability {
        case .disabled: "已关闭"
        case .notConfigured: "未配置"
        case .invalid: "链接无效"
        case .checking: "检测中…"
        case .available: "可用"
        case .unavailable: "不可用"
        }
    }

    private var networkProxyStatusDetail: String {
        switch networkProxyMonitor.availability {
        case .disabled: "启用后可检测代理端口"
        case .notConfigured: "填写代理链接后检测端口连通性"
        case .invalid: "支持 http、https、socks5 或 socks5h 链接"
        case .checking: "正在连接代理主机和端口"
        case .available: "代理主机和端口可建立连接"
        case .unavailable: "无法连接代理主机和端口，请检查代理是否运行"
        }
    }

    private var networkProxyStatusSymbol: String {
        switch networkProxyMonitor.availability {
        case .disabled, .notConfigured: "network"
        case .invalid, .unavailable: "exclamationmark.triangle"
        case .checking: "arrow.triangle.2.circlepath"
        case .available: "checkmark.circle"
        }
    }

    private var networkProxyStatusColor: Color {
        switch networkProxyMonitor.availability {
        case .available: Color.zislaSuccess
        case .invalid, .unavailable: Color.zislaError
        case .checking: Color.zislaInfo
        case .disabled, .notConfigured: .secondary
        }
    }

    private func checkNetworkProxy() {
        networkProxyMonitor.check(
            urlString: model.settingsStore.settings.networkProxyURL,
            enabled: model.settingsStore.settings.networkProxyEnabled
        )
    }

    private var saveLocationsContent: some View {
        settingsGroup("默认保存位置", headerAction: {
            Button(AppLocalization.text("恢复默认位置")) {
                model.saveLocations.resetToDefaults()
            }
            .buttonStyle(SettingsTintedButtonStyle())
            .keepsIntrinsicWidth()
            .padding(.trailing, 4)
            .settingsSearchAnchor(.row(AppLocalization.string("恢复默认位置", locale: locale)))
        }) {
            ForEach(SaveLocation.allCases) { location in
                if location != SaveLocation.allCases.first { rowDivider }
                settingRow(
                    symbol: location.symbol,
                    title: location.title,
                    detail: model.saveLocations[location].path(percentEncoded: false),
                    detailLineLimit: 2
                ) {
                    Button(AppLocalization.text("更改保存位置")) {
                        do { try Self.chooseSaveDirectory(location, locations: model.saveLocations) }
                        catch { model.transientMessage = error.localizedDescription }
                    }
                    .buttonStyle(SettingsTintedButtonStyle())
                    .keepsIntrinsicWidth()
                    .accessibilityLabel(AppLocalization.format("更改 %@ 的保存位置", locale: locale,
                                                               [AppLocalization.string(location.title, locale: locale)]))
                }
            }
        }
    }

    private var downloadContent: some View {
        VStack(alignment: .leading, spacing: 20) {
            settingsGroup("组件") {
                managedToolRow(.ytDLP, symbol: "terminal.fill")
                rowDivider
                managedToolRow(.ffmpeg, symbol: "waveform")
                rowDivider
                managedToolRow(.libreOffice, symbol: "doc.richtext")
                rowDivider
                managedToolRow(.libvips, symbol: "photo.stack.fill")
                rowDivider
                managedToolRow(.libavif, symbol: "photo.stack.fill")
            }
        }
        .task {
            await model.managedTools.refreshInstalledVersions()
            // The inline "Update to X" label depends on the latest version; query silently to avoid offline interruptions.
            for tool in ManagedTool.allCases {
                await model.managedTools.checkLatest(tool, quietly: true)
            }
        }
    }

    /// Components follow their declared source so the UI never misrepresents a Homebrew cask as a GitHub binary.
    @ViewBuilder
    private func managedToolRow(_ tool: ManagedTool, symbol: String) -> some View {
        let state = model.managedTools.states[tool] ?? ManagedToolState()
        settingRow(
            symbol: symbol,
            title: tool.displayName,
            detail: managedToolDetail(tool, state: state)
        ) {
            managedToolControl(tool, state: state)
                .help(state.isInstalled ? tool.updateHelp : tool.installHelp)
        }
    }

    private func managedToolControl(_ tool: ManagedTool, state: ManagedToolState) -> some View {
        let phase: UpdateProgressCapsule.Phase
        let title: String
        switch state.phase {
        case .idle:
            phase = state.isInstalled && state.errorMessage == nil ? .completed : .idle
            title = state.isInstalled ? "更新" : "安装"
        case .checking:
            phase = .idle
            title = "检查更新"
        case .downloading(let fraction):
            phase = .working(fraction > 0 ? fraction : nil)
            title = "下载"
        case .installing:
            phase = .working(nil)
            title = state.isInstalled ? "更新" : "安装"
        }
        return UpdateProgressCapsule(
            title: AppLocalization.text(title),
            symbol: state.phase == .checking ? "arrow.clockwise" : "arrow.down",
            phase: phase,
            compact: true,
            action: state.isBusy ? nil : { Task { await model.managedTools.install(tool) } }
        )
        .fixedSize()
    }

    private func managedToolDetail(_ tool: ManagedTool, state: ManagedToolState) -> String {
        if let errorMessage = state.errorMessage { return errorMessage }
        switch state.phase {
        case .checking: return AppLocalization.text("正在查询最新版本…")
        case .downloading(let fraction):
            return fraction > 0
                ? AppLocalization.text("正在下载 %ld%%", Int(fraction * 100))
                : AppLocalization.text("正在下载…")
        case .installing: return AppLocalization.text("正在安装…")
        case .idle: break
        }
        guard let location = state.location else {
            return AppLocalization.text("未安装 · %@ · %@", AppLocalization.text(tool.purpose), tool.installDetail)
        }
        let version = state.installedVersion ?? AppLocalization.text("版本未知")
        if state.hasUpdate, let latest = state.latestVersion {
            return AppLocalization.text("%@ · %@ · 可更新到 %@", version, AppLocalization.text(location.label), latest)
        }
        return "\(version) · \(AppLocalization.text(location.label)) · \(AppLocalization.text(tool.purpose))"
    }

    private var recommendationsContent: some View {
        VStack(alignment: .leading, spacing: 20) {
            settingsGroup("一键管理") {
                HStack(spacing: 8) {
                    Text(AppLocalization.text("%ld 个推荐工具", recommendedTools.count))
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 8)
                    recommendationActionButton(
                        symbol: "arrow.clockwise",
                        help: AppLocalization.text("重新检测推荐工具"),
                        disabled: recommendedToolsAreBusy
                    ) {
                        Task { await refreshRecommendedTools() }
                    }
                    recommendationActionButton(
                        symbol: "arrow.down.circle",
                        help: AppLocalization.text("一键下载所有未安装的推荐工具"),
                        disabled: recommendedToolsAreBusy || missingRecommendedTools.isEmpty
                    ) {
                        pendingRecommendedToolAction = .install
                    }
                    recommendationActionButton(
                        symbol: "arrow.up.circle",
                        help: AppLocalization.text("一键更新所有已安装的推荐工具"),
                        disabled: recommendedToolsAreBusy || installedRecommendedTools.isEmpty
                    ) {
                        pendingRecommendedToolAction = .update
                    }
                }
                .padding(.horizontal, 4)
                .frame(minHeight: 48)
            }

            recommendedToolGroup(
                ManagedToolRecommendationGroup.terminalEfficiency.title,
                tools: recommendedTools(in: .terminalEfficiency)
            )
            recommendedToolGroup(
                ManagedToolRecommendationGroup.networkAndData.title,
                tools: recommendedTools(in: .networkAndData)
            )
            recommendedToolGroup(
                ManagedToolRecommendationGroup.developmentToolchain.title,
                tools: recommendedTools(in: .developmentToolchain)
            )
            recommendedToolGroup(
                ManagedToolRecommendationGroup.utility.title,
                tools: recommendedTools(in: .utility)
            )
            recommendedToolGroup(
                ManagedToolRecommendationGroup.desktopApplication.title,
                tools: recommendedTools(in: .desktopApplication)
            )
        }
        .task { await refreshRecommendedTools() }
    }

    private var recommendedTools: [ManagedTool] {
        ManagedTool.allCases
    }

    private func recommendedTools(in group: ManagedToolRecommendationGroup) -> [ManagedTool] {
        recommendedTools.filter { $0.recommendationGroup == group }
    }

    private var missingRecommendedTools: [ManagedTool] {
        recommendedTools.filter { !(model.managedTools.states[$0]?.isInstalled ?? false) }
    }

    private var installedRecommendedTools: [ManagedTool] {
        recommendedTools.filter { model.managedTools.states[$0]?.isInstalled == true }
    }

    private var recommendedToolsAreBusy: Bool {
        recommendedTools.contains { model.managedTools.states[$0]?.isBusy == true }
    }

    private func recommendedToolGroup(_ title: String, tools: [ManagedTool]) -> some View {
        settingsGroup(title) {
            ForEach(Array(tools.enumerated()), id: \.element.id) { index, tool in
                if index > 0 { rowDivider }
                recommendedToolRow(tool)
            }
        }
    }

    private func recommendedToolRow(_ tool: ManagedTool) -> some View {
        let state = model.managedTools.states[tool] ?? ManagedToolState()
        let detail = managedToolDetail(tool, state: state)
        return settingRow(
            symbol: recommendedToolSymbol(for: tool),
            title: tool.displayName,
            detail: detail,
            detailLineLimit: 2
        ) {
            managedToolControl(tool, state: state)
                .help(state.isInstalled
                    ? AppLocalization.text("更新 %@", tool.displayName)
                    : AppLocalization.text("下载并安装 %@", tool.displayName))
        }
        .help(detail)
    }

    private func recommendationActionButton(
        symbol: String,
        help: String,
        disabled: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
        }
        .buttonStyle(.borderless)
        .disabled(disabled)
        .help(help)
        .accessibilityLabel(help)
    }

    private func recommendedToolSymbol(for tool: ManagedTool) -> String {
        switch tool {
        case .fzf: "line.3.horizontal.decrease.circle"
        case .ripgrep: "magnifyingglass"
        case .lazygit: "arrow.triangle.branch"
        case .neovim: "doc.text"
        case .yazi: "folder.fill"
        case .starship: "text.cursor"
        case .tldr: "book.closed"
        case .jq: "curlybraces.square"
        case .tree: "point.3.connected.trianglepath.dotted"
        case .ytDLP: "arrow.down.circle.fill"
        case .libreOffice: "doc.richtext"
        case .kaku: "terminal.fill"
        case .markdownPreview: "doc.text.magnifyingglass"
        case .keka: "archivebox.fill"
        case .zshell: "terminal.fill"
        case .ccSwitch: "arrow.triangle.2.circlepath"
        case .magpie: "network"
        default:
            switch tool.recommendationGroup {
            case .terminalEfficiency: "terminal"
            case .networkAndData: "network"
            case .developmentToolchain: "hammer"
            case .utility: "wrench.and.screwdriver"
            case .desktopApplication: "macwindow"
            }
        }
    }

    private func refreshRecommendedTools() async {
        await model.managedTools.refreshInstalledVersions()
        for tool in recommendedTools {
            await model.managedTools.checkLatest(tool, quietly: true)
        }
    }

    private func performRecommendedToolAction(_ action: RecommendedToolAction) async {
        let tools = switch action {
        case .install: missingRecommendedTools
        case .update: installedRecommendedTools
        }
        for tool in tools {
            await model.managedTools.install(tool)
        }
    }

    private var recommendedToolActionMessage: String {
        guard let action = pendingRecommendedToolAction else { return "" }
        let itemCount = switch action {
        case .install: missingRecommendedTools.count
        case .update: installedRecommendedTools.count
        }
        return action.message(itemCount: itemCount)
    }

    private var weatherContent: some View {
        VStack(alignment: .leading, spacing: 20) {
            settingsGroup("地点") {
                ForEach(Array(model.weatherLocations.locations.enumerated()), id: \.element.id) {
                    index, location in
                    if index > 0 { rowDivider }
                    if location.kind == .saved {
                        weatherLocationRow(location)
                            .onDrop(
                                of: ReorderDropDelegate<String>.supportedTypes,
                                delegate: ReorderDropDelegate(
                                    destination: location.id,
                                    dragging: $draggedWeatherLocationID
                                ) { sourceID, destinationID in
                                    _ = model.moveWeatherLocation(id: sourceID, to: destinationID)
                                }
                            )
                    } else {
                        weatherLocationRow(location)
                    }
                }

                rowDivider
                weatherSearchRow

                if case .failed(let message) = model.weatherLocationState {
                    rowDivider
                    HStack(spacing: 8) {
                        Image(systemName: "exclamationmark.triangle.fill")
                        Text(message)
                            .lineLimit(2)
                    }
                    .font(.system(size: 9))
                    .foregroundStyle(Color.zislaError)
                    .padding(.horizontal, 4)
                    .frame(minHeight: 36, alignment: .leading)
                }

                rowDivider

                settingRow(
                    symbol: "cloud.sun.fill",
                    title: "天气数据",
                    detail: ""
                ) {
                    Button {
                        model.refreshWeather()
                    } label: {
                        Label(AppLocalization.text("刷新"), systemImage: "arrow.clockwise")
                    }
                    .buttonStyle(SettingsTintedButtonStyle())
                    .keepsIntrinsicWidth()
                }
            }
        }
    }

    private func weatherLocationRow(_ location: WeatherLocation) -> some View {
        settingRow(
            symbol: location.kind == .current ? "location.fill" : "mappin.and.ellipse",
            title: location.displayName,
            detail: weatherLocationDetail(location)
        ) {
            if location.kind == .current, model.weatherLocationState.isBusy {
                ProgressView().controlSize(.small)
            } else if location.kind == .saved {
                HStack(spacing: 2) {
                    Image(systemName: "line.3.horizontal")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.tertiary)
                        .frame(width: 22, height: 22)
                        .contentShape(Rectangle())
                        .onDrag {
                            draggedWeatherLocationID = location.id
                            return NSItemProvider(object: location.id as NSString)
                        }
                        .help(AppLocalization.text("拖动调整 %@ 的展示顺序", location.displayName))

                    Button {
                        model.removeWeatherLocation(id: location.id)
                    } label: {
                        Image(systemName: "trash")
                            .frame(width: 22, height: 22)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                    .help(AppLocalization.text("删除 %@", location.displayName))
                }
            }
        }
    }

    private func weatherLocationDetail(_ location: WeatherLocation) -> String {
        if let snapshot = model.weatherSnapshot(for: location.id) {
            return "\(snapshot.condition.summary) · \(Int(snapshot.temperature.rounded()))°"
        }
        if location.kind == .current { return "默认显示当前所在地" }
        guard let coordinate = location.coordinate else { return "等待刷新" }
        return String(format: "%.2f, %.2f", coordinate.latitude, coordinate.longitude)
    }

    private var updatesContent: some View {
        VStack(alignment: .leading, spacing: 20) {
            settingsGroup("反馈与更新") {
                repositoryLink(
                    "反馈问题",
                    symbol: "exclamationmark.bubble.fill",
                    tint: .secondary,
                    destination: ZislaKitInfo.newIssueURL
                )
                .settingsSearchAnchor(SettingsSearchAnchor.row("settings-search-feedback"))
                .padding(.horizontal, 4)

                HStack(spacing: 8) {
                    repositoryLink(
                        "GitHub",
                        symbol: "chevron.left.forwardslash.chevron.right",
                        tint: .primary,
                        destination: ZislaKitInfo.repositoryURL,
                        brandIconAsset: "github-mark.svg"
                    )
                    repositoryLink(
                        "Gitee",
                        symbol: "g.circle.fill",
                        tint: Color(red: 0.83, green: 0.20, blue: 0.14),
                        destination: ZislaKitInfo.giteeRepositoryURL
                    )
                }
                .padding(.horizontal, 4)
                .padding(.vertical, 8)

                rowDivider
                settingRow(
                    symbol: "arrow.triangle.branch",
                    title: "更新策略",
                    detail: AppLocalization.text(model.settingsStore.settings.updateChannel.detail)
                ) {
                    IslandOutlinedPicker(
                        selection: Binding(
                            get: { model.settingsStore.settings.updateChannel },
                            set: { model.settingsStore.settings.updateChannel = $0 }
                        ),
                        options: Array(UpdateChannel.allCases),
                        title: { $0.menuTitle },
                        selectionID: "update-channel-selection",
                        fontSize: 9,
                        height: SettingsControlMetrics.height(for: .regular)
                    )
                }

                rowDivider
                settingRow(
                    symbol: "checkmark.seal.fill",
                    title: "zisla \(appVersion)",
                    detail: updateStatusText
                ) {
                    updateStatusAccessory
                }
            }

            settingsGroup("更新日志") {
                UpdateHistorySection(
                    store: model.updateHistory,
                    language: model.languageStore.language
                )
                .padding(.vertical, 4)
            }
        }
    }

    private var networkProxyContent: some View {
        settingsGroup("代理设置") {
            settingRow(
                symbol: "network",
                title: "代理链接",
                detail: "用于 AI 额度查询、CLI 安装/更新和媒体下载"
            ) {
                TextField(
                    "http://127.0.0.1:7897",
                    text: Binding(
                        get: { model.settingsStore.settings.networkProxyURL },
                        set: { model.settingsStore.settings.networkProxyURL = $0 }
                    )
                )
                .textFieldStyle(SettingsGlassTextFieldStyle())
                .frame(width: 220)
            }
            rowDivider
            settingRow(
                symbol: "power",
                title: "启用本地代理",
                detail: "关闭后 AI 额度查询、CLI 安装/更新和媒体下载不使用此代理"
            ) {
                Toggle(
                    "",
                    isOn: Binding(
                        get: { model.settingsStore.settings.networkProxyEnabled },
                        set: { model.settingsStore.settings.networkProxyEnabled = $0 }
                    )
                )
                .labelsHidden()
                .toggleStyle(.switch)
            }
            rowDivider
            settingRow(
                symbol: networkProxyStatusSymbol,
                title: "代理状态",
                detail: networkProxyStatusDetail
            ) {
                HStack(spacing: 8) {
                    AppLocalizedText(networkProxyStatusText)
                        .font(.system(size: 10))
                        .foregroundStyle(networkProxyStatusColor)
                        .keepsIntrinsicWidth()
                    IconButton(symbol: "arrow.clockwise", help: AppLocalization.text("重新检测代理"), size: .compact) {
                        checkNetworkProxy()
                    }
                    .disabled(networkProxyMonitor.availability == .checking)
                }
            }
        }
        .onAppear { checkNetworkProxy() }
        .onChange(of: model.settingsStore.settings.networkProxyURL) { _, _ in checkNetworkProxy() }
        .onChange(of: model.settingsStore.settings.networkProxyEnabled) { _, _ in checkNetworkProxy() }
    }

    private var weatherSearchRow: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(SettingsSection.weather.iconColor)
                .frame(width: 24)
            HStack(spacing: 6) {
                TextField(AppLocalization.text("城市、区县或地区"), text: $input.weatherQuery)
                    .textFieldStyle(.plain)
                    .font(.system(size: 11))
                    .focused($searchFieldFocused)
                    .onSubmit { searchWeatherLocation() }
                if !input.weatherQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Button {
                        input.weatherQuery = ""
                        searchFieldFocused = true
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 12))
                            .foregroundStyle(.tertiary)
                    }
                    .buttonStyle(.plain)
                    .help(AppLocalization.text("清除"))
                }
            }
            .padding(.horizontal, 11)
            .frame(height: 28)
            .background { ControlGlassBackground(isCapsule: true) }
            .overlay(
                Capsule()
                    .strokeBorder(
                        searchFieldFocused ? Color.accentColor.opacity(0.6) : Color.clear,
                        lineWidth: searchFieldFocused ? 1 : 0
                    )
            )
            .animation(.easeInOut(duration: 0.15), value: searchFieldFocused)
            Button(action: searchWeatherLocation) {
                Image(systemName: "arrow.right")
                    .font(.system(size: 11, weight: .bold))
                    .frame(width: 20, height: 20)
            }
            .buttonStyle(.plain)
            .frame(width: 36, height: 28)
            .background { ControlGlassBackground(isCapsule: true) }
            .clipShape(Capsule())
            .contentShape(Capsule())
            .help(AppLocalization.text("搜索地区"))
            .disabled(input.weatherQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        .padding(.horizontal, 4)
        .frame(height: 46)
    }

    private var commandPaletteSettings: some View {
        settingsGroup("命令面板") {
            settingRow(symbol: "keyboard", title: "命令面板快捷键",
                       detail: "再次按此快捷键或按 Esc 可关闭命令面板。") {
                HotkeyRecorder(hotkey: Binding(
                    get: { settingsStore.settings.commandPaletteHotkey },
                    set: { candidate in
                        guard let candidate else { return }
                        let configuration = CommandPaletteHotkey(settings: settingsStore.settings, candidate: candidate)
                        if case .available = configuration {
                            settingsStore.settings.commandPaletteHotkey = candidate
                            commandPaletteHotkeyValidationMessage = nil
                        } else {
                            commandPaletteHotkeyValidationMessage = commandPaletteHotkeyMessage(configuration)
                        }
                    }
                ))
            }
            if let message = commandPaletteHotkeyValidationMessage
                ?? commandPaletteHotkeyMessage(CommandPaletteHotkey(settings: settingsStore.settings)) {
                Text(message)
                    .font(.caption)
                    .foregroundStyle(Color(nsColor: .systemOrange))
                    .padding(.leading, 46)
            }
            rowDivider
            featureToggle("Apple 快捷指令", detail: "", symbol: "square.stack",
                          keyPath: \.commandPaletteAppleShortcutsEnabled)
        }
    }

    private func commandPaletteHotkeyMessage(_ configuration: CommandPaletteHotkey) -> String? {
        switch configuration {
        case .invalid:
            AppLocalization.text("请录制包含 ⌘、⌃ 或 ⌥ 的组合键")
        case .conflict(let name):
            AppLocalization.text("%@快捷键与%@冲突，请修改其中一个",
                                 AppLocalization.text("命令面板"), AppLocalization.text(name))
        case .available, .disabled:
            nil
        }
    }

    private var clipboardPasteQueueControls: some View {
        settingsGroup("剪贴板顺序粘贴") {
            ForEach(ClipboardPasteQueueShortcutAction.allCases) { action in
                if action != ClipboardPasteQueueShortcutAction.allCases.first {
                    rowDivider
                }
                clipboardPasteQueueShortcutRow(for: action)
            }
        }
    }

    private func clipboardPasteQueueShortcutRow(for action: ClipboardPasteQueueShortcutAction) -> some View {
        settingRow(symbol: action.symbol, title: action.title, detail: "") {
            HStack(spacing: 4) {
                HotkeyRecorder(hotkey: Binding(
                    get: { settingsStore.settings.clipboardPasteQueueHotkey(for: action) },
                    set: { model.setClipboardPasteQueueHotkey($0, for: action) }
                ))
                if settingsStore.settings.clipboardPasteQueueHotkey(for: action) != nil {
                    Button {
                        model.setClipboardPasteQueueHotkey(nil, for: action)
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .help(loc("清除快捷键"))
                    .accessibilityLabel(loc("清除快捷键"))
                }
            }
        }
    }

    private func featureToggle(
        _ title: String,
        detail: String,
        symbol: String,
        keyPath: WritableKeyPath<FeatureSettings, Bool>,
        isNested: Bool = false
    ) -> some View {
        let jumpDestination = input.selection == .features
            ? Self.featureSettingsDestination(for: keyPath, settings: model.settingsStore.settings)
            : nil
        return settingRow(symbol: symbol, title: title, detail: detail, isNested: isNested) {
            VStack(alignment: .trailing, spacing: 6) {
                Toggle("", isOn: Binding(
                    get: { model.settingsStore.settings[keyPath: keyPath] },
                    set: { model.settingsStore.settings[keyPath: keyPath] = $0 }
                ))
                .labelsHidden()
                .toggleStyle(.switch)
                if let jumpDestination {
                    featureSettingsJumpButton(destination: jumpDestination)
                }
            }
            .padding(.vertical, jumpDestination == nil ? 0 : 8)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.16), value: jumpDestination != nil)
        }
    }

    struct FeatureSettingsDestination: Equatable {
        let section: SettingsSection
        let anchor: SettingsSearchAnchor

        func anchorTitle(locale: Locale) -> String? {
            switch anchor {
            case .row(let key), .group(let key):
                AppLocalization.string(key, locale: locale)
            case .pdfOperation(let operation):
                AppLocalization.string(operation.title, locale: locale)
            case .imageOperation(let operation):
                AppLocalization.string(operation.title, locale: locale)
            case .audioOperation(let operation):
                AppLocalization.string(operation.title, locale: locale)
            }
        }
    }

    static func featureSettingsDestination(
        for keyPath: KeyPath<FeatureSettings, Bool>,
        settings: FeatureSettings
    ) -> FeatureSettingsDestination? {
        guard settings[keyPath: keyPath] else { return nil }
        let destination: FeatureSettingsDestination? = switch keyPath {
        case \.recommendedToolsEnabled, \.recommendedToolsAutomaticUpdatesEnabled:
            settings.recommendedToolsEnabled
                ? FeatureSettingsDestination(section: .recommendations, anchor: .group("一键管理"))
                : nil
        case \.dependencyToolsAutomaticUpdatesEnabled:
            FeatureSettingsDestination(section: .download, anchor: .group("组件"))
        case \.dailyBriefing.enabled:
            FeatureSettingsDestination(section: .dailyBriefing, anchor: .row("导出时间"))
        case \.mediaEnabled:
            FeatureSettingsDestination(section: .workflow, anchor: .row("播放来源"))
        case \.fileShelfEnabled:
            FeatureSettingsDestination(section: .informationOthers, anchor: .group("中转站"))
        case \.downloaderEnabled:
            FeatureSettingsDestination(section: .download, anchor: .row(ManagedTool.ytDLP.displayName))
        case \.clipboardHistoryEnabled:
            FeatureSettingsDestination(section: .scheduledCleanup, anchor: .row("自动删除剪贴板历史"))
        case \.clipboardPasteQueueEnabled:
            FeatureSettingsDestination(section: .informationOthers, anchor: .group("剪贴板顺序粘贴"))
        case \.clipboardAssistantEnabled:
            FeatureSettingsDestination(section: .clipboardAssistant, anchor: .row("快速触发快捷键"))
        case \.weatherEnabled:
            FeatureSettingsDestination(section: .weather, anchor: .group("地点"))
        case \.mailEnabled:
            FeatureSettingsDestination(section: .mail, anchor: .row("新邮件展示"))
        case \.sideNoticesEnabled:
            FeatureSettingsDestination(section: .notifications, anchor: .row("活动展示"))
        case \.lockScreenInfoEnabled:
            FeatureSettingsDestination(section: .notifications, anchor: .row("锁屏文字"))
        case \.userCareEnabled:
            FeatureSettingsDestination(section: .notifications, anchor: .row("关怀提醒间隔"))
        case \.aiProgressEnabled:
            FeatureSettingsDestination(section: .ai, anchor: .group("活动与用量监控"))
        case \.voiceInputEnabled:
            FeatureSettingsDestination(section: .voice, anchor: .row("录音模式"))
        case \.commandPaletteEnabled:
            FeatureSettingsDestination(section: .informationOthers, anchor: .group("命令面板"))
        case \.pdfToolsEnabled:
            FeatureSettingsDestination(section: .pdfTools, anchor: .pdfOperation(.merge))
        case \.imageToolsEnabled:
            FeatureSettingsDestination(section: .imageTools, anchor: .imageOperation(.compress))
        case \.audioToolsEnabled:
            FeatureSettingsDestination(section: .audioTools, anchor: .audioOperation(.convert))
        case \.systemMonitorEnabled:
            FeatureSettingsDestination(section: .scheduledCleanup, anchor: .row("自动清理系统垃圾"))
        case \.automaticPowerModeEnabled:
            settings.systemMonitorEnabled
                ? FeatureSettingsDestination(section: .scheduledCleanup, anchor: .group("电源模式"))
                : nil
        case \.keyboardEnabled:
            FeatureSettingsDestination(section: .keyboardSound, anchor: .row("键盘音色"))
        case \.volumeMixerEnabled:
            FeatureSettingsDestination(section: .systemAV, anchor: .row("应用音量"))
        case \.screenshotEnabled:
            FeatureSettingsDestination(section: .screenshot, anchor: .row("截图快捷键"))
        case \.screenRecordingEnabled:
            FeatureSettingsDestination(section: .recording, anchor: .row("录制 Zisla 灵动岛"))
        case \.petEnabled:
            FeatureSettingsDestination(section: .pet, anchor: .row("宠物模式"))
        case \.updateChecksEnabled, \.automaticDownloadEnabled:
            settings.updateChecksEnabled
                ? FeatureSettingsDestination(section: .updates, anchor: .row("更新策略"))
                : nil
        default:
            nil
        }
        guard let destination, destination.section.isVisible(settings: settings) else { return nil }
        return destination
    }

    private func featureSettingsJumpHelp(for destination: FeatureSettingsDestination) -> String {
        let sectionTitle = AppLocalization.string(destination.section.title, locale: locale)
        guard let anchorTitle = destination.anchorTitle(locale: locale), anchorTitle != sectionTitle else {
            return sectionTitle
        }
        return "\(sectionTitle) › \(anchorTitle)"
    }

    private func featureSettingsJumpButton(destination: FeatureSettingsDestination) -> some View {
        Button {
            selectSettingsSection(destination.section, searchTarget: destination.anchor)
        } label: {
            HStack(spacing: 4) {
                AppLocalizedText("打开设置")
                Image(systemName: "chevron.forward")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
        }
        .buttonStyle(SettingsTintedButtonStyle())
        .controlSize(.small)
        .keepsIntrinsicWidth()
        .help(featureSettingsJumpHelp(for: destination))
    }

    /// Monitoring and displaying quota are independent user choices.
    static func balanceProviderBinding(_ provider: AIProvider, monitored: Bool, settings: Binding<FeatureSettings>) -> Binding<Bool> {
        let path: WritableKeyPath<FeatureSettings, Set<AIProvider>> = monitored
            ? \.aiAccountBalanceMonitoredProviders : \.aiAccountBalanceDisplayedProviders
        return Binding(get: { settings.wrappedValue[keyPath: path].contains(provider) }, set: { enabled in
            if enabled { settings.wrappedValue[keyPath: path].insert(provider) }
            else { settings.wrappedValue[keyPath: path].remove(provider) }
        })
    }

    static func qoderRegionRow(settings: Binding<FeatureSettings>, monitor: AIStateMonitor, language: AppLanguage) -> some View {
        HStack(spacing: 16) {
            ForEach(AIAccountBalanceQoderRegion.allCases, id: \.self) { region in
                let selected = settings.wrappedValue.aiAccountBalanceQoderRegions.contains(region)
                let status = AIAccountBalanceProviderStatus(monitor: monitor, provider: .coder, language: language, qoderRegion: region)
                HStack(spacing: 5) {
                    Toggle(isOn: qoderRegionBinding(region, settings: settings)) {
                        if selected {
                            status
                        } else {
                            AppLocalizedText(region.title)
                        }
                    }
                    .toggleStyle(GlassCheckboxStyle())
                    if selected { status.authorizationButton }
                }
            }
        }
        .fitsSingleLine()
        .padding(.leading, 16)
        .settingsScrollTopRecede(anchor: .leading)
    }

    static func qoderRegionBinding(_ region: AIAccountBalanceQoderRegion, settings: Binding<FeatureSettings>) -> Binding<Bool> {
        Binding(get: { settings.wrappedValue.aiAccountBalanceQoderRegions.contains(region) }, set: { selected in
            if selected { settings.wrappedValue.aiAccountBalanceQoderRegions.insert(region) }
            else { settings.wrappedValue.aiAccountBalanceQoderRegions.remove(region) }
        })
    }

    static func antigravityGroupBinding(_ group: AIAccountBalanceAntigravityGroup, monitored: Bool,
                                        settings: Binding<FeatureSettings>) -> Binding<Bool> {
        let path: WritableKeyPath<FeatureSettings, Set<AIAccountBalanceAntigravityGroup>> = monitored
            ? \.aiAccountBalanceMonitoredAntigravityGroups : \.aiAccountBalanceDisplayedAntigravityGroups
        return Binding(get: { settings.wrappedValue[keyPath: path].contains(group) }, set: { selected in
            if selected { settings.wrappedValue[keyPath: path].insert(group) }
            else { settings.wrappedValue[keyPath: path].remove(group) }
        })
    }

    static func geminiSourceBinding(_ source: AIAccountBalanceGeminiSource, monitored: Bool,
                                    settings: Binding<FeatureSettings>) -> Binding<Bool> {
        let path: WritableKeyPath<FeatureSettings, Set<AIAccountBalanceGeminiSource>> = monitored
            ? \.aiAccountBalanceMonitoredGeminiSources : \.aiAccountBalanceDisplayedGeminiSources
        return Binding(get: { settings.wrappedValue[keyPath: path].contains(source) }, set: { selected in
            if selected { settings.wrappedValue[keyPath: path].insert(source) }
            else { settings.wrappedValue[keyPath: path].remove(source) }
        })
    }

    private func lidClosePreviewRow() -> some View {
        settingRow(title: "预览动画", detail: "", isNested: true) {
            Button {
                NotificationCenter.default.post(name: .lidCloseAnimationPreview, object: nil)
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "play.fill")
                        .font(.system(size: 8, weight: .bold))
                    Text(loc("预览动画"))
                        .font(.system(size: 10, weight: .semibold))
                }
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 10)
            .frame(height: 24)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Color.primary.opacity(colorScheme == .dark ? 0.08 : 0.05))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.5)
            )
            .help(loc("预览动画"))
            .disabled(!model.settingsStore.settings.lidCloseAnimationEnabled)
        }
    }

    // MARK: - Clipboard assistant blacklist

    /// Localized string for dynamic contexts (tooltips, formatted details).
    private func loc(_ key: String) -> String {
        AppLocalization.string(key, language: model.languageStore.language)
    }

    /// Localization key for each recognition kind shown in Settings.
    private func assistantKindTitle(_ kind: ClipboardAssistantKind) -> String {
        switch kind {
        case .url: "链接"
        case .ipAddress: "IP 地址"
        case .filePath: "文件路径"
        case .email: "邮箱"
        case .phone: "电话号码"
        case .color: "颜色值"
        case .math: "算式"
        case .currency: "汇率换算"
        case .conversion: "换算"
        case .dateTime: "日期时间"
        case .address: "地址"
        case .flight: "航班"
        case .train: "火车车次"
        case .tracking: "快递单号"
        case .meeting: "会议日程"
        case .emojiName: "Emoji 名称"
        case .code: "代码"
        case .shellCommand: "Shell 命令"
        case .app: "应用程序"
        case .appCannotOpen: "应用无法打开"
        case .savedContentMatch: "随记与剪贴板匹配"
        case .nonSystemLanguageText: "非 Zisla 全局语言文本"
        case .text: "文本"
        case .image: "图片"
        case .file: "文件"
        }
    }

    @ViewBuilder
    private func savedContentMatchPriorityRow(isEnabled: Bool) -> some View {
        rowDivider
        settingRow(
            symbol: "arrow.up.arrow.down",
            title: "匹配优先级",
            detail: "同时命中随记和剪贴板历史时优先使用哪一项",
            isNested: true
        ) {
            Picker(
                "",
                selection: Binding(
                    get: { model.settingsStore.settings.clipboardAssistantSavedContentPriority },
                    set: { model.settingsStore.settings.clipboardAssistantSavedContentPriority = $0 }
                )
            ) {
                ForEach(ClipboardAssistantSavedContentPriority.allCases, id: \.self) { priority in
                    AppLocalizedText(priority.menuTitle).tag(priority)
                }
            }
            .labelsHidden()
            .settingsGlassMenuPicker()
            .keepsIntrinsicWidth()
            .disabled(!isEnabled)
        }
        .padding(.leading, 20)
    }

    static func applicationOpenFailureMonitoringToggle(
        settings: Binding<FeatureSettings>, onEnable: @escaping () -> Void
    ) -> some View {
        Toggle("", isOn: Binding(
            get: { settings.wrappedValue.applicationOpenFailureMonitoringEnabled },
            set: { enabled in
                settings.wrappedValue.applicationOpenFailureMonitoringEnabled = enabled
                if enabled { onEnable() }
            }
        ))
        .labelsHidden()
        .toggleStyle(.switch)
        .disabled(!settings.wrappedValue.applicationOpenRepairEnabled)
    }

    static func systemNotificationMirroringToggle(
        settings: Binding<FeatureSettings>, onEnable: @escaping () -> Void
    ) -> some View {
        Toggle("", isOn: Binding(
            get: { settings.wrappedValue.systemNotificationMirroringEnabled },
            set: { enabled in
                settings.wrappedValue.systemNotificationMirroringEnabled = enabled
                if enabled { onEnable() }
            }
        ))
        .labelsHidden()
        .toggleStyle(.switch)
        .disabled(!settings.wrappedValue.sideNoticesEnabled)
    }

    /// Instructions keep a usage heading; other single groups inherit their recognition-row title.
    /// The copy callback receives the full localized text even when the row truncates its display.
    static func clipboardAssistantExamples(
        _ groups: [ClipboardAssistantExampleGroup],
        language: AppLanguage,
        onCopy: @escaping (String) -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Divider()
            ForEach(groups) { group in
                VStack(alignment: .leading, spacing: 2) {
                    if groups.count > 1 || !group.instructions.isEmpty {
                        AppLocalizedText(group.title)
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(.secondary)
                    }
                    ForEach(group.instructions, id: \.self) { instruction in
                        AppLocalizedText(instruction)
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.leading, 12)
                    }
                    ForEach(group.localizedExamples(language: language), id: \.self) { example in
                        HStack(spacing: 6) {
                            Text(example)
                                .font(.system(size: 9, design: .monospaced))
                                .foregroundStyle(.secondary)
                                .textSelection(.enabled)
                                .lineLimit(1)
                                .truncationMode(.middle)
                            Spacer(minLength: 0)
                            IconButton(symbol: "doc.on.doc", help: AppLocalization.string("复制", language: language), size: .compact) {
                                onCopy(example)
                            }
                            .accessibilityLabel(AppLocalization.string("复制", language: language))
                        }
                        .padding(.leading, 12)
                    }
                }
            }
        }
        .padding(.leading, 62)
        .padding(.trailing, 4)
        .padding(.vertical, 6)
    }

    private func copySettingsText(_ text: String) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
    }

    struct ClipboardAssistantExampleGroup: Identifiable {
        let title: String
        let examples: [String]
        let instructions: [String]

        init(title: String, examples: [String], instructions: [String] = []) {
            self.title = title
            self.examples = examples
            self.instructions = instructions
        }

        var id: String { title }

        func localizedExamples(language: AppLanguage) -> [String] {
            examples.map { AppLocalization.string($0, language: language) }
        }
    }

    static let clipboardAssistantExampleGroups: [ClipboardAssistantKind: [ClipboardAssistantExampleGroup]] = [
        .appCannotOpen: [
            ClipboardAssistantExampleGroup(
                title: "使用方法",
                examples: [],
                instructions: [
                    "1. 复制无法打开的 .app，或将它拖入中转站；检测到隔离标记时显示提醒。",
                    "2. 确认应用来自可信来源后，点击“解决并打开”，移除隔离标记并尝试打开。",
                    "3. 镜像中的应用须先复制到应用程序或下载文件夹；签名损坏或安全评估拒绝时停止处理。",
                    "4.「系统打不开应用时提醒」默认开启。无法确定应用路径时，请复制 .app 或拖入中转站。",
                ]
            ),
        ],
        .url: [
            ClipboardAssistantExampleGroup(title: "链接", examples: ["https://example.com", "example.com/docs"]),
        ],
        .ipAddress: [
            ClipboardAssistantExampleGroup(title: "IP 地址", examples: ["192.0.2.1", "2001:db8::1"]),
        ],
        .filePath: [
            ClipboardAssistantExampleGroup(title: "文件路径", examples: ["/Applications", "/System/Library"]),
        ],
        .email: [
            ClipboardAssistantExampleGroup(title: "邮箱", examples: ["hello@example.com"]),
        ],
        .phone: [
            ClipboardAssistantExampleGroup(title: "电话号码", examples: ["+1 201 555 0123"]),
        ],
        .color: [
            ClipboardAssistantExampleGroup(title: "颜色值", examples: ["#FF5733", "rgb(255, 87, 51)"]),
        ],
        .math: [
            ClipboardAssistantExampleGroup(title: "算式", examples: ["(2 + 3) * 4", "12 / 3"]),
        ],
        .conversion: [
            ClipboardAssistantExampleGroup(
                title: "单位换算",
                examples: ["10 ft = m", "100 kg = lb", "5 km = mi"]
            ),
            ClipboardAssistantExampleGroup(
                title: "金额换算",
                examples: ["1元 = ?角", "0.1角 = ?分", "1dollar = ?cent"]
            ),
            ClipboardAssistantExampleGroup(
                title: "汇率换算",
                examples: ["100 USD = CNY", "100$ = ¥", "100dollar = CNY"]
            ),
        ],
        .dateTime: [
            ClipboardAssistantExampleGroup(
                title: "日期加减",
                examples: ["2026.10.28+15", "2026.10.28-15", "2026.10.28往后15天", "2026.10.28往前15天"]
            ),
            ClipboardAssistantExampleGroup(
                title: "日期间隔",
                examples: ["2026-09-17 - 2026-10-01", "2026/09/17 - 2026/10/01", "2026.09.17 - 2026.10.01"]
            ),
            ClipboardAssistantExampleGroup(
                title: "跨时区时间",
                examples: [
                    "2026-09-17 09:30 Asia/Shanghai = America/New_York",
                    "09:30 UTC+08:00 = UTC",
                    "2026-09-17 09:30 America/New_York = Europe/London",
                ]
            ),
        ],
        .address: [
            ClipboardAssistantExampleGroup(
                title: "地址",
                examples: ["10 Downing Street, London", "1600 Amphitheatre Parkway, Mountain View"]
            ),
        ],
        .flight: [
            ClipboardAssistantExampleGroup(title: "航班", examples: ["CA1234", "UA123"]),
        ],
        .train: [
            ClipboardAssistantExampleGroup(title: "火车车次", examples: ["G123", "ICE 123"]),
        ],
        .tracking: [
            ClipboardAssistantExampleGroup(title: "快递单号", examples: ["SF1234567890123", "1Z999AA10123456784"]),
        ],
        .meeting: [
            ClipboardAssistantExampleGroup(title: "会议日程", examples: ["会议 2026-11-20 14:30-15:30"]),
        ],
        .emojiName: [
            ClipboardAssistantExampleGroup(title: "Emoji 名称", examples: [":smile:", ":fire:", ":heart:"]),
        ],
        .code: [
            ClipboardAssistantExampleGroup(title: "代码", examples: ["print(\"Hello, world!\")", "const answer = 42;"]),
        ],
        .shellCommand: [
            ClipboardAssistantExampleGroup(title: "Shell 命令", examples: ["pwd", "ls -la", "git status"]),
        ],
        .nonSystemLanguageText: [
            ClipboardAssistantExampleGroup(title: "非 Zisla 全局语言文本", examples: ["Hello! How are you today?"]),
        ],
        .app: [
            ClipboardAssistantExampleGroup(title: "应用程序", examples: ["Safari", "TextEdit"]),
        ],
        .text: [
            ClipboardAssistantExampleGroup(title: "文本", examples: ["这是一段普通文本，可以搜索或保存。"]),
        ],
    ]

    static let clipboardAssistantUsageExamples: [ClipboardAssistantKind: String] = [
        .savedContentMatch: "复制关键词时，检测随记和剪贴板中包含该文字的内容并复制结果",
        .image: "例如：复制截图或浏览器中的图片",
        .file: "例如：在 Finder 中选中文件后按 ⌘C",
    ]

    private struct AssistantBlacklistEntry {
        let bundleIdentifier: String
        let name: String
        let icon: NSImage?
    }

    private var clipboardAssistantHotkeyDetail: String {
        if let hotkey = model.settingsStore.settings.clipboardAssistantTriggerConfiguration.hotkey {
            return hotkey.isModifierOnly
                ? loc("提示可见时连按 %@ 触发主动作").replacingOccurrences(of: "%@", with: hotkey.settingsDisplayName)
                : loc("提示可见时按下 %@ 触发主动作").replacingOccurrences(of: "%@", with: hotkey.settingsDisplayName)
        }
        return loc("未配置；点击右侧录制")
    }

    private var clipboardAssistantDismissHotkeyDetail: String {
        guard let hotkey = model.settingsStore.settings.clipboardAssistantDismissConfiguration.hotkey else {
            return loc("未配置；点击右侧录制")
        }
        return hotkey.isModifierOnly
            ? loc("弹窗可见时连按 %@ 关闭当前弹窗").replacingOccurrences(of: "%@", with: hotkey.settingsDisplayName)
            : loc("弹窗可见时按下 %@ 关闭当前弹窗").replacingOccurrences(of: "%@", with: hotkey.settingsDisplayName)
    }

    static func clipboardAssistantDismissFeedbackKey(
        in settings: FeatureSettings,
        registrationFeedback: String?
    ) -> String? {
        guard settings.clipboardAssistantEnabled,
              let dismissHotkey = settings.clipboardAssistantDismissConfiguration.hotkey else { return nil }
        if let registrationFeedback { return registrationFeedback }
        guard let primaryHotkey = settings.clipboardAssistantTriggerConfiguration.hotkey else { return nil }
        guard dismissHotkey.conflicts(with: primaryHotkey)
            || ClipboardAssistantController.numberedActionHotkeys.contains(where: { dismissHotkey.conflicts(with: $0) })
        else { return nil }
        return "关闭弹窗快捷键与动作快捷键相同，当前优先关闭弹窗"
    }

    /// Warns when the assistant trigger collides with the other global hotkeys.
    private var clipboardAssistantHotkeyConflictMessage: String? {
        guard let hotkey = model.settingsStore.settings.clipboardAssistantTriggerConfiguration.hotkey else {
            return nil
        }
        let settings = model.settingsStore.settings
        let conflicts: [String] = settings.activeVoiceInputHotkeys.compactMap { label, voiceHotkey in
            hotkey.conflicts(with: voiceHotkey) ? loc(label) : nil
        } + (settings.screenshotEnabled
            ? Self.screenshotHotkeys(in: settings).compactMap { action, screenshotHotkey in
                guard hotkey.conflicts(with: screenshotHotkey) else { return nil }
                return loc(action.name)
            }
            : [])
        guard !conflicts.isEmpty else { return nil }
        return loc("快速触发快捷键与%@快捷键冲突，请更换其中一个")
            .replacingOccurrences(of: "%@", with: conflicts.joined(separator: AppLocalization.text("、")))
    }

    private var assistantBlacklistEntries: [AssistantBlacklistEntry] {
        model.settingsStore.settings.clipboardAssistantBlacklist
            .sorted()
            .map { bundleIdentifier in
                AssistantBlacklistEntry(
                    bundleIdentifier: bundleIdentifier,
                    name: Self.appDisplayName(forBundleIdentifier: bundleIdentifier),
                    icon: Self.appIcon(forBundleIdentifier: bundleIdentifier)
                )
            }
    }

    static func appDisplayName(forBundleIdentifier bundleIdentifier: String) -> String {
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleIdentifier),
           let bundle = Bundle(url: url),
           let name = bundle.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String
           ?? bundle.object(forInfoDictionaryKey: kCFBundleNameKey as String) as? String,
           !name.isEmpty {
            return name
        }
        return bundleIdentifier
    }

    static func appIcon(forBundleIdentifier bundleIdentifier: String) -> NSImage? {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleIdentifier) else {
            return nil
        }
        return NSWorkspace.shared.icon(forFile: url.path)
    }

    private func assistantBlacklistRow(_ entry: AssistantBlacklistEntry) -> some View {
        HStack(spacing: 10) {
            Group {
                if let icon = entry.icon {
                    Image(nsImage: icon)
                        .resizable()
                        .scaledToFit()
                } else {
                    Image(systemName: "app")
                        .font(.system(size: 12, weight: .semibold))
                }
            }
            .frame(width: 24, height: 20)
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.name)
                    .font(.system(size: 11, weight: .medium))
                    .fitsSingleLine()
                    .truncationMode(.tail)
                Text(entry.bundleIdentifier)
                    .font(.system(size: 9))
                    .foregroundStyle(.secondary)
                    .fitsSingleLine()
                    .truncationMode(.middle)
            }
            .layoutPriority(1)
            Spacer(minLength: 8)
            Button {
                var blacklist = model.settingsStore.settings.clipboardAssistantBlacklist
                blacklist.remove(entry.bundleIdentifier)
                model.settingsStore.settings.clipboardAssistantBlacklist = blacklist
            } label: {
                Image(systemName: "minus.circle.fill")
                    .foregroundStyle(Color.zislaError.opacity(0.8))
            }
            .buttonStyle(.plain)
            .help(loc("移出黑名单"))
        }
        .padding(.leading, 28)
        .padding(.trailing, 4)
        .frame(maxWidth: .infinity, minHeight: 40)
    }

    private static let applicationsDirectoryURL = URL(
        fileURLWithPath: "/Applications",
        isDirectory: true
    )

    static func isApplicationBundleInApplicationsDirectory(_ url: URL) -> Bool {
        let applicationURL = url.standardizedFileURL.resolvingSymlinksInPath()
        let applicationsPath = applicationsDirectoryURL
            .standardizedFileURL
            .resolvingSymlinksInPath()
            .path
        return applicationURL.pathExtension.lowercased() == "app"
            && applicationURL.path.hasPrefix(applicationsPath + "/")
    }

    private func addApplicationToAssistantBlacklist() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.treatsFilePackagesAsDirectories = false
        panel.allowedContentTypes = [.applicationBundle]
        panel.directoryURL = Self.applicationsDirectoryURL
        panel.prompt = loc("添加")
        WindowPlacement.prepareModal(panel, on: WindowPlacement.screenUnderMouse())

        guard panel.runModal() == .OK,
              let url = panel.url,
              Self.isApplicationBundleInApplicationsDirectory(url),
              let bundleIdentifier = Bundle(url: url)?.bundleIdentifier,
              !bundleIdentifier.isEmpty else {
            return
        }
        var blacklist = model.settingsStore.settings.clipboardAssistantBlacklist
        guard blacklist.insert(bundleIdentifier).inserted else { return }
        model.settingsStore.settings.clipboardAssistantBlacklist = blacklist
    }

    @ViewBuilder
    private var mailAccountSettings: some View {
        settingRow(
            symbol: "rectangle.split.2x1",
            title: "新邮件展示",
            detail: model.settingsStore.settings.mailCompactStyle.detail
        ) {
            Picker(
                "",
                selection: Binding(
                    get: { model.settingsStore.settings.mailCompactStyle },
                    set: { model.settingsStore.settings.mailCompactStyle = $0 }
                )
            ) {
                ForEach(MailCompactStyle.allCases, id: \.self) { style in
                    Text(AppLocalization.text(style.title)).tag(style)
                }
            }
            .labelsHidden()
            .settingsGlassMenuPicker()
            .keepsIntrinsicWidth()
        }
        rowDivider
        mailAppAccountSettings
    }

    @ViewBuilder
    private var mailAppAccountSettings: some View {
        let accounts = model.mail.accounts
        if accounts.isEmpty {
            settingRow(
                symbol: "person.crop.circle.badge.questionmark",
                title: "邮件账户",
                detail: "尚未读取到系统 Mail.app 账户"
            ) {
                Button(AppLocalization.text("刷新")) {
                    Task { await model.refreshMail() }
                }
                .buttonStyle(SettingsTintedButtonStyle())
                .keepsIntrinsicWidth()
            }
        } else {
            ForEach(Array(accounts.enumerated()), id: \.element.id) { index, account in
                if index > 0 { rowDivider }
                settingRow(
                    symbol: "envelope",
                    title: account.displayName,
                    detail: (account.emailAddresses.first ?? account.id) == account.id
                        ? AppLocalization.text("系统 Mail.app 账户") : MailAccount.displayAccountName(account.id)
                ) {
                    Toggle("", isOn: mailAccountBinding(for: account.id, availableAccounts: accounts))
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .disabled(isOnlySelectedMailAccount(account.id))
                }
            }
        }
    }

    private func mailAccountBinding(
        for accountName: String,
        availableAccounts: [MailAccount]
    ) -> Binding<Bool> {
        Binding(
            get: {
                let selected = model.settingsStore.settings.mailAccountNames
                return selected.isEmpty || selected.contains(accountName)
            },
            set: { isEnabled in
                var selected = model.settingsStore.settings.mailAccountNames
                if selected.isEmpty {
                    selected = Set(availableAccounts.map(\.id))
                }
                if isEnabled {
                    selected.insert(accountName)
                } else if selected.count > 1 {
                    selected.remove(accountName)
                }
                model.settingsStore.settings.mailAccountNames = selected
            }
        )
    }

    private func isOnlySelectedMailAccount(_ accountName: String) -> Bool {
        let selected = model.settingsStore.settings.mailAccountNames
        return selected.count == 1 && selected.contains(accountName)
    }

    nonisolated static func compactStatusPriorities(settings: FeatureSettings, hasSystemMonitorIcons: Bool,
                                                    displayIDs: [String]? = nil) -> [CompactStatusPriority] {
        let supportsCustomIsland = displayIDs.map { settings.supportsStatusIconsInIsland(on: $0) }
            ?? settings.supportsStatusIconsInIsland
        return settings.compactStatusPriority.filter {
            $0 != .systemMonitor || (hasSystemMonitorIcons && settings.systemMonitorEnabled
                && supportsCustomIsland && settings.statusIconDestination == .island)
        }
    }

    private func moveCompactStatusPriority(_ priority: CompactStatusPriority, to destination: CompactStatusPriority) {
        var priorities = model.settingsStore.settings.compactStatusPriority
        guard priority != destination,
              let sourceIndex = priorities.firstIndex(of: priority),
              let destinationIndex = priorities.firstIndex(of: destination)
        else { return }
        let item = priorities.remove(at: sourceIndex)
        priorities.insert(item, at: min(destinationIndex, priorities.count))
        model.settingsStore.settings.compactStatusPriority = priorities
    }

    private func moveModuleOrder(_ module: IslandModuleOrder, to destination: IslandModuleOrder) {
        var order = IslandModuleOrder.includingPlugins(model.settingsStore.settings.moduleOrder, enabledPlugins: enabledPluginSections)
        guard module != destination,
              let sourceIndex = order.firstIndex(of: module),
              let destinationIndex = order.firstIndex(of: destination)
        else { return }
        let item = order.remove(at: sourceIndex)
        order.insert(item, at: min(destinationIndex, order.count))
        model.settingsStore.settings.moduleOrder = order
    }

    private static func clipboardAssistantActionOrder(
        for kind: ClipboardAssistantKind,
        settings: FeatureSettings
    ) -> [ClipboardAssistantActionKind] {
        ClipboardAssistantActionOrder.normalized(
            settings.clipboardAssistantActionOrders[kind]
                ?? ClipboardAssistantActionOrder.defaults(for: kind),
            for: kind
        )
    }

    static func setPrimaryClipboardAssistantAction(
        _ action: ClipboardAssistantActionKind,
        for kind: ClipboardAssistantKind,
        settings: Binding<FeatureSettings>
    ) {
        var order = clipboardAssistantActionOrder(for: kind, settings: settings.wrappedValue)
        order.removeAll { $0 == action }
        order.insert(action, at: 0)
        settings.wrappedValue.clipboardAssistantActionOrders[kind] = order
    }

    static func moveClipboardAssistantAction(
        _ action: ClipboardAssistantActionKind,
        for kind: ClipboardAssistantKind,
        by offset: Int,
        settings: Binding<FeatureSettings>
    ) {
        var order = clipboardAssistantActionOrder(for: kind, settings: settings.wrappedValue)
        guard let index = order.firstIndex(of: action) else { return }
        let destination = index + offset
        guard order.indices.contains(destination) else { return }
        order.swapAt(index, destination)
        settings.wrappedValue.clipboardAssistantActionOrders[kind] = order
    }

    private func resetClipboardAssistantActionOrder(for kind: ClipboardAssistantKind) {
        model.settingsStore.settings.clipboardAssistantActionOrders[kind] =
            ClipboardAssistantActionOrder.defaults(for: kind)
    }

    /// Distinguishes provider lookups from web links without changing persisted action identities.
    static func clipboardAssistantActionTitle(
        _ action: ClipboardAssistantActionKind, for kind: ClipboardAssistantKind
    ) -> String {
        switch action {
        case .openURL:
            switch kind {
            case .flight: "查询航班"
            case .train: "查询火车"
            case .tracking: "查询快递"
            default: "打开链接"
            }
        case .lookupIP: ClipboardAssistantService.ipInfo.localizedTitleKey
        case .openDownload: "下载"
        case .revealInFinder: "在 Finder 中显示"
        case .search: "搜索"
        case .translate: "翻译"
        case .autoTranslate: "自动翻译"
        case .composeMail: "写邮件"
        case .copyText: "复制结果"
        case .copyFullExpression: "复制完整算式"
        case .copyEmoji: "复制 Emoji"
        case .compress: "压缩为 ZIP"
        case .share: "系统共享"
        case .callPhone: "拨打电话"
        case .addToQuickNote: "发送到随记"
        case .sendToTeleprompter: "发送到提词器"
        case .saveImage: "保存图片"
        case .saveText: "保存文本"
        case .runShellCommand: "前台执行"
        case .runShellCommandInBackground: "后台执行"
        case .createCalendarEvent: "新建日程"
        case .openApp: "打开应用"
        case .repairAndOpenApp: "解决并打开"
        }
    }

    private func compactStatusPrioritySymbol(for priority: CompactStatusPriority) -> String {
        switch priority {
        case .transient: "bolt.fill"
        case .updateAvailable: "arrow.up.circle"
        case .mail: "envelope.fill"
        case .videoDownload: "arrow.down.square.fill"
        case .browserDownload: "arrow.down.circle.fill"
        case .focusCountdown: "timer"
        case .meeting: "video.fill"
        case .toolboxReminder: "wrench.and.screwdriver.fill"
        case .aiActivity: "sparkles"
        case .aiAccountBalance: "gauge.with.dots.needle.67percent"
        case .media: "music.note"
        case .focusMode: "moon.fill"
        case .systemMonitor: "gauge.with.dots.needle.67percent"
        }
    }

    private func moduleOrderSymbol(for module: IslandModuleOrder) -> String {
        switch module {
        case .dashboard: "rectangle.grid.2x2.fill"
        case .shelf: "tray.full.fill"
        case .clipboard: "clipboard"
        case .download: "arrow.down.circle.fill"
        case .agenda: "calendar"
        case .toolbox: "wrench.and.screwdriver.fill"
        case .quickNotes: "note.text"
        case .agentChat: AgentChatPlugin.symbol
        case .orbit: IslandModule.orbit.symbol
        case .devPorts: DevPortsPlugin.symbol
        case .shortcutsPanel: ShortcutsPanelPlugin.symbol
        case .markdownVault: MarkdownVaultPlugin.symbol
        case .aiMonitor: "chart.xyaxis.line"
        case .keyboardSound: "keyboard.badge.ellipsis"
        case .mail: "envelope.fill"
        case .system: "gauge.with.dots.needle.67percent"
        case .battery: "battery.100percent"
        case .pdf: "doc.viewfinder"
        case .volumeMixer: "slider.horizontal.3"
        }
    }

    private func settingRow<Trailing: View>(
        symbol: String? = nil,
        title: String,
        detail: String,
        detailLineLimit: Int? = nil,
        isNested: Bool = false,
        isDefaultAction: Bool = false,
        @ViewBuilder trailing: () -> Trailing
    ) -> some View {
        HStack(spacing: 10) {
            if !isNested, let symbol {
                Image(systemName: symbol)
                    .font(.system(size: SettingsSection.badgeSymbolFontSize(for: symbol, base: 15, maxExtent: 24), weight: .medium))
                    .foregroundStyle(.white)
                    .skeuomorphicSymbolMotion(symbol)
                    .frame(width: 32, height: 32)
                    .background(input.selection.iconColor(for: symbol), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
            VStack(alignment: .leading, spacing: 2) {
                (Text(AppLocalization.string(title, locale: locale))
                    + (isDefaultAction
                        ? Text(" " + AppLocalization.string("（默认）", locale: locale))
                        .foregroundColor(.secondary)
                        : Text("")))
                    .font(.system(size: 13, weight: .medium))
                    .fitsLines(2)
                    .truncationMode(.tail)
                if !detail.isEmpty {
                    AppLocalizedText(detail)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .lineLimit(detailLineLimit)
                }
            }
            .layoutPriority(1)
            Spacer(minLength: 8)
            trailing()
        }
        .padding(.leading, isNested || symbol == nil ? 46 : 4)
        .padding(.trailing, 4)
        .frame(maxWidth: .infinity, minHeight: 56)
        .skeuomorphicHoverGroup()
        .settingsScrollTopRecede()
        .settingsSearchAnchor(SettingsSearchAnchor.row(AppLocalization.string(title, locale: locale)))
    }

    private func reorderSettingRow(
        symbol: String,
        title: String,
        onDrag: @escaping () -> NSItemProvider
    ) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "line.3.horizontal")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.tertiary)
                .frame(width: 22, height: 22)
                .contentShape(Rectangle())
                .onDrag(onDrag)
                .help(AppLocalization.text("拖动调整 %@ 的展示顺序", AppLocalization.text(title)))
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(input.selection.iconColor(for: symbol))
                .skeuomorphicSymbolMotion(symbol)
                .frame(width: 24)
            AppLocalizedText(title)
                .font(.system(size: 11, weight: .medium))
                .fitsLines(2)
            Spacer(minLength: 8)
        }
        .padding(.horizontal, 4)
        .frame(maxWidth: .infinity, minHeight: 48)
        .skeuomorphicHoverGroup()
        .settingsScrollTopRecede()
    }

    private func repositoryLink(
        _ title: String,
        symbol: String,
        tint: Color,
        destination: URL,
        brandIconAsset: String? = nil
    ) -> some View {
        Button {
            NSWorkspace.shared.open(destination)
        } label: {
            HStack(spacing: 6) {
                if let brandIconAsset {
                    brandIconView(named: brandIconAsset, fallbackSymbol: symbol, size: 14)
                        .frame(width: 16)
                } else {
                    Image(systemName: symbol)
                        .font(.system(size: 11, weight: .semibold))
                        .frame(width: 16)
                }
                AppLocalizedText(title)
                    .font(.system(size: 10, weight: .semibold))
                Spacer(minLength: 0)
                Image(systemName: "arrow.up.right")
                    .font(.system(size: 9, weight: .semibold))
            }
            .padding(.horizontal, 9)
            .frame(maxWidth: .infinity, minHeight: 34)
            .contentShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        }
        .buttonStyle(.plain)
        .foregroundStyle(tint)
        .background(SettingsTintedBackground(tint: tint))
        .help(AppLocalization.text("在浏览器中打开 %@", AppLocalization.text(title)))
        .accessibilityLabel(AppLocalization.text("在浏览器中打开 %@", AppLocalization.text(title)))
    }

    private var githubStarGuideButton: some View {
        Button {
            NSWorkspace.shared.open(ZislaKitInfo.repositoryURL)
        } label: {
            HStack(spacing: 6) {
                brandIconView(named: "github-mark.svg", fallbackSymbol: "star.fill", size: 13)
                Image(systemName: "star.fill")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(Color.orange)
                AppLocalizedText("给项目点 Star")
                    .font(.system(size: 11, weight: .medium))
                Image(systemName: "arrow.up.right")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
        }
        .buttonStyle(SettingsTintedButtonStyle())
        .controlSize(.small)
        .keepsIntrinsicWidth()
        .help(AppLocalization.text("觉得好用？在 GitHub 为 zisla 点个 Star 支持一下"))
        .accessibilityLabel(AppLocalization.text("给项目点 Star"))
    }

    @ViewBuilder
    private func brandIconView(named name: String, fallbackSymbol: String, size: CGFloat) -> some View {
        if let image = brandIcon(named: name) {
            Image(nsImage: image)
                .renderingMode(.template)
                .resizable()
                .interpolation(.high)
                .scaledToFit()
                .frame(width: size, height: size)
        } else if name == "github-mark.svg" {
            GitHubMarkShape()
                .fill(.primary)
                .frame(width: size, height: size)
        } else {
            Image(systemName: fallbackSymbol)
                .font(.system(size: max(11, size - 3), weight: .semibold))
        }
    }

    private func settingsGroup<HeaderAction: View, Content: View>(
        _ title: String,
        @ViewBuilder headerAction: () -> HeaderAction = { EmptyView() },
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                AppLocalizedText(title)
                    .font(.system(size: 13, weight: .semibold))
                Spacer()
                headerAction()
            }
            .settingsScrollTopRecede()
            VStack(spacing: 0) {
                content()
            }
        }
        .padding(16)
        .background(Color.primary.opacity(colorScheme == .dark ? 0.045 : 0.025), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .settingsSearchAnchor(SettingsSearchAnchor.group(AppLocalization.string(title, locale: locale)))
    }

    private var rowDivider: some View {
        Divider().padding(.leading, 46)
    }

    private var updateStatusAccessory: some View {
        let history = model.updateHistory
        let checking = model.updateState == .checking
        let title: String
        let phase: UpdateProgressCapsule.Phase
        switch history.downloadPhase {
        case .idle:
            let availableTitle = history.informationURL == nil ? "下载更新" : "查看发布页面"
            title = checking ? "正在检查更新" : (model.productUpdateAvailable ? availableTitle : "检查更新")
            let hasError: Bool = if case .failed = model.updateState { true } else { false }
            phase = checking ? .working(nil) : (!model.productUpdateAvailable && !hasError ? .completed : .idle)
        case .downloading:
            title = "正在下载更新"
            phase = .working(history.downloadFraction)
        case .extracting:
            title = "正在安装…"
            phase = .working(nil)
        case .ready:
            title = "重启以完成升级"
            phase = .completed
        }
        return UpdateProgressCapsule(
            title: AppLocalization.text(title),
            symbol: model.productUpdateAvailable ? "arrow.down" : "arrow.clockwise",
            phase: phase,
            rippleID: history.availableVersion,
            action: updateStatusAction,
            cancel: history.cancelDownload
        )
        .fixedSize()
    }

    private var updateStatusAction: (() -> Void)? {
        let history = model.updateHistory
        if history.downloadPhase == .ready { return history.restartToUpdate }
        if let url = history.informationURL {
            return { NSWorkspace.shared.open(url) }
        }
        return history.downloadUpdate ?? { model.checkForUpdates(manual: true) }
    }

    private var updateStatusText: String {
        if case let .failed(message) = model.updateState { return message }
        if let version = model.updateHistory.availableVersion {
            return AppLocalization.text("发现新版本 %@", version)
        }
        if model.productUpdateAvailable { return "发现可用新版本" }
        return switch model.updateState {
        case .idle: "尚未检查更新"
        case .checking: "正在检查更新"
        case .current: "已是最新版本"
        case .available: "发现可用新版本"
        case .failed(let message): message
        }
    }

    private var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "unknown"
    }

    private func searchWeatherLocation() {
        model.selectWeatherLocation(named: input.weatherQuery)
    }

    static func chooseSaveDirectory(_ location: SaveLocation, locations: SaveLocationStore,
                                    panel: NSOpenPanel = NSOpenPanel()) throws {
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        panel.directoryURL = locations[location]
        WindowPlacement.prepareModal(panel, on: WindowPlacement.screenUnderMouse())
        guard panel.runModal() == .OK, let url = panel.url else { return }
        try locations.setDirectory(url, for: location)
    }

    private func brandIcon(named name: String) -> NSImage? {
        BrandIconAsset.image(named: name)
    }
}

enum BrandIconAsset {
    static func image(named name: String) -> NSImage? {
        let sourceRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let candidates = [
            Bundle.main.resourceURL,
            Bundle.main.bundleURL.appendingPathComponent("zisla_Zisla.bundle", isDirectory: true),
            sourceRoot.appendingPathComponent("Resources", isDirectory: true),
        ].compactMap { $0 }

        guard let loaded = candidates
            .map({ $0.appendingPathComponent("BrandIcons/\(name)", isDirectory: false) })
            .lazy
            .compactMap(NSImage.init(contentsOf:))
            .first,
            let bitmap = loaded.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            return nil
        }
        let rasterized = NSImage(cgImage: bitmap, size: loaded.size)
        rasterized.isTemplate = true
        return rasterized
    }
}

/// Vector fallback for GitHub's Invertocat silhouette so the icon never degrades to a code glyph.
struct GitHubMarkShape: Shape {
    func path(in rect: CGRect) -> Path {
        let scale = min(rect.width, rect.height) / 24
        let offsetX = rect.minX + (rect.width - 24 * scale) / 2
        let offsetY = rect.minY + (rect.height - 24 * scale) / 2
        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: offsetX + x * scale, y: offsetY + y * scale)
        }
        var path = Path()
        path.move(to: point(12, 0.297))
        path.addCurve(to: point(0, 12.297), control1: point(5.37, 0.297), control2: point(0, 5.67))
        path.addCurve(to: point(8.205, 23.682), control1: point(0, 17.6), control2: point(3.438, 22.097))
        path.addCurve(to: point(9.025, 23.105), control1: point(8.805, 23.795), control2: point(9.025, 23.424))
        path.addCurve(to: point(9.01, 21.065), control1: point(9.025, 22.82), control2: point(9.015, 22.065))
        path.addCurve(to: point(4.968, 19.455), control1: point(5.672, 21.789), control2: point(4.968, 19.455))
        path.addCurve(to: point(3.633, 17.7), control1: point(4.422, 18.07), control2: point(3.633, 17.7))
        path.addCurve(to: point(3.717, 16.971), control1: point(2.546, 16.956), control2: point(3.717, 16.971))
        path.addCurve(to: point(5.555, 18.207), control1: point(4.922, 17.055), control2: point(5.555, 18.207))
        path.addCurve(to: point(9.05, 19.205), control1: point(6.625, 20.042), control2: point(8.364, 19.512))
        path.addCurve(to: point(9.81, 17.6), control1: point(9.158, 18.429), control2: point(9.467, 17.9))
        path.addCurve(to: point(4.344, 11.67), control1: point(7.145, 17.3), control2: point(4.344, 16.268))
        path.addCurve(to: point(5.579, 8.45), control1: point(4.344, 10.36), control2: point(4.809, 9.29))
        path.addCurve(to: point(5.684, 5.274), control1: point(5.444, 8.147), control2: point(5.039, 6.927))
        path.addCurve(to: point(8.984, 6.504), control1: point(5.684, 5.274), control2: point(6.689, 4.952))
        path.addCurve(to: point(11.984, 6.099), control1: point(9.944, 6.237), control2: point(10.964, 6.105))
        path.addCurve(to: point(14.984, 6.504), control1: point(13.004, 6.105), control2: point(14.024, 6.237))
        path.addCurve(to: point(18.269, 5.274), control1: point(17.264, 4.952), control2: point(18.269, 5.274))
        path.addCurve(to: point(18.389, 8.45), control1: point(18.914, 6.927), control2: point(18.509, 8.147))
        path.addCurve(to: point(19.619, 11.67), control1: point(19.154, 9.29), control2: point(19.619, 10.36))
        path.addCurve(to: point(14.144, 17.59), control1: point(19.619, 16.28), control2: point(16.814, 17.295))
        path.addCurve(to: point(14.954, 19.81), control1: point(14.564, 17.95), control2: point(14.954, 18.686))
        path.addCurve(to: point(14.939, 23.096), control1: point(14.954, 21.416), control2: point(14.939, 22.706))
        path.addCurve(to: point(15.764, 23.666), control1: point(14.939, 23.411), control2: point(15.149, 23.786))
        path.addCurve(to: point(24, 12.297), control1: point(20.565, 22.092), control2: point(24, 17.592))
        path.addCurve(to: point(12, 0.297), control1: point(24, 5.67), control2: point(18.627, 0.297))
        path.closeSubpath()
        return path
    }
}

private struct PetImportSource: Identifiable {
    let url: URL
    var id: URL { url }
}

struct ActivityNoticeDisplay: Identifiable {
    let id: UInt32
    let name: String
    let persistentID: String
}

/// Search engine options for the clipboard assistant's text search action.
extension ClipboardAssistantSearchEngine {
    var displayName: String {
        switch self {
        case .google: "Google"
        case .bing: "Bing"
        case .yuanbao: "元宝搜索"
        case .baidu: "百度"
        case .sogou: "搜狗"
        case .quark: "夸克"
        case .so360: "360搜索"
        case .duckduckgo: "DuckDuckGo"
        case .brave: "Brave Search"
        case .yandex: "Yandex"
        case .custom: "自定义"
        }
    }
}

/// Mouse side-button options for the clipboard assistant quick trigger; rawValue is the
/// CGEvent button number.
private enum ClipboardAssistantMouseTriggerOption: Int, CaseIterable, Identifiable {
    case off = 0
    case sideBack = 3
    case sideForward = 4

    var id: Self { self }

    var label: String {
        switch self {
        case .off: "关闭"
        case .sideBack: "侧键（后退）"
        case .sideForward: "侧键（前进）"
        }
    }

    var buttonNumber: Int? {
        self == .off ? nil : rawValue
    }

    init(buttonNumber: Int?) {
        self = buttonNumber.flatMap(Self.init(rawValue:)) ?? .off
    }
}

private struct SettingsAppearancePreview: View {
    static let previewHeight: CGFloat = 80

    let mode: AppearanceMode

    var body: some View {
        ZStack {
            SettingsAppearanceWindowPreview(isDark: mode == .dark)
            if mode == .system {
                SettingsAppearanceWindowPreview(isDark: true)
                    .clipShape(SettingsAppearanceDiagonalMask())
            }
        }
        .accessibilityHidden(true)
    }
}

struct AISettingsDisclosureStyle: DisclosureGroupStyle {
    func makeBody(configuration: Configuration) -> some View {
        // The native disclosure clips its content to the unscaled width. Keep only the header inside it.
        VStack(alignment: .leading, spacing: 0) {
            DisclosureGroup(isExpanded: configuration.$isExpanded) {} label: { configuration.label }
            if configuration.isExpanded {
                VStack(alignment: .leading) { configuration.content }
            }
        }
        .environment(\.settingsScrollTopRecedeEnabled, true)
    }
}

private struct AISettingsDisclosureRow<Content: View>: View {
    let title: String
    let symbol: String
    let color: Color
    let locale: Locale
    @ViewBuilder var content: () -> Content

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isExpanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.18)) {
                    isExpanded.toggle()
                }
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: symbol)
                        .font(.system(size: SettingsSection.badgeSymbolFontSize(for: symbol, base: 15, maxExtent: 24), weight: .medium))
                        .foregroundStyle(.white)
                        .skeuomorphicSymbolMotion(symbol)
                        .frame(width: 32, height: 32)
                        .background(color, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    AppLocalizedText(title)
                        .font(.system(size: 13, weight: .medium))
                        .fitsLines(2)
                        .truncationMode(.tail)
                    Spacer(minLength: 8)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .rotationEffect(.degrees(isExpanded ? 90 : 0))
                }
                .padding(.leading, 4)
                .padding(.trailing, 4)
                .frame(maxWidth: .infinity, minHeight: 56)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .skeuomorphicHoverGroup()
            .settingsScrollTopRecede()

            if isExpanded {
                VStack(alignment: .leading) {
                    content()
                }
                .padding(.leading, 46)
                .padding(.trailing, 4)
                .padding(.bottom, 10)
            }
        }
        .environment(\.settingsScrollTopRecedeEnabled, true)
    }
}

/// Scopes `ObservableObject` invalidations to the active settings section so background monitor
/// ticks never rebuild unrelated pages (such as General) or interrupt trackpad scrolling.
private struct LiveObservedSection<Object: ObservableObject, Content: View>: View {
    @ObservedObject var object: Object
    @ViewBuilder var content: () -> Content

    init(_ object: Object, @ViewBuilder content: @escaping () -> Content) {
        self.object = object
        self.content = content
    }

    var body: some View {
        content()
    }
}

/// Keeps `AIUsageHistoryController` alive for the settings window lifetime without forwarding its
/// background `usageHistoryRevision` publications into `SettingsView.body`.
@MainActor
private final class SettingsAIUsageHistoryBox: ObservableObject {
    let controller: AIUsageHistoryController

    init(monitor: AIStateMonitor) {
        controller = AIUsageHistoryController(monitor: monitor)
    }
}

private struct SettingsAppearanceDiagonalMask: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: rect.maxX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
            path.closeSubpath()
        }
    }
}

private struct SettingsAppearanceWindowPreview: View {
    let isDark: Bool

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 4) {
                Circle().fill(Color.red)
                Circle().fill(Color.yellow)
                Circle().fill(Color.green)
                Spacer(minLength: 0)
            }
            .frame(height: 5)
            .padding(8)
            .background(isDark ? Color(white: 0.16) : Color(white: 0.92))

            HStack(alignment: .top, spacing: 0) {
                previewLines
                    .frame(width: 52, alignment: .leading)
                    .frame(maxHeight: .infinity, alignment: .topLeading)
                    .background(isDark ? Color(white: 0.12) : Color(white: 0.94))
                previewLines
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .background(isDark ? Color(white: 0.18) : Color.white)
            }
        }
    }

    private var previewLines: some View {
        VStack(alignment: .leading, spacing: 5) {
            RoundedRectangle(cornerRadius: 1).frame(width: 25, height: 3)
            RoundedRectangle(cornerRadius: 1).frame(width: 39, height: 3)
            RoundedRectangle(cornerRadius: 1).frame(width: 33, height: 3)
        }
        .foregroundStyle(isDark ? Color(white: 0.38) : Color(white: 0.73))
        .padding(9)
    }
}

private enum RecommendedToolAction {
    case install
    case update

    var title: String {
        switch self {
        case .install: "下载缺失推荐工具？"
        case .update: "更新已安装推荐工具？"
        }
    }

    func message(itemCount: Int) -> String {
        switch self {
        case .install:
            AppLocalization.text("将通过官方安装来源下载并安装 %ld 项缺失工具。工具较多时可能需要一些时间。", itemCount)
        case .update:
            AppLocalization.text("将通过官方安装来源更新 %ld 项已安装工具。工具较多时可能需要一些时间。", itemCount)
        }
    }
}

struct ReorderDropDelegate<Item: Equatable>: DropDelegate {
    static var supportedTypes: [String] { [
        UTType.utf8PlainText.identifier,
        UTType.plainText.identifier,
    ] }

    let destination: Item
    @Binding var dragging: Item?
    let move: @MainActor @Sendable (Item, Item) -> Void

    func validateDrop(info: DropInfo) -> Bool {
        dragging != nil
            && dragging != destination
            && info.hasItemsConforming(to: Self.supportedTypes)
    }

    func dropEntered(info: DropInfo) {
        guard let dragging else { return }
        move(dragging, destination)
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        DropProposal(operation: .move)
    }

    func performDrop(info: DropInfo) -> Bool {
        dragging = nil
        return true
    }
}
