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
}
