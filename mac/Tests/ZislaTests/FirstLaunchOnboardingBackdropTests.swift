import AppKit
import SwiftUI
import Testing
@testable import Zisla

@MainActor
struct FirstLaunchOnboardingBackdropTests {
    @Test(arguments: [ColorScheme.light, .dark])
    func nativeBackdropRemainsActiveBehindWindow(colorScheme: ColorScheme) {
        let view = FirstLaunchOnboardingBackdropView(frame: .zero)
        view.configure(material: .hudWindow, colorScheme: colorScheme, reduceTransparency: false)

        #expect(view.effectView.blendingMode == .behindWindow)
        #expect(view.effectView.state == .active)
        #expect(view.effectView.material == .hudWindow)
        #expect(!view.effectView.isHidden)
        #expect(!view.isOpaque)
        #expect(view.layer?.backgroundColor == nil)
        #expect(view.window == nil)
    }

    @Test(arguments: [ColorScheme.light, .dark])
    func reducedTransparencyCanBeEnabledAndRestored(colorScheme: ColorScheme) throws {
        let view = FirstLaunchOnboardingBackdropView(frame: .zero)
        view.configure(material: .hudWindow, colorScheme: colorScheme, reduceTransparency: false)
        view.configure(material: .hudWindow, colorScheme: colorScheme, reduceTransparency: true)

        #expect(view.effectView.isHidden)
        #expect(view.isOpaque)
        let fallback = try #require(view.layer?.backgroundColor)
        #expect(fallback.alpha == 1)
        var expected: CGColor?
        view.effectiveAppearance.performAsCurrentDrawingAppearance {
            expected = NSColor.windowBackgroundColor.cgColor
        }
        #expect(fallback == expected)

        view.configure(material: .hudWindow, colorScheme: colorScheme, reduceTransparency: false)
        #expect(!view.effectView.isHidden)
        #expect(!view.isOpaque)
        #expect(view.layer?.backgroundColor == nil)
        #expect(view.effectView.blendingMode == .behindWindow)
        #expect(view.effectView.state == .active)
        #expect(view.window == nil)
    }

    @Test(arguments: [false, true])
    func appearanceAndNavigationMaterialUpdateOnReusedView(reduceTransparency: Bool) throws {
        let view = FirstLaunchOnboardingBackdropView(frame: .zero)
        view.configure(material: .hudWindow, colorScheme: .light, reduceTransparency: reduceTransparency)
        #expect(view.effectView.appearance?.name == .aqua)
        let lightFallback = view.layer?.backgroundColor

        view.configure(material: .popover, colorScheme: .dark, reduceTransparency: reduceTransparency)
        #expect(view.appearance?.name == .darkAqua)
        #expect(view.effectView.appearance?.name == .darkAqua)
        #expect(view.effectView.material == .popover)
        #expect(view.effectView.state == .active)
        #expect(view.effectView.blendingMode == .behindWindow)
        #expect(view.effectView.isHidden == reduceTransparency)
        if reduceTransparency {
            let darkFallback = try #require(view.layer?.backgroundColor)
            #expect(darkFallback != lightFallback)
            #expect(darkFallback.alpha == 1)
        } else {
            #expect(view.layer?.backgroundColor == nil)
        }

        view.configure(material: .hudWindow, colorScheme: .light, reduceTransparency: reduceTransparency)
        #expect(view.effectView.appearance?.name == .aqua)
        #expect(view.effectView.material == .hudWindow)
        #expect(view.layer?.backgroundColor == lightFallback)
    }

    @Test(arguments: [false, true])
    func backdropDoesNotCapturePointerOrKeyboard(reduceTransparency: Bool) {
        let view = FirstLaunchOnboardingBackdropView(frame: CGRect(x: 0, y: 0, width: 800, height: 600))
        view.configure(material: .hudWindow, colorScheme: .light, reduceTransparency: reduceTransparency)

        #expect(view.hitTest(CGPoint(x: 400, y: 300)) == nil)
        #expect(view.hitTest(CGPoint(x: 0, y: 0)) == nil)
        #expect(!view.acceptsFirstResponder)
        #expect(!view.isAccessibilityElement())
        #expect(!view.effectView.isAccessibilityElement())
        #expect(view.window == nil)
    }

