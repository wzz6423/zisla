import AppKit
import Combine
import QuartzCore
import SwiftUI
import Testing

@testable import Zisla

@MainActor
struct BorderBeamLiveAnimationTests {
    @Test
    func liveOverlayInstallsAnimationsOnAttachAfterLayoutAndAfterReattach() throws {
        let model = BeamTestModel(reduceTransparency: false)
        let hostingView = makeHostingView(model: model)
        let window = makeWindow()
        defer {
            window.contentView = nil
            window.close()
        }

        // Lay out while detached so configure runs before window != nil, exposing viewDidMoveToWindow bugs.
        hostingView.layoutSubtreeIfNeeded()
        flushMainLoop()

        window.contentView = hostingView
        hostingView.layoutSubtreeIfNeeded()
        flushMainLoop()

        let layers = try #require(findBeamShapeLayers(in: hostingView))
        #expect(layers[1].animation(forKey: "borderBeamHalo") != nil)
        #expect(layers[2].animation(forKey: "borderBeamBody") != nil)
        #expect(layers[3].animation(forKey: "borderBeamHead") != nil)

        // Detach must clear animations; re-attach must restore all three without requiring a SwiftUI reconfigure.
        window.contentView = nil
        flushMainLoop()
        #expect(layers[1].animation(forKey: "borderBeamHalo") == nil)
        #expect(layers[2].animation(forKey: "borderBeamBody") == nil)
        #expect(layers[3].animation(forKey: "borderBeamHead") == nil)

        window.contentView = hostingView
        hostingView.layoutSubtreeIfNeeded()
        flushMainLoop()
        let reattachedLayers = try #require(findBeamShapeLayers(in: hostingView))
        #expect(reattachedLayers[1].animation(forKey: "borderBeamHalo") != nil)
        #expect(reattachedLayers[2].animation(forKey: "borderBeamBody") != nil)
        #expect(reattachedLayers[3].animation(forKey: "borderBeamHead") != nil)
    }

    @Test
    func liveStrokeAnimationsAlignLeadingEdgeAcrossHaloBodyAndHead() throws {
        let arcFraction = 0.28
        let model = BeamTestModel(reduceTransparency: false, arcFraction: arcFraction)
        let hostingView = makeHostingView(model: model)
        let window = makeWindow()
        defer {
            window.contentView = nil
            window.close()
        }

        // Attach before first layout so configure executes with window != nil, isolating stroke alignment.
        window.contentView = hostingView
        hostingView.layoutSubtreeIfNeeded()
        flushMainLoop()

        let layers = try #require(findBeamShapeLayers(in: hostingView))
        let haloRange = try strokeAnimationRange(on: layers[1], key: "borderBeamHalo")
        let bodyRange = try strokeAnimationRange(on: layers[2], key: "borderBeamBody")
        let headRange = try strokeAnimationRange(on: layers[3], key: "borderBeamHead")

        let expectedEndFrom = arcFraction * 0.5
        let expectedEndTo = 0.5 + expectedEndFrom
        for range in [haloRange, bodyRange, headRange] {
            #expect(abs(range.endFrom - expectedEndFrom) < 0.0001)
            #expect(abs(range.endTo - expectedEndTo) < 0.0001)
        }

        #expect(abs(haloRange.startFrom - 0) < 0.0001)
        #expect(abs(bodyRange.startFrom - arcFraction * 0.28 * 0.5) < 0.0001)
        #expect(abs(headRange.startFrom - arcFraction * 0.70 * 0.5) < 0.0001)
        #expect(headRange.startFrom > bodyRange.startFrom)
        #expect(bodyRange.startFrom > haloRange.startFrom)
        #expect(headRange.startTo > bodyRange.startTo)
        #expect(bodyRange.startTo > haloRange.startTo)
    }

    @Test
    func togglingReduceTransparencyLiveUpdatesHaloAnimation() throws {
        let model = BeamTestModel(reduceTransparency: true)
        let hostingView = makeHostingView(model: model)
        let window = makeWindow()
        defer {
            window.contentView = nil
            window.close()
        }

        window.contentView = hostingView
        hostingView.layoutSubtreeIfNeeded()
        flushMainLoop()

        let initialLayers = try #require(findBeamShapeLayers(in: hostingView))
        #expect(initialLayers[1].animation(forKey: "borderBeamHalo") == nil)
        #expect(initialLayers[2].animation(forKey: "borderBeamBody") != nil)
        #expect(initialLayers[3].animation(forKey: "borderBeamHead") != nil)

        model.reduceTransparency = false
        hostingView.layoutSubtreeIfNeeded()
        flushMainLoop()

        let softLayers = try #require(findBeamShapeLayers(in: hostingView))
        #expect(ObjectIdentifier(softLayers[1]) == ObjectIdentifier(initialLayers[1]))
        #expect(!softLayers[1].isHidden)
        #expect(softLayers[1].animation(forKey: "borderBeamHalo") != nil)
        #expect(softLayers[2].animation(forKey: "borderBeamBody") != nil)
        #expect(softLayers[3].animation(forKey: "borderBeamHead") != nil)

        model.reduceTransparency = true
        hostingView.layoutSubtreeIfNeeded()
        flushMainLoop()

        let solidLayers = try #require(findBeamShapeLayers(in: hostingView))
        #expect(ObjectIdentifier(solidLayers[1]) == ObjectIdentifier(initialLayers[1]))
        #expect(solidLayers[1].isHidden)
        #expect(solidLayers[1].animation(forKey: "borderBeamHalo") == nil)
        #expect(solidLayers[2].animation(forKey: "borderBeamBody") != nil)
        #expect(solidLayers[3].animation(forKey: "borderBeamHead") != nil)
    }

