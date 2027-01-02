import SwiftUI
import ZislaCore
import ZislaKit

struct MarkdownVaultSettingsView: View {
    @ObservedObject var plugin: MarkdownVaultPlugin
    @ObservedObject private var store: MarkdownVaultStore
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.locale) private var locale

    init(plugin: MarkdownVaultPlugin) {
        self.plugin = plugin
        _store = ObservedObject(wrappedValue: plugin.store)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            vaultsCard
            newNoteDefaultsCard
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .settingsSearchAnchor(.row(AppLocalization.string(MarkdownVaultPlugin.titleKey, locale: locale)))
    }

    private var vaultsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                AppLocalizedText("笔记库文件夹")
                    .font(.system(size: 13, weight: .medium))
                Spacer()
                Button {
                    plugin.chooseVaultFolder()
                } label: {
                    Label(AppLocalization.string("添加笔记库", locale: locale), systemImage: "plus")
                }
                .buttonStyle(SettingsTintedButtonStyle())
                .controlSize(.small)
            }
            VStack(spacing: 0) {
                if store.vaults.isEmpty {
                    AppLocalizedText("尚未添加笔记库")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, minHeight: 52)
                } else {
                    ForEach(Array(store.vaults.enumerated()), id: \.element.id) { index, vault in
                        if index > 0 { Divider() }
                        HStack(spacing: 12) {
                            Image(systemName: vault.isObsidianVault ? "diamond.fill" : "folder.fill")
                                .font(.system(size: 15, weight: .medium))
                                .foregroundStyle(vault.isObsidianVault ? Color.purple : Color(nsColor: .systemBlue))
                                .frame(width: 22)
                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 6) {
                                    Text(verbatim: vault.displayName)
                                        .font(.system(size: 13, weight: .medium))
                                    if vault.isObsidianVault {
                                        Text(verbatim: "Obsidian")
                                            .font(.system(size: 10, weight: .semibold))
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 2)
                                            .foregroundStyle(Color.purple)
                                            .background(Color.purple.opacity(0.14), in: Capsule())
                                    }
                                }
                                Text(verbatim: vault.path)
                                    .font(.system(size: 11))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                            }
                            Spacer(minLength: 8)
                            Button(AppLocalization.string("移除", locale: locale), role: .destructive) {
                                store.removeVault(id: vault.id)
                            }
                            .buttonStyle(SettingsTintedButtonStyle())
                            .controlSize(.small)
                        }
                        .padding(.vertical, 10)
                        .frame(minHeight: 52)
                    }
                }
            }
            .padding(.horizontal, 16)
            .background(
                Color.primary.opacity(colorScheme == .dark ? 0.045 : 0.025),
                in: RoundedRectangle(cornerRadius: 14)
            )
            if let error = store.errorMessage {
                Text(AppLocalization.string(error, locale: locale))
                    .font(.system(size: 11))
                    .foregroundStyle(Color.zislaWarning)
            }
        }
        .settingsSearchAnchor(.group(AppLocalization.string("笔记库文件夹", locale: locale)))
    }

    private var newNoteDefaultsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            AppLocalizedText("新建笔记默认值")
                .font(.system(size: 13, weight: .medium))
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    AppLocalizedText("默认子文件夹")
                        .font(.system(size: 13))
                    TextField(
                        AppLocalization.string("留空则保存在根目录", locale: locale),
                        text: Binding(
                            get: { store.defaultSubfolder },
                            set: { store.defaultSubfolder = $0 }
                        )
                    )
                    .textFieldStyle(SettingsGlassTextFieldStyle())
                    if let error = store.subfolderValidationError {
                        Text(AppLocalization.string(error, locale: locale))
                            .font(.system(size: 11))
                            .foregroundStyle(Color.zislaWarning)
                    }
                }
                .settingsSearchAnchor(.row(AppLocalization.string("默认子文件夹", locale: locale)))
                Divider()
                VStack(alignment: .leading, spacing: 6) {
                    AppLocalizedText("Frontmatter 模板")
                        .font(.system(size: 13))
                    AppLocalizedText("支持 {{title}} 和 {{date}} 占位符。")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                    TextEditor(
                        text: Binding(
                            get: { store.frontmatterTemplate },
                            set: { store.frontmatterTemplate = $0 }
                        )
                    )
                    .font(.system(size: 12, design: .monospaced))
                    .scrollContentBackground(.hidden)
                    .frame(minHeight: 96)
                    .padding(6)
                    .background(
                        Color.primary.opacity(colorScheme == .dark ? 0.06 : 0.04),
                        in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(
                                Color.primary.opacity(colorScheme == .dark ? 0.14 : 0.10),
                                lineWidth: 0.5
                            )
                    )
                }
                .settingsSearchAnchor(.row(AppLocalization.string("Frontmatter 模板", locale: locale)))
            }
            .padding(16)
            .background(
                Color.primary.opacity(colorScheme == .dark ? 0.045 : 0.025),
                in: RoundedRectangle(cornerRadius: 14)
            )
        }
        .settingsSearchAnchor(.group(AppLocalization.string("新建笔记默认值", locale: locale)))
    }
}
