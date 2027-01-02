import SwiftUI
import ZislaCore
import ZislaKit

struct LockScreenSettingsView: View {
    @ObservedObject var settingsStore: FeatureSettingsStore
    var iconColor: (String) -> Color
    @Environment(\.locale) private var locale

    var body: some View {
        row(
            symbol: "text.quote",
            title: "锁屏文字",
            detail: "显示在系统时间上方；留空则不显示"
        ) {
            TextField(
                AppLocalization.text("输入一句话"),
                text: Binding(
                    get: { settingsStore.settings.lockScreenMessage },
                    set: { settingsStore.settings.lockScreenMessage = $0 }
                )
            )
            .textFieldStyle(SettingsGlassTextFieldStyle())
            .frame(width: 170)
        }
        rowDivider
        toggleRow(
            symbol: "calendar",
            title: "显示农历",
            detail: "显示在系统时间上方，可与锁屏文字共存",
            isOn: $settingsStore.settings.lockScreenShowsLunar
        )
        rowDivider
        toggleRow(
            symbol: "timer",
            title: "锁屏番茄钟卡片",
            detail: "仅在番茄钟进行中或暂停时显示倒计时，不显示自定义名称",
            isOn: $settingsStore.settings.lockScreenShowsPomodoro
        )
        rowDivider
        toggleRow(
            symbol: "cpu",
            title: "锁屏 AI 任务状态",
            detail: "仅显示供应商图标、状态与数量，不显示提示词或回复内容",
            isOn: $settingsStore.settings.lockScreenShowsAIStatus
        )
        rowDivider
        toggleRow(
            symbol: "airpods",
            title: "锁屏蓝牙设备电量",
            detail: "显示已连接蓝牙配件的电量徽章",
            isOn: $settingsStore.settings.lockScreenShowsBluetoothBatteries
        )
        rowDivider
    }

    private func toggleRow(
        symbol: String,
        title: String,
        detail: String,
        isOn: Binding<Bool>
    ) -> some View {
        row(symbol: symbol, title: title, detail: detail) {
            Toggle("", isOn: isOn)
                .labelsHidden()
                .toggleStyle(.switch)
        }
    }

    private func row<Trailing: View>(
        symbol: String,
        title: String,
        detail: String,
        @ViewBuilder trailing: () -> Trailing
    ) -> some View {
        HStack(spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: SettingsSection.badgeSymbolFontSize(for: symbol, base: 15, maxExtent: 24), weight: .medium))
                .foregroundStyle(.white)
                .skeuomorphicSymbolMotion(symbol)
                .frame(width: 32, height: 32)
                .background(iconColor(symbol), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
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
            trailing()
        }
        .padding(.leading, 4)
        .padding(.trailing, 4)
        .frame(maxWidth: .infinity, minHeight: 56)
        .skeuomorphicHoverGroup()
        .settingsScrollTopRecede()
        .settingsSearchAnchor(SettingsSearchAnchor.row(AppLocalization.string(title, locale: locale)))
    }

    private var rowDivider: some View {
        Divider().padding(.leading, 46)
    }
}
