import AppKit
import CoreImage
import QuartzCore
import SwiftUI
import ZislaCore

private struct RecordingCanvasSelectionKey: EnvironmentKey {
    static let defaultValue: Binding<RecordingCanvasSelection?> = .constant(nil)
}

extension EnvironmentValues {
    var recordingCanvasSelection: Binding<RecordingCanvasSelection?> {
        get { self[RecordingCanvasSelectionKey.self] }
        set { self[RecordingCanvasSelectionKey.self] = newValue }
    }
}

struct ScreenRecordingCanvasEditor: NSViewRepresentable {
    @ObservedObject var model: ScreenRecordingStudioModel
    @Binding var selection: RecordingCanvasSelection?

    func makeNSView(context: Context) -> RecordingCanvasEditorView {
        let view = RecordingCanvasEditorView()
        model.commitPendingCanvasText = { [weak view] in
            view?.finishTextEditing(commit: true)
        }
        return view
    }

    func updateNSView(_ view: RecordingCanvasEditorView, context: Context) {
        view.onSelect = { selected in
            selection = selected
            switch selected {
            case let .annotation(id): model.selectCanvasTimelineContent(.annotation(id))
            case let .caption(id): model.selectCanvasTimelineContent(.caption(id))
            case let .image(id), let .video(id): model.selectedTimelineClipID = id
            case nil: model.selectedTimelineClipID = nil
            }
            model.selectCanvasTimelineClip(model.selectedTimelineClipID)
        }
        view.onCommit = { original, replacement in
            model.update { replacement.write(to: &$0, replacing: original) }
        }
        view.onRenderingFailure = model.reportCanvasRenderingFailure
        let time = model.project?.timeline == nil ? model.currentTime : model.playbackTime
        view.configure(project: model.project, sourceTime: time, baseImage: model.canvasPreview,
                       selection: selection, editable: model.canEdit && !model.isShowingSourcePlayback && !model.isShowingTimelinePlayback,
                       multitrackScene: model.multitrackPreviewScene)
    }

    static func dismantleNSView(_ view: RecordingCanvasEditorView, coordinator: ()) { view.cancelEditing() }
}

final class RecordingCanvasEditorView: NSView, NSTextViewDelegate {
    @MainActor
    final class DisplayLinkProxy: NSObject {
        weak var owner: RecordingCanvasEditorView?

        init(owner: RecordingCanvasEditorView) {
            self.owner = owner
        }

        @objc func step(_ link: CADisplayLink) {
            guard let owner else {
                link.invalidate()
                return
            }
            owner.stepHandleSprings(link)
        }
    }

    var onSelect: (RecordingCanvasSelection?) -> Void = { _ in }
    var onCommit: (RecordingCanvasElement, RecordingCanvasElement) -> Void = { _, _ in }
    var onRenderingFailure: (Error) -> Void = { _ in }
    private var project: ScreenRecordingProject?
    private var sourceTime = 0.0
    private var baseImage: CGImage?
    private var multitrackScene: RecordingMultitrackPreviewScene?
    private var selection: RecordingCanvasSelection?
    private var editable = false
    private let imageContext = CIContext(options: [.cacheIntermediates: false,
                                                   .workingColorSpace: CGColorSpace(name: CGColorSpace.sRGB)!])
    private var original: RecordingCanvasElement?
    private(set) var draft: RecordingCanvasElement?
    private var gestureOrigin: CGPoint?
    private var resizeHandle: RecordingCanvasHandle?
    private(set) var hoveredHandle: RecordingCanvasHandle?
    private var handleMorphs: [RecordingCanvasHandle: BoundingBoxResizeGeometry.SpringChannel] = [:]
    private var handleFills: [RecordingCanvasHandle: BoundingBoxResizeGeometry.SpringChannel] = [:]
    private let reduceMotion: () -> Bool
    private(set) var handleDisplayLink: CADisplayLink?
    private(set) weak var handleDisplayLinkProxy: DisplayLinkProxy?
    private var lastHandleTimestamp: CFTimeInterval = 0
    private var trackingArea: NSTrackingArea?
    private var moved = false
    private(set) var textEditor: NSTextView?
    private(set) var renderedImage: CGImage?
    let backingImageView = ScreenshotBackingImageView()
    private let hdrSelectionOutline = CAShapeLayer()
    private let hdrSelectionHandles = CAShapeLayer()
    private let hdrActiveHandle = CAShapeLayer()