    @Test func atmosphereMapsEveryOnboardingPageInOrder() {
        #expect(FirstLaunchOnboardingAtmosphere.Stage(page: .greeting) == .morning)
        #expect(FirstLaunchOnboardingAtmosphere.Stage(page: .introduction) == .goldenHour)
        #expect(FirstLaunchOnboardingAtmosphere.Stage(page: .permissions) == .dusk)
        #expect(FirstLaunchOnboardingAtmosphere.Stage(page: .ready) == .night)
    }

    @Test(arguments: FirstLaunchOnboardingAtmosphere.Stage.allCases)
    func atmosphereMaintainsReadableLuminanceAcrossColorSchemes(stage: FirstLaunchOnboardingAtmosphere.Stage) {
        let light = FirstLaunchOnboardingAtmosphere.palette(for: stage, colorScheme: .light)
        let dark = FirstLaunchOnboardingAtmosphere.palette(for: stage, colorScheme: .dark)

        #expect(light.skyTop.luminance > 0.70)
        #expect(light.skyMiddle.luminance > 0.78)
        #expect(light.skyBottom.luminance > 0.70)

        #expect(dark.skyTop.luminance < 0.25)
        #expect(dark.skyMiddle.luminance < 0.26)
        #expect(dark.skyBottom.luminance < 0.24)
        #expect(light.botanicalOpacity >= 0.85)
        #expect(dark.botanicalOpacity >= 0.85)

        if stage == .night {
            #expect(light.starlightOpacity > 0)
            #expect(dark.starlightOpacity > 0)
        } else {
            #expect(light.starlightOpacity == 0)
            #expect(dark.starlightOpacity == 0)
        }
    }

    @Test func atmosphereBotanicalGardenDefinesClearFramingFlowers() {
        let flowers = FirstLaunchOnboardingAtmosphere.flowerSpecs
        #expect(flowers.count >= 20)
        #expect(Set(flowers.map(\.kind)) == Set(FirstLaunchOnboardingAtmosphere.FlowerKind.allCases))
        #expect(flowers.allSatisfy { $0.petalCount >= 5 && $0.bloomRadius >= 20 && $0.depthOpacity > 0.5 })
        #expect(flowers.contains { $0.anchorX < 0.2 })
        #expect(flowers.contains { $0.anchorX > 0.3 && $0.anchorX < 0.7 })
        #expect(flowers.contains { $0.anchorX > 0.8 })
        #expect(FirstLaunchOnboardingAtmosphere.foliageBlades.count >= 12)
        #expect(!FirstLaunchOnboardingAtmosphere.driftingPetals.isEmpty)
    }

    @Test func atmosphereInterpolatesSmoothlyAndHonorsAccessibility() {
        let morning = FirstLaunchOnboardingAtmosphere.palette(for: .morning, colorScheme: .light)
        let golden = FirstLaunchOnboardingAtmosphere.palette(for: .goldenHour, colorScheme: .light)
        let midpoint = FirstLaunchOnboardingAtmosphere.palette(forProgress: 0.5, colorScheme: .light)

        #expect(midpoint == morning.interpolated(to: golden, t: 0.5))
        #expect(FirstLaunchOnboardingAtmosphere.palette(forProgress: -1, colorScheme: .light) == morning)
        #expect(
            FirstLaunchOnboardingAtmosphere.palette(forProgress: 99, colorScheme: .dark)
                == FirstLaunchOnboardingAtmosphere.palette(for: .night, colorScheme: .dark)
        )

        let opaque = FirstLaunchOnboardingAtmosphere.palette(
            for: .goldenHour,
            colorScheme: .light,
            reduceTransparency: true,
            increasedContrast: false
        )
        #expect(opaque.skyOpacity == 1)

