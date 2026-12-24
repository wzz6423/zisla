import AVFoundation
import SwiftUI
import ZislaCore
import ZislaKit

struct LipReadingSettingsView: View {
    @ObservedObject var plugin: LipReadingPlugin
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.locale) private var locale

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            card {
                HStack(spacing: 12) {
                    Image(systemName: LipReadingPlugin.symbol)
                        .font(.title2)
                        .foregroundStyle(Color(nsColor: .systemBlue))
                    AppLocalizedText(LipReadingPlugin.subtitleKey)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 12)
                    Toggle(
                        AppLocalization.text("启用"),
                        isOn: Binding(
                            get: { plugin.isEnabled },
                            set: { plugin.isEnabled = $0 }
                        )
                    )
                    .toggleStyle(.switch)
                    .labelsHidden()
                    .accessibilityLabel(AppLocalization.string(LipReadingPlugin.titleKey, locale: locale))
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 14)
            }

            card {
                VStack(alignment: .leading, spacing: 0) {
                    modelRow
                    Divider()
                    cameraRow
                    Divider()
                    memoryRow
                    Divider()
                    scopeRow
                }
            }
        }
        .onAppear {
            plugin.refreshState()
        }
    }

    private var modelRow: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                AppLocalizedText("本地唇读模型")
                    .font(.system(size: 13, weight: .medium))
                AppLocalizedText("用于英文唇语识别的 INT8 ONNX 模型与本地运行时，仅在本机运行。")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                if case let .failed(message) = plugin.downloadState {
                    Text(AppLocalization.format("下载失败：%@", locale: locale, [message]))
                        .font(.system(size: 11))
                        .foregroundStyle(.red)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 12)
            switch plugin.downloadState {
            case .notInstalled, .failed:
                Button(AppLocalization.string("下载", locale: locale)) {
                    plugin.startDownload()
                }
            case let .downloading(progress):
                HStack(spacing: 8) {
                    ProgressView(value: progress)
                        .frame(width: 90)
                    Text(AppLocalization.format("下载中 %d%%", locale: locale, [Int((progress * 100).rounded())]))
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                    Button(AppLocalization.string("取消", locale: locale)) {
                        plugin.cancelDownload()
                    }
                }
            case .installed:
                HStack(spacing: 8) {
                    AppLocalizedText("已安装")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                    Button(AppLocalization.string("删除", locale: locale), role: .destructive) {
                        plugin.deleteModel()
                    }
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .settingsSearchAnchor(.row(AppLocalization.string("本地唇读模型", locale: locale)))
    }

    private var cameraRow: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                AppLocalizedText("摄像头权限")
                    .font(.system(size: 13, weight: .medium))
                AppLocalizedText("仅在英文语音输入且本插件开启时采集画面，不保存或上传视频。")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 12)
            switch plugin.cameraAuthorizationStatus {
            case .authorized:
                AppLocalizedText("已授权")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            case .notDetermined:
                Button(AppLocalization.string("允许访问", locale: locale)) {
                    plugin.requestCameraAccess()
                }
            case .denied, .restricted:
                Button(AppLocalization.string("打开系统设置", locale: locale)) {
                    plugin.openCameraPrivacySettings()
                }
            @unknown default:
                Button(AppLocalization.string("打开系统设置", locale: locale)) {
                    plugin.openCameraPrivacySettings()
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .settingsSearchAnchor(.row(AppLocalization.string("摄像头权限", locale: locale)))
    }

    private var memoryRow: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                AppLocalizedText("模型内存管理")
                    .font(.system(size: 13, weight: .medium))
                if plugin.isModelLoaded {
                    Text(AppLocalization.format(
                        "已加载 · 空闲 %d 秒后卸载",
                        locale: locale,
                        [Int(plugin.idleUnloadDelay.rounded())]
                    ))
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                } else {
                    AppLocalizedText("未加载 · 录音时自动加载")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 12)
            if plugin.isModelLoaded {
                Button(AppLocalization.string("立即卸载", locale: locale)) {
                    plugin.unloadModelImmediately()
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .settingsSearchAnchor(.row(AppLocalization.string("模型内存管理", locale: locale)))
    }

    private var scopeRow: some View {
        VStack(alignment: .leading, spacing: 3) {
            AppLocalizedText("支持范围")
                .font(.system(size: 13, weight: .medium))
            AppLocalizedText("仅支持英文语音输入；仅当唇语与另一条音频候选更一致时才修正结果。")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .settingsSearchAnchor(.row(AppLocalization.string("支持范围", locale: locale)))
    }

    private func card<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        content()
            .background(
                Color.primary.opacity(colorScheme == .dark ? 0.045 : 0.025),
                in: RoundedRectangle(cornerRadius: 14)
            )
    }
}
