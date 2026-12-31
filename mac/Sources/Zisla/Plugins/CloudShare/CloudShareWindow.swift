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
    @State private var pendingRemoteDeleteEntry: CloudShareHistoryEntry?

    init(plugin: CloudSharePlugin, items: [FileShelfItem], language: AppLanguage) {
        self.plugin = plugin
        self.items = items
        self.language = language
        _selectedExpiry = State(initialValue: plugin.configuration.defaultExpiry)
    }

    var body: some View {
        VStack(spacing: 14) {
            mainContent
            if !plugin.history.isEmpty {
                Divider()
                historySection
            }
            if let statusMessage = plugin.statusMessage {
                Text(verbatim: statusMessage)
                    .font(.caption)
                    .foregroundStyle(.orange)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(20)
        .frame(width: 440)
        .fixedSize(horizontal: false, vertical: true)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.16), value: plugin.uploadState)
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
            if let image = ShelfLANTransfer.qrImage(entry.shareURL) {
                Image(decorative: image, scale: 4)
                    .resizable()
                    .interpolation(.none)
                    .frame(width: 184, height: 184)
                    .padding(6)
                    .background(Color.white.opacity(reduceTransparency ? 1 : 0.96), in: RoundedRectangle(cornerRadius: 10))
                    .accessibilityHidden(true)
            }
            if let expiresAt = entry.expiresAt {
                AppLocalizedFormatText("到期时间：%@", expiresAt.formatted(Date.FormatStyle(date: .abbreviated, time: .shortened, locale: language.locale)))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                AppLocalizedText("永久公开链接")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            HStack(spacing: 8) {
                ShelfLANTransferLink(url: entry.shareURL)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .environment(\.layoutDirection, .leftToRight)
                copyButton(entry.shareURL).fixedSize()
            }
        case .cancelled:
            AppLocalizedText("已取消上传")
                .foregroundStyle(.secondary)
            startControls
        case let .failed(message):
            Text(verbatim: message)
                .foregroundStyle(.red)
                .multilineTextAlignment(.center)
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
            Button(AppLocalization.string("上传并生成链接", language: language)) {
                copiedURL = nil
                plugin.startUpload(items: items, expiry: selectedExpiry)
            }
            .buttonStyle(.borderedProminent)
            .keyboardShortcut(.defaultAction)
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
                    ForEach(plugin.history.prefix(6)) { entry in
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
            }
        }
        .controlSize(compact ? .small : .regular)
    }
}
