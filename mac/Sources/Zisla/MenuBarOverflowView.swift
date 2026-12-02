import AppKit
import SwiftUI
import ZislaCore
import ZislaKit

struct MenuBarOverflowView: View {
    @ObservedObject var controller: MenuBarOverflowController
    @Environment(\.locale) private var locale
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        HStack(spacing: 6) {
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

            Divider().frame(height: 21)
            let pinLabel = controller.preferences.pinned
                ? localized("取消固定二级栏") : localized("固定二级栏")
            Button(action: controller.togglePinned) {
                Image(systemName: controller.preferences.pinned ? "pin.fill" : "pin")
                    .frame(width: 26, height: 30)
            }
            .accessibilityLabel(pinLabel)
            .help(pinLabel)
            Button(action: controller.closePanel) {
                Image(systemName: "xmark").frame(width: 26, height: 30)
            }
            .accessibilityLabel(localized("关闭"))
            .help(localized("关闭"))
        }
        .buttonStyle(.borderless)
        .padding(.horizontal, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            if reduceTransparency {
                RoundedRectangle(cornerRadius: 18).fill(Color(nsColor: .windowBackgroundColor))
            } else if #available(macOS 26.0, *) {
                LiquidGlassPaneBackground(cornerRadius: 18)
            } else {
                RoundedRectangle(cornerRadius: 18).fill(.regularMaterial)
            }
        }
    }

    private var selectedItems: some View {
        let items = controller.itemsByID
        let selections = controller.preferences.selections
        let counts = Dictionary(grouping: selections, by: \.id.bundleIdentifier)
        return ScrollView(.horizontal) {
            HStack(spacing: 4) {
                ForEach(selections) { selection in
                    let item = items[selection.id]
                    let name = item?.name ?? selection.name
                    let icon = item.flatMap { NSRunningApplication(processIdentifier: $0.pid)?.icon }
                    Button {
                        if let item { controller.activate(item) }
                    } label: {
                        HStack(spacing: 4) {
                            if let icon {
                                Image(nsImage: icon).resizable().scaledToFit().frame(width: 20, height: 20)
                            } else {
                                Image(systemName: "app").frame(width: 20, height: 20)
                            }
                            if (counts[selection.id.bundleIdentifier]?.count ?? 0) > 1 {
                                Text(name).lineLimit(1).frame(maxWidth: 130)
                            }
                        }
                        .padding(.horizontal, 6)
                        .frame(minWidth: 34, minHeight: 32)
                    }
                    .disabled(item == nil || controller.isActivating)
                    .accessibilityLabel(name)
                    .help(item == nil ? "\(name) – \(localized("菜单栏项目不可用"))" : name)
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
            } else {
                Button(action: controller.openAccessibilitySettings) { AppLocalizedText("授权辅助功能") }
            }
            let items = controller.itemsByID
            ForEach(controller.preferences.selections) { selection in
                HStack {
                    Text(items[selection.id]?.name ?? selection.name)
                        .lineLimit(2)
                    if items[selection.id] == nil {
                        AppLocalizedText("菜单栏项目不可用").foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 10)
                    Button(role: .destructive, action: { controller.remove(selection.id) }) {
                        Image(systemName: "minus.circle")
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel(AppLocalization.string("移除", locale: locale))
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

    private var picker: some View {
        let selected = Set(controller.preferences.selections.map(\.id))
        let available = controller.items.filter { !selected.contains($0.id) }
        return HStack {
            if controller.isRefreshing {
                ProgressView().controlSize(.small).accessibilityLabel(AppLocalization.string("刷新", locale: locale))
            } else if controller.items.isEmpty {
                AppLocalizedText("没有可操作的菜单栏项目").foregroundStyle(.secondary)
            } else {
                Menu {
                    ForEach(available) { item in
                        Button { controller.add(item) } label: { Text(item.name) }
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
