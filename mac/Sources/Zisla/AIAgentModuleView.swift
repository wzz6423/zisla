import SwiftUI
import ZislaCore
import ZislaKit

struct AIAgentModuleView: View {
    private static let configurableRemoteProtocols: [AgentChannelProtocol] = [
        .openAICompatible,
        .anthropicMessages,
    ]

    enum ConfigurationScope {
        case tools
        case localModels
        case remoteModels
    }

    @ObservedObject private var agent: AIAgentWorkspace
    private let configurationScope: ConfigurationScope
    private let localModelServerActions: LocalModelServerActionsState?
    @State private var pendingCLICommands: [AIAgentCLICommand] = []
    @State private var pendingCLIActionTitle = ""
    @State private var pendingCLIActionMessage = ""
    @State private var pendingCLIKinds: [AgentCLIKind] = []
    @State private var showCLIConfirmation = false

    init(
        model: AppModel,
        configurationScope: ConfigurationScope,
        localModelServerActions: LocalModelServerActionsState? = nil
    ) {
        _agent = ObservedObject(wrappedValue: model.aiAgent)
        self.configurationScope = configurationScope
        self.localModelServerActions = localModelServerActions
    }

    var body: some View {
        configurationContent
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .alert(pendingCLIActionTitle, isPresented: $showCLIConfirmation) {
                Button(AppLocalization.text("取消"), role: .cancel) {
                    pendingCLICommands = []
                    pendingCLIKinds = []
                }
                Button(AppLocalization.text("继续")) {
                    let commands = pendingCLICommands
                    guard !commands.isEmpty else { return }
                    pendingCLICommands = []
                    agent.startCLICommands(commands, title: pendingCLIActionTitle, kinds: pendingCLIKinds)
                    pendingCLIKinds = []
                }
            } message: {
                Text(pendingCLIActionMessage)
            }
    }

    @ViewBuilder
    private var configurationContent: some View {
        switch configurationScope {
        case .tools:
            toolsContent
        case .localModels:
            localModelContent
        case .remoteModels:
            channelContent
        }
    }

    private var channelContent: some View {
        let channels = agent.store.state.channels.filter { $0.officialCLI == nil }
        return VStack(alignment: .leading, spacing: 8) {
            ForEach(channels) { channel in
                remoteModelRow(channel)
            }
            emptyModelRow(
                title: channels.isEmpty ? AppLocalization.text("尚未配置远端模型") : AppLocalization.text("添加远端模型"),
                symbol: "cloud.slash",
                help: AppLocalization.text("添加远端模型"),
                action: addProvider
            )
        }
        .padding(3)
    }

