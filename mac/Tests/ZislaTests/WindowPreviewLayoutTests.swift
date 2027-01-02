import CoreGraphics
import ScreenCaptureKit
import SwiftUI
import Testing

@testable import Zisla

struct WindowPreviewLayoutTests {
    private let screen = CGRect(x: 0, y: 0, width: 1200, height: 800)
    private let panel = CGSize(width: 420, height: 188)

    @Test
    func quartzWindowCoordinatesMatchAccessibilityCoordinates() {
        let quartz = CGRect(x: -800, y: 100, width: 400, height: 250)
        let result = WindowPreviewLayout.appKitFrame(for: quartz, mainScreenTop: 800)

        #expect(result == CGRect(x: -800, y: 450, width: 400, height: 250))
    }

    @Test
    func dockHitTestingUsesQuartzPointerCoordinatesAcrossDisplays() {
        #expect(WindowPreviewLayout.quartzPoint(for: CGPoint(x: 40, y: 50), mainScreenTop: 800)
            == CGPoint(x: 40, y: 750))
        #expect(WindowPreviewLayout.quartzPoint(for: CGPoint(x: -600, y: -100), mainScreenTop: 800)
            == CGPoint(x: -600, y: 900))
    }

    @Test
    func bottomDockPreviewAppearsAboveItsIcon() {
        let icon = CGRect(x: 550, y: 5, width: 48, height: 48)
        let result = WindowPreviewLayout.frame(anchor: icon, size: panel, visibleFrame: screen, isSwitcher: false)

        #expect(result.minY == icon.maxY + 10)
        #expect(result.midX == icon.midX)
    }

    @Test
    func sideDockPreviewAppearsInsideTheDisplay() {
        let icon = CGRect(x: 0, y: 370, width: 48, height: 48)
        let result = WindowPreviewLayout.frame(anchor: icon, size: panel, visibleFrame: screen, isSwitcher: false)

        #expect(result.minX == icon.maxX + 10)
        #expect(result.minY >= screen.minY)
        #expect(result.maxY <= screen.maxY)
    }

    @Test
    func switcherPreviewMovesBelowWhenThereIsNoRoomAbove() {
        let switcher = CGRect(x: 300, y: 620, width: 600, height: 120)
        let result = WindowPreviewLayout.frame(anchor: switcher, size: panel, visibleFrame: screen, isSwitcher: true)

        #expect(result.maxY == switcher.minY - 10)
    }

    @Test
    func switcherPreviewTracksTheSelectedIconAcrossTheList() {
        let leftIcon = CGRect(x: 300, y: 380, width: 48, height: 48)
        let rightIcon = CGRect(x: 820, y: 380, width: 48, height: 48)
        let left = WindowPreviewLayout.frame(anchor: leftIcon, size: panel, visibleFrame: screen, isSwitcher: true)
        let right = WindowPreviewLayout.frame(anchor: rightIcon, size: panel, visibleFrame: screen, isSwitcher: true)

        #expect(left.midX == leftIcon.midX)
        #expect(right.midX == rightIcon.midX)
        #expect(left.minX != right.minX)
        #expect(left.minY == leftIcon.maxY + 10)
    }

    @Test
    func switcherPreviewClearsTheWholeSwitcherBarWhileFollowingTheSelectedIcon() {
        let icon = CGRect(x: 550, y: 370, width: 48, height: 48)
        let switcherBar = CGRect(x: 280, y: 340, width: 640, height: 110)
        let anchor = WindowPreviewLayout.switcherAnchor(icon: icon, list: switcherBar)
        let result = WindowPreviewLayout.frame(anchor: anchor, size: panel, visibleFrame: screen, isSwitcher: true)

        #expect(result.minY == switcherBar.maxY + 10)
        #expect(result.midX == icon.midX)
        #expect(WindowPreviewLayout.switcherAnchor(icon: icon, list: nil) == icon)
        #expect(WindowPreviewLayout.switcherAnchor(icon: icon, list: .zero) == icon)
        #expect(WindowPreviewLayout.switcherAnchor(
            icon: icon, list: CGRect(x: 0, y: 0, width: 100, height: 100)
        ) == icon)
        #expect(WindowPreviewLayout.switcherAnchor(
            icon: icon, list: CGRect(x: 0, y: 0, width: 1200, height: 800)
        ) == icon)
    }

    @Test
    func previewIsClampedToOffsetScreenBounds() {
        let external = CGRect(x: -1600, y: -200, width: 1600, height: 900)
        let icon = CGRect(x: -20, y: -195, width: 48, height: 48)
        let result = WindowPreviewLayout.frame(anchor: icon, size: panel, visibleFrame: external, isSwitcher: false)

        #expect(result.minX >= external.minX)
        #expect(result.maxX <= external.maxX)
        #expect(result.minY >= external.minY)
        #expect(result.maxY <= external.maxY)
    }

    @Test
    func peekLayoutMatchesWindowFrameOnMainAndExternalDisplays() {
        let main = (frame: CGRect(x: 0, y: 0, width: 1512, height: 982),
                    visibleFrame: CGRect(x: 0, y: 60, width: 1512, height: 889))
        let external = (frame: CGRect(x: -1920, y: 0, width: 1920, height: 1080),
                        visibleFrame: CGRect(x: -1920, y: 0, width: 1920, height: 1055))
        let mainWindow = CGRect(x: 200, y: 150, width: 900, height: 600)
        let externalWindow = CGRect(x: -1600, y: 120, width: 1100, height: 700)

        #expect(WindowPreviewLayout.peekLayout(for: mainWindow, screens: [main, external])
            == WindowPreviewPeekLayout(frame: mainWindow, cornerRadius: 12))
        #expect(WindowPreviewLayout.peekLayout(for: externalWindow, screens: [main, external])
            == WindowPreviewPeekLayout(frame: externalWindow, cornerRadius: 12))
    }

    @Test
    func peekLayoutUsesZeroCornerRadiusForFullScreenWindows() {
        let screen = (frame: CGRect(x: 0, y: 0, width: 1512, height: 982),
                      visibleFrame: CGRect(x: 0, y: 60, width: 1512, height: 889))
        let fullScreen = CGRect(x: 0, y: 0, width: 1512, height: 949)

        #expect(WindowPreviewLayout.peekLayout(for: fullScreen, screens: [screen])
            == WindowPreviewPeekLayout(frame: fullScreen, cornerRadius: 0))
    }

    @Test
    func peekLayoutFitsOffScreenWindowIntoFallbackDisplay() throws {
        let screen = (frame: CGRect(x: 0, y: 0, width: 1200, height: 800),
                      visibleFrame: CGRect(x: 0, y: 40, width: 1200, height: 730))
        let disconnected = CGRect(x: 3000, y: 100, width: 2000, height: 1000)
        let layout = try #require(WindowPreviewLayout.peekLayout(for: disconnected, screens: [screen]))

        #expect(layout.cornerRadius == 12)
        #expect(layout.frame.minX >= screen.visibleFrame.minX)
        #expect(layout.frame.maxX <= screen.visibleFrame.maxX)
        #expect(layout.frame.minY >= screen.visibleFrame.minY)
        #expect(layout.frame.maxY <= screen.visibleFrame.maxY)
        #expect(abs(layout.frame.width / layout.frame.height - 2) < 0.01)
        #expect(abs(layout.frame.midX - screen.visibleFrame.midX) < 0.5)
        #expect(abs(layout.frame.midY - screen.visibleFrame.midY) < 0.5)

        let externalVisible = CGRect(x: -1920, y: 0, width: 1920, height: 1055)
        let externalLayout = try #require(WindowPreviewLayout.peekLayout(
            for: disconnected,
            screens: [screen],
            fallbackVisibleFrame: externalVisible
        ))
        #expect(externalLayout.frame.minX >= externalVisible.minX)
        #expect(externalLayout.frame.maxX <= externalVisible.maxX)
        #expect(abs(externalLayout.frame.midX - externalVisible.midX) < 0.5)
        #expect(abs(externalLayout.frame.midY - externalVisible.midY) < 0.5)
    }

    @Test
    func peekLayoutRejectsInvalidOrUndersizedFramesAndEmptyScreens() {
        let screen = (frame: CGRect(x: 0, y: 0, width: 1200, height: 800),
                      visibleFrame: CGRect(x: 0, y: 40, width: 1200, height: 730))
        let valid = CGRect(x: 100, y: 100, width: 400, height: 300)

        #expect(WindowPreviewLayout.peekLayout(for: valid, screens: []) == nil)
        #expect(WindowPreviewLayout.peekLayout(for: CGRect(x: 0, y: 0, width: 79, height: 300), screens: [screen]) == nil)
        #expect(WindowPreviewLayout.peekLayout(for: CGRect(x: 0, y: 0, width: 400, height: 49), screens: [screen]) == nil)
        #expect(WindowPreviewLayout.peekLayout(for: CGRect(x: CGFloat.nan, y: 0, width: 400, height: 300), screens: [screen]) == nil)
        #expect(WindowPreviewLayout.peekLayout(for: CGRect(x: 0, y: 0, width: CGFloat.infinity, height: 300), screens: [screen]) == nil)
    }

    @Test
    func peekWindowLevelStaysAboveNormalWindowsAndBelowDockAndPreviewPanel() {
        let peekLevel = WindowPreviewLayout.peekWindowLevel.rawValue
        #expect(peekLevel > NSWindow.Level.normal.rawValue)
        #expect(peekLevel > NSWindow.Level.floating.rawValue)
        #expect(peekLevel > NSWindow.Level.modalPanel.rawValue)
        #expect(peekLevel < Int(CGWindowLevelForKey(.dockWindow)))
        #expect(peekLevel < NSWindow.Level.popUpMenu.rawValue)
    }

    @Test
    func backingScaleFactorPicksScreenWithLargestWindowOverlap() {
        let external = (frame: CGRect(x: -1920, y: 0, width: 1920, height: 1080), scale: CGFloat(1))
        let retina = (frame: CGRect(x: 0, y: 0, width: 1512, height: 982), scale: CGFloat(2))
        let mostlyRetina = CGRect(x: -100, y: 100, width: 1000, height: 600)

        #expect(WindowPreviewLayout.backingScaleFactor(for: mostlyRetina, screens: [external, retina]) == 2)
        #expect(WindowPreviewLayout.backingScaleFactor(
            for: CGRect(x: 5000, y: 0, width: 400, height: 300),
            screens: [external, retina]
        ) == 1)
        #expect(WindowPreviewLayout.backingScaleFactor(
            for: CGRect(x: 0, y: 0, width: 400, height: 300),
            screens: []
        ) == 2)
    }
}

