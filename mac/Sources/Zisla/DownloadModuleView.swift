import AppKit
import ZislaCore
import ZislaKit
import SwiftUI

extension DownloadUIState {
    enum Phase { case idle, preparing, downloading, completed, failed }

    var phase: Phase {
        switch self {
        case .idle: .idle
        case .preparing: .preparing
        case .downloading: .downloading
        case .completed: .completed
        case .failed: .failed
        }
    }
}

struct DownloadModuleView: View {
    @ObservedObject var model: AppModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var completionEffectID = UUID()

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "link")
                    .foregroundStyle(.secondary)
                TextField(AppLocalization.text("视频或音频链接"), text: $model.downloadURL)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12))
                    .onSubmit { model.startDownload() }
                    .onChange(of: model.downloadURL) { _, _ in
                        model.downloadURLChangedByUser()
                    }

                IconButton(symbol: "doc.on.clipboard", help: AppLocalization.text("粘贴")) {
                    if let value = NSPasteboard.general.string(forType: .string) {
                        model.setDownloadURL(value)
                    }
                }
                if !model.downloadURL.isEmpty {
                    IconButton(symbol: "xmark", help: AppLocalization.text("清空")) {
                        model.clearDownloadURL()
                    }
                }
            }
            .padding(.horizontal, 10)
            .frame(height: 38)
            .background(Color.fillCard)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(Color.strokeCard, lineWidth: 1)
            }

            HStack(spacing: 10) {
                HStack(spacing: 10) {
                    IslandOutlinedPicker(
                        selection: $model.downloadMode,
                        options: [.video, .audio],
                        title: { $0 == .video ? "视频" : AppLocalization.text("音频") },
                        selectionID: "download-mode-selection",
                        symbol: { $0 == .video ? "film.fill" : "waveform" },
                        fontSize: 11,
                        width: 140,
                        height: 28,
                        usesGlassSelection: false
                    )

                    formatPicker
                }

                Spacer(minLength: 0)

                HStack(spacing: 10) {
                    browserCookiePicker

                    IconButton(
                        symbol: "arrow.clockwise",
                        help: AppLocalization.text("刷新格式"),
                        size: .compact
                    ) {
                        model.refreshDownloadFormats()
                    }
                    .disabled(model.isLoadingDownloadFormats)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            HStack(spacing: 10) {

                Button {
                    chooseDirectory()
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "folder.fill")
                            .foregroundStyle(Color.cyan)
                            .skeuomorphicSymbolMotion("folder.fill")
                        Text(model.downloadDirectory.lastPathComponent)
                            .fitsSingleLine()
                        Image(systemName: "chevron.down")
                            .font(.system(size: 8, weight: .bold))
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .skeuomorphicHoverGroup()
                }
                .buttonStyle(.plain)

                Button {
                    model.startDownload()
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "arrow.down")
                            .skeuomorphicSymbolMotion("arrow.down")
                        Text(AppLocalization.text("下载"))
                            .fitsSingleLine()
                    }
                    .frame(minWidth: 76)
                    .skeuomorphicHoverGroup()
                }
                .buttonStyle(IslandBorderedButtonStyle())
                .controlSize(.small)
                .frame(height: 28)
                .disabled(model.downloadURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                if model.hasActiveDownloads {
                    IconButton(symbol: "stop.fill", help: AppLocalization.text("取消全部下载"), size: .compact) {
                        model.cancelAllDownloads()
                    }
                    .foregroundStyle(Color.zislaError)
                }
            }

            let phase = model.activeDownloads.isEmpty ? model.downloadState.phase : nil
            downloadStatus
                .id(phase)
                .transition(statusTransition)
                .frame(maxWidth: .infinity, minHeight: 52, maxHeight: 52)
                .animation(reduceMotion ? nil : ZislaMotion.moduleSwitch, value: phase)
        }
        .frame(height: 170)
        .onAppear { model.refreshDownloadBrowserCookieSources() }
        .onChange(of: model.downloadState) { _, state in
            if case .completed = state { completionEffectID = UUID() }
        }
    }

    private var formatPicker: some View {
        Menu {
            Button(AppLocalization.text("自动选择")) {
                model.selectDownloadFormat(nil)
            }
            Divider()
            ForEach(model.downloadFormatOptions) { option in
                Button {
                    model.selectDownloadFormat(option)
                } label: {
                    HStack(spacing: 6) {
                        if model.selectedDownloadFormat == option.selection {
                            Image(systemName: "checkmark")
                        }
                        Text(downloadFormatText(option))
                    }
                }
            }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "slider.horizontal.3")
                    .skeuomorphicSymbolMotion("slider.horizontal.3")
                Text(downloadFormatPickerTitle)
                    .fitsSingleLine()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .skeuomorphicHoverGroup()
        }
        .buttonStyle(IslandBorderedButtonStyle())
        .frame(width: 292, height: 28, alignment: .leading)
        .disabled(!model.canSelectDownloadFormats)
        .help(
            model.downloadFormatSelectionNeedsFFmpeg
                ? AppLocalization.text("需要 FFmpeg 才能选择格式")
                : AppLocalization.text("选择格式")
        )
    }

    private var browserCookiePicker: some View {
        Menu {
            Button(AppLocalization.text("不使用浏览器 Cookies")) {
                model.downloadBrowserCookieSource = nil
            }
            Divider()
            if model.downloadBrowserCookieSources.isEmpty {
                Text(AppLocalization.text("未检测到可用浏览器 Cookies"))
            } else {
                ForEach(model.downloadBrowserCookieSources) { source in
                    Button(source.menuTitle) {
                        model.downloadBrowserCookieSource = source
                    }
                }
            }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "lock.shield")
                    .skeuomorphicSymbolMotion("lock.shield")
                Text(browserCookiePickerTitle)
                    .fitsSingleLine()
            }
            .skeuomorphicHoverGroup()
        }
        .buttonStyle(IslandBorderedButtonStyle())
        .fixedSize(horizontal: true, vertical: false)
        .frame(height: 28)
    }

    private var downloadFormatPickerTitle: String {
        if model.isLoadingDownloadFormats {
            return AppLocalization.text("正在读取格式")
        }
        if let option = model.selectedDownloadFormatOption {
            return downloadFormatText(option)
        }
        if model.downloadFormatError != nil, model.downloadFormats.isEmpty {
            return AppLocalization.text("未找到可用格式")
        }
        return AppLocalization.text("自动选择")
    }

    private var browserCookiePickerTitle: String {
        guard let source = model.downloadBrowserCookieSource else {
            return AppLocalization.text("浏览器 Cookies")
        }
        return AppLocalization.text("使用 %@ Cookies", source.menuTitle)
    }

    private func downloadFormatText(_ option: DownloadFormatOption) -> String {
        let format = option.format
        var parts = [format.formatID]
        if let resolution = format.resolution { parts.append(resolution) }
        if let fps = format.fps, fps > 0 {
            parts.append(AppLocalization.text("%.0f FPS", fps))
        }
        if let videoCodec = format.videoCodec, format.hasVideo { parts.append(videoCodec) }
        if let audioCodec = format.audioCodec, format.hasAudio { parts.append(audioCodec) }
        if let audioCompanion = option.audioCompanion {
            parts.append("+ \(audioCompanion.formatID)")
            if let audioCodec = audioCompanion.audioCodec, audioCompanion.hasAudio {
                parts.append(audioCodec)
            }
        }
        if let fileExtension = format.fileExtension { parts.append(fileExtension.uppercased()) }
        if let dynamicRange = format.dynamicRange,
           dynamicRange.caseInsensitiveCompare("SDR") != .orderedSame {
            parts.append(dynamicRange)
        }
        if let fileSize = format.estimatedFileSize, fileSize > 0 {
            parts.append(ByteCountFormatter.string(fromByteCount: Int64(fileSize), countStyle: .file))
        }
        return parts.joined(separator: " · ")
    }

    private var statusTransition: AnyTransition {
        reduceMotion ? .identity : .scale(scale: 0.98).combined(with: .opacity)
    }

    @ViewBuilder
    private var downloadStatus: some View {
        if !model.activeDownloads.isEmpty {
            ScrollView(.vertical) {
                LazyVStack(alignment: .leading, spacing: 5) {
                    ForEach(model.activeDownloads) { task in
                        downloadTaskRow(task)
                            .transition(reduceMotion ? .identity : .opacity.combined(with: .offset(y: -3)))
                    }
                }
                .padding(.vertical, 1)
                .animation(reduceMotion ? nil : ZislaMotion.selection, value: model.activeDownloads.map(\.id))
            }
            .thinScrollChrome(softensEdges: true)
        } else if model.isLoadingDownloadFormats {
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text(AppLocalization.text("正在读取格式"))
                    .font(.system(size: 10, weight: .medium))
                Spacer()
            }
        } else {
            switch model.downloadState {
            case .idle:
                HStack(spacing: 8) {
                    Label(AppLocalization.text("准备就绪"), systemImage: "arrow.down.circle.fill")
                    Spacer()
                    if model.settingsStore.settings.clipboardAssistantEnabled {
                        Label(AppLocalization.text("剪贴板检测已开启"), systemImage: "clipboard.fill")
                            .foregroundStyle(Color.zislaSuccess)
                    }
                }
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(.secondary)
            case .preparing:
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text(AppLocalization.text("正在准备下载"))
                        .font(.system(size: 10, weight: .medium))
                }
            case let .downloading(fraction, speed, eta):
                VStack(spacing: 5) {
                    HStack {
                        Text("\(fraction * 100, specifier: "%.1f")%")
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .modifier(IslandReadingMotion(value: fraction))
                        Spacer()
                        Text([speed, eta.isEmpty ? "" : "ETA \(eta)"].filter { !$0.isEmpty }.joined(separator: "  "))
                            .font(.system(size: 9, design: .monospaced))
                            .foregroundStyle(.secondary)
                    }
                    ProgressView(value: fraction)
                        .tint(Color(red: 0.36, green: 0.82, blue: 0.98))
                        .animation(reduceMotion ? nil : ZislaMotion.selection, value: fraction)
                }
            case let .completed(url):
                HStack {
                    WaterRippleCompletion(size: 20)
                        .id(completionEffectID)
                    Text(url.lastPathComponent)
                        .foregroundStyle(Color.zislaSuccess)
                        .fitsSingleLine()
                    Spacer()
                    Button(AppLocalization.text("在 Finder 中显示")) {
                        NSWorkspace.shared.activateFileViewerSelecting([url])
                    }
                    .buttonStyle(IslandBorderedButtonStyle())
                    .controlSize(.small)
                }
                .font(.system(size: 10, weight: .medium))
            case let .failed(message):
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(Color.zislaError)
                        Text(message)
                            .font(.system(size: 10))
                            .lineLimit(2)
                        Spacer()
                    }
                    if DownloadFailureDiagnostics.requiresBrowserCookieAccess(message) {
                        AppLocalizedText("请在设置的“权限”页面管理授权。")
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                    } else if model.downloadNeedsBrowserCookies {
                        Button {
                            model.retryDownloadWithBrowserCookies()
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "arrow.clockwise")
                                    .skeuomorphicSymbolMotion("arrow.clockwise")
                                Text(AppLocalization.text("选择浏览器 Cookies 后重试"))
                            }
                            .skeuomorphicHoverGroup()
                        }
                        .buttonStyle(IslandBorderedButtonStyle())
                        .controlSize(.mini)
                        .disabled(model.downloadBrowserCookieSource == nil)
                    }
                }
            }
        }
    }

    private func downloadTaskRow(_ task: DownloadTaskSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                Image(systemName: "arrow.down.circle.fill")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(Color.zislaInfo)
                Text(downloadSourceLabel(task.urlString))
                    .font(.system(size: 9, weight: .medium))
                    .fitsSingleLine()
                    .truncationMode(.middle)
                Spacer(minLength: 4)
                downloadTaskSummary(task.state)
                    .id(task.state.phase)
                    .transition(statusTransition)
                    .animation(reduceMotion ? nil : ZislaMotion.moduleSwitch, value: task.state.phase)
                IconButton(symbol: "xmark", help: AppLocalization.text("取消此下载"), size: .compact) {
                    model.cancelDownload(taskID: task.id)
                }
                .foregroundStyle(Color.zislaError)
            }

            if case let .downloading(fraction, _, _) = task.state {
                ProgressView(value: fraction)
                    .tint(Color(red: 0.36, green: 0.82, blue: 0.98))
                    .animation(reduceMotion ? nil : ZislaMotion.selection, value: fraction)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func downloadTaskSummary(_ state: DownloadUIState) -> some View {
        Group {
            switch state {
            case .preparing:
                HStack(spacing: 4) {
                    ProgressView().controlSize(.mini)
                    Text(AppLocalization.text("准备中"))
                }
                .foregroundStyle(.secondary)
            case let .downloading(fraction, speed, eta):
                HStack(spacing: 5) {
                    Text("\(fraction * 100, specifier: "%.1f")%")
                        .modifier(IslandReadingMotion(value: fraction))
                    if !speed.isEmpty { Text(speed) }
                    if !eta.isEmpty { Text("ETA \(eta)") }
                }
                .foregroundStyle(.secondary)
            case .idle:
                Text(AppLocalization.text("已停止"))
            case .completed:
                Text(AppLocalization.text("已完成"))
            case .failed:
                Text(AppLocalization.text("失败"))
            }
        }
        .font(.system(size: 9, design: .monospaced))
        .lineLimit(1)
        .fixedSize(horizontal: true, vertical: false)
    }

    private func downloadSourceLabel(_ urlString: String) -> String {
        guard let url = URL(string: urlString), let host = url.host else { return urlString }
        let path = url.path == "/" ? "" : url.path
        return host + path
    }

    private func chooseDirectory() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.directoryURL = model.downloadDirectory
        WindowPlacement.prepareModal(panel, on: WindowPlacement.screenUnderMouse())
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do { try model.setDownloadDirectory(url) }
        catch { model.transientMessage = error.localizedDescription }
    }
}
