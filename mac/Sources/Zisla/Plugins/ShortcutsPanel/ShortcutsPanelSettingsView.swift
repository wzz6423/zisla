import SwiftUI
import UniformTypeIdentifiers
import ZislaCore
import ZislaKit

struct ShortcutsPanelSettingsView: View {
    @ObservedObject var plugin: ShortcutsPanelPlugin
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.locale) private var locale
    @Environment(\.islandVisualStyle) private var visualStyle
    @Environment(\.islandHaptic) private var haptic
    @State private var availableQuery = ""
    @State private var draggedPinID: UUID?

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            layoutCard
            if let errorMessage = plugin.persistenceError {
                inlineError(errorMessage)
            }
            pinnedSection
            availableSection
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .settingsSearchAnchor(.row(ShortcutsPanelPlugin.titleKey))
        .task {
            if plugin.shouldAutoRefresh {
                plugin.refreshShortcuts()
            }
        }
    }

    private var layoutCard: some View {
        HStack(spacing: 12) {
            AppLocalizedText("布局")
                .font(.system(size: 13, weight: .medium))
            Spacer(minLength: 8)
            DraggableGlassSelector(
                selection: Binding(
                    get: { plugin.configuration.layout },
                    set: { plugin.setLayout($0) }
                ),
                options: Array(ShortcutsPanelLayout.allCases),
                selectionID: "shortcuts-panel-layout-selection",
                usesLiquidGlass: visualStyle == .transparent,
                accessibilityLabel: { AppLocalization.string($0.titleKey, locale: locale) },
                onDragSelectionChange: { haptic(.alignment) }
            ) { layout, isActive in
                HStack(spacing: 4) {
                    Image(systemName: layout.symbol)
                        .font(.system(size: 11, weight: .semibold))
                    Text(AppLocalization.string(layout.titleKey, locale: locale))
                        .fitsSingleLine()
                }
                .font(.system(size: 11, weight: isActive ? .semibold : .medium))
                .foregroundStyle(isActive ? Color.primary : Color.secondary)
                .padding(.horizontal, 12)
                .frame(minHeight: 24)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(cardBackground, in: RoundedRectangle(cornerRadius: 14))
        .settingsSearchAnchor(.row("布局"))
    }

    private var pinnedSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            AppLocalizedText("已固定快捷指令")
                .font(.system(size: 13, weight: .medium))
            VStack(spacing: 0) {
                if plugin.configuration.pins.isEmpty {
                    AppLocalizedText("暂无已固定的快捷指令")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, minHeight: 52)
                } else {
                    ForEach(Array(plugin.configuration.pins.enumerated()), id: \.element.id) { index, pin in
                        if index > 0 { Divider() }
                        pinnedRow(pin, index: index, total: plugin.configuration.pins.count)
                    }
                }
            }
            .padding(.horizontal, 16)
            .background(cardBackground, in: RoundedRectangle(cornerRadius: 14))
        }
        .settingsSearchAnchor(.row("已固定快捷指令"))
    }

    private func pinnedRow(_ pin: PinnedShortcut, index: Int, total: Int) -> some View {
        let missing = plugin.isMissing(pin)
        return HStack(spacing: 10) {
            Image(systemName: pin.symbol)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 26, height: 26)
                .background(
                    (missing ? Color.secondary : pin.accent.color),
                    in: RoundedRectangle(cornerRadius: 7, style: .continuous)
                )
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: pin.name)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(missing ? .secondary : .primary)
                    .lineLimit(1)
                if missing {
                    AppLocalizedText("已缺失")
                        .font(.system(size: 10))
                        .foregroundStyle(Color.zislaWarning)
                }
            }

            Spacer(minLength: 8)

            ShortcutsPanelIconPicker(
                selectedSymbol: pin.symbol,
                accentColor: pin.accent.color,
                accessibilityTitle: AppLocalization.string("图标", locale: locale),
                onSelect: { symbol in
                    plugin.updatePin(id: pin.id, symbol: symbol)
                }
            )

            Menu {
                ForEach(ShortcutsPanelAccent.allCases, id: \.self) { accent in
                    Button {
                        plugin.updatePin(id: pin.id, accent: accent)
                    } label: {
                        Text(AppLocalization.string(accent.titleKey, locale: locale))
                    }
                }
            } label: {
                Circle()
                    .fill(pin.accent.color)
                    .frame(width: 14, height: 14)
                    .frame(width: 24, height: 24)
            }
            .menuStyle(.borderlessButton)
            .frame(width: 32)
            .help(AppLocalization.string("颜色", locale: locale))
            .accessibilityLabel(AppLocalization.string("颜色", locale: locale))

            Button {
                plugin.movePin(id: pin.id, offset: -1)
            } label: {
                Image(systemName: "arrow.up")
                    .font(.system(size: 11, weight: .medium))
            }
            .buttonStyle(.borderless)
            .disabled(index == 0)
            .help(AppLocalization.string("上移", locale: locale))
            .accessibilityLabel(AppLocalization.string("上移", locale: locale))

            Button {
                plugin.movePin(id: pin.id, offset: 1)
            } label: {
                Image(systemName: "arrow.down")
                    .font(.system(size: 11, weight: .medium))
            }
            .buttonStyle(.borderless)
            .disabled(index == total - 1)
            .help(AppLocalization.string("下移", locale: locale))
            .accessibilityLabel(AppLocalization.string("下移", locale: locale))

            Button {
                plugin.unpin(id: pin.id)
            } label: {
                Image(systemName: "pin.slash")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.borderless)
            .help(AppLocalization.string("取消固定", locale: locale))
            .accessibilityLabel(AppLocalization.string("取消固定", locale: locale))
        }
        .padding(.vertical, 8)
        .frame(minHeight: 46)
        .onDrag {
            draggedPinID = pin.id
            return NSItemProvider(object: pin.id.uuidString as NSString)
        }
        .onDrop(
            of: ReorderDropDelegate<UUID>.supportedTypes,
            delegate: ReorderDropDelegate(
                destination: pin.id,
                dragging: $draggedPinID,
                move: { source, destination in
                    plugin.movePin(id: source, to: destination)
                }
            )
        )
    }

    private var availableSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                AppLocalizedText("可用快捷指令")
                    .font(.system(size: 13, weight: .medium))
                Spacer(minLength: 8)
                Button {
                    plugin.refreshShortcuts()
                } label: {
                    HStack(spacing: 5) {
                        if plugin.isRefreshing {
                            ProgressView()
                                .controlSize(.small)
                        } else {
                            Image(systemName: "arrow.clockwise")
                                .font(.system(size: 11, weight: .medium))
                        }
                        AppLocalizedText("刷新列表")
                    }
                }
                .disabled(plugin.isRefreshing)
            }

            if let errorMessage = plugin.refreshError {
                inlineError(errorMessage)
            }

            if plugin.availableShortcuts != nil {
                TextField(
                    AppLocalization.string("搜索快捷指令", locale: locale),
                    text: $availableQuery
                )
            }

            VStack(spacing: 0) {
                if plugin.availableShortcuts == nil {
                    AppLocalizedText("点击刷新以读取本机 Apple 快捷指令")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, minHeight: 56)
                } else {
                    let shortcuts = plugin.filteredAvailable(query: availableQuery)
                    if shortcuts.isEmpty {
                        AppLocalizedText(
                            availableQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                ? "暂无可用快捷指令"
                                : "没有匹配的快捷指令"
                        )
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, minHeight: 56)
                    } else {
                        ForEach(Array(shortcuts.enumerated()), id: \.element.id) { index, shortcut in
                            if index > 0 { Divider() }
                            availableRow(shortcut)
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .background(cardBackground, in: RoundedRectangle(cornerRadius: 14))
        }
        .settingsSearchAnchor(.row("可用快捷指令"))
    }

    private func availableRow(_ shortcut: AppleShortcut) -> some View {
        let pinned = plugin.isPinned(id: shortcut.id)
        return HStack(spacing: 10) {
            Text(verbatim: shortcut.name)
                .font(.system(size: 13))
                .lineLimit(1)
            Spacer(minLength: 8)
            if pinned {
                AppLocalizedText("已固定")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
            } else {
                Button(AppLocalization.text("固定")) {
                    plugin.pin(shortcut)
                }
            }
        }
        .padding(.vertical, 8)
        .frame(minHeight: 42)
    }

    private func inlineError(_ message: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Color.zislaError)
                .accessibilityHidden(true)
            Text(verbatim: message)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
        }
    }

    private var cardBackground: Color {
        Color.primary.opacity(colorScheme == .dark ? 0.045 : 0.025)
    }
}