struct WindowPreviewTitleTests {
    @Test(arguments: ["", "  ", "Clash Verge", " Clash Verge "])
    func emptyOrRepeatedWindowTitleUsesAppAccessibilityLabel(title: String) {
        let snapshot = WindowPreviewSnapshot(id: 1, title: title, frame: .zero, image: nil)

        #expect(snapshot.accessibilityTitle(for: "Clash Verge") == "Clash Verge")
    }

    @Test
    func distinctWindowTitleRemainsAccessible() {
        let snapshot = WindowPreviewSnapshot(id: 1, title: "Settings", frame: .zero, image: nil)

        #expect(snapshot.accessibilityTitle(for: "Clash Verge") == "Settings")
    }
}

struct WindowPreviewCaptureTests {
    @Test
    func captureRequestsRetinaDetailWithoutDistortingTheWindow() {
        let small = WindowPreviewCapture.configuration(for: CGRect(x: 0, y: 0, width: 160, height: 90))
        #expect(small.width == 320)
        #expect(small.height == 180)
        #expect(small.captureResolution == .best)
        #expect(small.ignoreShadowsSingleWindow)

        let large = WindowPreviewCapture.configuration(for: CGRect(x: 0, y: 0, width: 1600, height: 900))
        #expect(large.width == 840)
        #expect(large.height == 472)
    }

    @Test
    func peekCaptureRequestsHigherResolutionWithoutDistortingAspectRatio() {
        let macBookRetina = WindowPreviewCapture.peekConfiguration(for: CGRect(x: 0, y: 0, width: 1512, height: 982))
        #expect(macBookRetina.width == 3024)
        #expect(macBookRetina.height == 1964)
        #expect(macBookRetina.captureResolution == .best)
        #expect(macBookRetina.ignoreShadowsSingleWindow)

        let fullHDHiDPI = WindowPreviewCapture.peekConfiguration(for: CGRect(x: 0, y: 0, width: 1920, height: 1080))
        #expect(fullHDHiDPI.width == 3840)
        #expect(fullHDHiDPI.height == 2160)

        let large5K = WindowPreviewCapture.peekConfiguration(for: CGRect(x: 0, y: 0, width: 2560, height: 1440))
        #expect(large5K.width == 5120)
        #expect(large5K.height == 2880)

        let proXDR6K = WindowPreviewCapture.peekConfiguration(for: CGRect(x: 0, y: 0, width: 3008, height: 1692))
        #expect(proXDR6K.width == 6016)
        #expect(proXDR6K.height == 3384)

        let overCap = WindowPreviewCapture.peekConfiguration(for: CGRect(x: 0, y: 0, width: 3840, height: 2160))
        #expect(overCap.width == 6144)
        #expect(overCap.height == 3456)

        let externalQHD = WindowPreviewCapture.peekConfiguration(
            for: CGRect(x: 0, y: 0, width: 2560, height: 1440),
            backingScaleFactor: 1
        )
        #expect(externalQHD.width == 2560)
        #expect(externalQHD.height == 1440)

        let clampedLow = WindowPreviewCapture.peekConfiguration(
            for: CGRect(x: 0, y: 0, width: 200, height: 100),
            backingScaleFactor: 0.5
        )
        #expect(clampedLow.width == 200)
        #expect(clampedLow.height == 100)

        let clampedHigh = WindowPreviewCapture.peekConfiguration(
            for: CGRect(x: 0, y: 0, width: 200, height: 100),
            backingScaleFactor: 4
        )
        #expect(clampedHigh.width == 600)
        #expect(clampedHigh.height == 300)

        let zero = WindowPreviewCapture.peekConfiguration(for: .zero)
        #expect(zero.width == 2)
        #expect(zero.height == 2)
    }

