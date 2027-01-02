import AppKit
import SwiftUI
import ZislaCore
import ZislaKit

struct LiveActivitySettingsView: View {
    @ObservedObject var server: LiveActivityServer
    @Environment(\.locale) private var locale
    @Environment(\.colorScheme) private var colorScheme
    @State private var showsConnectionGuide = false
    @State private var showsToken = false
    @State private var copiedTarget: String?
    @State private var copiedResetTask: Task<Void, Never>?
    @State private var rotatedRecently = false
    @State private var rotatedResetTask: Task<Void, Never>?
    @State private var errorMessage: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            mainCard
            connectionGuideCard
        }
        .onChange(of: server.httpEnabled) { _, enabled in
            if !enabled {
                resetTokenState()
            }
        }
        .onDisappear {
            copiedResetTask?.cancel()
            copiedResetTask = nil
            resetTokenState()
        }
    }

    private var mainCard: some View {
        VStack(alignment: .leading, spacing: 12) {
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

    private var httpToggleRow: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(AppLocalization.string("本机 HTTP 接口", locale: locale))
                    .font(.system(size: 13, weight: .medium))
                Text(AppLocalization.string("仅监听 127.0.0.1，需携带访问令牌（默认关闭）。", locale: locale))
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                if server.httpEnabled, let endpoint = server.httpEndpointURL {
                    Text(verbatim: endpoint.absoluteString)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .textSelection(.enabled)
                }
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
        HStack(alignment: .top, spacing: 8) {
            VStack(alignment: .leading, spacing: 4) {
                Text(AppLocalization.string("访问令牌", locale: locale))
                    .font(.system(size: 13, weight: .medium))
                Text(verbatim: Self.displayToken(server.bearerToken, revealed: showsToken))
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(showsToken ? .primary : .secondary)
                    .lineLimit(showsToken ? 3 : 1)
                    .truncationMode(.middle)
                    .textSelection(.enabled)
            }
            Spacer(minLength: 8)
            Button(AppLocalization.string(showsToken ? "隐藏" : "显示", locale: locale)) {
                showsToken.toggle()
            }
            .disabled(server.bearerToken.isEmpty)
            copyButton(id: "token", value: server.bearerToken)
            Button(AppLocalization.string(rotatedRecently ? "已轮换" : "轮换令牌", locale: locale)) {
                rotateBearerToken()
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

    private func rotateBearerToken() {
        do {
            _ = try server.rotateToken()
            errorMessage = nil
            if copiedTarget == "token" {
                copiedResetTask?.cancel()
                copiedResetTask = nil
                copiedTarget = nil
            }
            rotatedRecently = true
            rotatedResetTask?.cancel()
            rotatedResetTask = Task { @MainActor in
                do {
                    try await Task.sleep(for: .seconds(2))
                } catch {
                    return
                }
                guard !Task.isCancelled else { return }
                rotatedRecently = false
                rotatedResetTask = nil
            }
        } catch {
            errorMessage = AppLocalization.string("无法轮换访问令牌。", locale: locale)
        }
    }

    private func resetTokenState() {
        showsToken = false
        rotatedRecently = false
        rotatedResetTask?.cancel()
        rotatedResetTask = nil
    }

    nonisolated static func displayToken(_ token: String, revealed: Bool) -> String {
        guard !token.isEmpty else { return "" }
        if revealed {
            return token
        }
        return "••••••••••••" + (token.count >= 8 ? String(token.suffix(4)) : "")
    }

    nonisolated static func shellQuotedPath(_ path: String) -> String {
        let isSafeUnquoted = path.unicodeScalars.allSatisfy { scalar in
            (scalar.value >= 0x41 && scalar.value <= 0x5A)
                || (scalar.value >= 0x61 && scalar.value <= 0x7A)
                || (scalar.value >= 0x30 && scalar.value <= 0x39)
                || scalar == "." || scalar == "_" || scalar == "/" || scalar == "-"
        }
        if isSafeUnquoted {
            return path
        }
        return "'" + path.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    nonisolated static func resolvedCLIExecutable(
        bundleURL: URL = Bundle.main.bundleURL,
        fileManager: FileManager = .default
    ) -> String {
        let bundledPath = bundleURL.appendingPathComponent("Contents/Helpers/zislactl", isDirectory: false).path
        if fileManager.isExecutableFile(atPath: bundledPath) {
            return shellQuotedPath(bundledPath)
        }
        return "zislactl"
    }

    nonisolated static func cliExample(directoryURL: URL, executable: String) -> String {
        let prefix = (directoryURL.lastPathComponent == "zisla-debug" && !executable.contains("/zisla-debug.app/"))
            ? "ZISLA_DEBUG=1 "
            : ""
        return #"\#(prefix)\#(executable) live-activity push --id build-1 --source ci --title "Build" --value "72%" --progress 0.72 --tone info --show-in-collapsed"#
    }

    private var cliExample: String {
        Self.cliExample(directoryURL: server.directoryURL, executable: Self.resolvedCLIExecutable())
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
