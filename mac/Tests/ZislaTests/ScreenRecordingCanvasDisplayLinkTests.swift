import AppKit
import CoreImage
import QuartzCore
import Testing
import ZislaCore

@testable import Zisla

@Suite(.serialized) @MainActor
struct ScreenRecordingCanvasDisplayLinkTests {
    @Test
    func closingWindowReleasesCanvasViewWindowAndDisplayLink() async throws {
        let fixture = try makeFixture()
        weak var weakView: RecordingCanvasEditorView?
        weak var weakWindow: NSWindow?
        weak var weakLink: CADisplayLink?
        weak var weakProxy: RecordingCanvasEditorView.DisplayLinkProxy?
        try autoreleasepool {
            let view = RecordingCanvasEditorView(
                frame: CGRect(x: 0, y: 0, width: 400, height: 300),
                reduceMotion: { false }
            )
            let window = NSWindow(
                contentRect: view.bounds,
                styleMask: .borderless,
                backing: .buffered,
                defer: false
            )
            window.isReleasedWhenClosed = false
            window.alphaValue = 0
            window.contentView = view
            window.orderBack(nil)
            view.configure(
                project: fixture.project,
                sourceTime: 0,
                baseImage: fixture.baseImage,
                selection: fixture.selection,
                editable: true
            )
            view.layoutSubtreeIfNeeded()
            try hoverTopLeftHandle(in: view, window: window, project: fixture.project, selection: fixture.selection)
            weakView = view
            weakWindow = window
            weakLink = view.handleDisplayLink
            weakProxy = view.handleDisplayLinkProxy
            #expect(view.hoveredHandle == .topLeft)
            #expect(weakLink != nil)
            #expect(weakProxy?.owner === view, "Handle display link must target a weak DisplayLinkProxy rather than self")
            window.close()
        }
        await drainMainActorAndRunLoop()
        #expect(weakView == nil, "Display link must not keep RecordingCanvasEditorView alive after window close")
        #expect(weakWindow == nil, "Closed window must be released after dropping strong references")
        #expect(weakLink == nil, "Handle display link must be invalidated and released when view deallocates")
        #expect(weakProxy == nil, "DisplayLinkProxy must be released after its display link invalidates")
    }

