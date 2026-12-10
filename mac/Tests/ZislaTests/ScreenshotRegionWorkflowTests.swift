import AppKit
import SwiftUI
import Testing
import ZislaCore
import ZislaKit

@testable import Zisla

@MainActor
@Suite(.serialized)
struct ScreenshotRegionWorkflowTests {
    @Test
    func manualRectangleDefaultsToSquareCornersAndKeepsCustomRadiusAcrossStashingUndoAndRedo() throws {
        let model = ScreenshotEditorModel(image: try image())
        let rect = CGRect(x: 30, y: 20, width: 90, height: 50)
        #expect(model.outlineAnnotation(in: [rect])?.cornerRadius == 0)
        model.annotationCornerRadius = 18
        let annotation = try #require(model.outlineAnnotation(in: [rect]))
        #expect(annotation.kind == .rectangle && annotation.text.isEmpty)
        #expect(annotation.cornerRadius == 18)
        model.add(annotation)
        let restored = try ScreenshotEditorModel(editData: model.editableStashData(), isLongScreenshot: false)
        #expect(restored.annotations == [annotation])
        model.undo()
        #expect(model.annotations.isEmpty)
        model.redo()
        #expect(model.annotations == [annotation])
        model.remove(id: annotation.id)
        #expect(model.annotations.isEmpty)
    }

    @Test
    func manualRegionClipsToImageAndRejectsEmptyOrOutsideSelections() throws {
        let model = ScreenshotEditorModel(image: try image())
        model.annotationCornerRadius = 500
        let annotation = try #require(model.outlineAnnotation(in: [CGRect(x: -10, y: -10, width: 60, height: 40)]))
        #expect(annotation.rect == CGRect(x: 0, y: 0, width: 50, height: 30))
        #expect(annotation.cornerRadius == 15)
        #expect(model.outlineAnnotation(in: [.zero]) == nil)
        #expect(model.outlineAnnotation(in: [CGRect(x: 300, y: 200, width: 20, height: 20)]) == nil)
        #expect(model.annotations.isEmpty && !model.canUndo)
    }

