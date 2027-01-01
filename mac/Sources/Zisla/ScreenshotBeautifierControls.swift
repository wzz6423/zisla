import AppKit
import SwiftUI
import ZislaCore
import ZislaKit

enum ScreenshotBeautifierCanvasMath {
    static let maxPreviewPixelDimension: CGFloat = 2_400

    struct PreviewFrame {
        let layout: ScreenshotBeautifierRenderer.Layout
        let frameGeometry: ScreenshotCanvasGeometry
        let imageGeometry: ScreenshotCanvasGeometry
        let frameRect: CGRect
        let screenViewportRect: CGRect
        let imageRect: CGRect
    }

    static func previewPixelSize(
        frameRect: CGRect,
        backingScale: CGFloat = 2
    ) -> (width: Int, height: Int) {
        let scale = max(1, backingScale)
        let targetWidth = max(1, frameRect.width * scale)
        let targetHeight = max(1, frameRect.height * scale)
        let capScale = min(1, maxPreviewPixelDimension / max(targetWidth, targetHeight))
        return (
            max(1, Int((targetWidth * capScale).rounded())),
            max(1, Int((targetHeight * capScale).rounded()))
        )
    }

    static func activeOutputPixelSize(
        imageSize: CGSize,
        pixelWidth: Int,
        pixelHeight: Int,
        style: ScreenshotBeautifierStyle
    ) -> (width: Int, height: Int)? {
        guard pixelWidth > 0, pixelHeight > 0 else { return nil }
        guard style.isEnabled else {
            return (pixelWidth, pixelHeight)
        }
        guard let layout = ScreenshotBeautifierRenderer.layout(
            imageSize: imageSize,
            pixelWidth: pixelWidth,
            pixelHeight: pixelHeight,
            style: style
        ) else { return nil }
        return (layout.outputPixelWidth, layout.outputPixelHeight)
    }

    static func previewFrame(
        imageSize: CGSize,
        pixelWidth: Int,
        pixelHeight: Int,
        style: ScreenshotBeautifierStyle,
        in canvasBounds: CGRect,
        frozenAt resizeStartRect: CGRect?,
        zoom: CGFloat,
        offset: CGSize
    ) -> PreviewFrame? {
        guard let layout = ScreenshotBeautifierRenderer.layout(
            imageSize: imageSize,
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
        let swiftUIImage = layout.swiftUIImageRect
        let swiftUIViewport = layout.swiftUIScreenViewportRect
        let frameRect = CGRect(
            origin: frameGeometry.origin,
            size: CGSize(width: layout.canvasSize.width * scale, height: layout.canvasSize.height * scale)
        )
        let screenViewportRect = CGRect(
            x: frameGeometry.origin.x + swiftUIViewport.minX * scale,
            y: frameGeometry.origin.y + swiftUIViewport.minY * scale,
            width: swiftUIViewport.width * scale,
            height: swiftUIViewport.height * scale
        )
        let imageOrigin = CGPoint(
            x: frameGeometry.origin.x + swiftUIImage.minX * scale,
            y: frameGeometry.origin.y + swiftUIImage.minY * scale
        )
        let imageGeometry = ScreenshotCanvasGeometry(
            canvasSize: canvasBounds.size,
            imageSize: imageSize,
            scale: scale,
            origin: imageOrigin,
            offset: frameGeometry.offset
        )
        let imageRect = CGRect(
            origin: imageOrigin,
            size: CGSize(width: imageSize.width * scale, height: imageSize.height * scale)
        )
        return PreviewFrame(
            layout: layout,
            frameGeometry: frameGeometry,
            imageGeometry: imageGeometry,
            frameRect: frameRect,
            screenViewportRect: screenViewportRect,
            imageRect: imageRect
        )
    }
}

struct ScreenshotBeautifierDeviceLayerView: View, Equatable {
    enum Layer: Equatable {
        case backdropAndChassis
        case screenForegroundOverlay
    }

    let layer: Layer
    let layout: ScreenshotBeautifierRenderer.Layout
    let style: ScreenshotBeautifierStyle
    let frameRect: CGRect
    let backingScale: CGFloat

