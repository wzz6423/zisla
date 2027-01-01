import AppKit
import Darwin
import SwiftUI
import UniformTypeIdentifiers
import ZislaCore
import ZislaKit

struct TeleprompterView: View {
    let recordingHeader: ScreenRecordingTeleprompterHeader?
    var onClose: () -> Void
    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    @AppStorage private var script: String
    @AppStorage private var scrollSpeed: Double
    @AppStorage("screenRecording.teleprompterFontSize") private var fontSize = 18.0
    @AppStorage("screenRecording.teleprompterLineSpacing") private var lineSpacing = 3.0
    @AppStorage("screenRecording.teleprompterOpacity") private var opacity = 1.0
    @AppStorage("screenRecording.teleprompterBackgroundOpacity") private var backgroundOpacity = 0.5
    @AppStorage("screenRecording.teleprompterCentered") private var centered = false
    @AppStorage("screenRecording.teleprompterMirrored") private var mirrored = false
    @StateObject private var voiceFollower: TeleprompterVoiceFollower
    @State private var showsSettings = false
    @State private var isAutoScrolling = false
    @State private var isHovering = false
    @State private var isDropTargeted = false
    @State private var scrollResetID = UUID()

    private let pasteboard: NSPasteboard

    init(
        recordingHeader: ScreenRecordingTeleprompterHeader? = nil,
        pasteboard: NSPasteboard = .general,
        lipReading: LipReadingPlugin? = nil,
        settingsStore: FeatureSettingsStore? = nil,
        voiceFollower: @autoclosure @escaping () -> TeleprompterVoiceFollower? = nil,
        onClose: @escaping () -> Void
    ) {
        self.recordingHeader = recordingHeader
        self.pasteboard = pasteboard
        let resolvedFollower = voiceFollower() ?? TeleprompterVoiceFollower(
            lipReading: lipReading,
            settingsStore: settingsStore
        )
        _voiceFollower = StateObject(wrappedValue: resolvedFollower)
        self.onClose = onClose
        let scope = recordingHeader == nil ? "toolbox" : "screenRecording"
        _script = AppStorage(wrappedValue: "", "\(scope).teleprompterScript")
        _scrollSpeed = AppStorage(wrappedValue: 45, "\(scope).teleprompterScrollSpeed")
    }

