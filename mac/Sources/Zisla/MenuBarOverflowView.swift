import AppKit
import SwiftUI
import ZislaCore
import ZislaKit

struct MenuBarOverflowView: View {
    @ObservedObject var controller: MenuBarOverflowController
    @Environment(\.locale) private var locale
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        HStack(spacing: 4) {
            if !controller.hasAccessibility {
                Button(action: controller.openAccessibilitySettings) { AppLocalizedText("授权辅助功能") }
                    .frame(maxWidth: .infinity)
            } else if controller.preferences.selections.isEmpty {
                Button(action: controller.showItemSettings) { AppLocalizedText("选择菜单栏项目") }
                    .frame(maxWidth: .infinity)
            } else {
                if controller.unconfirmedAction {
                    AppLocalizedText("无法确认菜单栏项目的响应")
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .help(localized("无法确认菜单栏项目的响应"))
                        .layoutPriority(1)
                } else if !controller.hasAvailableSelection, !controller.isRefreshing {
                    Button(action: controller.showItemSettings) { AppLocalizedText("菜单栏项目不可用") }
                        .help(localized("选择菜单栏项目"))
                        .layoutPriority(1)
                }
                selectedItems
            }

            Divider().frame(height: 14)
            let pinLabel = controller.preferences.pinned
                ? localized("取消固定二级栏") : localized("固定二级栏")
            Button(action: controller.togglePinned) {
                Image(systemName: controller.preferences.pinned ? "pin.fill" : "pin")
                    .frame(width: 21, height: 21)
            }
            .accessibilityLabel(pinLabel)
            .help(pinLabel)
            Button(action: controller.closePanel) {
                Image(systemName: "xmark").frame(width: 21, height: 21)
            }
            .accessibilityLabel(localized("关闭"))
            .help(localized("关闭"))
        }
        .buttonStyle(.borderless)
        .controlSize(.small)
        .padding(.horizontal, 6)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            if reduceTransparency {
                RoundedRectangle(cornerRadius: 12).fill(Color(nsColor: .windowBackgroundColor))
            } else if #available(macOS 26.0, *) {
                LiquidGlassPaneBackground(cornerRadius: 12)
            } else {
                RoundedRectangle(cornerRadius: 12).fill(.regularMaterial)
            }
        }
    }

    private var selectedItems: some View {
        let items = controller.itemsByID
        let selections = controller.preferences.selections
        return ScrollView(.horizontal) {
            HStack(spacing: 4) {
                ForEach(selections) { selection in
                    let item = items[selection.id]
                    let name = item?.name ?? selection.name
                    let preview = controller.previews[selection.id]
                    let canActivate = item?.action != nil
                    let feedback = [
                        canActivate ? nil : localized("菜单栏项目不可用"),
                        preview != nil && !controller.currentPreviewIDs.contains(selection.id)
                            ? localized("上次捕捉的菜单栏外观") : nil,
                    ].compactMap { $0 }.joined(separator: " · ")
                    Button {
                        if let item { controller.activate(item) }
                    } label: {
                        Group {
                            if let preview {
                                Image(decorative: preview.image, scale: 1)
                                    .resizable()
                                    .scaledToFit()
                                    .frame(width: min(132, preview.width), height: min(24, preview.height))
                            } else {
                                Text(name).lineLimit(1).frame(maxWidth: 132)
                            }
                        }
                        .padding(.horizontal, 4)
                        .frame(minWidth: 24, minHeight: 21)
                    }
                    .disabled(!canActivate || controller.isActivating)
                    .accessibilityLabel(name)
                    .accessibilityHint(feedback)
                    .help(feedback.isEmpty ? name : "\(name) – \(feedback)")
                }
            }
        }
        .scrollIndicators(.hidden)
    }

    private func localized(_ key: String) -> String {
        AppLocalization.string(key, locale: locale)
    }
}

