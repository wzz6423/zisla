import AppKit
import SwiftUI
import UniformTypeIdentifiers
import ZislaCore
import ZislaKit

struct ImageToolsPendingOptions: Equatable {
    var formats = Set(ImageOutputFormat.conversionFormats)
    var quality = 80.0
    var resizeMethod: ImageResizeMethod = .fit
    var width = ""
    var height = ""
    var preserveMetadata = false
    var background = "#FFFFFF"
    var transform = ImageTransformOptions.identity
    var watermark = ImageWatermarkOptions(content: .text(""))
    var extractionMode: ScreenshotExtractionMode = .foreground
}

struct ImageToolsModuleView: View {
    @ObservedObject private var tools: ManagedToolService
    private let saveLocations: SaveLocationStore
    private let settingsStore: FeatureSettingsStore
    @ObservedObject private var store: ImageToolsModel
    @ObservedObject private var recognition: ImageToolsRecognitionModel
    @Binding private var operation: ImageToolOperation
    @Binding private var pending: ImageToolsPendingOptions
    @State private var dropTargeted = false
    @State private var comparisonItem: ImageProcessedItem?
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(tools: ManagedToolService, saveLocations: SaveLocationStore, settingsStore: FeatureSettingsStore,
         store: ImageToolsModel, recognition: ImageToolsRecognitionModel, operation: Binding<ImageToolOperation>,
         pending: Binding<ImageToolsPendingOptions>) {
        self.tools = tools
        self.saveLocations = saveLocations
        self.settingsStore = settingsStore
        self.store = store
        self.recognition = recognition
        _operation = operation
        _pending = pending
    }

