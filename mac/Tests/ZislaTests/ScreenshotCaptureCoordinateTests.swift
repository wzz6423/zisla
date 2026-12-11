import AppKit
import SwiftUI
import Testing
import Vision
import ZislaCore

@testable import Zisla

@MainActor
@Suite("Screenshot capture coordinates")
struct ScreenshotCaptureCoordinateTests {
    @Test
    func snapTargetsUseDisplayLocalTopLeftCoordinates() {
        let displayBounds = CGRect(x: 1_440, y: -900, width: 1_920, height: 1_080)
        let windowBounds = CGRect(x: 1_500, y: -840, width: 500, height: 400)

        #expect(ScreenshotSnapTargetGeometry.localRect(
            windowBounds,
            in: displayBounds
        ) == CGRect(x: 60, y: 60, width: 500, height: 400))
    }

    @Test
    func snapTargetsKeepNegativeDisplayOriginsInLocalCoordinates() {
        let displayBounds = CGRect(x: -1_920, y: -1_080, width: 1_920, height: 1_080)
        let windowBounds = CGRect(x: -1_800, y: -980, width: 500, height: 400)

        #expect(ScreenshotSnapTargetGeometry.localRect(
            windowBounds,
            in: displayBounds
        ) == CGRect(x: 120, y: 100, width: 500, height: 400))
    }

    @Test
    func snapTargetsPreferTheFrontmostContainingWindow() {
        let front = CGRect(x: 80, y: 60, width: 160, height: 120)
        let back = CGRect(x: 20, y: 20, width: 300, height: 240)

        #expect(ScreenshotSnapTargetGeometry.target(
            at: CGPoint(x: 120, y: 100),
            in: [front, back]
        ) == front)
        #expect(ScreenshotSnapTargetGeometry.target(
            at: CGPoint(x: 120, y: 100),
            in: [back, front]
        ) == back)
    }

    @Test
    func accessibilityComponentsUseGlobalDisplayCoordinatesAndWinOverWindows() {
        let displayBounds = CGRect(x: 1_512, y: 0, width: 1_920, height: 1_080)
        let localPoint = CGPoint(x: 120, y: 80)
        let component = CGRect(x: 100, y: 60, width: 80, height: 40)
        let window = CGRect(x: 40, y: 20, width: 400, height: 300)

        #expect(ScreenshotSnapTargetGeometry.globalPoint(
            localPoint,
            in: displayBounds
        ) == CGPoint(x: 1_632, y: 80))
        #expect(ScreenshotSnapTargetGeometry.target(
            at: localPoint,
            component: component,
            in: [window]
        ) == component)
    }

    @Test
    func snapTargetProcessKeepsTheLastExternalApplicationAfterZislaIsActivated() {
        let zislaProcess: pid_t = 101
        let firstApplication: pid_t = 202
        let nextApplication: pid_t = 303
        var tracker = ScreenshotSnapTargetProcessTracker()

        let firstTarget = tracker.target(
            frontmost: firstApplication,
            currentProcess: zislaProcess
        )
        #expect(firstTarget == firstApplication)

        let secondTarget = tracker.target(
            frontmost: zislaProcess,
            currentProcess: zislaProcess
        )
        let thirdTarget = tracker.target(
            frontmost: zislaProcess,
            currentProcess: zislaProcess
        )
        #expect(secondTarget == firstApplication)
        #expect(thirdTarget == firstApplication)

        let changedTarget = tracker.target(
            frontmost: nextApplication,
            currentProcess: zislaProcess
        )
        #expect(changedTarget == nextApplication)
    }

    @Test
    func topLeftSelectionCropsTheSameImageRegion() throws {
        let source = try #require(makeCoordinateImage(width: 8, height: 8))
        let selection = CGRect(x: 1, y: 1, width: 4, height: 2)
        let cropped = try #require(ScreenshotCaptureService.image(
            from: source,
            cropInScreenPoints: selection,
            screenSize: CGSize(width: 8, height: 8)
        ))
        let actual = try #require(cropped.cgImage(forProposedRect: nil, context: nil, hints: nil))
        let expected = try #require(source.cropping(to: selection))

        #expect(rgbaPixels(in: actual) == rgbaPixels(in: expected))
    }

    @Test
    func longCaptureRangeConvertsTopLeftSelectionToAppKitScreenFrame() {
        let screenFrame = CGRect(x: 1_440, y: -900, width: 1_920, height: 1_080)
        let selection = CGRect(x: 120, y: 80, width: 500, height: 400)

        #expect(ScreenshotLongCaptureRangeGeometry.windowFrame(
            selection: selection,
            screenFrame: screenFrame
        ) == CGRect(x: 1_560, y: -300, width: 500, height: 400))
    }

    @Test
    func screenBackedPanelsUseLocalContentCoordinates() throws {
        let screenFrame = CGRect(x: 1_512, y: -98, width: 1_920, height: 1_080)
        let localContentRect = ScreenshotWindowGeometry.localContentRect(
            for: screenFrame,
            on: screenFrame
        )

        #expect(localContentRect == CGRect(origin: .zero, size: screenFrame.size))
        #expect(ScreenshotWindowGeometry.localContentRect(
            for: CGRect(x: 1_632, y: 202, width: 220, height: 400),
            on: screenFrame
        ) == CGRect(x: 120, y: 300, width: 220, height: 400))

        guard let screen = NSScreen.screens.first(where: { $0.frame.minX != 0 || $0.frame.minY != 0 }) else {
            return
        }
        let panel = NSPanel(
            contentRect: ScreenshotWindowGeometry.localContentRect(
                for: screen.frame,
                on: screen.frame
            ),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false,
            screen: screen
        )
        #expect(panel.frame == screen.frame)
        panel.close()
    }

    @Test
    func longCaptureMaskCoversEveryAreaOutsideTheSelection() {
        let screenSize = CGSize(width: 1_512, height: 982)
        let selection = CGRect(x: 420, y: 80, width: 720, height: 760)
        let masks = ScreenshotLongCaptureRangeGeometry.outsideRects(
            selection: selection,
            screenSize: screenSize
        )

        #expect(masks.count == 4)
        #expect(masks.allSatisfy { $0.width >= 0 && $0.height >= 0 })
        #expect(masks.allSatisfy { !$0.intersects(selection) })
        #expect(masks.contains { $0.contains(CGPoint(x: 8, y: 8)) })
        #expect(masks.contains { $0.contains(CGPoint(x: 1_500, y: 8)) })
        #expect(masks.contains { $0.contains(CGPoint(x: 8, y: 970)) })
        #expect(masks.contains { $0.contains(CGPoint(x: 1_500, y: 970)) })
    }

    @Test
    func longCapturePreviewUsesTheSideWithMoreSpace() {
        let available = CGRect(x: 0, y: 120, width: 1_512, height: 820)
        let imageSize = CGSize(width: 800, height: 1_600)
        let leftPlacement = ScreenshotLongCapturePreviewGeometry.frame(
            selectionFrame: CGRect(x: 620, y: 200, width: 800, height: 600),
            availableFrame: available,
            imageSize: imageSize
        )
        let rightPlacement = ScreenshotLongCapturePreviewGeometry.frame(
            selectionFrame: CGRect(x: 100, y: 200, width: 800, height: 600),
            availableFrame: available,
            imageSize: imageSize
        )

        #expect(leftPlacement.maxX < 620)
        #expect(rightPlacement.minX > 900)
    }

    @Test
    func longCapturePreviewGrowsWithTheImageAndThenFitsTheAvailableHeight() {
        let selection = CGRect(x: 100, y: 200, width: 800, height: 600)
        let available = CGRect(x: 0, y: 120, width: 1_512, height: 820)
        let short = ScreenshotLongCapturePreviewGeometry.frame(
            selectionFrame: selection,
            availableFrame: available,
            imageSize: CGSize(width: 800, height: 400)
        )
        let medium = ScreenshotLongCapturePreviewGeometry.frame(
            selectionFrame: selection,
            availableFrame: available,
            imageSize: CGSize(width: 800, height: 1_600)
        )
        let long = ScreenshotLongCapturePreviewGeometry.frame(
            selectionFrame: selection,
            availableFrame: available,
            imageSize: CGSize(width: 800, height: 8_000)
        )

        #expect(short.height < medium.height)
        #expect(medium.height < long.height)
        #expect(long.height == available.height)
    }

    private func makeCoordinateImage(
        width: Int,
        height: Int,
        red: UInt8? = nil,
        green: UInt8? = nil,
        blue: UInt8? = nil
    ) -> CGImage? {
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        for y in 0..<height {
            for x in 0..<width {
                let offset = (y * width + x) * 4
                pixels[offset] = red ?? UInt8(y * 24)
                pixels[offset + 1] = green ?? UInt8(x * 24)
                pixels[offset + 2] = blue ?? 0
                pixels[offset + 3] = 255
            }
        }
        guard let provider = CGDataProvider(data: Data(pixels) as CFData) else { return nil }
        return CGImage(
            width: width,
            height: height,
            bitsPerComponent: 8,
            bitsPerPixel: 32,
            bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.last.rawValue),
            provider: provider,
            decode: nil,
            shouldInterpolate: false,
            intent: .defaultIntent
        )
    }

    private func rgbaPixels(in image: CGImage) -> [UInt8]? {
        let bytesPerRow = image.width * 4
        var pixels = [UInt8](repeating: 0, count: bytesPerRow * image.height)
        guard let context = CGContext(
            data: &pixels,
            width: image.width,
            height: image.height,
            bitsPerComponent: 8,
            bytesPerRow: bytesPerRow,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        return pixels
    }

    @Test
    func recognitionRequestUsesValidLanguages() throws {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        let supportedLanguages = try request.supportedRecognitionLanguages()
        let proposedLanguages = ["zh-Hans", "en-US"]
        let validLanguages = proposedLanguages.filter { supportedLanguages.contains($0) }
        #expect(!validLanguages.isEmpty, "至少有一种语言被支持")
    }

    @Test
    func tableFormatterGroupsFragmentsByRow() {
        let fragments = [
            ScreenshotRecognizedFragment(text: "A1", boundingBox: CGRect(x: 0, y: 0.8, width: 0.1, height: 0.1)),
            ScreenshotRecognizedFragment(text: "B1", boundingBox: CGRect(x: 0.5, y: 0.8, width: 0.1, height: 0.1)),
            ScreenshotRecognizedFragment(text: "A2", boundingBox: CGRect(x: 0, y: 0.5, width: 0.1, height: 0.1)),
            ScreenshotRecognizedFragment(text: "B2", boundingBox: CGRect(x: 0.5, y: 0.5, width: 0.1, height: 0.1)),
        ]
        let result = ScreenshotRecognitionFormatter.tableText(from: fragments)
        let lines = result.split(separator: "\n")
        #expect(lines.count == 2)
        #expect(lines[0].contains("A1") && lines[0].contains("B1"))
        #expect(lines[1].contains("A2") && lines[1].contains("B2"))
    }

    @Test
    func pixelSamplerUsesScreenCoordinatesAndFormatsHex() throws {
        let image = try #require(makeCoordinateImage(width: 8, height: 8))
        let color = try #require(ScreenshotCaptureService.pixelColor(
            at: CGPoint(x: 2, y: 3),
            in: image,
            screenSize: CGSize(width: 8, height: 8)
        ))

        #expect(abs(color.red - 72.0 / 255.0) < 0.001)
        #expect(abs(color.green - 48.0 / 255.0) < 0.001)
        #expect(color.hex == "#483000")
    }

    @Test
    func capturedFramesAreDetachedAndDiagnosticsRetainFrameMetadata() throws {
        let source = try #require(makeCoordinateImage(width: 8, height: 8))
        let detached = try #require(ScreenshotCaptureService.detachedImage(from: source))
        let diagnostics = ScreenshotCaptureService.frameDiagnostics(
            for: source,
            api: "test"
        )

        #expect(detached !== source)
        #expect(detached.width == source.width)
        #expect(detached.height == source.height)
        #expect(diagnostics.api == "test")
        #expect(diagnostics.width == source.width)
        #expect(diagnostics.height == source.height)
        #expect(diagnostics.bytesPerRow == source.bytesPerRow)
        #expect(diagnostics.sampleHash != 0)
        #expect(diagnostics.uniqueSampleCount > 1)
        #expect(!diagnostics.appearsUniform)
    }

    @Test
    func diagnosticsFlagUniformFramesWithoutDiscardingThem() throws {
        let source = try #require(
            makeCoordinateImage(width: 8, height: 8, red: 12, green: 34, blue: 56)
        )
        let detached = try #require(ScreenshotCaptureService.detachedImage(from: source))
        let diagnostics = ScreenshotCaptureService.frameDiagnostics(
            for: source,
            api: "test-uniform"
        )

        #expect(detached.width == source.width)
        #expect(detached.height == source.height)
        #expect(diagnostics.appearsUniform)
        #expect(diagnostics.uniqueSampleCount == 1)
    }

    @Test
    func windowCandidatesCanExcludeTheOverlayProcess() {
        let candidates = [
            ScreenshotWindowCandidate(
                rect: CGRect(x: 0, y: 0, width: 800, height: 600),
                layer: 0,
                alpha: 1,
                ownerProcessIdentifier: 42
            ),
            ScreenshotWindowCandidate(
                rect: CGRect(x: 20, y: 20, width: 200, height: 120),
                layer: 0,
                alpha: 1,
                ownerProcessIdentifier: 99
            ),
        ]

        let filtered = ScreenshotSnapTargetProvider.filteredWindowRects(
            candidates,
            excludingProcessIdentifier: 42
        )

        #expect(filtered == [CGRect(x: 20, y: 20, width: 200, height: 120)])
    }

    @Test
    func defaultWindowFilteringKeepsSettingsFromThisApplicationAndExternalWindows() {
        let ownProcessIdentifier = ProcessInfo.processInfo.processIdentifier
        let settingsWindow = CGRect(x: 0, y: 0, width: 800, height: 600)
        let externalWindow = CGRect(x: 20, y: 20, width: 200, height: 120)
        let unknownOwnerWindow = CGRect(x: 100, y: 100, width: 400, height: 300)
        let candidates = [
            ScreenshotWindowCandidate(
                rect: settingsWindow,
                layer: 0,
                alpha: 1,
                ownerProcessIdentifier: ownProcessIdentifier
            ),
            ScreenshotWindowCandidate(
                rect: externalWindow,
                layer: 0,
                alpha: 1,
                ownerProcessIdentifier: pid_t.max
            ),
            ScreenshotWindowCandidate(
                rect: unknownOwnerWindow,
                layer: 0,
                alpha: 1,
                ownerProcessIdentifier: nil
            ),
        ]

        #expect(ScreenshotSnapTargetProvider.filteredWindowRects(candidates) == [settingsWindow, externalWindow, unknownOwnerWindow])
    }

    @Test(arguments: [
        CGRect(x: 0, y: 0, width: 1_920, height: 1_080),
        CGRect(x: -1_920, y: -1_080, width: 1_920, height: 1_080),
        CGRect(x: 1_440, y: -900, width: 1_920, height: 1_080),
    ])
    func pinnedScreenshotsSnapAboveTheUnderlyingApplication(displayBounds: CGRect) throws {
        let ownProcess = ProcessInfo.processInfo.processIdentifier
        let pinnedRect = CGRect(x: displayBounds.minX + 100, y: displayBounds.minY + 80, width: 320, height: 200)
        let backgroundRect = pinnedRect.insetBy(dx: -60, dy: -40)
        let candidates = [
            ScreenshotWindowCandidate(
                rect: displayBounds, layer: NSWindow.Level.screenSaver.rawValue,
                alpha: 1, ownerProcessIdentifier: ownProcess
            ),
            ScreenshotWindowCandidate(
                rect: pinnedRect, layer: NSWindow.Level.screenSaver.rawValue,
                alpha: 1, ownerProcessIdentifier: ownProcess, isPinnedScreenshot: true
            ),
            ScreenshotWindowCandidate(
                rect: backgroundRect, layer: 0, alpha: 1, ownerProcessIdentifier: ownProcess + 1
            ),
        ]
        let rects = ScreenshotSnapTargetProvider.filteredWindowRects(candidates, within: displayBounds)
        let localRects = rects.compactMap { ScreenshotSnapTargetGeometry.localRect($0, in: displayBounds) }
        let localPin = try #require(ScreenshotSnapTargetGeometry.localRect(pinnedRect, in: displayBounds))
        let point = CGPoint(x: localPin.midX, y: localPin.midY)

        #expect(rects == [pinnedRect, backgroundRect], "Selection overlays must stay excluded while the foreground pin remains selectable")
        #expect(ScreenshotSnapTargetGeometry.target(at: point, in: localRects) == localPin)
        #expect(ScreenshotSnapTargetProvider.frontmostWindowProcessIdentifier(
            at: point, in: candidates, within: displayBounds
        ) == ownProcess, "A pin must block accessibility components in the application underneath")
        #expect(ScreenshotSnapTargetProvider.frontmostWindowProcessIdentifier(
            at: CGPoint(x: localPin.minX - 20, y: localPin.midY), in: candidates, within: displayBounds
        ) == ownProcess + 1, "Points outside the pin must retain the underlying application's component snapping")
        #expect(ScreenshotSnapTargetProvider.filteredWindowRects(
            candidates, excludingProcessIdentifier: ownProcess, within: displayBounds
        ) == [backgroundRect])
    }

    @Test(arguments: [0.0, 0.01, 0.2])
    func pinnedScreenshotFilteringPreservesVisibilityThreshold(alpha: Double) {
        let rect = CGRect(x: 100, y: 80, width: 320, height: 200)
        let candidate = ScreenshotWindowCandidate(
            rect: rect, layer: NSWindow.Level.screenSaver.rawValue,
            alpha: alpha, ownerProcessIdentifier: ProcessInfo.processInfo.processIdentifier,
            isPinnedScreenshot: true
        )
        #expect(ScreenshotSnapTargetProvider.filteredWindowRects([candidate]) == (alpha > 0.01 ? [rect] : []))
    }

    @Test
    func accessibilityProcessFollowsWindowOrderAndStopsAtAnUnknownOwner() {
        let displayBounds = CGRect(x: 0, y: 0, width: 1_920, height: 1_080)
        let point = CGPoint(x: 120, y: 100)
        let settings = ScreenshotWindowCandidate(
            rect: CGRect(x: 0, y: 0, width: 800, height: 600),
            layer: 0,
            alpha: 1,
            ownerProcessIdentifier: 42
        )
        let external = ScreenshotWindowCandidate(
            rect: CGRect(x: 20, y: 20, width: 200, height: 120),
            layer: 0,
            alpha: 1,
            ownerProcessIdentifier: 99
        )
        let unknown = ScreenshotWindowCandidate(
            rect: settings.rect,
            layer: 0,
            alpha: 1,
            ownerProcessIdentifier: nil
        )

        #expect(ScreenshotSnapTargetProvider.frontmostWindowProcessIdentifier(
            at: point, in: [settings, external], within: displayBounds
        ) == 42)
        #expect(ScreenshotSnapTargetProvider.frontmostWindowProcessIdentifier(
            at: point, in: [external, settings], within: displayBounds
        ) == 99)
        #expect(ScreenshotSnapTargetProvider.frontmostWindowProcessIdentifier(
            at: point, in: [unknown, external], within: displayBounds
        ) == nil)
    }

    @Test
    func accessibilityProcessUsesDisplayCoordinatesAndIgnoresOverlays() {
        for displayBounds in [
            CGRect(x: -1_920, y: -1_080, width: 1_920, height: 1_080),
            CGRect(x: 1_440, y: -900, width: 1_920, height: 1_080),
        ] {
            let window = ScreenshotWindowCandidate(
                rect: CGRect(x: displayBounds.minX + 40, y: displayBounds.minY + 60, width: 400, height: 300),
                layer: 0,
                alpha: 1,
                ownerProcessIdentifier: 99
            )
            let overlays = [NSWindow.Level.screenSaver, .statusBar, .floating].map { level in
                ScreenshotWindowCandidate(
                    rect: window.rect,
                    layer: level.rawValue,
                    alpha: 1,
                    ownerProcessIdentifier: ProcessInfo.processInfo.processIdentifier
                )
            }
            #expect(ScreenshotSnapTargetProvider.frontmostWindowProcessIdentifier(
                at: CGPoint(x: 120, y: 100), in: overlays + [window], within: displayBounds
            ) == 99)
            #expect(ScreenshotSnapTargetProvider.frontmostWindowProcessIdentifier(
                at: .zero, in: overlays + [window], within: displayBounds
            ) == nil)
        }
    }

    @Test
    func accessibilityProcessIncludesExternalFloatingAndSmallWindows() {
        let displayBounds = CGRect(x: 0, y: 0, width: 1_920, height: 1_080)
        let point = CGPoint(x: 120, y: 100)
        let ownProcess = ProcessInfo.processInfo.processIdentifier
        let externalProcess = ownProcess + 1
        let background = ScreenshotWindowCandidate(
            rect: displayBounds, layer: 0, alpha: 1, ownerProcessIdentifier: ownProcess
        )
        for level in [NSWindow.Level.floating, .modalPanel, .popUpMenu] {
            let external = ScreenshotWindowCandidate(
                rect: CGRect(x: 110, y: 90, width: 20, height: 20),
                layer: level.rawValue, alpha: 1, ownerProcessIdentifier: externalProcess
            )
            #expect(ScreenshotSnapTargetProvider.frontmostWindowProcessIdentifier(
                at: point, in: [external, background], within: displayBounds
            ) == externalProcess)
        }
    }

    @Test
    func fullDisplayWindowsKeepForegroundOwnershipWithoutBecomingWindowTargets() {
        let displayBounds = CGRect(x: 0, y: 0, width: 1_920, height: 1_080)
        let candidates = [
            ScreenshotWindowCandidate(
                rect: CGRect(x: 0, y: 0, width: 1_920, height: 1_080),
                layer: 0,
                alpha: 1,
                ownerProcessIdentifier: 42
            ),
            ScreenshotWindowCandidate(
                rect: CGRect(x: 30, y: 40, width: 720, height: 480),
                layer: 0,
                alpha: 1,
                ownerProcessIdentifier: 99
            ),
        ]

        let filtered = ScreenshotSnapTargetProvider.filteredWindowRects(
            candidates,
            excludingProcessIdentifier: nil,
            within: displayBounds
        )

        #expect(filtered == [CGRect(x: 30, y: 40, width: 720, height: 480)])
        #expect(ScreenshotSnapTargetProvider.frontmostWindowProcessIdentifier(
            at: CGPoint(x: 120, y: 100), in: candidates, within: displayBounds
        ) == 42, "A full-display foreground window must still own its accessibility components")
    }

    @Test
    func pixelSamplerKeepsTheSameColorAcrossRepeatedLookups() throws {
        let image = try #require(makeCoordinateImage(width: 8, height: 8))
        let sampler = try #require(ScreenshotPixelSampler(cgImage: image))

        let first = try #require(sampler.color(
            at: CGPoint(x: 5, y: 1),
            screenSize: CGSize(width: 8, height: 8)
        ))
        let second = try #require(sampler.color(
            at: CGPoint(x: 5, y: 1),
            screenSize: CGSize(width: 8, height: 8)
        ))

        #expect(first == second)
        #expect(first.hex == "#187800")
    }

    @Test
    func selectionPanelCopiesCurrentColorWithCaseInsensitiveC() throws {
        let panel = ScreenshotSelectionPanel(
            contentRect: CGRect(x: 0, y: 0, width: 240, height: 120),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        panel.alphaValue = 0
        var copyCount = 0
        panel.currentColor = ScreenshotRGBA(red: 1, green: 0, blue: 0)
        panel.onCopyColor = { copyCount += 1 }
        let lowerCaseEvent = try #require(keyEvent(keyCode: 8, characters: "c"))
        let upperCaseEvent = try #require(keyEvent(keyCode: 8, characters: "C"))

        #expect(panel.performKeyEquivalent(with: lowerCaseEvent))
        #expect(panel.performKeyEquivalent(with: upperCaseEvent))
        #expect(copyCount == 2)
    }

    @Test
    func colorBadgeFitsWithinScreenEdgesForDifferentLocalizedWidths() {
        let screen = CGSize(width: 800, height: 600)
        let points = [CGPoint(x: 0, y: 0), CGPoint(x: 799, y: 0),
                      CGPoint(x: 0, y: 599), CGPoint(x: 799, y: 599),
                      CGPoint(x: 399, y: 200), CGPoint(x: 401, y: 200)]
        for width: CGFloat in [216, 420] {
            let badge = CGSize(width: width, height: 28)
            for point in points {
                let center = ScreenshotHoverColorBadgeLayout.position(near: point, in: screen, badgeSize: badge)
                #expect(center.x - width / 2 >= 0)
                #expect(center.x + width / 2 <= screen.width)
                #expect(center.y - badge.height / 2 >= 0)
                #expect(center.y + badge.height / 2 <= screen.height)
            }
        }

        let badge = CGSize(width: 420, height: 28)
        #expect(ScreenshotHoverColorBadgeLayout.position(near: CGPoint(x: 100, y: 200), in: screen, badgeSize: badge)
            == CGPoint(x: 310, y: 166))
        #expect(ScreenshotHoverColorBadgeLayout.position(near: CGPoint(x: 700, y: 200), in: screen, badgeSize: badge)
            == CGPoint(x: 490, y: 166))
        #expect(ScreenshotHoverColorBadgeLayout.position(near: CGPoint(x: 100, y: 10), in: screen, badgeSize: badge)
            == CGPoint(x: 310, y: 44))
        let shortScreen = CGSize(width: 800, height: 50)
        #expect(ScreenshotHoverColorBadgeLayout.position(near: CGPoint(x: 100, y: 49), in: shortScreen, badgeSize: badge).y == 36)
    }

    @Test
    func colorBadgeLayoutUsesTheRenderedContentWidth() throws {
        for (point, filledColumn, emptyColumn) in [(399.0, 799, 300), (401.0, 0, 500)] {
            let renderer = ImageRenderer(content: ScreenshotHoverColorBadgeLayout(point: CGPoint(x: point, y: 200)) {
                Rectangle().fill(.red).frame(width: 420, height: 28)
            }.frame(width: 800, height: 600))
            renderer.scale = 1
            let image = try #require(renderer.cgImage)
            let pixels = try #require(rgbaPixels(in: image))
            func isFilled(_ column: Int) -> Bool {
                (0..<image.height).contains { pixels[($0 * image.width + column) * 4 + 3] > 0 }
            }
            #expect(isFilled(filledColumn))
            #expect(!isFilled(emptyColumn))
        }
    }

    @Test
    func colorCopyFeedbackTemporarilyReplacesHint() async throws {
        let releaseAccessibility = EnhancedAccessibilityTestScope.acquire()
        defer { releaseAccessibility() }
        let feedback = ScreenshotColorCopyFeedback()
        let color = ScreenshotRGBA(red: 1, green: 0, blue: 0)
        let selection = ScreenshotSelectionView(image: nil, cgImage: nil, onCancel: {}, onSelection: { _ in },
                                                copyFeedback: feedback)
        let host = NSHostingView(rootView: ColorBadgeFeedbackView(selection: selection, color: color, feedback: feedback))
        host.sizingOptions = []
        host.frame = CGRect(x: 0, y: 0, width: 800, height: 600)
        let window = NSWindow(contentRect: host.bounds, styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        defer { window.close() }

        func settle() async {
            for _ in 0..<4 {
                host.layoutSubtreeIfNeeded()
                await withCheckedContinuation { continuation in DispatchQueue.main.async { continuation.resume() } }
            }
        }
        func visibleText() -> Set<String> {
            var text = Set<String>()
            func visit(_ object: NSObject) {
                if object.responds(to: NSSelectorFromString("accessibilityValue")),
                   let value = object.value(forKey: "accessibilityValue") as? String {
                    text.insert(value)
                }
                if object.responds(to: NSSelectorFromString("accessibilityChildren")) {
                    for child in object.value(forKey: "accessibilityChildren") as? [NSObject] ?? [] { visit(child) }
                }
            }
            visit(host)
            return text
        }
        let hint = AppLocalization.text("按下 C 复制颜色")
        let copied = AppLocalization.text("已复制")

        await settle()
        #expect(visibleText().contains(hint))
        #expect(!visibleText().contains(copied))

        feedback.show(for: color)
        await settle()
        #expect(feedback.copiedColor == color)
        #expect(visibleText().contains(copied))
        #expect(!visibleText().contains(hint))

        try await Task.sleep(for: .seconds(3.1))
        await settle()
        #expect(feedback.copiedColor == nil)
        #expect(visibleText().contains(hint))
        #expect(!visibleText().contains(copied))
    }

    private struct ColorBadgeFeedbackView: View {
        let selection: ScreenshotSelectionView
        let color: ScreenshotRGBA
        @ObservedObject var feedback: ScreenshotColorCopyFeedback

        var body: some View {
            selection.hoverColorBadge(color, isCopied: feedback.copiedColor == color,
                                      near: CGPoint(x: 100, y: 100), in: CGSize(width: 800, height: 600))
        }
    }

    @Test
    func selectionOverlayAcceptsFirstMouseForImmediateDragging() async throws {
        let screen = try #require(NSScreen.screens.first)
        let cgImage = try #require(makeCoordinateImage(width: 8, height: 8))
        let image = NSImage(cgImage: cgImage, size: screen.frame.size)
        var panels: [ScreenshotSelectionPanel] = []
        let controller = ScreenshotSelectionController(
            captureScreen: { _ in (image, cgImage, nil) },
            presentPanels: { panels = $0 },
            snapTargets: { _ in [] }
        )
        await controller.start(on: screen)
        let contentView = try #require(panels.first?.contentView)

        #expect(contentView.acceptsFirstMouse(for: nil))
        controller.cancel()
    }

    private func keyEvent(keyCode: UInt16, characters: String) -> NSEvent? {
        NSEvent.keyEvent(
            with: .keyDown,
            location: .zero,
            modifierFlags: [],
            timestamp: 0,
            windowNumber: 0,
            context: nil,
            characters: characters,
            charactersIgnoringModifiers: characters,
            isARepeat: false,
            keyCode: keyCode
        )
    }
}
