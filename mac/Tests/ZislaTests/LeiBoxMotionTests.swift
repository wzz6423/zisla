import AVFoundation
import AppKit
import SwiftUI
import Testing
import ZislaCore

@testable import Zisla

@MainActor
struct LeiBoxMotionTests {
    // MARK: - Border Beam

    @Test
    func borderBeamPhaseWrapsAndGuardsInvalidInputs() {
        #expect(abs(BorderBeamGeometry.phase(at: 0, duration: 2.0) - 0) < 0.0001)
        #expect(abs(BorderBeamGeometry.phase(at: 0.5, duration: 2.0) - 0.25) < 0.0001)
        #expect(abs(BorderBeamGeometry.phase(at: 2.5, duration: 2.0) - 0.25) < 0.0001)
        #expect(abs(BorderBeamGeometry.phase(at: -0.5, duration: 2.0) - 0.75) < 0.0001)
        for invalid in [Double.nan, .infinity, -.infinity] {
            #expect(BorderBeamGeometry.phase(at: invalid, duration: 2.0) == 0)
            #expect(BorderBeamGeometry.phase(at: 1.0, duration: invalid) == 0)
        }
        #expect(BorderBeamGeometry.phase(at: 1.0, duration: 0) == 0)
        #expect(BorderBeamGeometry.phase(at: 1.0, duration: -2.0) == 0)
    }

    @Test
    func borderBeamTrimSegmentsSplitCleanlyAcrossTheSeam() {
        let single = BorderBeamGeometry.trimSegments(phase: 0.2, arcFraction: 0.3)
        #expect(single.count == 1)
        #expect(abs(single[0].start - 0.2) < 0.0001)
        #expect(abs(single[0].end - 0.5) < 0.0001)

        let wrapped = BorderBeamGeometry.trimSegments(phase: 0.85, arcFraction: 0.3)
        #expect(wrapped.count == 2)
        #expect(abs(wrapped[0].start - 0.85) < 0.0001)
        #expect(abs(wrapped[0].end - 1.0) < 0.0001)
        #expect(abs(wrapped[1].start - 0.0) < 0.0001)
        #expect(abs(wrapped[1].end - 0.15) < 0.0001)

        let negativeWrapped = BorderBeamGeometry.trimSegments(phase: -0.1, arcFraction: 0.25)
        #expect(negativeWrapped.count == 2)
        #expect(abs(negativeWrapped[0].start - 0.9) < 0.0001)
        #expect(abs(negativeWrapped[1].end - 0.15) < 0.0001)

        let full = BorderBeamGeometry.trimSegments(phase: 0.4, arcFraction: 1.4)
        #expect(full == [BorderBeamGeometry.TrimSegment(start: 0, end: 1)])
        #expect(BorderBeamGeometry.trimSegments(phase: 0.2, arcFraction: 0).isEmpty)
        #expect(BorderBeamGeometry.trimSegments(phase: .nan, arcFraction: 0.3).isEmpty)
        #expect(BorderBeamGeometry.trimSegments(phase: 0.2, arcFraction: .infinity).isEmpty)
    }

    @Test
    func borderBeamPerimeterSamplesAllFourClockwiseEdges() {
        let rect = CGRect(x: 10, y: 20, width: 100, height: 100)
        #expect(BorderBeamGeometry.perimeterPoint(at: 0.0, in: rect) == CGPoint(x: 10, y: 20))
        #expect(BorderBeamGeometry.perimeterPoint(at: 0.25, in: rect) == CGPoint(x: 110, y: 20))
        #expect(BorderBeamGeometry.perimeterPoint(at: 0.50, in: rect) == CGPoint(x: 110, y: 120))
        #expect(BorderBeamGeometry.perimeterPoint(at: 0.75, in: rect) == CGPoint(x: 10, y: 120))
        #expect(BorderBeamGeometry.perimeterPoint(at: -0.25, in: rect) == CGPoint(x: 10, y: 120))

        let polyline = BorderBeamGeometry.perimeterPolyline(in: rect, phase: 0.1, arcFraction: 0.3, steps: 10)
        #expect(polyline.count == 11)
        #expect(BorderBeamGeometry.perimeterPolyline(in: .zero, phase: 0.1, arcFraction: 0.3).isEmpty)
        #expect(BorderBeamGeometry.perimeterPolyline(in: rect, phase: 0.1, arcFraction: 0.3, steps: 1).isEmpty)
        #expect(BorderBeamGeometry.perimeterPolyline(in: rect, phase: .nan, arcFraction: 0.3).isEmpty)
    }

