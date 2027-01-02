import AppKit
import SwiftUI
import ZislaCore
import ZislaKit

enum ScreenshotBeautifierCanvasMath {
    static let maxPreviewPixelDimension: CGFloat = 4_096
    static let adjustingMaxPreviewPixelDimension: CGFloat = 3_072
    static let adjustingMinPreviewPixelDimension: CGFloat = 1_024
    // Bucket device layer bitmaps during continuous drags so padding slides reuse cached renders.
    static let previewPixelBucket: CGFloat = 512

    struct PreviewFrame {
        let layout: ScreenshotBeautifierRenderer.Layout
        let frameGeometry: ScreenshotCanvasGeometry
        let imageGeometry: ScreenshotCanvasGeometry
        let frameRect: CGRect
        let deviceRect: CGRect
        let screenViewportRect: CGRect
        let imageRect: CGRect
    }

    static func previewDevicePixelSize(
        deviceRect: CGRect,
        backingScale: CGFloat = 2,
        isAdjusting: Bool = false
    ) -> (width: Int, height: Int) {
        let scale = max(1, backingScale)
        let rawWidth = max(1, deviceRect.width * scale)
        let rawHeight = max(1, deviceRect.height * scale)
        let rawLong = max(rawWidth, rawHeight)
        if !isAdjusting, rawLong <= maxPreviewPixelDimension {
            return (
                max(1, Int(rawWidth.rounded())),
                max(1, Int(rawHeight.rounded()))
            )
        }
        let targetLong: CGFloat = if isAdjusting {
            min(
                adjustingMaxPreviewPixelDimension,
                max(adjustingMinPreviewPixelDimension, (rawLong / previewPixelBucket).rounded(.up) * previewPixelBucket)
            )
        } else {
            min(maxPreviewPixelDimension, rawLong)
        }
        let ratio = rawWidth / rawHeight
        let width: CGFloat
        let height: CGFloat
        if ratio >= 1 {
            width = targetLong
            height = max(1, targetLong / ratio)
        } else {
            height = targetLong
            width = max(1, targetLong * ratio)
        }
        return (
            max(1, Int(width.rounded())),
            max(1, Int(height.rounded()))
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
        let swiftUIDevice = layout.swiftUIDeviceRect
        let frameRect = CGRect(
            origin: frameGeometry.origin,
            size: CGSize(width: layout.canvasSize.width * scale, height: layout.canvasSize.height * scale)
        )
        let deviceRect = CGRect(
            x: frameGeometry.origin.x + swiftUIDevice.minX * scale,
            y: frameGeometry.origin.y + swiftUIDevice.minY * scale,
            width: swiftUIDevice.width * scale,
            height: swiftUIDevice.height * scale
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
            deviceRect: deviceRect,
            screenViewportRect: screenViewportRect,
            imageRect: imageRect
        )
    }
}

struct ScreenshotBeautifierDeviceLayerView: View, Equatable {
    let layer: ScreenshotBeautifierRenderer.PreviewLayer
    let layout: ScreenshotBeautifierRenderer.Layout
    let style: ScreenshotBeautifierStyle
    let deviceRect: CGRect
    let backingScale: CGFloat
    let isAdjusting: Bool

