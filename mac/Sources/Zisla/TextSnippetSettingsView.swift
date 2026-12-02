import AppKit
import SwiftUI
import UniformTypeIdentifiers
import ZislaCore
import ZislaKit

struct TextSnippetSettingsView: View {
    @Binding var settings: TextSnippetSettings
    let hasAccessibility: Bool
    let hasInputMonitoring: Bool
    let requestAccessibility: () -> Void
    let requestInputMonitoring: () -> Void

    @State private var editedSnippet: TextSnippet?
    @State private var pendingRemoval: TextSnippet?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                AppLocalizedFormatText("搜索文本片段 · %@", TextSnippetPickerController.keyboardShortcut)
                    .foregroundStyle(.secondary)
                Spacer()
                if !hasAccessibility {
                    Button(action: requestAccessibility) { AppLocalizedText("授权辅助功能") }
                }
                Button {
                    editedSnippet = TextSnippet()
                } label: {
                    Label { AppLocalizedText("添加") } icon: { Image(systemName: "plus") }
                }
            }
            ForEach(settings.snippets) { snippet in
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(snippet.name).lineLimit(1)
                        Text(";\(snippet.shortCode)")
                            .font(.system(.caption, design: .monospaced))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button { editedSnippet = snippet } label: { AppLocalizedText("编辑") }
                    Button(role: .destructive) { pendingRemoval = snippet } label: { AppLocalizedText("删除") }
                }
            }
            Divider()
            Toggle(isOn: $settings.automaticallyExpands) {
                AppLocalizedText("自动展开短码")
            }
            .toggleStyle(.switch)
            if settings.automaticallyExpands {
                HStack(alignment: .top) {
                    AppLocalizedText("输入分号和短码，再按空格。系统会保留空格。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    if !hasInputMonitoring {
                        Button(action: requestInputMonitoring) { AppLocalizedText("授权输入监控") }
                    }
                }
            }
            Divider()
            HStack {
                AppLocalizedText("排除的应用")
                Spacer()
                Button(action: excludeApplication) { AppLocalizedText("添加应用") }
            }
            ForEach(settings.excludedBundleIdentifiers.sorted(), id: \.self) { identifier in
                HStack {
                    Text(NSWorkspace.shared.urlForApplication(withBundleIdentifier: identifier)?
                        .deletingPathExtension().lastPathComponent ?? identifier)
                    Spacer()
                    Button { _ = settings.excludedBundleIdentifiers.remove(identifier) } label: { AppLocalizedText("移除") }
                }
            }
        }
        .padding(4)
        .sheet(item: $editedSnippet) { snippet in
            TextSnippetEditor(draft: snippet) { (draft: TextSnippet) throws(TextSnippetSettings.ValidationError) in
                try settings.save(draft)
                editedSnippet = nil
            }
        }
        .alert(AppLocalization.text("删除文本片段？"), isPresented: Binding(
            get: { pendingRemoval != nil }, set: { if !$0 { pendingRemoval = nil } }
        ), presenting: pendingRemoval) { snippet in
            Button(role: .cancel) {} label: { AppLocalizedText("取消") }
            Button(role: .destructive) { settings.remove(id: snippet.id) } label: { AppLocalizedText("删除") }
        } message: { snippet in
            Text(snippet.name)
        }
    }

    private func excludeApplication() {
        let picker = NSOpenPanel()
        picker.allowedContentTypes = [.application]
        picker.allowsMultipleSelection = false
        picker.directoryURL = FileManager.default.urls(for: .applicationDirectory, in: .localDomainMask).first
        guard picker.runModal() == .OK, let url = picker.url,
              let identifier = Bundle(url: url)?.bundleIdentifier?.lowercased() else { return }
        settings.excludedBundleIdentifiers.insert(identifier)
    }
}

private struct TextSnippetEditor: View {
    @State var draft: TextSnippet
    let save: (TextSnippet) throws(TextSnippetSettings.ValidationError) -> Void

    @Environment(\.locale) private var locale
    @Environment(\.dismiss) private var dismiss
    @FocusState private var nameFocused: Bool
    @State private var validationError: TextSnippetSettings.ValidationError?

    private var errorKey: String? {
        switch validationError {
        case .emptyNameOrText: "请填写名称和文本"
        case .invalidCode: "短码必须为 1 到 32 个英文字母、数字、连字符或下划线"
        case .duplicateCode: "短码已存在"
        case nil: nil
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            TextField(AppLocalization.string("名称", locale: locale), text: $draft.name)
                .focused($nameFocused)
            TextField(AppLocalization.string("短码", locale: locale), text: $draft.shortCode)
                .font(.system(.body, design: .monospaced))
            AppLocalizedText("文本")
            TextEditor(text: $draft.text)
                .frame(minHeight: 150)
                .accessibilityLabel(AppLocalization.string("文本", locale: locale))
                .border(.separator)
            if let errorKey {
                AppLocalizedText(errorKey)
                    .foregroundStyle(.red)
                    .font(.caption)
            }
            HStack {
                Spacer()
                Button { dismiss() } label: { AppLocalizedText("取消") }
                    .keyboardShortcut(.cancelAction)
                Button(action: submit) { AppLocalizedText("保存") }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(18)
        .frame(width: 430)
        .onAppear { nameFocused = true }
    }

    private func submit() {
        do {
            try save(draft)
        } catch {
            validationError = error
        }
    }
}
