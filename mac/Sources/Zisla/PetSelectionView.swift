import SwiftUI
import ZislaCore
import ZislaKit

struct PetSelectionView: View {
    let entries: [PetLibrary.Entry]
    @Binding var settings: FeatureSettings
    let currentID: String?
    let displayLabel: (PetLibrary.Entry) -> String
    let onImport: () -> Void
    let onRemove: (PetLibrary.Entry) -> Void
    @Environment(\.locale) private var locale

    var body: some View {
        let isFixed = settings.petSelectionMode == .fixed
        let availableIDs = Set(entries.map(\.id))
        let selectedIDs = settings.petRandomPool.map { $0.intersection(availableIDs) } ?? availableIDs
        let orderedEntries = entries.filter { $0.origin == .imported } + entries.filter { $0.origin == .builtin }
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                AppLocalizedText(isFixed ? "选择宠物" : "随机范围")
                    .font(.system(size: 12, weight: .medium))
                if !isFixed {
                    AppLocalizedFormatText("已选择 %ld 个项目", selectedIDs.count)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if !isFixed {
                    Button { settings.petRandomPool = nil } label: { AppLocalizedText("全选") }
                        .disabled(!settings.petEnabled || selectedIDs == availableIDs)
                }
                Button(action: onImport) {
                    Label { AppLocalizedText("导入宠物") } icon: { Image(systemName: "plus") }
                }
                .accessibilityIdentifier("pet-import")
                .help(AppLocalization.string("支持图片和视频，动画最长 30 秒，文件最大 100 MB。", locale: locale))
                .settingsSearchAnchor(SettingsSearchAnchor.row(AppLocalization.string("导入宠物", locale: locale)))
            }
            ScrollView(.vertical) {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 6), spacing: 8) {
                    ForEach(orderedEntries) { entry in
                        let selected = isFixed ? currentID == entry.id : selectedIDs.contains(entry.id)
                        Button {
                            if isFixed {
                                settings.petID = entry.id
                            } else {
                                var pool = selectedIDs
                                if selected { pool.remove(entry.id) }
                                else { pool.insert(entry.id) }
                                settings.petRandomPool = pool == availableIDs ? nil : pool
                            }
                        } label: {
                            VStack(spacing: 4) {
                                PetPreviewView(petID: entry.id, size: CGSize(width: 44, height: 44))
                                Text(displayLabel(entry))
                                    .font(.system(size: 10))
                                    .lineLimit(2)
                                    .multilineTextAlignment(.center)
                                    .frame(height: 26, alignment: .top)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(8)
                            .background(Color.accentColor.opacity(selected ? 0.12 : 0.03),
                                        in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .overlay(alignment: .topLeading) {
                                GlassChoiceMark(kind: isFixed ? .radio : .checkbox, selected: selected)
                                    .controlSize(.mini)
                                    .padding(5)
                            }
                            .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .disabled(!settings.petEnabled || (!isFixed && selectedIDs == [entry.id]))
                        .accessibilityLabel(displayLabel(entry))
                        .accessibilityAddTraits(selected ? .isSelected : [])
                        .accessibilityIdentifier("pet-select-\(entry.id)")
                        .help(displayLabel(entry))
                        .overlay(alignment: .topTrailing) {
                            if entry.origin == .imported {
                                Button(role: .destructive) { onRemove(entry) } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .symbolRenderingMode(.palette)
                                        .foregroundStyle(.secondary, .background)
                                        .font(.system(size: 14))
                                        .padding(5)
                                        .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel(AppLocalization.string("移除", locale: locale))
                                .accessibilityValue(displayLabel(entry))
                                .accessibilityIdentifier("pet-remove-\(entry.id)")
                                .help(AppLocalization.string("移除", locale: locale))
                            }
                        }
                    }
                }
                .padding(4)
            }
            .scrollIndicators(.visible)
            .thinScrollChrome(scrollerStyle: .overlay)
            .frame(height: 300)
        }
        .padding(.vertical, 10)
        .settingsSearchAnchor(SettingsSearchAnchor.row(AppLocalization.string("随机范围", locale: locale)))
    }
}