    var body: some View {
        let pixelSize = ScreenshotBeautifierCanvasMath.previewPixelSize(
            frameRect: frameRect,
            backingScale: backingScale
        )
        let cgImage: CGImage? = switch layer {
        case .backdropAndChassis:
            ScreenshotBeautifierRenderer.renderBackdropAndChassisImage(
                layout: layout,
                style: style,
                pixelSize: pixelSize
            )
        case .screenForegroundOverlay:
            ScreenshotBeautifierRenderer.renderScreenForegroundOverlayImage(
                layout: layout,
                style: style,
                pixelSize: pixelSize
            )
        }

        Group {
            if let cgImage {
                Image(decorative: cgImage, scale: 1)
                    .resizable()
                    .interpolation(.high)
            } else {
                Color.clear
            }
        }
        .frame(width: frameRect.width, height: frameRect.height)
        .position(x: frameRect.midX, y: frameRect.midY)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private enum BackdropMode: String, CaseIterable, Identifiable {
    case transparent
    case solid
    case gradient

    var id: String { rawValue }

    var titleKey: String {
        switch self {
        case .transparent: "透明"
        case .solid: "纯色"
        case .gradient: "渐变"
        }
    }

    static func mode(for backdrop: ScreenshotBeautifierBackdrop) -> BackdropMode {
        switch backdrop {
        case .transparent: .transparent
        case .solid: .solid
        case .gradient: .gradient
        }
    }
}

struct ScreenshotBeautifierPopoverView: View {
    @ObservedObject var model: ScreenshotEditorModel

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    private static let solidPresets: [ScreenshotRGB] = [
        ScreenshotRGB(red: 0.96, green: 0.96, blue: 0.97),
        ScreenshotRGB(red: 0.11, green: 0.11, blue: 0.12),
        ScreenshotRGB(red: 0.23, green: 0.43, blue: 0.94),
        ScreenshotRGB(red: 0.06, green: 0.73, blue: 0.51),
        ScreenshotRGB(red: 0.96, green: 0.62, blue: 0.04),
    ]

    var body: some View {
        let style = model.beautifierStyle
        let pixelSize = model.imagePixelSize
        let outputSize = ScreenshotBeautifierCanvasMath.activeOutputPixelSize(
            imageSize: model.image.size,
            pixelWidth: pixelSize.width,
            pixelHeight: pixelSize.height,
            style: style
        )
        let activeBackdropMode = BackdropMode.mode(for: style.backdrop)

        VStack(alignment: .leading, spacing: 12) {
            HStack {
                AppLocalizedText("开启 Mac 套壳")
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
                .accessibilityLabel(AppLocalization.text("开启 Mac 套壳"))
                .accessibilityValue(AppLocalization.text(style.isEnabled ? "已开启" : "已关闭"))
            }

            Divider()

            VStack(alignment: .leading, spacing: 8) {
                AppLocalizedText("设备")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)

                LazyVGrid(columns: [GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6)], spacing: 6) {
                    ForEach(ScreenshotMacDeviceModel.allCases) { device in
                        deviceButton(device, isSelected: style.deviceModel == device)
                    }
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                AppLocalizedText("外观")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)

                HStack(spacing: 10) {
                    ForEach(ScreenshotMacDeviceFinish.allCases) { finish in
                        finishSwatch(finish, isSelected: style.finish == finish)
                    }
                }
            }

            Divider()

            VStack(alignment: .leading, spacing: 8) {
                AppLocalizedText("背景")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)

                Picker(
                    AppLocalization.text("背景"),
                    selection: Binding(
                        get: { activeBackdropMode },
                        set: { mode in
                            var next = model.beautifierStyle
                            next.isEnabled = true
                            switch mode {
                            case .transparent:
                                next.backdrop = .transparent
                            case .solid:
                                if case .solid = next.backdrop { break }
                                next.backdrop = .solid(Self.solidPresets[0])
                            case .gradient:
                                if case .gradient = next.backdrop { break }
                                next.backdrop = .gradient(.aurora)
                            }
                            updateStyle(next)
                        }
                    )
                ) {
                    ForEach(BackdropMode.allCases) { mode in
                        AppLocalizedText(mode.titleKey).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()

                switch style.backdrop {
                case .transparent:
                    EmptyView()
                case .solid:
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
                                    next.backdrop = .solid(ScreenshotRGB(
                                        red: Double(sRGB.redComponent),
                                        green: Double(sRGB.greenComponent),
                                        blue: Double(sRGB.blueComponent)
                                    ))
                                    model.setBeautifierStyleDebounced(next)
                                }
                            ),
                            supportsOpacity: false
                        )
                        .labelsHidden()
                        .accessibilityLabel(AppLocalization.text("纯色"))
                    }
                case .gradient:
                    HStack(spacing: 8) {
                        ForEach(ScreenshotBeautifierGradientPreset.allCases) { preset in
                            gradientSwatch(preset, isSelected: style.backdrop == .gradient(preset))
                        }
                    }
                }
            }

