import SwiftUI
import ZislaCore
import ZislaKit

struct AgentChatActivity: View {
    let turn: AgentChatSession.Turn
    let running: AIChatTools.Call?
    @State private var expanded: Bool?

    private var active: Bool { turn.answer == nil && turn.failure == nil }
    private var isExpanded: Bool { expanded ?? active }

    var body: some View {
        if active || !turn.results.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                Button {
                    expanded = !isExpanded
                } label: {
                    HStack(spacing: 6) {
                        if active {
                            ProgressView().controlSize(.mini).frame(width: 14)
                        } else {
                            Image(systemName: "bolt.horizontal.circle").frame(width: 14)
                        }
                        AppLocalizedText(active ? "正在处理" : "工具调用")
                        if !turn.results.isEmpty {
                            Text(verbatim: "·")
                            Text(verbatim: "\(turn.results.count)").monospacedDigit()
                        }
                        Text(verbatim: "·")
                        if let end = turn.finishedAt {
                            elapsed(end)
                        } else {
                            TimelineView(.periodic(from: .now, by: 1)) { elapsed($0.date) }
                        }
                        if !turn.results.isEmpty || running != nil {
                            Image(systemName: isExpanded ? "chevron.down" : "chevron.forward")
                                .font(.system(size: 9, weight: .medium))
                        }
                    }
                    .foregroundStyle(.secondary)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(turn.results.isEmpty && running == nil)
                if isExpanded, !turn.results.isEmpty || running != nil {
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(turn.results) { result in
                            ToolRow(result: result)
                        }
                        if let running {
                            HStack(spacing: 6) {
                                Image(systemName: "circle.dotted").frame(width: 14)
                                Text(verbatim: Self.label(running.name))
                                Text(verbatim: running.input).lineLimit(1).foregroundStyle(.secondary)
                            }
                            .frame(height: 20)
                        }
                    }
                    .background(alignment: .leading) {
                        Rectangle().fill(.secondary.opacity(0.24)).frame(width: 1)
                            .padding(.leading, 6.5).padding(.vertical, 9)
                    }
                }
            }
            .font(.system(size: 12))
        }
    }

    private func elapsed(_ end: Date) -> some View {
        Text(verbatim: Duration.seconds(max(0, end.timeIntervalSince(turn.startedAt))).formatted(.units(
            allowed: [.minutes, .seconds], width: .abbreviated, zeroValueUnits: .show(length: 1)
        ))).monospacedDigit()
    }

    private static func label(_ name: AIChatTools.Name) -> String {
        switch name {
        case .currentTime: AppLocalization.text("时间")
        case .searchSettings: AppLocalization.text("搜索设置")
        case .updateTasks: AppLocalization.text("任务清单")
        case .createNote: AppLocalization.text("新建随记")
        case .operateMac: AppLocalization.text("操作电脑")
        case .updateMemory: AppLocalization.text("长期记忆")
        case .manageMemory: AppLocalization.text("管理记忆")
        case .createBot: AppLocalization.text("创建 Bot")
        case .listBots, .updateBot: AppLocalization.text("管理 Bot")
        case .messageBot: AppLocalization.text("协作 Bot")
        case .manageSkills: AppLocalization.text("技能库")
        }
    }

    private struct ToolRow: View {
        let result: AgentChatSession.ToolResult
        @State private var open = false

        var body: some View {
            VStack(alignment: .leading, spacing: 4) {
                Button { open.toggle() } label: {
                    HStack(spacing: 6) {
                        Image(systemName: result.failed ? "exclamationmark.circle" : "checkmark.circle")
                            .foregroundStyle(result.failed ? Color.red : Color.secondary)
                            .frame(width: 14)
                        Text(verbatim: label(result.name)).foregroundStyle(.secondary)
                        Text(verbatim: result.input).lineLimit(1).truncationMode(.middle)
                        Image(systemName: open ? "chevron.down" : "chevron.forward")
                            .font(.system(size: 9)).foregroundStyle(.secondary)
                    }
                    .frame(height: 20)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                if open {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(verbatim: result.input).foregroundStyle(.secondary)
                        Divider()
                        Text(verbatim: result.output)
                    }
                    .textSelection(.enabled)
                    .font(.system(size: 11, design: .monospaced))
                    .padding(9).frame(maxWidth: .infinity, alignment: .leading)
                    .background(.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 8))
                    .padding(.leading, 20)
                }
            }
        }
    }
}
