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

    @AppStorage private var script: String
    @AppStorage private var scrollSpeed: Double
    @AppStorage("screenRecording.teleprompterFontSize") private var fontSize = 18.0
    @AppStorage("screenRecording.teleprompterLineSpacing") private var lineSpacing = 3.0
    @AppStorage("screenRecording.teleprompterOpacity") private var opacity = 1.0
    @AppStorage("screenRecording.teleprompterBackgroundOpacity") private var backgroundOpacity = 0.5
    @AppStorage("screenRecording.teleprompterCentered") private var centered = false
    @AppStorage("screenRecording.teleprompterMirrored") private var mirrored = false
    @State private var showsSettings = false
    @State private var isAutoScrolling = false
    @State private var isHovering = false
    @State private var isDropTargeted = false
    @State private var scrollResetID = UUID()

    private let pasteboard: NSPasteboard

    init(
        recordingHeader: ScreenRecordingTeleprompterHeader? = nil,
        pasteboard: NSPasteboard = .general,
        onClose: @escaping () -> Void
    ) {
        self.recordingHeader = recordingHeader
        self.pasteboard = pasteboard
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
                resetID: scrollResetID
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
            controls
                .opacity(showsControls ? 1 : 0)
                .allowsHitTesting(showsControls)
                .animation(.easeInOut(duration: 0.15), value: isHovering)
        }
        .overlay(alignment: layoutDirection == .rightToLeft ? .topLeading : .topTrailing) {
            closeButton
                .opacity(showsControls ? 1 : 0)
                .allowsHitTesting(showsControls)
                .animation(.easeInOut(duration: 0.15), value: isHovering)
        }
        .contentShape(Rectangle())
        .onHover { isHovering = $0 }
        .onChange(of: script) { _, _ in
            isAutoScrolling = false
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
        HStack(spacing: 12) {
            Button {
                isAutoScrolling.toggle()
            } label: {
                Image(systemName: isAutoScrolling ? "pause.fill" : "play.fill")
                    .frame(width: 28, height: 28)
            }
            .buttonStyle(.plain)
            .disabled(script.isEmpty)
            .help(isAutoScrolling ? AppLocalization.text("暂停自动滚动") : AppLocalization.text("开始自动滚动"))

            Button {
                isAutoScrolling = false
                scrollResetID = UUID()
            } label: {
                Image(systemName: "arrow.counterclockwise")
                    .frame(width: 28, height: 28)
            }
            .buttonStyle(.plain)
            .disabled(script.isEmpty)
            .help(AppLocalization.text("回到开头"))

            Slider(value: $scrollSpeed, in: 15...150, step: 5)
                .frame(width: recordingHeader == nil ? 132 : 96)
                .help(AppLocalization.text("自动滚动速度"))

            Text(AppLocalization.text("%ld 点/秒", Int(scrollSpeed)))
                .font(.system(size: 11, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(.white.opacity(0.85))
                .fitsSingleLine()
                .frame(minWidth: 58, alignment: .trailing)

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
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(.black.opacity(0.7), in: Capsule())
        .padding(18)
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
        Button(action: onClose) {
            Image(systemName: "xmark")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 24, height: 24)
                .background(.black.opacity(0.55), in: Circle())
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

    func makeCoordinator() -> Coordinator {
        Coordinator(script: $script, isAutoScrolling: $isAutoScrolling)
    }

    func makeNSView(context: Context) -> TeleprompterScrollContainer {
        let scrollView = TeleprompterScrollContainer()
        scrollView.setTextDelegate(context.coordinator)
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
            resetID: resetID
        )
    }

    static func dismantleNSView(_ scrollView: TeleprompterScrollContainer, coordinator: Coordinator) {
        coordinator.stop()
    }

    @MainActor
    final class Coordinator: NSObject, NSTextViewDelegate {
        private weak var scrollView: TeleprompterScrollContainer?
        private var timer: Timer?
        private var scrollSpeed: CGFloat = 0
        private var script: Binding<String>
        private var isAutoScrolling: Binding<Bool>
        private var resetID: UUID?

        init(script: Binding<String>, isAutoScrolling: Binding<Bool>) {
            self.script = script
            self.isAutoScrolling = isAutoScrolling
            super.init()
        }

        func update(
            scrollView: TeleprompterScrollContainer,
            script: Binding<String>,
            isAutoScrolling: Binding<Bool>,
            speed: Double,
            style: TeleprompterTextStyle,
            resetID: UUID
        ) {
            self.scrollView = scrollView
            self.script = script
            self.isAutoScrolling = isAutoScrolling
            scrollSpeed = CGFloat(speed)
            let scriptChanged = scrollView.setScript(script.wrappedValue, style: style)
            if scriptChanged {
                scrollView.scrollToTop()
                stop()
            }

            if self.resetID != resetID {
                self.resetID = resetID
                scrollView.scrollToTop()
            }
            if !scriptChanged {
                syncTimer()
            }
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
    private let textView: NSTextView
    private var renderedScript: String?
    private var renderedStyle: TeleprompterTextStyle?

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
        contentView.scroll(to: .zero)
        reflectScrolledClipView(contentView)
    }

    func scroll(toVerticalOffset offset: CGFloat) {
        contentView.scroll(to: NSPoint(x: 0, y: offset))
        reflectScrolledClipView(contentView)
    }
}
