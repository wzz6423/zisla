import AppKit
import SwiftUI
import ZislaCore
import ZislaKit

struct SkillManagementView: View {
    @ObservedObject var agent: AIAgentWorkspace
    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var syncModeSelectionNamespace
    @State private var pendingUninstallSkill: AgentSkill?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Skills")
                        .font(.system(size: 11, weight: .semibold))
                    Text(AppLocalization.text("统一存储并同步到已启用的 CLI"))
                        .font(.system(size: 9))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button {
                    agent.synchronizeManagedSkills()
                } label: {
                    Image(systemName: "arrow.triangle.2.circlepath")
                }
                .buttonStyle(.borderless)
                .help(AppLocalization.text("立即同步 Skills"))
            }

            skillLibraryRow

            VStack(alignment: .leading, spacing: 5) {
                Text(AppLocalization.text("同步方式"))
                    .font(.system(size: 10, weight: .medium))
                syncModePicker
                Text(agent.store.state.skillSyncConfiguration.mode.detail)
                    .font(.system(size: 9))
                    .foregroundStyle(.secondary)
            }

            VStack(alignment: .leading, spacing: 0) {
                Text(AppLocalization.text("同步目标"))
                    .font(.system(size: 10, weight: .medium))
                    .padding(.bottom, 4)
                ForEach(AgentSkillSyncDestination.allCases, id: \.self) { destination in
                    destinationRow(destination)
                    if destination != AgentSkillSyncDestination.allCases.last {
                        Divider()
                    }
                }
            }
            .padding(7)
            .background(Color.primary.opacity(0.05))
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))

            skillsList
        }
        .alert(
            AppLocalization.text("卸载 Skill？"),
            isPresented: Binding(
                get: { pendingUninstallSkill != nil },
                set: { if !$0 { pendingUninstallSkill = nil } }
            ),
            presenting: pendingUninstallSkill
        ) { skill in
            Button(AppLocalization.text("卸载"), role: .destructive) {
                pendingUninstallSkill = nil
                uninstallSkill(skill)
            }
            Button(AppLocalization.text("取消"), role: .cancel) {
                pendingUninstallSkill = nil
            }
        } message: { _ in
            Text(AppLocalization.text("普通 Skill 会移到废纸篓；由 npm、pnpm、yarn、bun 或 Homebrew 全局安装的 Skill 会调用对应包管理器卸载。"))
        }
    }

    private var skillLibraryRow: some View {
        HStack(spacing: 7) {
            Image(systemName: "folder.badge.gearshape")
                .foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 1) {
                Text(AppLocalization.text("受管库"))
                    .font(.system(size: 10, weight: .medium))
                Text(agent.managedSkillsDirectory.path)
                    .font(.system(size: 9, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .fitsSingleLine()
                    .truncationMode(.middle)
            }
            Spacer(minLength: 8)
            Button {
                guard let directory = agent.ensureManagedSkillsDirectory() else { return }
                NSWorkspace.shared.open(directory)
            } label: {
                Image(systemName: "folder")
            }
            .buttonStyle(.borderless)
            .help(AppLocalization.text("在访达中打开受管库"))
        }
        .padding(7)
        .background(Color.primary.opacity(0.05))
        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
    }

    private var syncModeBinding: Binding<AgentSkillSyncMode> {
        Binding(
            get: { agent.store.state.skillSyncConfiguration.mode },
            set: { agent.updateManagedSkillSyncMode($0) }
        )
    }

    private var syncModePicker: some View {
        HStack(spacing: 0) {
            ForEach(AgentSkillSyncMode.allCases, id: \.self) { mode in
                let isSelected = syncModeBinding.wrappedValue == mode
                Button {
                    guard !isSelected else { return }
                    if reduceMotion {
                        syncModeBinding.wrappedValue = mode
                    } else {
                        withAnimation(ZislaMotion.selection) {
                            syncModeBinding.wrappedValue = mode
                        }
                    }
                } label: {
                    Text(AppLocalization.text(mode.displayName))
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(isSelected ? Color.primary : Color.secondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 4)
                        .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                        .background {
                            if isSelected {
                                SelectionGlassBackground(cornerRadius: 5)
                                    .matchedGeometryEffect(
                                        id: "skill-sync-mode-selection",
                                        in: syncModeSelectionNamespace
                                    )
                            }
                        }
                }
                .buttonStyle(PressableStyle(hoverScale: 1.025, pressedScale: 0.95))
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(2)
        .background(Color.fillControl)
        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        .animation(reduceMotion ? nil : ZislaMotion.selection, value: syncModeBinding.wrappedValue)
    }

    private func destinationRow(_ destination: AgentSkillSyncDestination) -> some View {
        HStack(spacing: 7) {
            VStack(alignment: .leading, spacing: 1) {
                Text(AppLocalization.text(destination.displayName))
                    .font(.system(size: 10, weight: .medium))
                Text(agent.managedSkillDestinationDirectory(for: destination).path)
                    .font(.system(size: 9, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .fitsSingleLine()
                    .truncationMode(.middle)
            }
            .environment(\.layoutDirection, layoutDirection)
            Spacer(minLength: 0)
            Toggle("", isOn: Binding(
                get: { agent.store.state.skillSyncConfiguration.enabledDestinations.contains(destination) },
                set: { agent.setManagedSkillDestination(destination, enabled: $0) }
            ))
            .labelsHidden()
            .toggleStyle(.switch)
        }
        .environment(\.layoutDirection, .leftToRight)
        .padding(.vertical, 4)
    }

    @ViewBuilder
    private var skillsList: some View {
        if !agent.store.state.skills.isEmpty {
            Text(AppLocalization.text("已发现 Skills（%ld）", agent.store.state.skills.count))
                .font(.system(size: 10, weight: .medium))
            LazyVStack(alignment: .leading, spacing: 0) {
                ForEach(agent.store.state.skills) { skill in
                    HStack(spacing: 7) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(skill.name)
                                .font(.system(size: 10))
                            if let description = skill.description, !description.isEmpty {
                                Text(description)
                                    .font(.system(size: 9))
                                    .foregroundStyle(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .environment(\.layoutDirection, layoutDirection)
                        Text(skill.path)
                            .font(.system(size: 9, design: .monospaced))
                            .foregroundStyle(.tertiary)
                            .fitsSingleLine()
                            .truncationMode(.middle)
                        Button {
                            pendingUninstallSkill = skill
                        } label: {
                            Image(systemName: "trash")
                                .font(.system(size: 9))
                        }
                        .buttonStyle(.borderless)
                        .foregroundStyle(.secondary)
                        .help(AppLocalization.text("卸载 Skill"))
                        Toggle("", isOn: skillEnabledBinding(skill.path))
                            .labelsHidden()
                            .toggleStyle(.switch)
                    }
                    .environment(\.layoutDirection, .leftToRight)
                    .padding(.vertical, 2)
                }
            }
        }
    }

    private func uninstallSkill(_ skill: AgentSkill) {
        Task {
            _ = await agent.uninstallSkill(path: skill.path)
        }
    }

    private func skillEnabledBinding(_ path: String) -> Binding<Bool> {
        Binding(
            get: { agent.store.state.skills.first { $0.path == path }?.isEnabled ?? false },
            set: { agent.setSkill(path: path, enabled: $0) }
        )
    }
}