    convenience override init(frame frameRect: NSRect) {
        self.init(
            frame: frameRect,
            reduceMotion: { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }
        )
    }

    init(frame frameRect: NSRect, reduceMotion: @escaping () -> Bool) {
        self.reduceMotion = reduceMotion
        super.init(frame: frameRect)
        backingImageView.imageScaling = .scaleAxesIndependently
        addSubview(backingImageView)
        hdrSelectionOutline.fillColor = nil
        backingImageView.layer?.addSublayer(hdrSelectionOutline)
        backingImageView.layer?.addSublayer(hdrSelectionHandles)
        backingImageView.layer?.addSublayer(hdrActiveHandle)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { editable }
    var canvasSize: CGSize { baseImage.map { CGSize(width: $0.width, height: $0.height) } ?? .zero }
    var canvasRect: CGRect { RecordingCanvasGeometry.fittedRect(canvas: canvasSize, in: bounds) }

    func configure(project: ScreenRecordingProject?, sourceTime: Double, baseImage: CGImage?,
                   selection: RecordingCanvasSelection?, editable: Bool,
                   multitrackScene: RecordingMultitrackPreviewScene? = nil) {
        let editable = editable && (project?.timeline == nil || multitrackScene?.time == sourceTime)
        let originalStillPresent = original.map { original in
            project.map { RecordingCanvasElement.visible(in: $0, at: sourceTime).contains(original) } ?? false
        } ?? true
        if self.project?.id != project?.id || self.sourceTime != sourceTime || self.selection != selection || !editable
            || !originalStillPresent {
            cancelEditing()
        }
        self.project = project
        self.sourceTime = sourceTime
        self.baseImage = baseImage
        self.multitrackScene = multitrackScene
        self.selection = selection
        self.editable = editable
        setAccessibilityIdentifier("screenRecording.canvas")
        setAccessibilityLabel(AppLocalization.text("录屏工作室"))
        render()
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        guard editable, baseImage != nil else { return nil }
        let target = super.hitTest(point)
        return target === backingImageView ? self : target
    }

    override func layout() {
        super.layout()
        backingImageView.frame = canvasRect
        positionTextEditor()
        needsDisplay = true
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingArea { removeTrackingArea(trackingArea) }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .mouseMoved, .activeInKeyWindow, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingArea = area
    }

    override func viewWillMove(toWindow newWindow: NSWindow?) {
        super.viewWillMove(toWindow: newWindow)
        if newWindow == nil { stopHandleDisplayLink() }
    }

    override func viewDidHide() {
        super.viewDidHide()
        hoveredHandle = nil
        stopHandleDisplayLink()
    }

    isolated deinit {
        hoveredHandle = nil
        stopHandleDisplayLink()
    }

    override func mouseMoved(with event: NSEvent) {
        updateHoveredHandle(at: convert(event.locationInWindow, from: nil))
    }

    override func mouseExited(with event: NSEvent) {
        if hoveredHandle != nil {
            hoveredHandle = nil
            syncHandleMotionTargets()
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        hdrSelectionOutline.path = nil
        hdrSelectionHandles.path = nil
        hdrActiveHandle.path = nil
        if let renderedImage, !ScreenshotImageRendering.isHDR(renderedImage) {
            NSImage(cgImage: renderedImage, size: canvasSize).draw(in: canvasRect, from: .zero,
                                                                   operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
        }
        guard editable, let element = selectedElement,
              canvasSize.width > 0, canvasSize.height > 0,
              canvasRect.width > 0, canvasRect.height > 0 else { return }
        let box = viewRect(element.bounds(canvas: canvasSize))
        let canvasHandles = RecordingCanvasGeometry.handles(for: element, canvas: canvasSize)
        if renderedImage.map(ScreenshotImageRendering.isHDR) == true {
            hdrSelectionOutline.frame = backingImageView.bounds
            hdrSelectionHandles.frame = backingImageView.bounds
            hdrActiveHandle.frame = backingImageView.bounds
            hdrSelectionOutline.strokeColor = BorderBeamPalette.nsBase.cgColor
            hdrSelectionOutline.lineWidth = 1.2
            hdrSelectionOutline.lineDashPattern = nil
            hdrSelectionHandles.strokeColor = NSColor.white.cgColor
            hdrSelectionHandles.fillColor = BorderBeamPalette.nsBase.cgColor
            hdrSelectionHandles.lineWidth = 1.4
            hdrActiveHandle.strokeColor = NSColor.white.cgColor
            hdrActiveHandle.fillColor = BorderBeamPalette.nsBase.cgColor
            hdrActiveHandle.lineWidth = 1.8
            hdrSelectionOutline.path = CGPath(rect: backingImageView.convert(box, from: self), transform: nil)
            let handles = CGMutablePath()
            let activePath = CGMutablePath()
            if textEditor == nil {
                for (handle, point) in canvasHandles {
                    let position = backingImageView.convert(viewPoint(point), from: self)
                    let hover = CGFloat(min(max(handleMorphs[handle]?.value ?? 0, 0), 1))
                    let drag = CGFloat(min(max(handleFills[handle]?.value ?? 0, 0), 1))
                    let radius = 4.5 * (1 + 0.16 * hover + 0.10 * drag)
                    let circle = CGPath(
                        ellipseIn: CGRect(x: position.x - radius, y: position.y - radius, width: radius * 2, height: radius * 2),
                        transform: nil
                    )
                    if handle == resizeHandle {
                        activePath.addPath(circle)
                    } else {
                        handles.addPath(circle)
                    }
                }
            }
            hdrSelectionHandles.path = handles
            hdrActiveHandle.path = activePath.isEmpty ? nil : activePath
            return
        }
        NSColor.white.withAlphaComponent(0.38).setStroke()
        let contrastOutline = NSBezierPath(rect: box)
        contrastOutline.lineWidth = 2.0
        contrastOutline.stroke()

        BorderBeamPalette.nsBase.setStroke()
        let outline = NSBezierPath(rect: box)
        outline.lineWidth = 1.2
        outline.stroke()
        if textEditor == nil {
            for (handle, point) in canvasHandles {
                let position = viewPoint(point)
                let hover = CGFloat(min(max(handleMorphs[handle]?.value ?? 0, 0), 1))
                let drag = CGFloat(min(max(handleFills[handle]?.value ?? 0, 0), 1))
                let radius = 4.5 * (1 + 0.16 * hover + 0.10 * drag)
                let circleRect = CGRect(x: position.x - radius, y: position.y - radius, width: radius * 2, height: radius * 2)
                guard let context = NSGraphicsContext.current?.cgContext else { continue }
                context.saveGState()
                context.setFillColor(BorderBeamPalette.nsBase.cgColor)
                context.fillEllipse(in: circleRect)
                context.setStrokeColor(NSColor.white.cgColor)
                context.setLineWidth(drag > 0.5 ? 1.8 : 1.4)
                context.strokeEllipse(in: circleRect)
                context.restoreGState()
            }
        }
    }

    private func updateHoveredHandle(at point: CGPoint) {
        guard editable, textEditor == nil, let element = selectedElement,
              canvasSize.width > 0, canvasSize.height > 0,
              canvasRect.width > 0, canvasRect.height > 0 else {
            if hoveredHandle != nil {
                hoveredHandle = nil
                syncHandleMotionTargets()
            }
            return
        }
        let hit = RecordingCanvasGeometry.handles(for: element, canvas: canvasSize).first { _, handlePoint in
            let pointOnView = viewPoint(handlePoint)
            return hypot(pointOnView.x - point.x, pointOnView.y - point.y) <= 11
        }?.0
        if hit != hoveredHandle {
            hoveredHandle = hit
            syncHandleMotionTargets()
        }
    }

    private func syncHandleMotionTargets() {
        let active = BoundingBoxResizeGeometry.activeHandle(dragging: resizeHandle, hovered: hoveredHandle)
        let reduceMotion = reduceMotion() || window == nil
        var needsStep = false
        for handle in RecordingCanvasHandle.allCases {
            var morph = handleMorphs[handle] ?? BoundingBoxResizeGeometry.SpringChannel()
            var fill = handleFills[handle] ?? BoundingBoxResizeGeometry.SpringChannel()
            morph.target = handle == active ? 1 : 0
            fill.target = handle == resizeHandle ? 1 : 0
            if reduceMotion {
                morph.snap()
                fill.snap()
            } else if !morph.isSettled || !fill.isSettled {
                needsStep = true
            }
            handleMorphs[handle] = morph
            handleFills[handle] = fill
        }
        if needsStep {
            startHandleDisplayLinkIfNeeded()
        } else {
            stopHandleDisplayLink()
        }
        needsDisplay = true
    }

    private func startHandleDisplayLinkIfNeeded() {
        guard handleDisplayLink == nil, let window else { return }
        lastHandleTimestamp = 0
        let proxy = DisplayLinkProxy(owner: self)
        handleDisplayLinkProxy = proxy
        let link = window.displayLink(target: proxy, selector: #selector(DisplayLinkProxy.step(_:)))
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 60, preferred: 60)
        link.add(to: .main, forMode: .common)
        handleDisplayLink = link
    }

    private func stopHandleDisplayLink() {
        handleDisplayLink?.invalidate()
        handleDisplayLink = nil
        lastHandleTimestamp = 0
    }

    private func stepHandleSprings(_ link: CADisplayLink) {
        let now = link.timestamp
        let dt = lastHandleTimestamp > 0 ? max(0, now - lastHandleTimestamp) : (1.0 / 60.0)
        lastHandleTimestamp = now
        let reduceMotion = reduceMotion()
        var moving = false
        for handle in RecordingCanvasHandle.allCases {
            var morph = handleMorphs[handle] ?? BoundingBoxResizeGeometry.SpringChannel()
            var fill = handleFills[handle] ?? BoundingBoxResizeGeometry.SpringChannel()
            if morph.step(dt: dt, reduceMotion: reduceMotion) { moving = true }
            if fill.step(dt: dt, reduceMotion: reduceMotion) { moving = true }
            handleMorphs[handle] = morph
            handleFills[handle] = fill
        }
        needsDisplay = true
        if !moving { stopHandleDisplayLink() }
    }

    override func mouseDown(with event: NSEvent) {
        guard editable, let project, baseImage != nil else { return }
        let point = convert(event.locationInWindow, from: nil)
        if textEditor != nil { finishTextEditing(commit: true) }
        window?.makeFirstResponder(self)
        let canvasPoint = imagePoint(point)
        if let element = selectedElement,
           let handle = RecordingCanvasGeometry.handles(for: element, canvas: canvasSize).first(where: {
               let pointOnView = viewPoint($0.1)
               return hypot(pointOnView.x - point.x, pointOnView.y - point.y) <= 9
           })?.0 {
            onSelect(element.selection)
            beginGesture(element, point: canvasPoint, handle: handle)
            return
        }
        let elements = RecordingCanvasElement.visible(in: project, at: sourceTime)
        let tolerance = 5 * canvasSize.width / canvasRect.width
        let selectedHit = selectedElement.flatMap {
            if case .video = $0 { return nil as RecordingCanvasElement? }
            return RecordingCanvasGeometry.hit($0, at: canvasPoint, canvas: canvasSize, tolerance: tolerance) ? $0 : nil
        }
        let hit = selectedHit ?? elements.reversed().first {
            RecordingCanvasGeometry.hit($0, at: canvasPoint, canvas: canvasSize, tolerance: tolerance)
        }
        selection = hit?.selection
        onSelect(selection)
        guard let hit else { needsDisplay = true; return }
        if event.clickCount >= 2, hit.text != nil { beginTextEditing(hit) }
        else { beginGesture(hit, point: canvasPoint, handle: nil) }
    }

    override func mouseDragged(with event: NSEvent) {
        guard let original, let gestureOrigin else { return }
        let point = imagePoint(convert(event.locationInWindow, from: nil))
        let translation = CGSize(width: point.x - gestureOrigin.x, height: point.y - gestureOrigin.y)
        if hypot(translation.width, translation.height) * canvasRect.width / canvasSize.width > 1 { moved = true }
        guard moved else { return }
        draft = RecordingCanvasGeometry.transformed(original, by: translation, handle: resizeHandle, canvas: canvasSize)
        render()
    }

    override func mouseUp(with event: NSEvent) {
        guard textEditor == nil, gestureOrigin != nil else { return }
        mouseDragged(with: event)
        let original = self.original, replacement = draft
        let shouldCommit = moved
        clearDraft()
        if shouldCommit, let original, let replacement { commit(original, replacement) }
        render()
    }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { cancelEditing(); return }
        if event.keyCode == 36, let element = selectedElement, element.text != nil { beginTextEditing(element); return }
        super.keyDown(with: event)
    }

    func cancelEditing() {
        hoveredHandle = nil
        textEditor?.delegate = nil
        textEditor?.undoManager?.removeAllActions()
        textEditor?.removeFromSuperview()
        textEditor = nil
        clearDraft()
        stopHandleDisplayLink()
        render()
    }

    func textDidChange(_ notification: Notification) {
        guard let textEditor, let original else { return }
        let text = String(textEditor.string.prefix(4_000))
        if textEditor.string != text { textEditor.string = text }
        draft = original.replacingText(text)
        render()
    }

    func textDidEndEditing(_ notification: Notification) { finishTextEditing(commit: true) }

    private var selectedElement: RecordingCanvasElement? {
        if let draft { return draft }
        guard let project else { return nil }
        return RecordingCanvasElement.visible(in: project, at: sourceTime).first { $0.selection == selection }
    }

    private func beginGesture(_ element: RecordingCanvasElement, point: CGPoint, handle: RecordingCanvasHandle?) {
        original = element
        draft = element
        gestureOrigin = point
        resizeHandle = handle
        moved = false
        syncHandleMotionTargets()
    }

    private func beginTextEditing(_ element: RecordingCanvasElement) {
        guard let text = element.text else { return }
        clearDraft()
        original = element
        draft = element
        let editor = RecordingCanvasTextView()
        editor.string = text
        editor.isRichText = false
        editor.importsGraphics = false
        editor.drawsBackground = false
        editor.isVerticallyResizable = false
        editor.isHorizontallyResizable = false
        editor.textContainerInset = .zero
        editor.textContainer?.lineFragmentPadding = 0
        editor.delegate = self
        editor.onFinish = { [weak self] commit in self?.finishTextEditing(commit: commit) }
        editor.setAccessibilityIdentifier("screenRecording.canvasText")
        editor.setAccessibilityLabel(AppLocalization.text(element.selection.isCaption ? "字幕内容" : "标注内容"))
        textEditor = editor
        addSubview(editor)
        positionTextEditor()
        window?.makeFirstResponder(editor)
        editor.selectAll(nil)
        render()
    }

    private func positionTextEditor() {
        guard let textEditor, let element = draft else { return }
        var box = element.bounds(canvas: canvasSize)
        let color: NSColor
        switch element {
        case let .annotation(value): color = NSColor(srgbRed: value.color.red, green: value.color.green, blue: value.color.blue, alpha: 1)
        case let .caption(value):
            let layout = RecordingExportRenderer.captionLayout(value, canvas: CGRect(origin: .zero, size: canvasSize))
            box = box.insetBy(dx: layout.padding, dy: layout.padding)
            color = .white
        case .image, .video: return
        }
        textEditor.frame = viewRect(box)
        let fontSize = RecordingCanvasGeometry.fontSize(of: element, canvas: canvasSize)
            * min(canvasSize.width, canvasSize.height) * canvasRect.width / canvasSize.width
        textEditor.font = NSFont(name: "Helvetica-Bold", size: fontSize)
        textEditor.textColor = color
        textEditor.insertionPointColor = color
        textEditor.textContainer?.containerSize = textEditor.bounds.size
    }

    func finishTextEditing(commit: Bool) {
        guard let textEditor else { return }
        let original = self.original
        let replacement = original?.replacingText(String(textEditor.string.prefix(4_000)))
        textEditor.delegate = nil
        textEditor.undoManager?.removeAllActions()
        textEditor.removeFromSuperview()
        self.textEditor = nil
        clearDraft()
        if commit, let original, let replacement { self.commit(original, replacement) }
        window?.makeFirstResponder(self)
        render()
    }

    private func clearDraft() {
        original = nil
        draft = nil
        gestureOrigin = nil
        resizeHandle = nil
        moved = false
        syncHandleMotionTargets()
    }

    private func commit(_ original: RecordingCanvasElement, _ replacement: RecordingCanvasElement) {
        guard original != replacement else { return }
        if var project {
            replacement.write(to: &project, replacing: original)
            self.project = project
        }
        onCommit(original, replacement)
    }

    private func render() {
        defer {
            let hdr = renderedImage.map(ScreenshotImageRendering.isHDR) == true
            backingImageView.isHidden = !hdr
            backingImageView.frame = canvasRect
            let image = renderedImage.map { NSImage(cgImage: $0, size: canvasSize) } ?? NSImage(size: .zero)
            backingImageView.update(image: image, preservesHDR: hdr, opacity: 1)
        }
        guard var project, let baseImage else { renderedImage = nil; needsDisplay = true; return }
        if let original, let draft { draft.write(to: &project, replacing: original) }
        do {
            let editingText = textEditor == nil ? nil : selection
            if project.timeline != nil {
                guard let multitrackScene, multitrackScene.time == sourceTime else {
                    renderedImage = nil
                    needsDisplay = true
                    return
                }
                renderedImage = try multitrackScene.image(project: project, editingText: editingText)
            } else {
                renderedImage = try RecordingExportRenderer.composedPreview(base: baseImage, project: project,
                                                                            sourceTime: sourceTime, context: imageContext, editingText: editingText)
            }
        } catch {
            renderedImage = nil
            onRenderingFailure(error)
        }
        positionTextEditor()
        needsDisplay = true
    }

    private func viewPoint(_ point: CGPoint) -> CGPoint {
        CGPoint(x: canvasRect.minX + point.x * canvasRect.width / canvasSize.width,
                y: canvasRect.minY + point.y * canvasRect.height / canvasSize.height)
    }

    private func viewRect(_ rect: CGRect) -> CGRect {
        CGRect(origin: viewPoint(rect.origin), size: CGSize(width: rect.width * canvasRect.width / canvasSize.width,
                                                            height: rect.height * canvasRect.height / canvasSize.height))
    }

    private func imagePoint(_ point: CGPoint) -> CGPoint {
        CGPoint(x: (point.x - canvasRect.minX) * canvasSize.width / canvasRect.width,
                y: (point.y - canvasRect.minY) * canvasSize.height / canvasRect.height)
    }
}

private final class RecordingCanvasTextView: NSTextView {
    private let textUndoManager = UndoManager()
    var onFinish: (Bool) -> Void = { _ in }

    override var undoManager: UndoManager? { textUndoManager }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { onFinish(false) }
        else if event.keyCode == 36, !event.modifierFlags.contains(.shift), !event.modifierFlags.contains(.option) {
            if hasMarkedText() { unmarkText() }
            else { onFinish(true) }
        } else { super.keyDown(with: event) }
    }
}

private extension RecordingCanvasSelection {
    var isCaption: Bool { if case .caption = self { true } else { false } }
}