    @Test
    func borderBeamOverlayAnimatesRespectsAccessibilityAndDistinguishesPalettes() throws {
        let early = try renderBorderBeam(palette: .accent, time: 0.1, reduceMotion: false, reduceTransparency: false)
        let later = try renderBorderBeam(palette: .accent, time: 1.2, reduceMotion: false, reduceTransparency: false)
        #expect(maximumPixelDifference(early, later) > 25, "Beam must travel visibly around the border")

        let frozenA = try renderBorderBeam(palette: .accent, time: 0.1, reduceMotion: true, reduceTransparency: false)
        let frozenB = try renderBorderBeam(palette: .accent, time: 1.2, reduceMotion: true, reduceTransparency: false)
        #expect(maximumPixelDifference(frozenA, frozenB) <= 1, "Reduce Motion must freeze border beam pixels")

        let solidA = try renderBorderBeam(palette: .ocean, time: 0.4, reduceMotion: false, reduceTransparency: true)
        let softA = try renderBorderBeam(palette: .ocean, time: 0.4, reduceMotion: false, reduceTransparency: false)
        #expect(maximumPixelDifference(solidA, softA) > 4, "Reduce Transparency must disable blur bloom")

        let palettes: [BorderBeamPalette] = [.accent, .spectrum, .ocean, .emerald]
        let renders = try palettes.map {
            ($0, try renderBorderBeam(palette: $0, time: 0.4, reduceMotion: false, reduceTransparency: false))
        }
        for i in renders.indices {
            for j in (i + 1)..<renders.count {
                #expect(maximumPixelDifference(renders[i].1, renders[j].1) > 10,
                        "Palettes \(renders[i].0) and \(renders[j].0) must differ visually")
            }
        }
    }

    // MARK: - Bounding Box Resize

    @Test
    func boundingBoxMorphVerticesInterpolateRotateAndClamp() {
        #expect(BoundingBoxResizeGeometry.squareVertices.count == 10)
        #expect(BoundingBoxResizeGeometry.arrowVertices.count == 10)

        let resting = BoundingBoxResizeGeometry.morphVertices(morph: 0, angleRadians: .pi / 4)
        #expect(resting == BoundingBoxResizeGeometry.squareVertices)

        let horizontalArrow = BoundingBoxResizeGeometry.morphVertices(morph: 1, angleRadians: 0)
        #expect(horizontalArrow[0].x == -11 && horizontalArrow[5].x == 11)

        let verticalArrow = BoundingBoxResizeGeometry.morphVertices(morph: 1, angleRadians: .pi / 2)
        #expect(abs(verticalArrow[0].y + 11) < 0.001 && abs(verticalArrow[5].y - 11) < 0.001)

        let guarded = BoundingBoxResizeGeometry.morphVertices(morph: .nan, angleRadians: .infinity, scale: .nan)
        #expect(guarded == BoundingBoxResizeGeometry.squareVertices)

        let squarePath = BoundingBoxResizeGeometry.morphCGPath(morph: 0, angleRadians: 0, center: .zero)
        let arrowPath = BoundingBoxResizeGeometry.morphCGPath(morph: 1, angleRadians: 0, center: .zero)
        #expect(arrowPath.boundingBoxOfPath.width > squarePath.boundingBoxOfPath.width * 1.8)
    }

    @Test
    func boundingBoxSpringConvergesClampsLargeStepsAndSnapsForReduceMotion() {
        var spring = BoundingBoxResizeGeometry.SpringChannel(value: 0, velocity: 0, target: 1)
        var ticks = 0
        while spring.step(dt: 1.0 / 60.0), ticks < 120 {
            ticks += 1
        }
        #expect(spring.isSettled)
        #expect(abs(spring.value - 1) < 0.003)
        #expect(ticks > 1 && ticks < 80)

        // Large dt must be clamped to springMaxDT so the spring stays bounded instead of diverging.
        var stalled = BoundingBoxResizeGeometry.SpringChannel(value: 0, velocity: 0, target: 1)
        stalled.step(dt: 10.0)
        #expect(stalled.value.isFinite && stalled.value > 0 && stalled.value < 1.5)

        var reduced = BoundingBoxResizeGeometry.SpringChannel(value: 0, velocity: 42, target: 1)
        let stillMoving = reduced.step(dt: 1.0 / 60.0, reduceMotion: true)
        #expect(!stillMoving && reduced.value == 1 && reduced.velocity == 0)

        #expect(BoundingBoxResizeGeometry.activeHandle(dragging: BoundingBoxHandleDirection.topLeft, hovered: .bottomRight) == .topLeft)
        #expect(BoundingBoxResizeGeometry.activeHandle(dragging: nil, hovered: BoundingBoxHandleDirection.bottomRight) == .bottomRight)
        #expect(BoundingBoxResizeGeometry.activeHandle(dragging: BoundingBoxHandleDirection?.none, hovered: nil) == nil)
    }

    @Test
    func boundingBoxAxisGuidesAndDimensionPillsFollowHandleGeometry() {
        let rect = CGRect(x: 100, y: 100, width: 200, height: 120)
        let clamp = CGRect(x: 0, y: 0, width: 400, height: 300)

        let rightGuide = BoundingBoxResizeGeometry.axisGuide(for: .right, in: rect)
        #expect(rightGuide == .init(start: CGPoint(x: 100, y: 160), end: CGPoint(x: 300, y: 160)))
        let topGuide = BoundingBoxResizeGeometry.axisGuide(for: .top, in: rect)
        #expect(topGuide == .init(start: CGPoint(x: 200, y: 100), end: CGPoint(x: 200, y: 220)))
        #expect(BoundingBoxResizeGeometry.axisGuide(for: .topLeft, in: rect) == nil)
        #expect(BoundingBoxResizeGeometry.axisGuide(for: .left, in: .zero) == nil)

        let cornerPills = BoundingBoxResizeGeometry.dimensionPills(for: .topLeft, in: rect, clampBounds: clamp)
        #expect(cornerPills.map(\.axis) == [.width, .height])
        #expect(cornerPills[0].value == 200 && cornerPills[0].position == CGPoint(x: 132, y: 100))
        #expect(cornerPills[1].value == 120 && cornerPills[1].position == CGPoint(x: 100, y: 125))

        let edgePills = BoundingBoxResizeGeometry.dimensionPills(for: .right, in: rect, clampBounds: clamp)
        #expect(edgePills.map(\.axis) == [.width])
        #expect(edgePills[0].position == CGPoint(x: 268, y: 160))

        let edgeClamped = BoundingBoxResizeGeometry.dimensionPills(
            for: .bottomRight,
            anchor: CGPoint(x: 400, y: 300),
            displaySize: CGSize(width: 400, height: 300),
            clampBounds: clamp
        )
        for pill in edgeClamped {
            #expect(pill.position.x >= 24 && pill.position.x <= 376)
            #expect(pill.position.y >= 12 && pill.position.y <= 288)
        }

        #expect(BoundingBoxResizeGeometry.dimensionPills(
            for: .topLeft,
            anchor: CGPoint(x: CGFloat.nan, y: 0),
            displaySize: CGSize(width: 100, height: 100),
            clampBounds: clamp
        ).isEmpty)
        #expect(BoundingBoxResizeGeometry.dimensionPills(
            for: .topLeft,
            anchor: .zero,
            displaySize: .zero,
            clampBounds: clamp
        ).isEmpty)
    }

    @Test
    func boundingBoxMorphShapeRendersVisiblyDifferentSquareAndArrow() throws {
        let square = try renderMorphHandle(morph: 0)
        let arrow = try renderMorphHandle(morph: 1)
        #expect(maximumPixelDifference(square, arrow) > 100)
    }

    // MARK: - Voice Glow

    @Test
    func voiceAudioLevelMeterMapsPCMFormatsAndGuardsNaNSamples() throws {
        #expect(VoiceAudioLevelMeter.normalizedLevel(fromRMS: 0) == 0)
        #expect(VoiceAudioLevelMeter.normalizedLevel(fromRMS: -0.5) == 0)
        #expect(VoiceAudioLevelMeter.normalizedLevel(fromRMS: .nan) == 0)
        #expect(VoiceAudioLevelMeter.normalizedLevel(fromRMS: .infinity) == 0)
        #expect(VoiceAudioLevelMeter.normalizedLevel(fromRMS: 0.0001) == 0)
        #expect(VoiceAudioLevelMeter.normalizedLevel(fromRMS: 1.0) == 1)

        let quiet = VoiceAudioLevelMeter.normalizedLevel(fromRMS: 0.02)
        let loud = VoiceAudioLevelMeter.normalizedLevel(fromRMS: 0.25)
        #expect(quiet > 0 && loud > quiet && loud <= 1)

        let floatFormat = try #require(AVAudioFormat(standardFormatWithSampleRate: 16_000, channels: 1))
        let floatBuffer = try #require(AVAudioPCMBuffer(pcmFormat: floatFormat, frameCapacity: 64))
        floatBuffer.frameLength = 64
        let floatData = try #require(floatBuffer.floatChannelData?[0])
        for index in 0..<64 { floatData[index] = index.isMultiple(of: 8) ? .nan : 0.2 }
        let floatLevel = VoiceAudioLevelMeter.normalizedLevel(from: floatBuffer)
        #expect(floatLevel.isFinite && floatLevel > 0.5,
                "NaN samples must be skipped instead of poisoning the RMS level")

        let int16Format = try #require(AVAudioFormat(
            commonFormat: .pcmFormatInt16,
            sampleRate: 16_000,
            channels: 1,
            interleaved: false
        ))
        let int16Buffer = try #require(AVAudioPCMBuffer(pcmFormat: int16Format, frameCapacity: 64))
        int16Buffer.frameLength = 64
        let int16Data = try #require(int16Buffer.int16ChannelData?[0])
        for index in 0..<64 { int16Data[index] = 8_000 }
        #expect(VoiceAudioLevelMeter.normalizedLevel(from: int16Buffer) > 0.5)

        let emptyBuffer = try #require(AVAudioPCMBuffer(pcmFormat: floatFormat, frameCapacity: 16))
        emptyBuffer.frameLength = 0
        #expect(VoiceAudioLevelMeter.normalizedLevel(from: emptyBuffer) == 0)
    }

    @Test
    func voiceAudioLevelMeterSmoothsAsymmetricallyAndSnapsSilenceToZero() {
        let rising = VoiceAudioLevelMeter.smoothed(current: 0, target: 1, dt: 0.05)
        let falling = VoiceAudioLevelMeter.smoothed(current: 1, target: 0, dt: 0.05)
        #expect(rising > (1 - falling), "Attack must respond faster than release")

        let decayed = VoiceAudioLevelMeter.smoothed(current: 0.003, target: 0, dt: 0.05)
        #expect(decayed == 0, "Tiny decaying tails must snap cleanly to zero")

        #expect(VoiceAudioLevelMeter.smoothed(current: .nan, target: 0.6, dt: 0.05) > 0)
        #expect(VoiceAudioLevelMeter.smoothed(current: 0.2, target: 0.8, dt: .nan) == 0.8)
    }

    @Test
    func voiceGlowOverlayIsInvisibleWhenSilentAndRendersAllEdgesWhenActive() throws {
        let blank = try renderVoiceGlow(level: 0, isRecording: false, edge: .top, time: 0.2)
        let silentRecording = try renderVoiceGlow(level: 0, isRecording: true, edge: .top, time: 0.2)
        let notRecordingLoud = try renderVoiceGlow(level: 0.85, isRecording: false, edge: .top, time: 0.2)
        #expect(maximumPixelDifference(blank, silentRecording) == 0,
                "Silent recording must paint zero glow pixels")
        #expect(maximumPixelDifference(blank, notRecordingLoud) == 0,
                "Non-recording state must paint zero glow pixels")

        for edge in IslandEdge.allCases {
            let active = try renderVoiceGlow(level: 0.85, isRecording: true, edge: edge, time: 0.2)
            #expect(maximumPixelDifference(blank, active) > 15,
                    "Active voice glow must be visible on edge \(edge)")
        }

        let frameA = try renderVoiceGlow(level: 0.85, isRecording: true, edge: .top, time: 0.2)
        let frameB = try renderVoiceGlow(level: 0.85, isRecording: true, edge: .top, time: 1.4)
        #expect(maximumPixelDifference(frameA, frameB) > 5, "Voice glow lobes must drift over time")

        let frozenA = try renderVoiceGlow(level: 0.85, isRecording: true, edge: .top, time: 0.2, reduceMotion: true)
        let frozenB = try renderVoiceGlow(level: 0.85, isRecording: true, edge: .top, time: 1.4, reduceMotion: true)
        #expect(maximumPixelDifference(frozenA, frozenB) <= 1, "Reduce Motion must freeze voice glow")

        let bar = try renderVoiceGlow(level: 0.85, isRecording: true, edge: .top, time: 0.2, reduceTransparency: true)
        #expect(maximumPixelDifference(frameA, bar) > 10, "Reduce Transparency must draw solid bar fallback")
    }

    // MARK: - Helpers

    private func renderBorderBeam(
        palette: BorderBeamPalette,
        time: TimeInterval,
        reduceMotion: Bool,
        reduceTransparency: Bool
    ) throws -> Data {
        let renderer = ImageRenderer(
            content: BorderBeamOverlay(
                shape: RoundedRectangle(cornerRadius: 12, style: .continuous),
                palette: palette,
                lineWidth: 3,
                arcFraction: 0.30,
                duration: 2.0,
                staticTime: time
            )
            .frame(width: 140, height: 80)
            .background(Color.black)
            .environment(\._accessibilityReduceMotion, reduceMotion)
            .environment(\._accessibilityReduceTransparency, reduceTransparency)
        )
        renderer.scale = 1
        let image = try #require(renderer.cgImage)
        return try #require(image.dataProvider?.data) as Data
    }

    private func renderMorphHandle(morph: CGFloat) throws -> Data {
        let renderer = ImageRenderer(
            content: BoundingBoxHandleMorphShape(morph: morph, angleRadians: 0, scale: 1.5)
                .fill(Color.white)
                .frame(width: 48, height: 48)
                .background(Color.black)
        )
        renderer.scale = 1
        let image = try #require(renderer.cgImage)
        return try #require(image.dataProvider?.data) as Data
    }

    private func renderVoiceGlow(
        level: CGFloat,
        isRecording: Bool,
        edge: IslandEdge,
        time: TimeInterval,
        reduceMotion: Bool = false,
        reduceTransparency: Bool = false
    ) throws -> Data {
        let renderer = ImageRenderer(
            content: ZStack {
                Color.black
                VoiceGlowOverlay(
                    level: level,
                    isRecording: isRecording,
                    edge: edge,
                    staticTime: time
                )
            }
            .frame(width: 160, height: 60)
            .environment(\._accessibilityReduceMotion, reduceMotion)
            .environment(\._accessibilityReduceTransparency, reduceTransparency)
        )
        renderer.scale = 1
        let image = try #require(renderer.cgImage)
        return try #require(image.dataProvider?.data) as Data
    }

    private func maximumPixelDifference(_ first: Data, _ second: Data) -> Int {
        zip(first, second).map { abs(Int($0) - Int($1)) }.max() ?? 0
    }
}
