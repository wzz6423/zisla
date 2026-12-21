import AppKit
import Carbon.HIToolbox
import SwiftUI
import ZislaCore
import ZislaKit

@MainActor
final class CommandPaletteWindow: NSPanel {
    enum Key {
        case up, down, submit, escape
    }

    var onKey: ((Key) -> Bool)?

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown,
           event.modifierFlags.intersection([.shift, .control, .option, .command]).isEmpty,
           (firstResponder as? NSTextView)?.hasMarkedText() != true {
            let key: Key? = switch Int(event.keyCode) {
            case kVK_UpArrow: .up
            case kVK_DownArrow: .down
            case kVK_Return, kVK_ANSI_KeypadEnter: .submit
            case kVK_Escape: .escape
            default: nil
            }
            if let key, key == .escape || firstResponder is NSTextView {
                if event.isARepeat, key == .submit || key == .escape { return }
                if onKey?(key) == true { return }
            }
        }
        super.sendEvent(event)
    }
}

struct CommandPaletteView: View {
    @ObservedObject var session: CommandPaletteSession
    @ObservedObject var settingsStore: FeatureSettingsStore
    @ObservedObject private var systemAppearance = SystemAppearanceObserver.shared
    let choose: (CommandPaletteCommand) -> Void
    let submit: () -> Void
    let back: () -> Void
    @FocusState private var focusedField: FocusField?

    private enum FocusField {
        case search, prompt
    }

    private var preferredFocus: FocusField? {
        switch session.page {
        case .search: .search
        case .prompt: .prompt
        case .reply: nil
        }
    }

    private var visualStyle: IslandVisualStyle {
        if #available(macOS 26.0, *) {
            return settingsStore.settings.islandVisualStyle
        }
        return .frosted
    }

    var body: some View {
        GeometryReader { geometry in
            IslandSurface(expandedSize: geometry.size, visualStyle: visualStyle, layoutStyle: .pill) {
                content
            }
        }
        .environment(\.islandVisualStyle, visualStyle)
        .environment(\.islandSurfaceTone, systemAppearance.surfaceTone(for: settingsStore.settings.appearanceMode))
        .environment(\.colorScheme, .dark)
        .onAppear { focusedField = preferredFocus }
        .onChange(of: preferredFocus) { _, field in focusedField = field }
    }

    private var content: some View {
        VStack(spacing: 0) {
            switch session.page {
            case .search:
                searchPage
            case .prompt(let command):
                promptPage(command)
            case let .reply(title, text):
                header(title)
                ScrollView {
                    Text(text)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(16)
                }
                .thinScrollChrome()
            }

            if session.isRunning {
                status(AppLocalization.text("命令正在运行"), progress: true)
            } else if let error = session.error {
                status(error)
            } else if session.isLoadingShortcuts, session.page == .search {
                status(AppLocalization.text("正在读取 Apple 快捷指令"), progress: true)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var searchPage: some View {
        VStack(spacing: 0) {
            HStack(spacing: 9) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
                TextField(AppLocalization.text("搜索命令"), text: $session.query)
                    .textFieldStyle(.plain)
                    .font(.system(size: 18))
                    .focused($focusedField, equals: .search)
                Button {
                    session.query = ""
                    focusedField = .search
                } label: {
                    Label(AppLocalization.text("清除"), systemImage: "xmark.circle.fill")
                        .labelStyle(.iconOnly)
                        .foregroundStyle(.secondary)
                        .frame(width: 24, height: 24)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(AppLocalization.text("清除"))
            }
            .disabled(session.isRunning)
            .padding(16)
            Divider()

            if session.results.isEmpty {
                Text(AppLocalization.text("没有匹配的命令"))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 2) {
                            ForEach(session.results) { command in
                                commandRow(command)
                                    .id(command.id)
                            }
                        }
                        .padding(6)
                        .padding(.trailing, 4)
                        .background(
                            SidebarDocumentWidth(scrollersHidden: false) { _ in }
                                .frame(width: 0, height: 0)
                        )
                    }
                    .thinScrollChrome()
                    .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
                    .onChange(of: session.selectedID) { _, id in
                        if let id { proxy.scrollTo(id) }
                    }
                }
            }
        }
    }

    private func commandRow(_ command: CommandPaletteCommand) -> some View {
        let selected = session.selectedID == command.id
        return Button {
            choose(command)
        } label: {
            HStack(spacing: 10) {
                Image(systemName: command.symbol)
                    .frame(width: 23)
                    .foregroundStyle(selected ? Color.accentColor : Color.secondary)
                    .accessibilityHidden(true)
                Text(command.title)
                    .lineLimit(1)
                Spacer(minLength: 8)
                Text(command.detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .padding(.horizontal, 9)
            .frame(height: 31)
            .background {
                if selected {
                    SettingsSelectionGlass(
                        shape: RoundedRectangle(cornerRadius: 8, style: .continuous),
                        showsShadow: false
                    )
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(session.isRunning)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func promptPage(_ command: CommandPaletteCommand) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            header(command.title)
            TextField(AppLocalization.text("输入 AI 提示词"), text: $session.prompt, axis: .vertical)
                .textFieldStyle(.plain)
                .lineLimit(4...8)
                .focused($focusedField, equals: .prompt)
                .disabled(session.isRunning)
                .padding(12)
                .background(.primary.opacity(0.06), in: .rect(cornerRadius: 7))
                .padding(.horizontal, 16)
            HStack {
                Spacer()
                Button(AppLocalization.text("运行")) { submit() }
                    .buttonStyle(SettingsTintedButtonStyle())
                    .disabled(session.submittedPrompt == nil || session.isRunning)
            }
            .padding(.horizontal, 16)
            if session.isPromptTooLong {
                Text(AppLocalization.text("提示词最多 %ld 个字符", CommandPaletteSession.maximumPromptLength))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 16)
            }
            Spacer(minLength: 10)
        }
    }

    private func header(_ title: String) -> some View {
        HStack {
            Button(action: back) {
                Image(systemName: "chevron.backward")
                    .frame(width: 24, height: 24)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(AppLocalization.text("返回"))
            Text(title)
                .font(.headline)
                .lineLimit(1)
            Spacer()
        }
        .disabled(session.isRunning)
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
    }

    private func status(_ message: String, progress: Bool = false) -> some View {
        HStack(spacing: 7) {
            if progress { ProgressView().controlSize(.small) }
            Text(message)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(2)
            Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 7)
    }
}