    @Test
    func edgeScanCroppingHandlesOpaqueAndAsymmetricCapturesAccurately() throws {
        let opaqueContext = try #require(CGContext(
            data: nil, width: 40, height: 24, bitsPerComponent: 8, bytesPerRow: 160,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        opaqueContext.setFillColor(CGColor(red: 0.2, green: 0.4, blue: 0.6, alpha: 1))
        opaqueContext.fill(CGRect(x: 0, y: 0, width: 40, height: 24))
        let opaque = try #require(opaqueContext.makeImage())
        let opaqueResult = try #require(WindowPreviewCapture.image(from: opaque))
        #expect(opaqueResult.cgImage(forProposedRect: nil, context: nil, hints: nil) === opaque)

        // CGContext origin is bottom-left while CGImage cropping origin is top-left.
        let context = try #require(CGContext(
            data: nil, width: 100, height: 60, bitsPerComponent: 8, bytesPerRow: 400,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        context.setFillColor(CGColor(red: 1, green: 0, blue: 0, alpha: 1))
        context.fill(CGRect(x: 3, y: 57, width: 1, height: 1)) // top-left pixel at (3, 2)
        context.setFillColor(CGColor(red: 0, green: 0, blue: 1, alpha: 1))
        context.fill(CGRect(x: 94, y: 8, width: 1, height: 1)) // bottom-right pixel at (94, 51)
        let asymmetric = try #require(context.makeImage())
        let cropped = try #require(WindowPreviewCapture.image(from: asymmetric))
        #expect(cropped.size == CGSize(width: 92, height: 50))
        let bitmap = NSBitmapImageRep(cgImage: try #require(cropped.cgImage(
            forProposedRect: nil, context: nil, hints: nil
        )))
        let topLeft = try #require(bitmap.colorAt(x: 0, y: 0)?.usingColorSpace(.deviceRGB))
        let bottomRight = try #require(bitmap.colorAt(x: 91, y: 49)?.usingColorSpace(.deviceRGB))
        #expect(topLeft.redComponent > 0.95 && topLeft.blueComponent < 0.05)
        #expect(bottomRight.blueComponent > 0.95 && bottomRight.redComponent < 0.05)
    }

    @Test
    func previewUsesCapturedPixelAspectRatioRatherThanWindowMetadata() throws {
        let context = try #require(CGContext(
            data: nil, width: 400, height: 100, bitsPerComponent: 8, bytesPerRow: 1600,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        context.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 400, height: 100))
        let capturedImage = try #require(context.makeImage())
        let image = try #require(WindowPreviewCapture.image(from: capturedImage))

        #expect(image.size == CGSize(width: 400, height: 100))
    }

    @Test
    func transparentCaptureMarginsAreCroppedWithoutHidingOpaqueBlackContent() throws {
        let context = try #require(CGContext(
            data: nil, width: 100, height: 60, bitsPerComponent: 8, bytesPerRow: 400,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        context.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: 1))
        context.fill(CGRect(x: 20, y: 15, width: 60, height: 30))
        let capture = try #require(context.makeImage())
        let image = try #require(WindowPreviewCapture.image(from: capture))

        #expect(image.size == CGSize(width: 60, height: 30))
    }

    @Test
    func fullyTransparentCaptureHasNoPreviewImage() throws {
        let context = try #require(CGContext(
            data: nil, width: 100, height: 60, bitsPerComponent: 8, bytesPerRow: 400,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        let capture = try #require(context.makeImage())

        #expect(WindowPreviewCapture.image(from: capture) == nil)
    }

    @Test
    func noneSkipLastBypassesPixelBufferReadAndReturnsUncroppedCapture() throws {
        final class ReadTracker {
            var readCount = 0
            let bytes: [UInt8]
            init(count: Int) { bytes = [UInt8](repeating: 0, count: count) }
        }
        let width = 8
        let height = 6
        let bytesPerRow = width * 4
        let tracker = ReadTracker(count: bytesPerRow * height)
        let info = Unmanaged.passRetained(tracker).toOpaque()
        var callbacks = CGDataProviderDirectCallbacks(
            version: 0,
            getBytePointer: { info in
                guard let info else { return nil }
                let tracker = Unmanaged<ReadTracker>.fromOpaque(info).takeUnretainedValue()
                tracker.readCount += 1
                return tracker.bytes.withUnsafeBytes { $0.baseAddress }
            },
            releaseBytePointer: nil,
            getBytesAtPosition: { info, buffer, position, count in
                guard let info else { return 0 }
                let tracker = Unmanaged<ReadTracker>.fromOpaque(info).takeUnretainedValue()
                tracker.readCount += 1
                let start = Int(position)
                let copied = min(count, max(0, tracker.bytes.count - start))
                guard copied > 0 else { return 0 }
                tracker.bytes.withUnsafeBytes { source in
                    guard let base = source.baseAddress else { return }
                    buffer.copyMemory(from: base.advanced(by: start), byteCount: copied)
                }
                return copied
            },
            releaseInfo: { info in
                guard let info else { return }
                Unmanaged<ReadTracker>.fromOpaque(info).release()
            }
        )
        let provider = try #require(CGDataProvider(
            directInfo: info,
            size: off_t(tracker.bytes.count),
            callbacks: &callbacks
        ))
        let capture = try #require(CGImage(
            width: width,
            height: height,
            bitsPerComponent: 8,
            bitsPerPixel: 32,
            bytesPerRow: bytesPerRow,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
            provider: provider,
            decode: nil,
            shouldInterpolate: false,
            intent: .defaultIntent
        ))

        let cropped = try #require(WindowPreviewCapture.croppedCGImage(from: capture))
        #expect(cropped === capture)
        #expect(cropped.width == width)
        #expect(cropped.height == height)
        #expect(tracker.readCount == 0)
    }

    @Test
    func directBufferScanCrops32BGRAAndAlphaFirstFormatsAccurately() throws {
        let colorSpace = CGColorSpaceCreateDeviceRGB()

        // 32BGRA (byteOrder32Little | premultipliedFirst) with row padding: alpha is at byte offset 3.
        let width = 10
        let height = 8
        let paddedBytesPerRow = width * 4 + 16
        var bgraBytes = [UInt8](repeating: 0, count: paddedBytesPerRow * height)
        // Top-left opaque red at (2, 1): B=0, G=0, R=255, A=255.
        let topLeftOffset = 1 * paddedBytesPerRow + 2 * 4
        bgraBytes[topLeftOffset + 2] = 255
        bgraBytes[topLeftOffset + 3] = 255
        // Bottom-right opaque blue at (7, 5): B=255, G=0, R=0, A=255.
        let bottomRightOffset = 5 * paddedBytesPerRow + 7 * 4
        bgraBytes[bottomRightOffset] = 255
        bgraBytes[bottomRightOffset + 3] = 255
        let bgraData = Data(bgraBytes) as CFData
        let bgraProvider = try #require(CGDataProvider(data: bgraData))
        let bgraImage = try #require(CGImage(
            width: width,
            height: height,
            bitsPerComponent: 8,
            bitsPerPixel: 32,
            bytesPerRow: paddedBytesPerRow,
            space: colorSpace,
            bitmapInfo: CGBitmapInfo(rawValue: CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue),
            provider: bgraProvider,
            decode: nil,
            shouldInterpolate: false,
            intent: .defaultIntent
        ))
        let croppedBGRA = try #require(WindowPreviewCapture.croppedCGImage(from: bgraImage))
        #expect(croppedBGRA.width == 6)
        #expect(croppedBGRA.height == 5)
        let bgraRep = NSBitmapImageRep(cgImage: croppedBGRA)
        let bgraTL = try #require(bgraRep.colorAt(x: 0, y: 0)?.usingColorSpace(.deviceRGB))
        let bgraBR = try #require(bgraRep.colorAt(x: 5, y: 4)?.usingColorSpace(.deviceRGB))
        #expect(bgraTL.redComponent > 0.95 && bgraTL.blueComponent < 0.05)
        #expect(bgraBR.blueComponent > 0.95 && bgraBR.redComponent < 0.05)

        // Fully opaque 32BGRA returns the original capture without cropping.
        var opaqueBytes = [UInt8](repeating: 0, count: width * 4 * height)
        for index in stride(from: 3, to: opaqueBytes.count, by: 4) { opaqueBytes[index] = 255 }
        let opaqueProvider = try #require(CGDataProvider(data: Data(opaqueBytes) as CFData))
        let opaqueImage = try #require(CGImage(
            width: width,
            height: height,
            bitsPerComponent: 8,
            bitsPerPixel: 32,
            bytesPerRow: width * 4,
            space: colorSpace,
            bitmapInfo: CGBitmapInfo(rawValue: CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue),
            provider: opaqueProvider,
            decode: nil,
            shouldInterpolate: false,
            intent: .defaultIntent
        ))
        #expect(WindowPreviewCapture.croppedCGImage(from: opaqueImage) === opaqueImage)

        // Big-endian ARGB (byteOrder32Big | premultipliedFirst): alpha is at byte offset 0.
        var argbBytes = [UInt8](repeating: 0, count: width * 4 * height)
        let argbTopLeft = 2 * width * 4 + 3 * 4
        argbBytes[argbTopLeft] = 255
        argbBytes[argbTopLeft + 1] = 255
        let argbBottomRight = 6 * width * 4 + 8 * 4
        argbBytes[argbBottomRight] = 255
        argbBytes[argbBottomRight + 3] = 255
        let argbProvider = try #require(CGDataProvider(data: Data(argbBytes) as CFData))
        let argbImage = try #require(CGImage(
            width: width,
            height: height,
            bitsPerComponent: 8,
            bitsPerPixel: 32,
            bytesPerRow: width * 4,
            space: colorSpace,
            bitmapInfo: CGBitmapInfo(rawValue: CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue),
            provider: argbProvider,
            decode: nil,
            shouldInterpolate: false,
            intent: .defaultIntent
        ))
        let croppedARGB = try #require(WindowPreviewCapture.croppedCGImage(from: argbImage))
        #expect(croppedARGB.width == 6)
        #expect(croppedARGB.height == 5)
        let argbRep = NSBitmapImageRep(cgImage: croppedARGB)
        let argbTL = try #require(argbRep.colorAt(x: 0, y: 0)?.usingColorSpace(.deviceRGB))
        let argbBR = try #require(argbRep.colorAt(x: 5, y: 4)?.usingColorSpace(.deviceRGB))
        #expect(argbTL.redComponent > 0.95 && argbTL.blueComponent < 0.05)
        #expect(argbBR.blueComponent > 0.95 && argbBR.redComponent < 0.05)
    }

    @Test
    func capturedCGImageRunsCaptureAndCropOffMainThread() async throws {
        final class ThreadFlag: @unchecked Sendable {
            private let lock = NSLock()
            private var value = true
            func set(_ newValue: Bool) {
                lock.lock()
                value = newValue
                lock.unlock()
            }
            func get() -> Bool {
                lock.lock()
                defer { lock.unlock() }
                return value
            }
        }
        final class CropTracker: @unchecked Sendable {
            let buffer: UnsafeMutableBufferPointer<UInt8>
            let ranOnMain: ThreadFlag
            init(bytes: [UInt8], ranOnMain: ThreadFlag) {
                buffer = UnsafeMutableBufferPointer<UInt8>.allocate(capacity: bytes.count)
                _ = buffer.initialize(from: bytes)
                self.ranOnMain = ranOnMain
            }
            deinit {
                buffer.deallocate()
            }
        }
        let width = 12
        let height = 8
        let bytesPerRow = width * 4
        var bytes = [UInt8](repeating: 0, count: bytesPerRow * height)
        for y in 3...6 {
            for x in 2...7 {
                let offset = y * bytesPerRow + x * 4
                bytes[offset + 1] = 255
                bytes[offset + 3] = 255
            }
        }
        let captureRanOnMain = ThreadFlag()
        let cropRanOnMain = ThreadFlag()
        let tracker = CropTracker(bytes: bytes, ranOnMain: cropRanOnMain)
        let info = Unmanaged.passRetained(tracker).toOpaque()
        var callbacks = CGDataProviderDirectCallbacks(
            version: 0,
            getBytePointer: { info in
                guard let info else { return nil }
                let tracker = Unmanaged<CropTracker>.fromOpaque(info).takeUnretainedValue()
                tracker.ranOnMain.set(Thread.isMainThread)
                return UnsafeRawPointer(tracker.buffer.baseAddress)
            },
            releaseBytePointer: nil,
            getBytesAtPosition: { info, destination, position, count in
                guard let info else { return 0 }
                let tracker = Unmanaged<CropTracker>.fromOpaque(info).takeUnretainedValue()
                tracker.ranOnMain.set(Thread.isMainThread)
                let start = Int(position)
                let copied = min(count, max(0, tracker.buffer.count - start))
                guard copied > 0, let base = tracker.buffer.baseAddress else { return 0 }
                destination.copyMemory(from: base.advanced(by: start), byteCount: copied)
                return copied
            },
            releaseInfo: { info in
                guard let info else { return }
                Unmanaged<CropTracker>.fromOpaque(info).release()
            }
        )
        let provider = try #require(CGDataProvider(
            directInfo: info,
            size: off_t(tracker.buffer.count),
            callbacks: &callbacks
        ))
        let capture = try #require(CGImage(
            width: width,
            height: height,
            bitsPerComponent: 8,
            bitsPerPixel: 32,
            bytesPerRow: bytesPerRow,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGBitmapInfo(rawValue: CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue),
            provider: provider,
            decode: nil,
            shouldInterpolate: false,
            intent: .defaultIntent
        ))
        let isOnMainThread: @Sendable () -> Bool = { Thread.isMainThread }
        let cropped = try await Task.detached {
            try await WindowPreviewCapture.capturedCGImage(
                for: CGRect(x: 20, y: 20, width: 300, height: 200),
                screenFrames: [CGRect(x: 0, y: 0, width: 1512, height: 982)],
                companionFrames: [],
                captureImage: {
                    captureRanOnMain.set(isOnMainThread())
                    return capture
                },
                captureSampleBuffer: {
                    throw NSError(domain: "test", code: 1)
                }
            )
        }.value
        #expect(cropped?.width == 6)
        #expect(cropped?.height == 4)
        #expect(!captureRanOnMain.get())
        #expect(!cropRanOnMain.get())
    }
}

