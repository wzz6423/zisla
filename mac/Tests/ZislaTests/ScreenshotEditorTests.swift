import AppKit
import Carbon.HIToolbox
import SwiftUI
import Testing
import Vision
import ZislaCore

@testable import Zisla
@testable import ZislaKit

@MainActor
private final class ScreenshotHiddenPopoverView: NSView {
    var onWindowChange: ((NSWindow?) -> Void)?

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        window?.alphaValue = 0
        onWindowChange?(window)
    }
}

@MainActor
private struct ScreenshotHiddenPopoverContent: NSViewRepresentable {
    let onWindowChange: (NSWindow?) -> Void

    func makeNSView(context: Context) -> ScreenshotHiddenPopoverView {
        let view = ScreenshotHiddenPopoverView()
        view.onWindowChange = onWindowChange
        return view
    }

    func updateNSView(_ nsView: ScreenshotHiddenPopoverView, context: Context) {}
}

@MainActor
private final class ScreenshotTestPopoverState: ObservableObject {
    @Published var isPresented = false
}

@MainActor
private struct ScreenshotTestPopover: View {
    @ObservedObject var state: ScreenshotTestPopoverState
    let onWindowChange: (NSWindow?) -> Void

    var body: some View {
        Color.clear
            .popover(isPresented: $state.isPresented) {
                ScreenshotHiddenPopoverContent(onWindowChange: onWindowChange)
                    .frame(width: 180, height: 40)
            }
    }
}

private actor ScreenshotSmartRedactionGate {
    private var didStart = false
    private var startContinuation: CheckedContinuation<Void, Never>?
    private var resultContinuation: CheckedContinuation<[CGRect], Never>?

    func detect() async -> [CGRect] {
        didStart = true
        startContinuation?.resume()
        startContinuation = nil
        return await withCheckedContinuation { resultContinuation = $0 }
    }

    func waitUntilStarted() async {
        guard !didStart else { return }
        await withCheckedContinuation { startContinuation = $0 }
    }

    func resume(with regions: [CGRect]) {
        resultContinuation?.resume(returning: regions)
        resultContinuation = nil
    }
}

