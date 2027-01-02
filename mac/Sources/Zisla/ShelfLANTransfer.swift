import AppKit
import Combine
import CoreImage.CIFilterBuiltins
import SwiftUI
import ZislaCore
import ZislaKit

@MainActor
final class ShelfLANTransfer: NSObject, ObservableObject, NSWindowDelegate {
    enum State: Equatable {
        case idle, preparing, ready(URL, expiresAt: Date), expired, failed(String)
    }

    static let defaultExpiryMinutes = 10
    static let expiryMinutes = 1...60

    static func parseExpiryMinutes(_ text: String) -> Int? {
        let input = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let minutes = DurationIntervalDraft.parseComponent(input), expiryMinutes.contains(minutes) else { return nil }
        return minutes
    }

    @Published private(set) var state: State = .idle

    private let shelf: FileShelfStore
    private let settings: FeatureSettingsStore
    private let address: () -> ShelfLANAddress?
    private let temporaryDirectory: URL
    private let archive: @Sendable ([URL], URL) async throws -> Void
    private var settingsObservation: AnyCancellable?
    private var window: NSWindow?
    private var windowItems: [UUID] = []
    private var operationID: UUID?
    private var preparation: Task<Void, Never>?
    private var stagingDirectory: URL?
    private var server: ShelfLANTransferServer?
    private var dropSnapshotDirectory: URL?

    private static let qrContext = CIContext()

    init(shelf: FileShelfStore, settings: FeatureSettingsStore, address: @escaping () -> ShelfLANAddress? = ShelfLANAddress.current,
         temporaryDirectory: URL = FileManager.default.temporaryDirectory,
         archive: @escaping @Sendable ([URL], URL) async throws -> Void = { sources, destination in
             if let error = await AppModel.zipArchiveError(sources: sources, destination: destination) {
                 throw CocoaError(.fileWriteUnknown, userInfo: [NSLocalizedDescriptionKey: error])
             }
         }) {
        self.shelf = shelf
        self.settings = settings
        self.address = address
        self.temporaryDirectory = temporaryDirectory
        self.archive = archive
        super.init()
        settingsObservation = settings.$settings.map(Self.isEnabled).removeDuplicates()
            .sink { [weak self] enabled in
                if !enabled { self?.stop() }
            }
    }

    var isEnabled: Bool { Self.isEnabled(settings.settings) }

    private static func isEnabled(_ settings: FeatureSettings) -> Bool {
        settings.fileShelfEnabled && settings.shelfLANTransferEnabled
    }