struct WindowPreviewWindowMatchTests {
    @Test @MainActor
    func minimizedSameTitleWindowsKeepTheirOwnActivationTargets() async throws {
        let first = NSWindow(
            contentRect: CGRect(x: 100, y: 100, width: 300, height: 200),
            styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: false
        )
        let second = NSWindow(
            contentRect: CGRect(x: 500, y: 100, width: 300, height: 200),
            styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: false
        )
        first.isReleasedWhenClosed = false
        second.isReleasedWhenClosed = false
        first.alphaValue = 0
        second.alphaValue = 0
        first.title = "Same title"
        second.title = "Same title"
        defer {
            first.orderOut(nil)
            second.orderOut(nil)
            first.close()
            second.close()
        }
        first.orderFrontRegardless()
        second.orderFrontRegardless()
        let firstID = CGWindowID(first.windowNumber)
        let secondID = CGWindowID(second.windowNumber)
        let processIdentifier = getpid()
        let screenTop = NSScreen.screens.first?.frame.maxY ?? 0

        func target(_ id: CGWindowID) -> (title: String, frame: CGRect, companionFrames: [CGRect])? {
            WindowPreviewWindowMatch.currentTarget(
                windowID: id, processIdentifier: processIdentifier, mainScreenTop: screenTop
            )
        }
        for _ in 0..<100 where (target(firstID)?.frame.width ?? 0) == 0
            || (target(secondID)?.frame.width ?? 0) == 0 {
            try await Task.sleep(for: .milliseconds(20))
        }
        let visibleFirst = try #require(target(firstID))
        let visibleSecond = try #require(target(secondID))
        #expect(visibleFirst.title == "Same title")
        #expect(visibleSecond.title == "Same title")
        #expect(visibleFirst.frame != visibleSecond.frame)

        first.miniaturize(nil)
        second.miniaturize(nil)
        for _ in 0..<100 where !first.isMiniaturized || !second.isMiniaturized {
            try await Task.sleep(for: .milliseconds(20))
        }
        #expect(first.isMiniaturized && second.isMiniaturized)
        #expect(target(firstID)?.frame == visibleFirst.frame)
        #expect(target(secondID)?.frame == visibleSecond.frame)
        let candidates = [(title: Optional("Same title"), frame: Optional(visibleFirst.frame)),
                          (title: Optional("Same title"), frame: Optional(visibleSecond.frame))]
        #expect(WindowPreviewWindowMatch.index(
            title: "Same title", frame: try #require(target(firstID)).frame, candidates: candidates
        ) == 0)
        #expect(WindowPreviewWindowMatch.index(
            title: "Same title", frame: try #require(target(secondID)).frame, candidates: candidates
        ) == 1)
    }

    @Test
    func onlyManageableWindowsBecomePreviewCandidatesAcrossSpaces() {
        let chromeWindow = CGRect(x: 1512, y: 111, width: 1920, height: 969)
        let chromeStrip = CGRect(x: 0, y: 30, width: 1920, height: 81)
        let weChatWindow = CGRect(x: 204, y: 150, width: 1104, height: 650)
        let weChatGhost = CGRect(x: 406, y: 161, width: 700, height: 640)
        let fullScreenChatGPT = CGRect(x: 0, y: 33, width: 1512, height: 949)

        #expect(WindowPreviewWindowMatch.isPreviewCandidate(
            frame: chromeWindow, isOnScreen: true, accessibleWindows: [chromeWindow, chromeStrip]
        ))
        #expect(!WindowPreviewWindowMatch.isPreviewCandidate(
            frame: chromeStrip, isOnScreen: true, accessibleWindows: [chromeWindow, chromeStrip]
        ))
        #expect(WindowPreviewWindowMatch.isPreviewCandidate(
            frame: weChatWindow, isOnScreen: false, accessibleWindows: [weChatWindow]
        ))
        #expect(!WindowPreviewWindowMatch.isPreviewCandidate(
            frame: weChatGhost, isOnScreen: false, accessibleWindows: [weChatWindow]
        ))
        #expect(WindowPreviewWindowMatch.isPreviewCandidate(
            frame: fullScreenChatGPT, isOnScreen: false, accessibleWindows: [fullScreenChatGPT]
        ))
        #expect(WindowPreviewWindowMatch.isPreviewCandidate(
            frame: fullScreenChatGPT.offsetBy(dx: 3, dy: -2),
            isOnScreen: false, accessibleWindows: [fullScreenChatGPT]
        ))
        #expect(!WindowPreviewWindowMatch.isPreviewCandidate(
            frame: fullScreenChatGPT.offsetBy(dx: 30, dy: 0),
            isOnScreen: false, accessibleWindows: [fullScreenChatGPT]
        ))
        #expect(!WindowPreviewWindowMatch.isPreviewCandidate(
            frame: weChatGhost, isOnScreen: false, accessibleWindows: nil
        ))
        #expect(WindowPreviewWindowMatch.isPreviewCandidate(
            frame: fullScreenChatGPT, isOnScreen: true, accessibleWindows: []
        ))
        #expect(!WindowPreviewWindowMatch.isPreviewCandidate(
            frame: chromeStrip, isOnScreen: true, accessibleWindows: []
        ))
    }

    @Test
    func inaccessibleFullscreenWindowInAnotherSpaceRemainsAPreviewCandidate() {
        let screen = CGRect(x: 0, y: 0, width: 1512, height: 982)
        let fullScreenWindow = CGRect(x: 0, y: 33, width: 1512, height: 949)
        let phantomWindow = CGRect(x: 406, y: 161, width: 700, height: 640)
        let toolbar = CGRect(x: 0, y: 33, width: 1512, height: 81)

        #expect(WindowPreviewWindowMatch.isPreviewCandidate(
            frame: fullScreenWindow, isOnScreen: false, accessibleWindows: [],
            screenFrames: [screen]
        ))
        #expect(WindowPreviewWindowMatch.isPreviewCandidate(
            frame: fullScreenWindow, isOnScreen: false, accessibleWindows: nil,
            screenFrames: [screen]
        ))
        #expect(!WindowPreviewWindowMatch.isPreviewCandidate(
            frame: phantomWindow, isOnScreen: false, accessibleWindows: [],
            screenFrames: [screen]
        ))
        #expect(!WindowPreviewWindowMatch.isPreviewCandidate(
            frame: phantomWindow, isOnScreen: false, accessibleWindows: nil,
            screenFrames: [screen]
        ))
        #expect(!WindowPreviewWindowMatch.isPreviewCandidate(
            frame: toolbar, isOnScreen: false, accessibleWindows: [],
            screenFrames: [screen]
        ))
    }

    @Test(arguments: [CGRect(x: 0, y: 0, width: 1512, height: 982),
                      CGRect(x: -1920, y: -180, width: 1920, height: 1080)])
    func offSpaceFullscreenWindowRemainsACandidateWhenAXOnlyListsAnOrdinaryWindow(screen: CGRect) {
        let fullscreen = CGRect(x: screen.minX, y: screen.minY + 33,
                                width: screen.width, height: screen.height - 33)
        let ordinary = screen.insetBy(dx: 180, dy: 120)
        #expect(WindowPreviewWindowMatch.isPreviewCandidate(
            frame: fullscreen, isOnScreen: false, accessibleWindows: [ordinary],
            screenFrames: [screen]
        ), "An AX list that omits the off-Space fullscreen window must not suppress its verified capture candidate")
        #expect(!WindowPreviewWindowMatch.isPreviewCandidate(
            frame: ordinary.offsetBy(dx: 100, dy: 80), isOnScreen: false,
            accessibleWindows: [ordinary], screenFrames: [screen]
        ), "An unrelated ordinary surface must still be excluded")
        #expect(!WindowPreviewWindowMatch.isPreviewCandidate(
            frame: fullscreen.offsetBy(dx: 9, dy: 0), isOnScreen: false,
            accessibleWindows: [ordinary], screenFrames: [screen]
        ), "A surface outside the display tolerance must not be accepted as fullscreen")
        #expect(!WindowPreviewWindowMatch.isPreviewCandidate(
            frame: CGRect(x: screen.minX, y: screen.maxY - 81, width: screen.width, height: 81),
            isOnScreen: false, accessibleWindows: [ordinary], screenFrames: [screen]
        ), "A toolbar surface is not a fullscreen preview")
    }

    @Test(arguments: [CGRect(x: 0, y: 0, width: 1512, height: 982),
                      CGRect(x: -1920, y: -180, width: 1920, height: 1080)])
    func browserFullscreenContentWithASeparateToolbarRemainsAPreviewCandidate(screen: CGRect) {
        let content = CGRect(x: screen.minX, y: screen.minY, width: screen.width, height: screen.height - 114)
        let toolbar = CGRect(x: screen.minX, y: screen.maxY - 114, width: screen.width, height: 81)
        let menuBar = CGRect(x: screen.minX, y: screen.maxY - 33, width: screen.width, height: 33)
        let accessibleLists: [[CGRect]?] = [nil, [], [screen.insetBy(dx: 180, dy: 120)]]
        let nestedBar = CGRect(x: screen.minX, y: screen.maxY - 104, width: screen.width, height: 32)
        for accessibleWindows in accessibleLists {
            #expect(WindowPreviewWindowMatch.isPreviewCandidate(
                frame: content, isOnScreen: false, accessibleWindows: accessibleWindows, screenFrames: [screen],
                companionFrames: [menuBar, toolbar, nestedBar]
            ), "The fullscreen browser content and its separate toolbar must remain discoverable off-Space")
        }
        let bookmarks = CGRect(x: screen.minX, y: toolbar.minY - 32, width: screen.width, height: 32)
        var shorterContent = content
        shorterContent.size.height -= 32
        #expect(WindowPreviewWindowMatch.isPreviewCandidate(
            frame: shorterContent, isOnScreen: false, accessibleWindows: [], screenFrames: [screen],
            companionFrames: [menuBar, toolbar, bookmarks]
        ), "Multiple toolbar tiers must be joined in geometric order even when metadata lists them top-first")
        for headers in [[], [menuBar], [toolbar.offsetBy(dx: 9, dy: 0), menuBar],
                        [CGRect(x: toolbar.minX + 9, y: toolbar.minY, width: toolbar.width - 9, height: 81), menuBar],
                        [CGRect(x: toolbar.minX, y: toolbar.minY, width: toolbar.width + 9, height: 81), menuBar],
                        [toolbar.offsetBy(dx: 0, dy: 9), menuBar],
                        [toolbar.insetBy(dx: 0, dy: -50)],
                        [CGRect(x: screen.minX, y: screen.maxY - 433, width: screen.width, height: 400)]] {
            #expect(!WindowPreviewWindowMatch.isPreviewCandidate(
                frame: content, isOnScreen: false, accessibleWindows: [], screenFrames: [screen], companionFrames: headers
            ), "Missing, disconnected, misplaced or non-toolbar surfaces must not establish a fullscreen window")
        }
        for invalid in [content.offsetBy(dx: 9, dy: 0),
                        CGRect(x: content.minX + 9, y: content.minY, width: content.width - 9, height: content.height),
                        CGRect(x: content.minX, y: content.minY, width: content.width + 9, height: content.height),
                        content.offsetBy(dx: 0, dy: 49), toolbar] {
            #expect(!WindowPreviewWindowMatch.isPreviewCandidate(
                frame: invalid, isOnScreen: false, accessibleWindows: [], screenFrames: [screen],
                companionFrames: [menuBar, toolbar]
            ))
        }
    }

    @Test(arguments: ["matching", "other-owner", "other-layer", "invalid-bounds"])
    func browserToolbarActivationUsesOnlyTheCurrentApplicationsWindows(metadata: String) throws {
        let screen = CGRect(x: 0, y: 0, width: 1512, height: 982)
        let frames = [CGRect(x: 0, y: 114, width: 1512, height: 868),
                      CGRect(x: 0, y: 33, width: 1512, height: 81),
                      CGRect(x: 0, y: 0, width: 1512, height: 33)]
        let info: [[String: Any]] = frames.enumerated().map { index, frame in
            [kCGWindowNumber as String: index + 42,
             kCGWindowOwnerPID as String: index > 0 && metadata == "other-owner" ? 456 : 123,
             kCGWindowLayer as String: index > 0 && metadata == "other-layer" ? 3 : 0,
             kCGWindowBounds as String: index == 1 && metadata == "invalid-bounds" ? "invalid" : frame.dictionaryRepresentation]
        }
        let target = try #require(WindowPreviewWindowMatch.currentTarget(
            windowID: 42, processIdentifier: 123, windowInfo: info, mainScreenTop: screen.maxY
        ))
        #expect(target.frame == CGRect(x: 0, y: 0, width: 1512, height: 868))
        #expect(WindowPreviewWindowMatch.canActivateWithoutAccessibilityWindow(
            frame: target.frame, isOnlyPreview: true, screenFrames: [screen], companionFrames: target.companionFrames
        ) == (metadata == "matching"))
        #expect(!WindowPreviewWindowMatch.canActivateWithoutAccessibilityWindow(
            frame: target.frame, isOnlyPreview: false, screenFrames: [screen], companionFrames: target.companionFrames
        ))
        #expect(WindowPreviewWindowMatch.index(title: "", frame: target.frame, candidates: [(nil, nil)],
                                               screenFrames: [screen], isOnlyPreview: true, companionFrames: target.companionFrames) == (metadata == "matching" ? 0 : nil))
    }

    @Test
    func currentWindowMetadataTracksRenamedAndMovedWindows() throws {
        let info: [[String: Any]] = [[
            kCGWindowNumber as String: 42,
            kCGWindowOwnerPID as String: 123,
            kCGWindowName as String: "Renamed document",
            kCGWindowBounds as String: CGRect(x: 500, y: 100, width: 300, height: 200).dictionaryRepresentation,
        ]]
        let target = try #require(WindowPreviewWindowMatch.currentTarget(
            windowID: 42, processIdentifier: 123, windowInfo: info, mainScreenTop: 800
        ))

        #expect(target.title == "Renamed document")
        #expect(target.frame == CGRect(x: 500, y: 500, width: 300, height: 200))
    }

    @Test(arguments: [[:], [kCGWindowNumber as String: 41, kCGWindowOwnerPID as String: 123],
                      [kCGWindowNumber as String: 42, kCGWindowOwnerPID as String: 999]])
    func closedOrReassignedWindowsAreNotActivationTargets(metadata: [String: Int]) {
        var info: [String: Any] = metadata
        info[kCGWindowBounds as String] = CGRect(x: 0, y: 0, width: 300, height: 200).dictionaryRepresentation
        #expect(WindowPreviewWindowMatch.currentTarget(
            windowID: 42, processIdentifier: 123, windowInfo: [info], mainScreenTop: 800
        ) == nil)
    }

    @Test
    func unavailableWindowGeometryDoesNotSelectAnotherWindow() {
        #expect(WindowPreviewWindowMatch.currentTarget(
            windowID: 42, processIdentifier: 123,
            windowInfo: [[kCGWindowNumber as String: 42, kCGWindowOwnerPID as String: 123]],
            mainScreenTop: 800
        ) == nil)
    }

    @Test
    func sameCenterWindowsResolveBySize() {
        let candidates: [(title: String?, frame: CGRect?)] = [
            ("Document", CGRect(x: 100, y: 100, width: 200, height: 100)),
            ("Document", CGRect(x: 0, y: 0, width: 400, height: 300)),
        ]

        #expect(WindowPreviewWindowMatch.index(
            title: "Document",
            frame: CGRect(x: 0, y: 0, width: 400, height: 300),
            candidates: candidates
        ) == 1)
    }

    @Test
    func indistinguishableWindowsDoNotRaiseAnArbitraryWindow() {
        let frame = CGRect(x: 0, y: 0, width: 300, height: 200)
        let candidates: [(title: String?, frame: CGRect?)] = [
            ("Document", frame),
            ("Document", frame),
        ]

        #expect(WindowPreviewWindowMatch.index(title: "Document", frame: frame, candidates: candidates) == nil)
    }

    @Test
    func missingFramesDoNotResolveDuplicateTitles() {
        let candidates: [(title: String?, frame: CGRect?)] = [("Document", nil), ("Document", nil)]

        #expect(WindowPreviewWindowMatch.index(
            title: "Document",
            frame: CGRect(x: 0, y: 0, width: 300, height: 200),
            candidates: candidates
        ) == nil)
    }

    @Test(arguments: [CGWindowID(11), CGWindowID(12)])
    func overlappingPagesActivateTheirExactAccessibilityWindow(windowID: CGWindowID) {
        let frame = CGRect(x: 163, y: 122, width: 1180, height: 722)
        let candidates: [(title: String?, frame: CGRect?)] = [("Player", frame), ("Player", frame)]
        #expect(WindowPreviewWindowMatch.index(
            title: "Player", frame: frame, candidates: candidates,
            windowID: windowID, candidateWindowIDs: [11, 12]
        ) == (windowID == 11 ? 0 : 1), "The retained preview must activate its exact page despite overlapping titles and geometry")
        #expect(WindowPreviewWindowMatch.index(
            title: "Player", frame: frame, candidates: candidates,
            windowID: windowID, candidateWindowIDs: [nil, nil]
        ) == nil, "An unavailable identity must not arbitrarily activate another overlapping page")
    }

    @Test(arguments: [Optional(CGWindowID(11)), nil])
    func activationFallbackOnlyUsesWindowsWithUnavailableIdentity(candidateWindowID: CGWindowID?) {
        let frame = CGRect(x: 20, y: 20, width: 300, height: 200)
        #expect(WindowPreviewWindowMatch.index(
            title: "Player", frame: frame, candidates: [("Player", frame)],
            windowID: 12, candidateWindowIDs: [candidateWindowID]
        ) == (candidateWindowID == nil ? 0 : nil),
        "A known different ID must not become the clicked preview's geometry fallback")

        let screen = CGRect(x: 0, y: 0, width: 1512, height: 982)
        #expect(WindowPreviewWindowMatch.index(
            title: "Player", frame: screen, candidates: [("Player", nil)],
            screenFrames: [screen], isOnlyPreview: true,
            windowID: 12, candidateWindowIDs: [candidateWindowID]
        ) == (candidateWindowID == nil ? 0 : nil),
        "Fullscreen fallback must not activate a known different window either")
    }

    @Test
    func geometryFallbackKeepsTheOriginalIndexOfAnUnknownIdentity() {
        let frame = CGRect(x: 20, y: 20, width: 300, height: 200)
        #expect(WindowPreviewWindowMatch.index(
            title: "Player", frame: frame, candidates: [("Player", frame), ("Player", frame)],
            windowID: 12, candidateWindowIDs: [11, nil]
        ) == 1, "Excluding a known different identity must not change the remaining window's index")
    }

    @Test
    func aSingleUnmeasurableFullscreenWindowCanBeActivatedWithoutGuessingAmongOthers() {
        let screen = CGRect(x: 0, y: 0, width: 1512, height: 982)
        let fullScreenWindow = CGRect(x: 0, y: 33, width: 1512, height: 949)
        let oneWindow: [(title: String?, frame: CGRect?)] = [("ChatGPT", nil)]

        #expect(WindowPreviewWindowMatch.index(
            title: "ChatGPT", frame: fullScreenWindow, candidates: oneWindow,
            screenFrames: [screen], isOnlyPreview: true
        ) == 0)
        #expect(WindowPreviewWindowMatch.index(
            title: "Other", frame: fullScreenWindow, candidates: oneWindow,
            screenFrames: [screen], isOnlyPreview: true
        ) == 0)
        #expect(WindowPreviewWindowMatch.index(
            title: "Other", frame: fullScreenWindow, candidates: oneWindow,
            screenFrames: [screen], isOnlyPreview: false
        ) == nil)
        #expect(WindowPreviewWindowMatch.index(
            title: "ChatGPT", frame: CGRect(x: 50, y: 50, width: 700, height: 500),
            candidates: oneWindow, screenFrames: [screen], isOnlyPreview: true
        ) == nil)
        #expect(WindowPreviewWindowMatch.index(
            title: "ChatGPT", frame: fullScreenWindow,
            candidates: [("ChatGPT", nil), ("ChatGPT", nil)], screenFrames: [screen], isOnlyPreview: true
        ) == nil)
    }

    @Test
    func fullscreenAppActivationWithoutAXRequiresOneVerifiedPreview() {
        let screen = CGRect(x: 0, y: 0, width: 1512, height: 982)
        let fullScreenWindow = CGRect(x: 0, y: 33, width: 1512, height: 949)

        #expect(WindowPreviewWindowMatch.canActivateWithoutAccessibilityWindow(
            frame: fullScreenWindow, isOnlyPreview: true, screenFrames: [screen]
        ))
        #expect(!WindowPreviewWindowMatch.canActivateWithoutAccessibilityWindow(
            frame: fullScreenWindow, isOnlyPreview: false, screenFrames: [screen]
        ))
        #expect(!WindowPreviewWindowMatch.canActivateWithoutAccessibilityWindow(
            frame: CGRect(x: 40, y: 40, width: 700, height: 500),
            isOnlyPreview: true, screenFrames: [screen]
        ))
    }

    @Test
    func sameTitleWindowsResolveByPosition() {
        let candidates: [(title: String?, frame: CGRect?)] = [
            ("Document", CGRect(x: 20, y: 20, width: 300, height: 200)),
            ("Document", CGRect(x: 600, y: 20, width: 300, height: 200)),
        ]

        #expect(WindowPreviewWindowMatch.index(
            title: "Document",
            frame: CGRect(x: 590, y: 20, width: 300, height: 200),
            candidates: candidates
        ) == 1)
    }

    @Test
    func uniqueGeometryMatchesWhenWindowTitlesDiffer() {
        let candidates: [(title: String?, frame: CGRect?)] = [
            ("Other", CGRect(x: 0, y: 0, width: 300, height: 200)),
        ]

        #expect(WindowPreviewWindowMatch.index(
            title: "Document",
            frame: CGRect(x: 0, y: 0, width: 300, height: 200),
            candidates: candidates
        ) == 0)
    }

    @Test
    func mismatchedTitleAndGeometryDoNotRaiseAnotherWindow() {
        let candidates: [(title: String?, frame: CGRect?)] = [
            ("Other", CGRect(x: 400, y: 0, width: 300, height: 200)),
        ]

        #expect(WindowPreviewWindowMatch.index(
            title: "Document",
            frame: CGRect(x: 0, y: 0, width: 300, height: 200),
            candidates: candidates
        ) == nil)
    }

    @Test
    func staleWindowMetadataDoesNotRaiseAnotherMinimizedWindowWithTheSameTitle() {
        let candidates: [(title: String?, frame: CGRect?)] = [
            ("Document", CGRect(x: 500, y: 0, width: 300, height: 200)),
        ]

        #expect(WindowPreviewWindowMatch.index(
            title: "Document",
            frame: CGRect(x: 0, y: 0, width: 300, height: 200),
            candidates: candidates
        ) == nil)
    }

    @Test
    func uniqueGeometryWinsWhenAnotherWindowHasTheSameTitle() {
        let candidates: [(title: String?, frame: CGRect?)] = [
            ("Document", CGRect(x: 400, y: 0, width: 300, height: 200)),
            ("Renamed", CGRect(x: 0, y: 0, width: 300, height: 200)),
        ]

        #expect(WindowPreviewWindowMatch.index(
            title: "Document",
            frame: CGRect(x: 0, y: 0, width: 300, height: 200),
            candidates: candidates
        ) == 1)
    }

    @Test
    func untitledWindowMatchesMissingAccessibilityTitle() {
        let candidates: [(title: String?, frame: CGRect?)] = [
            (nil, CGRect(x: 10, y: 10, width: 300, height: 200)),
        ]

        #expect(WindowPreviewWindowMatch.index(
            title: "",
            frame: CGRect(x: 10, y: 10, width: 300, height: 200),
            candidates: candidates
        ) == 0)
    }
}