    var body: some View {
        HStack(alignment: .top, spacing: 20) {
            ToolOperationSidebarList(
                items: Array(ImageToolOperation.allCases),
                selection: operation,
                title: \.title,
                symbol: \.symbol,
                anchor: { .imageOperation($0) },
                isDisabled: store.isProcessing || recognition.isProcessing,
                onSelect: { operation = $0 }
            )
            .frame(width: 176)

            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 6) {
                    Label(AppLocalization.text(operation.title), systemImage: operation.symbol)
                        .font(.system(size: 17, weight: .semibold))
                    AppLocalizedText(operation.detail)
                        .font(.system(size: 12)).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                inputSection
                configuration
                actions
                if operation == .recognize {
                    ImageToolsRecognitionResultsView(model: recognition, saveLocations: saveLocations)
                } else if let batch = store.batch {
                    results(batch)
                }
            }
            .frame(maxWidth: .infinity, alignment: .topLeading)
        }
        .controlSize(.regular)
        .textFieldStyle(SettingsGlassTextFieldStyle())
        .onChange(of: pending.extractionMode) { _, _ in
            store.discardResults()
            store.discardEdits()
            store.message = nil
        }
        .sheet(item: $comparisonItem) { item in
            ImageComparisonView(item: item, service: service)
        }
        .sheet(item: $store.editorInput) { input in
            ImageToolsEditorView(image: input.image, settingsStore: settingsStore, saveLocations: saveLocations,
                                 initialTool: operation == .extract ? .extraction : .mosaic) { image in
                let save = store.recordEdit(image, for: input.inputURL)
                let succeeded: Bool
                if let save {
                    succeeded = await withTaskCancellationHandler { await save.value } onCancel: { save.cancel() }
                } else { succeeded = false }
                guard succeeded else {
                    throw ImageProcessingError.processingFailed(store.message ?? ImageProcessingError.invalidOutput.localizedDescription)
                }
            }
        }
        .task { await tools.refreshInstalledVersions() }
    }

    private var service: ImageProcessingService {
        ImageProcessingService(executableURL: tools.resolvedExecutable(for: .libvips)?.url,
                               avifExecutableURL: tools.resolvedExecutable(for: .libavif)?.url)
    }

    private var isProcessing: Bool { store.isProcessing || recognition.isProcessing }

    private var isShowingProcessing: Bool { isProcessing || MediaProcessingDebugState.isActive }

    private var usesEditor: Bool { operation == .obscure || (operation == .extract && pending.extractionMode == .lasso) }

    private var inputSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(store.inputs.isEmpty ? AppLocalization.text("拖入图片或文件夹") : AppLocalization.text("已选择 %ld 张图片", store.inputs.count))
                .font(.system(size: 13, weight: .medium))
            if !store.inputs.isEmpty {
                Text(store.inputs.prefix(3).map(\.lastPathComponent).joined(separator: " · "))
                    .font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(2)
            }
            HStack {
                Button(AppLocalization.text("选择图片")) { chooseInputs(folders: false) }
                Button(AppLocalization.text("选择文件夹")) { chooseInputs(folders: true) }
                if !store.inputs.isEmpty {
                    Button(AppLocalization.text("清空")) {
                        store.inputs = []
                        store.discardResults()
                        store.discardEdits()
                        recognition.clear()
                        store.message = nil
                    }
                }
            }
            .buttonStyle(SettingsTintedButtonStyle())
            .disabled(isShowingProcessing)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(Color.primary.opacity(colorScheme == .dark ? 0.045 : 0.025), in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(dropTargeted ? Color.accentColor : Color.clear))
        .onDrop(of: [UTType.fileURL.identifier], delegate: TransferDropDelegate(isTargeted: $dropTargeted) { items in
            guard !isShowingProcessing else { return }
            store.addInputs(items.compactMap { if case .file(let url) = $0 { url } else { nil } })
        })
    }

    private var configuration: some View {
        VStack(alignment: .leading, spacing: 14) {
            if operation == .transform { ImageTransformControls(options: $pending.transform) }
            if operation == .watermark { ImageWatermarkControls(options: $pending.watermark) }
            if operation == .extract {
                Picker(AppLocalization.text("提取方式"), selection: $pending.extractionMode) {
                    ForEach(ScreenshotExtractionMode.allCases) { mode in AppLocalizedText(mode.title).tag(mode) }
                }
                .settingsGlassMenuPicker()
            }
            if usesEditor {
                ForEach(store.inputs, id: \.self) { input in
                    HStack(spacing: 8) {
                        Text(input.lastPathComponent).lineLimit(2)
                        Spacer()
                        if store.editedImageURLs[input] != nil {
                            Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.zislaSuccess)
                                .accessibilityLabel(AppLocalization.text("已编辑"))
                        }
                        Button(AppLocalization.text("编辑")) { store.prepareEditor(input, service: service) }
                            .buttonStyle(SettingsTintedButtonStyle())
                    }
                }
            }
            if operation != .recognize && !operation.requiresRasterEditing {
                if operation == .convert || operation == .smallest {
                    VStack(alignment: .leading, spacing: 8) {
                        AppLocalizedText("输出格式").font(.system(size: 12, weight: .medium))
                        HStack {
                            ForEach(ImageOutputFormat.conversionFormats) { format in
                                Toggle(format.displayName, isOn: Binding(
                                    get: { pending.formats.contains(format) },
                                    set: { if $0 { pending.formats.insert(format) } else { pending.formats.remove(format) } }
                                ))
                                .toggleStyle(GlassCheckboxStyle())
                            }
                        }
                    }
                }
                HStack {
                    AppLocalizedText("图片质量")
                    Slider(value: $pending.quality, in: 1...100, step: 1)
                        .accessibilityLabel(AppLocalization.text("图片质量"))
                    Text(Int(pending.quality).formatted()).monospacedDigit().frame(width: 30)
                }
                if operation == .resize {
                    Picker(AppLocalization.text("缩放方式"), selection: $pending.resizeMethod) {
                        ForEach(ImageResizeMethod.allCases) { method in AppLocalizedText(method.title).tag(method) }
                    }
                    .settingsGlassMenuPicker()
                    HStack {
                        TextField(AppLocalization.text("宽度（像素）"), text: $pending.width)
                        TextField(AppLocalization.text("高度（像素）"), text: $pending.height)
                    }
                    AppLocalizedText("仅缩小图片；按单边缩放时留空另一边")
                        .font(.system(size: 11)).foregroundStyle(.secondary)
                }
                Toggle(AppLocalization.text("保留元数据"), isOn: $pending.preserveMetadata)
                    .toggleStyle(GlassCheckboxStyle())
                    .help(AppLocalization.text("包括版权、拍摄时间和 GPS 位置"))
                HStack {
                    AppLocalizedText("透明背景填充色")
                    TextField("#FFFFFF", text: $pending.background).frame(maxWidth: 110)
                        .accessibilityLabel(AppLocalization.text("透明背景填充色"))
                }
                .help(AppLocalization.text("用于 JPEG 转换或缩略图留白"))
            }
        }
        .font(.system(size: 12))
        .disabled(isShowingProcessing)
    }

    private var options: ImageProcessingOptions {
        ImageProcessingOptions(
            formats: operation == .smallest || operation == .convert ? Array(pending.formats) : [],
            smallestOnly: operation == .smallest, quality: Int(pending.quality),
            resize: operation == .resize ? ImageResizeOptions(method: pending.resizeMethod, width: Int(pending.width), height: Int(pending.height)) : nil,
            preserveMetadata: pending.preserveMetadata, background: pending.background,
            transform: operation == .transform ? pending.transform : .identity,
            watermark: operation == .watermark ? pending.watermark : nil
        )
    }

    private var actions: some View {
        VStack(alignment: .leading, spacing: 10) {
            if isShowingProcessing {
                let completed = isProcessing ? (recognition.isProcessing ? recognition.completed : store.completed) : 0
                let total = isProcessing ? (recognition.isProcessing ? recognition.total : store.total) : 0
                MediaProcessingProgressView(
                    activity: .image(operation),
                    completed: completed,
                    total: total,
                    itemCount: store.inputs.count
                )
                .transition(reduceMotion ? .opacity : .scale(scale: 0.96, anchor: .top).combined(with: .opacity))
            } else if let message = operation == .recognize ? recognition.message ?? store.message : store.message {
                Text(message).font(.system(size: 12)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                Spacer()
                if isProcessing {
                    Button(AppLocalization.text("取消")) { store.cancel(); recognition.cancel() }.buttonStyle(SettingsTintedButtonStyle())
                } else if !isShowingProcessing {
                    Button(AppLocalization.text("开始处理")) {
                        startProcessing()
                    }
                    .buttonStyle(SettingsTintedButtonStyle())
                    .disabled(!canProcess)
                }
            }
        }
        .animation(reduceMotion ? nil : ZislaMotion.settingsPageSwitch, value: isShowingProcessing)
    }

    private var canProcess: Bool {
        guard !store.inputs.isEmpty else { return false }
        if usesEditor { return !store.editedImageURLs.isEmpty }
        if operation == .recognize || operation == .extract { return true }
        return options.isValid
            && !(operation == .resize && ((!pending.width.isEmpty && Int(pending.width) == nil) || (!pending.height.isEmpty && Int(pending.height) == nil)))
            && !((operation == .convert || operation == .smallest) && pending.formats.isEmpty)
            && !(operation == .transform && pending.transform.isIdentity)
    }

    private func startProcessing() {
        if operation == .recognize {
            recognition.start(urls: store.inputs, service: service)
        } else if usesEditor {
            store.startEdited(service: service)
        } else if operation == .extract {
            store.startExtraction(service: service, mode: pending.extractionMode)
        } else {
            store.start(service: service, options: options)
        }
    }

    private func results(_ batch: ImageProcessingBatch) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            if !batch.items.isEmpty {
                ViewThatFits(in: .horizontal) {
                    HStack {
                        exportButtons(batch.items)
                    }
                    VStack(alignment: .leading) {
                        exportButtons(batch.items)
                    }
                }
                .buttonStyle(SettingsTintedButtonStyle())
                .disabled(store.isProcessing)
                ForEach(batch.items) { item in
                    resultItem(item)
                }
            }
            ForEach(Array(batch.failures.enumerated()), id: \.offset) { _, failure in
                Text(failureDescription(failure))
                    .font(.system(size: 11)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    @ViewBuilder
    private func exportButtons(_ items: [ImageProcessedItem]) -> some View {
        Button(AppLocalization.text("导出全部")) { export(items, smallestOnly: false) }
        Button(AppLocalization.text("导出最小结果")) { export(items, smallestOnly: true) }
        Button(AppLocalization.text("导出 ZIP")) { exportZIP(items) }
    }

    private func resultItem(_ item: ImageProcessedItem) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(item.inputURL.lastPathComponent).font(.system(size: 12, weight: .medium)).lineLimit(2)
            ForEach(item.outputs) { output in outputRow(output, item: item) }
        }
        .padding(12)
        .background(Color.primary.opacity(0.025), in: RoundedRectangle(cornerRadius: 10))
    }

    private func outputRow(_ output: ImageProcessedOutput, item: ImageProcessedItem) -> some View {
        HStack(spacing: 8) {
            Text(output.format.displayName)
            Text("\(bytes(item.summary.fileSize)) → \(bytes(output.summary.fileSize))").foregroundStyle(.secondary)
            if output.url == item.smallest?.url {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.zislaSuccess)
                    .accessibilityLabel(AppLocalization.text("最小结果"))
            }
            Spacer()
            Button(AppLocalization.text("对比")) {
                comparisonItem = ImageProcessedItem(inputURL: item.inputURL, sourceURL: item.sourceURL, summary: item.summary, outputs: [output])
            }
            Button(AppLocalization.text("导出")) { exportSingle(output, item: item) }
        }
        .font(.system(size: 11))
        .disabled(store.isProcessing)
    }

    private func failureDescription(_ failure: ImageProcessingFailure) -> String {
        let format = failure.format.map { " · " + $0.displayName } ?? ""
        return "\(failure.inputURL.lastPathComponent)\(format): \(failure.message)"
    }

    private func chooseInputs(folders: Bool) {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = folders
        panel.canChooseFiles = !folders
        if !folders { panel.allowedContentTypes = ImageProcessingService.supportedExtensions.compactMap { UTType(filenameExtension: $0) } }
        WindowPlacement.prepareModal(panel, on: WindowPlacement.screenUnderMouse())
        if panel.runModal() == .OK { store.addInputs(panel.urls) }
    }

    private func export(_ items: [ImageProcessedItem], smallestOnly: Bool) {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.directoryURL = saveLocations[.imageTools]
        WindowPlacement.prepareModal(panel, on: WindowPlacement.screenUnderMouse())
        guard panel.runModal() == .OK, let directory = panel.url else { return }
        store.exportImages(items, to: directory, smallestOnly: smallestOnly)
    }

    private func exportSingle(_ output: ImageProcessedOutput, item: ImageProcessedItem) {
        let panel = NSSavePanel()
        panel.allowedContentTypes = UTType(filenameExtension: output.format.fileExtension).map { [$0] } ?? []
        panel.nameFieldStringValue = item.inputURL.deletingPathExtension().lastPathComponent + "-" + output.format.fileExtension + "." + output.format.fileExtension
        panel.directoryURL = saveLocations[.imageTools]
        WindowPlacement.prepareModal(panel, on: WindowPlacement.screenUnderMouse())
        guard panel.runModal() == .OK, let destination = panel.url else { return }
        do {
            guard !FileManager.default.fileExists(atPath: destination.path) else { throw ImageProcessingError.outputAlreadyExists(destination) }
            try FileManager.default.copyItem(at: output.url, to: destination)
            store.message = AppLocalization.text("已保存 %@", destination.lastPathComponent)
        } catch { store.message = error.localizedDescription }
    }

    private func exportZIP(_ items: [ImageProcessedItem]) {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.zip]
        panel.nameFieldStringValue = "images.zip"
        panel.directoryURL = saveLocations[.imageTools]
        WindowPlacement.prepareModal(panel, on: WindowPlacement.screenUnderMouse())
        guard panel.runModal() == .OK, let destination = panel.url else { return }
        store.exportZIP(items, to: destination)
    }

    private func bytes(_ size: Int64) -> String { ByteCountFormatter.string(fromByteCount: size, countStyle: .file) }
}