    var body: some View {
        let effectiveScale = max(1, backingScale)
        let pixelSize = ScreenshotBeautifierCanvasMath.previewDevicePixelSize(
            deviceRect: deviceRect,
            backingScale: effectiveScale,
            isAdjusting: isAdjusting
        )
        let cgImage = ScreenshotBeautifierRenderer.cachedPreviewLayerImage(
            layer: layer,
            layout: layout,
            style: style,
            pixelSize: pixelSize
        )

        Group {
            if let cgImage {
                Image(decorative: cgImage, scale: effectiveScale)
                    .resizable()
                    .interpolation(.high)
            } else {
                Color.clear
            }
        }
        .frame(width: deviceRect.width, height: deviceRect.height)
        .position(x: deviceRect.midX, y: deviceRect.midY)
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

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @State private var isSolidPalettePresented = false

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
        let backdropModeBinding = Binding<BackdropMode>(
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

        VStack(alignment: .leading, spacing: 12) {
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
                    ForEach(style.deviceModel.availableFinishes) { finish in
                        finishSwatch(finish, isSelected: style.finish == finish)
                            .transition(reduceMotion ? .identity : .scale(scale: 0.82).combined(with: .opacity))
                    }
                }
                .animation(reduceMotion ? nil : .snappy(duration: 0.22), value: style.deviceModel)
            }

            Divider()

            VStack(alignment: .leading, spacing: 8) {
                AppLocalizedText("背景")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)

                IslandOutlinedPicker(
                    selection: backdropModeBinding,
                    options: BackdropMode.allCases,
                    title: { $0.titleKey },
                    selectionID: "screenshot-beautifier-backdrop-mode",
                    fontSize: 11,
                    height: 28,
                    keepsIntrinsicWidth: false,
                    trackStyle: .toolbar
                )

                switch style.backdrop {
                case .transparent:
                    EmptyView()
                case .solid(let activeRGB):
                    let customSelected = !Self.solidPresets.contains(activeRGB)
                    let activeRGBA = ScreenshotRGBA(red: activeRGB.red, green: activeRGB.green, blue: activeRGB.blue)
                    HStack(spacing: 10) {
                        ForEach(Self.solidPresets.indices, id: \.self) { index in
                            let rgb = Self.solidPresets[index]
                            solidSwatch(rgb, isSelected: activeRGB == rgb)
                        }
                        Button { isSolidPalettePresented.toggle() } label: {
                            Image(systemName: "paintpalette.fill")
                                .symbolRenderingMode(.multicolor)
                                .font(.system(size: 14))
                                .frame(width: 24, height: 24)
                                .background(customSelected ? Color.accentColor.opacity(0.18) : .clear, in: Circle())
                                .overlay(Circle().stroke(customSelected ? Color.accentColor : .clear, lineWidth: 1.25))
                                .contentShape(Circle())
                        }
                        .buttonStyle(.plain)
                        .help(AppLocalization.text("色板"))
                        .accessibilityLabel(AppLocalization.text("色板"))
                        .popover(isPresented: $isSolidPalettePresented) {
                            LazyVGrid(columns: Array(repeating: GridItem(.fixed(20), spacing: 2), count: 12), spacing: 2) {
                                ForEach(Array(ScreenshotEditorView.paletteColors.enumerated()), id: \.offset) { _, color in
                                    Button {
                                        var next = model.beautifierStyle
                                        next.isEnabled = true
                                        next.backdrop = .solid(ScreenshotRGB(
                                            red: Double(color.red),
                                            green: Double(color.green),
                                            blue: Double(color.blue)
                                        ).clamped())
                                        updateStyle(next)
                                        isSolidPalettePresented = false
                                    } label: {
                                        RoundedRectangle(cornerRadius: 3)
                                            .fill(color.swiftUIColor)
                                            .frame(width: 20, height: 20)
                                            .overlay {
                                                if color == activeRGBA {
                                                    Image(systemName: "checkmark")
                                                        .font(.system(size: 10, weight: .bold))
                                                        .foregroundStyle(ScreenshotRGBA.contrastingTextColor(for: color).swiftUIColor)
                                                }
                                            }
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel(color.hex)
                                    .help(color.hex)
                                }
                            }
                            .padding(10)
                        }
                    }
                case .gradient:
                    HStack(spacing: 10) {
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
            }

            Divider()

            VStack(alignment: .leading, spacing: 8) {
                if let outputSize {
                    AppLocalizedFormatText("输出尺寸 %ld × %ld", outputSize.width, outputSize.height)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(.secondary)
                }
                HStack {
                    Button(AppLocalization.text("关闭套壳")) {
                        model.disableBeautifier()
                        dismiss()
                    }
                    .controlSize(.small)
                    Spacer()
                    Button(AppLocalization.text("重置")) {
                        resetStyle()
                    }
                    .controlSize(.small)
                    .disabled(style == ScreenshotBeautifierStyle(isEnabled: true))
                }
            }
        }
        .padding(14)
        .frame(width: 324)
        .background(reduceTransparency ? AnyShapeStyle(Color(nsColor: .windowBackgroundColor)) : AnyShapeStyle(.regularMaterial))
        .onDisappear { model.endBeautifierAdjustment() }
    }

    private func deviceButton(_ device: ScreenshotMacDeviceModel, isSelected: Bool) -> some View {
        Button {
            var next = model.beautifierStyle
            next.isEnabled = true
            next.deviceModel = device
            next.finish = next.finish.resolvedFinish(for: device)
            updateStyle(next)
        } label: {
            HStack(spacing: 6) {
                Image(systemName: device.symbolName)
                    .font(.system(size: 13))
                    .frame(width: 18)
                Text(device.titleKey.map(AppLocalization.text) ?? device.displayName)
                    .font(.system(size: 11, weight: .medium))
                    .lineLimit(1)
                    .minimumScaleFactor(0.82)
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
                .frame(width: 24, height: 24)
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
            Circle()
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
                .frame(width: 24, height: 24)
                .overlay {
                    Circle()
                        .strokeBorder(isSelected ? Color.accentColor : Color.primary.opacity(0.18), lineWidth: isSelected ? 2 : 0.75)
                }
                .overlay {
                    if isSelected {
                        Image(systemName: "checkmark")
                            .font(.system(size: 10, weight: .bold))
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
        let swatchRGBA = ScreenshotRGBA(red: rgb.red, green: rgb.green, blue: rgb.blue)
        return Button {
            var next = model.beautifierStyle
            next.isEnabled = true
            next.backdrop = .solid(rgb)
            updateStyle(next)
        } label: {
            Circle()
                .fill(Color(red: rgb.red, green: rgb.green, blue: rgb.blue))
                .frame(width: 24, height: 24)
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
                            .foregroundStyle(ScreenshotRGBA.contrastingTextColor(for: swatchRGBA).swiftUIColor)
                    }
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
        model.setBeautifierStyle(style)
    }

    private func resetStyle() {
        model.resetBeautifier()
    }
}
