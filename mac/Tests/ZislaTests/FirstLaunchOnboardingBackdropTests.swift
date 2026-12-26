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

    @Test func gardenPointerClampsIgnoresInvalidSamplesCapsAndExpiresImpulses() {
        let pointer = FirstLaunchOnboardingGardenPointer()
        pointer.record(normalizedPoint: CGPoint(x: .nan, y: 0.5), at: 10)
        pointer.record(normalizedPoint: CGPoint(x: 0.5, y: .infinity), at: 10)
        #expect(pointer.snapshot(at: 10) == .empty)

        pointer.record(normalizedPoint: CGPoint(x: -0.5, y: 1.8), at: 10.0)
        #expect(pointer.snapshot(at: 10.0).pointer == CGPoint(x: 0, y: 1))

        for step in 1...30 {
            let t = 10.0 + Double(step) * 0.03
            pointer.record(normalizedPoint: CGPoint(x: Double(step) / 30.0, y: 0.72), at: t)
        }
        let active = pointer.snapshot(at: 10.9)
        #expect(active.impulses.count <= FirstLaunchOnboardingGardenInteraction.maxImpulses)
        #expect(!active.impulses.isEmpty)
        #expect(active.velocity.dx > 0)

        let paused = pointer.snapshot(at: 11.2)
        #expect(paused.velocity == .zero)

        let expired = pointer.snapshot(at: 10.9 + FirstLaunchOnboardingGardenInteraction.impulseLifetime + 0.01)
        #expect(expired.impulses.isEmpty)

        pointer.reset()
        #expect(pointer.snapshot(at: 10.9) == .empty)
    }

    @Test func flowerResponseReactsToHoverReboundsAndHonorsReduceMotion() {
        let size = CGSize(width: 1200, height: 800)
        let anchor = CGPoint(x: 160, y: 816)
        let tip = CGPoint(x: 190, y: 580)
        let hover = FirstLaunchOnboardingGardenInteraction.Snapshot(
            pointer: CGPoint(x: 140.0 / 1200.0, y: 575.0 / 800.0),
            velocity: CGVector(dx: 1.4, dy: -0.2),
            impulses: []
        )

        let response = FirstLaunchOnboardingGardenInteraction.flowerResponse(
            anchor: anchor,
            tip: tip,
            size: size,
            snapshot: hover,
            time: 10.0,
            reduceMotion: false
        )
        #expect(response.offsetX > 0 && response.offsetX <= 10)
        #expect(abs(response.offsetY) <= 4)
        #expect(response.bloomScale > 1.01 && response.bloomScale <= 1.06)
        #expect(response.glowIntensity > 0.10 && response.glowIntensity <= 0.55)
        #expect(abs(response.rotation) > 0.01 && abs(response.rotation) <= 0.09)

        let far = FirstLaunchOnboardingGardenInteraction.Snapshot(
            pointer: CGPoint(x: 0.9, y: 0.1),
            velocity: .zero,
            impulses: []
        )
        #expect(FirstLaunchOnboardingGardenInteraction.flowerResponse(
            anchor: anchor,
            tip: tip,
            size: size,
            snapshot: far,
            time: 10.0,
            reduceMotion: false
        ) == .zero)

        #expect(FirstLaunchOnboardingGardenInteraction.flowerResponse(
            anchor: anchor,
            tip: tip,
            size: size,
            snapshot: hover,
            time: 10.0,
            reduceMotion: true
        ) == .zero)

        let waveSnapshot = FirstLaunchOnboardingGardenInteraction.Snapshot(
            pointer: nil,
            velocity: .zero,
            impulses: [.init(point: CGPoint(x: 190.0 / 1200.0, y: 580.0 / 800.0), velocity: CGVector(dx: 2.0, dy: 0), timestamp: 10.0)]
        )
        let earlyWave = FirstLaunchOnboardingGardenInteraction.flowerResponse(
            anchor: anchor,
            tip: tip,
            size: size,
            snapshot: waveSnapshot,
            time: 10.05,
            reduceMotion: false
        )
        let reboundWave = FirstLaunchOnboardingGardenInteraction.flowerResponse(
            anchor: anchor,
            tip: tip,
            size: size,
            snapshot: waveSnapshot,
            time: 10.49,
            reduceMotion: false
        )
        let decayedWave = FirstLaunchOnboardingGardenInteraction.flowerResponse(
            anchor: anchor,
            tip: tip,
            size: size,
            snapshot: waveSnapshot,
            time: 11.2,
            reduceMotion: false
        )
        #expect(earlyWave.offsetX > 0)
        #expect(reboundWave.offsetX < 0, "Impulse wave must oscillate through a damped spring rebound")
        #expect(decayedWave == .zero)

        let saturatedSnapshot = FirstLaunchOnboardingGardenInteraction.Snapshot(
            pointer: CGPoint(x: 165.0 / 1200.0, y: 575.0 / 800.0),
            velocity: CGVector(dx: 5.0, dy: -4.0),
            impulses: (0..<FirstLaunchOnboardingGardenInteraction.maxImpulses).map { idx in
                .init(
                    point: CGPoint(x: 185.0 / 1200.0, y: 580.0 / 800.0),
                    velocity: CGVector(dx: 6.0, dy: -4.0),
                    timestamp: 10.0 - Double(idx) * 0.01
                )
            }
        )
        let saturated = FirstLaunchOnboardingGardenInteraction.flowerResponse(
            anchor: anchor,
            tip: tip,
            size: size,
            snapshot: saturatedSnapshot,
            time: 10.02,
            reduceMotion: false
        )
        #expect(abs(saturated.offsetX) <= 10)
        #expect(abs(saturated.offsetY) <= 4)
        #expect(abs(saturated.rotation) <= 0.09)
        #expect(saturated.bloomScale <= 1.06)
        #expect(saturated.glowIntensity <= 0.55)

        let bladeSaturated = FirstLaunchOnboardingGardenInteraction.bladeResponse(
            base: anchor,
            tip: tip,
            size: size,
            snapshot: saturatedSnapshot,
            time: 10.02,
            reduceMotion: false
        )
        #expect(abs(bladeSaturated.offsetX) <= 11)
        #expect(abs(bladeSaturated.offsetY) <= 3.5)
        #expect(abs(bladeSaturated.rotation) <= 0.10)
        #expect(bladeSaturated.glowIntensity <= 0.45)
    }

    @Test func brushedPetalsRequireSweepNearFlowersAndFadeOut() {
        let size = CGSize(width: 1200, height: 800)
        let flower = FirstLaunchOnboardingAtmosphere.flowerSpecs[0]
        let near = CGPoint(x: flower.anchorX + flower.lean, y: 1.0 - flower.stemHeight)

        let fastSweep = FirstLaunchOnboardingGardenInteraction.Snapshot(
            pointer: near,
            velocity: CGVector(dx: 1.2, dy: -0.2),
            impulses: [.init(point: near, velocity: CGVector(dx: 1.2, dy: -0.2), timestamp: 10.0)]
        )
        let petals = FirstLaunchOnboardingGardenInteraction.brushedPetals(
            flowers: FirstLaunchOnboardingAtmosphere.flowerSpecs,
            size: size,
            snapshot: fastSweep,
            time: 10.25,
            reduceMotion: false
        )
        #expect(!petals.isEmpty)
        #expect(petals.count <= FirstLaunchOnboardingGardenInteraction.maxBrushedPetals)
        #expect(petals.allSatisfy { $0.opacity > 0 && $0.opacity <= 1 })

        let faded = FirstLaunchOnboardingGardenInteraction.brushedPetals(
            flowers: FirstLaunchOnboardingAtmosphere.flowerSpecs,
            size: size,
            snapshot: fastSweep,
            time: 10.0 + FirstLaunchOnboardingGardenInteraction.brushedPetalLifetime + 0.1,
            reduceMotion: false
        )
        #expect(faded.isEmpty)

        let gentleHover = FirstLaunchOnboardingGardenInteraction.Snapshot(
            pointer: near,
            velocity: CGVector(dx: 0.25, dy: 0),
            impulses: [.init(point: near, velocity: CGVector(dx: 0.25, dy: 0), timestamp: 10.0)]
        )
        #expect(FirstLaunchOnboardingGardenInteraction.brushedPetals(
            flowers: FirstLaunchOnboardingAtmosphere.flowerSpecs,
            size: size,
            snapshot: gentleHover,
            time: 10.25,
            reduceMotion: false
        ).isEmpty)

        #expect(FirstLaunchOnboardingGardenInteraction.brushedPetals(
            flowers: FirstLaunchOnboardingAtmosphere.flowerSpecs,
            size: size,
            snapshot: fastSweep,
            time: 10.25,
            reduceMotion: true
        ).isEmpty)
    }

    @Test func pointerObserverViewIsFlippedPassiveAndAccessibleHidden() {
        let pointer = FirstLaunchOnboardingGardenPointer()
        let observer = FirstLaunchOnboardingPointerObserverView(pointer: pointer)
        observer.frame = CGRect(x: 0, y: 0, width: 1200, height: 800)

        #expect(observer.isFlipped)
        #expect(observer.hitTest(CGPoint(x: 150, y: 650)) == nil)
        #expect(!observer.acceptsFirstResponder)
        #expect(!observer.isAccessibilityElement())
        observer.stopMonitoring()
    }

    @Test(arguments: [ColorScheme.light, .dark])
    func gardenCanvasVisiblyRespondsToHoverAndFreezesUnderReduceMotion(colorScheme: ColorScheme) throws {
        let hoverPoint = CGPoint(x: 0.11, y: 0.72)
        let hoverSnapshot = FirstLaunchOnboardingGardenInteraction.Snapshot(
            pointer: hoverPoint,
            velocity: CGVector(dx: 1.5, dy: -0.3),
            impulses: [.init(point: hoverPoint, velocity: CGVector(dx: 1.5, dy: -0.3), timestamp: 9.85)]
        )

        let resting = try canvasPixels(colorScheme: colorScheme, snapshot: .empty, reduceMotion: false)
        let hovered = try canvasPixels(colorScheme: colorScheme, snapshot: hoverSnapshot, reduceMotion: false)
        #expect(maximumPixelDifference(resting, hovered) > 8,
                "Hovering over the garden must visibly animate flowers and light in \(colorScheme)")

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
