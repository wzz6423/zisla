import AppKit
import SwiftUI
import UniformTypeIdentifiers
import ZislaCore
import ZislaKit

enum ScreenshotBeautifierCanvasMath {
    struct PreviewFrame {
        let layout: ScreenshotBeautifierRenderer.Layout
        let frameGeometry: ScreenshotCanvasGeometry
        let imageGeometry: ScreenshotCanvasGeometry
        let frameRect: CGRect
        let cardRect: CGRect
        let imageRect: CGRect
    }

    static func previewFrame(
        for image: NSImage,
        style: ScreenshotBeautifierStyle,
        in canvasBounds: CGRect,
        frozenAt resizeStartRect: CGRect?,
        zoom: CGFloat,
        offset: CGSize
    ) -> PreviewFrame? {
        let pixels = image.cgImage(forProposedRect: nil, context: nil, hints: nil)
        let pixelWidth = pixels?.width ?? max(1, Int(image.size.width.rounded()))
        let pixelHeight = pixels?.height ?? max(1, Int(image.size.height.rounded()))
        guard let layout = ScreenshotBeautifierRenderer.layout(
            imageSize: image.size,
            pixelWidth: pixelWidth,
            pixelHeight: pixelHeight,
            style: style
        ) else { return nil }

        let frameGeometry = ScreenshotCanvasGeometry.fitting(
            imageSize: layout.canvasSize,
            in: canvasBounds,
            frozenAt: resizeStartRect,
            zoom: zoom,
            offset: offset
        )
        let scale = frameGeometry.scale
        let swiftUICard = layout.swiftUICardRect
        let swiftUIImage = layout.swiftUIImageRect
        let frameRect = CGRect(
            origin: frameGeometry.origin,
            size: CGSize(width: layout.canvasSize.width * scale, height: layout.canvasSize.height * scale)
        )
        let cardRect = CGRect(
            x: frameGeometry.origin.x + swiftUICard.minX * scale,
            y: frameGeometry.origin.y + swiftUICard.minY * scale,
            width: swiftUICard.width * scale,
            height: swiftUICard.height * scale
        )
        let imageOrigin = CGPoint(
            x: frameGeometry.origin.x + swiftUIImage.minX * scale,
            y: frameGeometry.origin.y + swiftUIImage.minY * scale
        )
        let imageGeometry = ScreenshotCanvasGeometry(
            canvasSize: canvasBounds.size,
            imageSize: image.size,
            scale: scale,
            origin: imageOrigin,
            offset: frameGeometry.offset
        )
        let imageRect = CGRect(
            origin: imageOrigin,
            size: CGSize(width: image.size.width * scale, height: image.size.height * scale)
        )
        return PreviewFrame(
            layout: layout,
            frameGeometry: frameGeometry,
            imageGeometry: imageGeometry,
            frameRect: frameRect,
            cardRect: cardRect,
            imageRect: imageRect
        )
    }
}

struct ScreenshotBeautifierBackdropPreview: View {
    let preview: ScreenshotBeautifierCanvasMath.PreviewFrame
    let style: ScreenshotBeautifierStyle
    let backdropImage: NSImage?

    var body: some View {
        let sanitized = style.sanitized()
        let scale = preview.frameGeometry.scale
        let cornerRadius = min(
            sanitized.cornerRadius,
            min(preview.layout.cardRect.width, preview.layout.cardRect.height) / 2
        ) * scale
        let intensity = CGFloat(sanitized.shadowIntensity)

        ZStack(alignment: .topLeading) {
            backdropFill(sanitized.backdrop)
                .frame(width: preview.frameRect.width, height: preview.frameRect.height)
                .clipped()
                .position(x: preview.frameRect.midX, y: preview.frameRect.midY)

            if intensity > 0 {
                let shadowBlur = (12 + 48 * intensity) * scale
                let shadowOffsetY = (6 + 18 * intensity) * scale
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(Color.black.opacity(0.001))
                    .frame(width: preview.cardRect.width, height: preview.cardRect.height)
                    .shadow(
                        color: .black.opacity(Double(0.12 + 0.42 * intensity)),
                        radius: shadowBlur / 2,
                        x: 0,
                        y: shadowOffsetY
                    )
                    .position(x: preview.cardRect.midX, y: preview.cardRect.midY)
            }

            if sanitized.showsWindowChrome {
                let chromeHeight = ScreenshotBeautifierStyle.windowChromeHeight * scale
                chromeBar(style: sanitized.windowChromeStyle, scale: scale)
                    .frame(width: preview.cardRect.width, height: chromeHeight)
                    .position(x: preview.cardRect.midX, y: preview.cardRect.minY + chromeHeight / 2)
                    .mask {
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .frame(width: preview.cardRect.width, height: preview.cardRect.height)
                            .position(x: preview.cardRect.midX, y: preview.cardRect.midY)
                    }
            }
        }
        .allowsHitTesting(false)
    }

