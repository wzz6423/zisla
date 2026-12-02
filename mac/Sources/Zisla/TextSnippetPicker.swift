import AppKit
import Carbon.HIToolbox
import SwiftUI
import ZislaCore
import ZislaKit

@MainActor
final class TextSnippetPickerController: NSObject, NSWindowDelegate {
    static let keyboardShortcut = "⌃⇧⌘V"

    private let hotkey = GlobalHotkeyManager()
    private let expansion = TextSnippetExpansionMonitor()
    private var settings = TextSnippetSettings()
    private var panel: NSPanel?
    private var target: TextSnippetInputTarget?
    private var insertion: Task<Void, Never>?

    func apply(_ settings: TextSnippetSettings, model: AppModel) {
        guard self.settings != settings else { return }
        close()
        let wasEnabled = self.settings.isEnabled
        self.settings = settings
        expansion.update(settings: settings)
        guard wasEnabled != settings.isEnabled else { return }
        if settings.isEnabled {
            let registration = hotkey.register(
                keyCode: UInt32(kVK_ANSI_V), modifiers: UInt32(controlKey | shiftKey | cmdKey)
            ) { [weak self, weak model] in
                guard let model else { return }
                self?.show(model: model)
            }
            if registration != .registered {
                model.transientMessage = AppLocalization.text("搜索文本片段的快捷键不可用")
            }
        } else {
            hotkey.unregister()
        }
    }

    func show(model: AppModel) {
        guard settings.isEnabled else { return }
        if panel != nil {
            close()
            return
        }
        close()
        expansion.setPaused(true)
        target = TextSnippetInputTarget.capture(settings: settings)
        let panel = TextSnippetPickerPanel(
            contentRect: NSRect(x: 0, y: 0, width: 460, height: 340),
            styleMask: [.titled, .closable, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.title = AppLocalization.text("文本片段")
        panel.level = .floating
        panel.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary, .ignoresCycle]
        panel.isReleasedWhenClosed = false
        panel.delegate = self
        panel.contentView = NSHostingView(rootView: AppLanguageEnvironment(
            languageStore: model.languageStore,
            content: TextSnippetPickerView(settings: settings, canInsert: target != nil) { [weak self, weak model] snippet in
                guard let model else { return }
                self?.insert(snippet, model: model)
            }
        ))
        self.panel = panel
        WindowPlacement.center(panel, on: WindowPlacement.screenUnderMouse())
        panel.makeKeyAndOrderFront(nil)
    }

    func close() {
        insertion?.cancel()
        insertion = nil
        target = nil
        panel?.delegate = nil
        panel?.close()
        panel = nil
        expansion.setPaused(false)
    }

    func windowWillClose(_ notification: Notification) {
        panel = nil
        close()
    }

    func windowDidResignKey(_ notification: Notification) {
        close()
    }

    private func insert(_ snippet: TextSnippet, model: AppModel) {
        guard let target, settings.isEnabled else { return }
        close()
        insertion = Task { [weak self, weak model] in
            try? await Task.sleep(for: .milliseconds(35))
            guard let self, !Task.isCancelled else { return }
            insertion = nil
            if !target.insert(snippet.text) {
                model?.transientMessage = AppLocalization.text("无法插入文本片段，请在支持的输入框中放置光标")
            }
        }
    }
}

private final class TextSnippetPickerPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func cancelOperation(_ sender: Any?) {
        close()
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        TextEditingCommands.performKeyEquivalent(with: event, in: self) || super.performKeyEquivalent(with: event)
    }
}

private struct TextSnippetPickerView: View {
    let settings: TextSnippetSettings
    let canInsert: Bool
    let choose: (TextSnippet) -> Void

    @Environment(\.locale) private var locale
    @FocusState private var searchFocused: Bool
    @State private var query = ""
    @State private var selection: UUID?

    private var results: [TextSnippet] { settings.matching(query) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            TextField(AppLocalization.string("搜索文本片段", locale: locale), text: $query)
                .focused($searchFocused)
                .onSubmit(insertSelection)
                .onKeyPress(.upArrow) { moveSelection(by: -1); return .handled }
                .onKeyPress(.downArrow) { moveSelection(by: 1); return .handled }

            if results.isEmpty {
                Spacer()
                AppLocalizedText("没有匹配的文本片段")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
                Spacer()
            } else {
                ScrollViewReader { scroll in
                    List(results, selection: $selection) { snippet in
                        VStack(alignment: .leading, spacing: 3) {
                            HStack {
                                Text(snippet.name)
                                    .fontWeight(.medium)
                                    .lineLimit(1)
                                Spacer()
                                Text(";\(snippet.shortCode)")
                                    .font(.system(.caption, design: .monospaced))
                            }
                            Text(snippet.text)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                        .padding(.vertical, 3)
                        .tag(snippet.id)
                        .id(snippet.id)
                    }
                    .listStyle(.plain)
                    .onChange(of: selection) { _, id in
                        if let id { scroll.scrollTo(id) }
                    }
                }
            }
            HStack {
                if !canInsert {
                    AppLocalizedText("无法插入文本片段，请在支持的输入框中放置光标")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button(action: insertSelection) {
                    AppLocalizedText("插入")
                }
                .keyboardShortcut(.defaultAction)
                .disabled(!canInsert || results.isEmpty)
            }
        }
        .padding(14)
        .onAppear {
            selection = results.first?.id
            searchFocused = true
        }
        .onChange(of: query) { _, _ in selection = results.first?.id }
        .onExitCommand { NSApp.keyWindow?.cancelOperation(nil) }
    }

    private func moveSelection(by offset: Int) {
        let results = results
        guard !results.isEmpty else { return }
        let index = selection.flatMap { id in results.firstIndex { $0.id == id } } ?? 0
        selection = results[min(max(index + offset, 0), results.count - 1)].id
    }

    private func insertSelection() {
        guard canInsert, let snippet = results.first(where: { $0.id == selection }) ?? results.first else { return }
        choose(snippet)
    }
}
