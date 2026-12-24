import AppKit
import SwiftUI
import Testing
import ZislaCore
@testable import ZislaKit

@testable import Zisla

@MainActor
@Suite(.serialized)
struct ScreenshotStashTests {
    @Test(arguments: [false, true])
    func toolbarStashesFinalPNGIncludingDraftsAndLongCaptureWithoutCopying(isLong: Bool) throws {
        let defaultsName = "zisla-stash-settings-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: defaultsName))
        let settingsStore = FeatureSettingsStore(defaults: defaults)
        settingsStore.settings.screenshotEditableStashEnabled = false
        defer {
            settingsStore.flushPendingChanges()
            defaults.removePersistentDomain(forName: defaultsName)
        }
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("zisla-editor-stash-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = FileShelfStore(storageURL: directory.appendingPathComponent("shelf.json"))
        let image = try makeImage()
        let pixels = try #require(image.cgImage(forProposedRect: nil, context: nil, hints: nil))
        let source = ScreenshotSourceSnapshot(applicationName: "Capture source", bundleIdentifier: "test.capture",
                                              processIdentifier: 456, capturedAt: Date(timeIntervalSince1970: 42))
        var closeCount = 0
        var copyCount = 0
        let controller = ScreenshotEditorWindowController(image: image, screenImage: image, screenCGImage: pixels,
                                                          screen: nil, captureRect: CGRect(x: 20, y: 30, width: 160, height: 80),
                                                          capturedApplication: nil, settingsStore: settingsStore, sourceSnapshot: source,
                                                          onStash: { data, metadata, editData in
                                                              try store.stashScreenshot(png: data, metadata: metadata, editData: editData)
                                                          },
                                                          writeImageToPasteboard: { _ in copyCount += 1; return true },
                                                          onClose: { closeCount += 1 })
        defer { controller.close() }
        let window = try #require(controller.window)
        window.alphaValue = 0
        let hosting = try #require(window.contentView as? NSHostingView<AppLanguageEnvironment<ScreenshotEditorView>>)
        let editor = hosting.rootView.content
        if isLong {
            #expect(editor.model.append(image: image, direction: .vertical))
            editor.model.beginLongCapturePreview()
        }
        editor.model.add(ScreenshotAnnotation(kind: .mosaic, rect: CGRect(x: 0, y: 0, width: 30, height: 30)))
        editor.model.add(ScreenshotAnnotation(kind: .rectangle, rect: CGRect(x: 40, y: 40, width: 80, height: 30)))
        let text = ScreenshotAnnotation(kind: .text, rect: CGRect(x: 5, y: 5, width: 100, height: 40), text: "")
        editor.model.add(text)
        editor.model.beginTextDraft(id: text.id, text: "未完成文字", isNew: true)
        // Keep the model alive to verify committed text and final dimensions after closing.
        editor.onStash()
        let expectedData = editor.model.pngData()
        let screenshot = try #require(store.items.first)
        #expect(try store.screenshotData(id: screenshot.id) == expectedData)
        #expect(editor.model.annotations.contains { $0.kind == .text && $0.text == "未完成文字" })
        #expect(screenshot.screenshotMetadata?.source == source)
        #expect(!screenshot.hasEditableScreenshot)
        #expect(throws: CocoaError(.fileReadNoSuchFile)) { try store.screenshotEditData(id: screenshot.id) }
        #expect(screenshot.screenshotMetadata?.isLongScreenshot == isLong)
        let dimensions = try FileShelfStore.screenshotDimensions(try store.screenshotData(id: screenshot.id))
        #expect(screenshot.screenshotMetadata?.pixelWidth == dimensions.width)
        #expect(screenshot.screenshotMetadata?.pixelHeight == dimensions.height)
        #expect(copyCount == 0)
        #expect(closeCount == 1)
        #expect(!controller.stashImage())
        #expect(store.items.count == 1)
    }

    @Test(arguments: [false, true])
    func stashFailurePreservesEditorAndPinAndSuccessfulRetryCloses(pinned: Bool) throws {
        let defaultsName = "zisla-stash-settings-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: defaultsName))
        let settingsStore = FeatureSettingsStore(defaults: defaults)
        defer {
            settingsStore.flushPendingChanges()
            defaults.removePersistentDomain(forName: defaultsName)
        }
        let image = try makeImage()
        let pixels = try #require(image.cgImage(forProposedRect: nil, context: nil, hints: nil))
        var fails = true
        var closeCount = 0
        var copyCount = 0
        var stashedData: Data?
        let controller = ScreenshotEditorWindowController(image: image, screenImage: image, screenCGImage: pixels,
                                                          screen: nil, captureRect: CGRect(x: 0, y: 0, width: 160, height: 80), capturedApplication: nil,
                                                          settingsStore: settingsStore,
                                                          onStash: { data, _, _ in
                                                              if fails { throw TestStashError() }
                                                              stashedData = data
                                                          },
                                                          writeImageToPasteboard: { _ in copyCount += 1; return true },
                                                          onClose: { closeCount += 1 })
        defer { controller.close() }
        let window = try #require(controller.window)
        window.alphaValue = 0
        let hosting = try #require(window.contentView as? NSHostingView<AppLanguageEnvironment<ScreenshotEditorView>>)
        let model = hosting.rootView.content.model
        let annotation = ScreenshotAnnotation(kind: .rectangle, rect: CGRect(x: 30, y: 20, width: 60, height: 30))
        model.add(annotation)
        if pinned { controller.setPinned(true) }
        let expected = try #require(model.pngData())
        #expect(!controller.stashImage())
        #expect(closeCount == 0)
        #expect(copyCount == 0)
        #expect(model.annotations == [annotation])
        #expect(model.statusMessage == "真实 SQLite 错误")
        #expect(controller.isPinnedPresentation == pinned)
        #expect(window.contentView != nil)
        fails = false
        #expect(controller.stashImage())
        #expect(stashedData == expected)
        #expect(closeCount == 1)
        #expect(copyCount == 0)
    }

    @Test
    func storedSettingsWithoutAnEditableStashPreferenceUseTheDefault() throws {
        let settings = try JSONDecoder().decode(FeatureSettings.self, from: Data("{}".utf8))
        #expect(settings.screenshotEditableStashEnabled)
    }

    @Test(arguments: [false, true])
    func editableStashRestoresAnnotationsAndUpdatesTheSameItem(isLong: Bool) throws {
        let defaultsName = "zisla-stash-settings-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: defaultsName))
        let settings = FeatureSettingsStore(defaults: defaults)
        defer {
            settings.flushPendingChanges()
            defaults.removePersistentDomain(forName: defaultsName)
        }
        #expect(settings.settings.screenshotEditableStashEnabled)
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("zisla-editable-screenshot-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let storageURL = directory.appendingPathComponent("shelf.json")
        let store = FileShelfStore(storageURL: storageURL)
        let image = try makeImage()
        let screenImage = NSImage(size: CGSize(width: 320, height: 160), flipped: false) { rect in
            NSColor.systemPink.setFill()
            rect.fill()
            return true
        }
        let pixels = try #require(screenImage.cgImage(forProposedRect: nil, context: nil, hints: nil))
        let source = ScreenshotSourceSnapshot(applicationName: "Synthetic Capture", bundleIdentifier: "test.capture",
                                              processIdentifier: 456, capturedAt: Date(timeIntervalSince1970: 42))
        let originRect = CGRect(origin: CGPoint(x: 20, y: 30), size: image.size)
        func makeCapture(in target: FileShelfStore) -> ScreenshotEditorWindowController {
            ScreenshotEditorWindowController(
                image: image, screenImage: screenImage, screenCGImage: pixels, screen: nil, captureRect: originRect,
                capturedApplication: nil, settingsStore: settings, sourceSnapshot: source,
                onStash: { png, metadata, editData in
                    try target.stashScreenshot(png: png, metadata: metadata, editData: editData)
                },
                onClose: {}
            )
        }
        let capture = makeCapture(in: store)
        defer { capture.close() }
        let model = try editorView(for: capture).model
        if isLong { model.completeLongCapturePreview() }
        let arrow = ScreenshotAnnotation(kind: .arrow, points: [CGPoint(x: 80, y: 23), CGPoint(x: 125, y: 37)],
                                         color: .white, arrowStyle: .tapered, rotation: 0.15)
        let text = ScreenshotAnnotation(kind: .text, points: [CGPoint(x: 70, y: 40)],
                                        rect: CGRect(x: 70, y: 40, width: 82, height: 35), fontSize: 15)
        let mask = ScreenshotAnnotation(kind: .mosaic, rect: CGRect(x: 5, y: 5, width: 60, height: 45),
                                        obscureEffect: .pixelate, obscureStrength: 12)
        model.add(arrow)
        model.add(text)
        model.beginTextDraft(id: text.id, text: "Kept editable", isNew: true)
        model.updatePendingAnnotationDraft(mask)
        model.setCornerRadius(3)
        model.addNumber(at: CGPoint(x: 30, y: 65))
        let number = try #require(model.annotations.first { $0.kind == .number })
        model.remove(id: number.id)
        #expect(capture.stashImage())
        let first = try #require(store.items.first)
        let metadata = try #require(first.screenshotMetadata)
        #expect(first.hasEditableScreenshot)
        #expect(metadata.captureRect == originRect)
        #expect(metadata.source == source)
        #expect(metadata.isLongScreenshot == isLong)
        let before = try store.screenshotData(id: first.id)
        let original = try #require(ScreenshotEditorModel(image: image).pngData(requireCompleteRendering: true))
        let base = try #require(NSBitmapImageRep(data: original))
        let flattened = try #require(NSBitmapImageRep(data: before))
        #expect(flattened.colorAt(x: 22, y: 20) != base.colorAt(x: 22, y: 20))
        let beforeEditData = try store.screenshotEditData(id: first.id)
        let expectedAnnotations = model.annotations
        #expect(expectedAnnotations.map(\.kind) == [.arrow, .text, .mosaic])

        let reopenedStore = FileShelfStore(storageURL: storageURL)
        let originalAddedAt = try #require(reopenedStore.items.first?.addedAt)
        #expect(reopenedStore.add(payloads: [.text("Keep the original order")]) == 1)
        let colorPasteboard = NSPasteboard(name: .init(UUID().uuidString))
        defer { colorPasteboard.releaseGlobally() }
        #expect(ClipboardHistoryPasteboard.write(.text("previous content"), to: colorPasteboard))
        var copied: [Data] = []
        var closeCount = 0
        var copyNotifications = 0
        var pasteboardAvailable = false
        var shelfAvailable = true
        func reopen() throws -> ScreenshotEditorWindowController {
            try ScreenshotEditorWindowController(
                editData: reopenedStore.screenshotEditData(id: first.id), metadata: metadata, settingsStore: settings,
                onStash: { png, metadata, editData in
                    guard shelfAvailable else { throw TestStashError() }
                    try reopenedStore.stashScreenshot(png: png, metadata: metadata, editData: editData, replacing: first.id)
                },
                writeImageToPasteboard: { data in
                    guard pasteboardAvailable else { return false }
                    copied.append(data)
                    return true
                },
                writeColorToPasteboard: { hex in
                    pasteboardAvailable && ClipboardHistoryPasteboard.write(.text(hex), to: colorPasteboard)
                },
                onCopyFeedback: { copyNotifications += 1 },
                onClose: { closeCount += 1 }
            )
        }

        let cancelled = try reopen()
        let cancelledModel = try editorView(for: cancelled).model
        #expect(cancelledModel.annotations == expectedAnnotations)
        cancelledModel.remove(id: mask.id)
        let cancelWindow = try #require(cancelled.window as? ScreenshotEditorWindow)
        cancelWindow.onCancelEditing?()
        #expect(closeCount == 1)
        #expect(try reopenedStore.screenshotData(id: first.id) == before)
        #expect(try reopenedStore.screenshotEditData(id: first.id) == beforeEditData)

        let resumed = try reopen()
        defer { resumed.close() }
        let editor = try editorView(for: resumed)
        #expect(editor.mode == .stashedScreenshot)
        #expect(editor.overlayConfiguration == nil)
        #expect(editor.model.image.size == image.size)
        #expect(editor.model.hasLongCaptureResult == isLong)
        #expect(editor.model.cornerRadius == 3)
        #expect(editor.model.numberAnnotation(at: .zero).number == 2)
        let reopenedOriginal = try #require(ScreenshotEditorModel(image: editor.model.image).pngData(requireCompleteRendering: true))
        let reopenedBase = try #require(NSBitmapImageRep(data: reopenedOriginal))
        #expect(reopenedBase.colorAt(x: 22, y: 20) == base.colorAt(x: 22, y: 20))
        let originalFilter = editor.model.renderingDependencies.makeFilter
        editor.model.renderingDependencies.makeFilter = { _ in nil }
        editor.onCopy()
        editor.onSave()
        #expect(copied.isEmpty)
        #expect(copyNotifications == 0)
        #expect(closeCount == 1)
        #expect(try reopenedStore.screenshotData(id: first.id) == before)
        #expect(try reopenedStore.screenshotEditData(id: first.id) == beforeEditData)
        editor.model.renderingDependencies.makeFilter = originalFilter
        var revisedText = try #require(editor.model.annotations.first { $0.id == text.id })
        revisedText.text = "Revised"
        editor.model.update(revisedText)
        let sampledColor = NSColor(deviceRed: 0.2, green: 0.4, blue: 0.6, alpha: 1)
        editor.onCopy()
        editor.onSampledColor(sampledColor)
        #expect(copied.isEmpty)
        #expect(colorPasteboard.string(forType: .string) == "previous content")
        #expect(copyNotifications == 0)
        #expect(editor.model.statusMessage == AppLocalization.text("粘贴板写入失败"))

        pasteboardAvailable = true
        editor.onCopy()
        #expect(copyNotifications == 1)
        #expect(closeCount == 1)
        let revised = try #require(editor.model.pngData(requireCompleteRendering: true))
        #expect(copied == [revised])
        editor.onSampledColor(sampledColor)
        #expect(colorPasteboard.string(forType: .string) == "#336699")
        #expect(copyNotifications == 2)
        #expect(editor.model.statusMessage == nil)
        let window = try #require(resumed.window as? ScreenshotEditorWindow)
        shelfAvailable = false
        window.onSave?()
        #expect(editor.model.statusMessage == "真实 SQLite 错误")
        #expect(try reopenedStore.screenshotData(id: first.id) == before)
        #expect(closeCount == 1)
        shelfAvailable = true
        window.onSave?()
        #expect(editor.model.statusMessage == AppLocalization.text("已保存到 %@", AppLocalization.text("中转站")))
        #expect(closeCount == 1)
        #expect(window.contentView != nil)
        #expect(try reopenedStore.screenshotData(id: first.id) == revised)
        revisedText.text = "Revised again"
        editor.model.update(revisedText)
        editor.onSave()
        #expect(closeCount == 1)
        let revisedAgain = try #require(editor.model.pngData(requireCompleteRendering: true))
        let saved = FileShelfStore(storageURL: storageURL)
        #expect(saved.items.map(\.id) == reopenedStore.items.map(\.id))
        #expect(saved.items.first?.id == first.id)
        #expect(saved.items.first?.addedAt == originalAddedAt)
        #expect(saved.items.first?.screenshotMetadata == metadata)
        let after = try saved.screenshotData(id: first.id)
        #expect(after == revisedAgain)
        #expect(after != before)
        #expect(try Data(contentsOf: saved.screenshotFileURL(id: first.id)) == after)
        let afterEditData = try saved.screenshotEditData(id: first.id)
        let updatedState = try ScreenshotEditorModel(editData: afterEditData, isLongScreenshot: isLong)
        #expect(updatedState.annotations == [arrow, revisedText, mask])
        #expect(throws: (any Error).self) { try ScreenshotEditorModel(editData: Data([0]), isLongScreenshot: isLong) }

        let destination = directory.appendingPathComponent("export.png")
        try ScreenshotImageExport.writePNG(after, to: destination)
        #expect(try Data(contentsOf: destination) == revisedAgain)
        resumed.close()
        #expect(closeCount == 2)
        editor.onSampledColor(.white)
        #expect(colorPasteboard.string(forType: .string) == "#336699")
        #expect(copyNotifications == 2)

        settings.settings.screenshotEditableStashEnabled = false
        settings.flushPendingChanges()
        #expect(!FeatureSettingsStore(defaults: defaults).settings.screenshotEditableStashEnabled)
        let pngOnlyCapture = makeCapture(in: saved)
        defer { pngOnlyCapture.close() }
        #expect(pngOnlyCapture.stashImage())
        let pngOnly = try #require(saved.items.last)
        #expect(!pngOnly.hasEditableScreenshot)
        #expect(try saved.screenshotData(id: pngOnly.id) == original)
        #expect(throws: CocoaError(.fileReadNoSuchFile)) { try saved.screenshotEditData(id: pngOnly.id) }
        #expect(try saved.screenshotEditData(id: first.id) == afterEditData)
    }

    @Test
    func screenshotCardsSpanTwoColumnsWithoutChangingRegularCards() throws {
        let metadata = ShelfScreenshotMetadata(source: ScreenshotSourceSnapshot(applicationName: nil,
                                                                                bundleIdentifier: nil, processIdentifier: nil), isLongScreenshot: false,
                                               initialCaptureRect: .zero, captureRect: .zero, screenFrame: nil, displayIdentifier: nil,
                                               pixelWidth: 320, pixelHeight: 160)
        let item = FileShelfItem(id: UUID(), url: URL(fileURLWithPath: "/nonexistent.png"),
                                 addedAt: Date(), bookmarkData: Data(), screenshotMetadata: metadata)
        let host = NSHostingView(rootView: ShelfItemView(item: item, onOpen: {}, onCopy: {},
                                                         onSave: {}, onSendToQuickNote: {}, onRemove: { _ in }))
        #expect(host.fittingSize == CGSize(width: 140, height: 84))
        let frames = ShelfGridLayout.frames(columnSpans: [1, 2, 1, 2], width: 288)
        #expect(frames.map(\.width) == [66, 140, 66, 140])
        #expect(frames.map(\.minY) == [0, 0, 0, 92])
        #expect(frames[0].maxX + 8 == frames[1].minX)
        #expect(frames[1].maxX + 8 == frames[2].minX)
    }

    @Test
    func editableScreenshotCardPlacesContinueEditingRightAlignedOnTitleRow() async throws {
        let releaseAccessibility = EnhancedAccessibilityTestScope.acquire()
        defer { releaseAccessibility() }
        let metadata = ShelfScreenshotMetadata(
            source: ScreenshotSourceSnapshot(applicationName: nil, bundleIdentifier: nil, processIdentifier: nil),
            isLongScreenshot: false,
            initialCaptureRect: .zero,
            captureRect: .zero,
            screenFrame: nil,
            displayIdentifier: nil,
            pixelWidth: 320,
            pixelHeight: 160
        )
        let item = FileShelfItem(
            id: UUID(),
            url: URL(fileURLWithPath: "/nonexistent.png"),
            addedAt: Date(),
            bookmarkData: Data(),
            screenshotMetadata: metadata,
            hasEditableScreenshot: true
        )
        var editCount = 0
        let host = NSHostingView(rootView: ShelfItemView(
            item: item,
            onOpen: {},
            onCopy: {},
            onSave: {},
            onEdit: { editCount += 1 },
            onSendToQuickNote: {},
            onRemove: { _ in }
        ))
        let size = CGSize(width: 140, height: 84)
        #expect(host.fittingSize == size)
        let window = NSWindow(
            contentRect: CGRect(origin: .zero, size: size),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        window.alphaValue = 0
        window.contentView = host
        defer { window.close() }
        for _ in 0..<3 {
            host.layoutSubtreeIfNeeded()
            await withCheckedContinuation { continuation in DispatchQueue.main.async { continuation.resume() } }
        }
        let thumbnail = try #require(findSubview(FileShelfDraggingView.self, in: host))
        let thumbnailFrame = thumbnail.convert(thumbnail.bounds, to: host)
        #expect(abs(thumbnailFrame.height - 48) <= 0.5)

        let objects = accessibilityObjects(in: host)
        let titleLabel = AppLocalization.text("截图")
        let editLabel = AppLocalization.text("继续编辑")
        let titleElement = try #require(objects.first { accessibilityText($0) == titleLabel } as? any NSAccessibilityElementProtocol)
        let editElement = try #require(objects.first {
            (accessibilityValue($0, "accessibilityRole") as? String) == NSAccessibility.Role.button.rawValue
                && accessibilityText($0) == editLabel
        })
        let editFrameElement = try #require(editElement as? any NSAccessibilityElementProtocol)
        let titleFrame = window.convertFromScreen(titleElement.accessibilityFrame())
        let editFrame = window.convertFromScreen(editFrameElement.accessibilityFrame())
        #expect(abs(editFrame.midY - titleFrame.midY) <= 2)
        #expect(editFrame.minX >= titleFrame.maxX - 0.5)
        #expect(abs((size.width - 8) - editFrame.maxX) <= 2)
        #expect(editFrame.minY >= 6 && editFrame.maxY <= size.height - 6)
        #expect(editElement.perform(NSSelectorFromString("accessibilityPerformPress")) != nil)
        #expect(editCount == 1)
    }

    @Test(arguments: [ScreenshotEditorMode.stashedScreenshot, .localImage], [CGFloat(780), 1_200])
    func standaloneToolbarOmitsDragHandleAndSpansFullWidth(mode: ScreenshotEditorMode, width: CGFloat) async throws {
        let releaseAccessibility = EnhancedAccessibilityTestScope.acquire()
        defer { releaseAccessibility() }
        let defaultsName = "zisla-standalone-toolbar-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: defaultsName))
        let settings = FeatureSettingsStore(defaults: defaults)
        defer {
            settings.flushPendingChanges()
            defaults.removePersistentDomain(forName: defaultsName)
        }

        let withHandle = ScreenshotToolbarLayout.contentWidth(forControlCount: 14, includesDragHandle: true)
        let withoutHandle = ScreenshotToolbarLayout.contentWidth(forControlCount: 14, includesDragHandle: false)
        #expect(withHandle - withoutHandle == ScreenshotToolbarLayout.dragHandleWidth + ScreenshotToolbarLayout.spacing)
        let withStatus = ScreenshotToolbarLayout.contentWidth(
            forControlCount: 14,
            statusMessage: "Saved",
            includesDragHandle: false
        )
        #expect(withStatus == withoutHandle + ScreenshotToolbarLayout.statusWidth(for: "Saved") + ScreenshotToolbarLayout.spacing)

        let size = CGSize(width: width, height: 540)
        let model = ScreenshotEditorModel(image: try makeImage())
        let editor = ScreenshotEditorView(
            model: model,
            selectionState: ScreenshotAnnotationSelectionState(),
            settingsStore: settings,
            mode: mode,
            onClose: {},
            onCopy: {},
            onPinToggle: { _ in },
            onLongCapture: {}
        )
        let host = NSHostingView(rootView: editor.frame(width: size.width, height: size.height))
        let window = NSWindow(
            contentRect: CGRect(origin: .zero, size: size),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        window.alphaValue = 0
        window.contentView = host
        defer { window.close() }
        for _ in 0..<3 {
            host.layoutSubtreeIfNeeded()
            await withCheckedContinuation { continuation in DispatchQueue.main.async { continuation.resume() } }
        }

        #expect(findSubview(ScreenshotToolbarDragHandleView.self, in: host) == nil)
        let scrollView = try #require(findSubview(NSScrollView.self, in: host))
        let scrollFrame = scrollView.convert(scrollView.bounds, to: nil)
        #expect(abs(scrollFrame.minX) <= 0.5)
        #expect(abs(scrollFrame.width - width) <= 0.5)
        #expect(abs(scrollFrame.minY) <= 0.5)
        #expect(abs(scrollFrame.height - ScreenshotToolbarLayout.height) <= 0.5)

        let toolbarRoles: Set<String> = ["AXButton", "AXMenuButton", "AXPopUpButton"]
        let toolbarButtons = accessibilityObjects(in: host).compactMap { object -> (NSObject, CGRect)? in
            guard let role = accessibilityValue(object, "accessibilityRole") as? String,
                  toolbarRoles.contains(role),
                  let element = object as? any NSAccessibilityElementProtocol else { return nil }
            let frame = window.convertFromScreen(element.accessibilityFrame())
            let inToolbarBand = frame.minY >= scrollFrame.minY - 1 && frame.maxY <= scrollFrame.maxY + 1
            return frame.width > 0 && inToolbarBand ? (object, frame) : nil
        }
        #expect(toolbarButtons.count == editor.toolbarControlCount)
        let hasEyedropper = toolbarButtons.contains { accessibilityText($0.0) == AppLocalization.text("取色") }
        #expect(hasEyedropper == (mode == .stashedScreenshot))
        let leftmost = try #require(toolbarButtons.min { $0.1.minX < $1.1.minX })
        #expect(abs(leftmost.1.minX - ScreenshotToolbarLayout.horizontalPadding) <= 2)
        let rightmost = try #require(toolbarButtons.max { $0.1.maxX < $1.1.maxX })
        let expectedWidth = ScreenshotToolbarLayout.contentWidth(
            forControlCount: editor.toolbarControlCount,
            includesDragHandle: false
        )
        let expectedRightEdge = (width >= expectedWidth + ScreenshotToolbarLayout.spacing ? width : expectedWidth)
            - ScreenshotToolbarLayout.horizontalPadding
        #expect(abs(expectedRightEdge - rightmost.1.maxX) <= 2)
    }

    @Test
    func screenshotNativeContextMenuPreviewsCopiesSavesAndDeletesOnlyThisObject() throws {
        var actions: [String] = []
        let view = FileShelfDraggingView(frame: CGRect(x: 0, y: 0, width: 124, height: 48))
        view.payload = .file(URL(fileURLWithPath: "/synthetic-screenshot.png"))
        view.onOpen = { actions.append("preview") }
        view.onCopy = { actions.append("copy") }
        view.onSave = { actions.append("save") }
        view.onRemove = { actions.append("delete") }
        let event = try #require(NSEvent.mouseEvent(with: .rightMouseDown, location: .zero, modifierFlags: [],
                                                    timestamp: 0, windowNumber: 0, context: nil, eventNumber: 0, clickCount: 1, pressure: 1))
        let menu = try #require(view.menu(for: event))
        #expect(menu.items.filter { !$0.isSeparatorItem }.map(\.title) ==
            ["预览", "复制", "保存", "移除"].map { AppLocalization.text($0) })
        for item in menu.items where !item.isSeparatorItem {
            let action = try #require(item.action)
            #expect(NSApp.sendAction(action, to: item.target, from: item))
        }
        #expect(actions == ["preview", "copy", "save", "delete"])
    }

    @Test(arguments: AppLanguage.allCases)
    func stagingLabelsFollowExistingLocalization(language: AppLanguage) throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let tableURL = root.appendingPathComponent("Resources/Localization/\(language.rawValue).lproj/Localizable.strings")
        let table = try #require(NSDictionary(contentsOf: tableURL) as? [String: String])
        for key in ["暂存", "暂存截图", "预览", "无法打开截图数据库", "继续编辑", "允许继续编辑暂存截图",
                    "开启后，原图和标注保存在本机。删除暂存截图会一并删除。"] {
            let translation = try #require(table[key], "\(language.rawValue) 缺少「\(key)」")
            #expect(!translation.isEmpty)
            #expect(AppLocalization.string(key, language: language) == translation)
            if language != .simplifiedChinese { #expect(translation != key) }
        }
    }

    @Test
    func categoryCountsAndMetadataSearchKeepScreenshotsSeparateFromOrdinaryImagesAndNotes() {
        let metadata = ShelfScreenshotMetadata(source: ScreenshotSourceSnapshot(applicationName: "Original App",
                                                                                bundleIdentifier: "test.original", processIdentifier: 654, capturedAt: Date(timeIntervalSince1970: 42)),
                                               isLongScreenshot: false, initialCaptureRect: .zero, captureRect: .zero,
                                               screenFrame: nil, displayIdentifier: nil, pixelWidth: 320, pixelHeight: 160)
        let screenshot = FileShelfItem(id: UUID(), url: URL(fileURLWithPath: "/missing-cache.png"),
                                       addedAt: Date(), bookmarkData: Data(), screenshotMetadata: metadata)
        let text = FileShelfItem(id: UUID(), url: URL(fileURLWithPath: "/text.txt"),
                                 addedAt: Date(), bookmarkData: Data(), text: "ordinary")
        let note = FileShelfItem(id: UUID(), url: URL(fileURLWithPath: "/note.txt"),
                                 addedAt: Date(), bookmarkData: Data(), text: "note", noteLocation: .desktop(displayID: "test", displayName: "Test"))
        let items = [text, screenshot, note]
        #expect(FileShelfCategory.fileShelfCases.contains(.screenshot))
        #expect(!FileShelfCategory.clipboardCases.contains(.screenshot))
        #expect(!FileShelfCategory.clipboardCases.contains(.note))
        #expect(ShelfModuleView.categoryCount(for: .screenshot, in: items) == 1)
        #expect(ShelfModuleView.categoryCount(for: .all, in: items) == 3)
        #expect(ShelfModuleView.categoryCount(for: .image, in: items) == 0)
        #expect(ShelfModuleView.categoryCount(for: .note, in: items) == 1)
        #expect(ShelfModuleView.filteredItems(in: items, category: .screenshot, searchText: "") == [screenshot])
        #expect(ShelfModuleView.filteredItems(in: items, category: .all, searchText: "") == items)
        for query in ["ORIGINAL APP", "test.original", "654", "1970-01-01", "320×160"] {
            #expect(ShelfModuleView.filteredItems(in: items, category: .all, searchText: query) == [screenshot])
        }
        #expect(ShelfModuleView.filteredItems(in: items, category: .screenshot, searchText: "ordinary").isEmpty)
    }

    @Test
    func exportWritesTheDatabasePNGWithoutDependingOnCachedFile() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("zisla-stash-export-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let png = try #require(ScreenshotEditorModel(image: makeImage()).pngData())
        let store = FileShelfStore(storageURL: directory.appendingPathComponent("shelf.json"))
        let item = try store.stashScreenshot(png: png, metadata: ShelfScreenshotMetadata(
            source: ScreenshotSourceSnapshot(applicationName: nil, bundleIdentifier: nil, processIdentifier: nil),
            isLongScreenshot: false, initialCaptureRect: .zero, captureRect: .zero, screenFrame: nil,
            displayIdentifier: nil, pixelWidth: 320, pixelHeight: 160
        ))
        try FileManager.default.removeItem(at: item.url)
        let destination = directory.appendingPathComponent("chosen.png")
        try ScreenshotImageExport.writePNG(store.screenshotData(id: item.id), to: destination)
        #expect(try Data(contentsOf: destination) == png)
        #expect(store.items.count == 1)
        #expect(throws: (any Error).self) {
            try ScreenshotImageExport.writePNG(png, to: directory.appendingPathComponent("missing/chosen.png"))
        }
    }

    private func makeImage() throws -> NSImage {
        let bitmap = try #require(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 320, pixelsHigh: 160,
                                                   bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                                   colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
        for y in 0..<160 {
            for x in 0..<320 { bitmap.setColor(NSColor(calibratedRed: CGFloat(x) / 320, green: CGFloat(y) / 160, blue: 0.3, alpha: 1), atX: x, y: y) }
        }
        let image = NSImage(size: CGSize(width: 160, height: 80))
        image.addRepresentation(bitmap)
        return image
    }

    private func editorView(for controller: ScreenshotEditorWindowController) throws -> ScreenshotEditorView {
        let window = try #require(controller.window)
        window.alphaValue = 0
        let host = try #require(window.contentView as? NSHostingView<AppLanguageEnvironment<ScreenshotEditorView>>)
        return host.rootView.content
    }

    private func findSubview<T: NSView>(_ type: T.Type, in view: NSView) -> T? {
        if let match = view as? T { return match }
        for subview in view.subviews {
            if let match = findSubview(type, in: subview) { return match }
        }
        return nil
    }

    private func accessibilityObjects(in root: NSObject) -> [NSObject] {
        [root] + (accessibilityValue(root, "accessibilityChildren") as? [NSObject] ?? []).flatMap(accessibilityObjects(in:))
    }

    private func accessibilityValue(_ object: NSObject, _ selectorName: String) -> Any? {
        let selector = NSSelectorFromString(selectorName)
        guard object.responds(to: selector) else { return nil }
        return object.value(forKey: selectorName)
    }

    private func accessibilityText(_ object: NSObject) -> String? {
        for key in ["accessibilityTitle", "accessibilityLabel", "accessibilityValue"] {
            if let text = accessibilityValue(object, key) as? String, !text.isEmpty { return text }
        }
        return nil
    }
}

private struct TestStashError: LocalizedError {
    var errorDescription: String? { "真实 SQLite 错误" }
}
