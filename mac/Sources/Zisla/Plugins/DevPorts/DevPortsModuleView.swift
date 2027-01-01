import AppKit
import SwiftUI
import ZislaCore
import ZislaKit

struct DevPortsModuleView: View {
    @ObservedObject var plugin: DevPortsPlugin
    @Environment(\.locale) private var locale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @State private var pendingTermination: DevPortEntry?
    @State private var hoveredEntryID: String?

    var body: some View {
        let visibleEntries = plugin.filteredEntries
        VStack(alignment: .leading, spacing: 10) {
            header(count: visibleEntries.count)
            searchBar
            if let statusMessage = plugin.statusMessage, !statusMessage.isEmpty {
                statusBanner(statusMessage)
            }
            content(entries: visibleEntries)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .onAppear {
            plugin.moduleDidAppear()
        }
        .onDisappear {
            plugin.moduleDidDisappear()
        }
        .alert(
            AppLocalization.string("确认停止进程", locale: locale),
            isPresented: Binding(
                get: { pendingTermination != nil },
                set: { if !$0 { pendingTermination = nil } }
            ),
            presenting: pendingTermination
        ) { entry in
            Button(AppLocalization.text("取消"), role: .cancel) {}
            Button(AppLocalization.text("停止进程"), role: .destructive) {
                Task { await plugin.stopProcess(entry) }
            }
        } message: { entry in
            Text(AppLocalization.format(
                "确定要向端口 %@ 上的 %@ (PID %@) 发送停止信号吗？",
                locale: locale,
                [String(entry.port), entry.commandName, String(entry.pid)]
            ))
        }
    }

    private func header(count: Int) -> some View {
        HStack(spacing: 8) {
            Image(systemName: DevPortsPlugin.symbol)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Color.accentColor)
            AppLocalizedText(DevPortsPlugin.titleKey)
                .font(.system(size: 13, weight: .semibold))
            Text(verbatim: "\(count)")
                .font(.islandMicro(weight: .bold))
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(Color.fillControl, in: Capsule())
            Spacer(minLength: 8)
            if plugin.isScanning {
                ProgressView()
                    .controlSize(.small)
                    .frame(width: 24, height: 24)
                    .accessibilityLabel(AppLocalization.string("刷新端口", locale: locale))
            } else {
                IconButton(
                    symbol: "arrow.clockwise",
                    help: AppLocalization.string("刷新端口", locale: locale),
                    size: .compact
                ) {
                    plugin.refresh()
                }
            }
        }
        .frame(height: 26)
    }