    @Test
    func regionCandidatesDoNotChangeImageAnnotationsOrUndoHistory() async throws {
        let source = try image()
        let model = ScreenshotEditorModel(image: source)
        let candidate = ScreenshotDetectedRegion(rect: CGRect(x: 20, y: 30, width: 90, height: 20), text: "example.org", kind: .link)
        let started = model.recognizeRegions(detectRegions: { _, size, _ in
            #expect(size == CGSize(width: 240, height: 180))
            return [candidate]
        })
        let task = try #require(started)
        await task.value
        #expect(model.detectedRegions == [candidate])
        #expect(!model.isRecognizing)
        #expect(model.image === source && model.annotations.isEmpty && !model.canUndo)
        _ = try model.renderedImage(requireCompleteRendering: true)
        #expect(model.annotations.isEmpty)
        model.add(try #require(model.outlineAnnotation(in: candidate.rows)))
        model.undo()
        #expect(model.detectedRegions == [candidate], "Undoing an annotation must keep candidates for the same source image")
        model.redo()
        #expect(model.detectedRegions == [candidate])
        model.cancelRecognition()
        #expect(model.detectedRegions.isEmpty && model.annotations.count == 1)
    }

    @Test
    func failedRegionRecognitionKeepsManualDrawingAvailableAndCanRetry() async throws {
        let model = ScreenshotEditorModel(image: try image())
        let started = model.recognizeRegions(detectRegions: { _, _, _ in
            throw CocoaError(.coderReadCorrupt)
        })
        let failed = try #require(started)
        await failed.value
        #expect(!model.isRecognizing && model.detectedRegions.isEmpty)
        #expect(model.statusMessage?.isEmpty == false)
        model.add(try #require(model.outlineAnnotation(in: [CGRect(x: 20, y: 20, width: 80, height: 30)])))
        let retried = model.recognizeRegions(detectRegions: { _, _, _ in [] })
        let retry = try #require(retried)
        await retry.value
        #expect(!model.isRecognizing && model.annotations.count == 1 && model.canUndo)
    }

    @Test(arguments: [false, true])
    func cancellationAndImageReplacementDiscardLateCandidates(replacesImage: Bool) async throws {
        let model = ScreenshotEditorModel(image: try image())
        let entered = AsyncStream<Void>.makeStream()
        let release = AsyncStream<Void>.makeStream()
        defer { entered.continuation.finish(); release.continuation.finish() }
        let candidate = ScreenshotDetectedRegion(rect: CGRect(x: 20, y: 30, width: 90, height: 20), text: "late")
        let started = model.recognizeRegions(detectRegions: { _, _, _ in
            entered.continuation.yield(())
            for await _ in release.stream {}
            return [candidate]
        })
        let task = try #require(started)
        for await _ in entered.stream { break }
        #expect(model.recognizeRegions(detectRegions: { _, _, _ in [] }) == nil)
        if replacesImage {
            model.image = try image()
            #expect(model.isSmartRegionEnabled, "Replacing the image must restart active recognition")
        } else {
            #expect(model.toggleSmartRegion())
            #expect(!model.isSmartRegionEnabled)
        }
        release.continuation.finish()
        await task.value
        #expect(!model.detectedRegions.contains(candidate))
        model.cancelRecognition()
        #expect(model.detectedRegions.isEmpty && !model.isRecognizing && model.annotations.isEmpty)
        #expect(!model.canUndo)
    }

    @Test(arguments: [ScreenshotTool.rectangle, .highlighter])
    func nativePointerClickAndDragUseTheCurrentToolAndPreserveLineBreaks(tool: ScreenshotTool) async throws {
        let model = ScreenshotEditorModel(image: try image())
        model.tool = tool
        model.annotationCornerRadius = 8
        model.highlighterShowsMarkers = false
        let linkRows = [CGRect(x: 45, y: 20, width: 49, height: 16), CGRect(x: 17, y: 44, width: 65, height: 16)]
        let textRows = [CGRect(x: 115, y: 66, width: 107, height: 16), CGRect(x: 115, y: 89, width: 100, height: 16)]
        let link = ScreenshotDetectedRegion(rect: linkRows[0].union(linkRows[1]), text: "example.org", kind: .link, rows: linkRows,
                                            textRows: linkRows.map { [$0] })
        let paragraph = ScreenshotDetectedRegion(rect: textRows[0].union(textRows[1]), text: "First\nSecond", kind: .paragraph, rows: textRows)
        await model.recognizeRegions(detectRegions: { _, _, _ in [link, paragraph] })?.value
        let suite = "ScreenshotRegionWorkflow.\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let settings = FeatureSettingsStore(defaults: defaults)
        defer { settings.flushPendingChanges() }
        let selection = ScreenshotAnnotationSelectionState()
        let editor = ScreenshotEditorView(model: model, selectionState: selection, settingsStore: settings,
                                          mode: .localImage, onClose: {}, onCopy: {}, onPinToggle: { _ in }, onLongCapture: {})
        let host = NSHostingView(rootView: editor)
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 800, height: 600),
                              styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        defer { window.contentView = nil; window.close() }
        for _ in 0..<3 {
            host.layoutSubtreeIfNeeded()
            await withCheckedContinuation { continuation in DispatchQueue.main.async { continuation.resume() } }
        }
        let pointer = try #require(findPointer(in: host))
        let geometry = ScreenshotCanvasGeometry(canvasSize: pointer.bounds.size, imageSize: model.image.size)
        try drag(from: CGPoint(x: 60, y: 27), to: CGPoint(x: 60, y: 27), geometry: geometry, pointer: pointer, window: window)
        let selected = try #require(model.annotations.first)
        #expect(selected.kind == (tool == .rectangle ? .rectangle : .highlighter))
        #expect(selected.rect == link.rect.insetBy(dx: -4, dy: -2))
        #expect(selected.outlineRows.count == 2 && selected.text.isEmpty)
        #expect(selected.cornerRadius == (tool == .rectangle ? 8 : nil))
        #expect(!selected.highlighterShowsMarkers)
        #expect(selection.selectedAnnotationID == selected.id)
        let selectionFirst = try #require(selected.outlineRows.first)
        let selectionLast = try #require(selected.outlineRows.last)
        #expect(ScreenshotAnnotationGeometry.handle(at: selectionFirst.origin, in: selected) != nil,
                "Smart selections must expose a start handle at the first text row")
        #expect(ScreenshotAnnotationGeometry.handle(at: CGPoint(x: selectionLast.maxX, y: selectionLast.maxY), in: selected) != nil,
                "Smart selections must expose an end handle at the last text row")
        try drag(from: CGPoint(x: 160, y: 74), to: CGPoint(x: 184, y: 97), geometry: geometry, pointer: pointer, window: window)
        #expect(model.annotations.count == 2)
        let dragged = try #require(model.annotations.last)
        let first = try #require(dragged.outlineRows.first)
        let last = try #require(dragged.outlineRows.last)
        #expect(dragged.outlineRows.count == 2)
        #expect(abs(first.minX - 156) < 0.001 && abs(last.maxX - 188) < 0.001)
        try drag(from: CGPoint(x: 140, y: 125), to: CGPoint(x: 210, y: 155), geometry: geometry, pointer: pointer, window: window)
        #expect(model.annotations.count == 3)
        #expect(model.annotations.last?.relativeOutlineRows == nil)
        #expect(abs((model.annotations.last?.rect.width ?? 0) - 70) < 0.001)
        model.undo()
        #expect(model.annotations == [selected, dragged])
        model.undo()
        #expect(model.annotations == [selected])
        model.undo()
        for _ in 0..<3 {
            host.layoutSubtreeIfNeeded()
            await withCheckedContinuation { continuation in DispatchQueue.main.async { continuation.resume() } }
        }
        #expect(selection.selectedAnnotationID == nil, "Undo must clear a selection that no longer exists")
        #expect(!window.isVisible)
    }

    @Test(arguments: [ScreenshotTool.rectangle, .highlighter])
    func nativeEndpointDragsEditSelectedTextInsteadOfAnOverlappingAnnotation(tool: ScreenshotTool) async throws {
        let model = ScreenshotEditorModel(image: try image())
        model.tool = tool
        let glyphRows = (0..<3).map { row in
            (0..<6).map { column in CGRect(x: 30 + column * 14, y: 30 + row * 30, width: 12, height: 18) }
        }
        let metadata = try #require(ScreenshotTextSelection(rows: glyphRows, start: 2, end: 10))
        let original = try #require(model.outlineAnnotation(in: metadata.selectedRows, padding: 4, textSelection: metadata))
        model.add(original)
        let overlapping = ScreenshotAnnotation(kind: original.kind, rect: CGRect(x: 25, y: 20, width: 100, height: 95))
        model.add(overlapping)
        let suite = "ScreenshotEndpointWorkflow.\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let settings = FeatureSettingsStore(defaults: defaults)
        defer { settings.flushPendingChanges() }
        let selection = ScreenshotAnnotationSelectionState()
        selection.selectedAnnotationID = original.id
        let editor = ScreenshotEditorView(model: model, selectionState: selection, settingsStore: settings,
                                          mode: .localImage, onClose: {}, onCopy: {}, onPinToggle: { _ in }, onLongCapture: {})
        let host = NSHostingView(rootView: editor)
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 800, height: 600),
                              styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        defer { window.contentView = nil; window.close() }
        for _ in 0..<3 {
            host.layoutSubtreeIfNeeded()
            await withCheckedContinuation { continuation in DispatchQueue.main.async { continuation.resume() } }
        }
        let pointer = try #require(findPointer(in: host))
        let geometry = ScreenshotCanvasGeometry(canvasSize: pointer.bounds.size, imageSize: model.image.size)
        let first = try #require(original.outlineRows.first)
        try drag(from: first.origin, to: CGPoint(x: glyphRows[0][1].minX, y: glyphRows[0][1].midY),
                 geometry: geometry, pointer: pointer, window: window)
        let expanded = try #require(model.annotations.first)
        #expect(expanded.id == original.id && expanded.textSelection?.start == 1 && expanded.textSelection?.end == 10)
        #expect(model.annotations.count == 2 && model.annotations.last == overlapping)
        #expect(selection.selectedAnnotationID == original.id)
        let last = try #require(expanded.outlineRows.last)
        try drag(from: CGPoint(x: last.maxX, y: last.maxY), to: CGPoint(x: glyphRows[2][4].maxX, y: glyphRows[2][4].midY),
                 geometry: geometry, pointer: pointer, window: window)
        let extended = try #require(model.annotations.first)
        #expect(extended.textSelection?.start == 1 && extended.textSelection?.end == 17)
        #expect(extended.outlineRows.count == 3)
        #expect(model.annotations.last == overlapping && model.annotations.count == 2)
        model.undo()
        #expect(model.annotations.first == expanded)
        model.undo()
        #expect(model.annotations.first == original)
        model.redo()
        model.redo()
        #expect(model.annotations.first == extended)
        let restored = try ScreenshotEditorModel(editData: model.editableStashData(), isLongScreenshot: false)
        #expect(restored.annotations == model.annotations)
        #expect(!window.isVisible)
    }

    @Test
    func oneRadiusDragCreatesOneUndoStepAndNoopSelectionKeepsHistory() throws {
        let model = ScreenshotEditorModel(image: try image())
        let annotation = ScreenshotAnnotation(kind: .rectangle, rect: CGRect(x: 20, y: 20, width: 90, height: 80))
        model.add(annotation)
        model.applySelectedStyle(to: annotation.id, cornerRadius: 0)
        model.beginAnnotationCornerRadiusAdjustment()
        for radius: CGFloat in [4, 8, 16, 25] { model.applySelectedStyle(to: annotation.id, cornerRadius: radius) }
        model.endAnnotationCornerRadiusAdjustment()
        #expect(model.annotations.first?.cornerRadius == 25)
        model.undo()
        #expect(model.annotations == [annotation], "One undo must reverse the whole radius gesture")
        model.undo()
        #expect(model.annotations.isEmpty, "Selecting a legacy zero-radius rectangle must not add an undo step")
        model.redo()
        model.redo()
        #expect(model.annotations.first?.cornerRadius == 25)
    }

    private func image() throws -> NSImage {
        let context = try #require(CGContext(data: nil, width: 240, height: 180, bitsPerComponent: 8,
                                             bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                             bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.setFillColor(NSColor.white.cgColor)
        context.fill(CGRect(x: 0, y: 0, width: 240, height: 180))
        return NSImage(cgImage: try #require(context.makeImage()), size: CGSize(width: 240, height: 180))
    }

    private func findPointer(in view: NSView) -> ScreenshotPointerInteractionNSView? {
        if let pointer = view as? ScreenshotPointerInteractionNSView { return pointer }
        return view.subviews.lazy.compactMap { findPointer(in: $0) }.first
    }

    private func drag(from start: CGPoint, to end: CGPoint, geometry: ScreenshotCanvasGeometry,
                      pointer: ScreenshotPointerInteractionNSView, window: NSWindow) throws {
        let points: [(NSEvent.EventType, CGPoint)] = [(.leftMouseDown, start), (.leftMouseDragged, end), (.leftMouseUp, end)]
        for (type, point) in points {
            let event = try #require(NSEvent.mouseEvent(
                with: type, location: pointer.convert(geometry.canvasPoint(from: point), to: nil),
                modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber,
                context: nil, eventNumber: 1, clickCount: 1, pressure: 1
            ))
            switch type {
            case .leftMouseDown: pointer.mouseDown(with: event)
            case .leftMouseDragged: pointer.mouseDragged(with: event)
            default: pointer.mouseUp(with: event)
            }
        }
    }
}
