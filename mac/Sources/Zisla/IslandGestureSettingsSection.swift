import SwiftUI
import ZislaCore
import ZislaKit

struct IslandGestureSettingsSection: View {
    @ObservedObject var settingsStore: FeatureSettingsStore
    var section: SettingsSection

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.locale) private var locale

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                AppLocalizedText("触控板手势")
                    .font(.system(size: 13, weight: .semibold))
                Spacer()
            }
            .settingsScrollTopRecede()

            VStack(spacing: 0) {
                gestureRow(
                    symbol: "arrow.up.and.down",
                    title: "展开与收起",
                    detail: "在收起态双指下滑展开，在展开态顶部双指上滑收起",
                    keyPath: \.islandGestureExpandCollapseEnabled
                )
                Divider().padding(.leading, 46)
                gestureRow(
                    symbol: "rectangle.split.2x1",
                    title: "切换功能页",
                    detail: "在展开态顶部区域双指左右滑动切换上一个或下一个功能",
                    keyPath: \.islandGestureModuleSwipeEnabled
                )
                Divider().padding(.leading, 46)
                gestureRow(
                    symbol: "music.note.list",
                    title: "控制媒体播放",
                    detail: "在收起态媒体胶囊上双指左右滑动切换上一首或下一首",
                    keyPath: \.islandGestureMediaSwipeEnabled
                )
                Divider().padding(.leading, 46)
                gestureRow(
                    symbol: "bell.slash",
                    title: "关闭临时提示",
                    detail: "在收起态临时提示上双指左右滑动立即关闭",
                    keyPath: \.islandGestureNoticeDismissEnabled
                )
            }
        }
        .padding(16)
        .background(
            Color.primary.opacity(colorScheme == .dark ? 0.045 : 0.025),
            in: RoundedRectangle(cornerRadius: 14, style: .continuous)
        )
        .settingsSearchAnchor(.group(AppLocalization.string("触控板手势", locale: locale)))
    }

    private func gestureRow(
        symbol: String,
        title: String,
        detail: String,
        keyPath: WritableKeyPath<FeatureSettings, Bool>
    ) -> some View {
        HStack(spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: SettingsSection.badgeSymbolFontSize(for: symbol, base: 15, maxExtent: 24), weight: .medium))
                .foregroundStyle(.white)
                .skeuomorphicSymbolMotion(symbol)
                .frame(width: 32, height: 32)
                .background(section.iconColor(for: symbol), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(AppLocalization.string(title, locale: locale))
                    .font(.system(size: 13, weight: .medium))
                    .fitsLines(2)
                    .truncationMode(.tail)
                AppLocalizedText(detail)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
            .layoutPriority(1)
            Spacer(minLength: 8)
            Toggle(
                AppLocalization.string(title, locale: locale),
                isOn: Binding(
                    get: { settingsStore.settings[keyPath: keyPath] },
                    set: { settingsStore.settings[keyPath: keyPath] = $0 }
                )
            )
            .labelsHidden()
            .toggleStyle(.switch)
        }
        .padding(.leading, 4)
        .padding(.trailing, 4)
        .frame(maxWidth: .infinity, minHeight: 56)
        .skeuomorphicHoverGroup()
        .settingsScrollTopRecede()
        .settingsSearchAnchor(.row(AppLocalization.string(title, locale: locale)))
    }
}