    func present(_ items: [FileShelfItem], language: AppLanguage) {
        guard let window = prepareWindow(items, language: language) else { return }
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    func prepareWindow(_ items: [FileShelfItem], language: AppLanguage) -> NSWindow? {
        guard isEnabled else { return nil }
        let ids = items.map(\.id)
        if window != nil, windowItems != ids { stop() }
        if window == nil {
            let window = ShelfLANTransferWindow(contentRect: .zero,
                                                styleMask: [.titled, .closable], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.title = AppLocalization.string("局域网快传", language: language)
            window.delegate = self
            window.contentView = NSHostingView(rootView: ShelfLANTransferView(transfer: self, items: items, language: language)
                .environment(\.locale, language.locale)
                .environment(\.layoutDirection, language.isRightToLeft ? .rightToLeft : .leftToRight))
            windowItems = ids
            self.window = window
        }
        if let window { WindowPlacement.center(window) }
        return window
    }

    func present(_ inputs: [ShelfDropPresetRunner.Input], snapshotDirectory: URL?, language: AppLanguage) throws {
        guard isEnabled else { throw ShelfContextActionError.unsupportedSelection }
        let items = try inputs.enumerated().map { index, input in
            let url: URL
            switch input {
            case let .file(file): url = file
            case let .image(data):
                guard let snapshotDirectory else { throw ShelfContextActionError.unsupportedSelection }
                let ext = try FileShelfStore.imageFormat(for: data)
                url = snapshotDirectory.appendingPathComponent("image-\(index + 1).\(ext)")
                try data.write(to: url)
            }
            return FileShelfItem(id: UUID(), url: url, addedAt: Date(),
                                 bookmarkData: try ShelfDropPreset.Destination.makeBookmark(for: url))
        }
        guard !items.isEmpty else { throw ShelfContextActionError.unsupportedSelection }
        present(items, language: language)
        dropSnapshotDirectory = snapshotDirectory
    }

    func start(_ items: [FileShelfItem], language: AppLanguage, expiresAfterMinutes: Int = defaultExpiryMinutes) {
        guard isEnabled, operationID == nil else { return }
        guard ShelfContextAction.compressFiles.supports(items) else {
            state = .failed(ShelfContextActionError.unsupportedSelection.localizedDescription)
            return
        }
        guard let address = address() else {
            state = .failed(AppLocalization.string("请将 Mac 连接到有 IPv4 地址的 Wi-Fi 或以太网", language: language))
            return
        }

        let minutes = min(max(expiresAfterMinutes, Self.expiryMinutes.lowerBound), Self.expiryMinutes.upperBound)
        let id = UUID()
        operationID = id
        state = .preparing
        preparation = Task { [self] in
            defer { if operationID == id { preparation = nil } }
            do {
                try Task.checkCancellation()
                let urls = try ShelfContextActions.fileURLs(items, in: shelf, requiresRegularFile: false)
                defer { urls.forEach(shelf.endAccessing) }
                let file = try await prepareFile(urls)
                try Task.checkCancellation()
                let page = ShelfLANHTTP.preview(filename: file.name, button: AppLocalization.string("下载文件", language: language),
                                                locale: language.rawValue, rightToLeft: language.isRightToLeft)
                let server = try ShelfLANTransferServer(address: address, file: file, page: page, lifetime: TimeInterval(minutes * 60)) { [weak self] event in
                    Task { @MainActor in self?.handle(event, id: id, language: language) }
                }
                self.server = server
                server.start()
            } catch {
                guard operationID == id else { return }
                operationID = nil
                preparation = nil
                state = .failed(error.localizedDescription)
            }
        }
    }

    private func prepareFile(_ urls: [URL]) async throws -> ShelfLANTransferFile {
        let first = urls[0]
        if urls.count == 1, try first.resourceValues(forKeys: [.isDirectoryKey]).isDirectory != true {
            do { return try ShelfLANTransferFile(url: first) }
            catch { throw ShelfContextActionError.unavailableFile(first.lastPathComponent) }
        }

        let directory = temporaryDirectory.appendingPathComponent("zisla-shelf-lan-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false,
                                                attributes: [.posixPermissions: 0o700])
        stagingDirectory = directory
        defer {
            if stagingDirectory == directory { stagingDirectory = nil }
            try? FileManager.default.removeItem(at: directory)
        }
        let name = ScreenRecordingStudioModel.fileName(urls.count == 1 ? first.lastPathComponent : "Archive", extension: "zip")
        let destination = directory.appendingPathComponent(name)
        let archive = self.archive
        let worker = Task.detached(priority: .userInitiated) {
            try Task.checkCancellation()
            try await archive(urls, destination)
            try Task.checkCancellation()
            return try ShelfLANTransferFile(url: destination)
        }
        // The archive can be unlinked as soon as the download owns its open descriptor.
        return try await withTaskCancellationHandler { try await worker.value } onCancel: { worker.cancel() }
    }

    private func handle(_ event: ShelfLANTransferServer.Event, id: UUID, language: AppLanguage) {
        guard operationID == id else { return }
        switch event {
        case .ready(let url, let expiresAt):
            state = .ready(url, expiresAt: expiresAt)
            return
        case .expired:
            state = .expired
        case .failed:
            state = .failed(AppLocalization.string("快传失败，请检查局域网连接和防火墙后重试", language: language))
        }
        operationID = nil
        preparation = nil
        server = nil
    }

    func stop() {
        operationID = nil
        preparation?.cancel()
        preparation = nil
        server?.cancel()
        server = nil
        removeStagingDirectory()
        if let dropSnapshotDirectory {
            self.dropSnapshotDirectory = nil
            try? FileManager.default.removeItem(at: dropSnapshotDirectory)
        }
        state = .idle
        let window = self.window
        self.window = nil
        window?.delegate = nil
        window?.close()
    }

    func windowDidResize(_ notification: Notification) {
        if let window { WindowPlacement.center(window, on: window.screen) }
    }

    func windowWillClose(_ notification: Notification) {
        window = nil
        stop()
    }

    static func qrImage(_ url: URL) -> CGImage? {
        let data = Data(url.absoluteString.utf8)
        let filter = CIFilter.qrCodeGenerator()
        filter.message = data
        if data.count > 200 {
            filter.correctionLevel = "L"
        }
        guard let output = filter.outputImage else { return nil }
        let frame = output.extent.insetBy(dx: -4, dy: -4)
        let padded = output.composited(over: CIImage(color: .white).cropped(to: frame))
        let moduleCount = max(padded.extent.width, padded.extent.height)
        let scale = max(1, floor(512 / max(1, moduleCount)))
        let scaled = padded.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        return qrContext.createCGImage(scaled, from: scaled.extent)
    }

    private func removeStagingDirectory() {
        guard let stagingDirectory else { return }
        self.stagingDirectory = nil
        try? FileManager.default.removeItem(at: stagingDirectory)
    }
}

private final class ShelfLANTransferWindow: NSWindow {
    override func cancelOperation(_ sender: Any?) {
        performClose(sender)
    }
}

struct ShelfLANTransferLink: NSViewRepresentable {
    let url: URL

    func makeNSView(context: Context) -> NSTextField {
        let field = NSTextField(wrappingLabelWithString: url.absoluteString)
        field.font = .monospacedSystemFont(ofSize: NSFont.smallSystemFontSize, weight: .regular)
        field.isSelectable = true
        field.lineBreakMode = .byCharWrapping
        return field
    }

    func updateNSView(_ field: NSTextField, context: Context) {
        field.stringValue = url.absoluteString
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: NSTextField, context: Context) -> CGSize? {
        guard let width = proposal.width, let cell = nsView.cell else { return nil }
        let size = cell.cellSize(forBounds: NSRect(x: 0, y: 0, width: width, height: .greatestFiniteMagnitude))
        return CGSize(width: width, height: size.height)
    }
}

private struct ShelfLANTransferView: View {
    @ObservedObject var transfer: ShelfLANTransfer
    let items: [FileShelfItem]
    let language: AppLanguage
    @State private var copiedURL: URL?
    @State private var expiryInput = String(ShelfLANTransfer.defaultExpiryMinutes)

    private var expiryMinutes: Int? { ShelfLANTransfer.parseExpiryMinutes(expiryInput) }

    var body: some View {
        VStack(spacing: 12) { content }
            .multilineTextAlignment(.center)
            .padding(20)
            .frame(width: 420)
            .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder
    private var content: some View {
        switch transfer.state {
        case .idle where !ShelfContextAction.compressFiles.supports(items):
            AppLocalizedText("请选择文件、文件夹或暂存截图")
        case .idle:
            selectionSummary
            AppLocalizedText("请在可信的同一局域网上使用。文件通过未加密的 HTTP 传输。")
                .foregroundStyle(.secondary)
            startButton
        case .preparing:
            ProgressView()
            AppLocalizedText("正在准备快传")
        case .ready(let url, let expiresAt):
            selectionSummary
            if let image = ShelfLANTransfer.qrImage(url) {
                Image(decorative: image, scale: 4)
                    .resizable()
                    .interpolation(.none)
                    .frame(width: 196, height: 196)
                    .accessibilityHidden(true)
            }
            AppLocalizedText("在同一局域网扫码或打开链接，任一设备断开局域网时无法下载，链接在到期前可重复使用。")
                .foregroundStyle(.secondary)
            AppLocalizedFormatText("到期时间：%@", expiresAt.formatted(Date.FormatStyle(date: .abbreviated, time: .shortened, locale: language.locale)))
            HStack(spacing: 8) {
                ShelfLANTransferLink(url: url)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .environment(\.layoutDirection, .leftToRight)
                copyButton(url).fixedSize()
            }
        case .expired:
            AppLocalizedText("快传链接已过期")
            startButton
        case .failed(let message):
            Text(message)
            startButton
        }
    }

    private var selectionSummary: some View {
        Text(items.count == 1 ? items[0].displayName
            : AppLocalization.format("已选择 %ld 个项目", locale: language.locale, [items.count]))
            .font(.headline)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func copyButton(_ url: URL) -> some View {
        Button(AppLocalization.string(copiedURL == url ? "已复制" : "复制链接", language: language)) {
            let pasteboard = NSPasteboard.general
            pasteboard.clearContents()
            if pasteboard.setString(url.absoluteString, forType: .string) { copiedURL = url }
        }
    }

    private var startButton: some View {
        VStack(spacing: 12) {
            HStack(spacing: 8) {
                AppLocalizedText("链接有效期")
                TextField("", text: $expiryInput)
                    .textFieldStyle(.roundedBorder)
                    .multilineTextAlignment(.trailing)
                    .frame(width: 60)
                    .accessibilityLabel(AppLocalization.string("链接有效期", language: language))
                    .onSubmit(startSharing)
                AppLocalizedText("分钟")
            }
            if expiryMinutes == nil {
                AppLocalizedText("请输入 1–60 的整数")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Button(AppLocalization.string("开始分享", language: language), action: startSharing)
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
                .disabled(expiryMinutes == nil)
        }
    }

    private func startSharing() {
        guard let expiryMinutes else { return }
        copiedURL = nil
        transfer.start(items, language: language, expiresAfterMinutes: expiryMinutes)
    }
}