    @ViewBuilder
    private func backdropFill(_ backdrop: ScreenshotBeautifierBackdrop) -> some View {
        switch backdrop {
        case .gradient(let preset):
            gradientFill(preset)
        case .solid(let rgb):
            let clamped = rgb.clamped()
            Color(red: clamped.red, green: clamped.green, blue: clamped.blue)
        case .image:
            if let backdropImage {
                Image(nsImage: backdropImage)
                    .resizable()
                    .scaledToFill()
            } else {
                gradientFill(.aurora)
            }
        }
    }

    private func gradientFill(_ preset: ScreenshotBeautifierGradientPreset) -> LinearGradient {
        LinearGradient(
            stops: preset.stops.map {
                Gradient.Stop(
                    color: Color(red: $0.color.red, green: $0.color.green, blue: $0.color.blue),
                    location: $0.location
                )
            },
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    private func chromeBar(style: ScreenshotBeautifierWindowChromeStyle, scale: CGFloat) -> some View {
        let background = style == .dark
            ? Color(red: 0.169, green: 0.169, blue: 0.180)
            : Color(red: 0.953, green: 0.953, blue: 0.961)
        let divider = style == .dark ? Color.white.opacity(0.10) : Color.black.opacity(0.08)
        let dotSize = max(2, 12 * scale)
        let dotSpacing = 8 * scale
        let leadingPadding = 14 * scale
        return ZStack(alignment: .bottom) {
            background
                .overlay(alignment: .leading) {
                    HStack(spacing: dotSpacing) {
                        trafficLight(red: 1.0, green: 0.373, blue: 0.341, size: dotSize)
                        trafficLight(red: 0.996, green: 0.737, blue: 0.180, size: dotSize)
                        trafficLight(red: 0.157, green: 0.784, blue: 0.251, size: dotSize)
                    }
                    .padding(.leading, leadingPadding)
                }
            divider.frame(height: max(0.5, 0.5 * scale))
        }
    }

    private func trafficLight(red: Double, green: Double, blue: Double, size: CGFloat) -> some View {
        Circle()
            .fill(Color(red: red, green: green, blue: blue))
            .overlay(Circle().stroke(Color.black.opacity(0.14), lineWidth: 0.5))
            .frame(width: size, height: size)
    }
}

struct ScreenshotBeautifierInsetBorderOverlay: View {
    let preview: ScreenshotBeautifierCanvasMath.PreviewFrame
    let style: ScreenshotBeautifierStyle

    var body: some View {
        let sanitized = style.sanitized()
        if sanitized.insetBorder {
            let scale = preview.frameGeometry.scale
            let cornerRadius = min(
                sanitized.cornerRadius,
                min(preview.layout.cardRect.width, preview.layout.cardRect.height) / 2
            ) * scale
            let ringAlpha: Double = sanitized.showsWindowChrome && sanitized.windowChromeStyle == .dark ? 0.20 : 0.42
            RoundedRectangle(cornerRadius: max(0, cornerRadius - 0.5 * scale), style: .continuous)
                .stroke(Color.white.opacity(ringAlpha), lineWidth: max(0.5, scale))
                .frame(width: max(0, preview.cardRect.width - scale), height: max(0, preview.cardRect.height - scale))
                .position(x: preview.cardRect.midX, y: preview.cardRect.midY)
                .allowsHitTesting(false)
        }
    }
}

struct ScreenshotBeautifierPopoverView: View {
    @ObservedObject var model: ScreenshotEditorModel

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    private static let solidPresets: [ScreenshotBeautifierRGB] = [
        ScreenshotBeautifierRGB(red: 0.96, green: 0.96, blue: 0.97),
        ScreenshotBeautifierRGB(red: 0.11, green: 0.11, blue: 0.12),
        ScreenshotBeautifierRGB(red: 0.23, green: 0.43, blue: 0.94),
        ScreenshotBeautifierRGB(red: 0.06, green: 0.73, blue: 0.51),
        ScreenshotBeautifierRGB(red: 0.96, green: 0.62, blue: 0.04),
    ]

    var body: some View {
        let style = model.beautifierStyle
        let pixels = model.image.cgImage(forProposedRect: nil, context: nil, hints: nil)
        let layout = ScreenshotBeautifierRenderer.layout(
            imageSize: model.image.size,
            pixelWidth: pixels?.width ?? max(1, Int(model.image.size.width.rounded())),
            pixelHeight: pixels?.height ?? max(1, Int(model.image.size.height.rounded())),
            style: style
        )

        VStack(alignment: .leading, spacing: 12) {
            HStack {
                AppLocalizedText("美化")
                    .font(.system(size: 13, weight: .semibold))
                Spacer()
                Toggle(isOn: Binding(
                    get: { style.isEnabled },
                    set: { enabled in
                        var next = model.beautifierStyle
                        next.isEnabled = enabled
                        updateStyle(next)
                    }
                )) {
                    EmptyView()
                }
                .toggleStyle(.switch)
                .controlSize(.small)
                .labelsHidden()
                .accessibilityLabel(AppLocalization.text("美化"))
                .accessibilityValue(AppLocalization.text(style.isEnabled ? "已开启" : "已关闭"))
            }

            Divider()

            VStack(alignment: .leading, spacing: 8) {
                AppLocalizedText("背景")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)

                HStack(spacing: 8) {
                    ForEach(ScreenshotBeautifierGradientPreset.allCases) { preset in
                        gradientSwatch(preset, isSelected: style.backdrop == .gradient(preset))
                    }
                }

                HStack(spacing: 8) {
                    ForEach(Self.solidPresets.indices, id: \.self) { index in
                        let rgb = Self.solidPresets[index]
                        solidSwatch(rgb, isSelected: style.backdrop == .solid(rgb))
                    }
                    ColorPicker(
                        AppLocalization.text("纯色"),
                        selection: Binding(
                            get: {
                                if case .solid(let rgb) = model.beautifierStyle.backdrop {
                                    return Color(red: rgb.red, green: rgb.green, blue: rgb.blue)
                                }
                                return Color(red: 0.23, green: 0.43, blue: 0.94)
                            },
                            set: { color in
                                guard let sRGB = NSColor(color).usingColorSpace(.sRGB) else { return }
                                var next = model.beautifierStyle
                                next.isEnabled = true
                                next.backdrop = .solid(ScreenshotBeautifierRGB(
                                    red: Double(sRGB.redComponent),
                                    green: Double(sRGB.greenComponent),
                                    blue: Double(sRGB.blueComponent)
                                ))
                                model.setBeautifierStyle(next)
                            }
                        ),
                        supportsOpacity: false
                    )
                    .labelsHidden()
                    .accessibilityLabel(AppLocalization.text("纯色"))
                }

                HStack(spacing: 8) {
                    Button {
                        chooseCustomBackdrop()
                    } label: {
                        Label(AppLocalization.text("选择图片"), systemImage: "photo")
                            .font(.system(size: 11, weight: .medium))
                            .frame(maxWidth: .infinity)
                    }
                    .controlSize(.small)

                    Button {
                        applyDesktopWallpaper()
                    } label: {
                        Label(AppLocalization.text("桌面壁纸"), systemImage: "desktopcomputer")
                            .font(.system(size: 11, weight: .medium))
                            .frame(maxWidth: .infinity)
                    }
                    .controlSize(.small)
                }
            }

            Divider()

            VStack(alignment: .leading, spacing: 6) {
                AppLocalizedText("比例")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                HStack(spacing: 4) {
                    ForEach(ScreenshotBeautifierAspectRatio.allCases) { ratio in
                        let isSelected = style.aspectRatio == ratio
                        Button {
                            var next = model.beautifierStyle
                            next.isEnabled = true
                            next.aspectRatio = ratio
                            updateStyle(next)
                        } label: {
                            Group {
                                if ratio == .auto {
                                    AppLocalizedText("自动")
                                } else {
                                    Text(ratio.rawValue)
                                }
                            }
                            .font(.system(size: 11, weight: .medium))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                            .frame(maxWidth: .infinity, minHeight: 22)
                            .background(
                                isSelected ? Color.accentColor.opacity(reduceTransparency ? 1 : 0.20) : Color.primary.opacity(0.05),
                                in: RoundedRectangle(cornerRadius: 5, style: .continuous)
                            )
                            .foregroundStyle(isSelected && reduceTransparency ? Color.white : Color.primary)
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(isSelected ? .isSelected : [])
                    }
                }
            }

            VStack(spacing: 8) {
                sliderRow(
                    titleKey: "边距",
                    value: Binding(
                        get: { model.beautifierStyle.padding },
                        set: { value in
                            var next = model.beautifierStyle
                            next.isEnabled = true
                            next.padding = value
                            model.setBeautifierStyle(next)
                        }
                    ),
                    range: ScreenshotBeautifierStyle.paddingRange,
                    readout: "\(Int(style.padding.rounded()))"
                )
                sliderRow(
                    titleKey: "圆角",
                    value: Binding(
                        get: { model.beautifierStyle.cornerRadius },
                        set: { value in
                            var next = model.beautifierStyle
                            next.isEnabled = true
                            next.cornerRadius = value
                            model.setBeautifierStyle(next)
                        }
                    ),
                    range: ScreenshotBeautifierStyle.cornerRadiusRange,
                    readout: "\(Int(style.cornerRadius.rounded()))"
                )
                sliderRow(
                    titleKey: "阴影",
                    value: Binding(
                        get: { CGFloat(model.beautifierStyle.shadowIntensity) },
                        set: { value in
                            var next = model.beautifierStyle
                            next.isEnabled = true
                            next.shadowIntensity = Double(value)
                            model.setBeautifierStyle(next)
                        }
                    ),
                    range: CGFloat(ScreenshotBeautifierStyle.shadowRange.lowerBound)...CGFloat(ScreenshotBeautifierStyle.shadowRange.upperBound),
                    readout: "\(Int((style.shadowIntensity * 100).rounded()))%"
                )
            }

            Divider()

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    AppLocalizedText("窗口标题栏")
                        .font(.system(size: 11, weight: .medium))
                    Spacer()
                    Toggle(isOn: Binding(
                        get: { style.showsWindowChrome },
                        set: { enabled in
                            var next = model.beautifierStyle
                            next.isEnabled = true
                            next.showsWindowChrome = enabled
                            updateStyle(next)
                        }
                    )) {
                        EmptyView()
                    }
                    .toggleStyle(.switch)
                    .controlSize(.small)
                    .labelsHidden()
                    .accessibilityLabel(AppLocalization.text("窗口标题栏"))
                }

                if style.showsWindowChrome {
                    Picker(
                        AppLocalization.text("窗口标题栏"),
                        selection: Binding(
                            get: { style.windowChromeStyle },
                            set: { chromeStyle in
                                var next = model.beautifierStyle
                                next.isEnabled = true
                                next.windowChromeStyle = chromeStyle
                                updateStyle(next)
                            }
                        )
                    ) {
                        ForEach(ScreenshotBeautifierWindowChromeStyle.allCases) { chromeStyle in
                            AppLocalizedText(chromeStyle.titleKey).tag(chromeStyle)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                }

                HStack {
                    AppLocalizedText("内描边")
                        .font(.system(size: 11, weight: .medium))
                    Spacer()
                    Toggle(isOn: Binding(
                        get: { style.insetBorder },
                        set: { enabled in
                            var next = model.beautifierStyle
                            next.isEnabled = true
                            next.insetBorder = enabled
                            updateStyle(next)
                        }
                    )) {
                        EmptyView()
                    }
                    .toggleStyle(.switch)
                    .controlSize(.small)
                    .labelsHidden()
                    .accessibilityLabel(AppLocalization.text("内描边"))
                }
            }

            Divider()

            HStack {
                if let layout {
                    AppLocalizedFormatText("输出尺寸 %ld × %ld", layout.outputPixelWidth, layout.outputPixelHeight)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button(AppLocalization.text("重置")) {
                    updateStyle(.default)
                }
                .controlSize(.small)
                .disabled(style == .default)
            }
        }
        .padding(14)
        .frame(width: 304)
        .background(reduceTransparency ? AnyShapeStyle(Color(nsColor: .windowBackgroundColor)) : AnyShapeStyle(.regularMaterial))
        .onDisappear { model.endBeautifierAdjustment() }
    }

    private func gradientSwatch(_ preset: ScreenshotBeautifierGradientPreset, isSelected: Bool) -> some View {
        Button {
            var next = model.beautifierStyle
            next.isEnabled = true
            next.backdrop = .gradient(preset)
            updateStyle(next)
        } label: {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(LinearGradient(
                    stops: preset.stops.map {
                        Gradient.Stop(
                            color: Color(red: $0.color.red, green: $0.color.green, blue: $0.color.blue),
                            location: $0.location
                        )
                    },
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ))
                .frame(width: 34, height: 24)
                .overlay {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .strokeBorder(isSelected ? Color.accentColor : Color.primary.opacity(0.18), lineWidth: isSelected ? 2 : 0.75)
                }
                .overlay {
                    if isSelected {
                        Image(systemName: "checkmark")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(preset == .porcelain ? Color.black : Color.white)
                    }
                }
        }
        .buttonStyle(.plain)
        .help(AppLocalization.text(preset.titleKey))
        .accessibilityLabel(AppLocalization.text(preset.titleKey))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func solidSwatch(_ rgb: ScreenshotBeautifierRGB, isSelected: Bool) -> some View {
        Button {
            var next = model.beautifierStyle
            next.isEnabled = true
            next.backdrop = .solid(rgb)
            updateStyle(next)
        } label: {
            Circle()
                .fill(Color(red: rgb.red, green: rgb.green, blue: rgb.blue))
                .frame(width: 20, height: 20)
                .overlay {
                    Circle().strokeBorder(
                        isSelected ? Color.accentColor : Color.primary.opacity(0.22),
                        lineWidth: isSelected ? 2 : 0.75
                    )
                }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(AppLocalization.text("纯色"))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func sliderRow(
        titleKey: String,
        value: Binding<CGFloat>,
        range: ClosedRange<CGFloat>,
        readout: String
    ) -> some View {
        HStack(spacing: 8) {
            AppLocalizedText(titleKey)
                .font(.system(size: 11, weight: .medium))
                .frame(minWidth: 48, alignment: .leading)
                .fixedSize(horizontal: true, vertical: false)
            Slider(
                value: value,
                in: range,
                onEditingChanged: { isEditing in
                    if isEditing { model.beginBeautifierAdjustment() }
                    else { model.endBeautifierAdjustment() }
                }
            )
            .accessibilityLabel(AppLocalization.text(titleKey))
            Text(readout)
                .font(.system(size: 11, design: .monospaced))
                .frame(minWidth: 34, alignment: .trailing)
        }
    }

    private func updateStyle(_ style: ScreenshotBeautifierStyle, preloadedBackdrop: CGImage? = nil) {
        if reduceMotion {
            model.setBeautifierStyle(style, preloadedBackdrop: preloadedBackdrop)
        } else {
            withAnimation(ZislaMotion.selection) {
                model.setBeautifierStyle(style, preloadedBackdrop: preloadedBackdrop)
            }
        }
    }

    private func chooseCustomBackdrop() {
        let panel = NSOpenPanel()
        panel.title = AppLocalization.text("选择背景图片")
        panel.allowedContentTypes = [.image]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.resolvesAliases = false
        ScreenshotDialogPresentation.present(panel) { response in
            guard response == .OK, let url = panel.url else { return }
            Task { @MainActor in
                applyBackdropURL(url, failureKey: "背景图片无效或不受支持，已回退默认背景")
            }
        }
    }

    private func applyDesktopWallpaper() {
        guard let url = NSScreen.main.flatMap({ NSWorkspace.shared.desktopImageURL(for: $0) }) else {
            model.statusMessage = AppLocalization.text("无法读取桌面壁纸")
            return
        }
        applyBackdropURL(url, failureKey: "无法读取桌面壁纸")
    }

    private func applyBackdropURL(_ url: URL, failureKey: String) {
        guard case .success(let image) = ScreenshotBeautifierRenderer.validateAndLoadBackdrop(at: url.path) else {
            model.statusMessage = AppLocalization.text(failureKey)
            return
        }
        var next = model.beautifierStyle
        next.isEnabled = true
        next.backdrop = .image(path: url.path)
        updateStyle(next, preloadedBackdrop: image)
    }
}
