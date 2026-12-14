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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var selectionNamespace

    var body: some View {
        let isFixed = settings.petSelectionMode == .fixed
        let availableIDs = Set(entries.map(\.id))
        let selectedIDs = settings.petRandomPool.map { $0.intersection(availableIDs) } ?? availableIDs
        let allSelected = selectedIDs == availableIDs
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
                    Button {
                        withAnimation(reduceMotion ? nil : ZislaMotion.selection) {
                            settings.petRandomPool = allSelected ? [] : nil
                        }
                    } label: {
                        AppLocalizedText(allSelected ? "全不选" : "全选")
                    }
                    .disabled(!settings.petEnabled || availableIDs.isEmpty)
                    .accessibilityIdentifier("pet-toggle-all")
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
                            withAnimation(reduceMotion ? nil : ZislaMotion.selection) {
                                if isFixed {
                                    settings.petID = entry.id
                                } else {
                                    var pool = selectedIDs
                                    if selected { pool.remove(entry.id) }
                                    else { pool.insert(entry.id) }
                                    settings.petRandomPool = pool == availableIDs ? nil : pool
                                }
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
                            .background {
                                if selected {
                                    SettingsSelectionGlass(shape: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                        .matchedGeometryEffect(id: isFixed ? "pet-selection" : entry.id, in: selectionNamespace)
                                }
                            }
                            .overlay(alignment: .topLeading) {
                                GlassChoiceMark(kind: isFixed ? .radio : .checkbox, selected: selected)
                                    .controlSize(.mini)
                                    .padding(5)
                            }
                            .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }
                        .buttonStyle(PressableStyle(hoverScale: 1.015, pressedScale: 0.97))
                        .foregroundStyle(Color.primary)
                        .disabled(!settings.petEnabled)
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
                        .settingsScrollTopRecede()
                    }
                }
                .padding(4)
            }
            .scrollIndicators(.visible)
            .thinScrollChrome(scrollerStyle: .legacy, autohidesScrollers: false, softensEdges: true)
            .environment(\.settingsScrollTopRecedeEnabled, true)
            .frame(height: 300)
        }
        .padding(.vertical, 10)
        .settingsSearchAnchor(SettingsSearchAnchor.row(AppLocalization.string("随机范围", locale: locale)))
    }
}
