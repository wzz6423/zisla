import AppKit
import SwiftUI
import ZislaCore
import ZislaKit

struct LiveActivitySDKSettingsSection: View {
    @ObservedObject var server: LiveActivityServer
    @Environment(\.locale) private var locale
    @Environment(\.colorScheme) private var colorScheme
    @State private var showsToken = false
    @State private var copiedTarget: String?
    @State private var copiedResetTask: Task<Void, Never>?
    @State private var errorMessage: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(AppLocalization.string("实时活动 SDK", locale: locale))
                .font(.system(size: 13, weight: .medium))

            VStack(alignment: .leading, spacing: 12) {
                statusHeader
                Divider()
                socketPathRow
                Divider()
                httpToggleRow
                if server.httpEnabled {
                    Divider()
                    tokenRow
                }
                Divider()
                exampleBlock(
                    id: "cli",
                    labelKey: "命令行示例",
                    code: cliExample
                )
                if server.httpEnabled {
                    exampleBlock(
                        id: "curl",
                        labelKey: "HTTP 示例",
                        code: curlExample
                    )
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
        .onDisappear {
            copiedResetTask?.cancel()
            copiedResetTask = nil
        }
    }

    private var statusHeader: some View {
        HStack(spacing: 8) {
            Circle()
                .fill(server.isSocketRunning ? Color.zislaSuccess : Color.secondary)
                .frame(width: 8, height: 8)
            Text(AppLocalization.string(server.isSocketRunning ? "本地套接字运行中" : "本地套接字未运行", locale: locale))
                .font(.system(size: 12, weight: .medium))
            Spacer(minLength: 8)
            if server.isHTTPRunning, let endpoint = server.httpEndpointURL {
                Text(verbatim: endpoint.absoluteString)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
        }
    }

    private var socketPathRow: some View {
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
    }

    private var httpToggleRow: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(AppLocalization.string("启用本机回环 HTTP API", locale: locale))
                    .font(.system(size: 12, weight: .medium))
                Text(AppLocalization.string("仅监听 127.0.0.1 并要求 Bearer 令牌认证（默认关闭）。", locale: locale))
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            Toggle(
                AppLocalization.string("启用本机回环 HTTP API", locale: locale),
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
    }

    private var tokenRow: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(AppLocalization.string("访问令牌", locale: locale))
                        .font(.system(size: 12, weight: .medium))
                    Text(verbatim: displayedToken)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .textSelection(.enabled)
                }
                Spacer(minLength: 8)
                Button(AppLocalization.string(showsToken ? "隐藏" : "显示", locale: locale)) {
                    showsToken.toggle()
                }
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

    private var displayedToken: String {
        guard !server.bearerToken.isEmpty else { return "—" }
        return showsToken ? server.bearerToken : String(repeating: "•", count: 16)
    }

    private var cliExample: String {
        #"zislactl live-activity push --id build-1 --source ci --title "Build" --value "72%" --progress 0.72 --tone info --show-in-collapsed"#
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
