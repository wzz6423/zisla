import AppKit
import SwiftUI
import ZislaCore
import ZislaKit

final class CloudShareWindow: NSWindow {
    override func cancelOperation(_ sender: Any?) {
        performClose(sender)
    }
}

struct CloudShareWindowView: View {
    @ObservedObject var plugin: CloudSharePlugin
    let items: [FileShelfItem]
    let language: AppLanguage
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @State private var selectedExpiry: CloudShareExpiry
    @State private var copiedURL: URL?
    @State private var copyResetTask: Task<Void, Never>?
    @State private var pendingRemoteDeleteEntry: CloudShareHistoryEntry?

    init(plugin: CloudSharePlugin, items: [FileShelfItem], language: AppLanguage) {
        self.plugin = plugin
        self.items = items
        self.language = language
        _selectedExpiry = State(initialValue: plugin.configuration.defaultExpiry)
    }

    private var maxWindowHeight: CGFloat {
        let screenHeight = WindowPlacement.screenUnderMouse()?.visibleFrame.height ?? 900
        return max(320, screenHeight - 120)
    }

    private var uploadPhaseID: Int {
        switch plugin.uploadState {
        case .idle: 0
        case .preparing: 1
        case .uploading: 2
        case .ready: 3
        case .cancelled: 4
        case .failed: 5
        }
    }

    private var displayedHistory: [CloudShareHistoryEntry] {
        if case let .ready(current) = plugin.uploadState {
            return Array(plugin.history.filter { $0.id != current.id }.prefix(6))
        }
        return Array(plugin.history.prefix(6))
    }

    var body: some View {
        ScrollView(.vertical) {
            VStack(spacing: 14) {
                mainContent
                if !displayedHistory.isEmpty {
                    Divider()
                    historySection
                }
                if let message = plugin.historyErrorMessage ?? plugin.statusMessage {
                    Text(verbatim: message)
                        .font(.caption)
                        .foregroundStyle(.orange)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(20)
            .frame(width: 440)
        }
        .frame(width: 440)
        .frame(maxHeight: maxWindowHeight)
        .fixedSize(horizontal: true, vertical: true)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.16), value: uploadPhaseID)
        .onChange(of: plugin.configuration.defaultExpiry) { _, newValue in
            if case .idle = plugin.uploadState {
                selectedExpiry = newValue
            }
        }
        .onDisappear {
            copyResetTask?.cancel()
            copyResetTask = nil
        }
        .confirmationDialog(
            AppLocalization.string("删除远端文件", language: language),
            isPresented: Binding(
                get: { pendingRemoteDeleteEntry != nil },
                set: { if !$0 { pendingRemoteDeleteEntry = nil } }
            ),
            titleVisibility: .visible,
            presenting: pendingRemoteDeleteEntry
        ) { entry in
            Button(AppLocalization.string("删除远端文件", language: language), role: .destructive) {
                pendingRemoteDeleteEntry = nil
                Task { await plugin.deleteHistoryEntry(entry, deleteRemote: true) }
            }
            Button(AppLocalization.string("取消", language: language), role: .cancel) {
                pendingRemoteDeleteEntry = nil
            }
        } message: { entry in
            Text(verbatim: AppLocalization.format("确定删除远端文件“%@”？此操作无法撤销。", locale: language.locale, [entry.fileName]))
        }
    }

