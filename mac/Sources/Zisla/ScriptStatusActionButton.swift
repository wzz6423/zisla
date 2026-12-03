import AppKit
import SwiftUI
import ZislaCore
import ZislaKit

struct ScriptStatusActionButton: View {
    let card: ScriptStatusCard
    let action: ScriptStatusCard.Action
    let monitor: ScriptStatusMonitor

    @State private var pendingListener: ScriptStatusPortAction.Listener?
    @State private var confirmsTermination = false
    @State private var showsFailure = false
    @State private var isBusy = false
    @State private var copied = false

    private var label: String {
        switch action {
        case .openHTTPS: AppLocalization.text("打开链接")
        case .copySSHTarget: AppLocalization.text("复制 SSH 目标")
        case .copySSHCommand: AppLocalization.text("复制 SSH 命令")
        case let .stopTCPPort(port): AppLocalization.text("结束 TCP 端口 %ld 的监听", Int(port))
        }
    }

    private var symbol: String {
        switch action {
        case .openHTTPS: "arrow.up.right.square"
        case .copySSHTarget, .copySSHCommand: copied ? "checkmark" : "document.on.document"
        case .stopTCPPort: "stop.circle"
        }
    }

    var body: some View {
        let help = [label, action.httpsURL?.absoluteString ?? action.sshClipboardText]
            .compactMap { $0 }.joined(separator: " · ")
        IconButton(symbol: symbol, help: help, size: .compact) {
            Task { await activate() }
        }
        .accessibilityLabel(copied ? label + " · " + AppLocalization.text("已复制") : label)
        .disabled(isBusy)
        .onChange(of: card) {
            copied = false
            confirmsTermination = false
        }
        .confirmationDialog(label, isPresented: $confirmsTermination, titleVisibility: .visible, presenting: pendingListener) { listener in
            Button(AppLocalization.text("结束进程"), role: .destructive) {
                Task { await terminate(listener) }
            }
            Button(AppLocalization.text("取消"), role: .cancel) {}
        } message: { listener in
            Text(AppLocalization.text("%@（PID %ld）正在监听本机 TCP 端口 %ld。", listener.processName, Int(listener.pid), Int(listener.port)))
        }
        .alert(AppLocalization.text("操作失败"), isPresented: $showsFailure) {
            Button(AppLocalization.text("好"), role: .cancel) {}
        } message: {
            Text(AppLocalization.text("卡片或监听进程已变更，或系统拒绝了操作。"))
        }
    }

    private func activate() async {
        guard !isBusy else { return }
        isBusy = true
        defer { isBusy = false }
        guard await monitor.isCurrent(card) else {
            showsFailure = true
            return
        }
        switch action {
        case .openHTTPS:
            showsFailure = action.httpsURL.map { !NSWorkspace.shared.open($0) } ?? true
        case .copySSHTarget, .copySSHCommand:
            guard let text = action.sshClipboardText else { return }
            NSPasteboard.general.clearContents()
            copied = NSPasteboard.general.setString(text, forType: .string)
            showsFailure = !copied
        case let .stopTCPPort(port):
            let candidate = await Task.detached(priority: .userInitiated) {
                ScriptStatusPortAction.live.listener(on: port)
            }.value
            guard let listener = candidate, await monitor.isCurrent(card) else {
                showsFailure = true
                return
            }
            pendingListener = listener
            confirmsTermination = true
        }
    }

    private func terminate(_ listener: ScriptStatusPortAction.Listener) async {
        guard !isBusy else { return }
        isBusy = true
        defer { isBusy = false }
        guard await monitor.isCurrent(card) else {
            showsFailure = true
            return
        }
        showsFailure = await Task.detached(priority: .userInitiated) {
            !ScriptStatusPortAction.live.terminate(listener)
        }.value
    }
}