private struct ShortcutsPanelIconPicker: View {
    let selectedSymbol: String
    let accentColor: Color
    let accessibilityTitle: String
    let onSelect: (String) -> Void
    @State private var isPresented = false

    private let columns = Array(repeating: GridItem(.fixed(32), spacing: 6), count: 5)

    var body: some View {
        Button {
            isPresented.toggle()
        } label: {
            Image(systemName: selectedSymbol)
                .font(.system(size: 12))
                .frame(width: 24, height: 24)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .frame(width: 32)
        .help(accessibilityTitle)
        .accessibilityLabel(accessibilityTitle)
        .popover(isPresented: $isPresented, arrowEdge: .bottom) {
            LazyVGrid(columns: columns, spacing: 6) {
                ForEach(ShortcutsPanelSymbols.all, id: \.self) { symbol in
                    let isSelected = symbol == selectedSymbol
                    Button {
                        onSelect(symbol)
                        isPresented = false
                    } label: {
                        Image(systemName: symbol)
                            .font(.system(size: 14, weight: isSelected ? .semibold : .regular))
                            .foregroundStyle(isSelected ? accentColor : .primary)
                            .frame(width: 32, height: 32)
                            .background(
                                isSelected ? accentColor.opacity(0.16) : Color.primary.opacity(0.05),
                                in: RoundedRectangle(cornerRadius: 7, style: .continuous)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .strokeBorder(isSelected ? accentColor.opacity(0.6) : Color.clear, lineWidth: 1)
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }
            .padding(10)
        }
    }
}
