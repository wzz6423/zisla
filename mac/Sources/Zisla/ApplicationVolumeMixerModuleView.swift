import AppKit
import SwiftUI
import ZislaCore
import ZislaKit

struct ApplicationVolumeMixerModuleView: View {
    @ObservedObject var service: ApplicationVolumeMixerService
    @State private var expandedBrowsers: Set<String> = []

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if !service.isSupported {
                EmptyState(
                    symbol: "speaker.slash",
                    title: AppLocalization.text("应用音量混音器"),
                    detail: AppLocalization.text("应用音量需要 macOS 14.4 或更高版本")
                )
            } else {
                if let errorMessage = service.errorMessage {
                    HStack(spacing: 12) {
                        Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(Color.zislaWarning)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Button { service.retry() } label: { AppLocalizedText("重试") }
                            .controlSize(.small)
                    }
                    .padding(10)
                    .islandGlassSurface(.card, cornerRadius: 10)
                }

                if service.applications.isEmpty {
                    EmptyState(
                        symbol: "speaker.wave.2",
                        title: AppLocalization.text("暂无正在播放声音的应用"),
                        detail: AppLocalization.text("播放音乐或视频后，应用会显示在这里。")
                    )
                } else {
                    ScrollView {
                        LazyVStack(spacing: 8) {
                            ForEach(service.applications) { application in
                                applicationRow(application)
                            }
                        }
                    }
                    .thinScrollChrome()
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func applicationRow(_ application: ApplicationVolumeApplication) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            applicationControls(application)
            if expandedBrowsers.contains(application.id), let status = application.browserTabStatus {
                browserTabControls(status, application: application)
            }
        }
        .padding(12)
        .islandGlassSurface(.card, cornerRadius: 12)
    }

    private func applicationControls(_ application: ApplicationVolumeApplication) -> some View {
        HStack(spacing: 12) {
            Group {
                if let data = application.iconData, let image = NSImage(data: data) {
                    Image(nsImage: image)
                        .resizable()
                        .scaledToFit()
                } else {
                    Image(systemName: "app.fill")
                        .resizable()
                        .scaledToFit()
                        .foregroundStyle(.secondary)
                        .padding(3)
                }
            }
            .frame(width: 32, height: 32)
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 3) {
                if application.browserTabStatus != nil {
                    let tabControlTitle = AppLocalization.text("%@ 的标签页音量", application.name)
                    Button {
                        if expandedBrowsers.contains(application.id) {
                            expandedBrowsers.remove(application.id)
                        } else {
                            expandedBrowsers.insert(application.id)
                        }
                    } label: {
                        HStack(spacing: 6) {
                            applicationName(application.hasApplicationControl ? application.name : tabControlTitle)
                            Image(systemName: expandedBrowsers.contains(application.id) ? "chevron.down" : "chevron.forward")
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundStyle(.secondary)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(tabControlTitle)
                } else {
                    applicationName(application.name)
                }
                if let statusKey = Self.controlStatus(for: application, errorMessage: service.errorMessage) {
                    AppLocalizedText(statusKey)
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                }
            }
            .frame(width: 220, alignment: .leading)

            if application.hasApplicationControl {
                volumeControl(Binding(
                    get: { application.volume },
                    set: { service.setVolume($0, for: application.id) }
                ), name: application.name)

                Button {
                    service.toggleMute(for: application.id)
                } label: {
                    Image(systemName: application.isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                        .font(.system(size: 13))
                        .foregroundStyle(application.isMuted ? Color.zislaWarning : .primary)
                        .frame(width: 32, height: 32)
                }
                .buttonStyle(.plain)
                .help(AppLocalization.text(application.isMuted ? "取消静音" : "静音"))
                .accessibilityLabel(AppLocalization.text(
                    application.isMuted ? "取消 %@ 的静音" : "将 %@ 静音", application.name
                ))
            } else {
                Spacer(minLength: 0)
            }
        }
    }

    private func applicationName(_ name: String) -> some View {
        Text(name)
            .font(.system(size: 12, weight: .medium))
            .lineLimit(1)
            .help(name)
    }

    @ViewBuilder
    private func browserTabControls(_ status: BrowserTabVolumeStatus, application: ApplicationVolumeApplication) -> some View {
        if case let .connected(tabs) = status {
            ForEach(tabs) { tab in
                HStack(spacing: 12) {
                    let title = tab.title.isEmpty ? AppLocalization.text("浏览器标签页") : tab.title
                    applicationName(title)
                        .padding(.leading, 12)
                        .frame(width: 220, alignment: .leading)
                    volumeControl(Binding(
                        get: { tab.volume },
                        set: { service.setTabVolume($0, for: tab.id, in: application.id) }
                    ), name: title)
                }
                .padding(.leading, 44)
                .padding(.trailing, 44)
            }
        }
        VStack(alignment: .leading, spacing: 6) {
            switch status {
            case .disabled, .javascriptUnavailable:
                AppLocalizedText("在浏览器的开发设置中打开“允许来自 Apple 事件的 JavaScript”，并授权 zisla 自动化。")
            case .automationDenied:
                AppLocalizedText("请在系统设置的“隐私与安全性 → 自动化”中允许 zisla 控制此浏览器。")
            case .unavailable:
                AppLocalizedText("无法读取浏览器标签页")
            case .connecting:
                AppLocalizedText("正在连接")
            case .connected(let tabs) where tabs.isEmpty:
                AppLocalizedText("暂无可调节音量的标签页")
            case .connected:
                EmptyView()
            }
            switch status {
            case .disabled, .javascriptUnavailable, .automationDenied, .unavailable:
                Button { service.enableBrowserTabs(for: application.id) } label: {
                    AppLocalizedText(status == .disabled ? "启用标签页音量" : "重试")
                }
                .controlSize(.small)
            case .connected:
                Button { service.disableBrowserTabs(for: application.id) } label: {
                    AppLocalizedText("停止标签页音量控制")
                }
                .controlSize(.small)
            case .connecting:
                EmptyView()
            }
        }
        .font(.system(size: 11))
        .foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.leading, 44)
    }

    private func volumeControl(_ volume: Binding<Double>, name: String) -> some View {
        HStack(spacing: 12) {
            Slider(value: volume, in: 0...1, step: 0.01)
                .accessibilityLabel(AppLocalization.text("%@ 的音量", name))
                .accessibilityValue(volume.wrappedValue.formatted(.percent.precision(.fractionLength(0))))
            Text(volume.wrappedValue, format: .percent.precision(.fractionLength(0)))
                .font(.system(size: 11, weight: .medium, design: .monospaced))
                .foregroundStyle(.secondary)
                .frame(width: 48, alignment: .trailing)
                .accessibilityHidden(true)
        }
    }

    static func controlStatus(for application: ApplicationVolumeApplication, errorMessage: String?) -> String? {
        guard application.hasApplicationControl, errorMessage != nil, !application.isControlled,
              application.isMuted || application.volume != 1 else { return nil }
        return "音量调整未生效"
    }
}
