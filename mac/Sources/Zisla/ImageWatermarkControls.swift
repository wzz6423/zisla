import AppKit
import SwiftUI
import UniformTypeIdentifiers
import ZislaCore
import ZislaKit

struct ImageWatermarkControls: View {
    enum ContentType { case text, image }

    final class Draft: ObservableObject {
        @Published var type: ContentType
        @Published var text: String
        @Published var imageURL: URL?

        init(content: ImageWatermarkContent) {
            switch content {
            case let .text(value):
                type = .text
                text = value
                imageURL = nil
            case let .image(url):
                type = .image
                text = ""
                imageURL = url
            }
        }
    }

    @Binding var options: ImageWatermarkOptions
    @StateObject private var draft: Draft
    let imageContentTypes: [UTType]

    init(options: Binding<ImageWatermarkOptions>, draft: Draft? = nil,
         imageContentTypes: [UTType] = ImageProcessingService.supportedExtensions.sorted().compactMap { UTType(filenameExtension: $0) }) {
        _options = options
        _draft = StateObject(wrappedValue: draft ?? Draft(content: options.wrappedValue.content))
        self.imageContentTypes = imageContentTypes
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            IslandOutlinedPicker(
                selection: $draft.type, options: [.text, .image],
                title: { $0 == .text ? "文字水印" : "图片水印" },
                selectionID: "watermark-content-type", fontSize: 12,
                keepsIntrinsicWidth: false
            )
            if draft.type == .text {
                TextField(AppLocalization.text("水印文字"), text: Binding(get: { draft.text }, set: {
                    draft.text = $0
                    options.content = .text($0)
                }), axis: .vertical)
                    .textFieldStyle(SettingsGlassTextFieldStyle())
                    .lineLimit(1...3)
                HStack {
                    AppLocalizedText("文字颜色")
                    TextField("#FFFFFF", text: $options.color).textFieldStyle(SettingsGlassTextFieldStyle())
                        .accessibilityLabel(AppLocalization.text("文字颜色"))
                }
            } else {
                HStack(spacing: 8) {
                    Button(AppLocalization.text(draft.imageURL == nil ? "选择水印图片" : "更换水印图片")) { chooseImage() }
                        .buttonStyle(SettingsTintedButtonStyle())
                    Text(draft.imageURL?.lastPathComponent ?? AppLocalization.text("未选择"))
                        .foregroundStyle(.secondary).lineLimit(2)
                }
            }
            IslandOutlinedPicker(
                selection: $options.layout, options: ImageWatermarkLayout.allCases,
                title: { $0.title },
                selectionID: "watermark-layout", fontSize: 12,
                keepsIntrinsicWidth: false
            )
            if options.layout == .single {
                Picker(AppLocalization.text("水印位置"), selection: $options.position) {
                    ForEach(ImageWatermarkPosition.allCases) { position in AppLocalizedText(position.title).tag(position) }
                }
                .settingsGlassMenuPicker()
            }
            VStack(alignment: .leading, spacing: 4) {
                HStack { AppLocalizedText("大小"); Spacer(); Text(options.scale, format: .percent.precision(.fractionLength(0))) }
                Slider(value: $options.scale, in: 0.01...1, step: 0.01).accessibilityLabel(AppLocalization.text("大小"))
            }
            VStack(alignment: .leading, spacing: 4) {
                HStack { AppLocalizedText("透明度"); Spacer(); Text(options.opacity, format: .percent.precision(.fractionLength(0))) }
                Slider(value: $options.opacity, in: 0...1, step: 0.01).accessibilityLabel(AppLocalization.text("透明度"))
            }
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    AppLocalizedText("旋转角度")
                    Spacer()
                    Text(Measurement(value: options.rotationDegrees, unit: UnitAngle.degrees),
                         format: .measurement(width: .narrow, usage: .asProvided, numberFormatStyle: .number.precision(.fractionLength(0))))
                }
                Slider(value: $options.rotationDegrees, in: -180...180, step: 1).accessibilityLabel(AppLocalization.text("旋转角度"))
            }
            if options.layout == .tiled {
                VStack(alignment: .leading, spacing: 4) {
                    HStack { AppLocalizedText("水印间距"); Spacer(); Text(options.spacing, format: .percent.precision(.fractionLength(0))) }
                    Slider(value: $options.spacing, in: 0...1, step: 0.01).accessibilityLabel(AppLocalization.text("水印间距"))
                }
            }
        }
        .onChange(of: draft.type) { _, type in
            options.content = type == .text ? .text(draft.text) : draft.imageURL.map(ImageWatermarkContent.image) ?? .text("")
        }
    }

    private func chooseImage() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = imageContentTypes
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        WindowPlacement.prepareModal(panel)
        guard panel.runModal() == .OK, let url = panel.url else { return }
        draft.imageURL = url
        options.content = .image(url)
    }
}