            Divider()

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

            HStack {
                if let outputSize {
                    AppLocalizedFormatText("输出尺寸 %ld × %ld", outputSize.width, outputSize.height)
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

    private func deviceButton(_ device: ScreenshotMacDeviceModel, isSelected: Bool) -> some View {
        Button {
            var next = model.beautifierStyle
            next.isEnabled = true
            next.deviceModel = device
            updateStyle(next)
        } label: {
            HStack(spacing: 6) {
                Image(systemName: device.symbolName)
                    .font(.system(size: 13))
                    .frame(width: 18)
                Text(device.displayName)
                    .font(.system(size: 11, weight: .medium))
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity, minHeight: 30)
            .background(
                isSelected ? Color.accentColor.opacity(reduceTransparency ? 1 : 0.18) : Color.primary.opacity(0.05),
                in: RoundedRectangle(cornerRadius: 7, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .strokeBorder(isSelected ? Color.accentColor : Color.primary.opacity(0.10), lineWidth: isSelected ? 1.5 : 0.75)
            }
            .foregroundStyle(isSelected && reduceTransparency ? Color.white : Color.primary)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func finishSwatch(_ finish: ScreenshotMacDeviceFinish, isSelected: Bool) -> some View {
        let palette = finish.palette
        let color = palette.swatchColor
        return Button {
            var next = model.beautifierStyle
            next.isEnabled = true
            next.finish = finish
            updateStyle(next)
        } label: {
            Circle()
                .fill(LinearGradient(
                    colors: [
                        Color(red: palette.shellLight.red, green: palette.shellLight.green, blue: palette.shellLight.blue),
                        Color(red: color.red, green: color.green, blue: color.blue),
                        Color(red: palette.shellDark.red, green: palette.shellDark.green, blue: palette.shellDark.blue),
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ))
                .frame(width: 26, height: 26)
                .overlay {
                    Circle().strokeBorder(
                        isSelected ? Color.accentColor : Color.primary.opacity(0.22),
                        lineWidth: isSelected ? 2 : 0.75
                    )
                }
                .overlay {
                    if isSelected {
                        Image(systemName: "checkmark")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(palette.isDark ? Color.white : Color.black)
                    }
                }
        }
        .buttonStyle(.plain)
        .help(AppLocalization.text(finish.titleKey))
        .accessibilityLabel(AppLocalization.text(finish.titleKey))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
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

    private func solidSwatch(_ rgb: ScreenshotRGB, isSelected: Bool) -> some View {
        Button {
            var next = model.beautifierStyle
            next.isEnabled = true
            next.backdrop = .solid(rgb)
            updateStyle(next)
        } label: {
            Circle()
                .fill(Color(red: rgb.red, green: rgb.green, blue: rgb.blue))
                .frame(width: 22, height: 22)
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

    private func updateStyle(_ style: ScreenshotBeautifierStyle) {
        model.endBeautifierAdjustment()
        if reduceMotion {
            model.setBeautifierStyle(style)
        } else {
            withAnimation(ZislaMotion.selection) {
                model.setBeautifierStyle(style)
            }
        }
    }
}
