import AppKit
import ScreenCaptureKit
import SwiftUI
import Testing
import ZislaCore
import ZislaKit

@testable import Zisla

@MainActor
@Suite(.serialized)
struct ScreenshotToolAttributesLayoutTests {
    @Test(arguments: [ScreenshotTool.rectangle, .ellipse, .brush, .highlighter, .arrow, .number, .text, .mosaic],
          AppLanguage.allCases)
    func toolAttributesKeepCompleteLabelsInOneRow(tool: ScreenshotTool, language: AppLanguage) async throws {
        let previousArguments = UserDefaults.standard.volatileDomain(forName: UserDefaults.argumentDomain)
        var arguments = previousArguments
        arguments[AppLocalization.defaultsKey] = language.rawValue
        UserDefaults.standard.setVolatileDomain(arguments, forName: UserDefaults.argumentDomain)
        defer { UserDefaults.standard.setVolatileDomain(previousArguments, forName: UserDefaults.argumentDomain) }
        let releaseAccessibility = EnhancedAccessibilityTestScope.acquire()
        defer { releaseAccessibility() }
        let suiteName = "ScreenshotToolAttributesLayout.\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let settings = FeatureSettingsStore(defaults: defaults)
        if tool == .mosaic { settings.settings.islandVisualStyle = .transparent }
        defer { settings.flushPendingChanges() }
        let image = NSImage(size: CGSize(width: 80, height: 50))
        let model = ScreenshotEditorModel(image: image)
        let editor = ScreenshotEditorView(
            model: model, selectionState: ScreenshotAnnotationSelectionState(), settingsStore: settings,
            onClose: {}, onCopy: {}, onPinToggle: { _ in }, onLongCapture: {}
        )
        let checksDrag = tool == .mosaic && (language == .english || language == .simplifiedChinese)
        let checksLens = checksDrag && ProcessInfo.processInfo.environment["ZISLA_NATIVE_GLASS_TESTS"] == "1"
        let dark = language == .english
        let host = NSHostingView(rootView: Group {
            if tool == .mosaic { editor.obscurePopoverContent }
            else { editor.toolAttributesMenu(for: tool) }
        }
        .environment(\.locale, language.locale)
        .environment(\.layoutDirection, language.isRightToLeft ? .rightToLeft : .leftToRight)
        .environment(\._accessibilityReduceMotion, checksLens)
        .environment(\._accessibilityReduceTransparency, false)
        .background(Color(red: 0.18, green: 0.58, blue: 0.86)))
        let window = NSWindow(contentRect: CGRect(origin: .zero, size: host.fittingSize),
                              styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        defer { window.contentView = nil; window.close() }
        if checksDrag {
            window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
            window.setFrameOrigin(CGPoint(x: -100_000, y: -100_000))
            window.orderFrontRegardless()
        }
        for _ in 0..<3 {
            window.setContentSize(host.fittingSize)
            host.layoutSubtreeIfNeeded()
            await withCheckedContinuation { continuation in DispatchQueue.main.async { continuation.resume() } }
        }
        if tool.supportsSmartRegion { #expect(host.fittingSize.width <= 720) }
        var frames: [String: [CGRect]] = [:]
        var elementsByLabel: [String: [NSObject]] = [:]
        var dividerFrames: [CGRect] = []
        var sliderFrames: [CGRect] = []
        func collectAccessibility() {
            frames.removeAll()
            elementsByLabel.removeAll()
            dividerFrames.removeAll()
            sliderFrames.removeAll()
            func visit(_ object: NSObject) {
                func value(_ key: String) -> Any? {
                    object.responds(to: NSSelectorFromString(key)) ? object.value(forKey: key) : nil
                }
                let role = value("accessibilityRole") as? String
                let label = ["accessibilityTitle", "accessibilityLabel", "accessibilityValue"]
                    .compactMap { value($0) as? String }.first { !$0.isEmpty }
                if let element = object as? any NSAccessibilityElementProtocol {
                    let frame = host.convert(window.convertFromScreen(element.accessibilityFrame()), from: nil)
                    if role == NSAccessibility.Role.splitter.rawValue {
                        dividerFrames.append(frame)
                    }
                    if role == NSAccessibility.Role.slider.rawValue {
                        sliderFrames.append(frame)
                    }
                    if let label {
                        frames[label, default: []].append(frame)
                        elementsByLabel[label, default: []].append(object)
                    }
                }
                for child in value("accessibilityChildren") as? [NSObject] ?? [] { visit(child) }
            }
            visit(host)
        }
        collectAccessibility()
        #expect(host.fittingSize.height == ScreenshotToolbarLayout.height)
        if tool == .mosaic {
            for key in ["矩形", "画笔", "智能打码"] {
                let text = AppLocalization.string(key, language: language)
                let frame = try #require(frames[text]?.first, "Missing \(text) in \(frames.keys.sorted())")
                #expect(frame.height >= 22)
                #expect(frame.minY >= 7)
                #expect(host.bounds.maxY - frame.maxY >= 7)
            }
            if checksDrag {
                let first = try #require(frames[AppLocalization.text("矩形")]?.first)
                let second = try #require(frames[AppLocalization.text("画笔")]?.first)
                func send(_ type: NSEvent.EventType, at position: CGFloat) throws {
                    let point = host.convert(CGPoint(x: position, y: first.midY), to: nil)
                    let event = try #require(NSEvent.mouseEvent(with: type, location: point, modifierFlags: [],
                                                                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                                                                context: nil, eventNumber: 1, clickCount: 1, pressure: type == .leftMouseUp ? 0 : 1))
                    window.sendEvent(event)
                }
                func release(at position: CGFloat) async throws {
                    try send(.leftMouseUp, at: position)
                    await withCheckedContinuation { continuation in DispatchQueue.main.async { continuation.resume() } }
                }
                let boundary = (first.maxX + second.minX) / 2
                let third = try #require(frames[AppLocalization.text("智能打码")]?.first)
                let smartBoundary = (second.maxX + third.minX) / 2
                var restingWidth: Int?
                func checkTrack(lensCenter: CGFloat? = nil) async throws {
                    await withCheckedContinuation { continuation in DispatchQueue.main.async { continuation.resume() } }
                    host.layoutSubtreeIfNeeded()
                    let image: NSBitmapImageRep
                    if checksLens {
                        // cacheDisplay omits the compositor's Metal and native glass layers.
                        try #require(CGPreflightScreenCaptureAccess())
                        window.displayIfNeeded()
                        CATransaction.flush()
                        let content = try await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: true)
                        let owned = try #require(content.windows.first { $0.windowID == CGWindowID(window.windowNumber) })
                        let configuration = SCStreamConfiguration()
                        configuration.width = Int(host.bounds.width * window.backingScaleFactor)
                        configuration.height = Int(host.bounds.height * window.backingScaleFactor)
                        configuration.showsCursor = false
                        configuration.ignoreShadowsSingleWindow = true
                        let frame = try await SCScreenshotManager.captureImage(
                            contentFilter: SCContentFilter(desktopIndependentWindow: owned), configuration: configuration
                        )
                        image = NSBitmapImageRep(cgImage: frame)
                    } else {
                        image = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
                        host.cacheDisplay(in: host.bounds, to: image)
                    }
                    let scale = CGFloat(image.pixelsHigh) / host.bounds.height
                    func color(at position: CGFloat, row: Int? = nil) throws -> NSColor {
                        try #require(image.colorAt(x: Int(position * scale), y: row ?? image.pixelsHigh / 2)?.usingColorSpace(.sRGB))
                    }
                    let background = try color(at: 3)
                    let track = try color(at: third.maxX - 5)
                    #expect(abs(track.redComponent - background.redComponent) < 0.02)
                    #expect(abs(track.blueComponent - background.blueComponent) < 0.02)
                    let midpoint = try color(at: lensCenter == smartBoundary ? smartBoundary : boundary)
                    #expect(midpoint.blueComponent > midpoint.redComponent + 0.25)
                    #expect(midpoint.greenComponent > midpoint.redComponent + 0.15)
                    guard checksLens else { return }
                    for position in [first.midX, boundary, smartBoundary] {
                        for bottom in [false, true] {
                            let rim = try (Int(2 * scale)..<Int(5 * scale)).map { row in
                                try color(at: position, row: bottom ? image.pixelsHigh - row - 1 : row).redComponent
                            }
                            let highlight = try #require(rim.max()) - background.redComponent
                            #expect((highlight > 0.08) == (position == lensCenter), "Both raised edges must follow the pointer")
                        }
                    }
                    // Neutral glyphs and white highlights preserve the blue backdrop's channel ratios.
                    // Dispersion shifts green in opposite directions on either side of a stroke.
                    let greenFraction = (background.greenComponent - background.redComponent)
                        / (background.blueComponent - background.redComponent)
                    let labels = lensCenter == smartBoundary ? second.union(third) : first.union(second)
                    var greenPixels = 0
                    var magentaPixels = 0
                    for column in Int(labels.minX * scale)..<Int(labels.maxX * scale) {
                        for row in Int(labels.minY * scale)..<Int(labels.maxY * scale) {
                            let pixel = try color(at: CGFloat(column) / scale, row: row)
                            let neutralGreen = pixel.redComponent + greenFraction * (pixel.blueComponent - pixel.redComponent)
                            let shift = pixel.greenComponent - neutralGreen
                            if shift > 0.10 { greenPixels += 1 }
                            if shift < -0.10 { magentaPixels += 1 }
                        }
                    }
                    if lensCenter == boundary || lensCenter == smartBoundary {
                        #expect(CGFloat(min(greenPixels, magentaPixels)) >= scale * scale,
                                "The moving bevel must split both sides of a stroke")
                        let tint = abs(midpoint.redComponent - background.redComponent) + abs(midpoint.blueComponent - background.blueComponent)
                        #expect(tint > 0.03, "The native glass thumb must stay visible under the lens")
                    } else {
                        #expect(greenPixels == 0 && magentaPixels == 0, "Centered labels must stay neutral")
                        let columns = try (Int(first.minX * scale)..<Int(first.maxX * scale)).filter { column in
                            try (Int(11 * scale)..<Int(26 * scale)).contains { row in
                                let pixel = try color(at: CGFloat(column) / scale, row: row)
                                return dark ? pixel.redComponent > 0.68 : pixel.blueComponent < 0.60
                            }
                        }
                        let width = try #require(columns.last) - #require(columns.first)
                        if let restingWidth {
                            #expect(width > restingWidth, "Pressing the selected option must magnify its icon and label")
                        } else {
                            restingWidth = width
                        }
                    }
                }
                try await checkTrack()
                try send(.leftMouseDown, at: first.midX)
                try await checkTrack(lensCenter: first.midX)
                try send(.leftMouseDragged, at: boundary)
                try await checkTrack(lensCenter: boundary)
                try send(.leftMouseDragged, at: smartBoundary)
                try await checkTrack(lensCenter: smartBoundary)
                #expect(model.obscureShape == .rectangle)
                #expect(!model.isSmartRedactionEnabled && !model.isRecognizing)
                try send(.leftMouseDragged, at: second.midX)
                try await release(at: second.midX)
                #expect(!model.isSmartRedactionEnabled && model.obscureShape == .brush)
                try send(.leftMouseDown, at: second.midX)
                try send(.leftMouseDragged, at: third.midX)
                try await release(at: third.midX)
                #expect(model.isSmartRedactionEnabled && !model.isRecognizing)
                #expect(model.annotations.isEmpty && !model.canUndo)
                try send(.leftMouseDown, at: first.midX)
                try await release(at: first.midX)
                #expect(!model.isSmartRedactionEnabled && model.obscureShape == .rectangle)
            }
            return
        }
        if tool == .rectangle || tool == .ellipse {
            for key in ["边框颜色", "填充颜色", "色板", "取色"] {
                let label = AppLocalization.string(key, language: language)
                #expect(frames[label]?.count == 1, "Missing control: \(label)")
            }
        }
        let preset = try #require(frames["#FFFFFF"]?.first)
        let palette = try #require(frames[AppLocalization.string("色板", language: language)]?.first)
        let sampler = try #require(frames[AppLocalization.string("取色", language: language)]?.first)
        #expect((preset.midX - palette.midX) * (sampler.midX - palette.midX) < 0)
        #expect(abs(preset.midY - palette.midY) <= 1 && abs(palette.midY - sampler.midY) <= 1)
        let colorRowRange = min(preset.minX, sampler.minX)...max(preset.maxX, sampler.maxX)
        #expect(!dividerFrames.contains { colorRowRange.contains($0.midX) },
                "Fixed colors, palette, and eyedropper must not have dividers between them")
        let gapPresetPalette = language.isRightToLeft ? preset.minX - palette.maxX : palette.minX - preset.maxX
        let gapPaletteSampler = language.isRightToLeft ? palette.minX - sampler.maxX : sampler.minX - palette.maxX
        let firstPreset = try #require(frames["#FF4033"]?.first)
        let secondPreset = try #require(frames["#FF8C1A"]?.first)
        let gapPresets = language.isRightToLeft ? firstPreset.minX - secondPreset.maxX : secondPreset.minX - firstPreset.maxX
        #expect(gapPresets >= 2.5 && gapPresets <= 10,
                "\(tool.rawValue) \(language.rawValue) gapPresets=\(gapPresets)")
        #expect(gapPresetPalette >= 3 && gapPresetPalette <= 13,
                "\(tool.rawValue) \(language.rawValue) gapPresetPalette=\(gapPresetPalette) preset=\(preset) palette=\(palette)")
        #expect(gapPaletteSampler >= 3 && gapPaletteSampler <= 13,
                "\(tool.rawValue) \(language.rawValue) gapPaletteSampler=\(gapPaletteSampler) palette=\(palette) sampler=\(sampler)")
        if tool == .rectangle {
            let orderedSliders = sliderFrames.sorted {
                language.isRightToLeft ? $0.midX > $1.midX : $0.midX < $1.midX
            }
            #expect(orderedSliders.count == 2)
            let lineWidthValue = try #require(frames["3"]?.first)
            let cornerRadiusValue = try #require(frames["0"]?.first)
            let gapLineWidth = language.isRightToLeft
                ? orderedSliders[0].minX - lineWidthValue.maxX
                : lineWidthValue.minX - orderedSliders[0].maxX
            let gapCornerRadius = language.isRightToLeft
                ? orderedSliders[1].minX - cornerRadiusValue.maxX
                : cornerRadiusValue.minX - orderedSliders[1].maxX
            #expect(gapLineWidth >= 1 && gapLineWidth <= 8,
                    "\(language.rawValue) gapLineWidth=\(gapLineWidth) slider=\(orderedSliders[0]) value=\(lineWidthValue)")
            #expect(gapCornerRadius >= 1 && gapCornerRadius <= 8,
                    "\(language.rawValue) gapCornerRadius=\(gapCornerRadius) slider=\(orderedSliders[1]) value=\(cornerRadiusValue)")
        }
        let keys = switch tool {
        case .rectangle: ["颜色", "粗细", "圆角"]
        case .highlighter: ["颜色", "粗细", "保留左右标记"]
        case .number: ["颜色", "大小"]
        case .text: ["颜色", "字号"]
        default: ["颜色", "粗细"]
        }
        for key in keys {
            let text = AppLocalization.string(key, language: language)
            let frame = try #require(frames[text]?.max { $0.width < $1.width }, "Missing \(language.rawValue) label: \(text)")
            let font = NSFont.systemFont(ofSize: 12, weight: key == "保留左右标记" ? .regular : .semibold)
            let naturalWidth = (text as NSString).size(withAttributes: [.font: font]).width
            #expect(frame.width + 1 >= naturalWidth,
                    "\(tool.rawValue) \(language.rawValue) \(text) requires \(naturalWidth)pt but receives \(frame.width)pt")
            #expect(host.bounds.insetBy(dx: -1, dy: -1).contains(frame),
                    "\(tool.rawValue) \(language.rawValue) \(text) must remain inside the 38pt toolbar")
            #expect(abs(frame.midY - host.bounds.midY) <= 1,
                    "\(tool.rawValue) \(language.rawValue) \(text) must stay on the same row")
        }
        if tool.supportsSmartRegion {
            let label = AppLocalization.string("智能框选", language: language)
            let controls = try #require(frames[label])
            #expect(controls.contains { host.bounds.insetBy(dx: -1, dy: -1).contains($0) })
            #expect(controls.contains { abs($0.midY - host.bounds.midY) <= 1 })
        }
        #expect(frames[AppLocalization.string("批注（可选）", language: language)] == nil)
        #expect(model.image === image && model.annotations.isEmpty && !model.canUndo)
        #expect(model.highlighterShowsMarkers)
        if tool == .rectangle || tool == .ellipse {
            func press(_ key: String, rawLabel: String? = nil) async throws {
                let label = rawLabel ?? AppLocalization.string(key, language: language)
                let target = try #require(elementsByLabel[label]?.first, "Missing pressable control: \(label)")
                let pressSelector = NSSelectorFromString("accessibilityPerformPress")
                #expect(target.responds(to: pressSelector))
                _ = target.perform(pressSelector)
                for _ in 0..<3 {
                    window.setContentSize(host.fittingSize)
                    host.layoutSubtreeIfNeeded()
                    await withCheckedContinuation { continuation in DispatchQueue.main.async { continuation.resume() } }
                }
                collectAccessibility()
            }
            try await press("填充颜色")
            #expect(host.fittingSize.height == ScreenshotToolbarLayout.height)
            if tool.supportsSmartRegion {
                #expect(host.fittingSize.width <= 720,
                        "\(tool.rawValue) \(language.rawValue) fill-mode width \(host.fittingSize.width)pt exceeded 720pt")
            }
            let transparent = try #require(frames[AppLocalization.string("透明", language: language)]?.first)
            #expect(host.bounds.insetBy(dx: -1, dy: -1).contains(transparent))
            #expect(abs(transparent.midY - host.bounds.midY) <= 1)
            try await press("", rawLabel: "#FFFFFF")
            #expect(model.fillColor == .white)
            #expect(model.color == .accent)
            try await press("透明")
            #expect(model.fillColor == nil)
            try await press("边框颜色")
            try await press("", rawLabel: "#FFFFFF")
            #expect(model.color == .white)
            #expect(model.fillColor == nil)
            try await press("透明")
            #expect(model.color.alpha == 0)
            #expect(model.fillColor == nil)
            try await press("", rawLabel: "#FFFFFF")
            #expect(model.color == .white)
        }
        #expect(!window.isVisible && !window.isKeyWindow)
    }

    @Test(arguments: AppLanguage.allCases)
    func shapeColorControlsAreLocalizedForEveryLanguage(language: AppLanguage) throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let table = try #require(NSDictionary(contentsOf: root.appendingPathComponent(
            "Resources/Localization/\(language.rawValue).lproj/Localizable.strings"
        )) as? [String: String])
        let english = try #require(NSDictionary(contentsOf: root.appendingPathComponent(
            "Resources/Localization/en.lproj/Localizable.strings"
        )) as? [String: String])
        for key in ["边框颜色", "填充颜色", "色板", "透明"] {
            let value = try #require(table[key], "\(language.rawValue) is missing \(key)")
            #expect(!value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            #expect(AppLocalization.string(key, locale: language.locale) == value)
            let allowedSameAsChinese = language == .simplifiedChinese
                || (key == "透明" && (language == .traditionalChinese || language == .japanese))
            if !allowedSameAsChinese {
                #expect(value != key, "\(language.rawValue) must translate \(key)")
            }
            let allowedSameAsEnglish = language == .english
                || (key == "透明" && (language == .french || language == .german))
            if !allowedSameAsEnglish {
                #expect(value != english[key], "\(language.rawValue) must not fall back to English for \(key)")
            }
        }
        #expect(AppLanguage.allCases.count == 17)
    }
}