    private var searchBar: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
            TextField(AppLocalization.string("搜索端口、进程或目录", locale: locale), text: $plugin.searchQuery)
                .textFieldStyle(.plain)
                .font(.system(size: 12))
                .accessibilityLabel(AppLocalization.string("搜索端口、进程或目录", locale: locale))
            if !plugin.searchQuery.isEmpty {
                Button {
                    plugin.searchQuery = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help(AppLocalization.string("清除", locale: locale))
                .accessibilityLabel(AppLocalization.string("清除", locale: locale))
            }
        }
        .padding(.horizontal, 10)
        .frame(height: 28)
        .background(
            reduceTransparency ? Color.black.opacity(0.6) : Color.fillControl,
            in: RoundedRectangle(cornerRadius: 8, style: .continuous)
        )
    }

    private func statusBanner(_ message: String) -> some View {
        Text(verbatim: message)
            .font(.system(size: 11))
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.fillControl, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.15), value: message)
    }

    @ViewBuilder
    private func content(entries: [DevPortEntry]) -> some View {
        if let errorKey = plugin.lastScanError, entries.isEmpty {
            VStack(spacing: 8) {
                Image(systemName: "exclamationmark.triangle")
                    .font(.system(size: 20))
                    .foregroundStyle(.orange)
                AppLocalizedText(errorKey)
                    .font(.system(size: 12, weight: .medium))
                Button(AppLocalization.text("重试")) {
                    plugin.refresh()
                }
                .buttonStyle(SettingsTintedButtonStyle())
                .controlSize(.small)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if entries.isEmpty {
            VStack(spacing: 6) {
                Image(systemName: "network.slash")
                    .font(.system(size: 20))
                    .foregroundStyle(.secondary)
                AppLocalizedText(plugin.searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    ? "未检测到监听端口"
                    : "没有匹配的端口")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            GeometryReader { geometry in
                ScrollView(.vertical) {
                    LazyVStack(spacing: 6) {
                        ForEach(entries) { entry in
                            portRow(entry)
                        }
                    }
                    .padding(.vertical, 2)
                    .padding(.trailing, NSScroller.scrollerWidth(for: .mini, scrollerStyle: .overlay) + 4)
                    .frame(width: max(0, geometry.size.width), alignment: .topLeading)
                }
                .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
                .thinScrollChrome(scrollerStyle: .overlay, softensEdges: true)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    private func portRow(_ entry: DevPortEntry) -> some View {
        let isHovered = hoveredEntryID == entry.id
        let verifiedFolder = entry.hasValidWorkingDirectory ? entry.workingDirectory.map(URL.init(fileURLWithPath:)) : nil
        return HStack(spacing: 10) {
            Image(systemName: entry.runtimeHint.symbolName)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(entry.isSystemPort ? Color.secondary : Color.accentColor)
                .frame(width: 24, height: 24)
                .background(Color.fillControl, in: RoundedRectangle(cornerRadius: 6, style: .continuous))

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(verbatim: ":\(entry.port)")
                        .font(.system(size: 12.5, weight: .semibold, design: .monospaced))
                        .monospacedDigit()
                        .fixedSize(horizontal: true, vertical: false)
                    Text(verbatim: entry.runtimeHint.displayName)
                        .font(.islandMicro(weight: .semibold))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(Color.fillControl, in: Capsule())
                        .fixedSize(horizontal: true, vertical: false)
                    Text(verbatim: entry.commandName)
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(.primary.opacity(0.9))
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
                HStack(spacing: 6) {
                    Text(verbatim: "PID \(entry.pid)")
                        .font(.islandMicro())
                        .monospacedDigit()
                        .fixedSize(horizontal: true, vertical: false)
                    Text(verbatim: entry.bindAddress)
                        .font(.islandMicro())
                        .lineLimit(1)
                        .truncationMode(.middle)
                    if let folder = verifiedFolder {
                        Text(verbatim: folder.lastPathComponent)
                            .font(.islandMicro())
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .help(folder.path)
                    }
                }
                .foregroundStyle(.tertiary)
            }
            .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
            .clipped()

            Spacer(minLength: 8)

            HStack(spacing: 4) {
                IconButton(
                    symbol: "arrow.up.right.square",
                    help: AppLocalization.string("在浏览器中打开", locale: locale),
                    size: .compact
                ) {
                    plugin.openInBrowser(entry)
                }
                .accessibilityLabel(AppLocalization.string("在浏览器中打开", locale: locale))

                IconButton(
                    symbol: "doc.on.doc",
                    help: AppLocalization.string("复制地址", locale: locale),
                    size: .compact
                ) {
                    plugin.copyURL(entry)
                }
                .accessibilityLabel(AppLocalization.string("复制地址", locale: locale))

                if verifiedFolder != nil {
                    IconButton(
                        symbol: "folder",
                        help: AppLocalization.string("在访达中显示项目目录", locale: locale),
                        size: .compact
                    ) {
                        plugin.revealProjectFolder(entry)
                    }
                    .accessibilityLabel(AppLocalization.string("在访达中显示项目目录", locale: locale))
                }

                Button {
                    pendingTermination = entry
                } label: {
                    Image(systemName: "stop.circle")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(Color.red.opacity(0.9))
                        .frame(width: 24, height: 24)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .help(AppLocalization.string("停止进程", locale: locale))
                .accessibilityLabel(AppLocalization.string("停止进程", locale: locale))
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(isHovered ? Color.fillControl : Color.fillCard)
        )
        .clipped()
        .onHover { hovering in
            if hovering {
                hoveredEntryID = entry.id
            } else if hoveredEntryID == entry.id {
                hoveredEntryID = nil
            }
        }
    }
}
