import SwiftUI
import ZislaCore
import ZislaKit

struct ShortcutsPanelModuleView: View {
    @ObservedObject var plugin: ShortcutsPanelPlugin
    var onOpenSettings: () -> Void
    @Environment(\.locale) private var locale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    private let gridColumns = Array(repeating: GridItem(.flexible(minimum: 120), spacing: 10), count: 4)

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            toolbar
            if let errorMessage = plugin.refreshError ?? plugin.persistenceError {
                errorBanner(errorMessage)
            }
            content
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .task {
            if plugin.shouldAutoRefresh {
                plugin.refreshShortcuts()
            }
        }
    }

    private var toolbar: some View {
        HStack(spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
                TextField(
                    AppLocalization.string("搜索快捷指令", locale: locale),
                    text: $plugin.searchQuery
                )
                .textFieldStyle(.plain)
                .font(.system(size: 12))
                .accessibilityLabel(AppLocalization.string("搜索快捷指令", locale: locale))
                if !plugin.searchQuery.isEmpty {
                    Button {
                        plugin.searchQuery = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .help(AppLocalization.string("清除", locale: locale))
                    .accessibilityLabel(AppLocalization.string("清除", locale: locale))
                }
            }
            .padding(.horizontal, 10)
            .frame(height: 30)
            .background(cardFill, in: RoundedRectangle(cornerRadius: 8, style: .continuous))

            HStack(spacing: 2) {
                ForEach(ShortcutsPanelLayout.allCases, id: \.self) { layout in
                    let isSelected = plugin.configuration.layout == layout
                    Button {
                        withAnimation(reduceMotion ? nil : .snappy(duration: 0.2)) {
                            plugin.setLayout(layout)
                        }
                    } label: {
                        Image(systemName: layout.symbol)
                            .font(.system(size: 12, weight: isSelected ? .semibold : .medium))
                            .foregroundStyle(isSelected ? Color.primary : Color.secondary)
                            .frame(width: 28, height: 26)
                            .background(
                                isSelected ? Color.primary.opacity(reduceTransparency ? 0.28 : 0.18) : Color.clear,
                                in: RoundedRectangle(cornerRadius: 6, style: .continuous)
                            )
                    }
                    .buttonStyle(.plain)
                    .help(AppLocalization.string(layout.titleKey, locale: locale))
                    .accessibilityLabel(AppLocalization.string(layout.titleKey, locale: locale))
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }
            .padding(2)
            .background(cardFill, in: RoundedRectangle(cornerRadius: 8, style: .continuous))

            Button {
                plugin.refreshShortcuts()
            } label: {
                Group {
                    if plugin.isRefreshing {
                        ProgressView()
                            .controlSize(.small)
                    } else {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 12, weight: .medium))
                    }
                }
                .frame(width: 30, height: 30)
                .background(cardFill, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
            .buttonStyle(.plain)
            .disabled(plugin.isRefreshing)
            .help(AppLocalization.string("刷新列表", locale: locale))
            .accessibilityLabel(AppLocalization.string("刷新列表", locale: locale))
        }
    }

    private func errorBanner(_ message: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Color.zislaError)
                .accessibilityHidden(true)
            Text(verbatim: message)
                .font(.system(size: 11))
                .foregroundStyle(.primary)
                .lineLimit(2)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(
            Color.zislaError.opacity(reduceTransparency ? 0.35 : 0.16),
            in: RoundedRectangle(cornerRadius: 8, style: .continuous)
        )
    }

    @ViewBuilder
    private var content: some View {
        if plugin.configuration.pins.isEmpty {
            VStack(spacing: 8) {
                Image(systemName: "square.stack.3d.up")
                    .font(.system(size: 28, weight: .light))
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
                AppLocalizedText("尚未固定快捷指令")
                    .font(.system(size: 14, weight: .semibold))
                AppLocalizedText("请先在「设置 → 快捷指令面板」中固定常用指令。")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                Button {
                    onOpenSettings()
                } label: {
                    AppLocalizedText("打开设置")
                        .font(.system(size: 12, weight: .medium))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 5)
                        .background(cardFill, in: Capsule())
                        .overlay(Capsule().strokeBorder(Color.strokeCard, lineWidth: 1))
                }
                .buttonStyle(ShortcutsPanelButtonStyle(reduceMotion: reduceMotion))
                .padding(.top, 2)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if plugin.filteredPins.isEmpty {
            VStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 22, weight: .light))
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
                AppLocalizedText("没有匹配的快捷指令")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView {
                switch plugin.configuration.layout {
                case .grid:
                    LazyVGrid(columns: gridColumns, spacing: 10) {
                        ForEach(plugin.filteredPins) { pin in
                            shortcutCard(pin)
                        }
                    }
                    .padding(.bottom, 6)
                case .list:
                    LazyVStack(spacing: 6) {
                        ForEach(plugin.filteredPins) { pin in
                            shortcutRow(pin)
                        }
                    }
                    .padding(.bottom, 6)
                }
            }
            .thinScrollChrome(softensEdges: true)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
    }

    private func shortcutCard(_ pin: PinnedShortcut) -> some View {
        let state = plugin.executionState(for: pin.id)
        let missing = plugin.isMissing(pin)
        let isRunning = state == .running
        return Button {
            plugin.run(pin)
        } label: {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .top) {
                    Image(systemName: pin.symbol)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 30, height: 30)
                        .background(
                            (missing ? Color.secondary : pin.accent.color),
                            in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                        )
                        .accessibilityHidden(true)
                    Spacer(minLength: 4)
                    stateIndicator(state, missing: missing)
                }
                Text(verbatim: pin.name)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(missing ? .secondary : .primary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, minHeight: 30, alignment: .topLeading)
            }
            .padding(10)
            .frame(maxWidth: .infinity, minHeight: 88, alignment: .topLeading)
            .background(cardFill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(borderColor(for: state, missing: missing), lineWidth: 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(ShortcutsPanelButtonStyle(reduceMotion: reduceMotion))
        .disabled(isRunning)
        .help(accessibilityText(for: pin, state: state, missing: missing))
        .accessibilityLabel(accessibilityText(for: pin, state: state, missing: missing))
    }

    private func shortcutRow(_ pin: PinnedShortcut) -> some View {
        let state = plugin.executionState(for: pin.id)
        let missing = plugin.isMissing(pin)
        let isRunning = state == .running
        return Button {
            plugin.run(pin)
        } label: {
            HStack(spacing: 10) {
                Image(systemName: pin.symbol)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 26, height: 26)
                    .background(
                        (missing ? Color.secondary : pin.accent.color),
                        in: RoundedRectangle(cornerRadius: 7, style: .continuous)
                    )
                    .accessibilityHidden(true)
                Text(verbatim: pin.name)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(missing ? .secondary : .primary)
                    .lineLimit(1)
                Spacer(minLength: 8)
                if missing {
                    AppLocalizedText("已缺失")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.primary.opacity(0.10), in: Capsule())
                } else if case let .failed(message) = state {
                    Text(verbatim: message)
                        .font(.system(size: 11))
                        .foregroundStyle(Color.zislaError)
                        .lineLimit(1)
                }
                stateIndicator(state, missing: missing)
            }
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity, minHeight: 42, alignment: .leading)
            .background(cardFill, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(borderColor(for: state, missing: missing), lineWidth: 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(ShortcutsPanelButtonStyle(reduceMotion: reduceMotion))
        .disabled(isRunning)
        .help(accessibilityText(for: pin, state: state, missing: missing))
        .accessibilityLabel(accessibilityText(for: pin, state: state, missing: missing))
    }

    @ViewBuilder
    private func stateIndicator(_ state: ShortcutsPanelExecutionState, missing: Bool) -> some View {
        switch state {
        case .running:
            ProgressView()
                .controlSize(.small)
        case .succeeded:
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Color.zislaSuccess)
        case .failed:
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Color.zislaError)
        case .idle:
            if missing {
                Image(systemName: "questionmark.circle")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func borderColor(for state: ShortcutsPanelExecutionState, missing: Bool) -> Color {
        switch state {
        case .running: Color.zislaInfo.opacity(0.6)
        case .succeeded: Color.zislaSuccess.opacity(0.6)
        case .failed: Color.zislaError.opacity(0.6)
        case .idle: missing ? Color.secondary.opacity(0.35) : Color.strokeCard
        }
    }

    private var cardFill: Color {
        reduceTransparency ? Color(white: 0.16) : Color.fillCard
    }

    private func accessibilityText(
        for pin: PinnedShortcut,
        state: ShortcutsPanelExecutionState,
        missing: Bool
    ) -> String {
        switch state {
        case .running:
            return AppLocalization.format("%@ 正在运行", locale: locale, [pin.name])
        case .succeeded:
            return AppLocalization.format("%@ 已完成", locale: locale, [pin.name])
        case let .failed(message):
            return AppLocalization.format("%@ 运行失败：%@", locale: locale, [pin.name, message])
        case .idle:
            if missing {
                return "\(pin.name) · \(AppLocalization.string("已缺失", locale: locale))"
            }
            return AppLocalization.format("运行 %@", locale: locale, [pin.name])
        }
    }
}

private struct ShortcutsPanelButtonStyle: ButtonStyle {
    let reduceMotion: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(!reduceMotion && configuration.isPressed ? 0.97 : 1)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .animation(reduceMotion ? nil : .snappy(duration: 0.14), value: configuration.isPressed)
    }
}