    var body: some View {
        let recording = recordingHeader != nil
        let showsControls = isHovering || script.isEmpty || showsSettings
        ZStack {
            Color.black
                .opacity(recording ? max(1.0 / 255, backgroundOpacity) : 1)

            TeleprompterScrollView(
                script: $script,
                isAutoScrolling: $isAutoScrolling,
                speed: scrollSpeed,
                style: recording ? .init(fontSize: fontSize, lineSpacing: lineSpacing, centered: centered) : .init(),
                resetID: scrollResetID,
                voiceScrollTarget: voiceFollower.scrollTarget,
                reduceMotion: reduceMotion,
                onManualScroll: { offset in
                    voiceFollower.reanchor(toUTF16Offset: offset)
                },
                onDismantle: {
                    voiceFollower.stop()
                }
            )
            .scaleEffect(x: recording && mirrored ? -1 : 1, y: 1)
            .opacity(recording ? opacity : 1)

            if script.isEmpty {
                Image(systemName: "text.viewfinder")
                    .font(.system(size: 38, weight: .light))
                    .foregroundStyle(.white.opacity(0.3))
                    .allowsHitTesting(false)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: recording ? 14 : 0, style: .continuous))
        .overlay(alignment: .top) {
            if showsControls { recordingHeader }
        }
        .overlay(alignment: .bottom) {
            VStack(spacing: 6) {
                if let statusText = voiceFollower.statusText {
                    voiceStatusPill(statusText)
                        .allowsHitTesting(false)
                }
                controls
                    .opacity(showsControls ? 1 : 0)
                    .allowsHitTesting(showsControls)
                    .animation(reduceMotion ? nil : .easeInOut(duration: 0.15), value: isHovering)
            }
            .padding(recording ? 12 : 18)
        }
        .overlay(alignment: layoutDirection == .rightToLeft ? .topLeading : .topTrailing) {
            closeButton
                .opacity(showsControls ? 1 : 0)
                .allowsHitTesting(showsControls)
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.15), value: isHovering)
        }
        .contentShape(Rectangle())
        .onHover { isHovering = $0 }
        .onAppear {
            voiceFollower.updateScript(script)
        }
        .onDisappear {
            voiceFollower.stop()
        }
        .onChange(of: script) { _, newValue in
            isAutoScrolling = false
            voiceFollower.updateScript(newValue)
        }
        .onDrop(
            of: TransferDropDelegate.supportedTypes,
            delegate: TransferDropDelegate(isTargeted: $isDropTargeted) { items in
                Self.applyDroppedItems(items, script: &script, isAutoScrolling: &isAutoScrolling)
            }
        )
        .overlay {
            if isDropTargeted {
                RoundedRectangle(cornerRadius: 10)
                    .stroke(Color.accentColor, lineWidth: 2)
                    .padding(8)
                    .allowsHitTesting(false)
            }
        }
    }

    static let maximumDroppedFileBytes = 512 * 1_024
    private static let plainTextExtensions: Set<String> = ["srt", "vtt", "lrc"]

    static func applyDroppedItems(
        _ items: [TransferDropItem],
        script: inout String,
        isAutoScrolling: inout Bool
    ) {
        let droppedText = text(from: items)
        guard !droppedText.isEmpty else { return }
        isAutoScrolling = false
        script = droppedText
    }

    static func text(from items: [TransferDropItem]) -> String {
        items.compactMap { item -> String? in
            let raw: String? = switch item {
            case .text(let value): value
            case .link(let url): url.absoluteString
            case .file(let url): plainText(fromFileAt: url)
            case .image: nil
            }
            guard let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !trimmed.isEmpty
            else {
                return nil
            }
            return trimmed
        }
        .joined(separator: "\n\n")
    }

    private static func isPlainTextFile(_ url: URL) -> Bool {
        let fileExtension = url.pathExtension.lowercased()
        if plainTextExtensions.contains(fileExtension) {
            return true
        }
        if UTType(filenameExtension: fileExtension)?.conforms(to: .plainText) == true {
            return true
        }
        return (try? url.resourceValues(forKeys: [.contentTypeKey]).contentType)?.conforms(to: .plainText) == true
    }

    private static func plainText(fromFileAt url: URL) -> String? {
        guard url.isFileURL, isPlainTextFile(url) else { return nil }
        let descriptor = Darwin.open(url.path, O_RDONLY | O_NONBLOCK)
        guard descriptor >= 0 else { return nil }
        defer { Darwin.close(descriptor) }

        var info = stat()
        guard Darwin.fstat(descriptor, &info) == 0,
              (info.st_mode & S_IFMT) == S_IFREG
        else {
            return nil
        }

        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 16_384)
        while data.count <= maximumDroppedFileBytes {
            let bytesToRead = min(buffer.count, maximumDroppedFileBytes + 1 - data.count)
            let count = Darwin.read(descriptor, &buffer, bytesToRead)
            if count == 0 {
                break
            }
            guard count > 0 else { return nil }
            data.append(buffer, count: count)
        }
        guard data.count <= maximumDroppedFileBytes else { return nil }
        return decodePlainText(data)
    }

    private static func decodePlainText(_ data: Data) -> String? {
        if data.starts(with: [0xFF, 0xFE]) || data.starts(with: [0xFE, 0xFF]) {
            guard let text = String(data: data, encoding: .utf16),
                  !text.unicodeScalars.contains("\0")
            else {
                return nil
            }
            return text
        }
        guard !data.contains(0) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    private var controls: some View {
        let recording = recordingHeader != nil
        let surfaceOpacity = reduceTransparency ? 0.95 : 0.7
        return HStack(spacing: recording ? 8 : 10) {
            Button {
                if !isAutoScrolling {
                    voiceFollower.stop()
                }
                isAutoScrolling.toggle()
            } label: {
                Image(systemName: isAutoScrolling ? "pause.fill" : "play.fill")
                    .frame(width: 28, height: 28)
            }
            .buttonStyle(.plain)
            .disabled(script.isEmpty)
            .help(isAutoScrolling ? AppLocalization.text("暂停自动滚动") : AppLocalization.text("开始自动滚动"))

            HStack(spacing: 0) {
                Button {
                    if voiceFollower.isActive {
                        voiceFollower.stop()
                    } else {
                        isAutoScrolling = false
                        voiceFollower.start()
                    }
                } label: {
                    Image(systemName: voiceFollowIconName)
                        .foregroundStyle(voiceFollower.isActive ? Color.accentColor : Color.white)
                        .frame(width: 26, height: 28)
                }
                .buttonStyle(.plain)
                .disabled(script.isEmpty)
                .help(voiceFollower.isActive ? AppLocalization.text("停止语音跟随") : AppLocalization.text("开启语音跟随"))
                .accessibilityLabel(voiceFollower.isActive ? AppLocalization.text("停止语音跟随") : AppLocalization.text("开启语音跟随"))

                Menu {
                    Picker(AppLocalization.text("识别模式"), selection: $voiceFollower.recognitionMode) {
                        Label(AppLocalization.text("语音识别"), systemImage: "mic")
                            .tag(VoiceInputRecognitionMode.voiceOnly)
                        Label(AppLocalization.text("语音 + 唇语"), systemImage: "waveform.and.person.filled")
                            .tag(VoiceInputRecognitionMode.audioAndLip)
                        Label(AppLocalization.text("纯唇语"), systemImage: "mouth")
                            .tag(VoiceInputRecognitionMode.lipOnly)
                    }
                    .pickerStyle(.inline)
                } label: {
                    Image(systemName: "chevron.down")
                        .font(.system(size: 8, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.85))
                        .frame(width: 14, height: 28)
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .help(AppLocalization.text("识别模式"))
                .accessibilityLabel(AppLocalization.text("识别模式"))
                .accessibilityIdentifier("teleprompter.recognitionMode")
            }

            Button {
                isAutoScrolling = false
                voiceFollower.reanchor(toUTF16Offset: 0)
                scrollResetID = UUID()
            } label: {
                Image(systemName: "arrow.counterclockwise")
                    .frame(width: 28, height: 28)
            }
            .buttonStyle(.plain)
            .disabled(script.isEmpty)
            .help(AppLocalization.text("回到开头"))

            Slider(value: $scrollSpeed, in: 15...150, step: 5)
                .frame(width: recording ? 76 : 120)
                .help(AppLocalization.text("自动滚动速度"))

            Text(AppLocalization.text("%ld 点/秒", Int(scrollSpeed)))
                .font(.system(size: 11, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(.white.opacity(0.85))
                .fitsSingleLine()
                .frame(minWidth: recording ? 50 : 58, alignment: .trailing)

            Button {
                pasteFromClipboard()
            } label: {
                Image(systemName: "doc.on.clipboard")
                    .frame(width: 28, height: 28)
            }
            .buttonStyle(.plain)
            .help(AppLocalization.text("从剪贴板粘贴"))

            if recordingHeader != nil {
                Button { showsSettings.toggle() } label: {
                    Image(systemName: "slider.horizontal.3").frame(width: 28, height: 28)
                }
                .buttonStyle(.plain)
                .help(AppLocalization.text("设置"))
                .accessibilityLabel(AppLocalization.text("设置"))
                .popover(isPresented: $showsSettings) { recordingSettings }
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, recording ? 12 : 14)
        .padding(.vertical, 10)
        .background(.black.opacity(surfaceOpacity), in: Capsule())
    }

    private var voiceFollowIconName: String {
        switch voiceFollower.recognitionMode {
        case .voiceOnly: voiceFollower.isActive ? "mic.fill" : "mic"
        case .audioAndLip: "waveform.and.person.filled"
        case .lipOnly: voiceFollower.isActive ? "mouth.fill" : "mouth"
        }
    }

    private func voiceStatusPill(_ text: String) -> some View {
        let iconName: String
        let iconColor: Color
        switch voiceFollower.state {
        case .listening:
            iconName = switch voiceFollower.recognitionMode {
            case .lipOnly: "mouth"
            case .audioAndLip where voiceFollower.isLipCaptureActive: "waveform.and.person.filled"
            default: "waveform"
            }
            iconColor = .green
        case .pausedOnSilence:
            iconName = "pause.circle.fill"
            iconColor = .yellow
        case .requestingPermission:
            iconName = "mic.badge.plus"
            iconColor = .white.opacity(0.85)
        case .permissionDenied, .unavailable, .failed:
            iconName = "exclamationmark.triangle.fill"
            iconColor = .orange
        case .idle:
            iconName = "mic"
            iconColor = .white
        }
        let surfaceOpacity = reduceTransparency ? 0.95 : 0.72
        return HStack(spacing: 6) {
            Image(systemName: iconName)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(iconColor)
            Text(text)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.white)
                .lineLimit(2)
                .multilineTextAlignment(.center)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(.black.opacity(surfaceOpacity), in: Capsule())
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("teleprompter.voiceFollowStatus")
    }

    var recordingSettings: some View {
        VStack(alignment: .leading, spacing: 12) {
            adjustment(AppLocalization.text("字号"), value: $fontSize, range: 16...96)
            adjustment(AppLocalization.text("行距"), value: $lineSpacing, range: 0...40)
            adjustment(AppLocalization.text("透明度"), value: $opacity, range: 0.2...1, percent: true)
            adjustment(AppLocalization.text("背景透明度"), value: $backgroundOpacity, range: 0...1, percent: true)
            Divider()
            Toggle(AppLocalization.text("居中"), isOn: $centered)
            Toggle(AppLocalization.text("水平镜像"), isOn: $mirrored)
        }
        .foregroundStyle(Color.primary)
        .frame(width: 256)
        .padding(16)
    }

    private func adjustment(_ title: String, value: Binding<Double>, range: ClosedRange<Double>, percent: Bool = false) -> some View {
        VStack(spacing: 2) {
            HStack {
                Text(title)
                Spacer()
                Text(percent ? value.wrappedValue.formatted(.percent.precision(.fractionLength(0)))
                    : value.wrappedValue.formatted(.number.precision(.fractionLength(0))))
                    .monospacedDigit().foregroundStyle(.secondary)
            }
            Slider(value: value, in: range, step: percent ? 0.05 : 1)
                .accessibilityLabel(title)
        }
    }

    private var closeButton: some View {
        Button {
            voiceFollower.stop()
            onClose()
        } label: {
            Image(systemName: "xmark")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 24, height: 24)
                .background(.black.opacity(reduceTransparency ? 0.95 : 0.55), in: Circle())
        }
        .buttonStyle(.plain)
        .background { TeleprompterPanelRegionTracker(kind: .closeButton) }
        .help(AppLocalization.text("关闭提词器"))
        .padding(8)
    }

    private func pasteFromClipboard() {
        guard let pastedText = pasteboard.string(forType: .string) else { return }
        isAutoScrolling = false
        script = pastedText
    }
}

struct TeleprompterTextStyle: Equatable {
    var fontSize: CGFloat = 34
    var lineSpacing: CGFloat = 12
    var centered = false
}

@MainActor
struct TeleprompterScrollView: NSViewRepresentable {
    @Binding var script: String
    @Binding var isAutoScrolling: Bool
    let speed: Double
    let style: TeleprompterTextStyle
    let resetID: UUID
    var voiceScrollTarget: TeleprompterVoiceScrollTarget?
    var reduceMotion = false
    var onManualScroll: ((Int) -> Void)?
    var onDismantle: (() -> Void)?

    func makeCoordinator() -> Coordinator {
        Coordinator(
            script: $script,
            isAutoScrolling: $isAutoScrolling,
            onManualScroll: onManualScroll,
            onDismantle: onDismantle
        )
    }

    func makeNSView(context: Context) -> TeleprompterScrollContainer {
        let scrollView = TeleprompterScrollContainer()
        scrollView.setTextDelegate(context.coordinator)
        scrollView.onManualScroll = { [weak coordinator = context.coordinator] offset in
            coordinator?.handleManualScroll(offset)
        }
        updateNSView(scrollView, context: context)
        return scrollView
    }

    func updateNSView(_ scrollView: TeleprompterScrollContainer, context: Context) {
        context.coordinator.update(
            scrollView: scrollView,
            script: $script,
            isAutoScrolling: $isAutoScrolling,
            speed: speed,
            style: style,
            resetID: resetID,
            voiceScrollTarget: voiceScrollTarget,
            reduceMotion: reduceMotion,
            onManualScroll: onManualScroll,
            onDismantle: onDismantle
        )
    }

    static func dismantleNSView(_ scrollView: TeleprompterScrollContainer, coordinator: Coordinator) {
        coordinator.stop()
        coordinator.dismantle()
    }

    @MainActor
    final class Coordinator: NSObject, NSTextViewDelegate {
        private weak var scrollView: TeleprompterScrollContainer?
        private var timer: Timer?
        private var scrollSpeed: CGFloat = 0
        private var script: Binding<String>
        private var isAutoScrolling: Binding<Bool>
        private var resetID: UUID?
        private var lastVoiceScrollTargetID: UUID?
        private var onManualScroll: ((Int) -> Void)?
        private var onDismantle: (() -> Void)?

        init(
            script: Binding<String>,
            isAutoScrolling: Binding<Bool>,
            onManualScroll: ((Int) -> Void)? = nil,
            onDismantle: (() -> Void)? = nil
        ) {
            self.script = script
            self.isAutoScrolling = isAutoScrolling
            self.onManualScroll = onManualScroll
            self.onDismantle = onDismantle
            super.init()
        }

        func update(
            scrollView: TeleprompterScrollContainer,
            script: Binding<String>,
            isAutoScrolling: Binding<Bool>,
            speed: Double,
            style: TeleprompterTextStyle,
            resetID: UUID,
            voiceScrollTarget: TeleprompterVoiceScrollTarget? = nil,
            reduceMotion: Bool = false,
            onManualScroll: ((Int) -> Void)? = nil,
            onDismantle: (() -> Void)? = nil
        ) {
            self.scrollView = scrollView
            self.script = script
            self.isAutoScrolling = isAutoScrolling
            self.onManualScroll = onManualScroll
            self.onDismantle = onDismantle
            scrollSpeed = CGFloat(speed)
            let scriptChanged = scrollView.setScript(script.wrappedValue, style: style)
            if scriptChanged {
                scrollView.scrollToTop()
                lastVoiceScrollTargetID = nil
                stop()
            }

            if self.resetID != resetID {
                self.resetID = resetID
                lastVoiceScrollTargetID = nil
                scrollView.scrollToTop()
            }
            if !scriptChanged {
                if let target = voiceScrollTarget, target.id != lastVoiceScrollTargetID {
                    lastVoiceScrollTargetID = target.id
                    scrollView.scroll(toUTF16Offset: target.utf16Offset, animated: !reduceMotion)
                }
                syncTimer()
            }
        }

        func handleManualScroll(_ offset: Int) {
            onManualScroll?(offset)
        }

        func dismantle() {
            onDismantle?()
        }

        func stop() {
            timer?.invalidate()
            timer = nil
        }

        private func syncTimer() {
            guard isAutoScrolling.wrappedValue else {
                stop()
                return
            }
            guard timer == nil else { return }
            timer = Timer.scheduledTimer(
                timeInterval: 1 / 60,
                target: self,
                selector: #selector(advanceScrollPosition),
                userInfo: nil,
                repeats: true
            )
        }

        @objc private func advanceScrollPosition() {
            guard isAutoScrolling.wrappedValue, let scrollView else {
                stop()
                return
            }
            let currentOffset = scrollView.contentView.bounds.origin.y
            let maximumOffset = max(
                0,
                (scrollView.documentView?.frame.height ?? 0) - scrollView.contentView.bounds.height
            )
            guard currentOffset < maximumOffset else {
                isAutoScrolling.wrappedValue = false
                stop()
                return
            }

            scrollView.scroll(toVerticalOffset: min(maximumOffset, currentOffset + scrollSpeed / 60))
        }

        func textDidChange(_ notification: Notification) {
            guard let textView = notification.object as? NSTextView,
                  let scrollView,
                  scrollView.recordUserScriptChange(textView.string)
            else { return }
            let newText = textView.string
            isAutoScrolling.wrappedValue = false
            script.wrappedValue = newText
        }
    }
}

@MainActor
final class TeleprompterScrollContainer: NSScrollView {
    var onManualScroll: ((Int) -> Void)?

    private let textView: NSTextView
    private var renderedScript: String?
    private var renderedStyle: TeleprompterTextStyle?
    private var isSettingOffsetSynchronously = false
    private var isAnimatingProgrammaticScroll = false
    private var isUserScrollInProgress = false
    private var isWheelScrollActive = false
    private var lastObservedOriginY: CGFloat = 0
    private var programmaticAnimationGeneration = 0
    private nonisolated(unsafe) var boundsObserver: NSObjectProtocol?
    private nonisolated(unsafe) var liveScrollObserver: NSObjectProtocol?
    private nonisolated(unsafe) var endLiveScrollObserver: NSObjectProtocol?

    init() {
        let storage = NSTextStorage()
        let layoutManager = NSLayoutManager()
        storage.addLayoutManager(layoutManager)
        let textContainer = NSTextContainer(size: NSSize(width: 0, height: CGFloat.greatestFiniteMagnitude))
        textContainer.widthTracksTextView = true
        layoutManager.addTextContainer(textContainer)
        textView = NSTextView(frame: .zero, textContainer: textContainer)

        super.init(frame: .zero)
        documentView = textView
        drawsBackground = false
        borderType = .noBorder
        hasVerticalScroller = true
        hasHorizontalScroller = false
        autohidesScrollers = true
        scrollerStyle = .overlay
        ThinScrollChrome.apply(to: self)
        textView.drawsBackground = false
        textView.isEditable = true
        textView.isSelectable = true
        textView.isRichText = false
        textView.allowsUndo = true
        textView.textContainerInset = NSSize(width: 48, height: 54)
        textView.textContainer?.lineFragmentPadding = 0
        textView.isHorizontallyResizable = false
        textView.isVerticallyResizable = true
        textView.minSize = .zero
        textView.maxSize = NSSize(
            width: CGFloat.greatestFiniteMagnitude,
            height: CGFloat.greatestFiniteMagnitude
        )
        textView.autoresizingMask = [.width]
        contentView.postsBoundsChangedNotifications = true
        boundsObserver = NotificationCenter.default.addObserver(
            forName: NSView.boundsDidChangeNotification,
            object: contentView,
            queue: nil
        ) { [weak self] _ in
            guard Thread.isMainThread else { return }
            MainActor.assumeIsolated {
                self?.notifyManualScrollIfNeeded()
            }
        }
        liveScrollObserver = NotificationCenter.default.addObserver(
            forName: NSScrollView.willStartLiveScrollNotification,
            object: self,
            queue: nil
        ) { [weak self] _ in
            guard Thread.isMainThread else { return }
            MainActor.assumeIsolated {
                self?.isUserScrollInProgress = true
                self?.cancelProgrammaticAnimation()
            }
        }
        endLiveScrollObserver = NotificationCenter.default.addObserver(
            forName: NSScrollView.didEndLiveScrollNotification,
            object: self,
            queue: nil
        ) { [weak self] _ in
            guard Thread.isMainThread else { return }
            MainActor.assumeIsolated {
                guard let self else { return }
                self.isUserScrollInProgress = false
                self.lastObservedOriginY = self.contentView.bounds.origin.y
            }
        }
    }

    deinit {
        if let boundsObserver {
            NotificationCenter.default.removeObserver(boundsObserver)
        }
        if let liveScrollObserver {
            NotificationCenter.default.removeObserver(liveScrollObserver)
        }
        if let endLiveScrollObserver {
            NotificationCenter.default.removeObserver(endLiveScrollObserver)
        }
    }

    // Overriding `scrollWheel(with:)` causes AppKit to disable responsive scrolling unless opted back in.
    override class var isCompatibleWithResponsiveScrolling: Bool { true }

    override func scrollWheel(with event: NSEvent) {
        cancelProgrammaticAnimation()
        let wasWheelActive = isWheelScrollActive
        isWheelScrollActive = true
        defer { isWheelScrollActive = wasWheelActive }
        super.scrollWheel(with: event)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func setTextDelegate(_ delegate: NSTextViewDelegate) {
        textView.delegate = delegate
    }

    @discardableResult
    func setScript(_ value: String, style: TeleprompterTextStyle) -> Bool {
        let scriptChanged = renderedScript != value
        guard scriptChanged || renderedStyle != style else { return false }
        renderedScript = value
        renderedStyle = style

        let paragraphStyle = NSMutableParagraphStyle()
        paragraphStyle.alignment = style.centered ? .center : .natural
        paragraphStyle.lineSpacing = style.lineSpacing
        paragraphStyle.paragraphSpacing = style.lineSpacing + 10
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: style.fontSize, weight: .medium),
            .foregroundColor: NSColor.white,
            .paragraphStyle: paragraphStyle,
        ]
        if scriptChanged {
            textView.textStorage?.setAttributedString(NSAttributedString(string: value, attributes: attributes))
        } else if let storage = textView.textStorage {
            storage.setAttributes(attributes, range: NSRange(location: 0, length: storage.length))
        }
        textView.typingAttributes = attributes
        textView.invalidateIntrinsicContentSize()
        return scriptChanged
    }

    func recordUserScriptChange(_ value: String) -> Bool {
        guard renderedScript != value else { return false }
        renderedScript = value
        return true
    }

    func scrollToTop() {
        cancelProgrammaticAnimation()
        scroll(toVerticalOffset: 0)
    }

    func scroll(toVerticalOffset offset: CGFloat) {
        isSettingOffsetSynchronously = true
        defer { isSettingOffsetSynchronously = false }
        contentView.scroll(to: NSPoint(x: 0, y: offset))
        reflectScrolledClipView(contentView)
        lastObservedOriginY = contentView.bounds.origin.y
    }

    func scroll(toUTF16Offset offset: Int, animated: Bool) {
        let targetY: CGFloat
        do {
            // `ensureLayout` can adjust the clip view origin while resizing the text view;
            // suppress manual re-anchor notifications until the programmatic target is applied.
            isSettingOffsetSynchronously = true
            defer {
                isSettingOffsetSynchronously = false
                lastObservedOriginY = contentView.bounds.origin.y
            }
            targetY = verticalOffset(forUTF16Offset: offset)
        }
        cancelProgrammaticAnimation()
        guard animated else {
            scroll(toVerticalOffset: targetY)
            return
        }
        programmaticAnimationGeneration &+= 1
        let generation = programmaticAnimationGeneration
        isAnimatingProgrammaticScroll = true
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.25
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            context.allowsImplicitAnimation = true
            contentView.animator().setBoundsOrigin(NSPoint(x: 0, y: targetY))
        } completionHandler: { [weak self] in
            Task { @MainActor [weak self] in
                guard let self, self.programmaticAnimationGeneration == generation else { return }
                self.isAnimatingProgrammaticScroll = false
                self.lastObservedOriginY = self.contentView.bounds.origin.y
                self.reflectScrolledClipView(self.contentView)
            }
        }
    }

    func verticalOffset(forUTF16Offset offset: Int) -> CGFloat {
        guard let layoutManager = textView.layoutManager,
              let textContainer = textView.textContainer,
              let storage = textView.textStorage,
              storage.length > 0 else { return 0 }
        layoutManager.ensureLayout(for: textContainer)
        let clampedOffset = min(max(0, offset), storage.length - 1)
        let glyphIndex = layoutManager.glyphIndexForCharacter(at: clampedOffset)
        let lineRect = layoutManager.lineFragmentRect(forGlyphAt: glyphIndex, effectiveRange: nil)
        let usedHeight = max(
            textView.frame.height,
            layoutManager.usedRect(for: textContainer).height + textView.textContainerInset.height * 2
        )
        let maximumOffset = max(0, usedHeight - contentView.bounds.height)
        let rawOffset = lineRect.minY + textView.textContainerInset.height - readingAnchorTopOffset
        return min(max(0, rawOffset), maximumOffset)
    }

    func firstVisibleUTF16Offset() -> Int {
        guard contentView.bounds.origin.y > 1,
              let layoutManager = textView.layoutManager,
              let textContainer = textView.textContainer,
              let storage = textView.textStorage,
              storage.length > 0 else { return 0 }
        layoutManager.ensureLayout(for: textContainer)
        let visibleY = max(0, contentView.bounds.origin.y + readingAnchorTopOffset - textView.textContainerInset.height)
        var fraction: CGFloat = 0
        let index = layoutManager.characterIndex(
            for: NSPoint(x: 0, y: visibleY),
            in: textContainer,
            fractionOfDistanceBetweenInsertionPoints: &fraction
        )
        return min(max(0, index), storage.length)
    }

    private var readingAnchorTopOffset: CGFloat {
        min(contentView.bounds.height * 0.25, 72)
    }

    private func cancelProgrammaticAnimation() {
        programmaticAnimationGeneration &+= 1
        isAnimatingProgrammaticScroll = false
    }

    private func notifyManualScrollIfNeeded() {
        guard !isSettingOffsetSynchronously,
              !isAnimatingProgrammaticScroll,
              isUserScrollInProgress || isWheelScrollActive else { return }
        let currentY = contentView.bounds.origin.y
        guard abs(currentY - lastObservedOriginY) > 0.5 else { return }
        lastObservedOriginY = currentY
        onManualScroll?(firstVisibleUTF16Offset())
    }
}