    private func remoteModelRow(_ channel: AgentChannel) -> some View {
        HStack(spacing: 7) {
            Picker(AppLocalization.text("协议"), selection: channelProtocolBinding(channel.id)) {
                ForEach(Self.configurableRemoteProtocols, id: \.self) { proto in
                    Text(proto == .openAICompatible ? "OpenAI" : "Anthropic").tag(proto)
                }
            }
            .labelsHidden()
            .settingsGlassMenuPicker()
            .frame(width: 92)
            .accessibilityLabel(AppLocalization.text("协议"))
            TextField("URL", text: channelURLBinding(channel.id))
                .textFieldStyle(SettingsGlassTextFieldStyle())
                .font(.system(.body, design: .monospaced))
                .frame(minWidth: 140)
                .layoutPriority(1)
            SecureField("Key", text: channelSecretBinding(channel.id))
                .textFieldStyle(SettingsGlassTextFieldStyle())
                .frame(width: 125)
            TextField(AppLocalization.text("模型名"), text: channelModelBinding(channel.id))
                .textFieldStyle(SettingsGlassTextFieldStyle())
                .frame(width: 125)
            Picker("Effort", selection: channelEffortBinding(channel.id)) {
                ForEach(AgentModelEffort.allCases, id: \.self) { effort in
                    Text(AppLocalization.text(effort.displayName)).tag(effort)
                }
            }
            .labelsHidden()
            .settingsGlassMenuPicker()
            .frame(width: 84)
            .accessibilityLabel("Effort")
            Toggle("", isOn: channelEnabledBinding(channel.id))
                .labelsHidden()
                .toggleStyle(.switch)
                .accessibilityLabel(AppLocalization.text("启用远端模型"))
            Button {
                agent.store.removeChannel(id: channel.id)
            } label: {
                Image(systemName: "trash")
                    .frame(width: 24, height: 24)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(AppLocalization.text("删除远端模型"))
            .help(AppLocalization.text("删除远端模型"))
        }
        .padding(7)
        .background(Color.primary.opacity(0.05))
        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
    }

    private func addProvider() {
        _ = agent.store.createRemoteProvider(
            name: AppLocalization.text("远端模型 %ld", agent.store.state.channels.count + 1)
        )
    }

    private func primaryAccount(for channel: AgentChannel) -> AgentAccount? {
        guard let accountID = channel.endpointGroups.first?.accountIDs.first else { return nil }
        return agent.store.account(id: accountID)
    }

    private func attachAccount(_ accountID: UUID, to channelID: UUID) {
        guard agent.store.account(id: accountID) != nil else { return }
        updateChannel(channelID) { channel in
            if channel.endpointGroups.isEmpty {
                channel.endpointGroups.append(AgentEndpointGroup(
                    name: AppLocalization.text("默认端点"),
                    baseURLs: ["https://api.openai.com/v1"],
                    accountIDs: [accountID]
                ))
            } else if !channel.endpointGroups[0].accountIDs.contains(accountID) {
                channel.endpointGroups[0].accountIDs.insert(accountID, at: 0)
            }
        }
    }

    private var localModelContent: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(agent.store.state.localModels) { localModel in
                AILocalModelConfigurationRow(
                    store: agent.store,
                    model: localModel,
                    serverActions: localModelServerActions
                )
            }
            emptyModelRow(
                title: agent.store.state.localModels.isEmpty ? AppLocalization.text("尚未配置本地模型") : AppLocalization.text("添加本地模型"),
                symbol: "cpu",
                help: AppLocalization.text("添加本地模型"),
                action: addLocalModelConfiguration
            )
        }
        .padding(3)
    }

    private func emptyModelRow(
        title: String,
        symbol: String,
        help: String,
        action: @escaping () -> Void
    ) -> some View {
        HStack(spacing: 8) {
            Image(systemName: symbol)
                .foregroundStyle(.secondary)
            Text(title)
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
            Spacer()
            Button(action: action) {
                Image(systemName: "plus")
                    .frame(width: 24, height: 24)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(help)
            .help(help)
        }
        .padding(7)
        .background(Color.primary.opacity(0.05))
        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
    }

    private var toolsContent: some View {
        let installedKinds = cliKinds(installed: true)
        let missingKinds = cliKinds(installed: false)
        let installCommands = agent.commandsForCLIInstallation(missingKinds, update: false)
        let updateKinds = installedKinds
        let updateCommands = agent.commandsForCLIInstallation(updateKinds, update: true)
        let uninstallCommands = agent.commandsForCLIUninstallation(installedKinds)
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 5) {
                Text("CLI")
                    .font(.system(size: 11, weight: .semibold))
                Spacer()
                Button {
                    Task { await agent.refreshCLIs() }
                } label: {
                    Group {
                        if agent.isCheckingCLIs {
                            SpinningProgressRing(lineWidth: 1.8, size: 16)
                        } else {
                            Image(systemName: "arrow.clockwise")
                                .skeuomorphicSymbolMotion("arrow.clockwise")
                        }
                    }
                    .frame(width: 16, height: 16)
                    .contentShape(Rectangle())
                    .skeuomorphicHoverGroup()
                }
                .buttonStyle(.borderless)
                .help(AppLocalization.text("重新检测本机 CLI"))
                Button {
                    queueCLIAction(
                        title: "下载缺失 CLI？",
                        message: cliActionMessage(AppLocalization.text("将下载并安装"), kinds: missingKinds),
                        kinds: missingKinds,
                        commands: installCommands
                    )
                } label: {
                    Image(systemName: "arrow.down.circle")
                }
                .buttonStyle(.borderless)
                .disabled(installCommands.isEmpty)
                .help(AppLocalization.text("一键下载所有未安装的 CLI"))
                Button {
                    queueCLIAction(
                        title: "更新已安装 CLI？",
                        message: cliActionMessage(AppLocalization.text("将更新"), kinds: installedKinds),
                        kinds: installedKinds,
                        commands: updateCommands
                    )
                } label: {
                    Image(systemName: "arrow.up.circle")
                }
                .buttonStyle(.borderless)
                .disabled(updateCommands.isEmpty)
                .help(AppLocalization.text("一键更新所有已安装的 CLI"))
                Button(role: .destructive) {
                    queueCLIAction(
                        title: "卸载已安装 CLI？",
                        message: cliActionMessage(AppLocalization.text("将卸载"), kinds: installedKinds, isUninstall: true),
                        kinds: installedKinds,
                        commands: uninstallCommands
                    )
                } label: {
                    Image(systemName: "trash")
                }
                .buttonStyle(.borderless)
                .disabled(uninstallCommands.isEmpty)
                .help(AppLocalization.text("一键卸载所有受支持的 CLI"))
            }
            cliCommandGroup(title: "下载命令", commands: installCommands)
            cliCommandGroup(title: "更新命令", commands: updateCommands)

            HStack(alignment: .center, spacing: 9) {
                Image(systemName: "arrow.triangle.2.circlepath")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(Color.accentColor)
                    .frame(width: 28, height: 28)
                    .background(Color.fillControl)
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(AppLocalization.text("自动更新 CLI"))
                        .font(.system(size: 11, weight: .semibold))
                    Text(AppLocalization.text("选中每个cli后的自动更新选项后检测到新版本后自动执行更新；关闭后不再启动新任务，已开始的更新会完成"))
                        .font(.system(size: 9))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
            }
            .padding(8)
            .background(Color.primary.opacity(0.05))
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))

            if let progress = agent.cliCommandProgress {
                cliCommandProgressView(progress)
            }
            ForEach(AgentCLIKind.detectableCases, id: \.self) { kind in
                let status = agent.store.state.cliStatuses.first { $0.kind == kind }
                let isInstalled = status?.executablePath != nil
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        Text(kind.displayName).frame(width: 80, alignment: .leading)
                        VStack(alignment: .leading, spacing: 2) {
                            if isInstalled {
                                Text(status?.version ?? AppLocalization.text("已安装（版本未知）"))
                                    .font(.system(size: 10, design: .monospaced))
                                    .foregroundStyle(.primary)
                                if let path = status?.executablePath {
                                    Text(path)
                                        .font(.system(size: 9, design: .monospaced))
                                        .foregroundStyle(.tertiary)
                                        .fitsSingleLine()
                                        .truncationMode(.middle)
                                }
                            } else {
                                HStack(spacing: 5) {
                                    Text(AppLocalization.text("未安装"))
                                        .font(.system(size: 10, design: .monospaced))
                                        .foregroundStyle(.secondary)
                                    cliCommandRows(
                                        commands: agent.commandsForCLIInstallation([kind], update: false),
                                        paddingLeading: 0
                                    )
                                }
                            }
                        }
                        if isInstalled {
                            Spacer()
                        }
                        if AgentCLIKind.managedCases.contains(kind), isInstalled {
                            Toggle(AppLocalization.text("自动更新 %@", kind.displayName), isOn: Binding(
                                get: { agent.store.state.isCLIAutoUpdateEnabled(for: kind) },
                                set: { agent.setCLIAutoUpdateEnabled($0, for: kind) }
                            ))
                            .labelsHidden()
                            .toggleStyle(GlassCheckboxStyle(iconOnly: true))
                            .controlSize(.small)
                            .frame(width: 16)
                            .help(AppLocalization.text("自动更新 %@", kind.displayName))
                        }
                        HStack(spacing: 8) {
                            if AgentCLIKind.managedCases.contains(kind), isInstalled {
                                let update = agent.commandsForCLIInstallation([kind], update: true)
                                let availableUpdate = agent.cliUpdates.first { $0.kind == kind }
                                if agent.isCheckingCLIs {
                                    SpinningProgressRing(lineWidth: 1.8, size: 16)
                                        .frame(width: 16, height: 16)
                                        .help(AppLocalization.text("正在检查 %@ 更新", kind.displayName))
                                } else if let availableUpdate {
                                    Button {
                                        queueCLIAction(
                                            title: AppLocalization.text("更新 %@？", kind.displayName),
                                            message: AppLocalization.text("将 %@ 从 %@ 更新到 %@", kind.displayName, availableUpdate.installedVersion, availableUpdate.latestVersion),
                                            kinds: [kind],
                                            commands: update
                                        )
                                    } label: {
                                        Image(systemName: "arrow.up.circle")
                                    }
                                    .buttonStyle(.borderless)
                                    .foregroundStyle(Color.zislaInfo)
                                    .disabled(agent.isRunningCLICommands || update.isEmpty)
                                    .help(AppLocalization.text("已确认新版本 %@，更新 %@", availableUpdate.latestVersion, kind.displayName))
                                } else if status?.version != nil, kind != .kimi {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundStyle(kind == .grok && agent.grokUpdateState == .upToDate ? .green : .secondary)
                                        .help(kind == .grok && agent.grokUpdateState == .upToDate ? AppLocalization.text("Grok 已是最新版本") : AppLocalization.text("当前未检测到可用更新"))
                                } else {
                                    Button {
                                        queueCLIAction(
                                            title: AppLocalization.text("更新 %@？", kind.displayName),
                                            message: cliActionMessage(AppLocalization.text("将更新"), kinds: [kind]),
                                            kinds: [kind],
                                            commands: update
                                        )
                                    } label: {
                                        Image(systemName: "arrow.up.circle")
                                    }
                                    .buttonStyle(.borderless)
                                    .foregroundStyle(.secondary)
                                    .disabled(agent.isRunningCLICommands || update.isEmpty)
                                    .help(status?.version == nil ? AppLocalization.text("版本未知，可尝试更新 %@", kind.displayName) : AppLocalization.text("检查并升级 %@", kind.displayName))
                                }
                                let uninstall = agent.commandsForCLIUninstallation([kind])
                                Button(role: .destructive) {
                                    queueCLIAction(
                                        title: AppLocalization.text("卸载 %@？", kind.displayName),
                                        message: cliActionMessage(AppLocalization.text("将卸载"), kinds: [kind], isUninstall: true),
                                        kinds: [kind],
                                        commands: uninstall
                                    )
                                } label: {
                                    Image(systemName: "trash")
                                }
                                .buttonStyle(.borderless)
                                .disabled(agent.isRunningCLICommands || uninstall.isEmpty)
                                .help(AppLocalization.text("卸载 %@", kind.displayName))
                            } else if AgentCLIKind.managedCases.contains(kind) {
                                let install = agent.commandsForCLIInstallation([kind], update: false)
                                Button {
                                    queueCLIAction(
                                        title: AppLocalization.text("下载 %@？", kind.displayName),
                                        message: cliActionMessage(AppLocalization.text("将下载并安装"), kinds: [kind]),
                                        kinds: [kind],
                                        commands: install
                                    )
                                } label: {
                                    Image(systemName: "arrow.down.circle")
                                }
                                .buttonStyle(.borderless)
                                .disabled(install.isEmpty)
                                .help(AppLocalization.text("下载并安装 %@", kind.displayName))
                            }
                        }
                        .frame(width: isInstalled ? 40 : nil, alignment: .trailing)
                    }
                    if AgentCLIKind.managedCases.contains(kind), isInstalled {
                        cliCommandRows(
                            commands: agent.commandsForCLIInstallation([kind], update: true),
                            paddingLeading: 88
                        )
                    }
                }
                Divider()
            }

            SkillManagementView(agent: agent)
        }
        .padding(3)
        .task {
            await agent.refreshCLIs()
        }
    }

    private func cliKinds(installed: Bool) -> [AgentCLIKind] {
        AgentCLIKind.managedCases.filter { kind in
            let isInstalled = agent.store.state.cliStatuses.first { $0.kind == kind }?.executablePath != nil
            return isInstalled == installed
        }
    }

    private func cliActionMessage(
        _ action: String,
        kinds: [AgentCLIKind],
        isUninstall: Bool = false
    ) -> String {
        let separator = AppLocalization.text("、")
        let names = kinds.map(\.displayName).joined(separator: separator)
        let standaloneKinds = kinds.filter { $0 == .grok || $0 == .kimi }
        let uninstallNote = !standaloneKinds.isEmpty && isUninstall
            ? AppLocalization.text(
                "%@ 只会移除 CLI 可执行文件，保留账号和本地配置。",
                standaloneKinds.map(\.displayName).joined(separator: separator)
            )
            : AppLocalization.text("命令会在本机执行，完成后将重新检测安装状态。")
        return AppLocalization.text("%@：%@。%@", action, names, uninstallNote)
    }

    private func queueCLIAction(
        title: String,
        message: String,
        kinds: [AgentCLIKind],
        commands: [AIAgentCLICommand]
    ) {
        guard !commands.isEmpty else { return }
        pendingCLIActionTitle = title
        pendingCLIActionMessage = message
        pendingCLIKinds = kinds
        pendingCLICommands = commands
        showCLIConfirmation = true
    }

    private func cliCommandProgressView(_ progress: AIAgentCLICommandProgress) -> some View {
        HStack(spacing: 6) {
            switch progress.state {
            case .running, .succeeded:
                UpdateProgressCapsule(
                    title: cliCommandProgressTitle(progress),
                    symbol: "arrow.down",
                    phase: progress.state == .succeeded ? .completed : .working(progress.fractionCompleted),
                    compact: true
                )
            case .failed:
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                Text(cliCommandProgressTitle(progress))
                    .font(.system(size: 10, weight: .medium))
            }
            Spacer(minLength: 6)
            Text("\(progress.completedCount)/\(progress.totalCount)")
                .font(.system(size: 9, design: .monospaced))
                .foregroundStyle(.secondary)
                .frame(width: 24, alignment: .trailing)
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }

    private func cliCommandProgressTitle(_ progress: AIAgentCLICommandProgress) -> String {
        let action = progress.title
            .replacingOccurrences(of: "？", with: "")
            .replacingOccurrences(of: "?", with: "")
        switch progress.state {
        case .running: return AppLocalization.text("正在%@", action)
        case .succeeded: return AppLocalization.text("%@ 已完成", action)
        case .failed: return AppLocalization.text("%@ 失败", action)
        }
    }

    @ViewBuilder
    private func cliCommandGroup(title: String, commands: [AIAgentCLICommand]) -> some View {
        if !commands.isEmpty {
            VStack(alignment: .leading, spacing: 2) {
                AppLocalizedText(title)
                    .font(.system(size: 9, weight: .medium))
                    .foregroundStyle(.secondary)
                cliCommandRows(commands: commands, paddingLeading: 0)
            }
        }
    }

    @ViewBuilder
    private func cliCommandRows(
        commands: [AIAgentCLICommand],
        paddingLeading: CGFloat
    ) -> some View {
        ForEach(Array(commands.enumerated()), id: \.offset) { _, command in
            let commandText = formatCommandForDisplay(command)
            HStack(spacing: 4) {
                Text(commandText)
                    .font(.system(size: 9, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .fitsSingleLine()
                    .truncationMode(.tail)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(commandText, forType: .string)
                } label: {
                    Image(systemName: "doc.on.doc")
                        .font(.system(size: 9))
                }
                .buttonStyle(.borderless)
                .help(AppLocalization.text("复制命令"))
            }
            .padding(.leading, paddingLeading)
        }
    }

    private func formatCommandForDisplay(_ command: AIAgentCLICommand) -> String {
        let executable = command.executableURL.lastPathComponent
        let args = command.arguments.map(shellArgument).joined(separator: " ")
        return "\(executable) \(args)".trimmingCharacters(in: .whitespaces)
    }

    private func shellArgument(_ argument: String) -> String {
        let shellCharacters = CharacterSet(charactersIn: " \\t\\n\\\\'\\\"$`;&|<>*?()[]{}!~")
        guard argument.rangeOfCharacter(from: shellCharacters) != nil else { return argument }
        return "'\(argument.replacingOccurrences(of: "'", with: "'\\\\''"))'"
    }

    private func updateAccount(_ id: UUID, _ update: (inout AgentAccount) -> Void) {
        guard var account = agent.store.account(id: id) else { return }
        update(&account)
        try? agent.store.upsertAccount(account)
    }

    private func updateChannel(_ id: UUID, _ update: (inout AgentChannel) -> Void) {
        guard var channel = agent.store.channel(id: id) else { return }
        update(&channel)
        agent.store.upsertChannel(channel)
    }

    private func addLocalModelConfiguration() {
        let endpoint = AIEndpoint(
            name: AIEndpointKind.ollama.defaultEndpointName,
            baseURL: AIEndpointKind.ollama.defaultBaseURL,
            kind: .ollama
        )
        agent.store.upsertLocalModel(AIAgentLocalModel(
            name: endpoint.name,
            endpoint: endpoint,
            modelName: ""
        ))
    }

    private func channelModelBinding(_ id: UUID) -> Binding<String> {
        Binding(get: { agent.store.channel(id: id)?.defaultModel ?? "" }, set: { value in updateChannel(id) { $0.defaultModel = value } })
    }

    private func channelProtocolBinding(_ id: UUID) -> Binding<AgentChannelProtocol> {
        Binding(get: { agent.store.channel(id: id)?.protocolKind ?? .openAICompatible }, set: { value in updateChannel(id) { $0.protocolKind = value } })
    }

    private func channelEffortBinding(_ id: UUID) -> Binding<AgentModelEffort> {
        Binding(get: { agent.store.channel(id: id)?.effort ?? .high }, set: { value in updateChannel(id) { $0.effort = value } })
    }

    private func channelEnabledBinding(_ id: UUID) -> Binding<Bool> {
        Binding(get: { agent.store.channel(id: id)?.isEnabled ?? false }, set: { value in updateChannel(id) { $0.isEnabled = value } })
    }

    private func channelURLBinding(_ id: UUID) -> Binding<String> {
        Binding(
            get: { agent.store.channel(id: id)?.endpointGroups.first?.baseURLs.first ?? "" },
            set: { value in
                let baseURLs = AgentEndpointGroup.normalizedURLs([value])
                updateChannel(id) { channel in
                    if channel.endpointGroups.isEmpty {
                        channel.endpointGroups.append(AgentEndpointGroup(
                            name: AppLocalization.text("默认端点"),
                            baseURLs: baseURLs,
                            accountIDs: []
                        ))
                    } else {
                        channel.endpointGroups[0].baseURLs = baseURLs
                    }
                }
            }
        )
    }

    private func channelSecretBinding(_ id: UUID) -> Binding<String> {
        Binding(
            get: {
                guard let channel = agent.store.channel(id: id),
                      let account = primaryAccount(for: channel) else { return "" }
                return (try? agent.store.secret(for: account)) ?? ""
            },
            set: { value in
                guard !value.isEmpty,
                      let channel = agent.store.channel(id: id) else { return }
                let account: AgentAccount
                if let existing = primaryAccount(for: channel) {
                    account = existing
                } else {
                    let created = AgentAccount(name: channel.name, provider: channel.name)
                    do {
                        try agent.store.upsertAccount(created)
                    } catch {
                        return
                    }
                    attachAccount(created.id, to: id)
                    account = created
                }
                if account.credentialKind != .apiKey {
                    updateAccount(account.id) { $0.credentialKind = .apiKey }
                }
                try? agent.store.replaceSecret(value, for: account.id)
            }
        )
    }

    private func skillEnabledBinding(_ path: String) -> Binding<Bool> {
        Binding(
            get: { agent.store.state.skills.first { $0.path == path }?.isEnabled ?? false },
            set: { enabled in
                var skills = agent.store.state.skills
                guard let index = skills.firstIndex(where: { $0.path == path }) else { return }
                skills[index].isEnabled = enabled
                agent.store.replaceSkills(skills)
            }
        )
    }
}

private struct AILocalModelConfigurationRow: View {
    @ObservedObject var store: AIAgentStore
    let model: AIAgentLocalModel
    let serverActions: LocalModelServerActionsState?
    @State private var apiKey = ""
    @State private var credentialError: String?
    @StateObject private var discovery: LocalModelDiscoveryState

    init(
        store: AIAgentStore,
        model: AIAgentLocalModel,
        serverActions: LocalModelServerActionsState? = nil,
        discovery: @autoclosure @escaping () -> LocalModelDiscoveryState = LocalModelDiscoveryState()
    ) {
        self.store = store
        self.model = model
        self.serverActions = serverActions
        _discovery = StateObject(wrappedValue: discovery())
    }

    var body: some View {
        let discoveredModels = discovery.catalog?.models ?? []
        let hasDiscoveredModels = !discoveredModels.isEmpty
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 7) {
                Picker(AppLocalization.text("本地服务"), selection: Binding(
                    get: { model.endpoint.kind },
                    set: { kind in update { $0.selectEndpointKind(kind) } }
                )) {
                    ForEach(AIEndpointKind.allCases, id: \.self) { kind in
                        Text(kind.defaultEndpointName).tag(kind)
                    }
                }
                .labelsHidden()
                .settingsGlassMenuPicker()
                .frame(width: 105)
                .accessibilityLabel(AppLocalization.text("本地服务"))
                TextField(AppLocalization.text("URL / IP:端口"), text: Binding(
                    get: { model.endpoint.baseURL },
                    set: { value in update { $0.endpoint.baseURL = value } }
                ))
                .textFieldStyle(SettingsGlassTextFieldStyle())
                .font(.system(.body, design: .monospaced))
                .frame(minWidth: 140, maxWidth: 180)
                .layoutPriority(1)
                .accessibilityLabel(AppLocalization.text("URL / IP:端口"))
                SecureField(AppLocalization.text("API Key（可选）"), text: Binding(
                    get: { apiKey },
                    set: { value in
                        apiKey = value
                        discovery.cancel()
                        do {
                            try store.replaceLocalModelSecret(value, for: model.id)
                            credentialError = nil
                            discoverModels(delay: .milliseconds(350))
                        } catch {
                            credentialError = AppLocalization.text("无法保存模型凭据")
                        }
                    }
                ))
                .textFieldStyle(SettingsGlassTextFieldStyle())
                .frame(minWidth: 100, maxWidth: .infinity)
                .accessibilityLabel(AppLocalization.text("API Key（可选）"))
                .help(AppLocalization.text("默认无需 API Key；仅在本地服务启用认证时填写。"))
                HStack(spacing: 4) {
                    if discovery.isLoading {
                        ProgressView().controlSize(.mini)
                    }
                    if hasDiscoveredModels {
                        // Let the menu picker hug short model names so the API Key field stretches to fill
                        // the remaining space with zero surrounding whitespace.
                        Picker(AppLocalization.text("选择已发现的模型"), selection: Binding(
                            get: { model.modelName },
                            set: { value in update { $0.modelName = value } }
                        )) {
                            Text(AppLocalization.text("尚未选择模型")).tag("")
                            if !model.modelName.isEmpty, !discoveredModels.contains(where: { $0.name == model.modelName }) {
                                Text(model.modelName).tag(model.modelName)
                            }
                            ForEach(discoveredModels) { discovered in
                                Text(discovered.name).tag(discovered.name)
                            }
                        }
                        .labelsHidden()
                        .settingsGlassMenuPicker()
                        .layoutPriority(1)
                        .accessibilityLabel(AppLocalization.text("选择已发现的模型"))
                    } else {
                        TextField(AppLocalization.text("模型名"), text: Binding(
                            get: { model.modelName },
                            set: { value in update { $0.modelName = value } }
                        ))
                        .textFieldStyle(SettingsGlassTextFieldStyle())
                        .frame(minWidth: 160, maxWidth: .infinity)
                        .accessibilityLabel(AppLocalization.text("模型名"))
                    }
                }
                .layoutPriority(hasDiscoveredModels ? 1 : 0)
                .help(model.modelName)
                Toggle(AppLocalization.text("思考"), isOn: Binding(
                    get: { model.thinkingEnabled },
                    set: { value in update { $0.thinkingEnabled = value } }
                ))
                .toggleStyle(GlassCheckboxStyle())
                .controlSize(.mini)
                .font(.system(size: 10))
                .keepsIntrinsicWidth()
                .help(AppLocalization.text("默认关闭以加快语音整理。开启后允许模型思考，可能提高准确性，但会增加等待时间。"))
                Toggle("", isOn: Binding(get: { model.isEnabled }, set: { value in update { $0.isEnabled = value } }))
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .accessibilityLabel(AppLocalization.text("启用本地模型"))
                Button {
                    do {
                        try store.removeLocalModel(id: model.id)
                        serverActions?.remove(modelID: model.id)
                    } catch {
                        credentialError = AppLocalization.text("无法删除模型凭据")
                    }
                } label: {
                    Image(systemName: "trash")
                        .frame(height: 24)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(AppLocalization.text("删除本地模型"))
                .help(AppLocalization.text("删除本地模型"))
            }
            if let error = credentialError ?? discovery.error {
                Text(error).font(.system(size: 10)).foregroundStyle(.red)
            }
            if let catalog = discovery.catalog, catalog.serverState != .ready {
                Text(AppLocalization.text("LM Studio API 无法连接。请启动服务或检查地址和端口。"))
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
            }
            if discovery.catalog?.models.isEmpty == true {
                Text(AppLocalization.text("未发现模型，请先在本地服务中下载或加载模型。"))
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(7)
        .background(Color.primary.opacity(0.05))
        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        .task(id: model.id) {
            do {
                apiKey = try store.secret(for: model) ?? ""
                credentialError = nil
                discoverModels()
            } catch {
                credentialError = AppLocalization.text("无法读取模型凭据")
            }
        }
        .onAppear { syncServerAction() }
        .onChange(of: serverAction) { _, _ in syncServerAction() }
        .onChange(of: model.endpoint) { discoverModels(delay: .milliseconds(350)) }
        .onChange(of: model.isEnabled) { discoverModels() }
        .onDisappear {
            serverActions?.remove(modelID: model.id)
            discovery.cancel()
        }
    }

    private var serverAction: LocalModelServerAction? {
        guard let catalog = discovery.catalog, catalog.serverState == .stopped else { return nil }
        return LocalModelServerAction(
            modelID: model.id,
            kind: .lmStudio,
            isDisabled: !model.isEnabled || discovery.isLoading || credentialError != nil
        )
    }

    private func syncServerAction() {
        guard let serverActions else { return }
        if let action = serverAction {
            serverActions.update(for: model.id, action: action) {
                discoverModels(action: .startServer)
            }
        } else {
            serverActions.remove(modelID: model.id)
        }
    }

    private func update(_ change: (inout AIAgentLocalModel) -> Void) {
        guard var configuration = store.localModel(id: model.id) else { return }
        change(&configuration)
        store.upsertLocalModel(configuration)
    }

    private func discoverModels(action: LocalModelDiscoveryState.Action = .discover, delay: Duration = .zero) {
        let current = store.localModel(id: model.id) ?? model
        discovery.refresh(
            endpoint: current.endpoint,
            apiKey: apiKey,
            isEnabled: current.isEnabled && credentialError == nil,
            action: action,
            delay: delay
        )
    }
}

enum LocalModelServerActionKind: Hashable {
    case lmStudio
}

struct LocalModelServerAction: Identifiable, Equatable {
    let modelID: UUID
    let kind: LocalModelServerActionKind
    let isDisabled: Bool

    var id: LocalModelServerActionKind { kind }
}

/// Coordinates local-model service launch actions so start buttons render on the trailing edge of
/// the "Local Models" section header instead of crowding individual configuration rows.
@MainActor
final class LocalModelServerActionsState: ObservableObject {
    @Published private(set) var actions: [LocalModelServerAction] = []
    private var entries: [UUID: (action: LocalModelServerAction, trigger: @MainActor () -> Void)] = [:]
    private var order: [UUID] = []

    func update(
        for modelID: UUID,
        action: LocalModelServerAction,
        trigger: @escaping @MainActor () -> Void
    ) {
        let previous = entries[modelID]?.action
        entries[modelID] = (action, trigger)
        if !order.contains(modelID) {
            order.append(modelID)
        }
        if previous != action {
            actions = aggregatedActions()
        }
    }

    func remove(modelID: UUID) {
        guard entries.removeValue(forKey: modelID) != nil else { return }
        order.removeAll { $0 == modelID }
        actions = aggregatedActions()
    }

    func perform(for kind: LocalModelServerActionKind) {
        let triggers = order.compactMap { id -> (@MainActor () -> Void)? in
            guard let entry = entries[id],
                  entry.action.kind == kind,
                  !entry.action.isDisabled else { return nil }
            return entry.trigger
        }
        for trigger in triggers {
            trigger()
        }
    }

    private func aggregatedActions() -> [LocalModelServerAction] {
        var seen = Set<LocalModelServerActionKind>()
        var result: [LocalModelServerAction] = []
        for id in order {
            guard let action = entries[id]?.action,
                  seen.insert(action.kind).inserted else { continue }
            let matching = order.compactMap { entries[$0]?.action }.filter { $0.kind == action.kind }
            result.append(LocalModelServerAction(
                modelID: action.modelID,
                kind: action.kind,
                isDisabled: matching.allSatisfy(\.isDisabled)
            ))
        }
        return result
    }
}

struct AILocalModelServerHeaderActions: View {
    @ObservedObject var state: LocalModelServerActionsState
    @Environment(\.locale) private var locale

    var body: some View {
        let actions = state.actions
        if !actions.isEmpty {
            HStack(spacing: 8) {
                ForEach(actions) { action in
                    Button(buttonTitle(for: action.kind)) {
                        state.perform(for: action.kind)
                    }
                    .buttonStyle(SettingsTintedButtonStyle())
                    .keepsIntrinsicWidth()
                    .disabled(action.isDisabled)
                }
            }
        }
    }

    private func buttonTitle(for kind: LocalModelServerActionKind) -> String {
        let _ = locale
        switch kind {
        case .lmStudio:
            return AppLocalization.text("启动 LM Studio 服务")
        }
    }
}

extension AIAgentModuleView {
    @MainActor
    static func makeLocalModelRowForTesting(
        store: AIAgentStore,
        model: AIAgentLocalModel,
        discovery: LocalModelDiscoveryState,
        serverActions: LocalModelServerActionsState? = nil
    ) -> some View {
        AILocalModelConfigurationRow(
            store: store,
            model: model,
            serverActions: serverActions,
            discovery: discovery
        )
    }
}