    @Test
    func applyStrokeAnimationClampsPhaseOffsetAndAlignsRegionSelectorFractions() throws {
        let layer = CAShapeLayer()

        for invalidOffset in [Double.nan, .infinity, -.infinity, -0.5] {
            BorderBeamGeometry.applyStrokeAnimation(
                to: layer,
                arcFraction: 0.28,
                duration: 2.0,
                key: "invalidOffset",
                phaseOffsetFraction: invalidOffset
            )
            let range = try strokeAnimationRange(on: layer, key: "invalidOffset")
            #expect(range.startFrom.isFinite && range.startTo.isFinite)
            #expect(range.endFrom.isFinite && range.endTo.isFinite)
            #expect(abs(range.startFrom - 0) < 0.0001)
            #expect(abs(range.startTo - 0.5) < 0.0001)
            #expect(abs(range.endFrom - 0.14) < 0.0001)
            #expect(abs(range.endTo - 0.64) < 0.0001)
        }

        // Oversized offset must clamp to `1 - clampedArc` so doubled-path strokes stay inside [0, 1].
        BorderBeamGeometry.applyStrokeAnimation(
            to: layer,
            arcFraction: 0.28,
            duration: 2.0,
            key: "oversizedOffset",
            phaseOffsetFraction: 0.95
        )
        let clamped = try strokeAnimationRange(on: layer, key: "oversizedOffset")
        #expect(abs(clamped.startFrom - 0.36) < 0.0001)
        #expect(abs(clamped.startTo - 0.86) < 0.0001)
        #expect(abs(clamped.endFrom - 0.50) < 0.0001)
        #expect(abs(clamped.endTo - 1.00) < 0.0001)

        // ScreenRecordingRegionSelector uses (0.28, 0), (0.20, 0.08), (0.08, 0.20) so all ends align at 0.14 -> 0.64.
        let regionSpecs: [(key: String, arc: Double, offset: Double)] = [
            ("regionBeamHalo", 0.28, 0),
            ("regionBeamBody", 0.20, 0.08),
            ("regionBeamHead", 0.08, 0.20),
        ]
        var regionStarts: [Double] = []
        for spec in regionSpecs {
            BorderBeamGeometry.applyStrokeAnimation(
                to: layer,
                arcFraction: spec.arc,
                duration: 2.0,
                key: spec.key,
                phaseOffsetFraction: spec.offset
            )
            let range = try strokeAnimationRange(on: layer, key: spec.key)
            #expect(abs(range.endFrom - 0.14) < 0.0001)
            #expect(abs(range.endTo - 0.64) < 0.0001)
            regionStarts.append(range.startFrom)
        }
        #expect(regionStarts[2] > regionStarts[1])
        #expect(regionStarts[1] > regionStarts[0])
    }

    // MARK: - Helpers

    private struct StrokeRange {
        let startFrom: Double
        let startTo: Double
        let endFrom: Double
        let endTo: Double
    }

    private final class BeamTestModel: ObservableObject {
        @Published var reduceTransparency: Bool
        let arcFraction: Double

        init(reduceTransparency: Bool, arcFraction: Double = 0.28) {
            self.reduceTransparency = reduceTransparency
            self.arcFraction = arcFraction
        }
    }

    private struct BeamHostWrapper: View {
        @ObservedObject var model: BeamTestModel

        var body: some View {
            BorderBeamOverlay(
                shape: RoundedRectangle(cornerRadius: 12),
                arcFraction: model.arcFraction,
                duration: 2.0,
                staticTime: nil
            )
            .frame(width: 160, height: 100)
            .environment(\._accessibilityReduceMotion, false)
            .environment(\._accessibilityReduceTransparency, model.reduceTransparency)
        }
    }

    private func makeHostingView(model: BeamTestModel) -> NSHostingView<BeamHostWrapper> {
        let view = NSHostingView(rootView: BeamHostWrapper(model: model))
        view.frame = CGRect(x: 0, y: 0, width: 160, height: 100)
        return view
    }

    private func makeWindow() -> NSWindow {
        let window = NSWindow(
            contentRect: CGRect(x: 0, y: 0, width: 160, height: 100),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        return window
    }

    private func flushMainLoop() {
        CATransaction.flush()
        RunLoop.main.run(until: Date())
        CATransaction.flush()
    }

    private func findBeamShapeLayers(in view: NSView) -> [CAShapeLayer]? {
        if let sublayers = view.layer?.sublayers,
           sublayers.count == 4,
           let shapeLayers = sublayers as? [CAShapeLayer] {
            return shapeLayers
        }
        for subview in view.subviews {
            if let found = findBeamShapeLayers(in: subview) {
                return found
            }
        }
        return nil
    }

    private func strokeAnimationRange(on layer: CAShapeLayer, key: String) throws -> StrokeRange {
        let group = try #require(layer.animation(forKey: key) as? CAAnimationGroup)
        let animations = try #require(group.animations)
        let startAnim = try #require(
            animations.compactMap { $0 as? CABasicAnimation }.first { $0.keyPath == "strokeStart" }
        )
        let endAnim = try #require(
            animations.compactMap { $0 as? CABasicAnimation }.first { $0.keyPath == "strokeEnd" }
        )
        return StrokeRange(
            startFrom: try #require((startAnim.fromValue as? NSNumber)?.doubleValue),
            startTo: try #require((startAnim.toValue as? NSNumber)?.doubleValue),
            endFrom: try #require((endAnim.fromValue as? NSNumber)?.doubleValue),
            endTo: try #require((endAnim.toValue as? NSNumber)?.doubleValue)
        )
    }
}
