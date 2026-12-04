import AppKit
import ZislaCore
import ZislaKit
import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    @ObservedObject var model: AppModel
    private let petController: IslandPetController
    @ObservedObject private var settingsStore: FeatureSettingsStore
    @ObservedObject private var deviceAuthentication: DeviceAuthenticationLock
    private let onFaceEnrollmentRequested: () -> Void
    @ObservedObject private var clipboardAssistant: ClipboardAssistantController
    @ObservedObject private var immediateCleanup: ImmediateCleanupController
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
    @State private var isVoiceHistoryClearConfirmationPresented = false
    @State private var isVoiceHistoryBatchDeleteConfirmationPresented = false
    @State private var voiceHistorySelectionMode = false
    @State private var selectedVoiceHistoryIDs: Set<UUID> = []
    @State private var customVoiceHotword = ""
    @State private var localVoiceHardware: LocalVoiceHardware?
    @State private var screenshotHotkeyValidationMessage: String?
    @State private var recordingHotkeyValidationMessage: String?
    @State private var voiceHotkeyValidationMessage: String?
    @State private var assistantHotkeyValidationMessage: String?
    @State private var expandedClipboardAssistantKind: ClipboardAssistantKind?
    @State private var petEntries: [PetLibrary.Entry] = []
    @State private var currentPetID: String?
    @State private var isPetSelectionPresented = false
    @State private var petImportSource: PetImportSource?
    @State private var petPendingRemoval: PetLibrary.Entry?
    @State private var petRemovalError: String?
    @StateObject private var aiUsageHistory: AIUsageHistoryController
    @StateObject private var aiUsageHistoryPresentation = SystemMetricsHistoryPanelPresentationState()

    init(model: AppModel, petController: IslandPetController, input: SettingsInput = SettingsInput(),
         onFaceEnrollmentRequested: @escaping () -> Void) {
        self.model = model
        self.petController = petController
        self.onFaceEnrollmentRequested = onFaceEnrollmentRequested
        _deviceAuthentication = ObservedObject(wrappedValue: model.deviceAuthentication)
        _input = StateObject(wrappedValue: input)
        _settingsStore = ObservedObject(wrappedValue: model.settingsStore)
        _clipboardAssistant = ObservedObject(wrappedValue: model.clipboardAssistant)
        _immediateCleanup = ObservedObject(wrappedValue: model.immediateCleanup)
        _aiUsageHistory = StateObject(wrappedValue: AIUsageHistoryController(monitor: model.aiMonitor))
    }

    var body: some View {
        SettingsSplitView(input: input, settings: settingsStore.settings,
                          showsDeviceAuthenticationSettings: deviceAuthentication.showsSettings, onNavigate: navigateSettingsHistory) {
            SettingsSidebar(
                input: input, settings: settingsStore.settings, showsDeviceAuthenticationSettings: deviceAuthentication.showsSettings,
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
        .frame(
            width: input.selection.prefersWideLayout ? 1120 : 960,
            height: 680
        )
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
            ensureSelectionIsVisible()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            launchAtLogin.refresh()
            model.refreshVoiceInputInputMonitoringAccess()
            model.refreshAssistantAccessibility()
            model.backgroundSounds.refresh()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)) { _ in
            activityNoticeScreens = NSScreen.screens
        }
        .onChange(of: settingsStore.settings) { _, _ in
            ensureSelectionIsVisible()
        }
        .onChange(of: deviceAuthentication.showsSettings) { _, _ in
            ensureSelectionIsVisible()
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
            input.navigate(backward: backward, settings: settingsStore.settings,
                           showsDeviceAuthenticationSettings: deviceAuthentication.showsSettings)
        }
        settingsSearchFieldFocused = false
    }

    private var settingsSearchResults: [SettingsSearchItem] {
        SettingsSearchIndex.results(for: input.settingsQuery, settings: settingsStore.settings, locale: locale,
                                    displayCount: activityNoticeDisplays.count,
                                    displayIDs: activityNoticeDisplays.map(\.persistentID),
                                    deviceAuthenticationEnabled: deviceAuthentication.isEnabled,
                                    deviceAuthenticationFaceEnrolled: deviceAuthentication.isFaceEnrolled)
    }

    private var searchResultsContent: some View {
        let results = settingsSearchResults
        return VStack(alignment: .leading, spacing: 16) {
            AppLocalizedText("搜索结果")
                .font(.system(size: 20, weight: .semibold))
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
                    searchResultsContent
                } else {
                    AppLocalizedText(input.selection.title)
                        .font(.system(size: 23, weight: .semibold))
                    DeferredMount {
                        AnyView(selectedContent)
                            .id(input.selection)
                            .transition(
                                reduceMotion
                                    ? .opacity
                                    : .settingsPagePush(direction: sectionSwitchDirection)
                            )
                    }
                }
            }
            .padding(.horizontal, 26)
            .padding(.vertical, 24)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .animation(reduceMotion ? nil : ZislaMotion.settingsPageSwitch, value: input.selection)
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
        guard !input.selection.isVisible(settings: settingsStore.settings,
                                         showsDeviceAuthenticationSettings: deviceAuthentication.showsSettings) else { return }
        selectSettingsSection(.features)
    }

    @ViewBuilder
    private var selectedContent: some View {
        switch input.selection {
        case .general:
            generalContent
        case .features:
            featuresContent
        case .keyboardSound:
            keyboardSoundContent
        case .clipboardAssistant, .screenshot, .recording:
            featuresContent
        case .pdfTools:
            PDFToolsModuleView(model: model, initialOperation: input.selectedPDFOperation)
                .id(input.selectedPDFOperation)
        case .imageTools:
            ImageToolsModuleView(tools: model.managedTools, saveLocations: model.saveLocations,
                                 settingsStore: settingsStore, store: input.imageTools,
                                 recognition: input.imageRecognition,
                                 operation: Binding(get: { input.selectedImageOperation }, set: { input.selectImageOperation($0) }),
                                 pending: $input.imageOptions)
        case .audioTools:
            AudioToolsModuleView(initialOperation: input.selectedAudioOperation)
                .id(input.selectedAudioOperation)
        case .info:
            infoContent
        case .dailyBriefing:
            dailyBriefingContent
        case .notifications:
            notificationsContent
        case .deviceAuthentication:
            deviceAuthenticationSettings
        case .applicationLock:
            ApplicationLockSettingsView(store: model.applicationLockStore, authentication: model.applicationAuthentication,
                                        controller: model.applicationLock, onEnrollFace: onFaceEnrollmentRequested,
                                        enrollment: deviceAuthentication)
        case .workflow:
            workflowContent
        case .mail:
            mailContent
        case .ai:
            aiContent
        case .voice:
            voiceContent
        case .pet:
            petContent
        case .download:
            downloadContent
        case .saveLocations:
            saveLocationsContent
        case .scheduledCleanup:
            scheduledCleanupContent
        case .networkProxy:
            networkProxyContent
        case .weather:
            weatherContent
        case .informationOthers:
            clipboardPasteQueueControls
        case .permissions:
            PermissionsSettingsView()
        case .updates:
            updatesContent
        case .plugins:
            PluginSettingsView(library: pluginLibrary)
        case .recommendations:
            recommendationsContent
        }
    }

    private var scheduledCleanupContent: some View {
        VStack(alignment: .leading, spacing: 20) {
            if settingsStore.settings.systemMonitorEnabled && settingsStore.settings.automaticPowerModeEnabled {
                settingsGroup("电源模式") {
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
                        .pickerStyle(.menu)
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
                        .pickerStyle(.menu)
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
                        .pickerStyle(.menu)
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
                        .pickerStyle(.menu)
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
                    .pickerStyle(.menu)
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
                    .pickerStyle(.menu)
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
                    .pickerStyle(.menu)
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
                    .pickerStyle(.menu)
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
                    .pickerStyle(.menu)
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
                    .pickerStyle(.menu)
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
                            width: 128,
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
                                width: 128,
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
                    rowDivider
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
                    .padding(.bottom, 8)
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
                    featureToggle(
                        "晃动唤出中转窗口",
                        detail: "拖拽文件时晃动鼠标，在旁边显示中转窗口",
                        symbol: "cursorarrow.motionlines",
                        keyPath: \.fileShelfShakeEnabled,
                        isNested: true
                    )
                    .disabled(!model.settingsStore.settings.fileShelfEnabled)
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
                        .pickerStyle(.menu)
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
                        .pickerStyle(.menu)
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
                        .pickerStyle(.menu)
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
                            .textFieldStyle(.roundedBorder)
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
                    deviceAuthenticationToggle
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
                    } else {
                        featureToggle("限时亮屏防休眠", detail: "", symbol: "timer", keyPath: \.timedIdleSleepPreventionEnabled, isNested: true)
                            .disabled(!settingsStore.settings.toolboxEnabled)
                    }
                    rowDivider
                    featureToggle("随记", detail: "Markdown 随手记，可发送到系统备忘录", symbol: "note.text", keyPath: \.quickNotesEnabled)
                    rowDivider
                    featureToggle("PDF 工具", detail: "", symbol: "doc.text.fill", keyPath: \.pdfToolsEnabled)
                    rowDivider
                    featureToggle("图片工具", detail: "", symbol: "photo.stack.fill", keyPath: \.imageToolsEnabled)
                    rowDivider
                    featureToggle("音频工具", detail: "", symbol: "waveform.circle.fill", keyPath: \.audioToolsEnabled)
                    rowDivider
                    featureToggle("应用音量混音器", detail: "", symbol: "slider.horizontal.3", keyPath: \.volumeMixerEnabled)
                    rowDivider
                    featureToggle("系统状态与清理", detail: "监控系统资源与电池，并安全清理缓存和日志", symbol: "gauge.with.dots.needle.67percent", keyPath: \.systemMonitorEnabled)
                    rowDivider
                    featureToggle(
                        "自动切换电源模式",
                        detail: "",
                        symbol: "bolt.fill",
                        keyPath: \.automaticPowerModeEnabled,
                        isNested: true
                    )
                    .disabled(!model.settingsStore.settings.systemMonitorEnabled)
                    rowDivider
                    featureToggle("键盘音效", detail: "全局播放键盘音效并记录输入统计", symbol: "keyboard.badge.ellipsis", keyPath: \.keyboardEnabled)
                    rowDivider
                    featureToggle("合盖动画", detail: "合上兼容 MacBook 屏幕时显示景深过渡动画", symbol: "laptopcomputer.and.iphone", keyPath: \.lidCloseAnimationEnabled)
                    rowDivider
                    lidClosePreviewRow()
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
                    settingRow(title: "恢复默认快捷键", detail: "") {
                        Button(AppLocalization.text("恢复默认快捷键")) {
                            model.settingsStore.settings.screenRecordingHotkeys.removeAll()
                            recordingHotkeyValidationMessage = nil
                        }
                    }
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
                    featureToggle("允许继续编辑暂存截图",
                                  detail: "开启后，原图和标注保存在本机。删除暂存截图会一并删除。",
                                  symbol: "square.and.pencil", keyPath: \.screenshotEditableStashEnabled)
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
                        .pickerStyle(.menu)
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
                let order = model.settingsStore.settings.moduleOrder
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
                    .disabled(order == IslandModuleOrder.defaultOrder)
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
        settingsGroup("每日简报") {
            DailyBriefingSettingsView(model: model)
        }
    }

    @ViewBuilder
    private var deviceAuthenticationToggle: some View {
        let title = SettingsSearchIndex.deviceAuthenticationEnableTitle
        settingRow(
            symbol: SettingsSection.deviceAuthentication.symbol,
            title: title,
            detail: "锁定后隐藏灵动岛、桌面固定、快捷操作、侧翼通知、便签、随记编辑器和设置，由 macOS 验证解锁。"
        ) {
            Toggle(AppLocalization.text(title), isOn: Binding(
                get: { deviceAuthentication.isEnabled },
                set: deviceAuthentication.setEnabled
            ))
            .labelsHidden()
            .toggleStyle(.switch)
            .disabled(deviceAuthentication.isBusy)
        }
        deviceAuthenticationError
    }

    private var deviceAuthenticationSettings: some View {
        settingsGroup(SettingsSection.deviceAuthentication.subtitle) {
            settingRow(symbol: "app.badge.checkmark", title: "应用锁", detail: "切换到受保护应用时先验证身份。Zisla 退出后，应用锁停止。") {
                Button(AppLocalization.text("添加应用")) { selectSettingsSection(.applicationLock) }
            }
            rowDivider
            settingRow(
                symbol: "person.crop.rectangle",
                title: "摄像头校验",
                detail: "按随机提示转头、闭眼和睁眼。通过本机活体校验后，macOS 仍会验证身份。"
            ) {
                HStack {
                    Button(AppLocalization.text("登记本机人脸"), action: onFaceEnrollmentRequested)
                    if deviceAuthentication.isFaceEnrolled {
                        Button(AppLocalization.text("删除本机人脸"), action: deviceAuthentication.deleteFace)
                    }
                }
                .disabled(deviceAuthentication.isBusy)
            }
            if deviceAuthentication.isEnabled {
                rowDivider
                settingRow(symbol: "lock", title: "锁定 Zisla 内容", detail: "锁定后，从 Zisla 菜单栏图标解锁。") {
                    Button(AppLocalization.text("立即锁定"), action: deviceAuthentication.lock)
                }
            }
            deviceAuthenticationError
        }
    }

    @ViewBuilder
    private var deviceAuthenticationError: some View {
        if case let .failed(message) = deviceAuthentication.status {
            AppLocalizedText(message)
                .font(.caption)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.leading, 46)
                .padding(.bottom, 8)
        }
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
                    settingRow(
                        symbol: "text.quote",
                        title: "锁屏文字",
                        detail: "显示在系统时间上方；留空则不显示"
                    ) {
                        TextField(
                            AppLocalization.text("输入一句话"),
                            text: Binding(
                                get: { model.settingsStore.settings.lockScreenMessage },
                                set: { model.settingsStore.settings.lockScreenMessage = $0 }
                            )
                        )
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 170)
                    }
                    rowDivider
                    settingRow(
                        symbol: "calendar",
                        title: "显示农历",
                        detail: "显示在系统时间上方，可与锁屏文字共存"
                    ) {
                        Toggle(
                            "",
                            isOn: Binding(
                                get: { model.settingsStore.settings.lockScreenShowsLunar },
                                set: { model.settingsStore.settings.lockScreenShowsLunar = $0 }
                            )
                        )
                        .labelsHidden()
                        .toggleStyle(.switch)
                    }
                    rowDivider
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
                    .pickerStyle(.menu)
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
                    .pickerStyle(.menu)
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

    private var aiAccountBalanceSettings: some View {
        let websites = AIAccountBalanceWebsite.selected(for: settingsStore.settings.aiAccountBalanceMonitoredProviders,
                                                        qoderRegions: settingsStore.settings.aiAccountBalanceQoderRegions,
                                                        geminiSources: settingsStore.settings.aiAccountBalanceMonitoredGeminiSources)
        return settingsGroup("AI 进度与用量") {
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
                .labelsHidden().pickerStyle(.menu).keepsIntrinsicWidth()
            }
            if supportsCustomIsland {
                rowDivider
                featureToggle("常驻额度信息", detail: "", symbol: "pin", keyPath: \.aiAccountBalancePinnedInCustomIsland)
                    .disabled(!model.settingsStore.settings.aiProgressEnabled
                        || !model.settingsStore.settings.sideNoticesEnabled)
            }
            rowDivider
            DisclosureGroup(AppLocalization.text("各供应商额度")) {
                ForEach(AIProvider.allCases, id: \.self) { provider in
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 14) {
                            if provider == .coder || provider == .antigravity || provider == .gemini {
                                Text(AIAccountBalanceCatalog.providerName(provider))
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            } else {
                                AIAccountBalanceProviderStatus(monitor: model.aiMonitor, provider: provider,
                                                               language: model.languageStore.language)
                            }
                            Toggle(AppLocalization.text("监控额度"), isOn: balanceProviderBinding(provider, monitored: true))
                                .toggleStyle(.switch).fixedSize()
                                .disabled(!AIAccountBalanceCatalog.supportsBalanceQuery(provider))
                            Toggle(AppLocalization.text("展示额度"), isOn: balanceProviderBinding(provider, monitored: false))
                                .toggleStyle(.switch).fixedSize()
                                .disabled(!AIAccountBalanceCatalog.supportsBalanceQuery(provider))
                        }
                        if provider == .coder {
                            ForEach(AIAccountBalanceQoderRegion.allCases, id: \.self) { region in
                                Toggle(isOn: Self.qoderRegionBinding(region, settings: $settingsStore.settings)) {
                                    if settingsStore.settings.aiAccountBalanceMonitoredProviders.contains(.coder)
                                        && settingsStore.settings.aiAccountBalanceQoderRegions.contains(region) {
                                        AIAccountBalanceProviderStatus(monitor: model.aiMonitor, provider: .coder,
                                                                       language: model.languageStore.language, qoderRegion: region)
                                    } else {
                                        AppLocalizedText(region.title)
                                    }
                                }
                                .toggleStyle(.checkbox)
                                .disabled(!settingsStore.settings.aiAccountBalanceMonitoredProviders.contains(.coder))
                                .padding(.leading, 16)
                            }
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
                                .disabled(!settingsStore.settings.aiAccountBalanceMonitoredProviders.contains(.antigravity))
                                .padding(.leading, 16)
                            }
                        }
                        if provider == .gemini {
                            ForEach(AIAccountBalanceGeminiSource.allCases, id: \.self) { source in
                                HStack(spacing: 14) {
                                    AIAccountBalanceProviderStatus(monitor: model.aiMonitor, provider: .gemini,
                                                                   language: model.languageStore.language, geminiSource: source)
                                    Toggle(AppLocalization.text("监控额度"), isOn: Self.geminiSourceBinding(source, monitored: true,
                                                                                                        settings: $settingsStore.settings))
                                        .toggleStyle(.switch).fixedSize()
                                    Toggle(AppLocalization.text("展示额度"), isOn: Self.geminiSourceBinding(source, monitored: false,
                                                                                                        settings: $settingsStore.settings))
                                        .toggleStyle(.switch).fixedSize()
                                }
                                .disabled(!settingsStore.settings.aiAccountBalanceMonitoredProviders.contains(.gemini))
                                .padding(.leading, 16)
                            }
                        }
                    }
                    .font(.system(size: 11)).padding(.vertical, 4)
                }
            }
            .padding(.leading, 30).padding(.trailing, 4).padding(.vertical, 10)
            .settingsSearchAnchor(SettingsSearchAnchor.group(AppLocalization.string("各供应商额度", locale: locale)))
            .disabled(!model.settingsStore.settings.aiProgressEnabled)
            if !websites.isEmpty {
                rowDivider
                DisclosureGroup(AppLocalization.text("网站额度凭据")) {
                    AppLocalizedText("打开账户页，在开发者工具的 Network 中复制额度请求的 Cookie 请求头")
                        .font(.system(size: 11)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .topLeading)
                    ForEach(websites) { website in
                        AIAccountBalanceCookieInput(input: model.aiAccountBalanceCookieInputs[website]!, didChange: {
                            model.aiMonitor.refreshAccountBalancesAfterCredentialChange()
                        })
                    }
                }
                .padding(.leading, 30).padding(.trailing, 4).padding(.vertical, 10)
                .settingsSearchAnchor(SettingsSearchAnchor.group(AppLocalization.string("网站额度凭据", locale: locale)))
                .disabled(!model.settingsStore.settings.aiProgressEnabled)
            }
            rowDivider
            featureToggle("AI 任务结果扫光", detail: "任务成功时绿色、失败时红色渐变光带从左向右扫过一次", symbol: "arrow.right", keyPath: \.aiTaskResultSweepEnabled)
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
    }

    private var aiContent: some View {
        VStack(alignment: .leading, spacing: 20) {
            aiAccountBalanceSettings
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
                width: 240,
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

            settingsGroup("本地模型") {
                AIAgentModuleView(model: model, configurationScope: .localModels)
            }

            settingsGroup("远端模型与凭据") {
                AIAgentModuleView(model: model, configurationScope: .remoteModels)
            }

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
                        ForEach(model.aiAgent.store.state.channels.filter(\.isEnabled)) { channel in
                            let reference = AIModelConfigurationReference.channel(channel.id)
                            Text(AppLocalization.text("远端 · %@", model.voiceModelConfigurationTitle(reference)))
                                .fitsMenuItem(maxWidth: 170)
                                .tag(Optional(reference))
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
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
                            .buttonStyle(.bordered)
                            .keepsIntrinsicWidth()
                            .disabled(model.voiceModelDiscoveryState.isTesting)
                        }
                    }
                    if configuration.source == .local,
                       let localModel = model.aiAgent.store.localModel(id: configuration.id) {
                        rowDivider
                        voiceLocalModelRecommendation(localModel.endpoint.kind)
                    }
                } else {
                    rowDivider
                    settingRow(
                        symbol: "sparkles",
                        title: "尚未选择模型",
                        detail: model.aiAgent.store.state.localModels.filter(\.isEnabled).isEmpty
                            && model.aiAgent.store.state.channels.filter(\.isEnabled).isEmpty
                            ? "在上方添加并启用本地或远端模型后即可选择"
                            : "选择后会对语音转写进行整理"
                    ) {
                        EmptyView()
                    }
                }
            }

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
                            .textFieldStyle(.roundedBorder)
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
        VStack(alignment: .leading, spacing: 7) {
            Text(AppLocalization.text("本机模型建议"))
                .font(.system(size: 11, weight: .medium))

            if let hardware = localVoiceHardware {
                if hardware.processor == .intel && endpointKind == .openAICompatible {
                    Text(AppLocalization.text("LM Studio 暂不支持 Intel Mac。请改用 Ollama，或手动选择其他可用服务。"))
                } else if let recommendation = LocalVoiceModelRecommendation.recommended(for: hardware) {
                    Text(AppLocalization.text(
                        "%@ · %.1f GiB 内存",
                        hardware.processor == .appleSilicon ? "Apple Silicon" : "Intel",
                        Double(hardware.physicalMemoryBytes) / 1_073_741_824
                    ))
                    Text(AppLocalization.text("建议使用 %@", recommendation.displayName))
                        .foregroundStyle(.primary)
                        .textSelection(.enabled)
                } else {
                    Text(AppLocalization.text("硬件信息不可用或内存不足 8 GiB，暂不自动推荐。你仍可手动选择已安装的模型。"))
                }
            }
        }
        .font(.system(size: 10))
        .foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true)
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
                        .buttonStyle(.bordered)
                        .controlSize(.small)

                        Spacer(minLength: 8)

                        if !selectedVoiceHistoryIDs.isEmpty {
                            Text(AppLocalization.text("已选 %ld 条", selectedVoiceHistoryIDs.count))
                                .font(.system(size: 9))
                                .foregroundStyle(.secondary)

                            Button(AppLocalization.text("删除选中")) {
                                isVoiceHistoryBatchDeleteConfirmationPresented = true
                            }
                            .buttonStyle(.bordered)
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
                Button {
                    if selectedVoiceHistoryIDs.contains(entry.id) {
                        selectedVoiceHistoryIDs.remove(entry.id)
                    } else {
                        selectedVoiceHistoryIDs.insert(entry.id)
                    }
                } label: {
                    Image(systemName: selectedVoiceHistoryIDs.contains(entry.id) ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(selectedVoiceHistoryIDs.contains(entry.id) ? Color.accentColor : Color.secondary)
                        .frame(width: 24, height: 24)
                }
                .buttonStyle(.plain)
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
                    Text(AppLocalization.text("AI 整理：%@", processed))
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
                        .pickerStyle(.menu)
                        .keepsIntrinsicWidth()
                    }
                    rowDivider
                    settingRow(
                        symbol: "keyboard",
                        title: "快捷键",
                        detail: model.settingsStore.settings.voiceInputMode == .pushToTalk
                            ? "按住说话、松开结束"
                            : "按一下开始、再按一下结束"
                    ) {
                        HotkeyRecorder(
                            hotkey: Binding(
                                get: { model.settingsStore.settings.voiceInputHotkeyPreset },
                                set: { newValue in
                                    guard let newValue else { return }
                                    if let message = recordingConflictMessage(for: newValue, actionName: "语音输入") {
                                        voiceHotkeyValidationMessage = message
                                        return
                                    }
                                    if let conflict = Self.conflictingScreenshotAction(
                                        forGlobalHotkey: newValue, in: model.settingsStore.settings
                                    ) {
                                        voiceHotkeyValidationMessage = screenshotConflictMessage(
                                            actionName: "语音输入", conflict: conflict
                                        )
                                        return
                                    }
                                    voiceHotkeyValidationMessage = nil
                                    model.settingsStore.settings.voiceInputHotkeyPreset = newValue
                                }
                            )
                        )
                    }
                    if let message = voiceHotkeyValidationMessage {
                        Label(message, systemImage: "exclamationmark.triangle.fill")
                            .font(.system(size: 10))
                            .foregroundStyle(Color.zislaWarning)
                            .frame(maxWidth: .infinity, minHeight: 34, alignment: .leading)
                    }
                }
            }
        }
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
                    Picker(AppLocalization.text("宠物模式"), selection: $settingsStore.settings.petSelectionMode) {
                        AppLocalizedText("固定宠物").tag(PetSelectionMode.fixed)
                        AppLocalizedText("随机轮换").tag(PetSelectionMode.randomRotation)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .keepsIntrinsicWidth()
                    .disabled(!settings.petEnabled)
                }
                rowDivider
                settingRow(symbol: "shippingbox.fill", title: "当前宠物", detail: "") {
                    if let current {
                        Button {
                            isPetSelectionPresented = true
                        } label: {
                            PetPreviewView(petID: current.id, size: CGSize(width: 32, height: 32))
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(AppLocalization.text("预览"))
                        .accessibilityValue(petDisplayLabel(current))
                        .help(AppLocalization.text("预览"))
                        if isFixed {
                            Picker(AppLocalization.text("当前宠物"), selection: Binding(
                                get: { current.id }, set: { settingsStore.settings.petID = $0 }
                            )) {
                                ForEach(petEntries) { entry in
                                    Text(petDisplayLabel(entry))
                                        .fitsMenuItem(maxWidth: 200)
                                        .tag(entry.id)
                                }
                            }
                            .labelsHidden()
                            .pickerStyle(.menu)
                            .keepsIntrinsicWidth()
                            .disabled(!settings.petEnabled)
                        } else {
                            Text(petDisplayLabel(current)).lineLimit(1)
                        }
                        if current.origin == .imported {
                            Button(AppLocalization.text("移除"), role: .destructive) {
                                petRemovalError = nil
                                petPendingRemoval = current
                            }
                            .keepsIntrinsicWidth()
                        }
                    }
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
                        .pickerStyle(.menu)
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
                    rowDivider
                    settingRow(symbol: "checklist", title: "随机范围", detail: "") {
                        if let pool = settings.petRandomPool {
                            AppLocalizedFormatText("已选择 %ld 个项目", petEntries.filter { pool.contains($0.id) }.count)
                                .foregroundStyle(.secondary)
                        } else {
                            AppLocalizedText("全部").foregroundStyle(.secondary)
                        }
                        Button(AppLocalization.text("选择宠物")) { isPetSelectionPresented = true }
                            .keepsIntrinsicWidth()
                            .disabled(petEntries.isEmpty)
                    }
                }
                if let petRemovalError {
                    Text(AppLocalization.text("操作失败：%@", petRemovalError))
                        .font(.caption)
                        .foregroundStyle(Color.zislaError)
                        .textSelection(.enabled)
                }
                rowDivider
                settingRow(
                    symbol: "square.and.arrow.down",
                    title: "导入宠物",
                    detail: "支持图片和视频，动画最长 30 秒，文件最大 100 MB。"
                ) {
                    Button(AppLocalization.text("选择文件"), action: choosePetMedia)
                        .keepsIntrinsicWidth()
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
                    .pickerStyle(.menu)
                    .keepsIntrinsicWidth()
                    .disabled(!model.settingsStore.settings.petEnabled)
                }
            }
        }
        .onAppear { petEntries = PetLibrary.entries() }
        .onReceive(petController.$currentPetID) { currentPetID = $0 }
        .onReceive(NotificationCenter.default.publisher(for: .petLibraryDidChange)) { _ in
            petEntries = PetLibrary.entries()
        }
        .sheet(isPresented: $isPetSelectionPresented) {
            PetSelectionView(entries: petEntries, settings: $settingsStore.settings,
                             currentID: current?.id, displayLabel: petDisplayLabel)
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
                        .pickerStyle(.menu)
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
                            .pickerStyle(.menu)
                            .accessibilityLabel(Text(display.name) + Text(" ") + Text(AppLocalization.string("灵动岛位置", locale: locale)))
                            if binding.wrappedValue.placement.mode == .custom {
                                Button(AppLocalization.text("调整位置")) { model.onChooseIslandPlacement?(display.id) }
                            }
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
        case tool(ScreenshotTool)

        var isGlobal: Bool { self == .capture || self == .longCapture }

        var name: String {
            switch self {
            case .capture: "截图"
            case .pin: "钉图"
            case .longCapture: "长截图"
            case .stash: "暂存"
            case .editorLongCapture: "长截图"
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
        }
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
            if settings.voiceInputEnabled,
               entry.1.conflicts(with: settings.voiceInputHotkeyPreset) {
                return AppLocalization.text(
                    "%@快捷键与%@冲突，请修改其中一个",
                    AppLocalization.text(entry.0.name),
                    AppLocalization.text("语音输入")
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
        guard !settings.voiceInputEnabled
            || !hotkey.conflicts(with: settings.voiceInputHotkeyPreset)
        else {
            screenshotHotkeyValidationMessage = AppLocalization.text("%@快捷键与语音输入冲突，未保存", actionName)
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
                        .buttonStyle(.bordered)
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
                        "",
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
                    .pickerStyle(.menu)
                    .keepsIntrinsicWidth()
                }
            }

            settingsGroup("外观") {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 12) {
                        ForEach(AppearanceMode.allCases, id: \.self) { mode in
                            appearanceButton(mode)
                        }
                    }
                    .settingsSearchAnchor(.row(AppLocalization.string("界面外观", locale: locale)))
                }
                .padding(.vertical, 5)
            }

            settingsGroup("灵动岛样式") {
                if activityNoticeDisplays.isEmpty {
                    settingRow(symbol: "capsule", title: "灵动岛样式", detail: "选择贴边刘海或悬浮药丸") {
                        Picker("", selection: Binding(
                            get: { settingsStore.settings.islandLayoutStyle },
                            set: { settingsStore.settings.islandLayoutStyle = $0 }
                        )) {
                            AppLocalizedText("刘海模式").tag(IslandLayoutStyle.notch)
                            AppLocalizedText("灵动岛模式").tag(IslandLayoutStyle.pill)
                        }
                        .labelsHidden()
                        .pickerStyle(.menu)
                    }
                    if settingsStore.settings.islandLayoutStyle == .pill {
                        rowDivider
                        settingRow(symbol: "viewfinder", title: "灵动岛位置", detail: "摄像头位置居中对齐菜单栏；其他位置可拖动到屏幕四边") {
                            HStack(spacing: 8) {
                                Picker("", selection: Binding(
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
                                .pickerStyle(.menu)
                                if settingsStore.settings.islandPlacement.mode == .custom {
                                    Button(AppLocalization.text("调整位置")) { model.onChooseIslandPlacement?(nil) }
                                }
                            }
                        }
                    }
                    rowDivider
                }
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
            if !activityNoticeDisplays.isEmpty {
                islandDisplaySettingsContent
            }
        }
    }

    private func appearanceButton(_ mode: AppearanceMode) -> some View {
        let isSelected = settingsStore.settings.appearanceMode == mode
        return Button {
            settingsStore.settings.appearanceMode = mode
        } label: {
            VStack(spacing: 9) {
                SettingsAppearancePreview(mode: mode)
                    .frame(height: 80)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(isSelected ? Color.blue : Color.primary.opacity(0.16), lineWidth: isSelected ? 2 : 1)
                    }
                AppLocalizedText(mode.menuTitle)
                    .font(.system(size: 12, weight: .medium))
                    .fitsLines(2)
            }
            .padding(9)
            .frame(maxWidth: .infinity)
            .background(isSelected ? Color.blue.opacity(0.09) : Color.clear, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.plain)
        .foregroundStyle(isSelected ? Color.blue : Color.primary)
        .accessibilityLabel(AppLocalization.text(mode.menuTitle))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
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
        settingsGroup("默认保存位置") {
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
                    .buttonStyle(.bordered)
                    .keepsIntrinsicWidth()
                    .accessibilityLabel(AppLocalization.format("更改 %@ 的保存位置", locale: locale,
                                                               [AppLocalization.string(location.title, locale: locale)]))
                }
            }
            HStack {
                Spacer()
                Button(AppLocalization.text("恢复默认位置")) {
                    model.saveLocations.resetToDefaults()
                }
                .buttonStyle(.bordered)
                .keepsIntrinsicWidth()
                .settingsSearchAnchor(.row(AppLocalization.string("恢复默认位置", locale: locale)))
            }
            .padding(.top, 12)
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
            HStack(spacing: 8) {
                if case .downloading(let fraction) = state.phase, fraction > 0 {
                    ProgressView(value: fraction)
                        .frame(width: 52)
                        .controlSize(.small)
                } else if state.isBusy {
                    ProgressView().controlSize(.small)
                } else if state.isInstalled {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(Color.zislaSuccess)
                }

                Button(state.isInstalled ? AppLocalization.text("更新") : AppLocalization.text("安装")) {
                    Task { await model.managedTools.install(tool) }
                }
                .buttonStyle(.bordered)
                .keepsIntrinsicWidth()
                .disabled(state.isBusy)
                .help(
                    state.isInstalled
                        ? tool.updateHelp
                        : tool.installHelp
                )
            }
        }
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
            HStack(spacing: 8) {
                if case .downloading(let fraction) = state.phase, fraction > 0 {
                    ProgressView(value: fraction)
                        .frame(width: 52)
                        .controlSize(.small)
                } else if state.isBusy {
                    ProgressView().controlSize(.small)
                } else if state.isInstalled {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(Color.zislaSuccess)
                }

                recommendationActionButton(
                    symbol: state.isInstalled ? "arrow.up.circle" : "arrow.down.circle",
                    help: state.isInstalled
                        ? AppLocalization.text("更新 %@", tool.displayName)
                        : AppLocalization.text("下载并安装 %@", tool.displayName),
                    disabled: state.isBusy
                ) {
                    Task { await model.managedTools.install(tool) }
                }
            }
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
                    .buttonStyle(.bordered)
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
            repositoryLink(
                "反馈问题",
                symbol: "exclamationmark.bubble.fill",
                tint: .secondary,
                destination: ZislaKitInfo.newIssueURL
            )
            .settingsSearchAnchor(SettingsSearchAnchor.row("settings-search-feedback"))
            .padding(.horizontal, 4)

            settingsGroup("更新策略") {
                settingRow(
                    symbol: "arrow.triangle.branch",
                    title: "更新通道",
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
                        width: 150,
                        height: SettingsControlMetrics.height(for: .regular)
                    )
                }
            }

            settingsGroup("版本") {
                settingRow(
                    symbol: "checkmark.seal.fill",
                    title: "zisla \(appVersion)",
                    detail: updateStatusText
                ) {
                    updateStatusAccessory
                }
                rowDivider
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Spacer()
                        Button {
                            model.checkForUpdates(manual: true)
                        } label: {
                            Label(
                                AppLocalization.text("检查 %@", AppLocalization.text(model.settingsStore.settings.updateChannel.menuTitle)),
                                systemImage: "arrow.clockwise"
                            )
                        }
                        .buttonStyle(SettingsTintedButtonStyle())
                    }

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
                }
                .padding(.horizontal, 4)
                .padding(.vertical, 6)
            }
        }
    }

    private var networkProxyContent: some View {
        settingsGroup("代理设置") {
            settingRow(
                symbol: "network",
                title: "代理链接",
                detail: "用于 CLI 安装/更新和媒体下载"
            ) {
                TextField(
                    "http://127.0.0.1:7897",
                    text: Binding(
                        get: { model.settingsStore.settings.networkProxyURL },
                        set: { model.settingsStore.settings.networkProxyURL = $0 }
                    )
                )
                .textFieldStyle(.roundedBorder)
                .frame(width: 220)
            }
            rowDivider
            settingRow(
                symbol: "power",
                title: "启用本地代理",
                detail: "关闭后 CLI 安装/更新和媒体下载不使用此代理"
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
            .padding(.horizontal, 8)
            .frame(height: 28)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Color.primary.opacity(colorScheme == .dark ? 0.08 : 0.05))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .strokeBorder(
                        searchFieldFocused
                            ? Color.accentColor.opacity(0.6)
                            : Color.primary.opacity(0.12),
                        lineWidth: searchFieldFocused ? 1 : 0.5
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
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Color.primary.opacity(colorScheme == .dark ? 0.08 : 0.05))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.5)
            )
            .help(AppLocalization.text("搜索地区"))
            .disabled(input.weatherQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        .padding(.horizontal, 4)
        .frame(height: 46)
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
        settingRow(title: action.title, detail: "", isNested: true) {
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
        settingRow(symbol: symbol, title: title, detail: detail, isNested: isNested) {
            Toggle("", isOn: Binding(
                get: { model.settingsStore.settings[keyPath: keyPath] },
                set: { model.settingsStore.settings[keyPath: keyPath] = $0 }
            ))
            .labelsHidden()
            .toggleStyle(.switch)
        }
    }

    /// Keeps monitoring independent of display selection so hiding a row does not silently disable its alerts.
    private func balanceProviderBinding(_ provider: AIProvider, monitored: Bool) -> Binding<Bool> {
        Binding(get: {
            let settings = model.settingsStore.settings
            return (monitored ? settings.aiAccountBalanceMonitoredProviders : settings.aiAccountBalanceDisplayedProviders).contains(provider)
        }, set: { enabled in
            let path: WritableKeyPath<FeatureSettings, Set<AIProvider>> = monitored
                ? \.aiAccountBalanceMonitoredProviders : \.aiAccountBalanceDisplayedProviders
            if enabled { model.settingsStore.settings[keyPath: path].insert(provider) }
            else { model.settingsStore.settings[keyPath: path].remove(provider) }
        })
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
            .pickerStyle(.menu)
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
        let conflicts: [String] = [
            settings.voiceInputEnabled && hotkey.conflicts(with: settings.voiceInputHotkeyPreset) ? loc("语音输入") : nil,
        ].compactMap { $0 } + (settings.screenshotEnabled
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

    private static func appDisplayName(forBundleIdentifier bundleIdentifier: String) -> String {
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleIdentifier),
           let bundle = Bundle(url: url),
           let name = bundle.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String
           ?? bundle.object(forInfoDictionaryKey: kCFBundleNameKey as String) as? String,
           !name.isEmpty {
            return name
        }
        return bundleIdentifier
    }

    private static func appIcon(forBundleIdentifier bundleIdentifier: String) -> NSImage? {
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
            .pickerStyle(.menu)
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
                .buttonStyle(.bordered)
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
        var order = model.settingsStore.settings.moduleOrder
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
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(.white)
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
                .frame(width: 24)
            AppLocalizedText(title)
                .font(.system(size: 11, weight: .medium))
                .fitsLines(2)
            Spacer(minLength: 8)
        }
        .padding(.horizontal, 4)
        .frame(maxWidth: .infinity, minHeight: 48)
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
                if let brandIconAsset,
                   let image = brandIcon(named: brandIconAsset) {
                    Image(nsImage: image)
                        .resizable()
                        .renderingMode(.template)
                        .scaledToFit()
                        .frame(width: 14, height: 14)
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

    private func settingsGroup<Content: View>(
        _ title: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            AppLocalizedText(title)
                .font(.system(size: 13, weight: .semibold))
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

    @ViewBuilder
    private var updateStatusAccessory: some View {
        if model.productUpdateAvailable {
            IconButton(
                symbol: "arrow.up.circle",
                help: AppLocalization.text("查看更新"),
                isActive: true,
                size: .compact
            ) {
                model.checkForUpdates(manual: true)
            }
        } else {
            switch model.updateState {
            case .checking:
                ProgressView().controlSize(.small)
            case .current:
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(Color.zislaSuccess)
            case .available:
                Image(systemName: "arrow.up.circle.fill")
                    .foregroundStyle(Color.zislaInfo)
            case .failed:
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(Color.zislaWarning)
            case .idle:
                EmptyView()
            }
        }
    }

    private var updateStatusText: String {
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
        let sourceRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let candidates = [
            Bundle.main.resourceURL,
            sourceRoot.appendingPathComponent("Resources", isDirectory: true),
        ].compactMap { $0 }

        return candidates
            .map { $0.appendingPathComponent("BrandIcons/\(name)", isDirectory: false) }
            .lazy
            .compactMap(NSImage.init(contentsOf:))
            .first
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

private extension VoiceInputModifier {
    var settingsDisplayName: String {
        switch self {
        case .leftControl: "L⌃"
        case .rightControl: "R⌃"
        case .leftOption: "L⌥"
        case .rightOption: "R⌥"
        case .leftCommand: "L⌘"
        case .rightCommand: "R⌘"
        case .leftShift: "L⇧"
        case .rightShift: "R⇧"
        }
    }
}

extension VoiceInputHotkeyPreset {
    var settingsDisplayName: String {
        if isModifierOnly, let modifier = modifierSides?.first {
            return modifier.settingsDisplayName
        }
        return displayName
    }
}

private struct HotkeyRecorder: NSViewRepresentable {
    @Binding var hotkey: VoiceInputHotkeyPreset?
    @Environment(\.locale) private var locale

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeNSView(context: Context) -> HotkeyRecorderButton {
        let button = HotkeyRecorderButton(hotkey: hotkey, locale: locale)
        let coordinator = context.coordinator
        button.onRecord = { [weak button] recorded in
            coordinator.record(recorded)
            button?.hotkey = coordinator.currentHotkey
        }
        return button
    }

    func updateNSView(_ nsView: HotkeyRecorderButton, context: Context) {
        context.coordinator.update(self)
        nsView.hotkey = hotkey
        nsView.locale = locale
    }

    static func dismantleNSView(_ nsView: HotkeyRecorderButton, coordinator: Coordinator) {
        nsView.stopRecording()
    }

    /// A representable without a reported size takes the whole settings row. The field is measured
    /// against every title it can settle on rather than the current one, because a recording in
    /// progress swaps the title inside the NSView, where SwiftUI never gets to re-measure it.
    func sizeThatFits(
        _ proposal: ProposedViewSize,
        nsView: HotkeyRecorderButton,
        context: Context
    ) -> CGSize? {
        CGSize(width: nsView.settledWidth, height: 26)
    }

    @MainActor
    final class Coordinator {
        private var parent: HotkeyRecorder

        init(_ parent: HotkeyRecorder) {
            self.parent = parent
        }

        func update(_ parent: HotkeyRecorder) {
            self.parent = parent
        }

        var currentHotkey: VoiceInputHotkeyPreset? {
            parent.hotkey
        }

        func record(_ hotkey: VoiceInputHotkeyPreset) {
            parent.hotkey = hotkey
        }
    }
}

@MainActor
final class HotkeyRecorderButton: NSButton {
    var hotkey: VoiceInputHotkeyPreset? {
        didSet {
            if !isRecording {
                updateTitle()
            }
        }
    }
    var locale: Locale {
        didSet {
            updateTitle()
        }
    }
    var onRecord: ((VoiceInputHotkeyPreset) -> Void)?

    private(set) var isRecording = false {
        didSet {
            if !isRecording {
                recordingModifierSides.removeAll()
                sawMultipleModifiers = false
            }
            updateTitle()
        }
    }
    private var recordingModifierSides: Set<VoiceInputModifier> = []
    private var sawMultipleModifiers = false
    private var recordingOwner: UUID?
    private var windowObservers: [NSObjectProtocol] = []

    init(hotkey: VoiceInputHotkeyPreset?, locale: Locale) {
        self.hotkey = hotkey
        self.locale = locale
        super.init(frame: .zero)
        bezelStyle = .rounded
        font = .monospacedSystemFont(ofSize: 10, weight: .medium)
        lineBreakMode = .byTruncatingTail
        updateTitle()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var acceptsFirstResponder: Bool { true }

    override func mouseDown(with event: NSEvent) {
        guard !isRecording else { return }
        guard window?.makeFirstResponder(self) == true else { return }
        recordingModifierSides.removeAll()
        sawMultipleModifiers = false
        recordingOwner = GlobalHotkeyManager.beginRecording()
        if let window {
            for name in [NSWindow.didResignKeyNotification, NSWindow.willCloseNotification] {
                windowObservers.append(NotificationCenter.default.addObserver(
                    forName: name, object: window, queue: .main
                ) { [weak self] _ in
                    MainActor.assumeIsolated { self?.stopRecording() }
                })
            }
        }
        isRecording = true
    }

    func stopRecording() {
        isRecording = false
        for observer in windowObservers { NotificationCenter.default.removeObserver(observer) }
        windowObservers.removeAll()
        if let owner = recordingOwner {
            recordingOwner = nil
            GlobalHotkeyManager.endRecording(owner)
        }
    }

    override func viewWillMove(toWindow newWindow: NSWindow?) {
        if newWindow !== window { stopRecording() }
        super.viewWillMove(toWindow: newWindow)
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard isRecording else { return super.performKeyEquivalent(with: event) }
        keyDown(with: event)
        return true
    }

    override func flagsChanged(with event: NSEvent) {
        guard isRecording else {
            super.flagsChanged(with: event)
            return
        }
        guard let modifier = VoiceInputModifier(keyCode: UInt32(event.keyCode)) else { return }

        let previousModifierSides = recordingModifierSides
        let modifiers = carbonModifiers(from: event.modifierFlags)
        if modifiers & modifier.carbonModifier == 0 {
            recordingModifierSides.remove(modifier)
        } else if let opposite = opposite(of: modifier),
                  recordingModifierSides.contains(modifier),
                  recordingModifierSides.contains(opposite) {
            recordingModifierSides.remove(modifier)
        } else {
            recordingModifierSides.insert(modifier)
        }
        if recordingModifierSides.count > 1 {
            sawMultipleModifiers = true
        }
        if previousModifierSides == [modifier],
           recordingModifierSides.isEmpty,
           !sawMultipleModifiers {
            record(
                VoiceInputHotkeyPreset(
                    keyCode: modifier.keyCode,
                    carbonModifiers: modifier.carbonModifier,
                    keyDisplayName: modifier.settingsDisplayName,
                    modifierSides: [modifier]
                )
            )
            return
        }
        updateTitle()
    }

    override func keyDown(with event: NSEvent) {
        guard isRecording else {
            super.keyDown(with: event)
            return
        }

        let modifiers = carbonModifiers(from: event.modifierFlags)
        if event.keyCode == 53, modifiers == 0 {
            stopRecording()
            return
        }
        record(VoiceInputHotkeyPreset(
            keyCode: UInt32(event.keyCode),
            carbonModifiers: modifiers,
            keyDisplayName: keyDisplayName(for: event),
            modifierSides: recordingModifierSides.isEmpty ? nil : recordingModifierSides
        ))
    }

    private func record(_ recordedHotkey: VoiceInputHotkeyPreset) {
        hotkey = recordedHotkey
        stopRecording()
        onRecord?(recordedHotkey)
        window?.makeFirstResponder(nil)
    }

    override func cancelOperation(_ sender: Any?) {
        if isRecording {
            stopRecording()
        } else {
            super.cancelOperation(sender)
        }
    }

    override func resignFirstResponder() -> Bool {
        let didResign = super.resignFirstResponder()
        if didResign, isRecording {
            stopRecording()
        }
        return didResign
    }

    /// Fits the recorded shortcut and both prompts, so a longer localization widens the field
    /// instead of truncating inside it. The floor keeps every language that fits — Chinese included
    /// — on the field's original width.
    var settledWidth: CGFloat {
        let bezelWidth = fittingSize.width - textWidth(title)
        let widest = [hotkey?.settingsDisplayName, loc("点击录制"), loc("按下组合键...")]
            .compactMap { $0 }
            .map(textWidth)
            .max() ?? 0
        return max(142, ceil(widest + bezelWidth))
    }

    private func textWidth(_ text: String) -> CGFloat {
        let font = font ?? .monospacedSystemFont(ofSize: 10, weight: .medium)
        return (text as NSString).size(withAttributes: [.font: font]).width
    }

    private func updateTitle() {
        guard isRecording else {
            title = hotkey?.settingsDisplayName ?? loc("点击录制")
            return
        }
        let modifierNames = VoiceInputModifier.allCases
            .filter(recordingModifierSides.contains)
            .map(\.settingsDisplayName)
        title = modifierNames.isEmpty
            ? loc("按下组合键...")
            : "\(modifierNames.joined(separator: " + ")) + ..."
    }

    private func loc(_ key: String) -> String {
        AppLocalization.string(key, locale: locale)
    }

    private func opposite(of modifier: VoiceInputModifier) -> VoiceInputModifier? {
        switch modifier {
        case .leftControl: .rightControl
        case .rightControl: .leftControl
        case .leftOption: .rightOption
        case .rightOption: .leftOption
        case .leftCommand: .rightCommand
        case .rightCommand: .leftCommand
        case .leftShift: .rightShift
        case .rightShift: .leftShift
        }
    }

    private func carbonModifiers(from flags: NSEvent.ModifierFlags) -> UInt32 {
        let flags = flags.intersection(.deviceIndependentFlagsMask)
        var modifiers: UInt32 = 0
        if flags.contains(.command) { modifiers |= 0x0100 }
        if flags.contains(.shift) { modifiers |= 0x0200 }
        if flags.contains(.option) { modifiers |= 0x0800 }
        if flags.contains(.control) { modifiers |= 0x1000 }
        return modifiers
    }

    private func keyDisplayName(for event: NSEvent) -> String {
        switch event.keyCode {
        case 36: "↩"
        case 48: "⇥"
        case 49: "␣"
        case 51: "⌫"
        case 53: "⎋"
        case 115: "↖"
        case 116: "⇞"
        case 117: "⌦"
        case 119: "↘"
        case 121: "⇟"
        case 123: "←"
        case 124: "→"
        case 125: "↓"
        case 126: "↑"
        default:
            event.charactersIgnoringModifiers?.uppercased() ?? "\(event.keyCode)"
        }
    }
}

private struct SettingsAppearancePreview: View {
    let mode: AppearanceMode

    var body: some View {
        ZStack {
            SettingsAppearanceWindowPreview(isDark: mode == .dark)
            if mode == .system {
                SettingsAppearanceWindowPreview(isDark: true)
                    .mask {
                        GeometryReader { geometry in
                            Path { path in
                                path.move(to: CGPoint(x: geometry.size.width, y: 0))
                                path.addLine(to: CGPoint(x: geometry.size.width, y: geometry.size.height))
                                path.addLine(to: CGPoint(x: 0, y: geometry.size.height))
                                path.closeSubpath()
                            }
                        }
                    }
            }
        }
        .accessibilityHidden(true)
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

enum SettingsSectionGroup: CaseIterable, Identifiable, Hashable {
    case basics
    case information
    case files
    case capture
    case aiAndVoice
    case sound
    case others
    case permissions
    case recommendationsAndUpdates

    var id: Self { self }

    var title: String {
        switch self {
        case .basics: "基础功能"
        case .information: "信息"
        case .sound: "声音"
        case .files: "工具"
        case .capture: "截图与录屏"
        case .aiAndVoice: "AI 与语音"
        case .others: "其他"
        case .permissions: "权限"
        case .recommendationsAndUpdates: "关于"
        }
    }
}

enum SettingsSection: String, CaseIterable, Identifiable {
    case general
    case features
    case info
    case workflow
    case clipboardAssistant
    case notifications
    case deviceAuthentication
    case applicationLock
    case dailyBriefing
    case mail
    case weather
    case informationOthers
    case screenshot
    case recording
    case pdfTools
    case imageTools
    case audioTools
    case ai
    case voice
    case keyboardSound
    case scheduledCleanup
    case saveLocations
    case download
    case networkProxy
    case pet
    case plugins
    case recommendations
    case permissions
    case updates

    var id: Self { self }

    var group: SettingsSectionGroup {
        switch self {
        case .general, .features: .basics
        case .info, .dailyBriefing, .notifications, .deviceAuthentication, .applicationLock, .workflow, .clipboardAssistant, .mail, .weather, .informationOthers: .information
        case .keyboardSound: .sound
        case .pdfTools, .imageTools, .audioTools: .files
        case .screenshot, .recording: .capture
        case .ai, .voice: .aiAndVoice
        case .download, .saveLocations, .scheduledCleanup, .networkProxy, .pet, .plugins, .recommendations: .others
        case .permissions: .permissions
        case .updates: .recommendationsAndUpdates
        }
    }

    /// AI and voice settings need room for their dense content.
    var prefersWideLayout: Bool {
        self == .ai || self == .voice
    }

    var title: String {
        switch self {
        case .general: "通用"
        case .features: "功能"
        case .keyboardSound: "键盘音效"
        case .clipboardAssistant: "快捷操作"
        case .screenshot: "截图"
        case .pdfTools: "PDF 工具"
        case .imageTools: "图片工具"
        case .audioTools: "音频工具"
        case .recording: "录屏"
        case .info: "灵动岛布局"
        case .dailyBriefing: "每日简报"
        case .notifications: "通知与关怀"
        case .deviceAuthentication: "Zisla 内容锁"
        case .applicationLock: "应用锁"
        case .workflow: "系统信息"
        case .mail: "邮件"
        case .ai: "AI"
        case .voice: "语音"
        case .pet: "宠物"
        case .download: "依赖组件"
        case .saveLocations: "保存位置"
        case .scheduledCleanup: "系统状态与清理"
        case .networkProxy: "网络"
        case .weather: "天气"
        case .informationOthers: "其他"
        case .permissions: "权限"
        case .updates: "反馈与更新"
        case .plugins: "插件"
        case .recommendations: "推荐"
        }
    }

    var symbol: String {
        switch self {
        case .general: "gearshape.fill"
        case .features: "switch.2"
        case .keyboardSound: "keyboard.badge.ellipsis"
        case .clipboardAssistant: "sparkles.rectangle.stack"
        case .screenshot: "camera.viewfinder"
        case .pdfTools: "doc.text.fill"
        case .imageTools: "photo.stack.fill"
        case .audioTools: "waveform.circle.fill"
        case .recording: "record.circle"
        case .info: "info.circle.fill"
        case .dailyBriefing: "doc.text.image"
        case .notifications: "heart.fill"
        case .deviceAuthentication: "lock.shield.fill"
        case .applicationLock: "app.badge.checkmark"
        case .workflow: "arrow.triangle.branch"
        case .mail: "envelope.fill"
        case .ai: "sparkles"
        case .voice: "mic.fill"
        case .pet: "pawprint.fill"
        case .download: "arrow.down.circle.fill"
        case .saveLocations: "folder.fill"
        case .scheduledCleanup: "calendar.badge.clock"
        case .networkProxy: "network"
        case .weather: "cloud.sun.fill"
        case .informationOthers: "ellipsis.circle.fill"
        case .permissions: "lock.shield"
        case .updates: "arrow.up.circle"
        case .plugins: "puzzlepiece.extension"
        case .recommendations: "sparkles"
        }
    }

    var iconColor: Color {
        switch self {
        case .general, .features, .informationOthers, .keyboardSound, .permissions, .deviceAuthentication, .applicationLock: Color(nsColor: .systemGray)
        case .info, .dailyBriefing, .mail, .saveLocations, .networkProxy, .weather: Color(nsColor: .systemBlue)
        case .clipboardAssistant, .screenshot, .imageTools, .ai, .plugins, .recommendations: Color(nsColor: .systemIndigo)
        case .notifications, .recording, .pdfTools, .audioTools, .voice, .scheduledCleanup: Color(nsColor: .systemRed)
        case .workflow, .download, .updates: Color(nsColor: .systemGreen)
        case .pet: Color(nsColor: .systemOrange)
        }
    }

    func iconColor(for symbol: String) -> Color {
        if let section = Self.allCases.first(where: { $0.symbol == symbol }) {
            return section.iconColor
        }
        if self == .keyboardSound,
           ["waveform", "speaker.wave.2", "arrow.uturn.backward", "waveform.path.ecg", "chart.bar.xaxis"].contains(symbol) {
            return iconColor
        }
        switch symbol {
        case "power", "power.circle.fill", "battery.100percent", "arrow.down.circle", "arrow.down.square.fill",
             "square.and.arrow.down", "arrow.triangle.2.circlepath", "arrow.triangle.branch", "checkmark.seal.fill":
            return Self.download.iconColor
        case "calendar", "calendar.badge.clock", "bell.fill", "bell.badge.fill", "bell.slash.fill":
            return Self.recording.iconColor
        case "heart.fill", "music.note", "music.note.list", "play.square.fill",
             "text.quote", "waveform", "speaker.wave.2":
            return Self.voice.iconColor
        case "folder", "folder.fill", "folder.badge.plus", "tray.full.fill", "tray.and.arrow.down":
            return Self.mail.iconColor
        case "clipboard", "clipboard.fill", "note.text", "wrench.and.screwdriver.fill", "wrench.and.screwdriver":
            return Color(nsColor: .systemOrange)
        case "camera.fill", "pin.fill", "sparkle":
            return Self.screenshot.iconColor
        case "doc.viewfinder":
            return Self.pdfTools.iconColor
        case "rectangle.stack":
            return Self.recording.iconColor
        case "doc.richtext", "terminal", "terminal.fill", "chevron.left.forwardslash.chevron.right", "hammer":
            return Self.ai.iconColor
        case "cpu", "chart.bar.fill", "chart.bar.xaxis", "chart.xyaxis.line",
             "gauge.with.dots.needle.67percent", "waveform.path.ecg", "display":
            return Self.info.iconColor
        case "character.bubble", "envelope", "link":
            return Self.mail.iconColor
        case "capsule", "viewfinder", "menubar.rectangle", "macwindow.on.rectangle", "lock.display",
             "rectangle.on.rectangle", "rectangle.on.rectangle.angled", "rectangle.topthird.inset.filled",
             "rectangle.bottomhalf.inset.filled", "rectangle.compress.vertical", "rectangle.split.2x1",
             "laptopcomputer.and.iphone", "keyboard", "computermouse", "hand.tap", "hand.draw.fill":
            return Self.general.iconColor
        case "shippingbox.fill":
            return Self.pet.iconColor
        default:
            return iconColor
        }
    }

    var subtitle: String {
        switch self {
        case .general: "调整语言、外观、启动与展开方式。"
        case .features: "集中开启或关闭所有功能模块。"
        case .keyboardSound: "键盘音效与输入统计。"
        case .clipboardAssistant: "复制、浏览器下载或 AirDrop 接收完成后显示下一步操作"
        case .screenshot: "启用截图、钉图与全局快捷键"
        case .pdfTools: "在设置中合并、拆分、加密与转换 PDF。"
        case .imageTools: "在本机压缩、转换、缩放与批量导出图片。"
        case .audioTools: "转换、剪辑与处理本地音频。"
        case .recording: "录制屏幕、编辑视频与保存项目。"
        case .info: "调整灵动岛功能顺序、模式与收起态展示优先级。"
        case .dailyBriefing: "设置每日简报的内容、模板与导出时间。"
        case .notifications: "配置锁屏信息、通知展示与关怀提醒。"
        case .deviceAuthentication: "锁定与解锁"
        case .applicationLock: "应用锁"
        case .workflow: "配置媒体播放与系统监控。"
        case .mail: "读取已配置的 Mail.app 账户并提醒新邮件"
        case .ai: "管理 AI CLI 与 Skills。"
        case .voice: "配置语音输入、整理模型与本机记录。"
        case .pet: "设置灵动岛内部的宠物形象。"
        case .download: "管理下载与文档转换所需组件。"
        case .saveLocations: "分别设置各类内容的默认保存位置。"
        case .scheduledCleanup: "管理电源模式与系统垃圾、剪贴板历史和废纸篓的定时清理。"
        case .networkProxy: "配置本地代理，用于更新、安装、下载与 GitHub 访问。"
        case .weather: "管理天气显示、地点和刷新。"
        case .informationOthers: "快捷键"
        case .permissions: "管理 zisla 使用的系统权限。"
        case .updates: "提交问题反馈、管理版本检查与自动更新。"
        case .plugins: "管理本机插件。"
        case .recommendations: "一键下载和更新精选效率、网络、开发与桌面工具。"
        }
    }

    func isVisible(settings: FeatureSettings, showsDeviceAuthenticationSettings: Bool = false) -> Bool {
        switch self {
        case .general, .features, .info, .dailyBriefing, .notifications, .workflow, .applicationLock, .informationOthers,
             .saveLocations, .scheduledCleanup, .networkProxy, .permissions:
            return true
        case .plugins:
            return true
        case .recommendations:
            return settings.recommendedToolsEnabled
        case .deviceAuthentication:
            return showsDeviceAuthenticationSettings
        case .keyboardSound:
            return settings.keyboardEnabled
        case .clipboardAssistant:
            return settings.clipboardAssistantEnabled
        case .screenshot:
            return settings.screenshotEnabled
        case .pdfTools:
            return settings.pdfToolsEnabled
        case .imageTools:
            return settings.imageToolsEnabled
        case .audioTools:
            return settings.audioToolsEnabled
        case .recording:
            return settings.screenRecordingEnabled
        case .mail:
            return settings.mailEnabled
        case .ai:
            return settings.aiProgressEnabled
        case .voice:
            return settings.voiceInputEnabled
        case .pet:
            return settings.petEnabled
        case .download:
            return settings.downloaderEnabled || settings.pdfToolsEnabled || settings.imageToolsEnabled
        case .weather:
            return settings.weatherEnabled
        case .updates:
            return settings.updateChecksEnabled
        }
    }
}

struct SettingsSidebar: View {
    @ObservedObject var input: SettingsInput
    let settings: FeatureSettings
    var showsDeviceAuthenticationSettings = false
    let appVersion: String
    var settingsSearchFieldFocused: FocusState<Bool>.Binding
    let onSelect: (SettingsSection) -> Void
    let onSubmitSearch: () -> Void
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.locale) private var locale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var sectionSelectionNamespace

    private var visibleSections: [SettingsSection] {
        SettingsSection.allCases.filter { $0.isVisible(settings: settings, showsDeviceAuthenticationSettings: showsDeviceAuthenticationSettings) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            settingsSearchField

            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    ForEach(SettingsSectionGroup.allCases) { group in
                        let sections = visibleSections.filter { $0.group == group }
                        if !sections.isEmpty {
                            VStack(alignment: .leading, spacing: 5) {
                                AppLocalizedText(group.title)
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundStyle(.secondary)
                                    .padding(.horizontal, 10)
                                    .padding(.bottom, 2)
                                ForEach(sections) { section in
                                    sidebarButton(section)
                                }
                            }
                        }
                    }
                }
                .padding(.vertical, 4)
                .padding(.trailing, 20)
                .background(SidebarDocumentWidth().frame(width: 0, height: 0))
            }
            .scrollIndicators(.visible)
            .thinScrollChrome(visibleWhenScrollable: true)
            .padding(.top, 18)
            .animation(reduceMotion ? nil : ZislaMotion.selection, value: input.selection)

            Spacer(minLength: 12)

            HStack(spacing: 6) {
                Text(AppLocalization.format("版本 %@", locale: locale, [appVersion]))
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(.tertiary)
                    .fitsSingleLine(0.7)
                Spacer(minLength: 0)
                Button {
                    NSApp.terminate(nil)
                } label: {
                    HStack(spacing: 6) {
                        IconButtonLabel(
                            symbol: "power",
                            size: .compact,
                            showsInactiveBackground: false
                        )
                        Text(AppLocalization.string("退出", locale: locale))
                            .font(.system(size: 11, weight: .medium))
                            .fitsSingleLine(0.7)
                    }
                    .padding(.trailing, 7)
                    .background(Color.fillControl)
                    .clipShape(Capsule())
                    .contentShape(Capsule())
                }
                .buttonStyle(PressableStyle(hoverScale: 1.018, pressedScale: 0.965))
                .help(AppLocalization.string("退出应用", locale: locale))
                .accessibilityLabel(AppLocalization.string("退出应用", locale: locale))
            }
            .frame(maxWidth: .infinity)
        }
        .padding(12)
        .frame(maxWidth: .infinity)
        .frame(maxHeight: .infinity, alignment: .topLeading)
        .background(Color.primary.opacity(colorScheme == .dark ? 0.035 : 0.025))
    }

    private func sidebarButton(_ section: SettingsSection) -> some View {
        Button {
            onSelect(section)
        } label: {
            HStack(spacing: 10) {
                Image(systemName: section.symbol)
                    .font(.system(size: section == .keyboardSound ? 13 : 15, weight: .medium))
                    .foregroundStyle(.white)
                    .frame(width: 24, height: 24)
                    .background(section.iconColor, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                AppLocalizedText(section.title)
                    .font(.system(size: 13, weight: .medium))
                    .fitsLines(2, minScale: 0.85)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)
            .frame(minHeight: 38)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle(hoverScale: 1.018, pressedScale: 0.965))
        .foregroundStyle(input.selection == section ? Color.accentColor : Color.primary)
        .background {
            if input.selection == section {
                SettingsTintedBackground(cornerRadius: 8)
                    .matchedGeometryEffect(id: "settings-section-selection", in: sectionSelectionNamespace)
            }
        }
        .accessibilityLabel(AppLocalization.format("%@设置", locale: locale, [AppLocalization.string(section.title, locale: locale)]))
        .accessibilityAddTraits(input.selection == section ? .isSelected : [])
    }

    private struct SidebarDocumentWidth: NSViewRepresentable {
        func makeNSView(context: Context) -> Marker { Marker() }
        func updateNSView(_ view: Marker, context: Context) { view.updateWidthConstraint() }

        final class Marker: NSView {
            private var widthConstraint: NSLayoutConstraint?
            private var previousAutoresizingMaskTranslation = false

            override func viewDidMoveToWindow() {
                super.viewDidMoveToWindow()
                updateWidthConstraint()
            }

            func updateWidthConstraint() {
                let scroll = window == nil ? nil : enclosingScrollView
                let document = scroll?.documentView
                let clip = scroll?.contentView
                guard widthConstraint?.firstItem !== document || widthConstraint?.secondItem !== clip else { return }

                if let previous = widthConstraint?.firstItem as? NSView {
                    widthConstraint?.isActive = false
                    previous.translatesAutoresizingMaskIntoConstraints = previousAutoresizingMaskTranslation
                }
                widthConstraint = nil
                guard let document, let clip else { return }
                // The legacy scrollbar occupies part of SwiftUI's proposed document width.
                previousAutoresizingMaskTranslation = document.translatesAutoresizingMaskIntoConstraints
                document.translatesAutoresizingMaskIntoConstraints = false
                widthConstraint = document.widthAnchor.constraint(equalTo: clip.widthAnchor)
                widthConstraint?.isActive = true
            }
        }
    }

    private var settingsSearchField: some View {
        HStack(spacing: 5) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
            TextField(AppLocalization.string("搜索设置", locale: locale), text: $input.settingsQuery)
                .textFieldStyle(.plain)
                .focused(settingsSearchFieldFocused)
                .accessibilityIdentifier("settings-search-field")
                .accessibilityLabel(AppLocalization.string("搜索设置", locale: locale))
                .onSubmit {
                    onSubmitSearch()
                }
                .onExitCommand { input.settingsQuery = "" }
            if !input.settingsQuery.isEmpty {
                Button {
                    input.settingsQuery = ""
                    settingsSearchFieldFocused.wrappedValue = true
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help(AppLocalization.string("清除", locale: locale))
                .accessibilityLabel(AppLocalization.string("清除", locale: locale))
            }
        }
        .font(.system(size: 13))
        .padding(.horizontal, 10)
        .frame(height: 34)
        .background(Color.fillControl, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.5)
        }
    }
}

@MainActor
final class SettingsInput: ObservableObject {
    let imageTools = ImageToolsModel()
    let imageRecognition = ImageToolsRecognitionModel()

    private struct Destination: Equatable {
        let section: SettingsSection
        let searchTarget: SettingsSearchAnchor?
        let voicePage: VoiceSettingsPage?
    }

    @Published var selection: SettingsSection = .general {
        didSet {
            if selection != oldValue {
                searchTarget = nil
                recordDestination()
            }
        }
    }
    @Published var voicePage: VoiceSettingsPage = .settings {
        didSet {
            if voicePage != oldValue && selection == .voice {
                searchTarget = nil
                recordDestination()
            }
        }
    }
    @Published var isSidebarVisible = true
    @Published var weatherQuery = ""
    @Published var settingsQuery = "" {
        didSet {
            // The native field editor can write the cleared value again after selecting a result.
            if settingsQuery != oldValue { searchTarget = nil }
        }
    }
    @Published var searchTarget: SettingsSearchAnchor? {
        didSet {
            if case .imageOperation(let operation) = searchTarget {
                selectImageOperation(operation)
                if operation != selectedImageOperation { searchTarget = .imageOperation(selectedImageOperation) }
            }
        }
    }
    @Published private(set) var selectedImageOperation: ImageToolOperation = .compress
    @Published var imageOptions = ImageToolsPendingOptions()
    @Published var pendingTrashCleanupPolicy: VoiceRecordingCleanupPolicy?
    private var history = [Destination(section: .general, searchTarget: nil, voicePage: nil)]
    private var historyIndex = 0
    private var isRestoringDestination = false

    var isSearching: Bool {
        !settingsQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var selectedPDFOperation: PDFToolOperation {
        if case .pdfOperation(let operation) = searchTarget { return operation }
        return .merge
    }

    func selectImageOperation(_ operation: ImageToolOperation) {
        guard operation != selectedImageOperation, !imageTools.isProcessing, !imageRecognition.isProcessing else { return }
        imageTools.discardResults()
        imageTools.discardEdits()
        imageTools.message = nil
        imageRecognition.clear()
        selectedImageOperation = operation
        searchTarget = .imageOperation(operation)
        recordDestination()
    }

    var selectedAudioOperation: AudioToolOperation {
        if case .audioOperation(let operation) = searchTarget { return operation }
        return .convert
    }

    func select(_ section: SettingsSection, searchTarget: SettingsSearchAnchor? = nil) {
        isRestoringDestination = true
        selection = section
        settingsQuery = ""
        if section == .voice && searchTarget != nil {
            voicePage = .settings
        }
        self.searchTarget = searchTarget
        isRestoringDestination = false
        recordDestination()
    }

    func requestTrashCleanupPolicy(_ policy: VoiceRecordingCleanupPolicy, settings: inout FeatureSettings) {
        if settings.trashCleanupPolicy == .never && policy != .never {
            pendingTrashCleanupPolicy = policy
        } else {
            pendingTrashCleanupPolicy = nil
            settings.trashCleanupPolicy = policy
        }
    }

    func confirmTrashCleanupPolicy(settings: inout FeatureSettings) {
        guard let policy = pendingTrashCleanupPolicy else { return }
        pendingTrashCleanupPolicy = nil
        settings.trashCleanupPolicy = policy
    }

    func canNavigate(backward: Bool, settings: FeatureSettings, showsDeviceAuthenticationSettings: Bool = false) -> Bool {
        destinationIndex(backward: backward, settings: settings, showsDeviceAuthenticationSettings: showsDeviceAuthenticationSettings) != nil
    }

    func navigate(backward: Bool, settings: FeatureSettings, showsDeviceAuthenticationSettings: Bool = false) {
        guard let index = destinationIndex(backward: backward, settings: settings,
                                           showsDeviceAuthenticationSettings: showsDeviceAuthenticationSettings) else { return }
        let destination = history[index]
        isRestoringDestination = true
        selection = destination.section
        settingsQuery = ""
        if let page = destination.voicePage { voicePage = page }
        searchTarget = destination.searchTarget
        historyIndex = index
        isRestoringDestination = false
    }

    private func recordDestination() {
        guard !isRestoringDestination else { return }
        let destination = Destination(
            section: selection,
            searchTarget: searchTarget,
            voicePage: selection == .voice ? voicePage : nil
        )
        guard history[historyIndex] != destination else { return }
        history.removeSubrange((historyIndex + 1)..<history.count)
        history.append(destination)
        historyIndex = history.count - 1
    }

    private func destinationIndex(backward: Bool, settings: FeatureSettings, showsDeviceAuthenticationSettings: Bool) -> Int? {
        stride(
            from: historyIndex + (backward ? -1 : 1),
            to: backward ? -1 : history.count,
            by: backward ? -1 : 1
        ).first { index in
            history[index].section.isVisible(settings: settings, showsDeviceAuthenticationSettings: showsDeviceAuthenticationSettings)
                && history[index] != history[historyIndex]
        }
    }
}

enum VoiceSettingsPage: String, CaseIterable, Identifiable {
    case settings
    case history

    var id: Self { self }

    var title: String {
        switch self {
        case .settings: "语音设置"
        case .history: "语音记录"
        }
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

private struct ReorderDropDelegate<Item: Equatable>: DropDelegate {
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