@MainActor
struct WindowPreviewPanelTests {
    @Test
    func previewSelectsNativeGlassOnSupportedSystems() {
        guard #available(macOS 26.0, *) else { return }
        #expect(WindowPreviewView.usesNativeGlass(reduceTransparency: false, visualStyle: .transparent))
        #expect(!WindowPreviewView.usesNativeGlass(reduceTransparency: false, visualStyle: .frosted))
        #expect(!WindowPreviewView.usesNativeGlass(reduceTransparency: true, visualStyle: .transparent))
    }

    @available(macOS 26.0, *)
    private func nativeGlass(in view: NSView) -> NSGlassEffectView? {
        if let glass = view as? NSGlassEffectView { return glass }
        return view.subviews.compactMap(nativeGlass(in:)).first
    }

    @Test
    func frostedPreviewUsesMaterialInsteadOfNativeGlass() throws {
        let host = NSHostingView(rootView: WindowPreviewView.previewBackground(
            reduceTransparency: false, visualStyle: .frosted
        ))
        host.frame = CGRect(x: 0, y: 0, width: 226, height: 168)
        host.layoutSubtreeIfNeeded()
        host.displayIfNeeded()

        if #available(macOS 26.0, *) {
            #expect(nativeGlass(in: host) == nil)
        }
        let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: bitmap)
        let pixel = try #require(bitmap.colorAt(x: 30, y: 30))
        #expect(pixel.alphaComponent > 0.5)
    }

    @Test
    func visiblePreviewFollowsVisualStyleChanges() throws {
        guard #available(macOS 26.0, *) else { return }
        let controller = WindowPreviewController()
        let panel = controller.makePanel()
        defer {
            panel.orderOut(nil)
            panel.close()
        }
        panel.setFrame(CGRect(x: 100, y: 100, width: 226, height: 168), display: true)
        panel.alphaValue = 0
        panel.orderFrontRegardless()
        let content = try #require(panel.contentView as? WindowPreviewHostingView<WindowPreviewView>)
        #expect(panel.isVisible)
        #expect(content.rootView.controller === controller)
        #expect(WindowPreviewView.usesNativeGlass(
            reduceTransparency: false, visualStyle: content.rootView.controller.visualStyle
        ))

        controller.setVisualStyle(.frosted)
        #expect(!WindowPreviewView.usesNativeGlass(
            reduceTransparency: false, visualStyle: content.rootView.controller.visualStyle
        ))

        controller.setVisualStyle(.transparent)
        #expect(WindowPreviewView.usesNativeGlass(
            reduceTransparency: false, visualStyle: content.rootView.controller.visualStyle
        ))
    }

    @Test
    func previewGlassStaysActiveWithoutTakingKeyFocus() throws {
        let controller = WindowPreviewController()
        let panel = controller.makePanel()
        defer {
            panel.orderOut(nil)
            panel.close()
        }
        let selectorName = "_hasActiveAppearance"
        let selector = Selector(selectorName)
        let method = try #require(class_getInstanceMethod(WindowPreviewPanel.self, selector))
        let baseMethod = try #require(class_getInstanceMethod(NSPanel.self, selector))
        typealias BoolQuery = @convention(c) (AnyObject, Selector) -> Bool
        let query = unsafeBitCast(method_getImplementation(method), to: BoolQuery.self)
        panel.orderFrontRegardless()

        #expect(method_getImplementation(method) != method_getImplementation(baseMethod))
        #expect(query(panel, selector))
        #expect(!panel.isKeyWindow)
    }

    @Test
    func reducedTransparencyUsesAnOpaqueBackgroundWithoutNativeGlass() throws {
        let host = NSHostingView(rootView: WindowPreviewView.previewBackground(
            reduceTransparency: true, visualStyle: .transparent
        ))
        host.frame = CGRect(x: 0, y: 0, width: 226, height: 168)
        host.layoutSubtreeIfNeeded()
        host.displayIfNeeded()

        if #available(macOS 26.0, *) {
            #expect(nativeGlass(in: host) == nil)
        }
        let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: bitmap)
        let pixel = try #require(bitmap.colorAt(x: 30, y: 30))
        #expect(pixel.alphaComponent > 0.99)
    }

    @Test
    func switcherPanelShrinksWhenItsApplicationHeaderIsHidden() async throws {
        let screen = try #require(NSScreen.screens.first)
        var dependencies = WindowPreviewController.Dependencies()
        dependencies.hasPermissions = { true }
        dependencies.addGlobalMonitor = { _ in NSObject() }
        dependencies.addLocalMonitor = { _ in NSObject() }
        dependencies.removeMonitor = { _ in }
        dependencies.timer = { interval, repeats, _ in
            Timer(timeInterval: interval, repeats: repeats) { _ in }
        }
        dependencies.captureWindows = { _ in [
            WindowPreviewSnapshot(id: 42, title: "新标签页", frame: screen.frame, image: nil),
            WindowPreviewSnapshot(id: 43, title: "Settings", frame: screen.frame, image: nil),
        ] }
        let controller = WindowPreviewController(dependencies: dependencies)
        let panel = controller.makePanel()
        panel.alphaValue = 0
        defer {
            controller.stop()
            panel.orderOut(nil)
            panel.close()
        }
        let anchor = CGRect(x: screen.visibleFrame.midX, y: screen.visibleFrame.midY, width: 48, height: 48)
        controller.configure(enabled: true)

        controller.select(WindowPreviewSelection(
            processIdentifier: 42, appName: "App", icon: nil, anchor: anchor, source: .dock
        ))
        await controller.captureTask?.value
        #expect(panel.frame.height == 168)

        controller.select(WindowPreviewSelection(
            processIdentifier: 42, appName: "App", icon: nil, anchor: anchor, source: .switcher
        ))
        await controller.captureTask?.value
        #expect(panel.frame.height == 141)
    }

    @Test
    func anAlreadyVisiblePreviewReassertsItsOrderOnlyAfterChangingSpaces() async throws {
        let screen = try #require(NSScreen.screens.first)
        var dependencies = WindowPreviewController.Dependencies()
        var onSpaceChange: (@MainActor () -> Void)?
        var observerRemoved = false
        var orderFrontCount = 0
        dependencies.hasPermissions = { true }
        dependencies.addGlobalMonitor = { _ in NSObject() }
        dependencies.addLocalMonitor = { _ in NSObject() }
        dependencies.removeMonitor = { _ in }
        dependencies.addSpaceChangeObserver = { action in
            onSpaceChange = action
            return NSObject()
        }
        dependencies.removeWorkspaceObserver = { _ in
            observerRemoved = true
            onSpaceChange = nil
        }
        dependencies.orderPanelFront = { panel in
            orderFrontCount += 1
            panel.orderFrontRegardless()
        }
        dependencies.timer = { interval, repeats, _ in
            Timer(timeInterval: interval, repeats: repeats) { _ in }
        }
        dependencies.captureWindows = { _ in [
            WindowPreviewSnapshot(
                id: 42, title: "Document", frame: CGRect(x: 20, y: 20, width: 300, height: 200), image: nil
            ),
        ] }
        let controller = WindowPreviewController(dependencies: dependencies)
        let panel = controller.makePanel()
        panel.alphaValue = 0
        defer {
            controller.stop()
            panel.orderOut(nil)
            panel.close()
        }

        let anchor = CGRect(x: screen.visibleFrame.midX, y: screen.visibleFrame.minY + 8, width: 48, height: 48)
        controller.configure(enabled: true)
        controller.select(WindowPreviewSelection(
            processIdentifier: 42, appName: "App", icon: nil, anchor: anchor, source: .dock
        ))
        await controller.captureTask?.value
        #expect(panel.isVisible)
        #expect(orderFrontCount == 1)

        controller.select(WindowPreviewSelection(
            processIdentifier: 42, appName: "App", icon: nil,
            anchor: anchor.offsetBy(dx: 1, dy: 0), source: .dock
        ))
        #expect(orderFrontCount == 1)

        let notifySpaceChange = try #require(onSpaceChange)
        notifySpaceChange()
        controller.select(WindowPreviewSelection(
            processIdentifier: 42, appName: "App", icon: nil,
            anchor: anchor.offsetBy(dx: 2, dy: 0), source: .dock
        ))
        #expect(orderFrontCount == 2)

        controller.select(WindowPreviewSelection(
            processIdentifier: 42, appName: "App", icon: nil,
            anchor: anchor.offsetBy(dx: 3, dy: 0), source: .dock
        ))
        #expect(orderFrontCount == 2)

        controller.stop()
        #expect(observerRemoved)
        #expect(onSpaceChange == nil)
        #expect(!panel.isVisible)
        #expect(orderFrontCount == 2)
    }

    @Test
    func previewPanelCanAppearAboveOtherAppsFullScreenSpaces() {
        let controller = WindowPreviewController()
        let panel = controller.makePanel()
        defer { panel.close() }

        #expect(panel.collectionBehavior.contains(.canJoinAllApplications))
        #expect(panel.collectionBehavior.contains(.stationary))
    }

    @Test
    func previewPanelCanBecomeKeyWithoutBecomingMain() {
        let panel = WindowPreviewPanel(
            contentRect: .zero,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        defer { panel.close() }

        #expect(panel.canBecomeKey)
        #expect(!panel.canBecomeMain)
        #expect(!panel.ignoresMouseEvents)
    }

    @Test
    func previewContentAcceptsTheFirstClick() throws {
        let event = try #require(NSEvent.mouseEvent(
            with: .leftMouseDown, location: .zero, modifierFlags: [], timestamp: 0,
            windowNumber: 0, context: nil, eventNumber: 0, clickCount: 1, pressure: 1
        ))
        let view = WindowPreviewHostingView(rootView: Button("Preview") {})

        #expect(view.acceptsFirstMouse(for: event))
    }

    @Test
    func peekPanelIsNonActivatingClickThroughAndBelowPreviewPanel() {
        let controller = WindowPreviewController()
        let previewPanel = controller.makePanel()
        let peekPanel = controller.makePeekPanel()
        defer {
            previewPanel.close()
            peekPanel.close()
        }

        #expect(!peekPanel.canBecomeKey)
        #expect(!peekPanel.canBecomeMain)
        #expect(peekPanel.ignoresMouseEvents)
        #expect(peekPanel.level.rawValue < previewPanel.level.rawValue)
        #expect(peekPanel.level == WindowPreviewLayout.peekWindowLevel)
        #expect(peekPanel.collectionBehavior.contains(.canJoinAllSpaces))
        #expect(peekPanel.collectionBehavior.contains(.fullScreenAuxiliary))
        #expect(peekPanel.collectionBehavior.contains(.canJoinAllApplications))
        #expect(peekPanel.collectionBehavior.contains(.ignoresCycle))
    }

    @Test
    func peekViewRendersOpaqueBackingForTranslucentWindowCapture() async throws {
        let context = try #require(CGContext(
            data: nil, width: 120, height: 80, bitsPerComponent: 8, bytesPerRow: 480,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        context.setFillColor(CGColor(red: 0.2, green: 0.2, blue: 0.2, alpha: 0.5))
        context.fill(CGRect(x: 0, y: 0, width: 120, height: 80))
        let translucent = NSImage(cgImage: try #require(context.makeImage()), size: CGSize(width: 120, height: 80))
        let snapshot = WindowPreviewSnapshot(
            id: 42, title: "Markdown", frame: CGRect(x: 0, y: 0, width: 120, height: 80), image: translucent
        )

        var pendingTimer: Timer?
        var dependencies = WindowPreviewController.Dependencies()
        dependencies.hasPermissions = { true }
        dependencies.addGlobalMonitor = { _ in NSObject() }
        dependencies.addLocalMonitor = { _ in NSObject() }
        dependencies.removeMonitor = { _ in }
        dependencies.timer = { interval, repeats, action in
            let timer = Timer(timeInterval: interval, repeats: repeats) { _ in
                MainActor.assumeIsolated { action() }
            }
            pendingTimer = timer
            return timer
        }
        dependencies.captureWindows = { _ in [snapshot] }
        dependencies.capturePeekImage = { _, _ in nil }
        dependencies.present = { _, _ in }
        dependencies.presentPeek = { _, _ in }
        let controller = WindowPreviewController(dependencies: dependencies)
        defer { controller.stop() }
        controller.configure(enabled: true)
        controller.select(WindowPreviewSelection(
            processIdentifier: 42, appName: "App", icon: nil,
            anchor: CGRect(x: 0, y: 0, width: 48, height: 48), source: .dock
        ))
        await controller.captureTask?.value
        controller.hoverPreview(snapshot)
        pendingTimer?.fire()
        await controller.peekCaptureTask?.value

        let host = NSHostingView(rootView: WindowPreviewPeekView(controller: controller))
        host.frame = CGRect(x: 0, y: 0, width: 120, height: 80)
        host.layoutSubtreeIfNeeded()
        host.displayIfNeeded()

        let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: bitmap)
        let pixel = try #require(bitmap.colorAt(x: 60, y: 40))
        #expect(pixel.alphaComponent > 0.99)
    }

    @Test
    func hoverTrackerUsesActiveAlwaysWithoutInterceptingClicks() throws {
        let view = WindowPreviewHoverTracker.TrackingView(frame: CGRect(x: 0, y: 0, width: 190, height: 114))
        var events: [Bool] = []
        view.onHover = { events.append($0) }
        view.updateTrackingAreas()

        let area = try #require(view.trackingAreas.first)
        #expect(area.options.contains(.activeAlways))
        #expect(area.options.contains(.mouseEnteredAndExited))
        #expect(area.options.contains(.inVisibleRect))
        #expect(view.hitTest(CGPoint(x: 20, y: 20)) == nil)

        let enter = try #require(NSEvent.enterExitEvent(
            with: .mouseEntered, location: .zero, modifierFlags: [], timestamp: 1,
            windowNumber: 0, context: nil, eventNumber: 1, trackingNumber: 1, userData: nil
        ))
        let exit = try #require(NSEvent.enterExitEvent(
            with: .mouseExited, location: .zero, modifierFlags: [], timestamp: 2,
            windowNumber: 0, context: nil, eventNumber: 2, trackingNumber: 1, userData: nil
        ))
        view.mouseEntered(with: enter)
        view.mouseExited(with: exit)
        #expect(events == [true, false])
    }
}
