import SwiftUI
import ZislaCore
import ZislaKit

struct PluginDetailItem: Identifiable, Equatable {
    enum Source: Equatable {
        case builtInOfficial(BuiltInOfficialPlugin, isEnabled: Bool)
        case directory(PluginDirectoryEntry, isOfficial: Bool)
        case local(LocalPluginManifest)
    }

    let id: String
    let source: Source

    var summary: String? {
        switch source {
        case let .builtInOfficial(plugin, _):
            plugin.section == .glide
                ? "用语音或文字操作 Mac。任务期间，插件会将当前显示器画面和指令发送给所选模型，并控制鼠标和键盘。"
                : plugin.section.subtitle
        case let .directory(entry, _): entry.summary
        case let .local(manifest): manifest.summary ?? manifest.message
        }
    }

    var category: PluginCategory? {
        switch source {
        case let .builtInOfficial(plugin, _): plugin.category
        case let .directory(entry, _): entry.category
        case let .local(manifest): manifest.category
        }
    }

    var tags: [String] {
        switch source {
        case let .builtInOfficial(plugin, _): plugin.keywords
        case let .directory(entry, _): entry.tags ?? []
        case let .local(manifest): manifest.tags ?? []
        }
    }

    var capabilities: [String] {
        switch source {
        case .builtInOfficial: []
        case let .directory(entry, _): entry.capabilities ?? []
        case let .local(manifest): manifest.capabilities ?? []
        }
    }
}

struct PluginDetailSheet: View {
    let item: PluginDetailItem
    var onOpenSettings: (SettingsSection) -> Void = { _ in }
    var onTryLocal: (LocalPluginManifest) -> Void = { _ in }
    var onRemoveLocal: (LocalPluginManifest) -> Void = { _ in }
    var openURL: (URL) -> Void = { NSWorkspace.shared.open($0) }

    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            header
            if let summaryText = localizedSummary, !summaryText.isEmpty {
                Text(verbatim: summaryText)
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            metadataGrid
            if !item.tags.isEmpty {
                chipSection(titleKey: "标签", values: item.tags)
            }
            if !item.capabilities.isEmpty {
                chipSection(titleKey: "能力声明", values: item.capabilities)
            }
            linksSection
            Divider()
            footerActions
        }
        .padding(20)
        .frame(width: 440)
        .background(
            reduceTransparency
                ? Color(nsColor: .windowBackgroundColor)
                : Color(nsColor: .windowBackgroundColor).opacity(0.96)
        )
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                Text(verbatim: displayTitle)
                    .font(.system(size: 16, weight: .semibold))
                HStack(spacing: 6) {
                    badge(sourceLabelKey, tint: isOfficial ? Color(nsColor: .systemBlue) : Color.secondary)
                    if let category = item.category {
                        badge(category.titleKey, tint: Color.accentColor)
                    }
                    badge(statusLabelKey, tint: isInstalledOrEnabled ? Color.zislaSuccess : Color.secondary)
                }
            }
            Spacer(minLength: 8)
        }
    }

    private var metadataGrid: some View {
        VStack(alignment: .leading, spacing: 6) {
            metadataRow(labelKey: "插件 ID", value: item.id)
            switch item.source {
            case let .local(manifest):
                metadataRow(labelKey: "版本", value: manifest.version)
            case let .directory(entry, _):
                metadataRow(labelKey: "开源许可", value: entry.license)
            case .builtInOfficial:
                EmptyView()
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            Color.primary.opacity(colorScheme == .dark ? 0.05 : 0.03),
            in: RoundedRectangle(cornerRadius: 10)
        )
    }

    private func metadataRow(labelKey: String, value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(AppLocalization.string(labelKey, locale: locale))
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.secondary)
                .frame(minWidth: 72, alignment: .leading)
            Text(verbatim: value)
                .font(.system(size: 11, design: .monospaced))
                .textSelection(.enabled)
            Spacer(minLength: 0)
        }
    }

    private func chipSection(titleKey: String, values: [String]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(AppLocalization.string(titleKey, locale: locale))
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.secondary)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(values, id: \.self) { value in
                        Text(verbatim: value)
                            .font(.system(size: 11))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Color.primary.opacity(colorScheme == .dark ? 0.08 : 0.05), in: Capsule())
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var linksSection: some View {
        switch item.source {
        case let .directory(entry, _):
            HStack(spacing: 12) {
                Button(AppLocalization.string("访问插件", locale: locale)) { openURL(entry.url) }
                Button(AppLocalization.string("查看源码", locale: locale)) { openURL(entry.sourceURL) }
                Button(AppLocalization.format("开源许可 %@", locale: locale, [entry.license])) { openURL(entry.licenseURL) }
            }
            .buttonStyle(.link)
            .font(.system(size: 12))
        case let .local(manifest):
            if let url = manifest.url {
                Button(AppLocalization.string("访问插件", locale: locale)) { openURL(url) }
                    .buttonStyle(.link)
                    .font(.system(size: 12))
            }
        case .builtInOfficial:
            EmptyView()
        }
    }

    private var footerActions: some View {
        HStack(spacing: 8) {
            switch item.source {
            case let .builtInOfficial(plugin, isEnabled):
                if isEnabled, plugin.section == .glide || plugin.section == .agentChat || plugin.section == .orbit {
                    Button(AppLocalization.string("打开设置", locale: locale)) {
                        dismiss()
                        onOpenSettings(plugin.section)
                    }
                }
            case let .local(manifest):
                Button(AppLocalization.string("试用", locale: locale)) {
                    dismiss()
                    onTryLocal(manifest)
                }
                Button(AppLocalization.string("删除", locale: locale), role: .destructive) {
                    dismiss()
                    onRemoveLocal(manifest)
                }
            case .directory:
                EmptyView()
            }
            Spacer(minLength: 8)
            Button(AppLocalization.string("关闭", locale: locale)) {
                dismiss()
            }
            .keyboardShortcut(.cancelAction)
        }
    }

    private func badge(_ key: String, tint: Color) -> some View {
        Text(AppLocalization.string(key, locale: locale))
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(tint)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(tint.opacity(0.12), in: Capsule())
    }

    private var displayTitle: String {
        switch item.source {
        case let .builtInOfficial(plugin, _): AppLocalization.string(plugin.titleKey, locale: locale)
        case let .directory(entry, _): entry.title
        case let .local(manifest): manifest.title
        }
    }

    private var localizedSummary: String? {
        switch item.source {
        case .builtInOfficial: item.summary.map { AppLocalization.string($0, locale: locale) }
        case .directory, .local: item.summary
        }
    }

    private var isOfficial: Bool {
        switch item.source {
        case .builtInOfficial: true
        case let .directory(_, isOfficial): isOfficial
        case .local: false
        }
    }

    private var isInstalledOrEnabled: Bool {
        switch item.source {
        case let .builtInOfficial(_, isEnabled): isEnabled
        case .local: true
        case .directory: false
        }
    }

    private var sourceLabelKey: String {
        switch item.source {
        case .builtInOfficial: "官方插件"
        case let .directory(_, isOfficial): isOfficial ? "官方插件" : "第三方插件"
        case .local: "本机安装"
        }
    }

    private var statusLabelKey: String {
        switch item.source {
        case let .builtInOfficial(_, isEnabled): isEnabled ? "已启用" : "未启用"
        case .local: "已安装"
        case .directory: "未安装"
        }
    }
}