struct ImageComparisonZoom: Equatable {
    static let range = 0.5...4.0
    private(set) var scale = 1.0

    mutating func setScale(_ value: Double) {
        scale = min(max(value, Self.range.lowerBound), Self.range.upperBound)
    }

    mutating func zoomIn() { setScale(scale + 0.25) }
    mutating func zoomOut() { setScale(scale - 0.25) }
    mutating func reset() { scale = 1 }

    func imageSize(in viewport: CGSize) -> CGSize {
        CGSize(width: viewport.width * scale, height: viewport.height * scale)
    }
}

private struct ImageComparisonView: View {
    let item: ImageProcessedItem
    let service: ImageProcessingService
    @State private var original: NSImage?
    @State private var processed: NSImage?
    @State private var fraction = 0.5
    @State private var zoom = ImageComparisonZoom()
    @State private var gestureZoom = 1.0
    @State private var error: String?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.layoutDirection) private var layoutDirection

    var body: some View {
        VStack(spacing: 16) {
            Text(item.inputURL.lastPathComponent).font(.headline).lineLimit(2)
            if let original, let processed {
                GeometryReader { geometry in
                    let imageSize = zoom.imageSize(in: geometry.size)
                    let canvasSize = CGSize(width: max(geometry.size.width, imageSize.width),
                                            height: max(geometry.size.height, imageSize.height))
                    ScrollView([.horizontal, .vertical]) {
                        ZStack {
                            ZStack(alignment: .leading) {
                                image(original, size: imageSize)
                                image(processed, size: imageSize).mask(alignment: .leading) {
                                    Rectangle().frame(width: imageSize.width * fraction)
                                }
                                Rectangle().fill(Color.accentColor).frame(width: 2, height: imageSize.height)
                                    .offset(x: imageSize.width * fraction * (layoutDirection == .rightToLeft ? -1 : 1))
                            }
                            .frame(width: imageSize.width, height: imageSize.height)
                        }
                        .frame(width: canvasSize.width, height: canvasSize.height)
                    }
                    .frame(width: geometry.size.width, height: geometry.size.height)
                    .gesture(MagnificationGesture()
                        .onChanged { value in zoom.setScale(gestureZoom * value) }
                        .onEnded { _ in gestureZoom = zoom.scale })
                }
                .frame(height: 320)
                HStack { AppLocalizedText("处理后"); Spacer(); AppLocalizedText("原图") }
                Slider(value: $fraction, in: 0...1).accessibilityLabel(AppLocalization.text("图片对比"))
                HStack(spacing: 8) {
                    IconButton(symbol: "minus.magnifyingglass", help: AppLocalization.text("缩小"), size: .compact) {
                        zoom.zoomOut()
                        gestureZoom = zoom.scale
                    }
                    .disabled(zoom.scale <= ImageComparisonZoom.range.lowerBound)
                    Slider(value: Binding(get: { zoom.scale }, set: { zoom.setScale($0) }),
                           in: ImageComparisonZoom.range, step: 0.05)
                        .accessibilityLabel(AppLocalization.text("缩放倍率"))
                        .onChange(of: zoom.scale) { _, value in gestureZoom = value }
                    Text("\(Int(zoom.scale * 100))%")
                        .monospacedDigit().frame(width: 42, alignment: .trailing)
                    IconButton(symbol: "plus.magnifyingglass", help: AppLocalization.text("放大"), size: .compact) {
                        zoom.zoomIn()
                        gestureZoom = zoom.scale
                    }
                    .disabled(zoom.scale >= ImageComparisonZoom.range.upperBound)
                    Button(AppLocalization.text("重置")) {
                        zoom.reset()
                        gestureZoom = 1
                    }
                    .buttonStyle(SettingsTintedButtonStyle())
                }
            } else if let error {
                Text(error).foregroundStyle(.secondary)
            } else { ProgressView() }
            Button(AppLocalization.text("完成")) { dismiss() }.keyboardShortcut(.defaultAction)
        }
        .padding(24)
        .frame(width: 600)
        .task {
            do {
                guard let original = NSImage(data: try await service.preview(item.sourceURL)),
                      let processed = NSImage(data: try await service.preview(item.outputs[0].url)) else {
                    throw ImageProcessingError.invalidOutput
                }
                self.original = original
                self.processed = processed
            } catch { self.error = error.localizedDescription }
        }
    }

    private func image(_ image: NSImage, size: CGSize) -> some View {
        Image(nsImage: image).resizable().scaledToFit().frame(width: size.width, height: size.height)
    }
}
