import AppKit
import SwiftUI
import UniformTypeIdentifiers
import ZislaCore
import ZislaKit

struct PluginDirectoryFilterSelector: View {
    @Binding var selection: PluginDirectoryFilter
    @Environment(\.locale) private var locale
    @Environment(\.islandVisualStyle) private var visualStyle
    @Environment(\.islandHaptic) private var haptic

    var body: some View {
        DraggableGlassSelector(
            selection: $selection,
            options: Array(PluginDirectoryFilter.allCases),
            selectionID: "plugin-directory-filter-selection",
            usesLiquidGlass: visualStyle == .transparent,
            accessibilityLabel: { AppLocalization.string($0.titleKey, locale: locale) },
            onDragSelectionChange: { haptic(.alignment) }
        ) { source, isActive in
            HStack(spacing: 4) {
                Image(systemName: source.symbol)
                    .font(.system(size: 11, weight: .semibold))
                Text(AppLocalization.string(source.titleKey, locale: locale))
                    .fitsSingleLine()
            }
            .font(.system(size: 11, weight: isActive ? .semibold : .medium))
            .foregroundStyle(isActive ? Color.primary : Color.secondary)
            .padding(.horizontal, 12)
            .frame(minHeight: 24)
            .skeuomorphicHoverGroup()
        }
        .accessibilityLabel(AppLocalization.string("插件来源", locale: locale))
    }
}

