import AppKit
import SwiftUI
import ZislaCore
import ZislaKit

struct LiveActivitySettingsView: View {
    static let previewActivityID = "zisla-preview"

    @ObservedObject var server: LiveActivityServer
    @ObservedObject var monitor: ScriptStatusMonitor
    @Environment(\.locale) private var locale
    @Environment(\.colorScheme) private var colorScheme
    @State private var showsConnectionGuide = false
    @State private var copiedTarget: String?
    @State private var copiedResetTask: Task<Void, Never>?
    @State private var errorMessage: String?

    private var isPreviewActive: Bool {
        monitor.liveActivities.contains { $0.id == Self.previewActivityID }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            mainCard
            connectionGuideCard
        }
        .onDisappear {
            copiedResetTask?.cancel()
            copiedResetTask = nil
        }
    }

    private var mainCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            statusRow
            Divider()
            httpToggleRow
            if server.httpEnabled {
                Divider()
                tokenRow
            }
            if let errorMessage {
                Text(verbatim: errorMessage)
                    .font(.system(size: 11))
                    .foregroundStyle(Color.zislaError)
            }
            if let lastError = server.lastError {
                Text(verbatim: lastError)
                    .font(.system(size: 10.5, design: .monospaced))
                    .foregroundStyle(Color.zislaError)
                    .textSelection(.enabled)
            }
        }
        .padding(16)
        .background(
            Color.primary.opacity(colorScheme == .dark ? 0.045 : 0.025),
            in: RoundedRectangle(cornerRadius: 14)
        )
    }

    private var statusRow: some View {
        HStack(spacing: 10) {
            Circle()
                .fill(server.isSocketRunning ? Color.zislaSuccess : Color.secondary)
                .frame(width: 8, height: 8)
            VStack(alignment: .leading, spacing: 2) {
                Text(AppLocalization.string(server.isSocketRunning ? "本地套接字运行中" : "本地套接字未运行", locale: locale))
                    .font(.system(size: 13, weight: .medium))
                Text(AppLocalization.string("让外部脚本和本地工具将实时进度与状态推送到灵动岛。", locale: locale))
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            Button(AppLocalization.string(isPreviewActive ? "清除测试" : "发送测试", locale: locale)) {
                togglePreviewActivity()
            }
            .settingsSearchAnchor(.row(AppLocalization.string("发送测试", locale: locale)))
        }
    }

    private var httpToggleRow: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(AppLocalization.string("本机 HTTP 接口", locale: locale))
                    .font(.system(size: 13, weight: .medium))
                Text(AppLocalization.string("仅监听 127.0.0.1，需携带访问令牌（默认关闭）。", locale: locale))
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            Toggle(
                AppLocalization.string("本机 HTTP 接口", locale: locale),
                isOn: Binding(
                    get: { server.httpEnabled },
                    set: { enabled in
                        do {
                            try server.setHTTPEnabled(enabled)
                            errorMessage = nil
                        } catch {
                            errorMessage = AppLocalization.string("无法切换本机 HTTP 服务状态。", locale: locale)
                        }
                    }
                )
            )
            .toggleStyle(.switch)
            .labelsHidden()
        }
        .settingsSearchAnchor(.row(AppLocalization.string("本机 HTTP 接口", locale: locale)))
    }

    private var tokenRow: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(AppLocalization.string("访问令牌", locale: locale))
                    .font(.system(size: 13, weight: .medium))
                if let endpoint = server.httpEndpointURL {
                    Text(verbatim: endpoint.absoluteString)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .textSelection(.enabled)
                }
            }
            Spacer(minLength: 8)
            copyButton(id: "token", value: server.bearerToken)
            Button(AppLocalization.string("轮换令牌", locale: locale)) {
                do {
                    _ = try server.rotateToken()
                    errorMessage = nil
                } catch {
                    errorMessage = AppLocalization.string("无法轮换访问令牌。", locale: locale)
                }
            }
        }
    }

    private var connectionGuideCard: some View {
        DisclosureGroup(isExpanded: $showsConnectionGuide) {
            VStack(alignment: .leading, spacing: 12) {
                Divider()
                    .padding(.top, 8)
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(AppLocalization.string("Unix 套接字路径", locale: locale))
                            .font(.system(size: 12, weight: .medium))
                        Text(verbatim: server.socketURL.path)
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .textSelection(.enabled)
                    }
                    Spacer(minLength: 8)
                    copyButton(id: "socket", value: server.socketURL.path)
                }
                exampleBlock(id: "cli", labelKey: "命令行示例", code: cliExample)
                if server.httpEnabled {
                    exampleBlock(id: "curl", labelKey: "HTTP 示例", code: curlExample)
                }
            }
        } label: {
            Text(AppLocalization.string("接入方式", locale: locale))
                .font(.system(size: 13, weight: .medium))
        }
        .padding(16)
        .background(
            Color.primary.opacity(colorScheme == .dark ? 0.045 : 0.025),
            in: RoundedRectangle(cornerRadius: 14)
        )
        .settingsSearchAnchor(.row(AppLocalization.string("接入方式", locale: locale)))
    }

    private func exampleBlock(id: String, labelKey: String, code: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(AppLocalization.string(labelKey, locale: locale))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                Spacer(minLength: 8)
                copyButton(id: id, value: code)
            }
            Text(verbatim: code)
                .font(.system(size: 10.5, design: .monospaced))
                .foregroundStyle(.secondary)
                .textSelection(.enabled)
                .padding(8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    Color.primary.opacity(colorScheme == .dark ? 0.06 : 0.04),
                    in: RoundedRectangle(cornerRadius: 8)
                )
        }
    }

    private func copyButton(id: String, value: String) -> some View {
        Button(AppLocalization.string(copiedTarget == id ? "已复制" : "复制", locale: locale)) {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(value, forType: .string)
            copiedTarget = id
            copiedResetTask?.cancel()
            copiedResetTask = Task { @MainActor in
                do {
                    try await Task.sleep(for: .seconds(2))
                } catch {
                    return
                }
                guard !Task.isCancelled, copiedTarget == id else { return }
                copiedTarget = nil
                copiedResetTask = nil
            }
        }
        .disabled(value.isEmpty)
    }

    private func togglePreviewActivity() {
        do {
            if isPreviewActive {
                _ = try server.removeLocal(id: Self.previewActivityID)
            } else {
                _ = try server.pushLocal(previewPayload)
            }
            errorMessage = nil
        } catch {
            errorMessage = AppLocalization.string("无法推送测试活动。", locale: locale)
        }
    }

    private var previewPayload: LiveActivityPayload {
        LiveActivityPayload(
            id: Self.previewActivityID,
            source: "zisla",
            title: AppLocalization.string("实时活动", locale: locale),
            subtitle: AppLocalization.string("测试卡片", locale: locale),
            value: "72%",
            symbol: "bolt.horizontal.circle",
            progress: 0.72,
            tone: .info,
            ttlSeconds: 60,
            priority: 10,
            showInCollapsed: true
        )
    }

    private var cliExample: String {
        let prefix = server.directoryURL.lastPathComponent == "zisla-debug" ? "ZISLA_DEBUG=1 " : ""
        return #"\#(prefix)zislactl live-activity push --id build-1 --source ci --title "Build" --value "72%" --progress 0.72 --tone info --show-in-collapsed"#
    }

    private var curlExample: String {
        let port = server.boundHTTPPort ?? LiveActivityPaths.defaultHTTPPort
        let tokenPath = server.tokenURL.path.replacingOccurrences(of: "'", with: "'\\''")
        return """
        curl -sS -X POST http://127.0.0.1:\(port)/v1/live-activities \\
          -H "Authorization: Bearer $(cat '\(tokenPath)')" \\
          -H "Content-Type: application/json" \\
          -d '{"schemaVersion":1,"id":"build-1","source":"ci","title":"Build","value":"72%","progress":0.72,"tone":"info","showInCollapsed":true}'
        """
    }
}