@MainActor
struct ScreenshotEditorTests {
    @Test
    func captureRejectsMissingScreenRecordingPermissionBeforeReadingDisplay() {
        #expect(throws: ScreenshotCaptureError.permissionRequired) {
            try ScreenshotCaptureService.requirePermission { false }
        }
    }

    @Test
    func selectionHandlesResizeAndClampToScreenBounds() {
        let bounds = CGRect(x: 0, y: 0, width: 800, height: 600)
        let source = CGRect(x: 100, y: 120, width: 300, height: 200)

        let expanded = ScreenshotSelectionGeometry.resized(
            source,
            using: .bottomRight,
            translation: CGSize(width: 500, height: 400),
            within: bounds
        )
        #expect(expanded == CGRect(x: 100, y: 120, width: 700, height: 480))

        let narrowed = ScreenshotSelectionGeometry.resized(
            source,
            using: .left,
            translation: CGSize(width: 500, height: 0),
            within: bounds
        )
        #expect(narrowed.width == ScreenshotSelectionGeometry.minimumLength)
        #expect(narrowed.maxX == source.maxX)
    }

    @Test
    func selectionHasFourCornersAndFourEdgeMidpointHandles() {
        let rect = CGRect(x: 100, y: 120, width: 300, height: 200)

        #expect(ScreenshotSelectionHandle.allCases.count == 8)
        #expect(ScreenshotSelectionGeometry.position(of: .top, in: rect) == CGPoint(x: 250, y: 120))
        #expect(ScreenshotSelectionGeometry.position(of: .right, in: rect) == CGPoint(x: 400, y: 220))
        #expect(ScreenshotSelectionGeometry.position(of: .bottom, in: rect) == CGPoint(x: 250, y: 320))
        #expect(ScreenshotSelectionGeometry.position(of: .left, in: rect) == CGPoint(x: 100, y: 220))
    }

    @Test
    func selectionSizeBadgePrefersOutsideRightThenFallsInside() {
        let bounds = CGSize(width: 800, height: 600)
        let badge = ScreenshotSelectionGeometry.badgeEstimatedSize
        let gap: CGFloat = 8

        // Regular selection: place the label outside on the right and align it with the bottom edge.
        let normal = CGRect(x: 200, y: 100, width: 300, height: 200)
        let normalPos = ScreenshotSelectionGeometry.badgePosition(for: normal, in: bounds)
        #expect(normalPos.x == normal.maxX + gap + badge.width / 2)
        #expect(normalPos.y == normal.maxY - badge.height / 2)

        // Bottom-right selection: fall back to placing the label inside on the right.
        let farRight = CGRect(x: 660, y: 400, width: 140, height: 180)
        let farRightPos = ScreenshotSelectionGeometry.badgePosition(for: farRight, in: bounds)
        #expect(farRightPos.x == farRight.maxX - gap - badge.width / 2)
        #expect(farRightPos.x >= badge.width / 2)
        #expect(farRightPos.y == farRight.maxY - badge.height / 2)

        // Narrow top selection: align the label bottoms and clamp it within the screen vertically.
        let topBar = CGRect(x: 0, y: 0, width: 400, height: 20)
        let topBarPos = ScreenshotSelectionGeometry.badgePosition(for: topBar, in: bounds)
        #expect(topBarPos.y >= badge.height / 2)
        #expect(topBarPos.x == topBar.maxX + gap + badge.width / 2)

        // Full-screen selection: fall back to the inside bottom-right corner.
        let fullScreen = ScreenshotSelectionGeometry.badgePosition(
            for: CGRect(origin: .zero, size: bounds),
            in: bounds
        )
        #expect(fullScreen.x == bounds.width - gap - badge.width / 2)
    }

    @Test
    func toolbarUsesCompactControlsAndDragPositionStaysOnScreen() {
        #expect(ScreenshotToolbarLayout.controlCount == 20)
        #expect(ScreenshotToolbarLayout.cornerRadius == 10)
        #expect(ScreenshotToolbarLayout.borderOpacity == 0.08)
        #expect(ScreenshotToolbarLayout.dragHandleColumns == 2)
        #expect(ScreenshotToolbarLayout.dragHandleRows == 3)
        #expect(ScreenshotToolbarLayout.dragHandleWidth == 28)
        #expect(ScreenshotPinnedLayout.toolbarCornerRadius == 10)
        #expect(ScreenshotPinnedLayout.toolbarBorderOpacity == 0.08)
        #expect(ScreenshotPinnedLayout.dragHandleWidth == 28)
        let expectedWidth = ScreenshotToolbarLayout.horizontalPadding * 2
            + ScreenshotToolbarLayout.dragHandleWidth
            + CGFloat(ScreenshotToolbarLayout.controlCount) * ScreenshotToolbarLayout.controlWidth
            + CGFloat(ScreenshotToolbarLayout.controlCount) * ScreenshotToolbarLayout.spacing
        #expect(ScreenshotToolbarLayout.contentWidth == expectedWidth)
        #expect(ScreenshotToolbarLayout.viewportWidth(availableWidth: 2_000) == expectedWidth)
        #expect(ScreenshotToolbarLayout.viewportWidth(availableWidth: 1_200) == min(expectedWidth, 1_176))
        #expect(ScreenshotToolbarLayout.controlWidth <= 60)
        #expect(ScreenshotToolbarLayout.contentWidth(forControlCount: ScreenshotToolbarLayout.controlCount + 1)
            == expectedWidth + ScreenshotToolbarLayout.controlWidth + ScreenshotToolbarLayout.spacing)
        #expect(ScreenshotToolbarLayout.height <= 38)

        let clamped = ScreenshotToolbarLayout.clampedCenter(
            CGPoint(x: -100, y: 900),
            toolbarSize: CGSize(width: 300, height: ScreenshotToolbarLayout.height),
            in: CGRect(x: 0, y: 0, width: 800, height: 600)
        )
        #expect(clamped == CGPoint(x: 150, y: 581))
    }

    @Test
    func changingCaptureBoundsKeepsAnnotationsAtTheirScreenPosition() {
        let model = ScreenshotEditorModel(image: NSImage(size: CGSize(width: 300, height: 200)))
        model.add(ScreenshotAnnotation(
            kind: .rectangle,
            rect: CGRect(x: 40, y: 30, width: 80, height: 50)
        ))
        model.add(ScreenshotAnnotation(
            kind: .brush,
            points: [CGPoint(x: 30, y: 20), CGPoint(x: 90, y: 60)]
        ))

        model.replaceCapture(
            with: NSImage(size: CGSize(width: 380, height: 260)),
            translatingAnnotationsBy: CGSize(width: 30, height: 20)
        )

        #expect(model.image.size == CGSize(width: 380, height: 260))
        #expect(model.annotations[0].rect == CGRect(x: 70, y: 50, width: 80, height: 50))
        #expect(model.annotations[1].points == [CGPoint(x: 60, y: 40), CGPoint(x: 120, y: 80)])
    }

    @Test
    func textFontSizeIsIndependentFromAnnotationLineWidth() {
        let thin = ScreenshotAnnotation(kind: .text, text: "批注", lineWidth: 1, fontSize: 32)
        let thick = ScreenshotAnnotation(kind: .text, text: "批注", lineWidth: 12, fontSize: 32)

        #expect(thin.fontSize == thick.fontSize)
        #expect(thin.lineWidth != thick.lineWidth)
    }

    @Test
    func smartRedactionUsesSelectedEffectAndOneUndoStepForEveryRegion() async throws {
        let image = try #require(makeGradientImage(width: 300, height: 200))
        let model = ScreenshotEditorModel(image: image)
        model.obscureEffect = .pixelate
        model.obscureStrength = 9
        let regions = [CGRect(x: 20, y: 30, width: 80, height: 18), CGRect(x: 140, y: 70, width: 60, height: 18)]
        let task = try #require(model.redactSensitiveContent { _, size, categories, _ in
            #expect(size == CGSize(width: 300, height: 200))
            #expect(categories == Set(ScreenshotRedactionCategory.allCases))
            return [.init(category: .email, rect: regions[0]), .init(category: .accessKey, rect: regions[1])]
        })

        await task.value

        let marks = model.annotations
        #expect(marks.map(\.rect) == regions)
        #expect(Set(marks.map(\.id)).count == 2)
        #expect(marks.allSatisfy { $0.kind == .mosaic && $0.obscureEffect == .pixelate && $0.obscureStrength == 9 })
        #expect(marks.allSatisfy { $0.relativeOutlineRows == nil && $0.obscureBlurStrength == 0 })
        #expect(model.statusMessage == nil)
        #expect(model.canUndo && !model.canRedo)
        model.undo()
        #expect(model.annotations.isEmpty && model.canRedo)
        #expect(model.isSmartRedactionEnabled)
        model.redo()
        #expect(model.annotations == marks)
        #expect(model.isSmartRedactionEnabled)
        #expect(model.statusMessage == nil)
        var moved = try #require(marks.first)
        moved.rect.origin.x += 10
        model.update(moved)
        model.setRedactionCategory(.email, enabled: false)
        #expect(model.annotations == [marks[1]])
        #expect(model.statusMessage == nil)
        model.undo()
        #expect(model.smartRedactionCategories.contains(.email))
        #expect(model.annotations == [moved, marks[1]])
        model.redo()
        #expect(!model.smartRedactionCategories.contains(.email))
        model.setRedactionCategory(.email, enabled: true)
        #expect(model.annotations == [marks[1], moved])
        model.setRedactionCategory(.email, enabled: false)
        model.pixelateStrength = 10
        model.applySmartRedactionStyle()
        model.setRedactionCategory(.email, enabled: true)
        #expect(model.annotations.last?.obscureStrength == 10)
        model.remove(id: moved.id)
        #expect(model.statusMessage == nil)
        model.selectObscureShape(.brush)
        var remainingMark = marks[1]
        remainingMark.obscureStrength = 10
        #expect(!model.isRecognizing)
        #expect(!model.isSmartRedactionEnabled)
        #expect(model.annotations == [remainingMark])
        model.selectObscureShape(nil)
        #expect(model.isSmartRedactionEnabled && !model.isRecognizing)
        #expect(model.annotations == [remainingMark])
        #expect(model.statusMessage == nil)
    }

    @Test
    func smartRedactionRestoresFilteredMarksAfterRecroppingAndStashing() async throws {
        let image = try #require(makeGradientImage(width: 300, height: 200))
        let model = ScreenshotEditorModel(image: image)
        let task = try #require(model.redactSensitiveContent { _, _, _, _ in
            [.init(category: .phone, rect: CGRect(x: 20, y: 30, width: 50, height: 18)),
             .init(category: .email, rect: CGRect(x: 120, y: 80, width: 70, height: 18))]
        })
        await task.value
        var phone = try #require(model.annotations.first)
        phone.rect.size.width += 10
        model.update(phone)
        model.setRedactionCategory(.phone, enabled: false)
        model.replaceCapture(with: try #require(makeGradientImage(width: 290, height: 190)),
                             translatingAnnotationsBy: CGSize(width: -10, height: -10))
        phone.rect = phone.rect.offsetBy(dx: -10, dy: -10)
        let restored = try ScreenshotEditorModel(editData: model.editableStashData(), isLongScreenshot: false)
        #expect(restored.isSmartRedactionEnabled)
        restored.selectObscureShape(nil)
        #expect(!restored.isRecognizing)
        #expect(restored.annotations.map(\.redactionCategory) == [.email])
        #expect(!restored.smartRedactionCategories.contains(.phone))
        restored.setRedactionCategory(.phone, enabled: true)
        #expect(restored.annotations == model.annotations + [phone])
        restored.undo()
        #expect(restored.annotations == model.annotations)
        #expect(!restored.smartRedactionCategories.contains(.phone))
    }

    @Test(arguments: ["undo", "deselect"])
    func smartRedactionRetainsHiddenMarksWhenReturningFromExtraction(action: String) async throws {
        let model = ScreenshotEditorModel(image: try #require(makeGradientImage(width: 100, height: 80)))
        let scan = try #require(model.redactSensitiveContent { _, _, _, _ in
            [.init(category: .email, rect: CGRect(x: 10, y: 10, width: 60, height: 20))]
        })
        await scan.value
        let marks = model.annotations
        model.setRedactionCategory(.email, enabled: false)
        let extraction = try #require(model.selectExtractionMode(.foreground) { source, _ in source })
        await extraction.value
        #expect(model.hasExtractedImage)
        #expect(!model.isSmartRedactionEnabled)
        if action == "undo" { model.undo() }
        else { model.selectExtractionMode(.foreground) }
        #expect(model.isSmartRedactionEnabled)
        #expect(!model.smartRedactionCategories.contains(.email))
        model.setRedactionCategory(.email, enabled: true)
        #expect(model.annotations == marks)
    }

    @Test(arguments: ["copy", "save", "stash", "pin"])
    func smartRedactionPreventsExportUntilDetectionFinishes(action: String) async throws {
        let image = try #require(makeGradientImage(width: 320, height: 200))
        let pixels = try #require(image.cgImage(forProposedRect: nil, context: nil, hints: nil))
        var outputs: [String] = []
        let controller = ScreenshotEditorWindowController(
            image: image, screenImage: image, screenCGImage: pixels, screen: nil,
            captureRect: CGRect(origin: .zero, size: image.size), capturedApplication: nil,
            onStash: { _, _, _ in outputs.append("stash") },
            writeImageToPasteboard: { _ in outputs.append("copy"); return true },
            presentSavePanel: { _, _ in outputs.append("save") }, onClose: {}
        )
        defer { controller.close() }
        let window = try #require(controller.window as? ScreenshotEditorWindow)
        window.alphaValue = 0
        let host = try #require(window.contentView as? NSHostingView<AppLanguageEnvironment<ScreenshotEditorView>>)
        let model = host.rootView.content.model
        let gate = ScreenshotSmartRedactionGate()
        let scan = try #require(model.redactSensitiveContent { _, _, _, _ in
            await gate.detect().map { .init(category: .phone, rect: $0) }
        })
        await gate.waitUntilStarted()
        func export() {
            switch action {
            case "copy": window.onConfirm?()
            case "save": window.onSave?()
            case "stash": controller.stashImage()
            default: controller.setPinned(true)
            }
        }
        export()
        #expect(outputs.isEmpty && !controller.isPinnedPresentation)
        await gate.resume(with: [CGRect(x: 10, y: 10, width: 60, height: 20)])
        await scan.value
        #expect(model.annotations.count == 1)
        export()
        if action == "pin" { #expect(controller.isPinnedPresentation) }
        else { #expect(outputs == [action]) }
    }

    @Test
    func smartRedactionRetunesAllUntilOneRegionIsSelected() async throws {
        let image = try #require(makeGradientImage(width: 400, height: 300))
        let model = ScreenshotEditorModel(image: image)
        let selectionState = ScreenshotAnnotationSelectionState()
        model.obscureEffect = .pixelate
        model.pixelateStrength = 8
        model.mosaicBlurStrength = 5
        let hostingView = NSHostingView(rootView:
            ScreenshotEditorView(
                model: model,
                selectionState: selectionState,
                onClose: {},
                onCopy: {},
                onPinToggle: { _ in },
                onLongCapture: {}
            )
            .frame(width: 400, height: 300))
        let window = NSWindow(
            contentRect: CGRect(x: 0, y: 0, width: 400, height: 300),
            styleMask: .borderless,
            backing: .buffered,
            defer: false
        )
        window.alphaValue = 0
        window.contentView = hostingView
        func settle() async {
            for _ in 0..<3 {
                hostingView.layoutSubtreeIfNeeded()
                await Task.yield()
            }
        }
        await settle()

        let task = try #require(model.redactSensitiveContent { _, _, _, _ in
            [.init(category: .phone, rect: CGRect(x: 20, y: 30, width: 50, height: 18)),
             .init(category: .email, rect: CGRect(x: 120, y: 80, width: 70, height: 18))]
        })
        await task.value
        await settle()

        let annotation = try #require(model.annotations.first)
        #expect(selectionState.selectedAnnotationID == nil)
        #expect(annotation.obscureEffect == .pixelate)
        #expect(annotation.obscureStrength == 8)
        #expect(annotation.obscureBlurStrength == 5)

        model.pixelateStrength = 10
        await settle()
        #expect(model.annotations.map(\.obscureStrength) == [10, 10])
        selectionState.selectedAnnotationID = annotation.id
        await settle()
        model.obscureEffect = .blur
        await settle()
        #expect(model.annotations.first?.obscureEffect == .blur)
        model.blurStrength = 4
        await settle()
        #expect(model.annotations.first?.obscureStrength == 4)

        model.undo()
        #expect(model.annotations.first?.obscureStrength == ScreenshotSmartRedaction.defaultBlurStrength)
        #expect(model.annotations.last?.obscureStrength == 10)
        #expect(model.annotations.last?.obscureEffect == .pixelate)
        #expect(selectionState.deleteSelectedAnnotation(from: model))
        #expect(model.annotations.map(\.redactionCategory) == [.email])
    }

    @Test(arguments: [ScreenshotObscureShape.rectangle, .brush, nil])
    func smartRedactionCancellationIgnoresLateResultsAndRejectsAnotherScan(shape: ScreenshotObscureShape?) async throws {
        let image = try #require(makeGradientImage(width: 100, height: 80))
        let model = ScreenshotEditorModel(image: image)
        let gate = ScreenshotSmartRedactionGate()
        let task = try #require(model.redactSensitiveContent { _, _, _, _ in await gate.detect().map { .init(category: .email, rect: $0) } })
        await gate.waitUntilStarted()

        #expect(model.statusMessage == AppLocalization.text("正在查找敏感内容"))
        #expect(model.isSmartRedactionEnabled && model.isRedacting)
        #expect(model.redactSensitiveContent { _, _, _, _ in [] } == nil)
        if let shape {
            model.selectObscureShape(shape)
        } else {
            model.image = NSImage(size: CGSize(width: 120, height: 80))
        }
        #expect(!model.isRecognizing)
        #expect(!model.isSmartRedactionEnabled)
        await gate.resume(with: [CGRect(x: 5, y: 5, width: 40, height: 12)])
        await task.value

        #expect(!model.isSmartRedactionEnabled)
        if let shape { #expect(model.obscureShape == shape) }
        #expect(model.annotations.isEmpty)
        #expect(model.statusMessage == nil)
    }

    @Test
    func smartRedactionDefaultsToMediumBlur() async throws {
        let model = ScreenshotEditorModel(image: try #require(makeGradientImage(width: 100, height: 80)))

        #expect(model.smartRedactionCategories == Set(ScreenshotRedactionCategory.allCases))
        #expect(model.obscureEffect == .blur)
        #expect(ScreenshotSmartRedaction.defaultBlurStrength == 6)
        #expect(model.obscureStrength == 6)

        let task = try #require(model.redactSensitiveContent { _, _, _, _ in
            [.init(category: .phone, rect: CGRect(x: 10, y: 10, width: 20, height: 12))]
        })
        await task.value
        #expect(model.annotations.first?.obscureEffect == .blur)
        #expect(model.annotations.first?.obscureStrength == 6)
    }

    @Test
    func smartRedactionRejectsAnImageWithoutPixels() {
        let model = ScreenshotEditorModel(image: NSImage(size: CGSize(width: 100, height: 80)))

        #expect(model.redactSensitiveContent() == nil)
        #expect(!model.isRecognizing && model.annotations.isEmpty && !model.canUndo)
        #expect(model.isSmartRedactionEnabled)
        #expect(model.statusMessage == AppLocalization.text("无法读取图片"))
    }

    @Test(arguments: ["empty", "cancelled", "failed"])
    func smartRedactionLeavesAnnotationsUnchangedWhenDetectionCannotProduceRegions(outcome: String) async throws {
        let image = try #require(makeGradientImage(width: 100, height: 80))
        let model = ScreenshotEditorModel(image: image)
        let original = ScreenshotAnnotation(kind: .rectangle, rect: CGRect(x: 5, y: 5, width: 30, height: 30))
        model.add(original)
        model.selectObscureShape(.brush)
        let originalAnnotations = model.annotations
        let preview = model.mosaicPreviewImage
        let task = try #require(model.redactSensitiveContent { _, _, _, _ in
            switch outcome {
            case "cancelled": throw CancellationError()
            case "failed": throw CocoaError(.fileReadUnknown)
            default: return []
            }
        })

        await task.value

        #expect(model.annotations == originalAnnotations)
        #expect(model.mosaicPreviewImage === preview)
        #expect(model.canUndo && !model.canRedo)
        #expect(!model.isRecognizing)
        #expect(!model.isRedacting && model.isSmartRedactionEnabled)
        switch outcome {
        case "empty": #expect(model.statusMessage == AppLocalization.text("未找到匹配内容"))
        case "cancelled": #expect(model.statusMessage == nil)
        default: #expect(model.statusMessage?.hasPrefix(AppLocalization.text("智能打码失败：%@", "")) == true)
        }
        model.undo()
        #expect(model.annotations.isEmpty && !model.canUndo)
        #expect(model.isSmartRedactionEnabled)
    }

    @Test(arguments: ScreenshotObscureShape.allCases)
    func undoAndRedoKeepTheLastManualObscureShape(shape: ScreenshotObscureShape) async throws {
        let model = ScreenshotEditorModel(image: try #require(makeGradientImage(width: 100, height: 80)))
        let scan = try #require(model.redactSensitiveContent { _, _, _, _ in
            [.init(category: .phone, rect: CGRect(x: 10, y: 10, width: 30, height: 12))]
        })
        await scan.value
        model.setRedactionCategory(.phone, enabled: false)
        model.selectObscureShape(shape)

        model.undo()
        #expect(model.annotations.map(\.redactionCategory) == [.phone])
        #expect(!model.isSmartRedactionEnabled && model.obscureShape == shape)
        model.redo()
        #expect(model.annotations.isEmpty)
        #expect(!model.isSmartRedactionEnabled && model.obscureShape == shape)
    }

    @Test(arguments: ScreenshotObscureEffect.allCases)
    func redactionMaskKeepsSeparateTextMatchesAndLeavesTheGapUntouched(effect: ScreenshotObscureEffect) async throws {
        let sourceImage = try #require(makeCheckerboardImage(width: 200, height: 100))
        let model = ScreenshotEditorModel(image: sourceImage)
        model.obscureEffect = effect
        model.obscureStrength = 8
        var maskCount = 0
        let makeMask = model.renderingDependencies.makeMaskContext
        model.renderingDependencies.makeMaskContext = { width, height in
            maskCount += 1
            return makeMask(width, height)
        }
        let regions = [CGRect(x: 20, y: 28, width: 50, height: 28), CGRect(x: 130, y: 28, width: 50, height: 28)]
        let task = try #require(model.redactSensitiveContent { _, _, _, _ in
            regions.map { .init(category: .phone, rect: $0) }
        })
        await task.value
        #expect(maskCount == 1)
        let restored = try ScreenshotEditorModel(editData: model.editableStashData(), isLongScreenshot: false)
        #expect(restored.annotations == model.annotations)

        let source = try #require(sourceImage.cgImage(forProposedRect: nil, context: nil, hints: nil))
        let pngData = try #require(model.pngData(requireCompleteRendering: true))
        let resultRepresentation = try #require(NSBitmapImageRep(data: pngData))
        let result = try #require(resultRepresentation.cgImage)
        for point in [CGPoint(x: 10, y: 10), CGPoint(x: 90, y: 42), CGPoint(x: 190, y: 90)] {
            #expect(colorDistance(try #require(pixelColor(in: source, at: point)),
                                  try #require(pixelColor(in: result, at: point))) <= 2)
        }
        let changed = regions.map { CGPoint(x: $0.midX, y: $0.midY) }.allSatisfy { point in
            guard let before = pixelColor(in: source, at: point), let after = pixelColor(in: result, at: point) else {
                return false
            }
            return colorDistance(before, after) > 12
        }
        #expect(changed)
        let restoredPNGData = try #require(restored.pngData(requireCompleteRendering: true))
        let restoredResultRepresentation = try #require(NSBitmapImageRep(data: restoredPNGData))
        let restoredResult = try #require(restoredResultRepresentation.cgImage)
        let restoredChanged = regions.map { CGPoint(x: $0.midX, y: $0.midY) }.allSatisfy { point in
            guard let before = pixelColor(in: source, at: point), let after = pixelColor(in: restoredResult, at: point) else {
                return false
            }
            return colorDistance(before, after) > 12
        }
        #expect(restoredChanged)
    }

    @Test
    func newAnnotationDefaultsUseThreeForStrokeAndSize() {
        let model = ScreenshotEditorModel(image: NSImage(size: CGSize(width: 100, height: 100)))
        let annotation = ScreenshotAnnotation(kind: .rectangle)

        #expect(model.lineWidth == 3)
        #expect(model.fontSize == 14)
        #expect(annotation.lineWidth == 3)
        #expect(annotation.fontSize == 14)
    }

    @Test
    func rotationHandleExtendsAboveTheAnnotationBoundary() {
        #expect(ScreenshotAnnotationGeometry.rotationOffset > 0)
    }

    @Test
    func toolbarWidthShrinksWhenHistoryActionsAreHidden() {
        let full = ScreenshotToolbarLayout.contentWidth(forControlCount: 16)
        let withoutHistory = ScreenshotToolbarLayout.contentWidth(forControlCount: 14)
        #expect(withoutHistory < full)
    }

    @Test
    func screenshotToolPopoverPlacementAvoidsCaptureSelection() {
        let bounds = CGRect(x: 0, y: 0, width: 1_000, height: 800)
        let selection = CGRect(x: 200, y: 120, width: 600, height: 500)
        let toolbarAbove = CGRect(x: 350, y: 40, width: 300, height: ScreenshotToolbarLayout.height)
        let toolbarBelow = CGRect(x: 350, y: 660, width: 300, height: ScreenshotToolbarLayout.height)
        let toolbarCentered = CGRect(x: 350, y: 330, width: 300, height: ScreenshotToolbarLayout.height)

        #expect(ScreenshotToolPopoverPlacement.preferredEdge(
            toolbarFrame: toolbarAbove,
            selectionRect: selection,
            bounds: bounds
        ) == .top)
        #expect(ScreenshotToolPopoverPlacement.preferredEdge(
            toolbarFrame: toolbarBelow,
            selectionRect: selection,
            bounds: bounds
        ) == .bottom)
        #expect(ScreenshotToolPopoverPlacement.preferredEdge(
            toolbarFrame: toolbarCentered,
            selectionRect: selection,
            bounds: bounds
        ) == .top)
        #expect(ScreenshotToolPopoverPlacement.preferredEdge(
            toolbarFrame: toolbarCentered,
            selectionRect: nil,
            bounds: bounds
        ) == .bottom)
    }

    @Test
    func shapeDraftsUseSolidStrokes() {
        #expect(ScreenshotCanvasStyle.draftDashPattern.isEmpty)
    }

    @Test
    func brushAnnotationHitTestingIncludesTheEntireStroke() {
        let brush = ScreenshotAnnotation(
            kind: .brush,
            points: [
                CGPoint(x: 20, y: 40),
                CGPoint(x: 60, y: 40),
                CGPoint(x: 100, y: 40),
            ],
            lineWidth: 3
        )

        #expect(ScreenshotAnnotationGeometry.contains(CGPoint(x: 80, y: 40), in: brush))
    }

    @Test
    func canvasGeometryRoundTripsImagePoints() {
        let geometry = ScreenshotCanvasGeometry(
            canvasSize: CGSize(width: 800, height: 500),
            imageSize: CGSize(width: 1_600, height: 900)
        )
        let source = CGPoint(x: 420, y: 260)
        let rendered = geometry.canvasPoint(from: source)
        let recovered = geometry.imagePoint(from: rendered)

        #expect(abs(recovered.x - source.x) < 0.01)
        #expect(abs(recovered.y - source.y) < 0.01)
    }

    @Test
    func zoomedCanvasGeometryKeepsImagePointsAligned() {
        let geometry = ScreenshotCanvasGeometry(
            canvasSize: CGSize(width: 800, height: 500),
            imageSize: CGSize(width: 1_600, height: 900),
            zoom: 2
        )
        let source = CGPoint(x: 420, y: 260)
        let rendered = geometry.canvasPoint(from: source)
        let recovered = geometry.imagePoint(from: rendered)

        #expect(abs(geometry.scale - 1) < 0.01)
        #expect(geometry.origin.x < 0 || geometry.origin.y < 0)
        #expect(abs(recovered.x - source.x) < 0.01)
        #expect(abs(recovered.y - source.y) < 0.01)
    }

    @Test
    func canvasZoomClampsToItsEditingRange() {
        let range: ClosedRange<CGFloat> = 0.5...4

        #expect(ScreenshotPinnedInteraction.scale(current: 1, magnification: -0.9, range: range) == 0.5)
        #expect(ScreenshotPinnedInteraction.scale(current: 1, magnification: 10, range: range) == 4)
    }

    @Test
    func canvasGeometryClampsPanOffsetToRenderedBounds() {
        let geometry = ScreenshotCanvasGeometry(
            canvasSize: CGSize(width: 800, height: 500),
            imageSize: CGSize(width: 1_600, height: 900),
            zoom: 2,
            offset: CGSize(width: 1_000, height: -1_000)
        )

        #expect(geometry.offset == CGSize(width: 400, height: -200))
        #expect(geometry.origin == CGPoint(x: 0, y: -400))
    }

    @Test
    func resizingSelectionKeepsAnnotationsAnchoredOnScreen() {
        let imageSize = CGSize(width: 400, height: 300)
        let start = CGRect(x: 100, y: 100, width: 400, height: 300)
        let imagePoint = CGPoint(x: 50, y: 60)
        let base = ScreenshotCanvasGeometry.fitting(imageSize: imageSize, in: start, frozenAt: nil)
        let anchor = CGPoint(
            x: start.minX + base.canvasPoint(from: imagePoint).x,
            y: start.minY + base.canvasPoint(from: imagePoint).y
        )

        // Dragging the top-left handle inward shrinks and moves the canvas before the crop lands.
        let shrunk = CGRect(x: 150, y: 140, width: 350, height: 260)
        let frozen = ScreenshotCanvasGeometry.fitting(
            imageSize: imageSize,
            in: shrunk,
            frozenAt: start
        )
        let rendered = frozen.canvasPoint(from: imagePoint)
        #expect(frozen.scale == base.scale)
        #expect(abs(shrunk.minX + rendered.x - anchor.x) < 0.01)
        #expect(abs(shrunk.minY + rendered.y - anchor.y) < 0.01)

        // Dragging it outward reveals more of the screen without moving the annotation either.
        let grown = CGRect(x: 60, y: 70, width: 440, height: 330)
        let grownRendered = ScreenshotCanvasGeometry
            .fitting(imageSize: imageSize, in: grown, frozenAt: start)
            .canvasPoint(from: imagePoint)
        #expect(abs(grown.minX + grownRendered.x - anchor.x) < 0.01)
        #expect(abs(grown.minY + grownRendered.y - anchor.y) < 0.01)

        // Without the frozen mapping the annotation rescales to the in-flight selection, which is the drift being fixed.
        let drifted = ScreenshotCanvasGeometry
            .fitting(imageSize: imageSize, in: shrunk, frozenAt: nil)
            .canvasPoint(from: imagePoint)
        #expect(abs(shrunk.minX + drifted.x - anchor.x) > 1)

        // Releasing the handle crops to the selection and translates annotations: no jump versus the frozen frame.
        let committed = ScreenshotCanvasGeometry
            .fitting(imageSize: shrunk.size, in: shrunk, frozenAt: nil)
            .canvasPoint(from: CGPoint(
                x: imagePoint.x + start.minX - shrunk.minX,
                y: imagePoint.y + start.minY - shrunk.minY
            ))
        #expect(abs(committed.x - rendered.x) < 0.01)
        #expect(abs(committed.y - rendered.y) < 0.01)
    }

    @Test
    func pointerInteractionReportsTwoAxisScrollDeltas() {
        var offsets: [CGSize] = []
        let interactionView = ScreenshotPointerInteractionNSView()
        interactionView.onScrollPan = { offsets.append($0) }

        interactionView.handleScroll(
            deltaX: 12,
            deltaY: -20,
            directionInverted: true,
            precise: true
        )

        #expect(offsets == [CGSize(width: -12, height: 20)])
    }

    @Test
    func emptyOverlayCanvasCommitsGesturesForEveryDrawableTool() async throws {
        let size = CGSize(width: 400, height: 300)
        let selection = CGRect(x: 60, y: 50, width: 220, height: 140)
        let image = try #require(makeGradientImage(width: 400, height: 300))
        let model = ScreenshotEditorModel(image: NSImage(size: selection.size))
        model.tool = .rectangle
        let hostingView = NSHostingView(rootView:
            ScreenshotEditorView(
                model: model,
                selectionState: ScreenshotAnnotationSelectionState(),
                overlayConfiguration: ScreenshotEditorOverlayConfiguration(
                    backgroundImage: image,
                    initialSelection: selection,
                    cropImage: { _ in image }
                ),
                onClose: {},
                onCopy: {},
                onPinToggle: { _ in },
                onLongCapture: {}
            )
            .frame(width: size.width, height: size.height))
        let window = NSWindow(
            contentRect: CGRect(origin: .zero, size: size),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.alphaValue = 0
        window.contentView = hostingView
        for _ in 0..<3 {
            hostingView.layoutSubtreeIfNeeded()
            await Task.yield()
        }
        #expect(hostingView.frame.size == size)
        let interactionView = try #require(
            findSubview(ScreenshotPointerInteractionNSView.self, in: hostingView)
        )
        #expect(interactionView.frame.size == selection.size)

        try sendMouseDrag(
            from: CGPoint(x: 30, y: 30),
            to: CGPoint(x: 120, y: 90),
            through: interactionView,
            in: window
        )

        #expect(model.annotations.count == 1)
        #expect(model.annotations.first?.kind == .rectangle)

        let tools: [(ScreenshotTool, ScreenshotAnnotation.Kind)] = [
            (.ellipse, .ellipse),
            (.brush, .brush),
            (.highlighter, .highlighter),
            (.arrow, .arrow),
            (.number, .number),
        ]
        for (tool, expectedKind) in tools {
            let previousCount = model.annotations.count
            model.tool = tool
            try sendMouseDrag(
                from: CGPoint(x: 35, y: 35),
                to: CGPoint(x: 125, y: 95),
                through: interactionView,
                in: window
            )
            #expect(model.annotations.count == previousCount + 1)
            #expect(model.annotations.last?.kind == expectedKind)
        }

        model.tool = .mosaic
        for (index, shape) in ScreenshotObscureShape.allCases.enumerated() {
            let previousCount = model.annotations.count
            model.obscureShape = shape
            let originX = CGFloat(20 + index * 110)
            try sendMouseDrag(
                from: CGPoint(x: originX, y: 30),
                to: CGPoint(x: originX + 70, y: 100),
                through: interactionView,
                in: window
            )
            #expect(model.annotations.count == previousCount + 1)
            #expect(model.annotations.last?.kind == .mosaic)
            #expect(model.annotations.last?.obscureShape == shape)
        }
    }

    @Test
    func annotationHistorySupportsUndoAndRedo() {
        let model = ScreenshotEditorModel(image: NSImage(size: CGSize(width: 320, height: 200)))
        model.add(ScreenshotAnnotation(kind: .rectangle, rect: CGRect(x: 10, y: 12, width: 80, height: 40)))
        #expect(model.annotations.count == 1)
        #expect(model.canUndo)

        model.undo()
        #expect(model.annotations.isEmpty)
        #expect(model.canRedo)

        model.redo()
        #expect(model.annotations.count == 1)
    }

    @Test
    func cropClampsToDisplayBounds() throws {
        let bytes = Data(repeating: 0xff, count: 16)
        let provider = CGDataProvider(data: bytes as CFData)!
        let image = CGImage(
            width: 2,
            height: 2,
            bitsPerComponent: 8,
            bitsPerPixel: 32,
            bytesPerRow: 8,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.last.rawValue),
            provider: provider,
            decode: nil,
            shouldInterpolate: false,
            intent: .defaultIntent
        )!
        let cropped = try #require(
            ScreenshotCaptureService.image(
                from: image,
                cropInScreenPoints: CGRect(x: -10, y: -10, width: 40, height: 40),
                screenSize: CGSize(width: 20, height: 20)
            )
        )
        #expect(cropped.size == CGSize(width: 20, height: 20))
    }

    @Test
    func fullScreenCropPreservesLogicalSizeAndAllBackingPixels() throws {
        let source = try #require(makeGradientImage(width: 400, height: 200))
        let cgImage = try #require(source.cgImage(forProposedRect: nil, context: nil, hints: nil))
        let cropped = try #require(ScreenshotCaptureService.image(
            from: cgImage,
            cropInScreenPoints: CGRect(x: 0, y: 0, width: 200, height: 100),
            screenSize: CGSize(width: 200, height: 100)
        ))
        let croppedCGImage = try #require(
            cropped.cgImage(forProposedRect: nil, context: nil, hints: nil)
        )

        #expect(cropped.size == CGSize(width: 200, height: 100))
        #expect(croppedCGImage.width == 400)
        #expect(croppedCGImage.height == 200)
    }

    @Test
    func editorWindowRoutesEnterToCopyAndEscapeToCancel() throws {
        let window = ScreenshotEditorWindow(
            contentRect: CGRect(x: 0, y: 0, width: 320, height: 200),
            styleMask: [.titled],
            backing: .buffered,
            defer: false
        )
        window.alphaValue = 0
        var confirmCount = 0
        var cancelCount = 0
        window.onConfirm = { confirmCount += 1 }
        window.onCancelEditing = { cancelCount += 1 }

        let enter = try #require(keyEvent(keyCode: UInt16(kVK_Return), characters: "\r"))
        let escape = try #require(keyEvent(keyCode: UInt16(kVK_Escape), characters: "\u{1b}"))

        #expect(window.performKeyEquivalent(with: enter))
        #expect(confirmCount == 1)
        #expect(cancelCount == 0)

        #expect(window.performKeyEquivalent(with: escape))
        #expect(confirmCount == 1)
        #expect(cancelCount == 1)
    }

    @Test
    func editorWindowRoutesCommandZToUndoAndCommandShiftZToRedo() throws {
        let window = ScreenshotEditorWindow(
            contentRect: CGRect(x: 0, y: 0, width: 320, height: 200),
            styleMask: [.titled],
            backing: .buffered,
            defer: false
        )
        window.alphaValue = 0
        var undoCount = 0
        var redoCount = 0
        window.onUndo = { undoCount += 1 }
        window.onRedo = { redoCount += 1 }

        let undo = try #require(keyEvent(
            keyCode: UInt16(kVK_ANSI_Z),
            characters: "z",
            modifiers: [.command]
        ))
        let redo = try #require(keyEvent(
            keyCode: UInt16(kVK_ANSI_Z),
            characters: "Z",
            modifiers: [.command, .shift]
        ))

        #expect(window.performKeyEquivalent(with: undo))
        #expect(undoCount == 1)
        #expect(redoCount == 0)

        #expect(window.performKeyEquivalent(with: redo))
        #expect(undoCount == 1)
        #expect(redoCount == 1)
    }

    @Test
    func editorWindowRoutesRecordedToolShortcutsWithoutChangingBuiltInKeys() throws {
        let window = ScreenshotEditorWindow(
            contentRect: CGRect(x: 0, y: 0, width: 320, height: 200),
            styleMask: [.titled],
            backing: .buffered,
            defer: false
        )
        window.alphaValue = 0
        var selectedKeys: [(UInt32, UInt32)] = []
        var undoCount = 0
        window.onToolHotkey = { keyCode, modifiers in
            selectedKeys.append((keyCode, modifiers))
            return keyCode == UInt32(kVK_ANSI_4) && modifiers == UInt32(controlKey)
        }
        window.onUndo = { undoCount += 1 }

        let tool = try #require(keyEvent(
            keyCode: UInt16(kVK_ANSI_4), characters: "4", modifiers: [.control]
        ))
        let unrelated = try #require(keyEvent(
            keyCode: UInt16(kVK_ANSI_4), characters: "4", modifiers: [.control, .shift]
        ))
        let undo = try #require(keyEvent(
            keyCode: UInt16(kVK_ANSI_Z), characters: "z", modifiers: [.command]
        ))

        #expect(window.performKeyEquivalent(with: tool))
        #expect(selectedKeys.count == 1)
        #expect(selectedKeys.first?.0 == UInt32(kVK_ANSI_4))
        #expect(selectedKeys.first?.1 == UInt32(controlKey))
        #expect(!window.performKeyEquivalent(with: unrelated))
        #expect(selectedKeys.count == 2)
        #expect(window.performKeyEquivalent(with: undo))
        #expect(undoCount == 1)
        #expect(selectedKeys.count == 2)
    }

    @Test
    func editorWindowDispatchesDefaultToolShortcutsFromWindowEvents() throws {
        let window = ScreenshotEditorWindow(
            contentRect: CGRect(x: 0, y: 0, width: 320, height: 200),
            styleMask: [.titled],
            backing: .buffered,
            defer: false
        )
        window.alphaValue = 0
        var selected: [ScreenshotTool] = []
        window.onToolHotkey = { keyCode, modifiers in
            guard let tool = ScreenshotTool.matchingShortcut(
                keyCode: keyCode,
                modifiers: modifiers,
                hotkeys: ScreenshotHotkeyDefaults.tools
            ) else { return false }
            selected.append(tool)
            return true
        }

        for tool in ScreenshotTool.allCases {
            let hotkey = try #require(ScreenshotHotkeyDefaults.tools[tool.rawValue])
            #expect(hotkey.carbonModifiers == UInt32(controlKey))
            let event = try #require(NSEvent.keyEvent(
                with: .keyDown,
                location: .zero,
                modifierFlags: [.control],
                timestamp: 0,
                windowNumber: window.windowNumber,
                context: nil,
                characters: hotkey.keyDisplayName,
                charactersIgnoringModifiers: hotkey.keyDisplayName,
                isARepeat: false,
                keyCode: UInt16(hotkey.keyCode)
            ))
            window.sendEvent(event)
        }

        #expect(selected == ScreenshotTool.allCases)
        let retired = try #require(keyEvent(
            keyCode: UInt16(kVK_ANSI_6), characters: "6", modifiers: [.control, .shift]
        ))
        #expect(!window.performKeyEquivalent(with: retired))
        #expect(selected == ScreenshotTool.allCases)
    }

    @Test
    func editorWindowRoutesUnmodifiedToolShortcutsThroughKeyDown() throws {
        let window = ScreenshotEditorWindow(
            contentRect: CGRect(x: 0, y: 0, width: 320, height: 200),
            styleMask: [.titled],
            backing: .buffered,
            defer: false
        )
        window.alphaValue = 0
        let hotkeys = ["rectangle": VoiceInputHotkeyPreset(
            keyCode: UInt32(kVK_ANSI_R),
            carbonModifiers: 0,
            keyDisplayName: "R"
        )]
        var selected: [ScreenshotTool] = []
        window.onToolHotkey = { keyCode, modifiers in
            guard let tool = ScreenshotTool.matchingShortcut(
                keyCode: keyCode, modifiers: modifiers, hotkeys: hotkeys
            ) else { return false }
            selected.append(tool)
            return true
        }

        window.keyDown(with: try #require(keyEvent(keyCode: UInt16(kVK_ANSI_R), characters: "r")))
        #expect(selected == [.rectangle])
    }

    @Test
    func editorWindowRoutesModifierOnlyShortcutOnlyForItsOwnPress() throws {
        let window = ScreenshotEditorWindow(
            contentRect: CGRect(x: 0, y: 0, width: 320, height: 200),
            styleMask: [.titled],
            backing: .buffered,
            defer: false
        )
        window.alphaValue = 0
        let hotkeys = ["rectangle": VoiceInputHotkeyPreset(
            keyCode: UInt32(kVK_Control),
            carbonModifiers: UInt32(controlKey),
            keyDisplayName: "L⌃",
            modifierSides: [.leftControl]
        )]
        var selected: [ScreenshotTool] = []
        window.onToolHotkey = { keyCode, modifiers in
            guard let tool = ScreenshotTool.matchingShortcut(
                keyCode: keyCode, modifiers: modifiers, hotkeys: hotkeys
            ) else { return false }
            selected.append(tool)
            return true
        }

        let events: [(UInt16, UInt, Int)] = [
            (UInt16(kVK_Control), NSEvent.ModifierFlags.control.rawValue | 0x1, 1),
            (UInt16(kVK_RightControl), NSEvent.ModifierFlags.control.rawValue | 0x2001, 1),
            (UInt16(kVK_Control), NSEvent.ModifierFlags.control.rawValue | 0x2000, 1),
            (UInt16(kVK_RightControl), 0, 1),
            (UInt16(kVK_RightControl), NSEvent.ModifierFlags.control.rawValue | 0x2000, 1),
            (UInt16(kVK_Control), NSEvent.ModifierFlags.control.rawValue | 0x2001, 1),
            (UInt16(kVK_RightControl), NSEvent.ModifierFlags.control.rawValue | 0x1, 1),
            (UInt16(kVK_Control), 0, 1),
            (UInt16(kVK_Control), NSEvent.ModifierFlags.control.rawValue | 0x1, 2),
            (UInt16(kVK_Control), 0, 2),
        ]
        for (keyCode, flags, expectedCount) in events {
            let event = try #require(NSEvent.keyEvent(
                with: .flagsChanged,
                location: .zero,
                modifierFlags: NSEvent.ModifierFlags(rawValue: flags),
                timestamp: 0,
                windowNumber: window.windowNumber,
                context: nil,
                characters: "",
                charactersIgnoringModifiers: "",
                isARepeat: false,
                keyCode: keyCode
            ))
            window.flagsChanged(with: event)
            #expect(selected.count == expectedCount, "keyCode=\(keyCode), flags=\(flags)")
        }
    }

    @Test
    func editorWindowLeavesToolShortcutsWithAnActiveTextEditor() throws {
        let window = ScreenshotEditorWindow(
            contentRect: CGRect(x: 0, y: 0, width: 320, height: 200),
            styleMask: [.titled],
            backing: .buffered,
            defer: false
        )
        window.alphaValue = 0
        let text = NSTextView(frame: CGRect(x: 0, y: 0, width: 200, height: 100))
        window.contentView = text
        #expect(window.makeFirstResponder(text))
        var selected = false
        window.onToolHotkey = { _, _ in selected = true; return true }
        let event = try #require(keyEvent(
            keyCode: UInt16(kVK_ANSI_5), characters: "5", modifiers: []
        ))

        _ = window.performKeyEquivalent(with: event)
        #expect(!selected)
    }

    @Test
    func screenshotToolShortcutsFollowSavedSettingsAndIgnoreUnassignedKeys() {
        var hotkeys = ScreenshotHotkeyDefaults.tools
        #expect(ScreenshotTool.matchingShortcut(
            keyCode: UInt32(kVK_ANSI_3),
            modifiers: UInt32(controlKey),
            hotkeys: hotkeys
        ) == .rectangle)
        #expect(ScreenshotTool.matchingShortcut(
            keyCode: UInt32(kVK_ANSI_3),
            modifiers: UInt32(controlKey | shiftKey),
            hotkeys: hotkeys
        ) == nil)
        #expect(ScreenshotTool.matchingShortcut(
            keyCode: UInt32(kVK_ANSI_3),
            modifiers: UInt32(optionKey),
            hotkeys: hotkeys
        ) == nil)

        hotkeys["rectangle"] = VoiceInputHotkeyPreset(
            keyCode: UInt32(kVK_ANSI_R),
            carbonModifiers: UInt32(optionKey),
            keyDisplayName: "R"
        )
        #expect(ScreenshotTool.matchingShortcut(
            keyCode: UInt32(kVK_ANSI_3),
            modifiers: UInt32(controlKey),
            hotkeys: hotkeys
        ) == nil)
        #expect(ScreenshotTool.matchingShortcut(
            keyCode: UInt32(kVK_ANSI_R),
            modifiers: UInt32(optionKey),
            hotkeys: hotkeys
        ) == .rectangle)
        #expect(ScreenshotTool.matchingShortcut(
            keyCode: UInt32(kVK_ANSI_R),
            modifiers: UInt32(optionKey),
            hotkeys: [:]
        ) == nil)

        hotkeys["emoji"] = VoiceInputHotkeyPreset(
            keyCode: UInt32(kVK_ANSI_5),
            carbonModifiers: UInt32(controlKey | shiftKey),
            keyDisplayName: "5"
        )
        #expect(ScreenshotTool.matchingShortcut(
            keyCode: UInt32(kVK_ANSI_5),
            modifiers: UInt32(controlKey | shiftKey),
            hotkeys: hotkeys
        ) == nil)
    }

    @Test
    func screenshotShortcutRecorderCanRejectEditorReservedKeys() throws {
        let reserved: [(UInt32, UInt32, String)] = [
            (UInt32(kVK_Return), 0, "复制"),
            (UInt32(kVK_ANSI_KeypadEnter), 0, "复制"),
            (UInt32(kVK_Escape), 0, "关闭"),
            (UInt32(kVK_Delete), 0, "删除"),
            (UInt32(kVK_ForwardDelete), 0, "删除"),
            (UInt32(kVK_ANSI_Z), UInt32(cmdKey), "撤销"),
            (UInt32(kVK_ANSI_Z), UInt32(cmdKey | shiftKey), "重做"),
            (UInt32(kVK_ANSI_S), UInt32(cmdKey), "保存"),
            (UInt32(kVK_ANSI_C), UInt32(cmdKey), "复制"),
        ]
        for (keyCode, modifiers, action) in reserved {
            let hotkey = VoiceInputHotkeyPreset(
                keyCode: keyCode,
                carbonModifiers: modifiers,
                keyDisplayName: "key"
            )
            #expect(ScreenshotEditorWindow.reservedAction(for: hotkey) == action)
        }
        let rectangle = try #require(ScreenshotHotkeyDefaults.tools["rectangle"])
        #expect(ScreenshotEditorWindow.reservedAction(for: rectangle) == nil)
    }

    @Test
    func screenshotShortcutRecordingRejectsAnotherScreenshotAction() throws {
        var settings = FeatureSettings.default
        let editorHotkeys: [(SettingsView.ScreenshotHotkeyAction, VoiceInputHotkeyPreset)] = [
            (.pin, settings.screenshotPinHotkey),
            (.stash, settings.screenshotStashHotkey),
            (.editorLongCapture, settings.screenshotEditorLongHotkey),
            (.smartRegion, try #require(settings.screenshotToolHotkeys[ScreenshotHotkeyDefaults.smartRegionID])),
        ]
        for (action, hotkey) in editorHotkeys {
            #expect(SettingsView.conflictingScreenshotAction(
                for: hotkey,
                action: .tool(.rectangle),
                in: settings
            ) == action)
            #expect(SettingsView.conflictingScreenshotAction(
                for: hotkey,
                action: action,
                in: settings
            ) == nil)
        }
        #expect(SettingsView.conflictingScreenshotAction(
            for: settings.screenshotHotkey, action: .capture, in: settings
        ) == nil)
        #expect(SettingsView.conflictingScreenshotAction(
            for: settings.screenshotLongHotkey, action: .longCapture, in: settings
        ) == nil)

        let custom = VoiceInputHotkeyPreset(
            keyCode: UInt32(kVK_ANSI_R),
            carbonModifiers: UInt32(optionKey),
            keyDisplayName: "R"
        )
        settings.screenshotToolHotkeys["rectangle"] = custom
        #expect(SettingsView.conflictingScreenshotAction(
            for: custom,
            action: .tool(.ellipse),
            in: settings
        ) == .tool(.rectangle))
        #expect(SettingsView.conflictingScreenshotAction(
            for: custom,
            action: .tool(.rectangle),
            in: settings
        ) == nil)
    }

    @Test
    func screenshotShortcutLabelsExistInEveryLanguage() throws {
        let localizationRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Resources/Localization")
        let keys = ["工具", "长截图", "%@快捷键与%@冲突，请修改其中一个"]
            + ScreenshotTool.allCases.map(\.title)

        #expect(AppLanguage.allCases.count == 17)
        for language in AppLanguage.allCases {
            let file = localizationRoot.appendingPathComponent("\(language.rawValue).lproj/Localizable.strings")
            let table = try #require(NSDictionary(contentsOf: file) as? [String: String])
            for key in keys {
                let translation = try #require(table[key], "\(language.rawValue) missing \(key)")
                #expect(!translation.isEmpty)
                #expect(translation.components(separatedBy: "%@").count == key.components(separatedBy: "%@").count)
                #expect(AppLocalization.string(key, language: language) == translation)
            }
        }
        #expect(AppLocalization.string("长截图", language: .english) == "Scrolling capture")
        #expect(AppLocalization.string("长截图", language: .arabic) == "لقطة شاشة بالتمرير")
    }

    @Test
    func editorWindowRoutesBackspaceAndDeleteToRemoveAnnotation() throws {
        let window = ScreenshotEditorWindow(
            contentRect: CGRect(x: 0, y: 0, width: 320, height: 200),
            styleMask: [.titled],
            backing: .buffered,
            defer: false
        )
        window.alphaValue = 0
        var deleteCount = 0
        window.onDelete = {
            deleteCount += 1
            return true
        }

        let backspace = try #require(keyEvent(keyCode: UInt16(kVK_Delete), characters: "\u{7f}"))
        let forwardDelete = try #require(keyEvent(keyCode: UInt16(kVK_ForwardDelete), characters: "\u{f728}"))

        #expect(window.performKeyEquivalent(with: backspace))
        #expect(deleteCount == 1)

        #expect(window.performKeyEquivalent(with: forwardDelete))
        #expect(deleteCount == 2)
    }

    @Test
    func editorWindowLeavesDeleteUnconsumedWithoutDeleteHandler() throws {
        let window = ScreenshotEditorWindow(
            contentRect: CGRect(x: 0, y: 0, width: 320, height: 200),
            styleMask: [.titled],
            backing: .buffered,
            defer: false
        )
        window.alphaValue = 0
        let backspace = try #require(keyEvent(keyCode: UInt16(kVK_Delete), characters: "\u{7f}"))
        let forwardDelete = try #require(keyEvent(keyCode: UInt16(kVK_ForwardDelete), characters: "\u{f728}"))

        #expect(!window.performKeyEquivalent(with: backspace))
        #expect(!window.performKeyEquivalent(with: forwardDelete))

        window.onDelete = { false }
        #expect(!window.performKeyEquivalent(with: backspace))
        #expect(!window.performKeyEquivalent(with: forwardDelete))
    }

    @Test
    func selectedAnnotationCanBeDeletedAndUndone() {
        let model = ScreenshotEditorModel(image: NSImage(size: CGSize(width: 320, height: 200)))
        let annotationID = UUID()
        model.add(ScreenshotAnnotation(
            id: annotationID,
            kind: .rectangle,
            rect: CGRect(x: 20, y: 20, width: 80, height: 60)
        ))
        let selectionState = ScreenshotAnnotationSelectionState()
        selectionState.selectedAnnotationID = annotationID
        #expect(model.annotations.count == 1)

        #expect(selectionState.deleteSelectedAnnotation(from: model))
        #expect(model.annotations.isEmpty)
        #expect(model.canUndo)
        #expect(selectionState.selectedAnnotationID == nil)

        model.undo()
        #expect(model.annotations.count == 1)
        #expect(model.annotations.first?.id == annotationID)
    }

    @Test
    func startingAnotherAnnotationDeselectsTheCurrentAnnotation() async throws {
        let size = CGSize(width: 400, height: 300)
        let selection = CGRect(x: 60, y: 50, width: 220, height: 140)
        let image = try #require(makeGradientImage(width: 400, height: 300))
        let model = ScreenshotEditorModel(image: NSImage(size: selection.size))
        let selectedArrow = ScreenshotAnnotation(
            kind: .arrow,
            points: [CGPoint(x: 170, y: 110), CGPoint(x: 200, y: 110)]
        )
        model.add(selectedArrow)
        let selectionState = ScreenshotAnnotationSelectionState()
        selectionState.selectedAnnotationID = selectedArrow.id
        model.tool = .rectangle

        let hostingView = NSHostingView(rootView:
            ScreenshotEditorView(
                model: model,
                selectionState: selectionState,
                overlayConfiguration: ScreenshotEditorOverlayConfiguration(
                    backgroundImage: image,
                    initialSelection: selection,
                    cropImage: { _ in image }
                ),
                onClose: {},
                onCopy: {},
                onPinToggle: { _ in },
                onLongCapture: {}
            )
            .frame(width: size.width, height: size.height))
        let window = NSWindow(
            contentRect: CGRect(origin: .zero, size: size),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.alphaValue = 0
        window.contentView = hostingView
        for _ in 0..<3 {
            hostingView.layoutSubtreeIfNeeded()
            await Task.yield()
        }
        let interactionView = try #require(
            findSubview(ScreenshotPointerInteractionNSView.self, in: hostingView)
        )

        try sendMouseDrag(
            from: CGPoint(x: 30, y: 30),
            to: CGPoint(x: 120, y: 90),
            through: interactionView,
            in: window
        )

        #expect(selectionState.selectedAnnotationID == nil)
        #expect(model.annotations.last?.kind == .rectangle)
    }

    @Test(arguments: [ScreenshotAnnotation.Kind.rectangle, .ellipse])
    func shapeColorsStayIndependentInExportsAndHistory(kind: ScreenshotAnnotation.Kind) throws {
        let image = try #require(makeGradientImage(width: 100, height: 100))
        let model = ScreenshotEditorModel(image: image)
        let rect = CGRect(x: 20, y: 20, width: 60, height: 60)
        let shape = ScreenshotAnnotation(kind: kind, rect: rect)
        #expect(shape.color == ScreenshotRGBA(red: 1, green: 0.25, blue: 0.2))
        #expect(model.fillColor == nil)
        model.add(shape)
        let legacy = try model.editableStashData()
        var propertyList = try #require(
            PropertyListSerialization.propertyList(from: legacy, format: nil) as? [String: Any]
        )
        var storedAnnotations = try #require(propertyList["annotations"] as? [[String: Any]])
        for index in storedAnnotations.indices {
            storedAnnotations[index].removeValue(forKey: "fillColor")
        }
        propertyList["annotations"] = storedAnnotations
        let strippedLegacy = try PropertyListSerialization.data(
            fromPropertyList: propertyList, format: .binary, options: 0
        )
        let restored = try ScreenshotEditorModel(editData: strippedLegacy, isLongScreenshot: false)
        let restoredShape = try #require(restored.annotations.first)
        #expect(restoredShape.fillColor == nil)
        func pixel(_ x: Int, _ y: Int) throws -> NSColor {
            let data = try #require(model.pngData())
            let bitmap = try #require(NSBitmapImageRep(data: data))
            return try #require(bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB))
        }
        let background = try pixel(50, 50)
        let borderX = 20
        let red = try pixel(borderX, 50)
        #expect(red.redComponent > 0.9)
        #expect(red.redComponent > red.greenComponent && red.greenComponent > red.blueComponent)
        model.applySelectedFill(to: shape.id, fillColor: .white)
        #expect(try pixel(borderX, 50) == red)
        #expect(try pixel(50, 50) != background)
        model.applySelectedStyle(to: shape.id, color: .black)
        #expect(try pixel(50, 50).redComponent > 0.98)
        #expect(try pixel(borderX, 50).redComponent < 0.02)
        let saved = try ScreenshotEditorModel(editData: model.editableStashData(), isLongScreenshot: false)
        #expect(saved.annotations.first?.fillColor == .white)
        model.applySelectedFill(to: shape.id, fillColor: nil)
        #expect(try pixel(50, 50) == background)
        model.undo()
        #expect(model.annotations.first?.fillColor == .white)
        #expect(model.annotations.first?.color == .black)
        model.redo()
        #expect(model.annotations.first?.fillColor == nil)
    }

    @Test
    func ellipseStrokeDoesNotOverflowItsAnnotationBounds() throws {
        let image = try #require(makeGradientImage(width: 100, height: 80))
        let baselineModel = ScreenshotEditorModel(image: image)
        let baselineData = try #require(baselineModel.pngData())
        let model = ScreenshotEditorModel(image: image)
        model.add(ScreenshotAnnotation(
            kind: .ellipse,
            rect: CGRect(x: 20, y: 20, width: 60, height: 40),
            lineWidth: 8
        ))
        let annotatedData = try #require(model.pngData())
        let baselineBitmap = try #require(NSBitmapImageRep(data: baselineData))
        let annotatedBitmap = try #require(NSBitmapImageRep(data: annotatedData))
        let baseline = try #require(baselineBitmap.colorAt(x: 17, y: 40)?.usingColorSpace(.sRGB))
        let annotated = try #require(annotatedBitmap.colorAt(x: 17, y: 40)?.usingColorSpace(.sRGB))
        #expect(annotated == baseline, "Ellipse stroke must stay within its annotation bounds")
    }

    @Test
    func transparentShapeBorderKeepsFillAndEditableStashState() throws {
        let image = try #require(makeGradientImage(width: 100, height: 100))
        let model = ScreenshotEditorModel(image: image)
        let shape = ScreenshotAnnotation(
            kind: .rectangle,
            rect: CGRect(x: 20, y: 20, width: 60, height: 60),
            color: ScreenshotRGBA(red: 1, green: 0.25, blue: 0.2, alpha: 0),
            fillColor: .white
        )
        model.add(shape)
        func pixel(_ x: Int, _ y: Int) throws -> NSColor {
            let data = try #require(model.pngData())
            let bitmap = try #require(NSBitmapImageRep(data: data))
            return try #require(bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB))
        }
        #expect(try pixel(50, 50).redComponent > 0.98)
        #expect(try pixel(20, 50).redComponent > 0.98)
        let saved = try ScreenshotEditorModel(editData: model.editableStashData(), isLongScreenshot: false)
        #expect(saved.annotations.first?.color.alpha == 0)
        #expect(saved.annotations.first?.fillColor == .white)

        model.applySelectedFill(to: shape.id, fillColor: nil)
        let backgroundData = try #require(ScreenshotEditorModel(image: image).pngData())
        let backgroundBitmap = try #require(NSBitmapImageRep(data: backgroundData))
        let background = try #require(backgroundBitmap.colorAt(x: 20, y: 50)?.usingColorSpace(.sRGB))
        #expect(try pixel(20, 50) == background)
    }

    @Test
    func smartRectangleUsesFillWithoutChangingHighlighter() throws {
        let model = ScreenshotEditorModel(image: NSImage(size: CGSize(width: 120, height: 80)))
        let rows = [CGRect(x: 10, y: 10, width: 80, height: 20), CGRect(x: 10, y: 30, width: 40, height: 20)]
        model.fillColor = .black
        #expect(model.outlineAnnotation(in: rows)?.fillColor == .black)
        model.tool = .highlighter
        let highlight = try #require(model.outlineAnnotation(in: rows))
        model.add(highlight)
        model.applySelectedFill(to: highlight.id, fillColor: .black)
        #expect(model.annotations.first?.fillColor == nil)
    }

    @Test
    func paletteContainsDeterministicPrimaryAndGrayscaleSwatches() {
        let colors = ScreenshotEditorView.paletteColors
        #expect(colors.count == 120)
        #expect(colors.allSatisfy {
            $0.red.isFinite && $0.green.isFinite && $0.blue.isFinite && $0.alpha == 1
        })
        let hexValues = Set(colors.map(\.hex))
        for expected in ["#000000", "#FFFFFF", "#FF0000", "#00FF00", "#0000FF"] {
            #expect(hexValues.contains(expected), "Palette must include \(expected)")
        }
    }

    @Test
    func editableStashRejectsNonfiniteFillColor() throws {
        let image = try #require(makeGradientImage(width: 80, height: 60))
        let model = ScreenshotEditorModel(image: image)
        model.add(ScreenshotAnnotation(
            kind: .rectangle,
            rect: CGRect(x: 10, y: 10, width: 30, height: 20),
            fillColor: .white
        ))
        let stashData = try model.editableStashData()
        var propertyList = try #require(
            PropertyListSerialization.propertyList(from: stashData, format: nil) as? [String: Any]
        )
        var storedAnnotations = try #require(propertyList["annotations"] as? [[String: Any]])
        storedAnnotations[0]["fillColor"] = [
            "red": Double.nan, "green": 0.5, "blue": 0.5, "alpha": 1.0,
        ]
        propertyList["annotations"] = storedAnnotations
        let malformed = try PropertyListSerialization.data(
            fromPropertyList: propertyList, format: .binary, options: 0
        )
        #expect(throws: CocoaError.self) {
            _ = try ScreenshotEditorModel(editData: malformed, isLongScreenshot: false)
        }
    }

    @Test
    func selectedShapesAndTextApplyStyleChangesImmediately() {
        let model = ScreenshotEditorModel(image: NSImage(size: CGSize(width: 320, height: 200)))
        let rectangle = ScreenshotAnnotation(kind: .rectangle, rect: CGRect(x: 10, y: 10, width: 40, height: 40))
        let ellipse = ScreenshotAnnotation(kind: .ellipse, rect: CGRect(x: 60, y: 10, width: 40, height: 40))
        let arrow = ScreenshotAnnotation(kind: .arrow, points: [CGPoint(x: 110, y: 20), CGPoint(x: 150, y: 40)])
        let text = ScreenshotAnnotation(kind: .text, points: [CGPoint(x: 20, y: 80)], text: "文字")
        [rectangle, ellipse, arrow, text].forEach { model.add($0) }

        model.applySelectedStyle(to: rectangle.id, lineWidth: 8)
        model.applySelectedStyle(to: ellipse.id, lineWidth: 6)
        model.applySelectedStyle(to: arrow.id, lineWidth: 10)
        model.applySelectedStyle(to: text.id, fontSize: 32)

        #expect(model.annotations.first(where: { $0.id == rectangle.id })?.lineWidth == 8)
        #expect(model.annotations.first(where: { $0.id == ellipse.id })?.lineWidth == 6)
        #expect(model.annotations.first(where: { $0.id == arrow.id })?.lineWidth == 10)
        #expect(model.annotations.first(where: { $0.id == text.id })?.fontSize == 32)
    }

    @Test
    func selectingArrowLoadsAndAppliesLineWidthChanges() async throws {
        let model = ScreenshotEditorModel(image: NSImage(size: CGSize(width: 320, height: 200)))
        let arrow = ScreenshotAnnotation(
            kind: .arrow,
            points: [CGPoint(x: 30, y: 40), CGPoint(x: 150, y: 100)],
            lineWidth: 7
        )
        model.add(arrow)
        let selectionState = ScreenshotAnnotationSelectionState()
        let suiteName = "zisla-selected-arrow-line-width-\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let host = NSHostingView(rootView: ScreenshotEditorView(
            model: model,
            selectionState: selectionState,
            settingsStore: FeatureSettingsStore(defaults: defaults),
            onClose: {}, onCopy: {}, onPinToggle: { _ in }, onLongCapture: {}
        ).frame(width: 640, height: 420))
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 640, height: 420),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.alphaValue = 0
        window.contentView = host
        defer { window.contentView = nil }
        for _ in 0..<3 {
            host.layoutSubtreeIfNeeded()
            await Task.yield()
        }

        selectionState.selectedAnnotationID = arrow.id
        for _ in 0..<3 {
            host.layoutSubtreeIfNeeded()
            await Task.yield()
        }
        #expect(model.lineWidth == 7)
        model.lineWidth = 11
        for _ in 0..<3 {
            host.layoutSubtreeIfNeeded()
            await Task.yield()
        }
        #expect(model.annotations.first?.lineWidth == 11)
    }

    @Test
    func selectedTextAppliesColorAndFontSizeImmediately() {
        let model = ScreenshotEditorModel(image: NSImage(size: CGSize(width: 320, height: 200)))
        let text = ScreenshotAnnotation(
            kind: .text,
            points: [CGPoint(x: 20, y: 80)],
            text: "文字",
            color: .black
        )
        model.add(text)

        model.applySelectedStyle(to: text.id, color: .white, fontSize: 32)

        let updated = model.annotations.first(where: { $0.id == text.id })
        #expect(updated?.color == .white)
        #expect(updated?.fontSize == 32)
    }

    @Test
    func inlineTextLayoutExpandsUntilScreenshotRightEdge() {
        let availableWidth = ScreenshotInlineTextLayout.width(from: 90, to: 320)
        let initialWidth = ScreenshotInlineTextLayout.width(
            for: "",
            fontSize: 14,
            from: 90,
            to: 320
        )
        let expandedWidth = ScreenshotInlineTextLayout.width(
            for: "输入文字输入文字",
            fontSize: 14,
            from: 90,
            to: 320
        )
        let fullWidth = ScreenshotInlineTextLayout.width(
            for: String(repeating: "输入文字", count: 10),
            fontSize: 14,
            from: 90,
            to: 320
        )
        let singleLineHeight = ScreenshotInlineTextLayout.contentHeight(
            for: "输入文字",
            fontSize: 14,
            width: initialWidth
        )
        let wrappedHeight = ScreenshotInlineTextLayout.contentHeight(
            for: String(repeating: "输入文字", count: 10),
            fontSize: 14,
            width: fullWidth
        )
        let enteredNewlineHeight = ScreenshotInlineTextLayout.contentHeight(
            for: "输入文字\n输入文字",
            fontSize: 14,
            width: initialWidth
        )

        #expect(initialWidth < availableWidth)
        #expect(expandedWidth > initialWidth)
        #expect(expandedWidth < availableWidth)
        #expect(fullWidth == availableWidth)
        #expect(wrappedHeight > singleLineHeight)
        #expect(enteredNewlineHeight > singleLineHeight)
    }

    @Test
    func selectedAnnotationIsNotDeletedWhileInlineTextIsEditing() {
        let model = ScreenshotEditorModel(image: NSImage(size: CGSize(width: 320, height: 200)))
        let annotationID = UUID()
        model.add(ScreenshotAnnotation(
            id: annotationID,
            kind: .text,
            points: [CGPoint(x: 40, y: 40)],
            text: "待编辑"
        ))
        let selectionState = ScreenshotAnnotationSelectionState()
        selectionState.selectedAnnotationID = annotationID
        selectionState.isInlineTextEditing = true

        #expect(!selectionState.deleteSelectedAnnotation(from: model))
        #expect(model.annotations.map(\.id) == [annotationID])

        selectionState.isInlineTextEditing = false
        #expect(selectionState.deleteSelectedAnnotation(from: model))
        #expect(model.annotations.isEmpty)
    }

    @Test
    func editorControllerStartsAsBorderlessScreenOverlay() throws {
        let image = try #require(makeGradientImage(width: 320, height: 200))
        let cgImage = try #require(image.cgImage(forProposedRect: nil, context: nil, hints: nil))
        let controller = ScreenshotEditorWindowController(
            image: image,
            screenImage: image,
            screenCGImage: cgImage,
            screen: nil,
            captureRect: CGRect(x: 20, y: 20, width: 160, height: 100),
            capturedApplication: nil,
            onClose: {}
        )
        let window = try #require(controller.window)
        window.alphaValue = 0

        #expect(window.styleMask.contains(.borderless))
        #expect(!window.styleMask.contains(.titled))
        #expect(window.level == .screenSaver)
        #expect(window.frame.size == image.size)
        #expect(window.contentView?.acceptsFirstMouse(for: nil) == true)
    }

    @Test
    func selectionControllerCreatesOneOverlayPerScreenAndTearsThemDownTogether() async throws {
        let screen = try #require(NSScreen.screens.first)
        let image = try #require(makeGradientImage(width: 32, height: 20))
        let cgImage = try #require(image.cgImage(forProposedRect: nil, context: nil, hints: nil))
        var cancellationCount = 0
        var presentedPanels: [ScreenshotSelectionPanel] = []
        let controller = ScreenshotSelectionController(
            captureScreen: { _ in (image, cgImage, nil) },
            presentPanels: { presentedPanels = $0 }
        )
        controller.onCancelled = { cancellationCount += 1 }

        await controller.start(on: [screen, screen])
        #expect(controller.selectionWindowCount == 2)
        #expect(presentedPanels.count == 2)
        #expect(presentedPanels.allSatisfy { $0.screen === screen })
        #expect(presentedPanels.allSatisfy { $0.frame == screen.frame })

        controller.cancel()
        #expect(controller.selectionWindowCount == 0)
        #expect(cancellationCount == 1)

        controller.cancel()
        #expect(cancellationCount == 1)
    }

    @Test
    func selectionControllerCapturesEveryScreenBeforePreparingPresentation() async throws {
        let screen = try #require(NSScreen.screens.first)
        let image = try #require(makeGradientImage(width: 32, height: 20))
        let cgImage = try #require(image.cgImage(forProposedRect: nil, context: nil, hints: nil))
        var events: [String] = []
        let controller = ScreenshotSelectionController(
            captureScreen: { _ in
                events.append("capture")
                return (image, cgImage, nil)
            },
            presentPanels: { _ in events.append("present") }
        )
        controller.onSelectionWillPresent = { events.append("prepare") }

        await controller.start(on: [screen, screen])

        #expect(events == ["capture", "capture", "prepare", "present"])
        controller.cancel()
    }

    @Test
    func selectionControllerCancelsWhilePreparingWithoutPresentingPanels() async throws {
        let screen = try #require(NSScreen.screens.first)
        let image = try #require(makeGradientImage(width: 32, height: 20))
        let cgImage = try #require(image.cgImage(forProposedRect: nil, context: nil, hints: nil))
        var cancellationCount = 0
        var presentedPanels: [ScreenshotSelectionPanel] = []
        var controller: ScreenshotSelectionController!
        controller = ScreenshotSelectionController(
            captureScreen: { _ in (image, cgImage, nil) },
            presentPanels: { presentedPanels = $0 }
        )
        controller.onCancelled = { cancellationCount += 1 }
        controller.onSelectionWillPresent = { controller.cancel() }

        await controller.start(on: screen)

        #expect(presentedPanels.isEmpty)
        #expect(controller.selectionWindowCount == 0)
        #expect(cancellationCount == 1)
    }

    @Test
    func completingSelectionOnOneScreenClosesEveryOverlayAndReturnsThatScreen() async throws {
        let availableScreens = NSScreen.screens
        let firstScreen = try #require(availableScreens.first)
        let requestedScreens = availableScreens.count > 1
            ? Array(availableScreens.prefix(2))
            : [firstScreen, firstScreen]
        let image = try #require(makeGradientImage(width: 64, height: 40))
        let cgImage = try #require(image.cgImage(forProposedRect: nil, context: nil, hints: nil))
        var presentedPanels: [ScreenshotSelectionPanel] = []
        var result: ScreenshotCaptureResult?
        let controller = ScreenshotSelectionController(
            captureScreen: { _ in (image, cgImage, nil) },
            presentPanels: { presentedPanels = $0 }
        )
        controller.onCaptured = { result = $0 }

        await controller.start(on: requestedScreens)
        let selectedIndex = requestedScreens.count - 1
        let hostingView = try #require(
            presentedPanels[selectedIndex].contentView as? NSHostingView<ScreenshotSelectionView>
        )
        let selection = CGRect(x: 4, y: 3, width: 16, height: 10)
        hostingView.rootView.onSelection(selection)

        #expect(controller.selectionWindowCount == 0)
        #expect(result?.selectionRect == selection)
        #expect(result?.screen === requestedScreens[selectedIndex])
    }

    @Test
    func dragSelectionIgnoresWindowSnapTargetAndUsesActualDragBounds() async throws {
        let screen = try #require(NSScreen.screens.first)
        let image = try #require(makeGradientImage(width: 800, height: 600))
        let cgImage = try #require(image.cgImage(forProposedRect: nil, context: nil, hints: nil))

        let windowRect = CGRect(x: 100, y: 100, width: 400, height: 300)
        let snapTargets: ScreenshotSelectionController.SnapTargets = { _ in [windowRect] }

        var presentedPanels: [ScreenshotSelectionPanel] = []
        var result: ScreenshotCaptureResult?
        let controller = ScreenshotSelectionController(
            captureScreen: { _ in (image, cgImage, nil) },
            presentPanels: { presentedPanels = $0 },
            snapTargets: snapTargets
        )
        controller.onCaptured = { result = $0 }

        await controller.start(on: screen)
        let hostingView = try #require(
            presentedPanels.first?.contentView as? NSHostingView<ScreenshotSelectionView>
        )

        let dragSelection = CGRect(x: 150, y: 150, width: 100, height: 80)
        hostingView.rootView.onSelection(dragSelection)

        #expect(result?.selectionRect == dragSelection)
        #expect(result?.selectionRect != windowRect)
    }

    @Test
    func completedSelectionReturnsTheClampedScreenRect() async throws {
        let screen = try #require(NSScreen.screens.first)
        let image = try #require(makeGradientImage(width: 800, height: 600))
        let cgImage = try #require(image.cgImage(forProposedRect: nil, context: nil, hints: nil))
        var presentedPanels: [ScreenshotSelectionPanel] = []
        var result: ScreenshotCaptureResult?
        let controller = ScreenshotSelectionController(
            captureScreen: { _ in (image, cgImage, nil) },
            presentPanels: { presentedPanels = $0 }
        )
        controller.onCaptured = { result = $0 }

        await controller.start(on: screen)
        let hostingView = try #require(
            presentedPanels.first?.contentView as? NSHostingView<ScreenshotSelectionView>
        )
        let requested = CGRect(x: -40, y: -20, width: 180, height: 160)
        hostingView.rootView.onSelection(requested)

        #expect(result?.selectionRect == CGRect(x: 0, y: 0, width: 140, height: 140))
    }

    @Test
    func hoverRequeriesWindowCandidatesEachTime() async throws {
        let screen = try #require(NSScreen.screens.first)
        let image = try #require(makeGradientImage(width: 800, height: 600))
        let cgImage = try #require(image.cgImage(forProposedRect: nil, context: nil, hints: nil))

        var snapTargetCallCount = 0
        let snapTargets: ScreenshotSelectionController.SnapTargets = { _ in
            snapTargetCallCount += 1
            return [CGRect(x: 100, y: 100, width: 200, height: 150)]
        }

        var presentedPanels: [ScreenshotSelectionPanel] = []
        let controller = ScreenshotSelectionController(
            captureScreen: { _ in (image, cgImage, nil) },
            presentPanels: { presentedPanels = $0 },
            snapTargets: snapTargets
        )

        await controller.start(on: screen)
        let hostingView = try #require(
            presentedPanels.first?.contentView as? NSHostingView<ScreenshotSelectionView>
        )

        let initialCallCount = snapTargetCallCount
        let point1 = CGPoint(x: 150, y: 125)
        let target1 = hostingView.rootView.snapTarget(point1)
        #expect(target1 != nil)

        let point2 = CGPoint(x: 160, y: 130)
        let target2 = hostingView.rootView.snapTarget(point2)
        #expect(target2 != nil)

        #expect(snapTargetCallCount > initialCallCount)
    }

    @Test
    func editorEscapeClosesBorderlessWindowAndNotifiesOnce() throws {
        let image = try #require(makeGradientImage(width: 320, height: 200))
        let cgImage = try #require(image.cgImage(forProposedRect: nil, context: nil, hints: nil))
        var closeCount = 0
        let controller = ScreenshotEditorWindowController(
            image: image,
            screenImage: image,
            screenCGImage: cgImage,
            screen: nil,
            captureRect: CGRect(x: 20, y: 20, width: 160, height: 100),
            capturedApplication: nil,
            onClose: { closeCount += 1 }
        )
        let window = try #require(controller.window as? ScreenshotEditorWindow)
        window.alphaValue = 0
        let escape = try #require(keyEvent(keyCode: UInt16(kVK_Escape), characters: "\u{1b}"))

        #expect(window.performKeyEquivalent(with: escape))
        #expect(closeCount == 1)
        #expect(window.contentView == nil)
        #expect(!window.isOpaque)
        #expect(window.backgroundColor.alphaComponent == 0)

        controller.close()
        #expect(closeCount == 1)
    }

    @Test
    func editorPerformCloseClosesBorderlessWindowAndNotifiesOnce() throws {
        let image = try #require(makeGradientImage(width: 320, height: 200))
        let cgImage = try #require(image.cgImage(forProposedRect: nil, context: nil, hints: nil))
        var closeCount = 0
        let controller = ScreenshotEditorWindowController(
            image: image,
            screenImage: image,
            screenCGImage: cgImage,
            screen: nil,
            captureRect: CGRect(x: 20, y: 20, width: 160, height: 100),
            capturedApplication: nil,
            onClose: { closeCount += 1 }
        )
        let window = try #require(controller.window)
        window.alphaValue = 0

        window.performClose(nil)

        #expect(closeCount == 1)
        controller.close()
        #expect(closeCount == 1)
    }

    @Test
    func editorEnterCopiesThenClosesThroughTheSameCompletionPath() throws {
        let image = try #require(makeGradientImage(width: 320, height: 200))
        let cgImage = try #require(image.cgImage(forProposedRect: nil, context: nil, hints: nil))
        var writeCount = 0
        var closeCount = 0
        let controller = ScreenshotEditorWindowController(
            image: image,
            screenImage: image,
            screenCGImage: cgImage,
            screen: nil,
            captureRect: CGRect(x: 20, y: 20, width: 160, height: 100),
            capturedApplication: nil,
            writeImageToPasteboard: { _ in
                writeCount += 1
                return true
            },
            onClose: { closeCount += 1 }
        )
        let window = try #require(controller.window as? ScreenshotEditorWindow)
        window.alphaValue = 0
        let enter = try #require(keyEvent(keyCode: UInt16(kVK_Return), characters: "\r"))

        #expect(window.performKeyEquivalent(with: enter))
        #expect(writeCount == 1)
        #expect(closeCount == 1)
    }

    @Test(arguments: [true, false])
    func editorCopyAfterChangingSelectedRectangleColorKeepsPopoverOwnerHidden(writeSucceeds: Bool) async throws {
        let image = try #require(makeGradientImage(width: 900, height: 600))
        let cgImage = try #require(image.cgImage(forProposedRect: nil, context: nil, hints: nil))
        var copiedData: Data?
        var closeCount = 0
        let controller = ScreenshotEditorWindowController(
            image: image,
            screenImage: image,
            screenCGImage: cgImage,
            screen: nil,
            captureRect: CGRect(x: 20, y: 20, width: 320, height: 200),
            capturedApplication: nil,
            writeImageToPasteboard: { data in
                copiedData = data
                return writeSucceeds
            },
            onClose: { closeCount += 1 }
        )
        let window = try #require(controller.window as? ScreenshotEditorWindow)
        let hostingView = try #require(
            window.contentView as? NSHostingView<AppLanguageEnvironment<ScreenshotEditorView>>
        )
        let editor = hostingView.rootView.content
        let rectangle = ScreenshotAnnotation(
            kind: .rectangle,
            rect: CGRect(x: 50, y: 50, width: 100, height: 80)
        )
        editor.model.add(rectangle)
        window.alphaValue = 0
        window.orderFront(nil)
        defer { controller.close() }
        for _ in 0..<3 {
            hostingView.layoutSubtreeIfNeeded()
            await Task.yield()
        }
        editor.selectionState.selectedAnnotationID = rectangle.id
        for _ in 0..<3 {
            hostingView.layoutSubtreeIfNeeded()
            await Task.yield()
        }
        editor.model.color = .white
        editor.model.fillColor = .black
        for _ in 0..<3 {
            hostingView.layoutSubtreeIfNeeded()
            await Task.yield()
        }
        #expect(editor.model.annotations.first?.color == .white)
        #expect(editor.model.annotations.first?.fillColor == .black)

        var popoverWindow: NSWindow?
        let popoverState = ScreenshotTestPopoverState()
        let anchor = NSHostingView(
            rootView: ScreenshotTestPopover(state: popoverState) { popoverWindow = $0 }
        )
        anchor.frame = CGRect(x: 10, y: 10, width: 20, height: 20)
        hostingView.addSubview(anchor)
        popoverState.isPresented = true
        for _ in 0..<3 {
            hostingView.layoutSubtreeIfNeeded()
            anchor.layoutSubtreeIfNeeded()
            await Task.yield()
        }
        let presentedPopoverWindow = try #require(popoverWindow)
        defer {
            popoverState.isPresented = false
            presentedPopoverWindow.close()
        }

        editor.onCopy()
        for _ in 0..<3 { await Task.yield() }

        let data = try #require(copiedData)
        let bitmap = try #require(NSBitmapImageRep(data: data))
        let fillColor = try #require(bitmap.colorAt(x: 100, y: 90)?.usingColorSpace(.deviceRGB))
        #expect(fillColor.redComponent < 0.01 && fillColor.greenComponent < 0.01 && fillColor.blueComponent < 0.01)
        let strokeColor = try #require(bitmap.colorAt(x: 50, y: 70)?.usingColorSpace(.deviceRGB))
        #expect(strokeColor.redComponent > 0.99)
        #expect(strokeColor.greenComponent > 0.99)
        #expect(strokeColor.blueComponent > 0.99)
        if !writeSucceeds {
            #expect(closeCount == 0)
            #expect(window.isVisible)
            #expect(window.contentView === hostingView)
            #expect(window.isOpaque)
            #expect(window.backgroundColor == .black)
            return
        }
        #expect(closeCount == 1)
        #expect(window.contentView == nil)
        #expect(!window.isVisible, "Popover teardown must not expose the empty black editor overlay")
        #expect(!window.isOpaque, "An empty editor must not retain an opaque surface during compositor teardown")
        #expect(window.backgroundColor.alphaComponent == 0,
                "An empty editor must not paint a black frame while the popover finishes closing")
    }

    @Test
    func editorWindowRoutesCommandSToSaveAndLeavesCommandCForTextEditing() throws {
        let window = ScreenshotEditorWindow(
            contentRect: CGRect(x: 0, y: 0, width: 320, height: 200),
            styleMask: [.titled],
            backing: .buffered,
            defer: false
        )
        window.alphaValue = 0
        let save = try #require(keyEvent(
            keyCode: UInt16(kVK_ANSI_S),
            characters: "s",
            modifiers: [.command]
        ))
        let copy = try #require(keyEvent(
            keyCode: UInt16(kVK_ANSI_C),
            characters: "c",
            modifiers: [.command]
        ))

        #expect(!window.performKeyEquivalent(with: save))

        var saveCount = 0
        window.onSave = { saveCount += 1 }
        #expect(window.performKeyEquivalent(with: save))
        #expect(saveCount == 1)

        var copyAttempts = 0
        window.onCopyImage = {
            copyAttempts += 1
            return false
        }
        #expect(!window.performKeyEquivalent(with: copy))
        #expect(copyAttempts == 1)
    }

    @Test
    func editorCommandSSendsRenderedPNGDataToTheSavePanel() throws {
        let image = try #require(makeGradientImage(width: 320, height: 200))
        let cgImage = try #require(image.cgImage(forProposedRect: nil, context: nil, hints: nil))
        var savedData: [Data] = []
        var closeCount = 0
        let controller = ScreenshotEditorWindowController(
            image: image,
            screenImage: image,
            screenCGImage: cgImage,
            screen: nil,
            captureRect: CGRect(x: 20, y: 20, width: 160, height: 100),
            capturedApplication: nil,
            presentSavePanel: { data, status in
                savedData.append(data)
                status("已保存：截图.png")
            },
            onClose: { closeCount += 1 }
        )
        let window = try #require(controller.window as? ScreenshotEditorWindow)
        window.alphaValue = 0
        let save = try #require(keyEvent(
            keyCode: UInt16(kVK_ANSI_S),
            characters: "s",
            modifiers: [.command]
        ))

        #expect(window.performKeyEquivalent(with: save))
        #expect(savedData.count == 1)
        let data = try #require(savedData.first)
        #expect(data.starts(with: [0x89, 0x50, 0x4E, 0x47]))
        #expect(NSImage(data: data) != nil)
        #expect(closeCount == 0)
    }

    @Test
    func editorCommandCLeavesTheImageUncopiedBeforePinning() throws {
        let image = try #require(makeGradientImage(width: 320, height: 200))
        let cgImage = try #require(image.cgImage(forProposedRect: nil, context: nil, hints: nil))
        var writeCount = 0
        var closeCount = 0
        let controller = ScreenshotEditorWindowController(
            image: image,
            screenImage: image,
            screenCGImage: cgImage,
            screen: nil,
            captureRect: CGRect(x: 20, y: 20, width: 160, height: 100),
            capturedApplication: nil,
            writeImageToPasteboard: { _ in
                writeCount += 1
                return true
            },
            onClose: { closeCount += 1 }
        )
        let window = try #require(controller.window as? ScreenshotEditorWindow)
        window.alphaValue = 0
        let copy = try #require(keyEvent(
            keyCode: UInt16(kVK_ANSI_C),
            characters: "c",
            modifiers: [.command]
        ))

        _ = window.performKeyEquivalent(with: copy)
        #expect(writeCount == 0)
        #expect(closeCount == 0)
    }

    @Test
    func pinnedCommandCCopiesTheImageAndKeepsThePinOnScreen() throws {
        let image = try #require(makeGradientImage(width: 320, height: 200))
        let cgImage = try #require(image.cgImage(forProposedRect: nil, context: nil, hints: nil))
        var writeCount = 0
        var closeCount = 0
        let controller = ScreenshotEditorWindowController(
            image: image,
            screenImage: image,
            screenCGImage: cgImage,
            screen: nil,
            captureRect: CGRect(x: 20, y: 20, width: 160, height: 100),
            capturedApplication: nil,
            writeImageToPasteboard: { _ in
                writeCount += 1
                return true
            },
            onClose: { closeCount += 1 }
        )
        controller.setPinned(true)
        let window = try #require(controller.window as? ScreenshotEditorWindow)
        window.alphaValue = 0
        let copy = try #require(keyEvent(
            keyCode: UInt16(kVK_ANSI_C),
            characters: "c",
            modifiers: [.command]
        ))

        #expect(window.performKeyEquivalent(with: copy))
        #expect(writeCount == 1)
        #expect(closeCount == 0)
    }

    @Test
    func pinnedCommandSSavesWithoutClosingThePin() throws {
        let image = try #require(makeGradientImage(width: 320, height: 200))
        let cgImage = try #require(image.cgImage(forProposedRect: nil, context: nil, hints: nil))
        var savedData: [Data] = []
        var closeCount = 0
        let controller = ScreenshotEditorWindowController(
            image: image,
            screenImage: image,
            screenCGImage: cgImage,
            screen: nil,
            captureRect: CGRect(x: 20, y: 20, width: 160, height: 100),
            capturedApplication: nil,
            presentSavePanel: { data, status in
                savedData.append(data)
                status(nil)
            },
            onClose: { closeCount += 1 }
        )
        controller.setPinned(true)
        let window = try #require(controller.window as? ScreenshotEditorWindow)
        window.alphaValue = 0
        let save = try #require(keyEvent(
            keyCode: UInt16(kVK_ANSI_S),
            characters: "s",
            modifiers: [.command]
        ))

        #expect(window.performKeyEquivalent(with: save))
        #expect(savedData.count == 1)
        #expect(closeCount == 0)
    }

    @Test
    func pinPresentationPlacesACompactToolbarBelowTheImage() throws {
        let image = try #require(makeGradientImage(width: 384, height: 240))
        let cgImage = try #require(image.cgImage(forProposedRect: nil, context: nil, hints: nil))
        let controller = ScreenshotEditorWindowController(
            image: image,
            screenImage: image,
            screenCGImage: cgImage,
            screen: nil,
            captureRect: CGRect(x: 20, y: 20, width: 160, height: 100),
            capturedApplication: nil,
            onClose: {}
        )

        controller.setPinned(true)

        let window = try #require(controller.window)
        window.alphaValue = 0
        #expect(window.styleMask.contains(.borderless))
        #expect(!window.styleMask.contains(.titled))
        #expect(window.contentView?.frame.size == CGSize(
            width: image.size.width,
            height: image.size.height + ScreenshotPinnedLayout.footerHeight
        ))
        #expect(ScreenshotPinnedLayout.toolbarHeight == 30)
        #expect(ScreenshotPinnedLayout.contentWidth < 340)
        #expect(window.level == .screenSaver)
        #expect(window.collectionBehavior.contains(.canJoinAllSpaces))
        #expect(window.collectionBehavior.contains(.fullScreenAuxiliary))
        #expect(window.isMovableByWindowBackground)
        #expect(!window.hasShadow)
    }

    @Test
    func pinPresentationKeepsTheFullToolbarForSmallImages() throws {
        let image = try #require(makeGradientImage(width: 120, height: 80))
        let cgImage = try #require(image.cgImage(forProposedRect: nil, context: nil, hints: nil))
        let controller = ScreenshotEditorWindowController(
            image: image,
            screenImage: image,
            screenCGImage: cgImage,
            screen: nil,
            captureRect: CGRect(x: 20, y: 20, width: 80, height: 60),
            capturedApplication: nil,
            onClose: {}
        )

        controller.setPinned(true)

        let window = try #require(controller.window)
        window.alphaValue = 0
        #expect(window.frame.width == ScreenshotPinnedLayout.contentWidth)
        #expect(ScreenshotPinnedLayout.windowWidth(
            forImageWidth: image.size.width,
            toolbarVisible: true
        ) == ScreenshotPinnedLayout.contentWidth)
    }

    @Test
    func pinnedPresentationCanHideToolbarWithoutLeavingFooterSpace() throws {
        let image = try #require(makeGradientImage(width: 320, height: 200))
        let cgImage = try #require(image.cgImage(forProposedRect: nil, context: nil, hints: nil))
        let controller = ScreenshotEditorWindowController(
            image: image,
            screenImage: image,
            screenCGImage: cgImage,
            screen: nil,
            captureRect: CGRect(x: 20, y: 20, width: 160, height: 100),
            capturedApplication: nil,
            onClose: {},
            pinnedToolbarVisible: false
        )

        controller.setPinned(true)

        let window = try #require(controller.window)
        window.alphaValue = 0
        #expect(ScreenshotPinnedLayout.footerHeight(toolbarVisible: false) == 0)
        #expect(window.contentView?.frame.size == image.size)
    }

    @Test
    func pinnedPresentationUsesThePointerViewForMovement() throws {
        let image = try #require(makeGradientImage(width: 320, height: 200))
        let cgImage = try #require(image.cgImage(forProposedRect: nil, context: nil, hints: nil))
        let controller = ScreenshotEditorWindowController(
            image: image,
            screenImage: image,
            screenCGImage: cgImage,
            screen: nil,
            captureRect: CGRect(x: 20, y: 20, width: 160, height: 100),
            capturedApplication: nil,
            onClose: {}
        )

        controller.setPinned(true)

        let window = try #require(controller.window)
        window.alphaValue = 0
        #expect(window.isMovableByWindowBackground)
        let pointer = try #require(findSubview(ScreenshotPointerInteractionNSView.self, in: window.contentView!))
        #expect(!pointer.mouseDownCanMoveWindow)
    }

    @Test
    func pinnedResizeUsesEachCornerAndPreservesAspectRatio() {
        let bounds = CGRect(x: 0, y: 0, width: 320, height: 200)
        #expect(ScreenshotPinnedInteraction.resizeCorner(at: CGPoint(x: 4, y: 4), in: bounds) == .topLeft)
        #expect(ScreenshotPinnedInteraction.resizeCorner(at: CGPoint(x: 316, y: 4), in: bounds) == .topRight)
        #expect(ScreenshotPinnedInteraction.resizeCorner(at: CGPoint(x: 316, y: 196), in: bounds) == .bottomRight)
        #expect(ScreenshotPinnedInteraction.resizeCorner(at: CGPoint(x: 4, y: 196), in: bounds) == .bottomLeft)
        #expect(ScreenshotPinnedInteraction.resizeCorner(at: CGPoint(x: 160, y: 100), in: bounds) == nil)

        let expanded = ScreenshotPinnedInteraction.resizeScale(
            baseScale: 1,
            corner: .topLeft,
            translation: CGSize(width: -32, height: -20),
            imageSize: CGSize(width: 320, height: 200),
            range: 0.2...3
        )
        let narrowed = ScreenshotPinnedInteraction.resizeScale(
            baseScale: 1,
            corner: .bottomRight,
            translation: CGSize(width: -32, height: -20),
            imageSize: CGSize(width: 320, height: 200),
            range: 0.2...3
        )
        #expect(expanded == 1.1)
        #expect(narrowed == 0.9)
    }

    @Test
    func pinnedCornerDragRoutesToResizeInsteadOfMove() throws {
        var resizeEvents: [(ScreenshotPinnedResizeCorner, CGPoint, CGPoint, Bool)] = []
        var moveEvents: [(CGPoint, CGPoint, Bool)] = []
        let view = ScreenshotPointerInteractionNSView(frame: CGRect(x: 0, y: 0, width: 320, height: 200))
        view.onResize = { resizeEvents.append(($0, $1, $2, $3)) }
        view.onDrag = { moveEvents.append(($0, $1, $2)) }
        let window = NSWindow(
            contentRect: CGRect(x: 0, y: 0, width: 320, height: 200),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.alphaValue = 0
        window.contentView = view

        try sendMouseDrag(
            from: CGPoint(x: 4, y: 4),
            to: CGPoint(x: 24, y: 14),
            through: view,
            in: window
        )

        #expect(resizeEvents.first?.0 == .topLeft)
        #expect(resizeEvents.last?.1 == CGPoint(x: 4, y: 4))
        #expect(resizeEvents.last?.2 == CGPoint(x: 24, y: 14))
        #expect(resizeEvents.last?.3 == true)
        #expect(moveEvents.isEmpty)
    }

    @Test
    func pinnedDragUsesStableScreenCoordinates() throws {
        var dragEvents: [(CGPoint, CGPoint, Bool)] = []
        let view = ScreenshotPointerInteractionNSView(frame: CGRect(x: 0, y: 0, width: 320, height: 200))
        view.usesScreenCoordinatesForDrag = true
        view.onDrag = { dragEvents.append(($0, $1, $2)) }
        let start = CGPoint(x: 420, y: 260)
        let end = CGPoint(x: 468, y: 294)

        view.mouseDown(with: try #require(screenMouseEvent(type: .leftMouseDown, location: start)))
        view.mouseDragged(with: try #require(screenMouseEvent(type: .leftMouseDragged, location: end)))
        view.mouseUp(with: try #require(screenMouseEvent(type: .leftMouseUp, location: end)))

        #expect(dragEvents.last?.0 == start)
        #expect(dragEvents.last?.1 == end)
        #expect(dragEvents.last?.2 == true)
    }

    @Test
    func pinnedImageSupportsScaleOpacityAndExplicitMovement() throws {
        let image = try #require(makeGradientImage(width: 384, height: 240))
        let cgImage = try #require(image.cgImage(forProposedRect: nil, context: nil, hints: nil))
        let controller = ScreenshotEditorWindowController(
            image: image,
            screenImage: image,
            screenCGImage: cgImage,
            screen: nil,
            captureRect: CGRect(x: 20, y: 20, width: 160, height: 100),
            capturedApplication: nil,
            onClose: {}
        )
        controller.setPinned(true)
        let window = try #require(controller.window)
        window.alphaValue = 0
        let initialImageCenter = pinnedImageCenter(in: window.frame)

        controller.setPinnedScale(1.5)
        #expect(controller.pinnedScale == 1.5)
        #expect(window.frame.size == CGSize(
            width: 576,
            height: 360 + ScreenshotPinnedLayout.footerHeight
        ))
        #expect(pinnedImageCenter(in: window.frame) == initialImageCenter)

        controller.setPinnedOpacity(0.45)
        #expect(controller.pinnedOpacity == 0.45)
        controller.setPinnedOpacity(0.1)
        #expect(controller.pinnedOpacity == 0.2)

        let origin = window.frame.origin
        let translation = CGSize(width: 24, height: 18)
        controller.movePinnedWindow(by: translation, isComplete: false)
        #expect(window.frame.origin == CGPoint(x: origin.x + 24, y: origin.y - 18))
        controller.movePinnedWindow(by: translation, isComplete: true)
        #expect(window.frame.origin == CGPoint(x: origin.x + 24, y: origin.y - 18))
    }

    @Test(arguments: [false, true])
    func pinnedMagnificationAndCornerResizeScaleImageContent(toolbarVisible: Bool) async throws {
        let image = try #require(makeGradientImage(width: 320, height: 200))
        let cgImage = try #require(image.cgImage(forProposedRect: nil, context: nil, hints: nil))
        let controller = ScreenshotEditorWindowController(
            image: image, screenImage: image, screenCGImage: cgImage, screen: nil,
            captureRect: CGRect(x: 20, y: 20, width: 160, height: 100), capturedApplication: nil,
            onClose: {}, pinnedToolbarVisible: toolbarVisible
        )
        defer { controller.close() }
        controller.setPinned(true)
        let window = try #require(controller.window)
        window.alphaValue = 0
        let host = try #require(window.contentView)
        func layout() async {
            for _ in 0..<3 {
                host.layoutSubtreeIfNeeded()
                await withCheckedContinuation { continuation in
                    DispatchQueue.main.async { continuation.resume() }
                }
            }
        }
        await layout()
        let pointer = try #require(findSubview(ScreenshotPointerInteractionNSView.self, in: host))
        let backing = try #require(findSubview(ScreenshotBackingImageView.self, in: host))
        #expect(backing.bounds.size == image.size)

        if toolbarVisible {
            let releaseAccessibility = EnhancedAccessibilityTestScope.acquire()
            defer { releaseAccessibility() }
            await layout()
            func button(_ title: String, in object: NSObject) -> NSObject? {
                func value(_ key: String) -> Any? {
                    object.responds(to: NSSelectorFromString(key)) ? object.value(forKey: key) : nil
                }
                let labels = ["accessibilityTitle", "accessibilityLabel"].compactMap { value($0) as? String }
                if value("accessibilityRole") as? String == NSAccessibility.Role.button.rawValue,
                   labels.contains(title) { return object }
                for child in value("accessibilityChildren") as? [NSObject] ?? [] {
                    if let match = button(title, in: child) { return match }
                }
                return nil
            }
            func press(_ control: NSObject) {
                control.performSelector(onMainThread: NSSelectorFromString("accessibilityPerformPress"),
                                        with: nil, waitUntilDone: true)
            }
            for (title, size) in [("缩小", CGSize(width: 288, height: 180)),
                                  ("放大", image.size)] {
                let control = try #require(button(AppLocalization.text(title), in: host))
                press(control)
                await layout()
                #expect(backing.bounds.size == size && pointer.bounds.size == size,
                        "Toolbar zoom must scale the image content together with its border")
            }
        }

        pointer.handleMagnification(0.5)
        await layout()
        #expect(pointer.bounds.size == CGSize(width: 480, height: 300))
        #expect(backing.bounds.size == pointer.bounds.size,
                "Magnification must resize the image content together with its border")

        pointer.handleMagnification(-0.5)
        await layout()
        #expect(pointer.bounds.size == CGSize(width: 240, height: 150))
        #expect(backing.bounds.size == pointer.bounds.size,
                "Shrinking must scale the image content instead of clipping the original-size image")
        #expect((backing.cell as? NSImageCell)?.imageRect(forBounds: backing.bounds) == backing.bounds)

        try sendMouseDrag(from: CGPoint(x: 236, y: 146), to: CGPoint(x: 268, y: 166),
                          through: pointer, in: window)
        await layout()
        #expect(backing.bounds.size == pointer.bounds.size,
                "Corner resizing must keep the image content and its border at the same size")
        #expect(abs(backing.bounds.width - image.size.width * controller.pinnedScale) < 1)
        #expect(abs(backing.bounds.height - image.size.height * controller.pinnedScale) < 1)
        #expect(backing.image?.size == image.size,
                "Display scaling must preserve the original image dimensions")

        pointer.handleMagnification(-1)
        await layout()
        #expect(controller.pinnedScale == 0.2 && backing.bounds.size == CGSize(width: 64, height: 40))
        pointer.handleMagnification(100)
        await layout()
        #expect(controller.pinnedScale == 3 && backing.bounds.size == CGSize(width: 960, height: 600))
    }

    @Test
    func pinnedImageCanMovePastTheCurrentScreenBoundary() throws {
        let screen = try #require(NSScreen.screens.first)
        let image = try #require(makeGradientImage(width: 320, height: 200))
        let cgImage = try #require(image.cgImage(forProposedRect: nil, context: nil, hints: nil))
        let controller = ScreenshotEditorWindowController(
            image: image,
            screenImage: image,
            screenCGImage: cgImage,
            screen: screen,
            captureRect: CGRect(x: 20, y: 20, width: 160, height: 100),
            capturedApplication: nil,
            onClose: {}
        )

        controller.setPinned(true)
        let window = try #require(controller.window)
        window.alphaValue = 0
        let origin = window.frame.origin
        let translation = CGSize(width: screen.frame.width + 128, height: 0)

        controller.movePinnedWindow(by: translation, isComplete: true)

        #expect(window.frame.origin == CGPoint(x: origin.x + translation.width, y: origin.y))
    }

    @Test
    func pinnedTrackpadGesturesUpdateScaleOpacityAndMovement() async throws {
        let image = try #require(makeGradientImage(width: 320, height: 200))
        var scales: [CGFloat] = []
        var opacities: [CGFloat] = []
        var movements: [(CGSize, Bool)] = []
        let size = CGSize(
            width: image.size.width,
            height: image.size.height + ScreenshotPinnedLayout.footerHeight
        )
        let hostingView = NSHostingView(rootView:
            ScreenshotPinnedImageView(
                image: image,
                initialScale: 1,
                scaleRange: 0.2...3,
                initialOpacity: 0.5,
                onScaleChange: { scales.append($0) },
                onOpacityChange: { opacities.append($0) },
                onMove: { movements.append(($0, $1)) },
                onClose: {},
                toolbarVisible: true
            )
            .frame(width: size.width, height: size.height))
        let window = NSWindow(
            contentRect: CGRect(origin: .zero, size: size),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.alphaValue = 0
        window.contentView = hostingView
        for _ in 0..<3 {
            hostingView.layoutSubtreeIfNeeded()
            await Task.yield()
        }
        let interactionView = try #require(
            findSubview(ScreenshotPointerInteractionNSView.self, in: hostingView)
        )

        interactionView.handleMagnification(0.25)
        #expect(scales.last == 1.25)

        interactionView.handleScroll(deltaY: 10, directionInverted: false, precise: true)
        #expect(opacities.last == 0.56)
        hostingView.layoutSubtreeIfNeeded()
        await Task.yield()
        interactionView.handleScroll(deltaY: 10, directionInverted: true, precise: true)
        #expect(opacities.last == 0.5)

        try sendMouseDrag(
            from: CGPoint(x: 40, y: 30),
            to: CGPoint(x: 72, y: 54),
            through: interactionView,
            in: window
        )
        #expect(movements.last?.0 == CGSize(width: 32, height: 24))
        #expect(movements.last?.1 == true)
    }

    @Test
    func pinnedWindowRoutesEscapeToClose() throws {
        let image = try #require(makeGradientImage(width: 320, height: 200))
        let cgImage = try #require(image.cgImage(forProposedRect: nil, context: nil, hints: nil))
        var closeCount = 0
        let controller = ScreenshotEditorWindowController(
            image: image,
            screenImage: image,
            screenCGImage: cgImage,
            screen: nil,
            captureRect: CGRect(x: 20, y: 20, width: 160, height: 100),
            capturedApplication: nil,
            onClose: { closeCount += 1 }
        )
        controller.setPinned(true)
        let window = try #require(controller.window as? ScreenshotEditorWindow)
        window.alphaValue = 0
        let escape = try #require(keyEvent(keyCode: UInt16(kVK_Escape), characters: "\u{1b}"))

        #expect(window.performKeyEquivalent(with: escape))
        #expect(closeCount == 1)
    }

    @Test
    func plainTextRespectsReadingOrder() {
        let fragments = [
            ScreenshotRecognizedFragment(text: "右上", boundingBox: CGRect(x: 100, y: 100, width: 30, height: 10)),
            ScreenshotRecognizedFragment(text: "左上", boundingBox: CGRect(x: 10, y: 100, width: 30, height: 10)),
            ScreenshotRecognizedFragment(text: "右下", boundingBox: CGRect(x: 100, y: 50, width: 30, height: 10)),
            ScreenshotRecognizedFragment(text: "左下", boundingBox: CGRect(x: 10, y: 50, width: 30, height: 10)),
        ]
        let result = ScreenshotRecognitionFormatter.plainText(from: fragments)
        #expect(result == "左上\n右上\n左下\n右下")
    }

    @Test
    func plainTextMergesSameLineFragmentsByTolerance() {
        let fragments = [
            ScreenshotRecognizedFragment(text: "文字A", boundingBox: CGRect(x: 10, y: 100, width: 30, height: 10)),
            ScreenshotRecognizedFragment(text: "文字B", boundingBox: CGRect(x: 50, y: 101, width: 30, height: 10)),
            ScreenshotRecognizedFragment(text: "下一行", boundingBox: CGRect(x: 10, y: 80, width: 40, height: 10)),
        ]
        let result = ScreenshotRecognitionFormatter.plainText(from: fragments)
        #expect(result == "文字A\n文字B\n下一行")
    }

    @Test
    func tableTextArrangesFragmentsIntoTSVRows() {
        let fragments = [
            ScreenshotRecognizedFragment(text: "A1", boundingBox: CGRect(x: 10, y: 100, width: 20, height: 10)),
            ScreenshotRecognizedFragment(text: "B1", boundingBox: CGRect(x: 50, y: 100, width: 20, height: 10)),
            ScreenshotRecognizedFragment(text: "A2", boundingBox: CGRect(x: 10, y: 80, width: 20, height: 10)),
            ScreenshotRecognizedFragment(text: "B2", boundingBox: CGRect(x: 50, y: 80, width: 20, height: 10)),
        ]
        let result = ScreenshotRecognitionFormatter.tableText(from: fragments)
        #expect(result == "A1\tB1\nA2\tB2")
    }

    @Test
    func tableTextGroupsFragmentsByVerticalTolerance() {
        let fragments = [
            ScreenshotRecognizedFragment(text: "标题1", boundingBox: CGRect(x: 10, y: 100, width: 30, height: 12)),
            ScreenshotRecognizedFragment(text: "标题2", boundingBox: CGRect(x: 60, y: 102, width: 30, height: 12)),
            ScreenshotRecognizedFragment(text: "行1列1", boundingBox: CGRect(x: 10, y: 70, width: 30, height: 10)),
            ScreenshotRecognizedFragment(text: "行1列2", boundingBox: CGRect(x: 60, y: 68, width: 30, height: 10)),
        ]
        let result = ScreenshotRecognitionFormatter.tableText(from: fragments)
        let lines = result.split(separator: "\n")
        #expect(lines.count == 2)
        #expect(lines[0].contains("\t"))
        #expect(lines[1].contains("\t"))
    }

    @Test
    func tableRecognitionHandlesNoTextFragments() {
        #expect(ScreenshotRecognitionFormatter.table(from: []).isEmpty)
    }

    @Test
    func tableTextKeepsColumnsForMergedCells() {
        let fragments = [
            ScreenshotRecognizedFragment(text: "总计", boundingBox: CGRect(x: 10, y: 100, width: 80, height: 10)),
            ScreenshotRecognizedFragment(text: "A", boundingBox: CGRect(x: 10, y: 80, width: 20, height: 10)),
            ScreenshotRecognizedFragment(text: "B", boundingBox: CGRect(x: 50, y: 80, width: 20, height: 10)),
            ScreenshotRecognizedFragment(text: "C", boundingBox: CGRect(x: 90, y: 80, width: 20, height: 10)),
        ]
        let table = ScreenshotRecognitionFormatter.table(from: fragments)
        #expect(table.rows.map { $0.joined(separator: "\t") }.joined(separator: "\n") == "总计\t\t\nA\tB\tC")
        #expect(table.merges.contains(ScreenshotRecognizedTable.Merge(
            row: 0,
            column: 0,
            rowSpan: 1,
            columnSpan: 3
        )))
    }

    @Test
    func tableTextMergesVerticalLabelFragments() {
        let fragments = [
            ScreenshotRecognizedFragment(text: "责", boundingBox: CGRect(x: 10, y: 100, width: 10, height: 10)),
            ScreenshotRecognizedFragment(text: "项目一", boundingBox: CGRect(x: 50, y: 100, width: 30, height: 10)),
            ScreenshotRecognizedFragment(text: "任", boundingBox: CGRect(x: 10, y: 80, width: 10, height: 10)),
            ScreenshotRecognizedFragment(text: "项目二", boundingBox: CGRect(x: 50, y: 80, width: 30, height: 10)),
            ScreenshotRecognizedFragment(text: "心", boundingBox: CGRect(x: 10, y: 60, width: 10, height: 10)),
            ScreenshotRecognizedFragment(text: "项目三", boundingBox: CGRect(x: 50, y: 60, width: 30, height: 10)),
        ]
        let table = ScreenshotRecognitionFormatter.table(from: fragments)
        #expect(table.rows.map { $0.joined(separator: "\t") }.joined(separator: "\n") == "责任心\t项目一\n\t项目二\n\t项目三")
        #expect(table.merges.contains(ScreenshotRecognizedTable.Merge(
            row: 0,
            column: 0,
            rowSpan: 3,
            columnSpan: 1
        )))
    }

    @Test
    func tableImageGridPreservesHorizontalAndVerticalMerges() throws {
        let image = try #require(makeTableGridImage())
        let fragments = [
            ScreenshotRecognizedFragment(
                text: "纵向",
                boundingBox: CGRect(x: 0.12, y: 0.72, width: 0.12, height: 0.1)
            ),
            ScreenshotRecognizedFragment(
                text: "横向",
                boundingBox: CGRect(x: 0.56, y: 0.16, width: 0.18, height: 0.1)
            ),
        ]

        let table = ScreenshotRecognitionFormatter.table(from: fragments, image: image)

        #expect(table.rows.count == 3)
        #expect(table.rows.allSatisfy { $0.count == 3 })
        #expect(table.columnWidths.count == 3)
        #expect(table.rowHeights.count == 3)
        #expect(table.gridRowRange == 0..<3)
        #expect(table.merges.contains(.init(row: 0, column: 0, rowSpan: 2, columnSpan: 1)))
        #expect(table.merges.contains(.init(row: 2, column: 1, rowSpan: 1, columnSpan: 2)))
        #expect(table.verticalCells.contains(.init(row: 0, column: 0)))
        #expect(table.rows[0][0] == "纵向")
        #expect(table.rows[2][1] == "横向")
    }

    @Test
    func tableXLSXContainsEditableCellsAndMergeRanges() throws {
        let output = ProcessInfo.processInfo.environment["ZISLA_XLSX_TEST_OUTPUT"]
            .map(URL.init(fileURLWithPath:))
            ?? FileManager.default.temporaryDirectory
            .appendingPathComponent("zisla-xlsx-export-test-\(UUID().uuidString).xlsx")
        let shouldCleanUp = ProcessInfo.processInfo.environment["ZISLA_XLSX_TEST_OUTPUT"] == nil
        defer { if shouldCleanUp { try? FileManager.default.removeItem(at: output) } }
        let table = ScreenshotRecognizedTable(
            rows: [["总计", "", ""], ["项目", "13", "通过"]],
            merges: [.init(row: 0, column: 0, rowSpan: 1, columnSpan: 3)],
            columnWidths: [8, 20, 8],
            rowHeights: [36, 24],
            gridRowRange: 1..<2,
            titleRows: [0],
            verticalCells: [.init(row: 1, column: 0)]
        )

        try ScreenshotXLSXExporter.write(table, to: output)

        let data = try Data(contentsOf: output)
        #expect(data.starts(with: [0x50, 0x4B]))
        let task = Process()
        let pipe = Pipe()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/unzip")
        task.arguments = ["-p", output.path, "xl/worksheets/sheet1.xml"]
        task.standardOutput = pipe
        try task.run()
        task.waitUntilExit()
        let xml = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        #expect(task.terminationStatus == 0)
        #expect(xml.contains("<mergeCell ref=\"A1:C1\"/>"))
        #expect(xml.contains("<col min=\"2\" max=\"2\" width=\"20.0\" customWidth=\"1\"/>"))
        #expect(xml.contains("<row r=\"1\" ht=\"36.0\" customHeight=\"1\">"))
        #expect(xml.contains("<c r=\"A1\" s=\"4\""))
        #expect(xml.contains("<c r=\"A2\" s=\"3\""))
        #expect(xml.contains("<c r=\"B2\" s=\"2\"><v>13</v></c>"))
        #expect(xml.contains("<t xml:space=\"preserve\">通过</t>"))
    }

    @Test
    func referenceTableImageExportsDetectedGrid() throws {
        let environment = ProcessInfo.processInfo.environment
        guard let imagePath = environment["ZISLA_TABLE_TEST_IMAGE"],
              let outputPath = environment["ZISLA_TABLE_TEST_OUTPUT"]
        else { return }
        let image = try #require(NSImage(contentsOfFile: imagePath))
        let cgImage = try #require(image.cgImage(forProposedRect: nil, context: nil, hints: nil))
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        let preferredLanguages = ["zh-Hans", "zh-Hant", "en-US", "en"]
        let supportedLanguages = try request.supportedRecognitionLanguages()
        request.recognitionLanguages = preferredLanguages.filter { supportedLanguages.contains($0) }
        try VNImageRequestHandler(cgImage: cgImage, options: [:]).perform([request])
        let fragments = (request.results ?? []).compactMap { observation -> ScreenshotRecognizedFragment? in
            guard let candidate = observation.topCandidates(1).first else { return nil }
            return ScreenshotRecognizedFragment(text: candidate.string, boundingBox: observation.boundingBox)
        }
        let table = ScreenshotRecognitionFormatter.table(from: fragments, image: cgImage)

        #expect(!table.isEmpty)
        #expect(table.gridRowRange != nil)
        try ScreenshotXLSXExporter.write(table, to: URL(fileURLWithPath: outputPath))
    }

    @Test
    func appendImageIncreasesHeightAndPreservesUndo() {
        let top = NSImage(size: CGSize(width: 100, height: 60))
        let bottom = NSImage(size: CGSize(width: 100, height: 40))
        let model = ScreenshotEditorModel(image: top)
        let originalHeight = model.image.size.height

        model.append(image: bottom)
        #expect(model.image.size.height == originalHeight + bottom.size.height)
        #expect(model.canUndo)

        model.undo()
        #expect(model.image.size.height == originalHeight)
        #expect(model.canRedo)

        model.redo()
        #expect(model.image.size.height == originalHeight + bottom.size.height)
    }

    @Test
    func longCaptureAppendPreservesSourcePixelResolution() throws {
        let topSource = try #require(makeGradientImage(width: 8, height: 8))
        let bottomSource = try #require(makeGradientImage(width: 8, height: 8))
        let topCGImage = try #require(topSource.cgImage(forProposedRect: nil, context: nil, hints: nil))
        let bottomCGImage = try #require(bottomSource.cgImage(forProposedRect: nil, context: nil, hints: nil))
        let top = NSImage(cgImage: topCGImage, size: CGSize(width: 4, height: 4))
        let bottom = NSImage(cgImage: bottomCGImage, size: CGSize(width: 4, height: 4))
        let model = ScreenshotEditorModel(image: top)

        model.append(image: bottom)

        let combined = try #require(model.image.cgImage(forProposedRect: nil, context: nil, hints: nil))
        #expect(model.image.size == CGSize(width: 4, height: 8))
        #expect(combined.width == 8)
        #expect(combined.height == 16)
    }

    @Test
    func longCaptureIgnoresUnchangedFrames() throws {
        let frame = try #require(makeGradientImage(width: 64, height: 64))
        let model = ScreenshotEditorModel(image: frame)

        model.beginLongCapturePreview()
        model.append(image: frame, direction: .vertical)

        #expect(model.image.size == frame.size)
        #expect(!model.canUndo)
    }

    @Test
    func longCaptureIgnoresStationaryFramesWithLocalizedChanges() throws {
        let frame = try #require(makeLongCapturePatternImage(width: 720, height: 720))
        let frameCGImage = try #require(frame.cgImage(forProposedRect: nil, context: nil, hints: nil))
        guard let context = CGContext(
            data: nil,
            width: frameCGImage.width,
            height: frameCGImage.height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            Issue.record("Could not create changed-frame context")
            return
        }
        context.draw(frameCGImage, in: CGRect(x: 0, y: 0, width: 720, height: 720))
        context.setFillColor(NSColor.black.cgColor)
        context.fill(CGRect(x: 260, y: 260, width: 120, height: 120))
        let changedCGImage = try #require(context.makeImage())
        let changed = NSImage(cgImage: changedCGImage, size: frame.size)
        let model = ScreenshotEditorModel(image: frame)

        model.beginLongCapturePreview()
        let didAppend = model.append(image: changed, direction: .vertical)

        let combined = try #require(model.image.cgImage(forProposedRect: nil, context: nil, hints: nil))
        #expect(!didAppend)
        #expect(combined.width == frameCGImage.width)
        #expect(combined.height == frameCGImage.height)
        #expect(rgbaPixels(in: combined) == rgbaPixels(in: frameCGImage))
        #expect(!model.canUndo)
    }

    @Test
    func longCapturePreservesEveryPixelAtProductionScale() throws {
        let source = try #require(makeLongCapturePatternImage(width: 192, height: 1_339))
        let sourceCGImage = try #require(source.cgImage(forProposedRect: nil, context: nil, hints: nil))
        let firstCGImage = try #require(sourceCGImage.cropping(
            to: CGRect(x: 0, y: 0, width: 192, height: 1_001)
        ))
        let secondCGImage = try #require(sourceCGImage.cropping(
            to: CGRect(x: 0, y: 338, width: 192, height: 1_001)
        ))
        let model = ScreenshotEditorModel(
            image: NSImage(cgImage: firstCGImage, size: CGSize(width: 192, height: 1_001))
        )

        model.beginLongCapturePreview()
        let didAppend = model.append(
            image: NSImage(cgImage: secondCGImage, size: CGSize(width: 192, height: 1_001)),
            direction: .vertical
        )

        let combined = try #require(model.image.cgImage(forProposedRect: nil, context: nil, hints: nil))
        #expect(didAppend)
        #expect(combined.width == sourceCGImage.width)
        #expect(combined.height == sourceCGImage.height)
        #expect(rgbaPixels(in: combined) == rgbaPixels(in: sourceCGImage))
    }

    @Test
    func completingLongCaptureKeepsTheCombinedImageVisible() throws {
        let source = try #require(makeGradientImage(width: 64, height: 96))
        let sourceCGImage = try #require(source.cgImage(forProposedRect: nil, context: nil, hints: nil))
        let firstCGImage = try #require(sourceCGImage.cropping(to: CGRect(x: 0, y: 0, width: 64, height: 64)))
        let secondCGImage = try #require(sourceCGImage.cropping(to: CGRect(x: 0, y: 32, width: 64, height: 64)))
        let first = NSImage(cgImage: firstCGImage, size: CGSize(width: 64, height: 64))
        let second = NSImage(cgImage: secondCGImage, size: CGSize(width: 64, height: 64))
        let model = ScreenshotEditorModel(image: first)

        model.beginLongCapturePreview()
        _ = model.append(image: second, direction: .vertical)
        model.completeLongCapturePreview()

        #expect(!model.isLongCapturePreviewing)
        #expect(model.hasLongCaptureResult)
        #expect(model.image.size.height > first.size.height)
    }

    @Test
    func startingNewLongCaptureAllowsAnotherDirection() throws {
        let firstSource = try #require(makeGradientImage(width: 64, height: 96))
        let firstSourceCGImage = try #require(
            firstSource.cgImage(forProposedRect: nil, context: nil, hints: nil)
        )
        let appendFirstCGImage = try #require(firstSourceCGImage.cropping(
            to: CGRect(x: 0, y: 0, width: 64, height: 64)
        ))
        let appendSecondCGImage = try #require(firstSourceCGImage.cropping(
            to: CGRect(x: 0, y: 32, width: 64, height: 64)
        ))
        let secondSource = try #require(makeGradientImage(width: 64, height: 96))
        let secondSourceCGImage = try #require(
            secondSource.cgImage(forProposedRect: nil, context: nil, hints: nil)
        )
        let prependFirstCGImage = try #require(secondSourceCGImage.cropping(
            to: CGRect(x: 0, y: 32, width: 64, height: 64)
        ))
        let prependSecondCGImage = try #require(secondSourceCGImage.cropping(
            to: CGRect(x: 0, y: 0, width: 64, height: 64)
        ))
        let model = ScreenshotEditorModel(
            image: NSImage(cgImage: appendFirstCGImage, size: CGSize(width: 64, height: 64))
        )

        model.beginLongCapturePreview()
        #expect(model.append(
            image: NSImage(cgImage: appendSecondCGImage, size: CGSize(width: 64, height: 64)),
            direction: .vertical
        ))
        model.completeLongCapturePreview()

        model.image = NSImage(cgImage: prependFirstCGImage, size: CGSize(width: 64, height: 64))
        model.beginLongCapturePreview()
        let didPrepend = model.append(
            image: NSImage(cgImage: prependSecondCGImage, size: CGSize(width: 64, height: 64)),
            direction: .vertical
        )

        let combined = try #require(model.image.cgImage(forProposedRect: nil, context: nil, hints: nil))
        let combinedPixels = try #require(rgbaPixels(in: combined))
        let expected = try #require(secondSourceCGImage.cropping(
            to: CGRect(x: 0, y: 0, width: 64, height: 96)
        ))
        let expectedPixels = try #require(rgbaPixels(in: expected))
        #expect(didPrepend)
        #expect(combined.height == expected.height)
        #expect(combinedPixels == expectedPixels)
    }

    @Test
    func longCapturePrependingRetainsSmartRedactionRegionsAndCategories() async throws {
        let source = try #require(makeGradientImage(width: 64, height: 96))
        let page = try #require(source.cgImage(forProposedRect: nil, context: nil, hints: nil))
        let firstFrame = try #require(page.cropping(to: CGRect(x: 0, y: 32, width: 64, height: 64)))
        let nextFrame = try #require(page.cropping(to: CGRect(x: 0, y: 0, width: 64, height: 64)))
        let model = ScreenshotEditorModel(image: NSImage(cgImage: firstFrame, size: CGSize(width: 64, height: 64)))
        let scan = try #require(model.redactSensitiveContent { _, _, _, _ in
            [.init(category: .phone, rect: CGRect(x: 10, y: 4, width: 40, height: 12))]
        })
        await scan.value
        model.setRedactionCategory(.phone, enabled: false)
        model.beginLongCapturePreview()
        #expect(model.append(image: NSImage(cgImage: nextFrame, size: CGSize(width: 64, height: 64)), direction: .vertical))
        #expect(model.isSmartRedactionEnabled)
        model.setRedactionCategory(.phone, enabled: true)
        #expect(model.annotations.count == 1)
        #expect(model.annotations.first?.rect.origin.y == 36)
    }

    @Test
    func longCaptureRejectsFramesWithoutReliableOverlap() throws {
        let first = try #require(makeGradientImage(width: 64, height: 64))
        let unrelated = try #require(makeCheckerboardImage(width: 64, height: 64))
        let model = ScreenshotEditorModel(image: first)

        model.beginLongCapturePreview()
        let didAppend = model.append(image: unrelated, direction: .vertical)

        #expect(!didAppend)
        #expect(model.image.size == first.size)
        #expect(!model.canUndo)
    }

    @Test
    func longCaptureRemovesVerticalOverlap() throws {
        let source = try #require(makeGradientImage(width: 64, height: 96))
        let sourceCGImage = try #require(source.cgImage(forProposedRect: nil, context: nil, hints: nil))
        let firstCGImage = try #require(sourceCGImage.cropping(to: CGRect(x: 0, y: 0, width: 64, height: 64)))
        let secondCGImage = try #require(sourceCGImage.cropping(to: CGRect(x: 0, y: 32, width: 64, height: 64)))
        let first = NSImage(cgImage: firstCGImage, size: CGSize(width: 64, height: 64))
        let second = NSImage(cgImage: secondCGImage, size: CGSize(width: 64, height: 64))
        let model = ScreenshotEditorModel(image: first)

        model.beginLongCapturePreview()
        model.append(image: second, direction: .vertical)

        #expect(abs(model.image.size.height - 96) < 1)
        #expect(model.image.size.width == 64)
    }

    @Test
    func longCaptureRemovesHorizontalOverlap() throws {
        let source = try #require(makeGradientImage(width: 96, height: 64))
        let sourceCGImage = try #require(source.cgImage(forProposedRect: nil, context: nil, hints: nil))
        let firstCGImage = try #require(sourceCGImage.cropping(to: CGRect(x: 0, y: 0, width: 64, height: 64)))
        let secondCGImage = try #require(sourceCGImage.cropping(to: CGRect(x: 32, y: 0, width: 64, height: 64)))
        let first = NSImage(cgImage: firstCGImage, size: CGSize(width: 64, height: 64))
        let second = NSImage(cgImage: secondCGImage, size: CGSize(width: 64, height: 64))
        let model = ScreenshotEditorModel(image: first)

        model.beginLongCapturePreview()
        model.append(image: second, direction: .horizontal)

        #expect(abs(model.image.size.width - 96) < 1)
        #expect(model.image.size.height == 64)
    }

    @Test
    func longCapturePrependsVerticalOverlap() throws {
        let source = try #require(makeGradientImage(width: 64, height: 96))
        let sourceCGImage = try #require(source.cgImage(forProposedRect: nil, context: nil, hints: nil))
        let firstCGImage = try #require(sourceCGImage.cropping(to: CGRect(x: 0, y: 32, width: 64, height: 64)))
        let secondCGImage = try #require(sourceCGImage.cropping(to: CGRect(x: 0, y: 0, width: 64, height: 64)))
        let model = ScreenshotEditorModel(image: NSImage(cgImage: firstCGImage, size: CGSize(width: 64, height: 64)))

        model.beginLongCapturePreview()
        model.append(
            image: NSImage(cgImage: secondCGImage, size: CGSize(width: 64, height: 64)),
            direction: .vertical
        )

        let combined = try #require(model.image.cgImage(forProposedRect: nil, context: nil, hints: nil))
        #expect(rgbaPixels(in: combined) == rgbaPixels(in: sourceCGImage))
    }

    @Test
    func longCapturePrependsHorizontalOverlap() throws {
        let source = try #require(makeGradientImage(width: 96, height: 64))
        let sourceCGImage = try #require(source.cgImage(forProposedRect: nil, context: nil, hints: nil))
        let firstCGImage = try #require(sourceCGImage.cropping(to: CGRect(x: 32, y: 0, width: 64, height: 64)))
        let secondCGImage = try #require(sourceCGImage.cropping(to: CGRect(x: 0, y: 0, width: 64, height: 64)))
        let model = ScreenshotEditorModel(image: NSImage(cgImage: firstCGImage, size: CGSize(width: 64, height: 64)))

        model.beginLongCapturePreview()
        model.append(
            image: NSImage(cgImage: secondCGImage, size: CGSize(width: 64, height: 64)),
            direction: .horizontal
        )

        let combined = try #require(model.image.cgImage(forProposedRect: nil, context: nil, hints: nil))
        #expect(rgbaPixels(in: combined) == rgbaPixels(in: sourceCGImage))
    }

    @Test
    func rectanglePixelateOnlyAffectsSelectedRegion() throws {
        let sourceImage = try #require(makeGradientImage(width: 96, height: 96))
        let model = ScreenshotEditorModel(image: sourceImage)
        let selection = CGRect(x: 24, y: 24, width: 48, height: 48)
        model.add(ScreenshotAnnotation(
            kind: .mosaic,
            rect: selection,
            obscureEffect: .pixelate,
            obscureStrength: 8
        ))

        let original = try #require(sourceImage.cgImage(forProposedRect: nil, context: nil, hints: nil))
        let mosaicked = try #require(
            model.imageApplyingMosaics().cgImage(forProposedRect: nil, context: nil, hints: nil)
        )
        let preview = try #require(
            model.mosaicPreviewImage.cgImage(forProposedRect: nil, context: nil, hints: nil)
        )
        #expect(rgbaPixels(in: preview) == rgbaPixels(in: mosaicked))
        let outsidePoints = [
            CGPoint(x: 8, y: 8),
            CGPoint(x: 87, y: 8),
            CGPoint(x: 8, y: 87),
            CGPoint(x: 87, y: 87),
        ]
        for point in outsidePoints {
            let before = try #require(pixelColor(in: original, at: point))
            let after = try #require(pixelColor(in: mosaicked, at: point))
            #expect(colorDistance(before, after) <= 2, "马赛克选区外像素不应变化")
        }
        try expectPixelsOutside(selection, unchangedFrom: original, to: mosaicked)

        let insidePoints = [
            CGPoint(x: 32, y: 32),
            CGPoint(x: 40, y: 40),
            CGPoint(x: 56, y: 56),
            CGPoint(x: 64, y: 64),
        ]
        let changedInside = insidePoints.contains { point in
            guard let before = pixelColor(in: original, at: point),
                  let after = pixelColor(in: mosaicked, at: point)
            else { return false }
            return colorDistance(before, after) > 8
        }
        #expect(changedInside, "马赛克应替换选区内的像素")
    }

    @Test
    func mosaicDraftPreviewMatchesCommittedEffect() throws {
        let sourceImage = try #require(makeCheckerboardImage(width: 96, height: 96))
        for effect in ScreenshotObscureEffect.allCases {
            let annotation = ScreenshotAnnotation(
                kind: .mosaic,
                rect: CGRect(x: 24, y: 24, width: 48, height: 48),
                lineWidth: 8,
                obscureShape: .rectangle,
                obscureEffect: effect
            )
            let model = ScreenshotEditorModel(image: sourceImage)

            let draft = try #require(
                model.imageApplyingMosaics(adding: annotation)
                    .cgImage(forProposedRect: nil, context: nil, hints: nil)
            )
            model.add(annotation)
            let committed = try #require(
                model.mosaicPreviewImage.cgImage(forProposedRect: nil, context: nil, hints: nil)
            )

            #expect(rgbaPixels(in: draft) == rgbaPixels(in: committed))
        }
    }

    @Test
    func brushPixelateOnlyAffectsPaintedPath() throws {
        let sourceImage = try #require(makeGradientImage(width: 96, height: 96))
        let model = ScreenshotEditorModel(image: sourceImage)
        let affectedBounds = CGRect(x: 10, y: 38, width: 76, height: 20)
        model.add(ScreenshotAnnotation(
            kind: .mosaic,
            points: [CGPoint(x: 20, y: 48), CGPoint(x: 76, y: 48)],
            lineWidth: 4,
            obscureShape: .brush,
            obscureEffect: .pixelate
        ))

        let original = try #require(sourceImage.cgImage(forProposedRect: nil, context: nil, hints: nil))
        let mosaicked = try #require(
            model.imageApplyingMosaics().cgImage(forProposedRect: nil, context: nil, hints: nil)
        )
        for point in [CGPoint(x: 48, y: 18), CGPoint(x: 8, y: 8)] {
            let before = try #require(pixelColor(in: original, at: point))
            let after = try #require(pixelColor(in: mosaicked, at: point))
            #expect(colorDistance(before, after) <= 2, "画笔路径外像素不应变化")
        }
        try expectPixelsOutside(affectedBounds, unchangedFrom: original, to: mosaicked)

        let changedOnPath = [32, 40, 56, 64].contains { x in
            guard let before = pixelColor(in: original, at: CGPoint(x: x, y: 48)),
                  let after = pixelColor(in: mosaicked, at: CGPoint(x: x, y: 48))
            else { return false }
            return colorDistance(before, after) > 8
        }
        #expect(changedOnPath, "画笔路径上的像素应被马赛克处理")
    }

    @Test
    func rectangleBlurOnlyAffectsSelectedRegion() throws {
        let sourceImage = try #require(makeCheckerboardImage(width: 96, height: 96))
        let model = ScreenshotEditorModel(image: sourceImage)
        let selection = CGRect(x: 24, y: 24, width: 48, height: 48)
        model.add(ScreenshotAnnotation(
            kind: .mosaic,
            rect: selection,
            lineWidth: 8,
            obscureShape: .rectangle,
            obscureEffect: .blur
        ))

        let original = try #require(sourceImage.cgImage(forProposedRect: nil, context: nil, hints: nil))
        let blurred = try #require(
            model.imageApplyingMosaics().cgImage(forProposedRect: nil, context: nil, hints: nil)
        )
        let outside = CGPoint(x: 8, y: 8)
        let outsideBefore = try #require(pixelColor(in: original, at: outside))
        let outsideAfter = try #require(pixelColor(in: blurred, at: outside))
        #expect(colorDistance(outsideBefore, outsideAfter) <= 2, "模糊选区外像素不应变化")
        try expectPixelsOutside(selection, unchangedFrom: original, to: blurred)

        let center = CGPoint(x: 48, y: 48)
        let centerBefore = try #require(pixelColor(in: original, at: center))
        let centerAfter = try #require(pixelColor(in: blurred, at: center))
        #expect(colorDistance(centerBefore, centerAfter) > 30, "模糊选区内的高频像素应被平滑")
    }

    @Test
    func brushBlurOnlyAffectsPaintedPath() throws {
        let sourceImage = try #require(makeCheckerboardImage(width: 96, height: 96))
        let model = ScreenshotEditorModel(image: sourceImage)
        let affectedBounds = CGRect(x: 10, y: 38, width: 76, height: 20)
        model.add(ScreenshotAnnotation(
            kind: .mosaic,
            points: [CGPoint(x: 20, y: 48), CGPoint(x: 76, y: 48)],
            lineWidth: 4,
            obscureShape: .brush,
            obscureEffect: .blur
        ))

        let original = try #require(sourceImage.cgImage(forProposedRect: nil, context: nil, hints: nil))
        let blurred = try #require(
            model.imageApplyingMosaics().cgImage(forProposedRect: nil, context: nil, hints: nil)
        )
        try expectPixelsOutside(affectedBounds, unchangedFrom: original, to: blurred)

        let changedOnPath = [32, 40, 48, 56, 64].contains { x in
            guard let before = pixelColor(in: original, at: CGPoint(x: x, y: 48)),
                  let after = pixelColor(in: blurred, at: CGPoint(x: x, y: 48))
            else { return false }
            return colorDistance(before, after) > 30
        }
        #expect(changedOnPath, "画笔路径上的高频像素应被模糊")
    }

    @Test
    func obscureAnnotationsKeepTheirCreationShapeAndEffectAcrossHistory() {
        let model = ScreenshotEditorModel(image: NSImage(size: CGSize(width: 96, height: 96)))
        model.add(ScreenshotAnnotation(
            kind: .mosaic,
            rect: CGRect(x: 8, y: 8, width: 24, height: 24),
            obscureShape: .rectangle,
            obscureEffect: .pixelate
        ))
        model.add(ScreenshotAnnotation(
            kind: .mosaic,
            points: [CGPoint(x: 40, y: 40), CGPoint(x: 72, y: 72)],
            obscureShape: .brush,
            obscureEffect: .blur
        ))

        model.obscureShape = .rectangle
        model.obscureEffect = .pixelate
        model.undo()
        model.redo()

        #expect(model.annotations.map(\.obscureShape) == [.rectangle, .brush])
        #expect(model.annotations.map(\.obscureEffect) == [.pixelate, .blur])
    }

    @Test
    func obscureOptionsContainOnlyRectangleBrushPixelateAndBlur() {
        #expect(ScreenshotObscureShape.allCases.map(\.rawValue) == ["rectangle", "brush"])
        #expect(ScreenshotObscureEffect.allCases.map(\.rawValue) == ["blur", "pixelate"])
        #expect(!ScreenshotTool.allCases.map(\.rawValue).contains { $0.localizedCaseInsensitiveContains("erase") })
    }

    @Test
    func obscureStrengthDrivesTheEffectWithoutTheBrushWidth() throws {
        let sourceImage = try #require(makeGradientImage(width: 96, height: 96))
        let selection = CGRect(x: 24, y: 24, width: 48, height: 48)

        func obscured(strength: CGFloat, lineWidth: CGFloat) throws -> CGImage {
            let model = ScreenshotEditorModel(image: sourceImage)
            model.add(ScreenshotAnnotation(
                kind: .mosaic,
                rect: selection,
                lineWidth: lineWidth,
                obscureEffect: .pixelate,
                obscureStrength: strength
            ))
            return try #require(
                model.imageApplyingMosaics().cgImage(forProposedRect: nil, context: nil, hints: nil)
            )
        }

        let thinBrush = try obscured(strength: 4, lineWidth: 1)
        let thickBrush = try obscured(strength: 4, lineWidth: 12)
        #expect(rgbaPixels(in: thinBrush) == rgbaPixels(in: thickBrush), "画笔粗细不应影响处理强度")

        let weak = try obscured(strength: 2, lineWidth: 3)
        let strong = try obscured(strength: 12, lineWidth: 3)
        #expect(rgbaPixels(in: weak) != rgbaPixels(in: strong), "强度滑块应改变处理效果")
    }

    @Test
    func obscureBrushCoverageFollowsLineWidthNotStrength() throws {
        let sourceImage = try #require(makeCheckerboardImage(width: 96, height: 96))
        let original = try #require(sourceImage.cgImage(forProposedRect: nil, context: nil, hints: nil))
        let stroke = [CGPoint(x: 20, y: 48), CGPoint(x: 76, y: 48)]
        let offStroke = CGPoint(x: 48, y: 70)

        func obscured(lineWidth: CGFloat, strength: CGFloat) throws -> CGImage {
            let model = ScreenshotEditorModel(image: sourceImage)
            model.add(ScreenshotAnnotation(
                kind: .mosaic,
                points: stroke,
                lineWidth: lineWidth,
                obscureShape: .brush,
                obscureEffect: .pixelate,
                obscureStrength: strength
            ))
            return try #require(
                model.imageApplyingMosaics().cgImage(forProposedRect: nil, context: nil, hints: nil)
            )
        }

        func changedOffStroke(in image: CGImage) throws -> Bool {
            let before = try #require(pixelColor(in: original, at: offStroke))
            let after = try #require(pixelColor(in: image, at: offStroke))
            return colorDistance(before, after) > 8
        }

        #expect(try !changedOffStroke(in: try obscured(lineWidth: 1, strength: 6)))
        #expect(try changedOffStroke(in: try obscured(lineWidth: 12, strength: 6)))
        #expect(
            try !changedOffStroke(in: try obscured(lineWidth: 1, strength: 12)),
            "强度不应扩大涂抹范围"
        )
    }

    @Test
    func selectedObscureRegionAcceptsNewStrengthAndBrushWidth() throws {
        let sourceImage = try #require(makeGradientImage(width: 96, height: 96))
        let model = ScreenshotEditorModel(image: sourceImage)
        let region = ScreenshotAnnotation(
            kind: .mosaic,
            rect: CGRect(x: 24, y: 24, width: 48, height: 48),
            lineWidth: 3,
            obscureEffect: .pixelate,
            obscureStrength: 4
        )
        model.add(region)
        let before = try #require(
            model.imageApplyingMosaics().cgImage(forProposedRect: nil, context: nil, hints: nil)
        )

        model.applySelectedStyle(to: region.id, obscureStrength: 12)

        func stored() -> ScreenshotAnnotation? {
            model.annotations.first(where: { $0.id == region.id })
        }

        #expect(stored()?.obscureStrength == 12)
        let after = try #require(
            model.imageApplyingMosaics().cgImage(forProposedRect: nil, context: nil, hints: nil)
        )
        #expect(rgbaPixels(in: before) != rgbaPixels(in: after), "重调强度应重新出图")

        model.applySelectedStyle(to: region.id, lineWidth: 9)
        #expect(stored()?.lineWidth == 9)
        #expect(stored()?.obscureStrength == 12, "改粗细不应重置强度")

        model.undo()
        #expect(stored()?.lineWidth == 3)
        model.undo()
        #expect(stored()?.obscureStrength == 4)
    }

    @Test
    func obscureToolSelectsAnExistingRegionInsteadOfStackingANewOne() async throws {
        let size = CGSize(width: 400, height: 300)
        let selection = CGRect(x: 60, y: 50, width: 220, height: 140)
        let image = try #require(makeGradientImage(width: 400, height: 300))
        let model = ScreenshotEditorModel(image: NSImage(size: selection.size))
        let selectionState = ScreenshotAnnotationSelectionState()
        model.tool = .mosaic
        model.obscureShape = .rectangle
        model.obscureStrength = 9
        let hostingView = NSHostingView(rootView:
            ScreenshotEditorView(
                model: model,
                selectionState: selectionState,
                overlayConfiguration: ScreenshotEditorOverlayConfiguration(
                    backgroundImage: image,
                    initialSelection: selection,
                    cropImage: { _ in image }
                ),
                onClose: {},
                onCopy: {},
                onPinToggle: { _ in },
                onLongCapture: {}
            )
            .frame(width: size.width, height: size.height))
        let window = NSWindow(
            contentRect: CGRect(origin: .zero, size: size),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.alphaValue = 0
        window.contentView = hostingView
        func settle() async {
            for _ in 0..<3 {
                hostingView.layoutSubtreeIfNeeded()
                await Task.yield()
            }
        }
        await settle()
        let interactionView = try #require(
            findSubview(ScreenshotPointerInteractionNSView.self, in: hostingView)
        )

        try sendMouseDrag(
            from: CGPoint(x: 30, y: 30),
            to: CGPoint(x: 130, y: 110),
            through: interactionView,
            in: window
        )
        #expect(model.annotations.count == 1)
        let region = try #require(model.annotations.first)
        #expect(region.kind == .mosaic)
        #expect(region.obscureStrength == 9)

        model.obscureStrength = 3
        await settle()

        try sendMouseDrag(
            from: CGPoint(x: 70, y: 70),
            to: CGPoint(x: 90, y: 90),
            through: interactionView,
            in: window
        )
        await settle()

        #expect(model.annotations.count == 1, "起点落在已有区域内不应再叠一层")
        #expect(selectionState.selectedAnnotationID == region.id)
        #expect(model.obscureStrength == 9, "选中已有区域应把它的强度回填到工具栏")

        model.obscureStrength = 12
        await settle()
        #expect(model.annotations.first?.obscureStrength == 12, "滑块应重调选中区域")
    }

    @Test
    func obscureStrengthSliderOnlyRetunesARegionUsingThatEffect() async throws {
        let size = CGSize(width: 400, height: 300)
        let selection = CGRect(x: 60, y: 50, width: 220, height: 140)
        let image = try #require(makeGradientImage(width: 400, height: 300))
        let model = ScreenshotEditorModel(image: NSImage(size: selection.size))
        let selectionState = ScreenshotAnnotationSelectionState()
        model.tool = .mosaic
        model.obscureShape = .rectangle
        model.obscureEffect = .blur
        model.blurStrength = 9
        let hostingView = NSHostingView(rootView:
            ScreenshotEditorView(
                model: model,
                selectionState: selectionState,
                overlayConfiguration: ScreenshotEditorOverlayConfiguration(
                    backgroundImage: image,
                    initialSelection: selection,
                    cropImage: { _ in image }
                ),
                onClose: {},
                onCopy: {},
                onPinToggle: { _ in },
                onLongCapture: {}
            )
            .frame(width: size.width, height: size.height))
        let window = NSWindow(
            contentRect: CGRect(origin: .zero, size: size),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.alphaValue = 0
        window.contentView = hostingView
        func settle() async {
            for _ in 0..<3 {
                hostingView.layoutSubtreeIfNeeded()
                await Task.yield()
            }
        }
        await settle()
        let interactionView = try #require(
            findSubview(ScreenshotPointerInteractionNSView.self, in: hostingView)
        )

        try sendMouseDrag(
            from: CGPoint(x: 30, y: 30),
            to: CGPoint(x: 130, y: 110),
            through: interactionView,
            in: window
        )
        let region = try #require(model.annotations.first)
        #expect(region.obscureEffect == .blur)
        #expect(region.obscureStrength == 9)

        try sendMouseDrag(
            from: CGPoint(x: 70, y: 70),
            to: CGPoint(x: 90, y: 90),
            through: interactionView,
            in: window
        )
        await settle()
        #expect(selectionState.selectedAnnotationID == region.id)
        #expect(model.blurStrength == 9, "选中模糊区域应回填模糊度滑块")

        model.pixelateStrength = 12
        await settle()
        #expect(model.annotations.first?.obscureStrength == 9, "格子滑块不应改动模糊区域")

        model.blurStrength = 5
        await settle()
        #expect(model.annotations.first?.obscureStrength == 5, "模糊度滑块应重调模糊区域")
    }

    @Test
    func mosaicBlurSliderRetunesTheSelectedMosaicWithoutTouchingItsBlocks() async throws {
        let size = CGSize(width: 400, height: 300)
        let selection = CGRect(x: 60, y: 50, width: 220, height: 140)
        let image = try #require(makeGradientImage(width: 400, height: 300))
        let model = ScreenshotEditorModel(image: NSImage(size: selection.size))
        let selectionState = ScreenshotAnnotationSelectionState()
        model.tool = .mosaic
        model.obscureShape = .rectangle
        model.obscureEffect = .pixelate
        model.pixelateStrength = 7
        let hostingView = NSHostingView(rootView:
            ScreenshotEditorView(
                model: model,
                selectionState: selectionState,
                overlayConfiguration: ScreenshotEditorOverlayConfiguration(
                    backgroundImage: image,
                    initialSelection: selection,
                    cropImage: { _ in image }
                ),
                onClose: {},
                onCopy: {},
                onPinToggle: { _ in },
                onLongCapture: {}
            )
            .frame(width: size.width, height: size.height))
        let window = NSWindow(
            contentRect: CGRect(origin: .zero, size: size),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.alphaValue = 0
        window.contentView = hostingView
        func settle() async {
            for _ in 0..<3 {
                hostingView.layoutSubtreeIfNeeded()
                await Task.yield()
            }
        }
        await settle()
        let interactionView = try #require(
            findSubview(ScreenshotPointerInteractionNSView.self, in: hostingView)
        )

        try sendMouseDrag(
            from: CGPoint(x: 30, y: 30),
            to: CGPoint(x: 130, y: 110),
            through: interactionView,
            in: window
        )
        let region = try #require(model.annotations.first)
        #expect(region.obscureEffect == .pixelate)
        #expect(region.obscurePixelateStrength == 7)
        #expect(region.obscureBlurStrength == 0)

        try sendMouseDrag(
            from: CGPoint(x: 70, y: 70),
            to: CGPoint(x: 90, y: 90),
            through: interactionView,
            in: window
        )
        await settle()
        #expect(selectionState.selectedAnnotationID == region.id)
        #expect(model.pixelateStrength == 7, "选中马赛克应回填格子滑块")
        #expect(model.mosaicBlurStrength == 0, "选中马赛克应回填它的模糊叠加值")

        model.mosaicBlurStrength = 6
        await settle()
        #expect(model.annotations.first?.obscureBlurStrength == 6, "模糊滑块应给马赛克叠上模糊")
        #expect(model.annotations.first?.obscurePixelateStrength == 7, "叠模糊不应改动格子大小")

        model.blurStrength = 11
        await settle()
        #expect(
            model.annotations.first?.obscureBlurStrength == 6,
            "模糊效果自己的强度不应串到马赛克区域"
        )
    }

    @Test(arguments: ScreenshotObscureShape.allCases, [CGFloat(0), ScreenshotAnnotation.obscureStrengthUpperBound])
    func mosaicExportDiscardsSourcePixels(shape: ScreenshotObscureShape, softness: CGFloat) throws {
        func export(_ source: NSImage) throws -> [UInt8] {
            let model = ScreenshotEditorModel(image: source)
            model.add(ScreenshotAnnotation(
                kind: .mosaic,
                points: [CGPoint(x: 10, y: 10), CGPoint(x: 38, y: 38)],
                rect: CGRect(x: 8.4, y: 8.4, width: 31.2, height: 31.2),
                lineWidth: 2,
                obscureShape: shape,
                obscureEffect: .pixelate,
                obscureStrength: 1,
                obscureBlurStrength: softness
            ))
            let png = try #require(model.pngData())
            let output = try #require(NSBitmapImageRep(data: png)?.cgImage)
            return try #require(rgbaPixels(in: output))
        }

        let firstSource = try #require(makeGradientImage(width: 48, height: 48))
        let secondSource = try #require(makeClusteredNoiseImage(width: 48, height: 48, clusterSize: 4))
        let firstCGImage = try #require(firstSource.cgImage(forProposedRect: nil, context: nil, hints: nil))
        let secondCGImage = try #require(secondSource.cgImage(forProposedRect: nil, context: nil, hints: nil))
        let firstOriginal = try #require(rgbaPixels(in: firstCGImage))
        let secondOriginal = try #require(rgbaPixels(in: secondCGImage))
        let first = try export(firstSource)
        let second = try export(secondSource)
        var replacedPixels = 0
        var leakedPixels = 0
        for offset in stride(from: 0, to: first.count, by: 4) {
            let firstOut = first[offset..<(offset + 4)]
            let secondOut = second[offset..<(offset + 4)]
            if firstOut == secondOut {
                #expect(first[offset + 3] == 255)
                replacedPixels += 1
            } else if firstOut != firstOriginal[offset..<(offset + 4)]
                || secondOut != secondOriginal[offset..<(offset + 4)] {
                leakedPixels += 1
            }
        }
        #expect(replacedPixels > 400)
        #expect(leakedPixels == 0)
    }

    @Test
    func mosaicPrecedesBlurSoSecretsCannotBleedIntoBlurredNeighbors() throws {
        func source(secretColor: NSColor) throws -> NSImage {
            let bitmap = try #require(NSBitmapImageRep(
                bitmapDataPlanes: nil, pixelsWide: 80, pixelsHigh: 40,
                bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
            ))
            bitmap.size = CGSize(width: 80, height: 40)
            for y in 0..<40 {
                for x in 0..<80 {
                    bitmap.setColor(x < 40 ? secretColor : NSColor(deviceRed: 0.5, green: 0.5, blue: 0.5, alpha: 1),
                                    atX: x, y: y)
                }
            }
            let image = NSImage(size: bitmap.size)
            image.addRepresentation(bitmap)
            return image
        }
        func export(_ image: NSImage) throws -> [UInt8] {
            let model = ScreenshotEditorModel(image: image)
            model.add(ScreenshotAnnotation(kind: .mosaic, rect: CGRect(x: 32, y: 0, width: 48, height: 40),
                                           obscureEffect: .blur, obscureStrength: 8))
            model.add(ScreenshotAnnotation(kind: .mosaic, rect: CGRect(x: 0, y: 0, width: 40, height: 40),
                                           obscureEffect: .pixelate, obscureStrength: 4))
            let png = try #require(model.pngData())
            let output = try #require(NSBitmapImageRep(data: png)?.cgImage)
            return try #require(rgbaPixels(in: output))
        }

        let redSecret = try export(source(secretColor: NSColor(deviceRed: 1, green: 0, blue: 0, alpha: 1)))
        let blueSecret = try export(source(secretColor: NSColor(deviceRed: 0, green: 0, blue: 1, alpha: 1)))
        #expect(redSecret.elementsEqual(blueSecret))
    }

    @Test
    func mosaicFailurePreventsPinningUnredactedImage() throws {
        let image = try #require(makeGradientImage(width: 120, height: 80))
        let pixels = try #require(image.cgImage(forProposedRect: nil, context: nil, hints: nil))
        let controller = ScreenshotEditorWindowController(
            image: image, screenImage: image, screenCGImage: pixels, screen: nil,
            captureRect: CGRect(origin: .zero, size: image.size), capturedApplication: nil,
            onStash: { _, _, _ in }, writeImageToPasteboard: { _ in true },
            presentSavePanel: { _, _ in }, onClose: {}
        )
        defer { controller.close() }
        let window = try #require(controller.window as? ScreenshotEditorWindow)
        window.alphaValue = 0
        let host = try #require(window.contentView as? NSHostingView<AppLanguageEnvironment<ScreenshotEditorView>>)
        let model = host.rootView.content.model
        model.beginLongCapturePreview()
        model.add(ScreenshotAnnotation(kind: .mosaic, rect: CGRect(x: 10, y: 10, width: 40, height: 24),
                                       obscureEffect: .pixelate))
        model.renderingDependencies.makeMaskImage = { _ in nil }
        controller.setPinned(true)
        #expect(!controller.isPinnedPresentation && !model.isPinned)
        #expect(model.isLongCapturePreviewing)
        #expect(model.statusMessage == AppLocalization.text("图片生成失败"))
    }

    @Test
    func mosaicSoftnessReducesContrastButKeepsSharpBlocks() throws {
        let region = CGRect(x: 12, y: 12, width: 96, height: 96)
        let source = try #require(makeClusteredNoiseImage(width: 120, height: 120, clusterSize: 24))
        let original = try #require(source.cgImage(forProposedRect: nil, context: nil, hints: nil))
        func obscured(blurStrength: CGFloat) throws -> CGImage {
            let model = ScreenshotEditorModel(image: source)
            model.add(ScreenshotAnnotation(
                kind: .mosaic, rect: region, obscureEffect: .pixelate,
                obscureStrength: 4, obscureBlurStrength: blurStrength
            ))
            return try #require(model.imageApplyingMosaics().cgImage(forProposedRect: nil, context: nil, hints: nil))
        }

        let plain = try obscured(blurStrength: 0)
        let soft = try obscured(blurStrength: ScreenshotAnnotation.obscureStrengthUpperBound)
        let plainContrast = try #require(adjacentBlockContrast(in: plain, blockSize: 12, within: region))
        let softContrast = try #require(adjacentBlockContrast(in: soft, blockSize: 12, within: region))
        #expect(softContrast < plainContrast)
        #expect(Double(softContrast) >= Double(plainContrast) * 0.7)
        let blockRun = try #require(longestFlatRun(in: soft, alongRow: 60, from: 24, through: 95))
        #expect(blockRun >= 10)
        try expectPixelsOutside(region, unchangedFrom: original, to: plain)
        try expectPixelsOutside(region, unchangedFrom: original, to: soft)
    }

    @Test
    func eachObscureEffectCarriesOnlyTheStrengthsItUses() throws {
        let mosaic = ScreenshotAnnotation(
            kind: .mosaic,
            obscureEffect: .pixelate,
            obscureStrength: 6
        )
        #expect(mosaic.obscurePixelateStrength == 6)
        #expect(mosaic.obscureBlurStrength == 0, "马赛克默认不叠模糊，观感与拆分前一致")

        let blurred = ScreenshotAnnotation(
            kind: .mosaic,
            obscureEffect: .blur,
            obscureStrength: 6
        )
        #expect(blurred.obscureBlurStrength == 6, "模糊效果的主参数就是模糊程度")
        #expect(blurred.obscureStrength == 6)

        let model = ScreenshotEditorModel(image: try #require(makeGradientImage(width: 64, height: 64)))
        #expect(model.mosaicBlurStrength == 0)
        model.obscureEffect = .pixelate
        model.pixelateStrength = 7
        model.mosaicBlurStrength = 5
        #expect(model.obscureStrength == 7)
        #expect(model.obscureBlurStrength == 5)
        model.obscureEffect = .blur
        model.blurStrength = 9
        #expect(model.obscureStrength == 9)
        #expect(model.obscureBlurStrength == 9, "模糊效果下模糊滑块就是它的强度")
    }

    @Test
    func obscureDraftWithAnExistingIDReplacesTheStoredRegion() throws {
        let sourceImage = try #require(makeGradientImage(width: 96, height: 96))
        let original = try #require(
            sourceImage.cgImage(forProposedRect: nil, context: nil, hints: nil)
        )
        let region = ScreenshotAnnotation(
            kind: .mosaic,
            rect: CGRect(x: 8, y: 8, width: 32, height: 32),
            lineWidth: 3,
            obscureShape: .rectangle,
            obscureEffect: .pixelate,
            obscureStrength: 8
        )
        let model = ScreenshotEditorModel(image: sourceImage)
        model.add(region)

        var moved = region
        moved.rect = CGRect(x: 56, y: 56, width: 32, height: 32)
        let live = try #require(
            model.imageApplyingMosaics(adding: moved)
                .cgImage(forProposedRect: nil, context: nil, hints: nil)
        )

        let reference = ScreenshotEditorModel(image: sourceImage)
        reference.add(moved)
        let committed = try #require(
            reference.mosaicPreviewImage.cgImage(forProposedRect: nil, context: nil, hints: nil)
        )
        #expect(rgbaPixels(in: live) == rgbaPixels(in: committed), "拖动中的打码应替换原位置而非叠加一层")

        let vacated = CGPoint(x: 24, y: 24)
        let before = try #require(pixelColor(in: original, at: vacated))
        let after = try #require(pixelColor(in: live, at: vacated))
        #expect(colorDistance(before, after) <= 8, "离开的位置应恢复原始像素")
    }

    @Test
    func eachObscureEffectRemembersItsOwnStrength() {
        let model = ScreenshotEditorModel(image: NSImage(size: CGSize(width: 32, height: 32)))
        model.obscureEffect = .pixelate
        model.obscureStrength = 10
        #expect(model.pixelateStrength == 10)

        model.obscureEffect = .blur
        model.obscureStrength = 6
        #expect(model.blurStrength == 6)
        #expect(model.pixelateStrength == 10, "调模糊度不应覆盖格子大小")

        model.obscureEffect = .pixelate
        #expect(model.obscureStrength == 10)
    }

    @Test
    func pinnedFocusStateOnlyActivatesAfterClickWhilePointerAndWindowAreFocused() {
        let state = ScreenshotPinnedFocusState()
        #expect(!state.isActive)

        state.isPointerInside = true
        #expect(!state.isActive)

        state.isSelected = true
        #expect(state.isActive)

        state.windowIsKey = false
        #expect(!state.isActive)

        state.windowIsKey = true
        state.isPointerInside = false
        #expect(!state.isActive)
    }

    @Test
    func pinnedPointerInteractionReportsClickAndPointerBoundary() throws {
        var clickCount = 0
        var focusChanges: [Bool] = []
        let view = ScreenshotPointerInteractionNSView(frame: CGRect(x: 0, y: 0, width: 320, height: 200))
        view.onPointerClick = { clickCount += 1 }
        view.onPointerFocusChange = { focusChanges.append($0) }
        let window = NSWindow(
            contentRect: CGRect(x: 0, y: 0, width: 320, height: 200),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.alphaValue = 0
        window.contentView = view
        view.updateTrackingAreas()
        let event = try #require(mouseEvent(
            type: .leftMouseDown,
            location: CGPoint(x: 80, y: 50),
            window: window,
            eventNumber: 1
        ))

        #expect(!window.isVisible)
        view.mouseEntered(with: event)
        view.mouseDown(with: event)
        view.mouseExited(with: event)

        #expect(!window.isVisible)
        #expect(clickCount == 1)
        #expect(focusChanges == [true, false])
    }

    @Test
    func rectangleAnnotationCanBeEditedByReplacingWithSameID() {
        let model = ScreenshotEditorModel(image: NSImage(size: CGSize(width: 320, height: 200)))
        let originalID = UUID()
        model.add(ScreenshotAnnotation(
            id: originalID,
            kind: .rectangle,
            rect: CGRect(x: 20, y: 20, width: 60, height: 40),
            color: ScreenshotRGBA.accent,
            lineWidth: 4
        ))
        #expect(model.annotations.count == 1)
        #expect(model.annotations.first?.rect.width == 60)

        model.add(ScreenshotAnnotation(
            id: originalID,
            kind: .rectangle,
            rect: CGRect(x: 20, y: 20, width: 80, height: 50),
            color: ScreenshotRGBA.accent,
            lineWidth: 4
        ))
        #expect(model.annotations.count == 1)
        #expect(model.annotations.first?.rect.width == 80)
    }

    @Test
    func textAnnotationSupportsInPlaceEditing() {
        let model = ScreenshotEditorModel(image: NSImage(size: CGSize(width: 320, height: 200)))
        model.tool = .text
        model.add(ScreenshotAnnotation(
            kind: .text,
            points: [CGPoint(x: 50, y: 50)],
            text: "原始文本",
            color: model.color,
            fontSize: 24
        ))
        #expect(model.annotations.count == 1)
        #expect(model.annotations.first?.text == "原始文本")

        if let existing = model.annotations.first {
            var edited = existing
            edited.text = "修改后文本"
            model.add(edited)
        }
        #expect(model.annotations.count == 1)
        #expect(model.annotations.first?.text == "修改后文本")
    }

    @Test
    func imageExportCommitsPendingTextDraftForNewAnnotation() throws {
        let sourceImage = try #require(makeGradientImage(width: 200, height: 120))
        let model = ScreenshotEditorModel(image: sourceImage)
        let annotationID = UUID()
        model.add(ScreenshotAnnotation(
            id: annotationID,
            kind: .text,
            points: [CGPoint(x: 80, y: 60)],
            rect: CGRect(x: 80, y: 50, width: 80, height: 20)
        ), saveUndo: false)

        model.beginTextDraft(id: annotationID, text: "", isNew: true)
        model.updateTextDraft(id: annotationID, text: "自动保存", isNew: true)

        let data = try #require(model.pngData())

        #expect(!data.isEmpty)
        #expect(model.pendingTextDraft == nil)
        #expect(model.annotations.count == 1)
        #expect(model.annotations.first?.text == "自动保存")
    }

    @Test
    func imageExportCommitsPendingTextDraftForExistingAnnotation() throws {
        let sourceImage = try #require(makeGradientImage(width: 200, height: 120))
        let model = ScreenshotEditorModel(image: sourceImage)
        let annotationID = UUID()
        model.add(ScreenshotAnnotation(
            id: annotationID,
            kind: .text,
            points: [CGPoint(x: 80, y: 60)],
            rect: CGRect(x: 80, y: 50, width: 80, height: 20),
            text: "原始文本"
        ), saveUndo: false)

        model.beginTextDraft(id: annotationID, text: "原始文本", isNew: false)
        model.updateTextDraft(id: annotationID, text: "导出后的文本", isNew: false)

        _ = try #require(model.pngData())

        #expect(model.pendingTextDraft == nil)
        #expect(model.annotations.first?.text == "导出后的文本")
        #expect(model.canUndo)

        model.undo()
        #expect(model.annotations.first?.text == "原始文本")
    }

    @Test
    func imageExportDiscardsEmptyNewTextDraft() throws {
        let sourceImage = try #require(makeGradientImage(width: 200, height: 120))
        let model = ScreenshotEditorModel(image: sourceImage)
        let annotationID = UUID()
        model.add(ScreenshotAnnotation(
            id: annotationID,
            kind: .text,
            points: [CGPoint(x: 80, y: 60)],
            rect: CGRect(x: 80, y: 50, width: 80, height: 20)
        ), saveUndo: false)

        model.beginTextDraft(id: annotationID, text: "", isNew: true)

        _ = try #require(model.pngData())

        #expect(model.pendingTextDraft == nil)
        #expect(model.annotations.isEmpty)
        #expect(!model.canUndo)
    }

    @Test
    func imageExportCommitsPendingShapeDraft() throws {
        let sourceImage = try #require(makeGradientImage(width: 200, height: 120))
        let model = ScreenshotEditorModel(image: sourceImage)
        let rect = CGRect(x: 20, y: 30, width: 60, height: 40)
        model.updatePendingAnnotationDraft(ScreenshotAnnotation(
            kind: .rectangle,
            rect: rect,
            lineWidth: 4
        ))

        _ = try #require(model.pngData())

        #expect(model.pendingAnnotationDraft == nil)
        #expect(model.annotations.count == 1)
        #expect(model.annotations.first?.kind == .rectangle)
        #expect(model.annotations.first?.rect == rect)
        #expect(model.canUndo)
    }

    @Test
    func imageExportCommitsPendingNumberDraftAndAdvancesCounter() throws {
        let sourceImage = try #require(makeGradientImage(width: 200, height: 120))
        let model = ScreenshotEditorModel(image: sourceImage)
        model.updatePendingAnnotationDraft(model.numberAnnotation(at: CGPoint(x: 40, y: 50)))

        _ = try #require(model.pngData())

        #expect(model.pendingAnnotationDraft == nil)
        #expect(model.annotations.map(\.number) == [1])

        model.addNumber(at: CGPoint(x: 90, y: 50))
        #expect(model.annotations.map(\.number) == [1, 2])
    }

    @Test
    func imageExportCommitsPendingBrushAndArrowDrafts() throws {
        let sourceImage = try #require(makeGradientImage(width: 200, height: 120))
        let brushModel = ScreenshotEditorModel(image: sourceImage)
        brushModel.updatePendingAnnotationDraft(ScreenshotAnnotation(
            kind: .brush,
            points: [CGPoint(x: 10, y: 10), CGPoint(x: 25, y: 40), CGPoint(x: 60, y: 70)],
            lineWidth: 5
        ))

        _ = try #require(brushModel.pngData())

        #expect(brushModel.pendingAnnotationDraft == nil)
        #expect(brushModel.annotations.first?.kind == .brush)
        #expect(brushModel.annotations.first?.points.count == 3)

        let arrowModel = ScreenshotEditorModel(image: sourceImage)
        arrowModel.updatePendingAnnotationDraft(ScreenshotAnnotation(
            kind: .arrow,
            points: [CGPoint(x: 10, y: 10), CGPoint(x: 90, y: 80)],
            arrowStyle: .tapered
        ))

        _ = try #require(arrowModel.pngData())

        #expect(arrowModel.pendingAnnotationDraft == nil)
        #expect(arrowModel.annotations.first?.kind == .arrow)
        #expect(arrowModel.annotations.first?.arrowStyle == .tapered)
    }

    @Test
    func imageExportCommitsPendingMosaicDraftAndRefreshesPreview() throws {
        let sourceImage = try #require(makeGradientImage(width: 200, height: 120))
        let model = ScreenshotEditorModel(image: sourceImage)
        #expect(model.mosaicPreviewImage === sourceImage)

        model.updatePendingAnnotationDraft(ScreenshotAnnotation(
            kind: .mosaic,
            rect: CGRect(x: 20, y: 20, width: 80, height: 60),
            obscureShape: .rectangle,
            obscureEffect: .pixelate
        ))

        _ = try #require(model.pngData())

        #expect(model.pendingAnnotationDraft == nil)
        #expect(model.annotations.first?.kind == .mosaic)
        #expect(model.mosaicPreviewImage !== sourceImage)
    }

    @Test
    func imageExportCommitsPendingEditDraftWithoutDuplicatingAnnotation() throws {
        let sourceImage = try #require(makeGradientImage(width: 200, height: 120))
        let model = ScreenshotEditorModel(image: sourceImage)
        let annotationID = UUID()
        model.add(ScreenshotAnnotation(
            id: annotationID,
            kind: .ellipse,
            rect: CGRect(x: 10, y: 10, width: 40, height: 40)
        ), saveUndo: false)

        var moved = try #require(model.annotations.first)
        moved.rect = CGRect(x: 60, y: 70, width: 40, height: 40)
        model.updatePendingAnnotationDraft(moved)

        _ = try #require(model.pngData())

        #expect(model.pendingAnnotationDraft == nil)
        #expect(model.annotations.count == 1)
        #expect(model.annotations.first?.id == annotationID)
        #expect(model.annotations.first?.rect == CGRect(x: 60, y: 70, width: 40, height: 40))
    }

    @Test
    func imageExportCommitsPendingTextAndShapeDraftsTogether() throws {
        let sourceImage = try #require(makeGradientImage(width: 200, height: 120))
        let model = ScreenshotEditorModel(image: sourceImage)
        let textID = UUID()
        model.add(ScreenshotAnnotation(
            id: textID,
            kind: .text,
            points: [CGPoint(x: 80, y: 60)],
            rect: CGRect(x: 80, y: 50, width: 80, height: 20)
        ), saveUndo: false)
        model.beginTextDraft(id: textID, text: "", isNew: true)
        model.updateTextDraft(id: textID, text: "备注", isNew: true)
        model.updatePendingAnnotationDraft(ScreenshotAnnotation(
            kind: .brush,
            points: [CGPoint(x: 10, y: 10), CGPoint(x: 30, y: 40)]
        ))

        _ = try #require(model.pngData())

        #expect(model.pendingTextDraft == nil)
        #expect(model.pendingAnnotationDraft == nil)
        #expect(model.annotations.count == 2)
        #expect(model.annotations.contains { $0.kind == .text && $0.text == "备注" })
        #expect(model.annotations.contains { $0.kind == .brush })
    }

    @Test
    func imageExportWithoutPendingAnnotationDraftLeavesAnnotationsUntouched() throws {
        let sourceImage = try #require(makeGradientImage(width: 200, height: 120))
        let model = ScreenshotEditorModel(image: sourceImage)
        model.add(ScreenshotAnnotation(
            kind: .rectangle,
            rect: CGRect(x: 5, y: 5, width: 30, height: 30)
        ), saveUndo: false)

        #expect(!model.commitPendingAnnotationDraft())

        _ = try #require(model.pngData())

        #expect(model.annotations.count == 1)
        #expect(!model.canUndo)
    }

    @Test
    func undoDiscardsPendingAnnotationDraft() throws {
        let sourceImage = try #require(makeGradientImage(width: 200, height: 120))
        let model = ScreenshotEditorModel(image: sourceImage)
        model.add(ScreenshotAnnotation(
            kind: .rectangle,
            rect: CGRect(x: 5, y: 5, width: 30, height: 30)
        ))
        model.updatePendingAnnotationDraft(ScreenshotAnnotation(
            kind: .arrow,
            points: [CGPoint(x: 10, y: 10), CGPoint(x: 80, y: 80)]
        ))

        model.undo()
        _ = try #require(model.pngData())

        #expect(model.pendingAnnotationDraft == nil)
        #expect(model.annotations.isEmpty)
    }

    @Test
    func removingAnnotationDiscardsItsPendingDraft() throws {
        let sourceImage = try #require(makeGradientImage(width: 200, height: 120))
        let model = ScreenshotEditorModel(image: sourceImage)
        let annotationID = UUID()
        model.add(ScreenshotAnnotation(
            id: annotationID,
            kind: .rectangle,
            rect: CGRect(x: 5, y: 5, width: 30, height: 30)
        ), saveUndo: false)

        var edited = try #require(model.annotations.first)
        edited.rect = CGRect(x: 40, y: 40, width: 30, height: 30)
        model.updatePendingAnnotationDraft(edited)

        model.remove(id: annotationID)
        _ = try #require(model.pngData())

        #expect(model.pendingAnnotationDraft == nil)
        #expect(model.annotations.isEmpty)
    }

    @Test
    func annotationTransformSupportsMoveResizeRotateAndTextBoxSizing() {
        let id = UUID()
        let rectangle = ScreenshotAnnotation(
            id: id,
            kind: .rectangle,
            rect: CGRect(x: 20, y: 30, width: 80, height: 40)
        )

        let moved = ScreenshotAnnotationTransform.translated(
            rectangle,
            by: CGSize(width: 12, height: -8)
        )
        #expect(moved.rect == CGRect(x: 32, y: 22, width: 80, height: 40))

        let scaled = ScreenshotAnnotationTransform.scaled(rectangle, by: 1.5)
        #expect(scaled.rect == CGRect(x: 0, y: 20, width: 120, height: 60))

        let rotated = ScreenshotAnnotationTransform.rotated(rectangle, by: .pi / 2)
        #expect(rotated.rotation == .pi / 2)

        let resized = ScreenshotAnnotationGeometry.transform(
            rectangle,
            handle: .bottomRight,
            from: CGPoint(x: 100, y: 70),
            to: CGPoint(x: 130, y: 90)
        )
        #expect(resized.rect == CGRect(x: 20, y: 30, width: 110, height: 60))

        let text = ScreenshotAnnotation(
            kind: .text,
            rect: CGRect(x: 20, y: 30, width: 80, height: 24),
            text: "批注",
            fontSize: 20
        )
        let textResized = ScreenshotAnnotationGeometry.transform(
            text,
            handle: .bottomRight,
            from: CGPoint(x: 100, y: 54),
            to: CGPoint(x: 140, y: 66)
        )
        #expect(textResized.rect == CGRect(x: 20, y: 30, width: 120, height: 36))
        #expect(textResized.fontSize == 20)

        let movedText = ScreenshotAnnotationGeometry.transform(
            ScreenshotAnnotation(
                kind: .text,
                rect: CGRect(x: 220, y: 30, width: 80, height: 24),
                text: String(repeating: "输入文字", count: 10),
                fontSize: 14
            ),
            handle: nil,
            from: CGPoint(x: 260, y: 42),
            to: CGPoint(x: 120, y: 42),
            textRightEdge: 320
        )
        #expect(movedText.rect.minX == 80)
        #expect(movedText.rect.width > 80)
        #expect(movedText.rect.maxX <= 320)
        #expect(movedText.fontSize == 14)
    }

    @Test
    func rectangleAnnotationSupportsEdgeMidpointResizeAndDetachedRotationHandle() {
        let rectangle = ScreenshotAnnotation(
            kind: .rectangle,
            rect: CGRect(x: 20, y: 30, width: 80, height: 40)
        )
        let rect = ScreenshotAnnotationGeometry.bounds(for: rectangle)

        #expect(ScreenshotAnnotationGeometry.handle(at: CGPoint(x: rect.midX, y: rect.minY), in: rectangle) == .top)
        #expect(ScreenshotAnnotationGeometry.handle(at: CGPoint(x: rect.maxX, y: rect.midY), in: rectangle) == .right)
        #expect(ScreenshotAnnotationGeometry.handle(at: CGPoint(x: rect.midX, y: rect.maxY), in: rectangle) == .bottom)
        #expect(ScreenshotAnnotationGeometry.handle(at: CGPoint(x: rect.minX, y: rect.midY), in: rectangle) == .left)
        #expect(ScreenshotAnnotationGeometry.handle(
            at: CGPoint(x: rect.midX, y: rect.minY - ScreenshotAnnotationGeometry.rotationOffset),
            in: rectangle
        ) == .rotation)

        #expect(ScreenshotAnnotationGeometry.transform(
            rectangle,
            handle: .top,
            from: CGPoint(x: rect.midX, y: rect.minY),
            to: CGPoint(x: rect.midX, y: 10)
        ).rect == CGRect(x: 20, y: 10, width: 80, height: 60))
        #expect(ScreenshotAnnotationGeometry.transform(
            rectangle,
            handle: .right,
            from: CGPoint(x: rect.maxX, y: rect.midY),
            to: CGPoint(x: 130, y: rect.midY)
        ).rect == CGRect(x: 20, y: 30, width: 110, height: 40))
        #expect(ScreenshotAnnotationGeometry.transform(
            rectangle,
            handle: .bottom,
            from: CGPoint(x: rect.midX, y: rect.maxY),
            to: CGPoint(x: rect.midX, y: 90)
        ).rect == CGRect(x: 20, y: 30, width: 80, height: 60))
        #expect(ScreenshotAnnotationGeometry.transform(
            rectangle,
            handle: .left,
            from: CGPoint(x: rect.minX, y: rect.midY),
            to: CGPoint(x: 10, y: rect.midY)
        ).rect == CGRect(x: 10, y: 30, width: 90, height: 40))
    }

    @Test
    func rotatedRectangleKeepsItsOppositeCornerWhileResizingAndCanRotateAgain() {
        let rectangle = ScreenshotAnnotation(
            kind: .rectangle,
            rect: CGRect(x: 20, y: 30, width: 80, height: 40),
            rotation: .pi / 2
        )
        let resized = ScreenshotAnnotationGeometry.transform(
            rectangle,
            handle: .bottomRight,
            from: CGPoint(x: 40, y: 90),
            to: CGPoint(x: 20, y: 110)
        )

        #expect(resized.rect == CGRect(x: 0, y: 30, width: 100, height: 60))
        #expect(ScreenshotAnnotationGeometry.handle(
            at: CGPoint(x: 20, y: 110),
            in: resized
        ) == .bottomRight)

        let rotatedAgain = ScreenshotAnnotationGeometry.transform(
            resized,
            handle: .rotation,
            from: CGPoint(x: 80, y: 60),
            to: CGPoint(x: 50, y: 90)
        )
        #expect(abs(rotatedAgain.rotation - .pi) < 0.0001)
        #expect(rotatedAgain.rect == resized.rect)
    }

    @Test
    func ellipseAnnotationCanRotateFromItsDetachedHandle() {
        let ellipse = ScreenshotAnnotation(
            kind: .ellipse,
            rect: CGRect(x: 20, y: 30, width: 80, height: 40)
        )
        let bounds = ScreenshotAnnotationGeometry.bounds(for: ellipse)
        let handle = CGPoint(x: bounds.midX, y: bounds.minY - ScreenshotAnnotationGeometry.rotationOffset)

        #expect(ScreenshotAnnotationGeometry.handle(at: handle, in: ellipse) == .rotation)
        let rotated = ScreenshotAnnotationGeometry.transform(
            ellipse,
            handle: .rotation,
            from: CGPoint(x: bounds.midX, y: bounds.minY),
            to: CGPoint(x: bounds.midX + 20, y: bounds.midY)
        )
        #expect(rotated.rotation != 0)
        #expect(rotated.rect.midX == ellipse.rect.midX && rotated.rect.midY == ellipse.rect.midY)
        let center = CGPoint(x: bounds.midX, y: bounds.midY)
        let rotatedHandle = ScreenshotAnnotationGeometry.rotatedPoint(handle, around: center, by: rotated.rotation)
        #expect(ScreenshotAnnotationGeometry.handle(at: rotatedHandle, in: rotated) == .rotation)
    }

    @Test
    func smallTextCenterCanDragWhileEditHandlesRemainAvailable() {
        let text = ScreenshotAnnotation(
            kind: .text,
            points: [CGPoint(x: 46, y: 46)],
            rect: CGRect(x: 40, y: 40, width: 12, height: 12),
            text: "A",
            fontSize: 3
        )
        let bounds = ScreenshotAnnotationGeometry.bounds(for: text)
        let center = CGPoint(x: bounds.midX, y: bounds.midY)

        #expect(ScreenshotAnnotationGeometry.handle(at: center, in: text) == nil)
        #expect(ScreenshotAnnotationGeometry.handle(
            at: CGPoint(x: bounds.minX, y: bounds.minY),
            in: text
        ) == .topLeft)
        #expect(ScreenshotAnnotationGeometry.handle(
            at: CGPoint(x: bounds.midX, y: bounds.minY - ScreenshotAnnotationGeometry.rotationOffset),
            in: text
        ) == .rotation)

        let moved = ScreenshotAnnotationGeometry.transform(
            text,
            handle: nil,
            from: center,
            to: CGPoint(x: bounds.midX + 18, y: bounds.midY - 7)
        )
        #expect(moved.rect == bounds.offsetBy(dx: 18, dy: -7))
        #expect(moved.points == [CGPoint(x: 64, y: 39)])
    }

    @Test
    func rotationUsesShortestAngleAcrossPiBoundary() {
        let delta = ScreenshotAnnotationGeometry.shortestAngleDelta(
            from: CGFloat.pi - 0.05,
            to: -CGFloat.pi + 0.05
        )
        let reverseDelta = ScreenshotAnnotationGeometry.shortestAngleDelta(
            from: -CGFloat.pi + 0.05,
            to: CGFloat.pi - 0.05
        )

        #expect(abs(delta - 0.1) < 0.0001)
        #expect(abs(reverseDelta + 0.1) < 0.0001)
    }

    @Test
    func numberAnnotationSupportsMoveAndCornerResize() {
        let number = ScreenshotAnnotation(
            kind: .number,
            points: [CGPoint(x: 100, y: 100)],
            lineWidth: 4,
            number: 1
        )
        let bounds = ScreenshotAnnotationGeometry.bounds(for: number)
        #expect(bounds == CGRect(x: 86, y: 86, width: 28, height: 28))
        #expect(ScreenshotAnnotationGeometry.handle(
            at: CGPoint(x: bounds.midX, y: bounds.minY - ScreenshotAnnotationGeometry.rotationOffset),
            in: number
        ) == nil)

        let moved = ScreenshotAnnotationGeometry.transform(
            number,
            handle: nil,
            from: CGPoint(x: 100, y: 100),
            to: CGPoint(x: 120, y: 90)
        )
        #expect(moved.points == [CGPoint(x: 120, y: 90)])

        let resized = ScreenshotAnnotationGeometry.transform(
            number,
            handle: .bottomRight,
            from: CGPoint(x: bounds.maxX, y: bounds.maxY),
            to: CGPoint(x: 142, y: 128)
        )
        #expect(ScreenshotAnnotationGeometry.bounds(for: resized) == CGRect(
            x: 86,
            y: 86,
            width: 56,
            height: 56
        ))
        #expect(resized.points == [CGPoint(x: 114, y: 114)])
        #expect(resized.lineWidth == 8)
    }

    @Test
    func temporaryTextRemovalDoesNotCreateHistoryPoint() {
        let model = ScreenshotEditorModel(image: NSImage(size: CGSize(width: 320, height: 200)))
        let id = UUID()
        model.add(ScreenshotAnnotation(id: id, kind: .text, points: [CGPoint(x: 20, y: 20)]), saveUndo: false)
        model.remove(id: id, saveUndo: false)

        #expect(model.annotations.isEmpty)
        #expect(!model.canUndo)
    }

    @Test
    func toolbarUsesNativeDragContainerForResponsiveness() async throws {
        let size = CGSize(width: 800, height: 600)
        let image = try #require(makeGradientImage(width: 400, height: 300))
        let model = ScreenshotEditorModel(image: image)
        let hostingView = NSHostingView(rootView:
            ScreenshotEditorView(
                model: model,
                selectionState: ScreenshotAnnotationSelectionState(),
                overlayConfiguration: ScreenshotEditorOverlayConfiguration(
                    backgroundImage: image,
                    initialSelection: CGRect(x: 100, y: 100, width: 300, height: 200),
                    cropImage: { _ in image }
                ),
                onClose: {},
                onCopy: {},
                onPinToggle: { _ in },
                onLongCapture: {}
            )
            .frame(width: size.width, height: size.height))
        let window = NSWindow(
            contentRect: CGRect(origin: .zero, size: size),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.alphaValue = 0
        window.contentView = hostingView
        for _ in 0..<3 {
            hostingView.layoutSubtreeIfNeeded()
            await Task.yield()
        }
        #expect(hostingView.frame.size == size)
        #expect(findSubview(ScreenshotToolbarDragHandleView.self, in: hostingView) != nil)
    }

    @Test
    func toolbarDragMovesNativeContainerBeforeCommittingCenter() throws {
        let bounds = CGRect(x: 0, y: 0, width: 800, height: 600)
        let toolbarSize = CGSize(width: 220, height: ScreenshotToolbarLayout.height)
        let initialCenter = CGPoint(x: 300, y: 260)
        var committedCenters: [CGPoint] = []
        let container = ScreenshotToolbarDragContainer(
            rootView: Text("toolbar"),
            restingCenter: initialCenter,
            toolbarSize: toolbarSize,
            bounds: bounds,
            onDragEnd: { committedCenters.append($0) }
        )
        let window = NSWindow(
            contentRect: bounds,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.alphaValue = 0
        let parentView = NSView(frame: bounds)
        window.contentView = parentView
        parentView.addSubview(container)
        container.frame = bounds
        container.layoutSubtreeIfNeeded()

        let handle = try #require(findSubview(ScreenshotToolbarDragHandleView.self, in: container))
        let startLocal = CGPoint(x: 10, y: toolbarSize.height / 2)
        let firstLocal = CGPoint(x: startLocal.x + 18, y: startLocal.y + 12)
        let secondLocal = CGPoint(x: startLocal.x + 44, y: startLocal.y + 28)
        let start = handle.convert(startLocal, to: nil)
        let firstDrag = handle.convert(firstLocal, to: nil)
        let secondDrag = handle.convert(secondLocal, to: nil)
        handle.mouseDown(with: try #require(mouseEvent(
            type: .leftMouseDown,
            location: start,
            window: window,
            eventNumber: 1
        )))
        handle.mouseDragged(with: try #require(mouseEvent(
            type: .leftMouseDragged,
            location: firstDrag,
            window: window,
            eventNumber: 2
        )))

        #expect(committedCenters.isEmpty)
        #expect(handle.superview?.frame.origin == CGPoint(
            x: initialCenter.x - toolbarSize.width / 2 + 18,
            y: initialCenter.y - toolbarSize.height / 2 + 12
        ))

        handle.mouseDragged(with: try #require(mouseEvent(
            type: .leftMouseDragged,
            location: secondDrag,
            window: window,
            eventNumber: 3
        )))
        #expect(committedCenters.isEmpty)

        handle.mouseUp(with: try #require(mouseEvent(
            type: .leftMouseUp,
            location: secondDrag,
            window: window,
            eventNumber: 4
        )))
        #expect(committedCenters == [ScreenshotToolbarLayout.clampedCenter(
            CGPoint(x: initialCenter.x + 44, y: initialCenter.y + 28),
            toolbarSize: toolbarSize,
            in: bounds
        )])
    }

    @Test
    func mosaicRendersWithClampedExtentToPreventWhiteEdges() throws {
        let sourceImage = try #require(makeGradientImage(width: 100, height: 100))
        let model = ScreenshotEditorModel(image: sourceImage)
        model.add(ScreenshotAnnotation(
            kind: .mosaic,
            rect: CGRect(x: 10, y: 10, width: 80, height: 80),
            lineWidth: 8,
            obscureShape: .rectangle,
            obscureEffect: .pixelate
        ))

        let rendered = model.imageApplyingMosaics()
        let cgImage = try #require(rendered.cgImage(forProposedRect: nil, context: nil, hints: nil))

        #expect(rendered.size == CGSize(width: 100, height: 100))
        #expect(cgImage.width >= 100)
        #expect(cgImage.height >= 100)

        let centerPoint = CGPoint(x: cgImage.width / 2, y: cgImage.height / 2)
        let centerPixel = try #require(pixelColor(in: cgImage, at: centerPoint))
        #expect(centerPixel.a == 255, "马赛克区域不应出现透明像素")

        let edgePoints = [
            CGPoint(x: 0, y: 0),
            CGPoint(x: cgImage.width - 1, y: 0),
            CGPoint(x: 0, y: cgImage.height - 1),
            CGPoint(x: cgImage.width - 1, y: cgImage.height - 1),
        ]
        for edgePoint in edgePoints {
            let pixel = try #require(pixelColor(in: cgImage, at: edgePoint))
            #expect(pixel.a == 255, "边角不应出现白块或透明像素")
        }
    }

    @Test
    func pinnedImageShowsFocusedStateWhenSelectedHoveredAndWindowActive() async throws {
        let image = try #require(makeGradientImage(width: 160, height: 100))
        let size = CGSize(width: image.size.width, height: image.size.height)
        let focusState = ScreenshotPinnedFocusState()
        let hostingView = NSHostingView(rootView:
            ScreenshotPinnedImageView(
                image: image,
                initialScale: 1,
                scaleRange: 0.2...3,
                initialOpacity: 1,
                onScaleChange: { _ in },
                onOpacityChange: { _ in },
                onMove: { _, _ in },
                onClose: {},
                toolbarVisible: false,
                focusState: focusState
            )
            .frame(width: size.width, height: size.height))
        let window = NSWindow(
            contentRect: CGRect(origin: .zero, size: size),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.alphaValue = 0
        window.contentView = hostingView
        for _ in 0..<3 {
            hostingView.layoutSubtreeIfNeeded()
            await Task.yield()
        }

        let interactionView = try #require(
            findSubview(ScreenshotPointerInteractionNSView.self, in: hostingView)
        )

        let event = try #require(mouseEvent(
            type: .leftMouseDown,
            location: CGPoint(x: 80, y: 50),
            window: window,
            eventNumber: 1
        ))
        interactionView.mouseEntered(with: event)
        #expect(!focusState.isActive)

        interactionView.mouseDown(with: event)
        #expect(focusState.isActive)

        interactionView.mouseExited(with: event)
        #expect(!focusState.isActive)

        try sendMouseDrag(
            from: CGPoint(x: 80, y: 50),
            to: CGPoint(x: 80, y: 50),
            through: interactionView,
            in: window
        )

        for _ in 0..<3 {
            hostingView.layoutSubtreeIfNeeded()
            await Task.yield()
        }
    }

    private func makeTableGridImage() -> CGImage? {
        let width = 140
        let height = 110
        let bytesPerRow = width * 4
        var pixels = [UInt8](repeating: 255, count: height * bytesPerRow)
        guard let context = CGContext(
            data: &pixels,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: bytesPerRow,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        context.setShouldAntialias(false)
        context.setStrokeColor(NSColor.black.cgColor)
        context.setLineWidth(1)
        for (start, end) in [
            (CGPoint(x: 10, y: 10), CGPoint(x: 130, y: 10)),
            (CGPoint(x: 10, y: 40), CGPoint(x: 130, y: 40)),
            (CGPoint(x: 50, y: 70), CGPoint(x: 130, y: 70)),
            (CGPoint(x: 10, y: 100), CGPoint(x: 130, y: 100)),
            (CGPoint(x: 10, y: 10), CGPoint(x: 10, y: 100)),
            (CGPoint(x: 50, y: 10), CGPoint(x: 50, y: 100)),
            (CGPoint(x: 90, y: 40), CGPoint(x: 90, y: 100)),
            (CGPoint(x: 130, y: 10), CGPoint(x: 130, y: 100)),
        ] {
            context.move(to: start)
            context.addLine(to: end)
        }
        context.strokePath()
        return context.makeImage()
    }

    private func makeLongCapturePatternImage(width: Int, height: Int) -> NSImage? {
        let bytesPerPixel = 4
        let bytesPerRow = width * bytesPerPixel
        var pixels = [UInt8](repeating: 0, count: height * bytesPerRow)
        for y in 0..<height {
            for x in 0..<width {
                let offset = y * bytesPerRow + x * bytesPerPixel
                pixels[offset] = UInt8((x * 3 + y) % 251)
                pixels[offset + 1] = UInt8((x + y * 2) % 253)
                pixels[offset + 2] = UInt8((x * 2 + y * 3) % 255)
                pixels[offset + 3] = 255
            }
        }
        guard let context = CGContext(
            data: &pixels,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: bytesPerRow,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ), let cgImage = context.makeImage() else {
            return nil
        }
        return NSImage(cgImage: cgImage, size: CGSize(width: width, height: height))
    }

    private func makeGradientImage(width: Int, height: Int) -> NSImage? {
        let bytesPerPixel = 4
        let bytesPerRow = width * bytesPerPixel
        var pixels = [UInt8](repeating: 0, count: height * bytesPerRow)
        for y in 0..<height {
            for x in 0..<width {
                let offset = y * bytesPerRow + x * bytesPerPixel
                pixels[offset] = UInt8((x * 2) % 256)
                pixels[offset + 1] = UInt8((y * 2) % 256)
                pixels[offset + 2] = UInt8((x + y) % 256)
                pixels[offset + 3] = 255
            }
        }
        guard let context = CGContext(
            data: &pixels,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: bytesPerRow,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ), let cgImage = context.makeImage() else {
            return nil
        }
        return NSImage(cgImage: cgImage, size: CGSize(width: width, height: height))
    }

    private func makeCheckerboardImage(width: Int, height: Int) -> NSImage? {
        let bytesPerPixel = 4
        let bytesPerRow = width * bytesPerPixel
        var pixels = [UInt8](repeating: 0, count: height * bytesPerRow)
        for y in 0..<height {
            for x in 0..<width {
                let offset = y * bytesPerRow + x * bytesPerPixel
                let value: UInt8 = ((x / 2) + (y / 2)).isMultiple(of: 2) ? 0 : 255
                pixels[offset] = value
                pixels[offset + 1] = value
                pixels[offset + 2] = value
                pixels[offset + 3] = 255
            }
        }
        guard let context = CGContext(
            data: &pixels,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: bytesPerRow,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ), let cgImage = context.makeImage() else {
            return nil
        }
        return NSImage(cgImage: cgImage, size: CGSize(width: width, height: height))
    }

    private func pixelColor(in cgImage: CGImage, at point: CGPoint) -> (r: UInt8, g: UInt8, b: UInt8, a: UInt8)? {
        let width = cgImage.width
        let height = cgImage.height
        let x = Int(point.x)
        let y = Int(point.y)
        guard x >= 0, y >= 0, x < width, y < height else { return nil }

        let bytesPerPixel = 4
        let bytesPerRow = bytesPerPixel * width
        var pixelData = [UInt8](repeating: 0, count: height * bytesPerRow)
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let context = CGContext(
            data: &pixelData,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: bytesPerRow,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )
        guard let context else { return nil }
        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))

        let offset = (y * bytesPerRow) + (x * bytesPerPixel)
        return (
            r: pixelData[offset],
            g: pixelData[offset + 1],
            b: pixelData[offset + 2],
            a: pixelData[offset + 3]
        )
    }

    private func expectPixelsOutside(
        _ affectedBounds: CGRect,
        unchangedFrom original: CGImage,
        to rendered: CGImage
    ) throws {
        #expect(original.width == rendered.width)
        #expect(original.height == rendered.height)
        let originalPixels = try #require(rgbaPixels(in: original))
        let renderedPixels = try #require(rgbaPixels(in: rendered))
        var changedOutsideCount = 0

        for y in 0..<original.height {
            for x in 0..<original.width where !affectedBounds.contains(CGPoint(x: x, y: y)) {
                let offset = (y * original.width + x) * 4
                if originalPixels[offset..<(offset + 4)] != renderedPixels[offset..<(offset + 4)] {
                    changedOutsideCount += 1
                }
            }
        }

        #expect(changedOutsideCount == 0, "选区外不得改变任何像素")
    }

    private func rgbaPixels(in cgImage: CGImage) -> [UInt8]? {
        let bytesPerPixel = 4
        let bytesPerRow = cgImage.width * bytesPerPixel
        var pixels = [UInt8](repeating: 0, count: cgImage.height * bytesPerRow)
        guard let context = CGContext(
            data: &pixels,
            width: cgImage.width,
            height: cgImage.height,
            bitsPerComponent: 8,
            bytesPerRow: bytesPerRow,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: cgImage.width, height: cgImage.height))
        return pixels
    }

    /// White canvas carrying pseudo-random dark clusters, which behaves like text under a mosaic:
    /// every block lands on a colour of its own, so blocks bleeding together shows up as lost
    /// contrast between them.
    private func makeClusteredNoiseImage(width: Int, height: Int, clusterSize: Int) -> NSImage? {
        let bytesPerRow = width * 4
        var pixels = [UInt8](repeating: 255, count: height * bytesPerRow)
        var seed: UInt64 = 12345
        func next() -> UInt64 {
            seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return seed >> 33
        }
        for clusterY in 0..<(height / clusterSize) {
            for clusterX in 0..<(width / clusterSize) where next() % 10 < 4 {
                for y in (clusterY * clusterSize)..<((clusterY + 1) * clusterSize) {
                    for x in (clusterX * clusterSize)..<((clusterX + 1) * clusterSize) {
                        let offset = y * bytesPerRow + x * 4
                        pixels[offset] = 0
                        pixels[offset + 1] = 0
                        pixels[offset + 2] = 0
                    }
                }
            }
        }
        guard let context = CGContext(
            data: &pixels,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: bytesPerRow,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ), let cgImage = context.makeImage() else {
            return nil
        }
        return NSImage(cgImage: cgImage, size: CGSize(width: width, height: height))
    }

    /// Mean brightness jump between neighbouring blocks of a mosaic, sampled at block centres. This
    /// is what separates a mosaic from a blur: blurring the source before the blocks sample it makes
    /// neighbours converge on each other and drives the jump towards zero, while displacing the
    /// content leaves neighbouring blocks as unrelated as they were.
    private func adjacentBlockContrast(
        in cgImage: CGImage,
        blockSize: Int,
        within bounds: CGRect
    ) -> Int? {
        guard let pixels = rgbaPixels(in: cgImage) else { return nil }
        let bytesPerRow = cgImage.width * 4
        var grid: [[Double]] = []
        var y = Int(bounds.minY) + blockSize
        while y < Int(bounds.maxY) - blockSize {
            var row: [Double] = []
            var x = Int(bounds.minX) + blockSize
            while x < Int(bounds.maxX) - blockSize {
                row.append(Double(pixels[y * bytesPerRow + x * 4]))
                x += blockSize
            }
            grid.append(row)
            y += blockSize
        }
        var jumps: [Double] = []
        for (rowIndex, row) in grid.enumerated() {
            for (columnIndex, value) in row.enumerated() {
                if columnIndex + 1 < row.count {
                    jumps.append(abs(value - row[columnIndex + 1]))
                }
                if rowIndex + 1 < grid.count, columnIndex < grid[rowIndex + 1].count {
                    jumps.append(abs(value - grid[rowIndex + 1][columnIndex]))
                }
            }
        }
        guard !jumps.isEmpty else { return nil }
        return Int(jumps.reduce(0, +) / Double(jumps.count))
    }

    /// Longest stretch of identically coloured pixels along one row, which is what tells a pixel
    /// block apart from a gradient a blur would leave behind.
    private func longestFlatRun(
        in cgImage: CGImage,
        alongRow row: Int,
        from startX: Int,
        through endX: Int
    ) -> Int? {
        guard let pixels = rgbaPixels(in: cgImage),
              row >= 0, row < cgImage.height,
              startX >= 0, endX < cgImage.width, startX <= endX
        else { return nil }
        let bytesPerRow = cgImage.width * 4
        func pixel(at x: Int) -> ArraySlice<UInt8> {
            let offset = row * bytesPerRow + x * 4
            return pixels[offset..<(offset + 4)]
        }

        var longest = 1
        var current = 1
        for x in (startX + 1)...endX {
            if pixel(at: x).elementsEqual(pixel(at: x - 1)) {
                current += 1
                longest = max(longest, current)
            } else {
                current = 1
            }
        }
        return longest
    }

    private func colorDistance(
        _ left: (r: UInt8, g: UInt8, b: UInt8, a: UInt8),
        _ right: (r: UInt8, g: UInt8, b: UInt8, a: UInt8)
    ) -> Int {
        abs(Int(left.r) - Int(right.r))
            + abs(Int(left.g) - Int(right.g))
            + abs(Int(left.b) - Int(right.b))
            + abs(Int(left.a) - Int(right.a))
    }

    private func keyEvent(
        keyCode: UInt16,
        characters: String,
        modifiers: NSEvent.ModifierFlags = []
    ) -> NSEvent? {
        NSEvent.keyEvent(
            with: .keyDown,
            location: .zero,
            modifierFlags: modifiers,
            timestamp: 0,
            windowNumber: 0,
            context: nil,
            characters: characters,
            charactersIgnoringModifiers: characters,
            isARepeat: false,
            keyCode: keyCode
        )
    }

    private func pinnedImageCenter(in windowFrame: CGRect) -> CGPoint {
        CGPoint(
            x: windowFrame.midX,
            y: windowFrame.minY
                + ScreenshotPinnedLayout.footerHeight
                + (windowFrame.height - ScreenshotPinnedLayout.footerHeight) / 2
        )
    }

    private func findSubview<View: NSView>(_ type: View.Type, in root: NSView) -> View? {
        if let match = root as? View { return match }
        for subview in root.subviews {
            if let match = findSubview(type, in: subview) { return match }
        }
        return nil
    }

    private func sendMouseDrag(
        from start: CGPoint,
        to end: CGPoint,
        through view: ScreenshotPointerInteractionNSView,
        in window: NSWindow
    ) throws {
        let windowStart = view.convert(start, to: nil)
        let windowEnd = view.convert(end, to: nil)
        let events = [
            mouseEvent(type: .leftMouseDown, location: windowStart, window: window, eventNumber: 1),
            mouseEvent(type: .leftMouseDragged, location: windowEnd, window: window, eventNumber: 2),
            mouseEvent(type: .leftMouseUp, location: windowEnd, window: window, eventNumber: 3),
        ]
        view.mouseDown(with: try #require(events[0]))
        view.mouseDragged(with: try #require(events[1]))
        view.mouseUp(with: try #require(events[2]))
    }

    private func mouseEvent(
        type: NSEvent.EventType,
        location: CGPoint,
        window: NSWindow,
        eventNumber: Int
    ) -> NSEvent? {
        NSEvent.mouseEvent(
            with: type,
            location: location,
            modifierFlags: [],
            timestamp: TimeInterval(eventNumber),
            windowNumber: window.windowNumber,
            context: nil,
            eventNumber: eventNumber,
            clickCount: 1,
            pressure: type == .leftMouseUp ? 0 : 1
        )
    }

    private func screenMouseEvent(type: CGEventType, location: CGPoint) -> NSEvent? {
        guard let source = CGEventSource(stateID: .combinedSessionState),
              let event = CGEvent(
                  mouseEventSource: source,
                  mouseType: type,
                  mouseCursorPosition: location,
                  mouseButton: .left
              )
        else { return nil }
        return NSEvent(cgEvent: event)
    }

    @Test
    func textAnnotationUsesGlyphBackgroundAndPreservesSelectedColor() throws {
        let sourceImage = try #require(makeGradientImage(width: 200, height: 150))
        let model = ScreenshotEditorModel(image: sourceImage)
        model.fontSize = 20

        let redColor = ScreenshotRGBA(red: 1, green: 0, blue: 0)
        let annotation = ScreenshotAnnotation(
            kind: .text,
            points: [CGPoint(x: 100, y: 75)],
            text: "测试",
            color: redColor,
            fontSize: 20
        )
        model.add(annotation)

        let original = try #require(sourceImage.cgImage(forProposedRect: nil, context: nil, hints: nil))
        let rendered = model.renderedImage()
        let renderedCG = try #require(rendered.cgImage(forProposedRect: nil, context: nil, hints: nil))

        let font = NSFont.systemFont(ofSize: 20, weight: .semibold)
        let textSize = ("测试" as NSString).size(withAttributes: [.font: font])

        let textBounds = ScreenshotAnnotationGeometry.bounds(for: annotation)
        #expect(
            textBounds.width >= textSize.width + 16,
            "文字字形背景应为轮廓留出足够空间"
        )

        let originalPixels = try #require(rgbaPixels(in: original))
        let renderedPixels = try #require(rgbaPixels(in: renderedCG))
        let glyphBounds = textBounds.integral
        let minX = max(0, Int(glyphBounds.minX))
        let maxX = min(renderedCG.width, Int(glyphBounds.maxX.rounded(.up)))
        let minY = max(0, Int(glyphBounds.minY))
        let maxY = min(renderedCG.height, Int(glyphBounds.maxY.rounded(.up)))
        var redPixelCount = 0
        var whiteBackgroundPixelCount = 0

        for y in minY..<maxY {
            let pixelY = min(max(renderedCG.height - 1 - y, 0), renderedCG.height - 1)
            for x in minX..<maxX {
                let offset = (pixelY * renderedCG.width + x) * 4
                let originalPixel = (
                    r: originalPixels[offset],
                    g: originalPixels[offset + 1],
                    b: originalPixels[offset + 2],
                    a: originalPixels[offset + 3]
                )
                let renderedPixel = (
                    r: renderedPixels[offset],
                    g: renderedPixels[offset + 1],
                    b: renderedPixels[offset + 2],
                    a: renderedPixels[offset + 3]
                )
                guard colorDistance(originalPixel, renderedPixel) > 40 else { continue }

                let red = Int(renderedPixel.r)
                let green = Int(renderedPixel.g)
                let blue = Int(renderedPixel.b)
                if red > green + 50,
                   red > blue + 50,
                   red > 150 {
                    redPixelCount += 1
                }
                if renderedPixel.r > 220,
                   renderedPixel.g > 220,
                   renderedPixel.b > 220 {
                    whiteBackgroundPixelCount += 1
                }
            }
        }

        #expect(redPixelCount > 0, "文本区域应保留用户选择的红色字形")
        #expect(whiteBackgroundPixelCount > 0, "文本字形周围应渲染白色背景")
    }

    @Test
    func textInputUsesWhiteOnDarkBackgroundAndBlackOnLightBackground() {
        #expect(ScreenshotRGBA.contrastingTextColor(for: .black) == .white)
        #expect(ScreenshotRGBA.contrastingTextColor(for: .white) == .black)
        #expect(ScreenshotInlineTextLayout.placeholderOpacity > 0)
        #expect(ScreenshotInlineTextLayout.placeholderOpacity < 1)
    }

    @Test
    func indexedPalettePNGSupportsBitmapContextAndCompleteRendering() throws {
        // 4x4 8-bit indexed-color PNG (color type 3) with a white/blue palette.
        let base64 = "iVBORw0KGgoAAAANSUhEUgAAAAQAAAAECAMAAACeL25MAAAABlBMVEX///8AAP94wDzzAAAADklEQVR4nGNgYARCVAIAAGAACZs7M4MAAAAASUVORK5CYII="
        let data = try #require(Data(base64Encoded: base64))
        let source = try #require(CGImageSourceCreateWithData(data as CFData, nil))
        let indexed = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
        #expect(indexed.colorSpace?.model == .indexed)

        #expect(ScreenshotImageRendering.bitmapContext(
            width: indexed.width,
            height: indexed.height,
            matching: indexed
        ) != nil)

        let model = ScreenshotEditorModel(
            image: NSImage(cgImage: indexed, size: CGSize(width: indexed.width, height: indexed.height))
        )
        let rendered = try model.renderedImage(requireCompleteRendering: true)
        let renderedCG = try #require(rendered.cgImage(forProposedRect: nil, context: nil, hints: nil))
        #expect(renderedCG.width == indexed.width)
        #expect(renderedCG.height == indexed.height)
        #expect(renderedCG.colorSpace?.model == .rgb)

        let png = try #require(model.pngData(requireCompleteRendering: true))
        let decodedSource = try #require(CGImageSourceCreateWithData(png as CFData, nil))
        #expect(CGImageSourceCreateImageAtIndex(decodedSource, 0, nil) != nil)
    }

    @Test
    func cmykImageSupportsBitmapContextAndCompleteRendering() throws {
        let width = 4
        let height = 4
        let bytes = Data(repeating: 0, count: width * height * 4)
        let provider = try #require(CGDataProvider(data: bytes as CFData))
        let cmyk = try #require(CGImage(
            width: width,
            height: height,
            bitsPerComponent: 8,
            bitsPerPixel: 32,
            bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceCMYK(),
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.none.rawValue),
            provider: provider,
            decode: nil,
            shouldInterpolate: false,
            intent: .defaultIntent
        ))
        #expect(cmyk.colorSpace?.model == .cmyk)

        #expect(ScreenshotImageRendering.bitmapContext(
            width: width,
            height: height,
            matching: cmyk
        ) != nil)

        let model = ScreenshotEditorModel(
            image: NSImage(cgImage: cmyk, size: CGSize(width: width, height: height))
        )
        let rendered = try model.renderedImage(requireCompleteRendering: true)
        let renderedCG = try #require(rendered.cgImage(forProposedRect: nil, context: nil, hints: nil))
        #expect(renderedCG.width == width)
        #expect(renderedCG.height == height)
        #expect(renderedCG.colorSpace?.model == .rgb)
        #expect(model.pngData(requireCompleteRendering: true) != nil)
    }

    @Test
    func grayscaleImagePreservesColorAnnotationsWhenRendered() throws {
        let width = 40
        let height = 40
        let bytes = Data(repeating: 0xFF, count: width * height)
        let provider = try #require(CGDataProvider(data: bytes as CFData))
        let gray = try #require(CGImage(
            width: width,
            height: height,
            bitsPerComponent: 8,
            bitsPerPixel: 8,
            bytesPerRow: width,
            space: CGColorSpaceCreateDeviceGray(),
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.none.rawValue),
            provider: provider,
            decode: nil,
            shouldInterpolate: false,
            intent: .defaultIntent
        ))
        #expect(gray.colorSpace?.model == .monochrome)

        let model = ScreenshotEditorModel(
            image: NSImage(cgImage: gray, size: CGSize(width: width, height: height))
        )
        model.add(ScreenshotAnnotation(
            kind: .rectangle,
            rect: CGRect(x: 6, y: 6, width: 28, height: 28),
            color: ScreenshotRGBA(red: 1, green: 0, blue: 0),
            lineWidth: 6
        ))

        let rendered = try model.renderedImage(requireCompleteRendering: true)
        let renderedCG = try #require(rendered.cgImage(forProposedRect: nil, context: nil, hints: nil))
        #expect(renderedCG.colorSpace?.model == .rgb)

        let strokePixel = try #require(pixelColor(in: renderedCG, at: CGPoint(x: 20, y: 6)))
        #expect(strokePixel.r > 200)
        #expect(strokePixel.g < 50)
        #expect(strokePixel.b < 50)
    }

    @Test(arguments: [CGColorSpace.sRGB as String, CGColorSpace.displayP3 as String])
    func rgbOutputColorSpacesArePreservedByBitmapContext(name: String) throws {
        let cfName = name as CFString
        let space = try #require(CGColorSpace(name: cfName))
        let width = 4
        let height = 4
        let bytes = Data(repeating: 0xFF, count: width * height * 4)
        let provider = try #require(CGDataProvider(data: bytes as CFData))
        let image = try #require(CGImage(
            width: width,
            height: height,
            bitsPerComponent: 8,
            bitsPerPixel: 32,
            bytesPerRow: width * 4,
            space: space,
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
            provider: provider,
            decode: nil,
            shouldInterpolate: false,
            intent: .defaultIntent
        ))
        #expect(image.colorSpace?.model == .rgb)
        #expect(image.colorSpace?.supportsOutput == true)

        let context = try #require(ScreenshotImageRendering.bitmapContext(
            width: width,
            height: height,
            matching: image
        ))
        #expect(context.colorSpace?.name == cfName)
    }
}