    @Test
    func displayLinkProxyInvalidatesLinkWhenOwnerIsReleased() async throws {
        let window = NSWindow(
            contentRect: CGRect(x: 0, y: 0, width: 100, height: 100),
            styleMask: .borderless,
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        defer { window.close() }
        weak var weakOwner: RecordingCanvasEditorView?
        weak var weakProxy: RecordingCanvasEditorView.DisplayLinkProxy?
        weak var weakLink: CADisplayLink?
        do {
            let (proxy, link): (RecordingCanvasEditorView.DisplayLinkProxy, CADisplayLink) = autoreleasepool {
                let owner = RecordingCanvasEditorView(
                    frame: CGRect(x: 0, y: 0, width: 100, height: 100)
                )
                weakOwner = owner
                let proxy = RecordingCanvasEditorView.DisplayLinkProxy(owner: owner)
                let link = window.displayLink(
                    target: proxy,
                    selector: #selector(RecordingCanvasEditorView.DisplayLinkProxy.step(_:))
                )
                link.add(to: .main, forMode: .common)
                return (proxy, link)
            }
            weakProxy = proxy
            weakLink = link
            await drainMainActorAndRunLoop()
            #expect(weakOwner == nil, "DisplayLinkProxy must hold owner weakly")
            proxy.step(link)
        }
        await drainMainActorAndRunLoop()
        #expect(weakLink == nil, "DisplayLinkProxy must invalidate the link when owner is nil")
        #expect(weakProxy == nil, "Invalidated link must release DisplayLinkProxy")
    }

    @Test
    func cancelEditingAndViewDidHideClearHoverAndStopDisplayLink() throws {
        let fixture = try makeFixture()
        let view = RecordingCanvasEditorView(
            frame: CGRect(x: 0, y: 0, width: 400, height: 300),
            reduceMotion: { false }
        )
        let window = NSWindow(
            contentRect: view.bounds,
            styleMask: .borderless,
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        window.contentView = view
        defer {
            view.cancelEditing()
            window.contentView = nil
            window.close()
        }
        view.configure(
            project: fixture.project,
            sourceTime: 0,
            baseImage: fixture.baseImage,
            selection: fixture.selection,
            editable: true
        )
        view.layoutSubtreeIfNeeded()

        try hoverTopLeftHandle(in: view, window: window, project: fixture.project, selection: fixture.selection)
        #expect(view.hoveredHandle == .topLeft)
        #expect(view.handleDisplayLink != nil)

        view.cancelEditing()
        #expect(view.hoveredHandle == nil, "cancelEditing must clear hoveredHandle")
        #expect(view.handleDisplayLink == nil, "cancelEditing must stop handleDisplayLink")

        try hoverTopLeftHandle(in: view, window: window, project: fixture.project, selection: fixture.selection)
        #expect(view.hoveredHandle == .topLeft)
        #expect(view.handleDisplayLink != nil)

        view.viewDidHide()
        #expect(view.hoveredHandle == nil, "viewDidHide must clear hoveredHandle")
        #expect(view.handleDisplayLink == nil, "viewDidHide must stop handleDisplayLink")
    }

    @Test
    func nilBaseImageAndZeroBoundsSkipSelectionDrawAndHover() throws {
        let fixture = try makeFixture()
        let view = RecordingCanvasEditorView(frame: CGRect(x: 0, y: 0, width: 400, height: 300))
        let window = NSWindow(
            contentRect: view.bounds,
            styleMask: .borderless,
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        window.contentView = view
        defer {
            view.cancelEditing()
            window.contentView = nil
            window.close()
        }

        // Start with a hovered handle on a valid image, then drop baseImage to nil
        // while keeping the same project/time/selection/editable state.
        view.configure(
            project: fixture.project,
            sourceTime: 0,
            baseImage: fixture.baseImage,
            selection: fixture.selection,
            editable: true
        )
        view.layoutSubtreeIfNeeded()
        try hoverTopLeftHandle(in: view, window: window, project: fixture.project, selection: fixture.selection)
        #expect(view.hoveredHandle == .topLeft)

        view.configure(
            project: fixture.project,
            sourceTime: 0,
            baseImage: nil,
            selection: fixture.selection,
            editable: true
        )
        view.layoutSubtreeIfNeeded()
        #expect(view.canvasSize == .zero)
        #expect(view.canvasRect == .zero)

        let data = NSMutableData()
        var mediaBox = CGRect(x: 0, y: 0, width: 400, height: 300)
        let consumer = try #require(CGDataConsumer(data: data))
        let pdfContext = try #require(CGContext(consumer: consumer, mediaBox: &mediaBox, nil))
        pdfContext.beginPDFPage(nil)
        let graphics = NSGraphicsContext(cgContext: pdfContext, flipped: true)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = graphics
        view.draw(view.bounds)
        NSGraphicsContext.restoreGraphicsState()
        pdfContext.endPDFPage()
        pdfContext.closePDF()
        let drawOpCount = try countDrawOperators(inPDF: data as Data)
        #expect(drawOpCount == 0, "draw(_:) with nil baseImage must not emit selection drawing commands or NaN geometry")
        view.displayIfNeeded()

        let event = try #require(NSEvent.mouseEvent(
            with: .mouseMoved,
            location: view.convert(CGPoint(x: 40, y: 30), to: nil),
            modifierFlags: [],
            timestamp: 0,
            windowNumber: window.windowNumber,
            context: nil,
            eventNumber: 0,
            clickCount: 0,
            pressure: 0
        ))
        view.mouseMoved(with: event)
        #expect(view.hoveredHandle == nil, "mouseMoved with nil baseImage must clear hoveredHandle")

        // Also cover non-nil baseImage with zero bounds (canvasRect == .zero).
        view.frame = .zero
        view.configure(
            project: fixture.project,
            sourceTime: 0,
            baseImage: fixture.baseImage,
            selection: fixture.selection,
            editable: true
        )
        view.layoutSubtreeIfNeeded()
        #expect(view.canvasRect == .zero)
        let zeroData = NSMutableData()
        let zeroConsumer = try #require(CGDataConsumer(data: zeroData))
        let zeroPDFContext = try #require(CGContext(consumer: zeroConsumer, mediaBox: &mediaBox, nil))
        zeroPDFContext.beginPDFPage(nil)
        let zeroGraphics = NSGraphicsContext(cgContext: zeroPDFContext, flipped: true)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = zeroGraphics
        view.draw(.zero)
        NSGraphicsContext.restoreGraphicsState()
        zeroPDFContext.endPDFPage()
        zeroPDFContext.closePDF()
        #expect(try countDrawOperators(inPDF: zeroData as Data) == 0,
                "draw(_:) with zero canvasRect must not emit selection drawing commands")
        let originEvent = try #require(NSEvent.mouseEvent(
            with: .mouseMoved,
            location: view.convert(.zero, to: nil),
            modifierFlags: [],
            timestamp: 0,
            windowNumber: window.windowNumber,
            context: nil,
            eventNumber: 0,
            clickCount: 0,
            pressure: 0
        ))
        view.mouseMoved(with: originEvent)
        #expect(view.hoveredHandle == nil, "mouseMoved at origin with zero canvasRect must keep hoveredHandle nil")
    }

    @Test
    func reduceMotionSnapsHoverWithoutStartingDisplayLink() throws {
        let fixture = try makeFixture()
        let view = RecordingCanvasEditorView(
            frame: CGRect(x: 0, y: 0, width: 400, height: 300),
            reduceMotion: { true }
        )
        let window = NSWindow(
            contentRect: view.bounds,
            styleMask: .borderless,
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        window.contentView = view
        defer {
            view.cancelEditing()
            window.contentView = nil
            window.close()
        }
        view.configure(
            project: fixture.project,
            sourceTime: 0,
            baseImage: fixture.baseImage,
            selection: fixture.selection,
            editable: true
        )
        view.layoutSubtreeIfNeeded()

        try hoverTopLeftHandle(in: view, window: window, project: fixture.project, selection: fixture.selection)
        #expect(view.hoveredHandle == .topLeft)
        #expect(view.handleDisplayLink == nil)
        #expect(view.handleDisplayLinkProxy == nil)

        var prefersReducedMotion = false
        let dynamicView = RecordingCanvasEditorView(
            frame: CGRect(x: 0, y: 0, width: 400, height: 300),
            reduceMotion: { prefersReducedMotion }
        )
        window.contentView = dynamicView
        defer { dynamicView.cancelEditing() }
        dynamicView.configure(
            project: fixture.project,
            sourceTime: 0,
            baseImage: fixture.baseImage,
            selection: fixture.selection,
            editable: true
        )
        dynamicView.layoutSubtreeIfNeeded()
        try hoverTopLeftHandle(in: dynamicView, window: window, project: fixture.project, selection: fixture.selection)
        let link = try #require(dynamicView.handleDisplayLink)
        let proxy = try #require(dynamicView.handleDisplayLinkProxy)
        prefersReducedMotion = true
        proxy.step(link)
        #expect(dynamicView.handleDisplayLink == nil)
    }

    private struct Fixture {
        let project: ScreenRecordingProject
        let baseImage: CGImage
        let selection: RecordingCanvasSelection
    }

    private func makeFixture() throws -> Fixture {
        var project = ScreenRecordingProject(
            name: "DisplayLinkTest",
            videoFile: "screen.mp4",
            duration: 2,
            width: 400,
            height: 300
        )
        project.edits.background = .none
        project.edits.padding = 0
        project.edits.cornerRadius = 0
        project.edits.shadow = 0
        project.edits.showCursor = false
        project.edits.clickEffects = false
        let annotation = RecordingAnnotation(
            kind: .rectangle,
            start: 0,
            end: 2,
            x: 0.2,
            y: 0.2,
            endX: 0.6,
            endY: 0.6
        )
        project.edits.annotations = [annotation]
        let baseImage = try #require(
            CIContext().createCGImage(
                CIImage(color: .black),
                from: CGRect(x: 0, y: 0, width: 400, height: 300)
            )
        )
        return Fixture(project: project, baseImage: baseImage, selection: .annotation(annotation.id))
    }

    private func hoverTopLeftHandle(
        in view: RecordingCanvasEditorView,
        window: NSWindow,
        project: ScreenRecordingProject,
        selection: RecordingCanvasSelection
    ) throws {
        let element = try #require(
            RecordingCanvasElement.visible(in: project, at: 0).first { $0.selection == selection }
        )
        let handlePoint = try #require(
            RecordingCanvasGeometry.handles(for: element, canvas: view.canvasSize)
                .first { $0.0 == .topLeft }?.1
        )
        let viewPoint = CGPoint(
            x: view.canvasRect.minX + handlePoint.x * view.canvasRect.width / view.canvasSize.width,
            y: view.canvasRect.minY + handlePoint.y * view.canvasRect.height / view.canvasSize.height
        )
        let event = try #require(NSEvent.mouseEvent(
            with: .mouseMoved,
            location: view.convert(viewPoint, to: nil),
            modifierFlags: [],
            timestamp: 0,
            windowNumber: window.windowNumber,
            context: nil,
            eventNumber: 0,
            clickCount: 0,
            pressure: 0
        ))
        view.mouseMoved(with: event)
    }

    private func countDrawOperators(inPDF data: Data) throws -> Int {
        let provider = try #require(CGDataProvider(data: data as CFData))
        let document = try #require(CGPDFDocument(provider))
        let page = try #require(document.page(at: 1))
        let contentStream = CGPDFContentStreamCreateWithPage(page)
        defer { CGPDFContentStreamRelease(contentStream) }
        var count = 0
        let table = CGPDFOperatorTableCreate()!
        let callback: CGPDFOperatorCallback = { _, info in
            guard let info else { return }
            let counter = info.assumingMemoryBound(to: Int.self)
            counter.pointee += 1
        }
        for op in ["m", "l", "c", "v", "y", "h", "re", "S", "s", "f", "F", "f*", "B", "B*", "b", "b*", "RG", "rg", "SC", "sc", "SCN", "scn", "G", "g"] {
            CGPDFOperatorTableSetCallback(table, op, callback)
        }
        let scanner = withUnsafeMutablePointer(to: &count) { pointer in
            CGPDFScannerCreate(contentStream, table, pointer)
        }
        defer { CGPDFScannerRelease(scanner) }
        _ = CGPDFScannerScan(scanner)
        CGPDFOperatorTableRelease(table)
        return count
    }

    private func drainMainActorAndRunLoop() async {
        for _ in 0..<5 {
            await withCheckedContinuation { continuation in
                DispatchQueue.main.async { continuation.resume() }
            }
            spinMainRunLoopOnce()
        }
    }

    private func spinMainRunLoopOnce() {
        RunLoop.main.run(until: Date().addingTimeInterval(0.01))
    }
}
