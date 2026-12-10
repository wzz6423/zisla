import AppKit
import CoreGraphics
import QuartzCore
import Testing
@testable import ZislaKit

@MainActor
struct ScreenCleaningControllerTests {
    @Test
    func revealOriginUsesGlobalScreenCoordinatesAndClampsOtherDisplays() {
        let screen = CGRect(x: -1440, y: 240, width: 1440, height: 900)
        #expect(ScreenCleaningRevealGeometry.localOrigin(from: CGPoint(x: -1200, y: 600), screenFrame: screen)
            == CGPoint(x: 240, y: 360))
        #expect(ScreenCleaningRevealGeometry.localOrigin(from: CGPoint(x: 400, y: -100), screenFrame: screen)
            == CGPoint(x: 1440, y: 0))
        #expect(ScreenCleaningRevealGeometry.localOrigin(from: CGPoint(x: -1600, y: 1300), screenFrame: screen)
            == CGPoint(x: 0, y: 900))
    }

    @Test(arguments: [CGPoint.zero, CGPoint(x: 80, y: 40), CGPoint(x: 37, y: 17)])
    func revealRadiusCoversEveryCorner(origin: CGPoint) {
        let size = CGSize(width: 80, height: 40)
        let radius = ScreenCleaningRevealGeometry.coveringRadius(from: origin, size: size)
        for corner in [CGPoint.zero, CGPoint(x: 80, y: 0), CGPoint(x: 0, y: 40), CGPoint(x: 80, y: 40)] {
            #expect(radius > hypot(corner.x - origin.x, corner.y - origin.y),
                    "The finished circle must cover the screen, including the farthest corner")
        }
    }

    @Test
    func revealAnimatesFromRequestedPointAndKeepsTheFinalModelBlack() throws {
        let root = makeOverlay()
        let origin = CGPoint(x: 12, y: 9)
        root.startReveal(from: origin, reduceMotion: false)
        let black = try #require(root.backdropView.layer)
        let mask = try #require(black.mask as? CAShapeLayer)
        let animation = try #require(mask.animation(forKey: "screenCleaningReveal") as? CABasicAnimation)
        let initialValue = try #require(animation.fromValue)
        try #require(CFGetTypeID(initialValue as CFTypeRef) == CGPath.typeID)
        let initialPath = initialValue as! CGPath
        #expect(animation.duration == 0.45)
        #expect(initialPath.boundingBoxOfPath.midX == origin.x)
        #expect(initialPath.boundingBoxOfPath.midY == origin.y)
        #expect(initialPath.boundingBoxOfPath.width < 1)
        #expect(!initialPath.contains(CGPoint(x: 80, y: 40)))
        root.layout()
        #expect(black.mask === mask, "Unchanged layout passes must not cancel the active reveal")
        let finalPath = try #require(mask.path)
        for corner in [CGPoint.zero, CGPoint(x: 80, y: 0), CGPoint(x: 0, y: 40), CGPoint(x: 80, y: 40)] {
            #expect(finalPath.contains(corner), "The model layer must stay fully covered after animation removal")
        }
        mask.removeAllAnimations()
        try expectBlackPixels(black)
    }

    @Test(arguments: [false, true])
    func nilOriginAndReducedMotionStartFullyBlack(reduceMotion: Bool) throws {
        let root = makeOverlay()
        root.startReveal(from: reduceMotion ? CGPoint(x: 12, y: 9) : nil, reduceMotion: reduceMotion)
        let black = try #require(root.backdropView.layer)
        #expect(black.mask == nil)
        try expectBlackPixels(black)
    }

    @Test
    func transparentAreaAndCentralControlStillReceiveClicks() throws {
        var dismissals = 0
        let root = CleaningOverlayRootView(showsEndControl: true) { dismissals += 1 }
        root.frame = CGRect(x: 0, y: 0, width: 800, height: 400)
        root.startReveal(from: CGPoint(x: 5, y: 5), reduceMotion: false)
        #expect(root.subviews.first === root.backdropView,
                "The black reveal backdrop must remain behind the central exit control")
        let unrevealedHit = try #require(root.hitTest(CGPoint(x: 790, y: 390)))
        #expect(unrevealedHit === root, "The black layer's mask must not shrink the input region")
        let centerHit = try #require(root.hitTest(CGPoint(x: 400, y: 200)))
        #expect(centerHit !== root, "The central exit control must stay interactive")
        let fade = try #require(centerHit.layer?.animation(forKey: "screenCleaningExitFade") as? CABasicAnimation)
        #expect(fade.duration == CleaningOverlayRootView.revealDuration)
        #expect((fade.fromValue as? Float) == 0 && (fade.toValue as? Float) == 1)
        #expect(centerHit.layer?.opacity == 1, "Model opacity must remain 1 so hits and completion stay visible")
        root.finishReveal()
        #expect(centerHit.layer?.animation(forKey: "screenCleaningExitFade") == nil)
        root.startReveal(from: CGPoint(x: 5, y: 5), reduceMotion: true)
        #expect(centerHit.layer?.animation(forKey: "screenCleaningExitFade") == nil,
                "Reduce Motion must show the exit control immediately without fading")
        let event = try #require(NSEvent.mouseEvent(with: .leftMouseDown, location: .zero,
                                                    modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil,
                                                    eventNumber: 0, clickCount: 1, pressure: 1))
        unrevealedHit.mouseDown(with: event)
        centerHit.mouseDown(with: event)
        #expect(dismissals == 2)
    }

    @Test
    func cancellingRestartingAndResizingRemoveStaleAnimations() throws {
        let root = makeOverlay()
        root.startReveal(from: .zero, reduceMotion: false)
        let black = try #require(root.backdropView.layer)
        let cancelledMask = try #require(black.mask)
        root.finishReveal()
        root.finishReveal()
        #expect(black.mask == nil)
        #expect(cancelledMask.animationKeys()?.isEmpty != false)
        root.startReveal(from: CGPoint(x: 60, y: 30), reduceMotion: false)
        #expect(black.mask !== cancelledMask)
        #expect(black.mask?.animationKeys()?.count == 1)
        root.frame.size = CGSize(width: 100, height: 50)
        root.layout()
        #expect(black.mask == nil, "Display geometry changes must finish the reveal immediately")
        #expect(black.frame == root.bounds)
        try expectBlackPixels(black)
        root.startReveal(from: nil, reduceMotion: false)
        #expect(black.mask == nil, "Reentry without an interactive origin must remain immediate")
    }

    @Test
    func dismissAnimatesReverseCircleAndHonorsReduceMotion() throws {
        let root = CleaningOverlayRootView(showsEndControl: true, onClickToDismiss: {})
        root.frame = CGRect(x: 0, y: 0, width: 800, height: 400)
        root.startReveal(from: CGPoint(x: 20, y: 20), reduceMotion: false)
        let origin = CGPoint(x: 320, y: 180)
        root.startDismiss(to: origin, reduceMotion: false) {}
        let black = try #require(root.backdropView.layer)
        let mask = try #require(black.mask as? CAShapeLayer)
        let dismissAnim = try #require(mask.animation(forKey: "screenCleaningDismiss") as? CABasicAnimation)
        #expect(dismissAnim.duration == CleaningOverlayRootView.dismissDuration)
        let finalPath = try #require(mask.path)
        #expect(finalPath.boundingBoxOfPath.midX == origin.x)
        #expect(finalPath.boundingBoxOfPath.midY == origin.y)
        #expect(finalPath.boundingBoxOfPath.width < 1,
                "Dismiss model path must collapse to the click origin")
        let exitHit = try #require(root.hitTest(CGPoint(x: 400, y: 200)))
        let exitFade = try #require(exitHit.layer?.animation(forKey: "screenCleaningExitDismissFade") as? CABasicAnimation)
        #expect((exitFade.toValue as? Float) == 0)
        #expect(exitHit.layer?.opacity == 0)

        var completedImmediately = false
        root.startDismiss(to: origin, reduceMotion: true) {
            completedImmediately = true
        }
        #expect(completedImmediately, "Reduce Motion must finish dismiss immediately without animating")
        #expect(black.mask == nil)
    }

    private func makeOverlay() -> CleaningOverlayRootView {
        let root = CleaningOverlayRootView(showsEndControl: false, onClickToDismiss: {})
        root.frame = CGRect(x: 0, y: 0, width: 80, height: 40)
        return root
    }

    private func expectBlackPixels(_ layer: CALayer) throws {
        let context = try #require(CGContext(data: nil, width: Int(layer.bounds.width), height: Int(layer.bounds.height),
                                             bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                             bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        layer.render(in: context)
        let bytes = try #require(context.data?.assumingMemoryBound(to: UInt8.self))
        var isOpaqueBlack = true
        for y in 0..<context.height {
            for x in 0..<context.width {
                let offset = y * context.bytesPerRow + x * 4
                if bytes[offset] != 0 || bytes[offset + 1] != 0 || bytes[offset + 2] != 0 || bytes[offset + 3] != 255 {
                    isOpaqueBlack = false
                }
            }
        }
        #expect(isOpaqueBlack, "Every final pixel must be opaque black")
    }

    @Test
    func refreshesExistingOverlayWindowsBeforeAddingOrRemovingScreens() {
        #expect(
            Array(
                ScreenCleaningController.overlayWindowIndicesToUpdate(
                    existingCount: 2,
                    screenCount: 2
                )
            ) == [0, 1]
        )
        #expect(
            Array(
                ScreenCleaningController.overlayWindowIndicesToUpdate(
                    existingCount: 2,
                    screenCount: 3
                )
            ) == [0, 1]
        )
        #expect(
            Array(
                ScreenCleaningController.overlayWindowIndicesToUpdate(
                    existingCount: 3,
                    screenCount: 1
                )
            ) == [0]
        )
    }

    @Test
    func startsWhenEventTapWasInstalledEvenIfAccessibilityPreflightIsStale() {
        let result = ScreenCleaningController.keyboardCleaningStartResult(
            eventTapInstalled: true,
            hasAccessibilityAccess: false
        )

        #expect(result == .started)
    }

    @Test
    func reportsAccessibilityPermissionWhenEventTapCannotBeInstalled() {
        let result = ScreenCleaningController.keyboardCleaningStartResult(
            eventTapInstalled: false,
            hasAccessibilityAccess: false
        )

        #expect(result == .accessibilityPermissionRequired)
    }

    @Test
    func reportsRegistrationFailureWhenAccessibilityIsGrantedButEventTapFails() {
        let result = ScreenCleaningController.keyboardCleaningStartResult(
            eventTapInstalled: false,
            hasAccessibilityAccess: true
        )

        #expect(result == .registrationFailed)
    }

    @Test
    func keyboardCleaningEventMaskIncludesKeyAndSystemDefinedEvents() {
        // NX_SYSDEFINED is raw event type 14 and intentionally has no Swift enum case.
        for rawEventType in [UInt32(10), 11, 12, 14] {
            let eventBit = CGEventMask(1) << rawEventType
            #expect(ScreenCleaningController.keyboardCleaningEventMask & eventBit != 0)
        }
    }

    @Test
    func onlyAuxiliaryControlSystemEventsAreBlocked() throws {
        let auxiliaryControl = try #require(NSEvent.otherEvent(
            with: .systemDefined,
            location: .zero,
            modifierFlags: [],
            timestamp: 0,
            windowNumber: 0,
            context: nil,
            subtype: 8,
            data1: 0,
            data2: 0
        ))
        let powerKey = try #require(NSEvent.otherEvent(
            with: .systemDefined,
            location: .zero,
            modifierFlags: [],
            timestamp: 0,
            windowNumber: 0,
            context: nil,
            subtype: 1,
            data1: 0,
            data2: 0
        ))
        let auxiliaryMouse = try #require(NSEvent.otherEvent(
            with: .systemDefined,
            location: .zero,
            modifierFlags: [],
            timestamp: 0,
            windowNumber: 0,
            context: nil,
            subtype: 7,
            data1: 0,
            data2: 0
        ))

        #expect(ScreenCleaningController.shouldBlockSystemDefinedEvent(auxiliaryControl))
        #expect(!ScreenCleaningController.shouldBlockSystemDefinedEvent(powerKey))
        #expect(!ScreenCleaningController.shouldBlockSystemDefinedEvent(auxiliaryMouse))
    }
}