        let highContrast = FirstLaunchOnboardingAtmosphere.palette(
            for: .goldenHour,
            colorScheme: .light,
            reduceTransparency: false,
            increasedContrast: true
        )
        #expect(highContrast.glowOpacity < golden.glowOpacity)
        #expect(highContrast.shaftOpacity < golden.shaftOpacity)
        #expect(highContrast.botanicalOpacity < golden.botanicalOpacity)
        #expect(highContrast.skyOpacity > golden.skyOpacity)
    }

    @Test func gardenPointerClampsIgnoresInvalidSamplesAndDecaysIdleVelocity() {
        let pointer = FirstLaunchOnboardingGardenPointer()
        pointer.record(normalizedPoint: CGPoint(x: .nan, y: 0.5), at: 10)
        pointer.record(normalizedPoint: CGPoint(x: 0.5, y: .infinity), at: 10)
        #expect(pointer.snapshot(at: 10) == .empty)

        pointer.record(normalizedPoint: CGPoint(x: -0.5, y: 1.8), at: 10.0)
        #expect(pointer.snapshot(at: 10.0).pointer == CGPoint(x: 0, y: 1))

        for step in 1...10 {
            let t = 10.0 + Double(step) * 0.02
            pointer.record(normalizedPoint: CGPoint(x: Double(step) / 20.0, y: 0.72), at: t)
        }
        let active = pointer.snapshot(at: 10.2)
        #expect(active.velocity.dx > 0)

        let paused = pointer.snapshot(at: 10.5)
        #expect(paused.velocity == .zero)

        pointer.reset()
        #expect(pointer.snapshot(at: 10.5) == .empty)
    }

    @Test func gardenSpringFieldBendsWithBrushDirectionNeverSnapsAtCenterAndRecovers() {
        let size = CGSize(width: 1200, height: 800)
        let targetIndex = 1 // Left hydrangea near (0.142, 0.69)
        let spec = FirstLaunchOnboardingAtmosphere.flowerSpecs[targetIndex]
        let centerX = spec.anchorX + spec.lean
        let centerY = 1.0 - spec.stemHeight

        var field = FirstLaunchOnboardingGardenInteraction.SpringField()
        // Normal human trackpad sweep (~420 px/s) left-to-right directly across the flower's center.
        for step in 0..<8 {
            let x = centerX - 0.03 + Double(step) * 0.008
            let snap = FirstLaunchOnboardingGardenInteraction.Snapshot(
                pointer: CGPoint(x: x, y: centerY),
                velocity: CGVector(dx: 0.35, dy: 0)
            )
            field.step(dt: 1.0 / 60.0, size: size, snapshot: snap, reduceMotion: false)
        }

        let duringSweep = field.flowerResponse(at: targetIndex)
        #expect(duringSweep.offsetX > 4.0 && duringSweep.offsetX <= 22,
                "Normal-speed left-to-right sweep must visibly bend the flower rightward without snapping backward")
        #expect(abs(duringSweep.offsetY) <= 8)
        #expect(duringSweep.rotation > 0.04 && duringSweep.rotation <= 0.22)

        // Continue past center: must stay smoothly rightward rather than inverting abruptly.
        for step in 0..<3 {
            let x = centerX + 0.035 + Double(step) * 0.008
            let snap = FirstLaunchOnboardingGardenInteraction.Snapshot(
                pointer: CGPoint(x: x, y: centerY),
                velocity: CGVector(dx: 0.35, dy: 0)
            )
            field.step(dt: 1.0 / 60.0, size: size, snapshot: snap, reduceMotion: false)
        }
        #expect(field.flowerResponse(at: targetIndex).offsetX > 0)

        // Release pointer: spring must smoothly recover back to rest.
        for _ in 0..<150 {
            field.step(dt: 1.0 / 60.0, size: size, snapshot: .empty, reduceMotion: false)
        }
        #expect(abs(field.flowerResponse(at: targetIndex).offsetX) < 0.25)

        // Extreme sweep stays smoothly bounded by softLimit for both flowers and blades.
        let extreme = FirstLaunchOnboardingGardenInteraction.Snapshot(
            pointer: CGPoint(x: centerX, y: 0.85),
            velocity: CGVector(dx: 8.0, dy: -6.0)
        )
        for _ in 0..<25 {
            field.step(dt: 1.0 / 60.0, size: size, snapshot: extreme, reduceMotion: false)
        }
        for idx in FirstLaunchOnboardingAtmosphere.flowerSpecs.indices {
            let r = field.flowerResponse(at: idx)
            #expect(abs(r.offsetX) <= 22 && abs(r.offsetY) <= 8 && abs(r.rotation) <= 0.22)
        }
        for idx in FirstLaunchOnboardingAtmosphere.foliageBlades.indices {
            let r = field.bladeResponse(at: idx)
            #expect(abs(r.offsetX) <= 24 && abs(r.offsetY) <= 6 && abs(r.rotation) <= 0.24)
        }

        // Reduce Motion resets all spring state immediately.
        field.step(dt: 1.0 / 60.0, size: size, snapshot: extreme, reduceMotion: true)
        #expect(field.flowerResponse(at: targetIndex) == .zero)
    }

    @Test func pointerObserverViewEnablesWindowMouseMovedAndStaysPassive() {
        let pointer = FirstLaunchOnboardingGardenPointer()
        let observer = FirstLaunchOnboardingPointerObserverView(pointer: pointer)
        observer.frame = CGRect(x: 0, y: 0, width: 1200, height: 800)

        let window = NSWindow(
            contentRect: CGRect(x: 0, y: 0, width: 1200, height: 800),
            styleMask: .borderless,
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        window.acceptsMouseMovedEvents = false
        window.contentView = observer
        defer {
            observer.stopMonitoring()
            window.contentView = nil
            window.close()
        }

        #expect(window.acceptsMouseMovedEvents,
                "Onboarding pointer observer must enable mouseMoved delivery on borderless windows")
        #expect(observer.isFlipped)
        #expect(observer.hitTest(CGPoint(x: 150, y: 650)) == nil)
        #expect(!observer.acceptsFirstResponder)
        #expect(!observer.isAccessibilityElement())
    }

    @Test(arguments: [ColorScheme.light, .dark])
    func gardenCanvasVisiblyRespondsToHoverAndFreezesUnderReduceMotion(colorScheme: ColorScheme) throws {
        let hoverPoint = CGPoint(x: 0.11, y: 0.72)
        let hoverSnapshot = FirstLaunchOnboardingGardenInteraction.Snapshot(
            pointer: hoverPoint,
            velocity: CGVector(dx: 1.6, dy: -0.2)
        )

        let resting = try canvasPixels(colorScheme: colorScheme, snapshot: .empty, reduceMotion: false)
        let hovered = try canvasPixels(colorScheme: colorScheme, snapshot: hoverSnapshot, reduceMotion: false)
        #expect(maximumPixelDifference(resting, hovered) > 8,
                "Brushing over the garden must visibly bend flowers in \(colorScheme)")

        let frozenResting = try canvasPixels(colorScheme: colorScheme, snapshot: .empty, reduceMotion: true)
        let frozenHovered = try canvasPixels(colorScheme: colorScheme, snapshot: hoverSnapshot, reduceMotion: true)
        #expect(maximumPixelDifference(frozenResting, frozenHovered) <= 1,
                "Reduce Motion must freeze interactive garden feedback in \(colorScheme)")
    }

    private func canvasPixels(
        colorScheme: ColorScheme,
        snapshot: FirstLaunchOnboardingGardenInteraction.Snapshot,
        reduceMotion: Bool
    ) throws -> Data {
        let bg: Color = colorScheme == .dark ? Color(white: 0.12) : .white
        let renderer = ImageRenderer(
            content: FirstLaunchOnboardingAtmosphereCanvas(
                stageProgress: 0,
                colorScheme: colorScheme,
                reduceMotion: reduceMotion,
                reduceTransparency: true,
                increasedContrast: false,
                staticSnapshot: snapshot,
                staticTime: 10.0
            )
            .frame(width: 480, height: 320)
            .background(bg)
            .environment(\.colorScheme, colorScheme)
        )
        renderer.scale = 1
        let image = try #require(renderer.cgImage)
        return try #require(image.dataProvider?.data) as Data
    }

    private func maximumPixelDifference(_ first: Data, _ second: Data) -> Int {
        zip(first, second).map { abs(Int($0) - Int($1)) }.max() ?? 0
    }
}
