import AppKit
import SwiftUI
import UniformTypeIdentifiers
import ZislaCore
import ZislaKit

struct AgentChannelIconView: View {
    let icon: AgentChannelIcon?
    var size: CGFloat = 24

    var body: some View {
        Group {
            if let data = icon?.decodedImageData, let image = NSImage(data: data) {
                Image(nsImage: image)
                    .resizable()
                    .scaledToFit()
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            } else if case let .symbol(name) = icon, !name.isEmpty {
                Image(systemName: name)
                    .font(.system(size: size * 0.56, weight: .medium))
                    .foregroundStyle(.primary)
            } else {
                Image(systemName: "cube")
                    .font(.system(size: size * 0.56, weight: .medium))
                    .foregroundStyle(.secondary)
            }
        }
        .frame(width: size, height: size)
        .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
    }
}

struct AIRemoteProviderEditorView: View {
    private static let builtInSymbols = [
        "cube", "sparkles", "cpu", "bolt.fill", "network", "cloud.fill",
        "server.rack", "globe", "waveform", "brain.head.profile", "terminal",
    ]

    @ObservedObject var store: AIAgentStore
    let channelID: UUID
    let onClose: () -> Void

    @Environment(\.islandVisualStyle) private var visualStyle
    @Environment(\.islandHaptic) private var haptic
    @State private var name = ""
    @State private var protocolKind = AgentChannelProtocol.openAICompatible
    @State private var baseURL = ""
    @State private var apiKey = ""
    @State private var showKey = false
    @State private var accountName = ""
    @State private var icon: AgentChannelIcon?
    @State private var modelsText = ""
    @State private var modelContextWindows: [String: Int] = [:]
    @State private var probeModel = ""
    @State private var isDetecting = false
    @State private var isTestingModels = false
    @State private var isFetchingModels = false
    @State private var isFetchingIcon = false
    @State private var showModelPopover = false
    @State private var fetchedModels: [(name: String, contextWindow: Int?)] = []
    @State private var detectionResults: [AIAgentProtocolDetector.ProtocolDetectionResult] = []
    @State private var modelTestResults: [AIAgentProtocolDetector.ModelTestResult] = []
    @State private var statusMessage: String?
    @State private var iconError: String?
    @State private var didLoad = false

