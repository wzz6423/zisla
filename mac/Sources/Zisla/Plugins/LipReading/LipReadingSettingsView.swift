import SwiftUI
import ZislaCore
import ZislaKit
import ZislaLipReading

struct LipReadingSettingsView: View {
    @ObservedObject var plugin: LipReadingPlugin
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.locale) private var locale

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(LipReadingLanguage.allCases, id: \.self) { language in modelRow(language) }
        }
        .onAppear { plugin.refreshState() }
    }

    private func modelRow(_ language: LipReadingLanguage) -> some View {
        let state = plugin.downloadStates[language] ?? .notInstalled
        let installed = state == .installed
        let failed: Bool = if case .failed = state {
            true
        } else {
            installed && plugin.updateErrors[language] != nil
        }
        let title = language == .mandarin ? "LipSense（中文）" : "LipSense（英文）"
        let detail = language == .mandarin
            ? "用于中文唇语识别的本地模型和运行时。模型约 1.1 GB，仅限非商业研究使用。"
            : "用于英文唇语识别的 INT8 ONNX 模型与本地运行时，仅在本机运行。"
        return HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                AppLocalizedText(title).font(.system(size: 13, weight: .medium))
                AppLocalizedText(detail)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                if case let .failed(message) = state {
                    Text(AppLocalization.format("下载失败：%@", locale: locale, [message]))
                        .font(.system(size: 11)).foregroundStyle(.red)
                        .fixedSize(horizontal: false, vertical: true)
                } else if let message = plugin.updateErrors[language] {
                    Text(AppLocalization.format("更新失败：%@", locale: locale, [message]))
                        .font(.system(size: 11)).foregroundStyle(.red)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 12)
            UpdateProgressCapsule.modelDownload(
                progress: state.progress,
                installed: installed,
                failed: failed,
                start: { plugin.startDownload(language) },
                update: { plugin.startUpdate(language) },
                cancel: { plugin.cancelDownload(language) }
            )
            .fixedSize()
            if installed {
                Button(AppLocalization.string("删除", locale: locale), role: .destructive) {
                    plugin.deleteModel(language)
                }
                .fixedSize()
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .settingsSearchAnchor(.row(AppLocalization.string(title, locale: locale)))
        .background(
            Color.primary.opacity(colorScheme == .dark ? 0.045 : 0.025),
            in: RoundedRectangle(cornerRadius: 14)
        )
    }
}