struct PluginSettingsView: View {
    @ObservedObject var library: PluginLibrary
    @ObservedObject var glide: GlidePlugin
    @ObservedObject var agentChat: AgentChatPlugin
    @ObservedObject var orbit: AgentChatPlugin
    @ObservedObject var lipReading: LipReadingPlugin
    var filter: PluginDirectoryFilter = .all
    @Binding var query: String
    var liveActivityServer: LiveActivityServer? = nil
    var onOpenSettings: (SettingsSection) -> Void = { _ in }
    var environment: [String: String] = ProcessInfo.processInfo.environment
    var openURL: (URL) -> Void = { NSWorkspace.shared.open($0) }
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.locale) private var locale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var selectedCategory: PluginCategory?
    @State private var detailItem: PluginDetailItem?
    @State private var dropTargeted = false
    @State private var importing = false
    @State private var notice: Notice?
    @State private var catalog: PluginDirectoryCatalog?
    #if DEBUG
        @State private var dismissedDebugPluginIDs: Set<String> = []
    #endif

    var body: some View {
        let results = PluginDirectoryResults(catalog: effectiveCatalog, installed: effectiveInstalled,
                                             builtInOfficial: BuiltInOfficialPlugin.all,
                                             filter: filter, category: selectedCategory, query: query, locale: locale)
        VStack(alignment: .leading, spacing: 16) {
            TextField(AppLocalization.string("搜索名称、网址或 ID", locale: locale), text: $query)
            categoryFilterBar

            if filter != .thirdParty {
                officialSection(entries: results.official, builtIns: results.builtInOfficial)
            }
            if filter != .official {
                directorySection(title: "第三方插件", entries: results.thirdParty, installed: results.installed)
                importTarget
            }
            if (hasQuery || selectedCategory != nil) && results.isEmpty {
                AppLocalizedText("没有匹配的插件")
                    .foregroundStyle(.secondary)
            }
            if let liveActivityServer {
                LiveActivitySDKSettingsSection(server: liveActivityServer)
            }
        }
        .sheet(item: $detailItem) { item in
            PluginDetailSheet(
                item: item,
                onOpenSettings: onOpenSettings,
                onTryLocal: { manifest in
                    notice = Notice(title: manifest.title, message: manifest.message)
                },
                onRemoveLocal: removeLocalPlugin,
                openURL: openURL
            )
            .environment(\.locale, locale)
        }
        .task {
            do {
                catalog = try PluginDirectoryCatalog.bundled()
            } catch {
                showFailure(error)
            }
            do {
                try library.reload()
            } catch {
                showFailure(error)
            }
        }
        .alert(notice?.title ?? "", isPresented: Binding(
            get: { notice != nil },
            set: { if !$0 { notice = nil } }
        )) {
            Button(AppLocalization.text("关闭"), role: .cancel) {}
        } message: {
            Text(verbatim: notice?.message ?? "")
        }
    }

    private func officialSection(entries: [PluginDirectoryEntry], builtIns: [BuiltInOfficialPlugin]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            AppLocalizedText("官方插件")
                .font(.system(size: 13, weight: .medium))
            if builtIns.isEmpty && entries.isEmpty {
                if !hasQuery { emptyState }
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(builtIns.enumerated()), id: \.element.id) { index, plugin in
                        if index > 0 { Divider() }
                        officialRow(plugin)
                    }
                    if !builtIns.isEmpty && !entries.isEmpty { Divider() }
                    ForEach(Array(entries.enumerated()), id: \.element.id) { index, entry in
                        if index > 0 { Divider() }
                        directoryRow(entry, isOfficial: true)
                    }
                }
                .padding(.horizontal, 16)
                .background(Color.primary.opacity(colorScheme == .dark ? 0.045 : 0.025),
                            in: RoundedRectangle(cornerRadius: 14))
            }
        }
    }

    private func officialRow(_ plugin: BuiltInOfficialPlugin) -> some View {
        let enabled = switch plugin.section {
        case .glide: $glide.options.enabled
        case .orbit: $orbit.options.enabled
        case .lipReading: Binding(get: { lipReading.isEnabled }, set: { lipReading.isEnabled = $0 })
        default: $agentChat.options.enabled
        }
        return HStack(spacing: 12) {
            Image(systemName: plugin.symbol)
                .font(.system(size: SettingsSection.badgeSymbolFontSize(for: plugin.symbol, base: 18, maxExtent: 22), weight: .medium))
                .foregroundStyle(Color(nsColor: .systemBlue))
                .frame(width: 24)
            VStack(alignment: .leading, spacing: 3) {
                AppLocalizedText(plugin.titleKey)
                    .font(.system(size: 13, weight: .medium))
                AppLocalizedText(plugin.section == .glide ? "用语音或文字操作 Mac。任务期间，插件会将当前显示器画面和指令发送给所选模型，并控制鼠标和键盘。" : plugin.section.subtitle)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            Spacer(minLength: 8)
            Button(AppLocalization.string("详情", locale: locale)) {
                detailItem = PluginDetailItem(
                    id: plugin.id,
                    source: .builtInOfficial(plugin, isEnabled: enabled.wrappedValue)
                )
            }
            if enabled.wrappedValue, plugin.section == .glide || plugin.section == .agentChat || plugin.section == .orbit {
                Button(AppLocalization.text("打开设置")) {
                    onOpenSettings(plugin.section)
                }
            }
            Toggle(AppLocalization.text("启用"), isOn: enabled)
                .toggleStyle(.switch)
                .labelsHidden()
                .accessibilityLabel(AppLocalization.text(plugin.titleKey))
        }
        .padding(.vertical, 10)
        .frame(minHeight: 56)
        .settingsSearchAnchor(.row(AppLocalization.string(plugin.titleKey, locale: locale)))
    }

    private func directorySection(title: String, entries: [PluginDirectoryEntry],
                                  installed: [LocalPluginManifest]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            AppLocalizedText(title)
                .font(.system(size: 13, weight: .medium))
            if entries.isEmpty && installed.isEmpty {
                if !hasQuery { emptyState }
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(entries.enumerated()), id: \.element.id) { index, entry in
                        if index > 0 { Divider() }
                        directoryRow(entry, isOfficial: false, showStarButton: true)
                    }
                    if !entries.isEmpty && !installed.isEmpty { Divider() }
                    ForEach(Array(installed.enumerated()), id: \.element.id) { index, plugin in
                        if index > 0 { Divider() }
                        pluginRow(plugin)
                    }
                }
                .padding(.horizontal, 16)
                .background(Color.primary.opacity(colorScheme == .dark ? 0.045 : 0.025),
                            in: RoundedRectangle(cornerRadius: 14))
            }
        }
    }

    private var effectiveCatalog: PluginDirectoryCatalog? {
        #if DEBUG
            guard ThirdPartyPluginStarDebugPreview.isEnabled(environment: environment) else { return catalog }
            let existingThirdParty = catalog?.thirdParty ?? []
            let existingIDs = Set(existingThirdParty.map(\.id))
            let previewEntries = ThirdPartyPluginStarDebugPreview.directoryEntries.filter { !existingIDs.contains($0.id) }
            return PluginDirectoryCatalog(
                schemaVersion: catalog?.schemaVersion ?? 1,
                official: catalog?.official ?? [],
                thirdParty: existingThirdParty + previewEntries
            )
        #else
            return catalog
        #endif
    }

    private var effectiveInstalled: [LocalPluginManifest] {
        #if DEBUG
            guard ThirdPartyPluginStarDebugPreview.isEnabled(environment: environment) else { return library.installed }
            let existingIDs = Set(library.installed.map(\.id))
            let previewPlugins = ThirdPartyPluginStarDebugPreview.installedPlugins.filter {
                !existingIDs.contains($0.id) && !dismissedDebugPluginIDs.contains($0.id)
            }
            return library.installed + previewPlugins
        #else
            return library.installed
        #endif
    }

    private var hasQuery: Bool { !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    private var emptyState: some View {
        AppLocalizedText("暂无插件")
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, minHeight: 44)
    }

    private var categoryFilterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                categoryChip(titleKey: "全部分类", symbol: "square.grid.2x2", isSelected: selectedCategory == nil) {
                    withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.15)) {
                        selectedCategory = nil
                    }
                }
                ForEach(PluginCategory.allCases) { category in
                    categoryChip(
                        titleKey: category.titleKey,
                        symbol: category.symbol,
                        isSelected: selectedCategory == category
                    ) {
                        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.15)) {
                            selectedCategory = selectedCategory == category ? nil : category
                        }
                    }
                }
            }
        }
        .accessibilityLabel(AppLocalization.string("插件分类", locale: locale))
    }

    private func categoryChip(
        titleKey: String,
        symbol: String,
        isSelected: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: symbol)
                    .font(.system(size: 10, weight: .semibold))
                Text(AppLocalization.string(titleKey, locale: locale))
                    .font(.system(size: 11, weight: isSelected ? .semibold : .medium))
                    .fitsSingleLine()
            }
            .foregroundStyle(isSelected ? Color.white : Color.primary)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(
                isSelected ? Color.accentColor : Color.primary.opacity(colorScheme == .dark ? 0.08 : 0.05),
                in: Capsule()
            )
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func directoryRow(_ entry: PluginDirectoryEntry, isOfficial: Bool, showStarButton: Bool = false) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(verbatim: entry.title)
                        .font(.system(size: 13, weight: .medium))
                        .lineLimit(2)
                    if let category = entry.category {
                        Text(AppLocalization.string(category.titleKey, locale: locale))
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1)
                            .background(Color.primary.opacity(colorScheme == .dark ? 0.08 : 0.05), in: Capsule())
                    }
                }
                if let summary = entry.summary, !summary.isEmpty {
                    Text(verbatim: summary)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                HStack(spacing: 10) {
                    Link(AppLocalization.string("访问插件", locale: locale), destination: entry.url)
                    Link(AppLocalization.string("查看源码", locale: locale), destination: entry.sourceURL)
                    Link(AppLocalization.format("开源许可 %@", locale: locale, [entry.license]), destination: entry.licenseURL)
                }
                .font(.system(size: 11))
            }
            Spacer(minLength: 8)
            if showStarButton, let target = ThirdPartyPluginStarTarget(url: entry.url) {
                starRepositoryButton(for: target, pluginTitle: entry.title)
            }
            Button(AppLocalization.string("详情", locale: locale)) {
                detailItem = PluginDetailItem(id: entry.id, source: .directory(entry, isOfficial: isOfficial))
            }
        }
        .padding(.vertical, 6)
        .frame(minHeight: 56)
    }

    private var importTarget: some View {
        VStack(spacing: 10) {
            AppLocalizedText("将插件文件夹或 ZIP 拖到此处")
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
            Button(AppLocalization.text("添加插件"), action: choosePlugin)
                .disabled(importing)
                .settingsSearchAnchor(.row(AppLocalization.string("添加插件", locale: locale)))
            if importing { ProgressView().controlSize(.small) }
        }
        .padding(16)
        .frame(maxWidth: .infinity, minHeight: 104)
        .background(Color.accentColor.opacity(dropTargeted ? 0.10 : 0), in: RoundedRectangle(cornerRadius: 14))
        .overlay {
            RoundedRectangle(cornerRadius: 14)
                .strokeBorder(dropTargeted ? Color.accentColor : Color.secondary.opacity(0.35),
                              style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
                .allowsHitTesting(false)
        }
        .contentShape(Rectangle())
        .onDrop(of: [UTType.fileURL.identifier], delegate: TransferDropDelegate(isTargeted: $dropTargeted) { items in
            importPlugins(items.compactMap { item in
                if case .file(let url) = item { return url }
                return nil
            })
        })
    }

    private func pluginRow(_ plugin: LocalPluginManifest) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text(verbatim: plugin.title)
                    .font(.system(size: 13, weight: .medium))
                    .lineLimit(2)
                Text(AppLocalization.format("版本 %@", locale: locale, [plugin.version]) + " · " + plugin.id)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            if let target = plugin.url.flatMap(ThirdPartyPluginStarTarget.init(url:)) {
                starRepositoryButton(for: target, pluginTitle: plugin.title)
            }
            Button(AppLocalization.text("试用")) {
                notice = Notice(title: plugin.title, message: plugin.message)
            }
            Button(AppLocalization.string("详情", locale: locale)) {
                detailItem = PluginDetailItem(id: plugin.id, source: .local(plugin))
            }
            Button(AppLocalization.text("删除"), role: .destructive) {
                removeLocalPlugin(plugin)
            }
        }
        .frame(minHeight: 56)
    }

    private func removeLocalPlugin(_ plugin: LocalPluginManifest) {
        #if DEBUG
            if ThirdPartyPluginStarDebugPreview.installedPlugins.contains(where: { $0.id == plugin.id }),
               !library.installed.contains(where: { $0.id == plugin.id }) {
                dismissedDebugPluginIDs.insert(plugin.id)
                return
            }
        #endif
        do { try library.remove(plugin) } catch { showFailure(error) }
    }

    private func starRepositoryButton(for target: ThirdPartyPluginStarTarget, pluginTitle: String) -> some View {
        Button {
            openURL(target.url)
        } label: {
            HStack(spacing: 5) {
                repositoryHostIcon(target.host)
                Image(systemName: "star.fill")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(Color.orange)
            }
        }
        .buttonStyle(SettingsTintedButtonStyle())
        .keepsIntrinsicWidth()
        .help(AppLocalization.format("觉得好用？在 %@ 为 %@ 点个 Star 支持一下", locale: locale, [target.host.displayName, pluginTitle]))
        .accessibilityLabel(AppLocalization.format("在 %@ 为 %@ 点 Star", locale: locale, [target.host.displayName, pluginTitle]))
    }

    @ViewBuilder
    private func repositoryHostIcon(_ host: ThirdPartyPluginStarTarget.Host) -> some View {
        switch host {
        case .github:
            if let image = BrandIconAsset.image(named: "github-mark.svg") {
                Image(nsImage: image)
                    .renderingMode(.template)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .frame(width: 13, height: 13)
            } else {
                GitHubMarkShape()
                    .fill(.primary)
                    .frame(width: 13, height: 13)
            }
        case .gitee:
            Image(systemName: "g.circle.fill")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Color(red: 0.83, green: 0.20, blue: 0.14))
        case .gitlab, .codeberg, .bitbucket, .gitcode:
            Image(systemName: "chevron.left.forwardslash.chevron.right")
                .font(.system(size: 11, weight: .semibold))
        }
    }

    private func choosePlugin() {
        guard let url = Self.choosePluginSource() else { return }
        importPlugins([url])
    }

    static func choosePluginSource(
        present: (NSOpenPanel) -> (NSApplication.ModalResponse, URL?) = { panel in
            WindowPlacement.prepareModal(panel, on: WindowPlacement.screenUnderMouse())
            let response = panel.runModal()
            return (response, panel.url)
        }
    ) -> URL? {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = true
        panel.allowedContentTypes = [.directory, .zip]
        panel.resolvesAliases = false
        panel.prompt = AppLocalization.text("添加")
        let (response, url) = present(panel)
        panel.orderOut(nil)
        return response == .OK ? url : nil
    }

    private func importPlugins(_ urls: [URL]) {
        guard !urls.isEmpty, !importing else { return }
        importing = true
        Task {
            defer { importing = false }
            var errors: [String] = []
            for url in urls {
                do {
                    try await library.install(from: url)
                } catch {
                    errors.append(url.lastPathComponent + " — " + errorMessage(error))
                }
            }
            if !errors.isEmpty {
                notice = Notice(title: AppLocalization.text("操作失败"), message: errors.joined(separator: "\n"))
            }
        }
    }

    private func showFailure(_ error: Error) {
        notice = Notice(title: AppLocalization.text("操作失败"), message: errorMessage(error))
    }

    private func errorMessage(_ error: Error) -> String {
        if error is PluginDirectoryError {
            return AppLocalization.string("无法读取插件目录，请检查 PluginDirectory.json。", locale: locale)
        }
        return AppLocalization.string((error as? LocalPluginError ?? .invalidManifest).localizationKey, locale: locale)
    }

    private struct Notice {
        let title: String
        let message: String
    }
}
