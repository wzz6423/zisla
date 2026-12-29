import SwiftUI
import ZislaCore
import ZislaKit

struct AssistantGatewayRow: View {
    let store: AIAgentStore
    @State private var gateway = AssistantGateway.magpie
    @State private var port = String(AssistantGateway.magpie.defaultPort)
    @State private var model = ""
    @State private var models: [(name: String, contextWindow: Int?)] = []
    @State private var request: UUID?
    @State private var issue: String?

    var body: some View {
        DisclosureGroup(AppLocalization.text("本机网关")) {
            HStack(spacing: 7) {
                Picker(AppLocalization.text("本机网关"), selection: $gateway) {
                    ForEach(AssistantGateway.allCases, id: \.self) { item in Text(verbatim: item.rawValue).tag(item) }
                }.labelsHidden().frame(width: 110).settingsGlassMenuPicker()
                Text(verbatim: "127.0.0.1").font(.caption.monospaced()).foregroundStyle(.secondary)
                TextField(AppLocalization.text("URL / IP:端口"), text: $port)
                    .textFieldStyle(SettingsGlassTextFieldStyle()).frame(width: 68)
                TextField(AppLocalization.text("模型名"), text: $model)
                    .textFieldStyle(SettingsGlassTextFieldStyle())
                if !models.isEmpty {
                    Menu {
                        ForEach(models, id: \.name) { entry in
                            Button {
                                model = entry.name
                            } label: {
                                if let window = entry.contextWindow {
                                    Text(verbatim: "\(entry.name) · \(AIContextWindowEstimator.formatTokens(window))")
                                } else {
                                    Text(verbatim: entry.name)
                                }
                            }
                        }
                    } label: { Image(systemName: "list.bullet") }
                        .menuStyle(.borderlessButton).fixedSize()
                        .accessibilityLabel(AppLocalization.text("选择 AI 模型"))
                }
                if request != nil {
                    ProgressView().controlSize(.small)
                } else {
                    Button(AppLocalization.text("刷新"), systemImage: "arrow.clockwise") { request = UUID() }
                        .buttonStyle(.borderless).labelStyle(.iconOnly).disabled(!validPort)
                }
                Button(AppLocalization.text("添加")) {
                    guard let port = Int(port) else { return }
                    let trimmed = model.trimmingCharacters(in: .whitespacesAndNewlines)
                    let contextWindow = models.first { $0.name == trimmed }?.contextWindow
                    do {
                        try gateway.add(model: trimmed, port: port, contextWindow: contextWindow, to: store)
                        model = ""
                        issue = nil
                    } catch { issue = AppLocalization.text("操作失败") }
                }
                .disabled(!validPort || model.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            if let issue { Text(verbatim: issue).foregroundStyle(.orange).font(.caption) }
            AppLocalizedText("请求由网关转发。切换网关账号或路由会改变后续请求的目标。")
                .font(.caption).foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .onChange(of: gateway) { _, new in
            port = String(new.defaultPort)
            reset()
        }
        .onChange(of: port) { _, _ in reset() }
        .task(id: request) {
            guard let request, let port = Int(port) else { return }
            issue = nil
            defer {
                if self.request == request { self.request = nil }
            }
            do {
                let results = try await gateway.modelsWithContext(port: port)
                guard !Task.isCancelled, request == self.request else { return }
                models = results
            } catch {
                guard !Task.isCancelled, request == self.request else { return }
                issue = AppLocalization.text("无法读取网关模型列表。请检查网关或手动输入模型名。")
            }
        }
    }

    private var validPort: Bool { (1024...65535).contains(Int(port) ?? 0) }

    private func reset() {
        request = nil
        issue = nil
        model = ""
        models = []
    }
}