struct MenuBarOverflowSettingsView: View {
    @ObservedObject var controller: MenuBarOverflowController
    @Environment(\.locale) private var locale

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if controller.hasAccessibility {
                picker
                if !controller.hasScreenRecording {
                    HStack {
                        AppLocalizedText("屏幕录制权限用于显示菜单栏项目的实际外观")
                            .foregroundStyle(.secondary)
                        Spacer(minLength: 8)
                        Button(action: controller.openScreenRecordingSettings) { AppLocalizedText("授权屏幕录制") }
                    }
                }
            } else {
                Button(action: controller.openAccessibilitySettings) { AppLocalizedText("授权辅助功能") }
            }
            let items = controller.itemsByID
            ForEach(controller.preferences.selections) { selection in
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(items[selection.id]?.name ?? selection.name).lineLimit(2)
                        if items[selection.id]?.action == nil {
                            AppLocalizedText("菜单栏项目不可用").foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 10)
                        systemPlacementButtons(for: selection.id)
                        Button(role: .destructive, action: { controller.remove(selection.id) }) {
                            Image(systemName: "minus.circle")
                        }
                        .buttonStyle(.borderless)
                        .accessibilityLabel(AppLocalization.string("移除", locale: locale))
                    }
                    if controller.systemPlacement.pending[selection.id] != nil {
                        AppLocalizedText("在系统设置中调整原项目后确认。时钟等固定项目由 macOS 管理。")
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 8)
        .onAppear { controller.setPickerVisible(true) }
        .onDisappear { controller.setPickerVisible(false) }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            controller.refresh()
        }
    }

    @ViewBuilder
    private func systemPlacementButtons(for id: MenuBarOverflowItemID) -> some View {
        if let pending = controller.systemPlacement.pending[id] {
            Button {
                controller.confirmSystemPlacement(for: id)
            } label: {
                if pending == .hide { AppLocalizedText("确认已从系统栏移出") }
                else { AppLocalizedText("确认已恢复到系统栏") }
            }
            .disabled(controller.isRefreshing || !controller.hasAccessibility)
            Button { controller.cancelSystemPlacement(for: id) } label: { AppLocalizedText("取消") }
        } else if controller.systemPlacement.hiddenByUser.contains(id) {
            Image(systemName: "checkmark.circle")
                .foregroundStyle(.secondary)
                .accessibilityLabel(AppLocalization.string("已确认移出系统栏", locale: locale))
            Button { controller.openSystemMenuSettings(for: id) } label: {
                AppLocalizedText("在系统设置中恢复")
            }
        } else {
            Button { controller.openSystemMenuSettings(for: id) } label: {
                AppLocalizedText("在系统设置中收纳")
            }
        }
    }

    private var picker: some View {
        let selected = Set(controller.preferences.selections.map(\.id))
        let available = controller.items.filter { !selected.contains($0.id) }
        let actionable = available.filter { $0.action != nil }
        let readOnly = available.filter { $0.action == nil }
        return HStack {
            if controller.isRefreshing {
                ProgressView().controlSize(.small).accessibilityLabel(AppLocalization.string("刷新", locale: locale))
            } else if controller.items.isEmpty {
                AppLocalizedText("没有可操作的菜单栏项目").foregroundStyle(.secondary)
            } else {
                Menu {
                    ForEach(actionable) { item in
                        Button { controller.add(item) } label: { Text(item.name) }
                    }
                    if !readOnly.isEmpty {
                        Section {
                            ForEach(readOnly) { item in
                                Button {} label: { Text(item.name) }.disabled(true)
                            }
                        } header: {
                            AppLocalizedText("系统未提供项目操作")
                        }
                    }
                } label: {
                    AppLocalizedText("选择菜单栏项目")
                }
                .disabled(available.isEmpty)
            }
            Spacer(minLength: 0)
            Button(action: controller.refresh) { AppLocalizedText("刷新") }
                .disabled(controller.isRefreshing)
        }
    }
}