    @ViewBuilder
    private var mainContent: some View {
        switch plugin.uploadState {
        case .idle where !ShelfContextAction.compressFiles.supports(items):
            AppLocalizedText("请选择文件、文件夹或暂存截图")
                .multilineTextAlignment(.center)
        case .idle:
            selectionSummary
            providerSummary
            startControls
        case .preparing:
            selectionSummary
            ProgressView()
            AppLocalizedText("正在准备上传")
            cancelButton
        case let .uploading(progress):
            selectionSummary
            if let progress {
                ProgressView(value: progress)
                    .frame(maxWidth: .infinity)
                AppLocalizedFormatText("正在上传… %ld%%", Int((progress * 100).rounded()))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            } else {
                ProgressView()
                AppLocalizedText("正在上传至 iCloud Drive…")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            cancelButton
        case let .ready(entry):
            selectionSummary
            if let image = plugin.qrImage(for: entry) {
                Image(decorative: image, scale: 4)
                    .resizable()
                    .interpolation(.none)
                    .frame(width: 184, height: 184)
                    .padding(6)
                    .background(Color.white.opacity(reduceTransparency ? 1 : 0.96), in: RoundedRectangle(cornerRadius: 10))
                    .accessibilityHidden(true)
            } else {
                AppLocalizedText("链接过长，无法生成二维码，请直接复制或打开链接")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let expiresAt = entry.expiresAt {
                AppLocalizedFormatText("到期时间：%@", expiresAt.formatted(Date.FormatStyle(date: .abbreviated, time: .shortened, locale: language.locale)))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else if entry.provider == .iCloudDrive {
                AppLocalizedText("iCloud 分享链接")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                AppLocalizedText("永久公开链接")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            VStack(alignment: .leading, spacing: 8) {
                ScrollView(.vertical) {
                    ShelfLANTransferLink(url: entry.shareURL)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .environment(\.layoutDirection, .leftToRight)
                }
                .frame(maxHeight: 84)
                HStack(spacing: 8) {
                    copyButton(entry.shareURL).fixedSize()
                    Button(AppLocalization.string("在浏览器中打开", language: language)) {
                        NSWorkspace.shared.open(entry.shareURL)
                    }
                    .fixedSize()
                    Spacer()
                }
            }
        case .cancelled:
            AppLocalizedText("已取消上传")
                .foregroundStyle(.secondary)
            startControls
        case let .failed(message):
            Text(verbatim: message)
                .foregroundStyle(.red)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            startControls
        }
    }

    private var selectionSummary: some View {
        Text(items.count == 1 ? items[0].displayName
            : AppLocalization.format("已选择 %ld 个项目", locale: language.locale, [items.count]))
            .font(.headline)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var providerSummary: some View {
        Text(AppLocalization.string(plugin.configuration.provider.titleKey, language: language))
            .font(.caption)
            .foregroundStyle(.secondary)
    }

    private var startControls: some View {
        VStack(spacing: 10) {
            if plugin.configuration.provider == .s3,
               plugin.configuration.s3PublicCDNURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Picker(AppLocalization.string("链接有效期", language: language), selection: $selectedExpiry) {
                    ForEach(CloudShareExpiry.allCases) { expiry in
                        Text(AppLocalization.string(expiry.titleKey, language: language)).tag(expiry)
                    }
                }
                .pickerStyle(.menu)
                .frame(maxWidth: 260)
            }
            if plugin.configuration.provider == .iCloudDrive, !plugin.isICloudAvailable {
                AppLocalizedText("iCloud Drive 不可用：请确认已登录 iCloud 账户，且当前应用包含已签名的 iCloud 权限。")
                    .font(.caption)
                    .foregroundStyle(.orange)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Button(AppLocalization.string("上传并生成链接", language: language)) {
                copiedURL = nil
                plugin.startUpload(items: items, expiry: selectedExpiry)
            }
            .buttonStyle(.borderedProminent)
            .keyboardShortcut(.defaultAction)
            .disabled(plugin.configuration.provider == .iCloudDrive && !plugin.isICloudAvailable)
        }
    }

    private var cancelButton: some View {
        Button(AppLocalization.string("取消", language: language)) {
            plugin.cancelUpload()
        }
        .keyboardShortcut(.cancelAction)
    }

    private var historySection: some View {
        VStack(alignment: .leading, spacing: 8) {
            AppLocalizedText("最近分享")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            ScrollView(.vertical) {
                VStack(spacing: 6) {
                    ForEach(displayedHistory) { entry in
                        HStack(spacing: 8) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(verbatim: entry.fileName)
                                    .font(.caption.weight(.medium))
                                    .lineLimit(1)
                                Text(AppLocalization.string(entry.provider.titleKey, language: language))
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer(minLength: 4)
                            copyButton(entry.shareURL, compact: true).fixedSize()
                            if entry.provider == .s3, entry.objectKey != nil {
                                Button(role: .destructive) {
                                    pendingRemoteDeleteEntry = entry
                                } label: {
                                    Image(systemName: "trash")
                                        .frame(width: 22, height: 22)
                                        .contentShape(Rectangle())
                                }
                                .buttonStyle(.borderless)
                                .disabled(plugin.deletingEntryIDs.contains(entry.id))
                                .help(AppLocalization.string("删除远端文件", language: language))
                                .accessibilityLabel(AppLocalization.string("删除远端文件", language: language))
                            }
                            Button {
                                Task { await plugin.deleteHistoryEntry(entry, deleteRemote: false) }
                            } label: {
                                Image(systemName: "xmark.circle")
                                    .foregroundStyle(.secondary)
                                    .frame(width: 22, height: 22)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.borderless)
                            .disabled(plugin.deletingEntryIDs.contains(entry.id))
                            .help(AppLocalization.string("从历史移除", language: language))
                            .accessibilityLabel(AppLocalization.string("从历史移除", language: language))
                        }
                    }
                }
            }
            .frame(maxHeight: 132)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func copyButton(_ url: URL, compact: Bool = false) -> some View {
        let label = AppLocalization.string(copiedURL == url ? "已复制" : "复制链接", language: language)
        return Button(label) {
            let pasteboard = NSPasteboard.general
            pasteboard.clearContents()
            if pasteboard.setString(url.absoluteString, forType: .string) {
                copiedURL = url
                copyResetTask?.cancel()
                copyResetTask = Task {
                    try? await Task.sleep(for: .seconds(2))
                    guard !Task.isCancelled else { return }
                    if copiedURL == url {
                        copiedURL = nil
                    }
                }
            }
        }
        .controlSize(compact ? .small : .regular)
    }
}