    private var parsedModels: [String] {
        AgentChannel.parseModelList(modelsText)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                AppLocalizedText("编辑远端模型")
                    .font(.system(size: 14, weight: .semibold))
                Spacer()
                Button(AppLocalization.text("取消"), action: onClose)
                Button(AppLocalization.text("保存")) {
                    save()
                    onClose()
                }
                .buttonStyle(SettingsTintedButtonStyle())
                .disabled(baseURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }

            Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 14, verticalSpacing: 12) {
                GridRow {
                    fieldLabel("名称")
                    TextField(AppLocalization.text("例如 My Relay"), text: $name)
                        .textFieldStyle(SettingsGlassTextFieldStyle())
                }

                GridRow(alignment: .top) {
                    fieldLabel("Base URL")
                        .padding(.top, 5)
                    VStack(alignment: .leading, spacing: 8) {
                        DraggableGlassSelector(
                            selection: $protocolKind,
                            options: Array(AgentChannelProtocol.allCases),
                            selectionID: "ai-provider-protocol-selection",
                            usesLiquidGlass: visualStyle == .transparent,
                            accessibilityLabel: { AppLocalization.text($0.displayName) },
                            onDragSelectionChange: { haptic(.alignment) }
                        ) { kind, isActive in
                            Text(AppLocalization.text(kind.displayName))
                                .font(.system(size: 11, weight: isActive ? .semibold : .medium))
                                .foregroundStyle(isActive ? Color.primary : Color.secondary)
                                .padding(.horizontal, 10)
                                .frame(minHeight: 24)
                                .fitsSingleLine()
                        }
                        .onChange(of: protocolKind) { _, next in
                            let trimmed = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
                            if !trimmed.isEmpty {
                                baseURL = AIAgentProtocolDetector.normalizeBaseURL(trimmed, for: next)
                            }
                        }

                        TextField("https://.../v1", text: $baseURL)
                            .textFieldStyle(SettingsGlassTextFieldStyle())
                            .font(.system(.body, design: .monospaced))

                        HStack(spacing: 8) {
                            Button {
                                Task { await detectProtocols() }
                            } label: {
                                if isDetecting {
                                    ProgressView().controlSize(.mini)
                                } else {
                                    Text(AppLocalization.text("检测协议"))
                                }
                            }
                            .keepsIntrinsicWidth()
                            .disabled(isDetecting || baseURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                            TextField(AppLocalization.text("试用的模型 · 留空则从供应商的模型列表中挑选"), text: $probeModel)
                                .textFieldStyle(SettingsGlassTextFieldStyle())

                            Button {
                                Task { await testSelectedModels() }
                            } label: {
                                if isTestingModels {
                                    ProgressView().controlSize(.mini)
                                } else {
                                    Text(AppLocalization.text("逐个检测已选模型"))
                                }
                            }
                            .keepsIntrinsicWidth()
                            .disabled(isTestingModels || parsedModels.isEmpty || baseURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        }

                        if !detectionResults.isEmpty {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 6) {
                                    ForEach(detectionResults) { item in
                                        Button {
                                            if item.supported {
                                                protocolKind = item.protocolKind
                                                baseURL = item.normalizedBaseURL
                                            }
                                        } label: {
                                            HStack(spacing: 4) {
                                                Image(systemName: item.supported ? "checkmark.circle.fill" : "xmark.circle.fill")
                                                    .foregroundStyle(item.supported ? Color.green : Color.secondary)
                                                Text(AppLocalization.text(item.protocolKind.displayName))
                                                if let code = item.statusCode {
                                                    Text(verbatim: "\(code)").foregroundStyle(.secondary)
                                                }
                                                if let ms = item.latencyMilliseconds, item.supported {
                                                    Text(verbatim: "\(ms)ms").foregroundStyle(.secondary)
                                                }
                                            }
                                            .font(.system(size: 10, weight: .medium))
                                            .padding(.horizontal, 8)
                                            .padding(.vertical, 3)
                                            .background(Color.primary.opacity(item.supported ? 0.09 : 0.04), in: Capsule())
                                        }
                                        .buttonStyle(.plain)
                                        .help(item.detail ?? item.normalizedBaseURL)
                                    }
                                }
                            }
                        }

                        if !modelTestResults.isEmpty {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 6) {
                                    ForEach(modelTestResults) { result in
                                        HStack(spacing: 4) {
                                            Image(systemName: result.succeeded ? "checkmark.circle.fill" : "xmark.circle.fill")
                                                .foregroundStyle(result.succeeded ? Color.green : Color.orange)
                                            Text(verbatim: result.model)
                                            if let ms = result.latencyMilliseconds, result.succeeded {
                                                Text(verbatim: "\(ms)ms").foregroundStyle(.secondary)
                                            }
                                        }
                                        .font(.system(size: 10))
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 3)
                                        .background(Color.primary.opacity(0.05), in: Capsule())
                                        .help(result.detail ?? result.model)
                                    }
                                }
                            }
                        }
                    }
                }

                GridRow(alignment: .top) {
                    fieldLabel("API 密钥")
                        .padding(.top, 5)
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 8) {
                            Group {
                                if showKey {
                                    TextField(AppLocalization.text("粘贴 API 密钥"), text: $apiKey)
                                } else {
                                    SecureField(AppLocalization.text("粘贴 API 密钥"), text: $apiKey)
                                }
                            }
                            .textFieldStyle(SettingsGlassTextFieldStyle())
                            .font(.system(.body, design: .monospaced))

                            Button(AppLocalization.text(showKey ? "隐藏" : "显示")) {
                                showKey.toggle()
                            }
                            .buttonStyle(.borderless)
                            .keepsIntrinsicWidth()
                        }
                        TextField(AppLocalization.text("名称（可选），例如 团队"), text: $accountName)
                            .textFieldStyle(SettingsGlassTextFieldStyle())
                    }
                }

                GridRow {
                    fieldLabel("图标")
                    HStack(spacing: 8) {
                        AgentChannelIconView(icon: icon, size: 28)
                        Button(AppLocalization.text("选择图片...")) {
                            chooseIconImage()
                        }
                        Button {
                            Task { await fetchSiteIcon() }
                        } label: {
                            if isFetchingIcon {
                                ProgressView().controlSize(.mini)
                            } else {
                                Text(AppLocalization.text("获取图标"))
                            }
                        }
                        .disabled(isFetchingIcon || baseURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                        Menu(AppLocalization.text("内置图标")) {
                            Button(AppLocalization.text("默认")) { icon = nil }
                            Divider()
                            ForEach(Self.builtInSymbols, id: \.self) { symbol in
                                Button {
                                    icon = .symbol(symbol)
                                } label: {
                                    Label(symbol, systemImage: symbol)
                                }
                            }
                        }
                        .menuStyle(.borderlessButton)
                        .fixedSize()

                        if let iconError {
                            Text(verbatim: iconError)
                                .font(.caption)
                                .foregroundStyle(.orange)
                                .lineLimit(1)
                        }
                        Spacer(minLength: 0)
                    }
                }

                GridRow(alignment: .top) {
                    fieldLabel("模型")
                        .padding(.top, 5)
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 8) {
                            TextField(AppLocalization.text("模型 ID，逗号分隔 · 例如 gpt-5.5, claude-sonnet-5"), text: $modelsText)
                                .textFieldStyle(SettingsGlassTextFieldStyle())
                                .font(.system(.body, design: .monospaced))

                            Button {
                                Task { await fetchModels() }
                            } label: {
                                if isFetchingModels {
                                    ProgressView().controlSize(.mini)
                                } else {
                                    Text(AppLocalization.text("获取模型"))
                                }
                            }
                            .keepsIntrinsicWidth()
                            .disabled(isFetchingModels || baseURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                            .popover(isPresented: $showModelPopover, arrowEdge: .bottom) {
                                modelPickerPopover
                            }

                            Button {
                                Task { await testSelectedModels() }
                            } label: {
                                if isTestingModels {
                                    ProgressView().controlSize(.mini)
                                } else {
                                    Text(AppLocalization.text("测试模型"))
                                }
                            }
                            .keepsIntrinsicWidth()
                            .disabled(isTestingModels || parsedModels.isEmpty || baseURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        }

                        if !parsedModels.isEmpty {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 6) {
                                    ForEach(parsedModels, id: \.self) { modelID in
                                        HStack(spacing: 4) {
                                            Text(verbatim: modelID).font(.system(size: 10, design: .monospaced))
                                            if let window = contextWindow(for: modelID) {
                                                Text(verbatim: AIContextWindowEstimator.formatTokens(window))
                                                    .font(.system(size: 9, weight: .semibold))
                                                    .foregroundStyle(.secondary)
                                                    .padding(.horizontal, 4)
                                                    .padding(.vertical, 1)
                                                    .background(Color.primary.opacity(0.08), in: Capsule())
                                            }
                                        }
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 3)
                                        .background(Color.primary.opacity(0.05), in: Capsule())
                                    }
                                }
                            }
                        }

                        if let statusMessage {
                            Text(verbatim: statusMessage)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
        .padding(18)
        .frame(width: 660)
        .onAppear(perform: load)
    }

    private var modelPickerPopover: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(AppLocalization.text("获取模型"))
                .font(.headline)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 4) {
                    ForEach(fetchedModels, id: \.name) { entry in
                        let selected = parsedModels.contains(entry.name)
                        Button {
                            toggleModel(entry.name, contextWindow: entry.contextWindow)
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: selected ? "checkmark.square.fill" : "square")
                                    .foregroundStyle(selected ? Color.accentColor : Color.secondary)
                                Text(verbatim: entry.name)
                                    .font(.system(size: 11, design: .monospaced))
                                    .lineLimit(1)
                                Spacer(minLength: 8)
                                if let window = entry.contextWindow {
                                    Text(verbatim: AIContextWindowEstimator.formatTokens(window))
                                        .font(.system(size: 10, weight: .medium))
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .frame(maxHeight: 280)
            HStack {
                Spacer()
                Button(AppLocalization.text("完成")) { showModelPopover = false }
            }
        }
        .padding(14)
        .frame(width: 360)
    }

    private func fieldLabel(_ key: String) -> some View {
        AppLocalizedText(key)
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(.secondary)
            .frame(width: 72, alignment: .trailing)
    }

    private func contextWindow(for modelID: String) -> Int? {
        modelContextWindows[modelID] ?? AIContextWindowEstimator.inferFromModelName(modelID)
    }

    private func load() {
        guard !didLoad, let channel = store.channel(id: channelID) else { return }
        didLoad = true
        name = channel.name
        protocolKind = channel.protocolKind
        baseURL = channel.endpointGroups.first?.baseURLs.first ?? ""
        icon = channel.icon
        modelsText = channel.effectiveModels.joined(separator: ", ")
        modelContextWindows = channel.modelContextWindows
        if let accountID = channel.endpointGroups.first?.accountIDs.first,
           let account = store.account(id: accountID) {
            accountName = account.name
            apiKey = (try? store.secret(for: account)) ?? ""
        }
    }

    private func save() {
        guard var channel = store.channel(id: channelID) else { return }
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalizedURL = AIAgentProtocolDetector.normalizeBaseURL(baseURL, for: protocolKind)
        let selectedModels = parsedModels
        channel.name = trimmedName.isEmpty ? channel.name : trimmedName
        channel.protocolKind = protocolKind
        channel.models = selectedModels
        channel.defaultModel = selectedModels.first ?? ""
        channel.modelContextWindows = modelContextWindows.filter { selectedModels.contains($0.key) && $0.value > 0 }
        channel.icon = icon

        var accountID: UUID?
        if let existingID = channel.endpointGroups.first?.accountIDs.first,
           var account = store.account(id: existingID) {
            let trimmedAccountName = accountName.trimmingCharacters(in: .whitespacesAndNewlines)
            account.name = trimmedAccountName.isEmpty ? channel.name : trimmedAccountName
            account.provider = channel.name
            account.credentialKind = .apiKey
            try? store.upsertAccount(account)
            if !apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                try? store.replaceSecret(apiKey.trimmingCharacters(in: .whitespacesAndNewlines), for: account.id)
            }
            accountID = account.id
        } else if !apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let trimmedAccountName = accountName.trimmingCharacters(in: .whitespacesAndNewlines)
            let created = AgentAccount(name: trimmedAccountName.isEmpty ? channel.name : trimmedAccountName, provider: channel.name)
            try? store.upsertAccount(created, secret: apiKey.trimmingCharacters(in: .whitespacesAndNewlines))
            accountID = created.id
        }

        let urls = AgentEndpointGroup.normalizedURLs([normalizedURL])
        let accountIDs = accountID.map { [$0] } ?? []
        if channel.endpointGroups.isEmpty {
            channel.endpointGroups.append(AgentEndpointGroup(name: AppLocalization.text("默认端点"), baseURLs: urls, accountIDs: accountIDs))
        } else {
            channel.endpointGroups[0].baseURLs = urls
            if !accountIDs.isEmpty {
                channel.endpointGroups[0].accountIDs = accountIDs
            }
        }
        store.upsertChannel(channel)
    }

    private func toggleModel(_ modelID: String, contextWindow: Int?) {
        var list = parsedModels
        if let index = list.firstIndex(of: modelID) {
            list.remove(at: index)
        } else {
            list.append(modelID)
            if let contextWindow, contextWindow > 0 {
                modelContextWindows[modelID] = contextWindow
            }
        }
        modelsText = list.joined(separator: ", ")
    }

    private func detectProtocols() async {
        isDetecting = true
        statusMessage = nil
        defer { isDetecting = false }
        let results = await AIAgentProtocolDetector().detectProtocols(
            baseURL: baseURL,
            apiKey: apiKey.trimmingCharacters(in: .whitespacesAndNewlines),
            probeModel: probeModel,
            candidateModels: parsedModels
        )
        detectionResults = results
        if let first = results.first(where: \.supported), !results.contains(where: { $0.protocolKind == protocolKind && $0.supported }) {
            protocolKind = first.protocolKind
            baseURL = first.normalizedBaseURL
        }
    }

    private func testSelectedModels() async {
        isTestingModels = true
        statusMessage = nil
        defer { isTestingModels = false }
        modelTestResults = await AIAgentProtocolDetector().testModels(
            baseURL: baseURL,
            protocolKind: protocolKind,
            apiKey: apiKey.trimmingCharacters(in: .whitespacesAndNewlines),
            models: parsedModels
        )
    }

    private func fetchModels() async {
        isFetchingModels = true
        statusMessage = nil
        defer { isFetchingModels = false }
        let normalized = AIAgentProtocolDetector.normalizeBaseURL(baseURL, for: protocolKind)
        let route = AgentRoute(
            channelID: channelID,
            endpointGroupID: UUID(),
            accountID: UUID(),
            baseURL: normalized,
            protocolKind: protocolKind,
            model: ""
        )
        let catalog = await AIAgentModelCatalogService().fetch(
            route: route,
            apiKey: apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        )
        if catalog.models.isEmpty {
            statusMessage = catalog.detail ?? AppLocalization.text("未获取到可用模型")
            return
        }
        store.replaceModelCatalog(catalog)
        for (model, window) in catalog.contextWindows {
            modelContextWindows[model] = window
        }
        fetchedModels = catalog.models.map { name in
            (name: name, contextWindow: catalog.contextWindows[name] ?? AIContextWindowEstimator.inferFromModelName(name))
        }
        showModelPopover = true
    }

    private func chooseIconImage() {
        iconError = nil
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.png, .jpeg, .webP, .tiff, .gif]
        panel.allowsMultipleSelection = false
        WindowPlacement.prepareModal(panel, on: WindowPlacement.screenUnderMouse())
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let data = try Data(contentsOf: url)
            let normalized = try AIAgentIconService.normalizeImageData(data)
            icon = AgentChannelIcon.validatedImage(normalized)
        } catch {
            iconError = AppLocalization.text("无法读取图标")
        }
    }

    private func fetchSiteIcon() async {
        iconError = nil
        isFetchingIcon = true
        defer { isFetchingIcon = false }
        do {
            let normalized = try await AIAgentIconService.fetchFavicon(for: baseURL)
            icon = AgentChannelIcon.validatedImage(normalized)
        } catch {
            iconError = AppLocalization.text("无法获取图标")
        }
    }
}
