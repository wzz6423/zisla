import AVFoundation
import AppKit
import SwiftUI
import Testing
import ZislaCore
import ZislaKit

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
    func borderBeamOverlayAnimatesRespectsAccessibilityAndBuildsDoubledPath() throws {
        let early = try renderBorderBeam(palette: .zislaBlue, time: 0.1, reduceMotion: false, reduceTransparency: false)
        let later = try renderBorderBeam(palette: .zislaBlue, time: 1.2, reduceMotion: false, reduceTransparency: false)
        #expect(maximumPixelDifference(early, later) > 25, "Beam must travel visibly around the border")

        let frozenA = try renderBorderBeam(palette: .zislaBlue, time: 0.1, reduceMotion: true, reduceTransparency: false)
        let frozenB = try renderBorderBeam(palette: .zislaBlue, time: 1.2, reduceMotion: true, reduceTransparency: false)
        #expect(maximumPixelDifference(frozenA, frozenB) <= 1, "Reduce Motion must freeze border beam pixels")

        let solidA = try renderBorderBeam(palette: .zislaBlue, time: 0.4, reduceMotion: false, reduceTransparency: true)
        let softA = try renderBorderBeam(palette: .zislaBlue, time: 0.4, reduceMotion: false, reduceTransparency: false)
        #expect(maximumPixelDifference(solidA, softA) > 4, "Reduce Transparency must disable halo stroke")

        let red = try renderBorderBeam(palette: .recordingRed, time: 0.4, reduceMotion: false, reduceTransparency: false)
        #expect(maximumPixelDifference(softA, red) > 25, "Recording beam must render distinct red pixels relative to Zisla Blue")

        let emptyDoubled = BorderBeamGeometry.doubledPerimeterPath(from: CGMutablePath())
        #expect(emptyDoubled.isEmpty)

        let single = CGPath(roundedRect: CGRect(x: 0, y: 0, width: 100, height: 60), cornerWidth: 8, cornerHeight: 8, transform: nil)
        let doubled = BorderBeamGeometry.doubledPerimeterPath(from: single)
        #expect(!doubled.isEmpty)
        #expect(pathElementCount(doubled) == pathElementCount(single) * 2,
                "Doubled perimeter path must append the closed path twice back-to-back for seamless GPU stroke wrapping")
    }

    // MARK: - Bounding Box Resize

    @Test
    func boundingBoxCircleHandleScaleFollowsInteractionAndReduceMotion() {
        #expect(BoundingBoxResizeGeometry.circleHandleScale(isActive: false, isDragging: false, reduceMotion: false) == 1)
        let hovered = BoundingBoxResizeGeometry.circleHandleScale(isActive: true, isDragging: false, reduceMotion: false)
        let dragged = BoundingBoxResizeGeometry.circleHandleScale(isActive: true, isDragging: true, reduceMotion: false)
        #expect(hovered > 1)
        #expect(dragged > hovered)

        #expect(BoundingBoxResizeGeometry.circleHandleScale(isActive: true, isDragging: false, reduceMotion: true) == 1)
        #expect(BoundingBoxResizeGeometry.circleHandleScale(isActive: true, isDragging: true, reduceMotion: true) == 1)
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
    func boundingBoxCircleHandleRendersLargerWhenActiveOrDragging() throws {
        let idle = try renderCircleHandle(isActive: false, isDragging: false)
        let hovered = try renderCircleHandle(isActive: true, isDragging: false)
        let dragged = try renderCircleHandle(isActive: true, isDragging: true)
        #expect(maximumPixelDifference(idle, hovered) > 15, "Hovered blue circle handle must grow visibly")
        #expect(maximumPixelDifference(hovered, dragged) > 15, "Dragged blue circle handle must grow beyond hover")

        let reducedIdle = try renderCircleHandle(isActive: false, isDragging: false, reduceMotion: true)
        let reducedDragged = try renderCircleHandle(isActive: true, isDragging: true, reduceMotion: true)
        #expect(maximumPixelDifference(reducedIdle, reducedDragged) <= 1, "Reduce Motion must keep circle handle scale fixed")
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

    // MARK: - Settings Weather Atmosphere

    @Test
    func settingsWeatherEffectKindResolvesConditionsAndTemperatureThresholds() {
        func makeSnapshot(symbol: String, temperature: Double) -> WeatherSnapshot {
            WeatherSnapshot(
                temperature: temperature,
                condition: WeatherCondition(summary: "test", symbolName: symbol),
                timezone: "Asia/Shanghai",
                fetchedAt: Date(timeIntervalSinceReferenceDate: 0),
                coordinate: GeoCoordinate(latitude: 31.2, longitude: 121.5)
            )
        }

        let snow = makeSnapshot(symbol: "snowflake", temperature: -3)
        // Ambient live weather is strictly gated by `islandSceneryEnabled`.
        #expect(SettingsWeatherEffectKind.resolveLiveWeather(from: snow, weatherEnabled: false, sceneryEnabled: true) == .none)
        #expect(SettingsWeatherEffectKind.resolveLiveWeather(from: snow, weatherEnabled: true, sceneryEnabled: false) == .none)
        #expect(SettingsWeatherEffectKind.resolveLiveWeather(from: makeSnapshot(symbol: "cloud.rain.fill", temperature: 12), weatherEnabled: true, sceneryEnabled: false) == .none)
        #expect(SettingsWeatherEffectKind.resolveLiveWeather(from: makeSnapshot(symbol: "sun.max.fill", temperature: 18), weatherEnabled: true, sceneryEnabled: false) == .none)
        #expect(SettingsWeatherEffectKind.resolveLiveWeather(from: makeSnapshot(symbol: "moon.stars.fill", temperature: -2), weatherEnabled: true, sceneryEnabled: false) == .none)
        #expect(SettingsWeatherEffectKind.resolveLiveWeather(from: nil, weatherEnabled: true, sceneryEnabled: true) == .none)

        for symbol in ["snowflake", "cloud.snow.fill", "cloud.sleet.fill", "cloud.hail.fill"] {
            #expect(SettingsWeatherEffectKind.resolveLiveWeather(from: makeSnapshot(symbol: symbol, temperature: 2), weatherEnabled: true, sceneryEnabled: true) == .snow)
        }
        #expect(SettingsWeatherEffectKind.resolveLiveWeather(from: makeSnapshot(symbol: "cloud.bolt.rain.fill", temperature: 20), weatherEnabled: true, sceneryEnabled: true) == .storm)
        for symbol in ["cloud.drizzle.fill", "cloud.rain.fill", "cloud.heavyrain.fill"] {
            #expect(SettingsWeatherEffectKind.resolveLiveWeather(from: makeSnapshot(symbol: symbol, temperature: 12), weatherEnabled: true, sceneryEnabled: true) == .rain)
        }
        #expect(SettingsWeatherEffectKind.resolveLiveWeather(from: makeSnapshot(symbol: "sun.max.fill", temperature: -2), weatherEnabled: true, sceneryEnabled: true) == .sunny)
        #expect(SettingsWeatherEffectKind.resolveLiveWeather(from: makeSnapshot(symbol: "cloud.sun.fill", temperature: -2), weatherEnabled: true, sceneryEnabled: true) == .sunny)
        #expect(SettingsWeatherEffectKind.resolveLiveWeather(from: makeSnapshot(symbol: "moon.stars.fill", temperature: -5), weatherEnabled: true, sceneryEnabled: true) == .clearNight)
        #expect(SettingsWeatherEffectKind.resolveLiveWeather(from: makeSnapshot(symbol: "cloud.fog.fill", temperature: 0), weatherEnabled: true, sceneryEnabled: true) == .mist)
        #expect(SettingsWeatherEffectKind.resolveLiveWeather(from: makeSnapshot(symbol: "cloud.fill", temperature: 0), weatherEnabled: true, sceneryEnabled: true) == .mist)
        #expect(SettingsWeatherEffectKind.resolveLiveWeather(from: makeSnapshot(symbol: "questionmark.circle", temperature: 10), weatherEnabled: true, sceneryEnabled: true) == .none)
        #expect(SettingsWeatherEffectKind.resolveLiveWeather(from: nil, weatherEnabled: false, sceneryEnabled: false, weatherDebugOverride: .frost) == .frost)
        #expect(SettingsWeatherEffectKind.resolveLiveWeather(from: nil, weatherEnabled: false, sceneryEnabled: false, weatherDebugOverride: .snow) == .snow)

        // Input decorations are strictly gated by `islandSceneryEnabled`.
        #expect(SettingsWeatherEffectKind.resolveInputDecoration(from: snow, weatherEnabled: false) == .none)
        #expect(SettingsWeatherEffectKind.resolveInputDecoration(from: snow, weatherEnabled: true, sceneryEnabled: false) == .none)
        #expect(SettingsWeatherEffectKind.resolveInputDecoration(from: makeSnapshot(symbol: "sun.max.fill", temperature: -2), weatherEnabled: true, sceneryEnabled: false) == .none)
        #expect(SettingsWeatherEffectKind.resolveInputDecoration(from: makeSnapshot(symbol: "moon.stars.fill", temperature: -5), weatherEnabled: true, sceneryEnabled: false) == .none)
        #expect(SettingsWeatherEffectKind.resolveInputDecoration(from: makeSnapshot(symbol: "cloud.fog.fill", temperature: 0), weatherEnabled: true, sceneryEnabled: false) == .none)

        #expect(SettingsWeatherEffectKind.resolveInputDecoration(from: makeSnapshot(symbol: "sun.max.fill", temperature: -2), weatherEnabled: true, sceneryEnabled: true) == .sunny)
        #expect(SettingsWeatherEffectKind.resolveInputDecoration(from: makeSnapshot(symbol: "sun.max.fill", temperature: 18), weatherEnabled: true, sceneryEnabled: true) == .sunny)
        #expect(SettingsWeatherEffectKind.resolveInputDecoration(from: makeSnapshot(symbol: "cloud.fog.fill", temperature: 0), weatherEnabled: true, sceneryEnabled: true) == .mist)
        #expect(SettingsWeatherEffectKind.resolveInputDecoration(from: makeSnapshot(symbol: "cloud.fog.fill", temperature: 8), weatherEnabled: true, sceneryEnabled: true) == .mist)
        #expect(SettingsWeatherEffectKind.resolveInputDecoration(from: makeSnapshot(symbol: "moon.stars.fill", temperature: -5), weatherEnabled: true, sceneryEnabled: true) == .clearNight)
        #expect(SettingsWeatherEffectKind.resolveInputDecoration(from: makeSnapshot(symbol: "moon.stars.fill", temperature: 12), weatherEnabled: true, sceneryEnabled: true) == .clearNight)
        #expect(SettingsWeatherEffectKind.resolveInputDecoration(from: makeSnapshot(symbol: "questionmark.circle", temperature: 10), weatherEnabled: true, sceneryEnabled: true) == .none)
        #expect(SettingsWeatherEffectKind.resolveInputDecoration(from: nil, weatherEnabled: false, weatherDebugOverride: .frost) == .frost)

        // All 45 festivals map cleanly and take precedence over live weather when scenery is enabled.
        for festival in IslandFestival.allCases {
            #expect(SettingsWeatherEffectKind.forFestival(festival) != .none)
        }
        for (festival, expected) in [
            (IslandFestival.christmas, SettingsWeatherEffectKind.festivalChristmas),
            (.springFestival, .festivalLanterns),
            (.newYear, .festivalSparks),
            (.chinaNationalDay, .festivalConfetti),
            (.hanami, .spring),
            (.songkran, .rain),
            (.halloween, .autumn),
        ] {
            #expect(SettingsWeatherEffectKind.resolveInputDecoration(
                from: makeSnapshot(symbol: "cloud.rain.fill", temperature: 12),
                weatherEnabled: true,
                scenerySeason: .spring,
                sceneryFestival: festival,
                sceneryEnabled: true
            ) == expected)
        }
        #expect(SettingsWeatherEffectKind.resolveInputDecoration(
            from: makeSnapshot(symbol: "cloud.rain.fill", temperature: 12),
            weatherEnabled: true,
            scenerySeason: .winter,
            sceneryFestival: .christmas,
            sceneryEnabled: false,
            sceneryDebugOverride: .festival(.christmas)
        ) == .festivalChristmas)

        #expect(SettingsWeatherDebug.effect(environment: ["ZISLA_DEBUG_SETTINGS_WEATHER": "snow"], isDebugBuild: false) == nil)
        #expect(SettingsWeatherDebug.effect(environment: ["ZISLA_DEBUG_SETTINGS_WEATHER": ""], isDebugBuild: true) == nil)
        #expect(SettingsWeatherDebug.effect(environment: ["ZISLA_DEBUG_SETTINGS_WEATHER": "tornado"], isDebugBuild: true) == nil)
        #expect(SettingsWeatherDebug.effect(environment: ["ZISLA_DEBUG_SETTINGS_WEATHER": " FROST "], isDebugBuild: true) == .frost)
        #expect(SettingsWeatherDebug.effect(environment: ["ZISLA_DEBUG_SETTINGS_WEATHER": "spring"], isDebugBuild: true) == .spring)
        #expect(SettingsWeatherDebug.effect(environment: ["ZISLA_DEBUG_SETTINGS_WEATHER": "summer"], isDebugBuild: true) == .summer)
        #expect(SettingsWeatherDebug.effect(environment: ["ZISLA_DEBUG_SETTINGS_WEATHER": "autumn"], isDebugBuild: true) == .autumn)
        #expect(SettingsWeatherDebug.effect(environment: ["ZISLA_DEBUG_SETTINGS_WEATHER": "winter"], isDebugBuild: true) == .frost)
        #expect(SettingsWeatherDebug.effect(environment: ["ZISLA_DEBUG_SETTINGS_WEATHER": "clear-night"], isDebugBuild: true) == .clearNight)
        #expect(SettingsWeatherDebug.effect(environment: ["ZISLA_DEBUG_SETTINGS_WEATHER": "rain"], isDebugBuild: true) == .rain)
        #expect(SettingsWeatherDebug.effect(environment: ["ZISLA_DEBUG_SETTINGS_WEATHER": "none"], isDebugBuild: true) == .some(SettingsWeatherEffectKind.none))

        // 4-season resolution via scenery debug override applies to inputs only.
        for (season, expected) in [
            (IslandSeason.spring, SettingsWeatherEffectKind.spring),
            (.summer, .summer),
            (.autumn, .autumn),
            (.winter, .frost),
        ] {
            #expect(SettingsWeatherEffectKind.resolveInputDecoration(
                from: makeSnapshot(symbol: "cloud.rain.fill", temperature: 12),
                weatherEnabled: true,
                scenerySeason: season,
                sceneryEnabled: false,
                sceneryDebugOverride: .season(season),
                weatherDebugOverride: nil
            ) == expected)
        }

        // Seasonal fallback applies when weather is disabled or unavailable.
        #expect(SettingsWeatherEffectKind.resolveInputDecoration(
            from: nil,
            weatherEnabled: false,
            scenerySeason: .spring,
            sceneryEnabled: true
        ) == .spring)
        #expect(SettingsWeatherEffectKind.resolveInputDecoration(
            from: makeSnapshot(symbol: "questionmark.circle", temperature: 22),
            weatherEnabled: true,
            scenerySeason: .spring,
            sceneryEnabled: true
        ) == .spring)

        // Live weather conditions match ambient overlay instead of falling back to mismatched frost/season.
        #expect(SettingsWeatherEffectKind.resolveInputDecoration(
            from: makeSnapshot(symbol: "cloud.rain.fill", temperature: 12),
            weatherEnabled: true,
            scenerySeason: .spring,
            sceneryEnabled: true
        ) == .rain)
        #expect(SettingsWeatherEffectKind.resolveInputDecoration(
            from: makeSnapshot(symbol: "sun.max.fill", temperature: -3),
            weatherEnabled: true,
            scenerySeason: .autumn,
            sceneryEnabled: true
        ) == .sunny)
        #expect(SettingsWeatherEffectKind.resolveInputDecoration(
            from: makeSnapshot(symbol: "moon.stars.fill", temperature: -2),
            weatherEnabled: true,
            scenerySeason: .winter,
            sceneryEnabled: true
        ) == .clearNight)

        // Explicit weather debug override takes top precedence over scenery debug override.
        #expect(SettingsWeatherEffectKind.resolveInputDecoration(
            from: makeSnapshot(symbol: "cloud.rain.fill", temperature: 12),
            weatherEnabled: true,
            scenerySeason: .spring,
            sceneryEnabled: true,
            sceneryDebugOverride: .season(.spring),
            weatherDebugOverride: .autumn
        ) == .autumn)
    }

    @Test
    func settingsWeatherGeometryBoundsFrostToOuterCornersAndGuardsInvalidInputs() throws {
        #expect(SettingsWeatherGeometry.topRidgePath(in: .zero).isEmpty)
        #expect(SettingsWeatherGeometry.topRidgePath(in: CGRect(x: 0, y: 0, width: 8, height: 6)).isEmpty)
        #expect(SettingsWeatherGeometry.topRidgePath(in: CGRect(x: CGFloat.nan, y: 0, width: 120, height: 30)).isEmpty)
        #expect(SettingsWeatherGeometry.topRidgePath(in: CGRect(x: 0, y: 0, width: 120, height: 30), amplitude: .nan).isEmpty)

        let ridge = SettingsWeatherGeometry.topRidgePath(in: CGRect(x: 0, y: 0, width: 220, height: 32), amplitude: 2.2)
        #expect(!ridge.isEmpty)
        #expect(ridge.boundingBoxOfPath.maxY <= 4.0)

        let capsuleRect = CGRect(x: 0, y: 0, width: 220, height: 34)
        let capsuleRidge = SettingsWeatherGeometry.topRidgePath(in: capsuleRect, amplitude: 2.2, isCapsule: true)
        #expect(capsuleRidge.boundingBoxOfPath.minX > 4.0 && capsuleRidge.boundingBoxOfPath.maxX < capsuleRect.maxX - 4.0,
                "Capsule top ridge must inset horizontally to hug the curved search pill")

        #expect(SettingsWeatherGeometry.frostCornerCrystals(in: CGRect(x: 0, y: 0, width: 20, height: 14)).isEmpty)
        #expect(SettingsWeatherGeometry.frostCornerCrystals(in: CGRect(x: CGFloat.nan, y: 0, width: 120, height: 30)).isEmpty)

        for rect in [CGRect(x: 0, y: 0, width: 240, height: 36), CGRect(x: 0, y: 0, width: 100, height: 28), CGRect(x: 0, y: 0, width: 28, height: 18)] {
            for isCapsule in [false, true] {
                let crystals = SettingsWeatherGeometry.frostCornerCrystals(in: rect, isCapsule: isCapsule)
                #expect(!crystals.isEmpty)
                for crystal in crystals {
                    #expect(crystal.center.x >= rect.maxX - rect.width * 0.26 - 0.001,
                            "Frost crystals must stay strictly inside the trailing outer corner so leading icons stay clear")
                }
                let accents = SettingsWeatherGeometry.seasonalCornerAccents(in: rect, isCapsule: isCapsule)
                #expect(!accents.isEmpty)
                for accent in accents {
                    #expect(accent.center.x >= rect.maxX - rect.width * 0.26 - 0.001,
                            "Seasonal accents must stay strictly inside the trailing outer corner")
                }
            }
        }
        let capsuleCrystals = SettingsWeatherGeometry.frostCornerCrystals(in: capsuleRect, isCapsule: true)
        #expect((capsuleCrystals.first?.center.x ?? capsuleRect.maxX) < capsuleRect.maxX - 4.0,
                "Capsule frost crystals must inset inside the rounded pill curve so they are not clipped away")

        #expect(SettingsWeatherGeometry.crescentPath(center: CGPoint(x: 16, y: 16), radius: 0).isEmpty)
        #expect(SettingsWeatherGeometry.crescentPath(center: CGPoint(x: CGFloat.nan, y: 16), radius: 8).isEmpty)
        let moonCenter = CGPoint(x: 20, y: 20)
        let moonRadius: CGFloat = 8
        let moonPath = SettingsWeatherGeometry.crescentPath(center: moonCenter, radius: moonRadius)
        #expect(!moonPath.isEmpty, "Crescent moon path must be non-empty for valid geometry")
        let moonBounds = moonPath.boundingBoxOfPath
        #expect(moonBounds.minX >= moonCenter.x - moonRadius - 0.001 && moonBounds.maxX <= moonCenter.x + moonRadius + 0.001)
        #expect(moonBounds.minY >= moonCenter.y - moonRadius - 0.001 && moonBounds.maxY <= moonCenter.y + moonRadius + 0.001)

        #expect(SettingsWeatherGeometry.roofCapPath(in: .zero).isEmpty)
        #expect(SettingsWeatherGeometry.roofCapPath(in: CGRect(x: 0, y: 0, width: 12, height: 6)).isEmpty)
        #expect(SettingsWeatherGeometry.roofCapPath(in: CGRect(x: CGFloat.nan, y: 0, width: 220, height: 34)).isEmpty)
        let roofCap = SettingsWeatherGeometry.roofCapPath(in: capsuleRect, maxHeight: 3.6, isCapsule: true)
        #expect(!roofCap.isEmpty, "Roof cap snowdrift path must be non-empty for capsule inputs")
        #expect(roofCap.boundingBoxOfPath.minY < capsuleRect.minY,
                "Piled snow cap must sit strictly above the input top rim")

        #expect(SettingsWeatherGeometry.ambientBandHeight >= 136 && SettingsWeatherGeometry.ambientBandHeight <= 170,
                "Settings ambient band must stay within bottom 1/5 to 1/4 of the 680pt window")

        let size = CGSize(width: 400, height: SettingsWeatherGeometry.ambientBandHeight)
        #expect(SettingsWeatherGeometry.groundDriftPath(in: .zero).isEmpty)
        #expect(SettingsWeatherGeometry.groundDriftPath(in: CGSize(width: 8, height: 8)).isEmpty)
        #expect(SettingsWeatherGeometry.groundDriftPath(in: CGSize(width: CGFloat.nan, height: 148)).isEmpty)
        let drift = SettingsWeatherGeometry.groundDriftPath(in: size, maxHeight: 9.5)
        #expect(!drift.isEmpty, "Ground snowbank contour must be non-empty")
        let driftBounds = drift.boundingBoxOfPath
        #expect(abs(driftBounds.maxY - size.height) <= 0.5)
        #expect(driftBounds.minY >= size.height - 12.0)

        #expect(SettingsWeatherGeometry.groundScatterSamples(in: .zero, count: 8).isEmpty)
        #expect(SettingsWeatherGeometry.groundScatterSamples(in: CGSize(width: CGFloat.nan, height: 148), count: 8).isEmpty)
        #expect(SettingsWeatherGeometry.groundScatterSamples(in: size, count: 0).isEmpty)
        let scatter = SettingsWeatherGeometry.groundScatterSamples(in: size, count: 10)
        #expect(scatter.count == 10)
        #expect(scatter.allSatisfy { $0.y >= size.height - 10 && $0.y <= size.height })

        #expect(SettingsWeatherGeometry.rainSplashSamples(in: .zero, at: 0.2, count: 4, reduceMotion: false).isEmpty)
        #expect(SettingsWeatherGeometry.rainSplashSamples(in: CGSize(width: CGFloat.nan, height: 148), at: 0.2, count: 4, reduceMotion: false).isEmpty)
        #expect(SettingsWeatherGeometry.rainSplashSamples(in: size, at: 0.2, count: 0, reduceMotion: false).isEmpty)
        let splashA = SettingsWeatherGeometry.rainSplashSamples(in: size, at: 0.2, count: 6, reduceMotion: false)
        let splashB = SettingsWeatherGeometry.rainSplashSamples(in: size, at: 0.7, count: 6, reduceMotion: false)
        #expect(splashA.count == 6 && splashA != splashB, "Rain splashes must animate over time")
        #expect(splashA.allSatisfy {
            $0.dropletLift >= 0 && $0.rippleWidth >= 6.0 && $0.spraySpread > 0 && $0.phase >= 0 && $0.phase < 1 && $0.opacity >= 0
        })
        let splashFrozenA = SettingsWeatherGeometry.rainSplashSamples(in: size, at: 0.2, count: 6, reduceMotion: true)
        let splashFrozenB = SettingsWeatherGeometry.rainSplashSamples(in: size, at: 0.7, count: 6, reduceMotion: true)
        #expect(splashFrozenA == splashFrozenB, "Reduce Motion must freeze rain splash animations")
        #expect(SettingsWeatherGeometry.ambientParticleSamples(in: size, at: 1, count: 8, kind: .none, reduceMotion: false).isEmpty)
        #expect(SettingsWeatherGeometry.ambientParticleSamples(in: .zero, at: 1, count: 8, kind: .snow, reduceMotion: false).isEmpty)
        #expect(SettingsWeatherGeometry.ambientParticleSamples(in: CGSize(width: CGFloat.nan, height: 96), at: 1, count: 8, kind: .rain, reduceMotion: false).isEmpty)
        #expect(SettingsWeatherGeometry.ambientParticleSamples(in: size, at: 1, count: 0, kind: .snow, reduceMotion: false).isEmpty)

        for kind in [SettingsWeatherEffectKind.snow, .frost, .rain, .sunny, .spring, .summer, .autumn] {
            let a = SettingsWeatherGeometry.ambientParticleSamples(in: size, at: 0.5, count: 8, kind: kind, reduceMotion: false)
            let b = SettingsWeatherGeometry.ambientParticleSamples(in: size, at: 2.0, count: 8, kind: kind, reduceMotion: false)
            #expect(a.count == 8 && a != b)
            #expect(a.allSatisfy { $0.x >= 0 && $0.x <= size.width && $0.y >= 0 && $0.y <= size.height })
            #expect(a.allSatisfy { $0.size >= 2.8 && $0.size <= 5.2 && $0.rotationRadians.isFinite },
                    "Settings ambient particles must stay in a refined 3–5pt scale for \(kind)")
            if kind == .rain {
                #expect(a.allSatisfy { $0.streakLength >= 8.0 && $0.streakLength <= 11.0 })
            }

            let frozenA = SettingsWeatherGeometry.ambientParticleSamples(in: size, at: 0.5, count: 8, kind: kind, reduceMotion: true)
            let frozenB = SettingsWeatherGeometry.ambientParticleSamples(in: size, at: 2.0, count: 8, kind: kind, reduceMotion: true)
            #expect(frozenA == frozenB, "Reduce Motion must freeze Settings ambient particles for \(kind)")
        }

        let frostEarly = SettingsWeatherGeometry.ambientParticleSamples(in: size, at: 0.5, count: 8, kind: .frost, reduceMotion: false)
        let frostLate = SettingsWeatherGeometry.ambientParticleSamples(in: size, at: 2.0, count: 8, kind: .frost, reduceMotion: false)
        #expect(frostEarly.map(\.y) == frostLate.map(\.y), "Frost shimmer glints must stay stationary in Y instead of falling")
        #expect(frostEarly.allSatisfy { $0.y >= size.height * 0.20 })

        let snowEarly = SettingsWeatherGeometry.ambientParticleSamples(in: size, at: 0.5, count: 8, kind: .snow, reduceMotion: false)
        let snowLate = SettingsWeatherGeometry.ambientParticleSamples(in: size, at: 2.0, count: 8, kind: .snow, reduceMotion: false)
        #expect(snowEarly.map(\.y) != snowLate.map(\.y), "Snow particles must fall over time")

        let fadeSamples = SettingsWeatherGeometry.ambientParticleSamples(in: size, at: 0.14, count: 8, kind: .snow, reduceMotion: false)
        let topSample = try #require(fadeSamples.first)
        #expect(topSample.y < size.height * 0.08 && topSample.opacity == 0,
                "Particles entering the top edge of the bottom band must fade from zero opacity")
        #expect(fadeSamples.contains { $0.y > size.height * 0.35 && $0.opacity > 0.25 },
                "Particles in the lower body of the bottom band must remain visible")
    }

    @Test
    func settingsWeatherInputDecorationAndAmbientOverlayRenderRespectModesAndFreeze() throws {
        let plainInput = try renderWeatherInput(effect: .none, colorScheme: .light)
        let frostLight = try renderWeatherInput(effect: .frost, colorScheme: .light)
        let frostDark = try renderWeatherInput(effect: .frost, colorScheme: .dark)
        #expect(maximumPixelDifference(plainInput, frostLight) > 15, "Frost input trim must render visibly")
        #expect(maximumPixelDifference(frostLight, frostDark) > 10, "Frost tint must adapt between light and dark schemes")

        for effect in [SettingsWeatherEffectKind.snow, .rain, .storm, .sunny, .clearNight, .mist, .spring, .summer, .autumn] {
            let rendered = try renderWeatherInput(effect: effect, colorScheme: .light)
            #expect(maximumPixelDifference(plainInput, rendered) > 10, "Effect \(effect) must visibly decorate Settings input")
        }

        let plainCapsule = try renderWeatherInput(effect: .none, colorScheme: .light, isCapsule: true)
        for festivalKind in [SettingsWeatherEffectKind.festivalChristmas, .festivalLanterns, .festivalSparks, .festivalConfetti] {
            let capsuleRender = try renderWeatherInput(effect: festivalKind, colorScheme: .light, isCapsule: true)
            #expect(maximumPixelDifference(plainCapsule, capsuleRender) > 15, "Festival \(festivalKind) must visibly decorate capsule input")
        }
        let seasonalKinds: [SettingsWeatherEffectKind] = [.spring, .summer, .autumn, .frost]
        var seasonalRenders: [(SettingsWeatherEffectKind, Data)] = []
        for kind in seasonalKinds {
            let rectRender = try renderWeatherInput(effect: kind, colorScheme: .light, isCapsule: false)
            let capsuleRender = try renderWeatherInput(effect: kind, colorScheme: .light, isCapsule: true)
            #expect(maximumPixelDifference(plainInput, rectRender) > 15, "Season \(kind) must visibly decorate rounded Settings input")
            #expect(maximumPixelDifference(plainCapsule, capsuleRender) > 15, "Season \(kind) must visibly decorate capsule search field")
            seasonalRenders.append((kind, capsuleRender))
        }
        for i in seasonalRenders.indices {
            for j in (i + 1)..<seasonalRenders.count {
                #expect(maximumPixelDifference(seasonalRenders[i].1, seasonalRenders[j].1) > 10,
                        "Seasonal inputs \(seasonalRenders[i].0) and \(seasonalRenders[j].0) must look distinct")
            }
        }

        let plainAmbient = try renderWeatherAmbientImage(effect: .none, time: 0.5)
        let plainAmbientData = try imageBytes(plainAmbient)
        for effect in [SettingsWeatherEffectKind.snow, .frost, .rain, .sunny, .clearNight, .mist, .spring, .summer, .autumn] {
            let early = try imageBytes(try renderWeatherAmbientImage(effect: effect, time: 0.5))
            let late = try imageBytes(try renderWeatherAmbientImage(effect: effect, time: 2.2))
            #expect(maximumPixelDifference(plainAmbientData, early) > 12, "Ambient \(effect) must render visibly")
            #expect(maximumPixelDifference(early, late) > 8, "Ambient \(effect) must move over time")

            let frozenA = try imageBytes(try renderWeatherAmbientImage(effect: effect, time: 0.5, reduceMotion: true))
            let frozenB = try imageBytes(try renderWeatherAmbientImage(effect: effect, time: 2.2, reduceMotion: true))
            #expect(maximumPixelDifference(frozenA, frozenB) <= 1, "Reduce Motion must freeze ambient \(effect) overlay")
        }

        let plainCapsuleImage = try renderWeatherInputImage(effect: .none, colorScheme: .dark, isCapsule: true)
        let plainCapsuleDark = try imageBytes(plainCapsuleImage)
        for roofEffect in [SettingsWeatherEffectKind.snow, .frost, .festivalChristmas, .spring, .autumn] {
            let capImage = try renderWeatherInputImage(effect: roofEffect, colorScheme: .dark, isCapsule: true)
            let capBytes = try imageBytes(capImage)
            let capStart = capImage.bytesPerRow * 4
            let capEnd = capImage.bytesPerRow * 8
            let roofDiff = maximumPixelDifference(Array(plainCapsuleDark[capStart..<capEnd]), Array(capBytes[capStart..<capEnd]))
            #expect(roofDiff > 15, "Outer roof cap for \(roofEffect) must visibly sit above the capsule rim")
        }

        let moonNone = try renderBackdropAtmosphereImage(effect: .none)
        let moonNight = try renderBackdropAtmosphereImage(effect: .clearNight)
        let moonNoneBytes = try imageBytes(moonNone)
        let moonNightBytes = try imageBytes(moonNight)
        var moonBoxDiff = 0
        for row in 96..<134 {
            let leftStart = row * moonNight.bytesPerRow
            let leftEnd = leftStart + 50 * 4
            let rightStart = row * moonNight.bytesPerRow + 270 * 4
            let rightEnd = rightStart + 50 * 4
            moonBoxDiff = max(
                moonBoxDiff,
                maximumPixelDifference(Array(moonNightBytes[leftStart..<leftEnd]), Array(moonNightBytes[rightStart..<rightEnd]))
            )
        }
        #expect(moonBoxDiff > 25 && moonBoxDiff <= 120,
                "Wide clear-night bottom-right crescent moon must remain subtly visible without dominating")

        var midWashDiff = 0
        for row in 50..<90 {
            let start = row * moonNight.bytesPerRow
            let end = start + 100 * 4
            midWashDiff = max(
                midWashDiff,
                maximumPixelDifference(Array(moonNoneBytes[start..<end]), Array(moonNightBytes[start..<end]))
            )
        }
        #expect(midWashDiff <= 12, "Bottom horizon wash must stay ultra-subtle in the mid band")

        for floorEffect in [SettingsWeatherEffectKind.snow, .rain, .spring, .autumn] {
            let floorImage = try renderBackdropAtmosphereImage(effect: floorEffect)
            let floorBytes = try imageBytes(floorImage)
            let topBytes = floorImage.bytesPerRow * 8
            let topDiff = maximumPixelDifference(Array(moonNoneBytes[0..<topBytes]), Array(floorBytes[0..<topBytes]))
            #expect(topDiff <= 4, "Top edge of backdrop for \(floorEffect) must remain transparent")

            if floorEffect == .snow {
                let floorStart = floorImage.bytesPerRow * 124
                let floorDiff = maximumPixelDifference(Array(moonNoneBytes[floorStart..<floorBytes.count]), Array(floorBytes[floorStart..<floorBytes.count]))
                #expect(floorDiff > 60, "Bottom snowbank for .snow must render distinctly brighter than horizon wash")
            } else {
                var horizontalContrast = 0
                for row in 124..<floorImage.height {
                    let rowBase = row * floorImage.bytesPerRow
                    let ref0 = Int(floorBytes[rowBase])
                    let ref1 = Int(floorBytes[rowBase + 1])
                    let ref2 = Int(floorBytes[rowBase + 2])
                    for col in 1..<floorImage.width {
                        let idx = rowBase + col * 4
                        let d = max(
                            abs(Int(floorBytes[idx]) - ref0),
                            abs(Int(floorBytes[idx + 1]) - ref1),
                            abs(Int(floorBytes[idx + 2]) - ref2)
                        )
                        if d > horizontalContrast { horizontalContrast = d }
                    }
                }
                #expect(horizontalContrast > 20, "Bottom ground effect for \(floorEffect) must produce localized contrast beyond uniform wash")
            }
        }

        let rainSplashEarly = try renderBackdropAtmosphereImage(effect: .rain, time: 0.2, reduceMotion: false)
        let rainSplashLate = try renderBackdropAtmosphereImage(effect: .rain, time: 0.7, reduceMotion: false)
        let rainFloorStart = rainSplashEarly.bytesPerRow * 122
        let rainSplashDiff = maximumPixelDifference(
            Array(try imageBytes(rainSplashEarly)[rainFloorStart..<(try imageBytes(rainSplashEarly)).count]),
            Array(try imageBytes(rainSplashLate)[rainFloorStart..<(try imageBytes(rainSplashLate)).count])
        )
        #expect(rainSplashDiff > 20, "Raindrop collision splashes must visibly animate in the bottom floor strip")
        let rainFrozenA = try imageBytes(try renderBackdropAtmosphereImage(effect: .rain, time: 0.2, reduceMotion: true))
        let rainFrozenB = try imageBytes(try renderBackdropAtmosphereImage(effect: .rain, time: 0.7, reduceMotion: true))
        #expect(maximumPixelDifference(rainFrozenA, rainFrozenB) <= 1, "Reduce Motion must freeze raindrop collision splashes")

        let snowGlyph = try renderAmbientGlyph(effect: .snow)
        let frostGlyph = try renderAmbientGlyph(effect: .frost)
        #expect(maximumPixelDifference(snowGlyph, frostGlyph) > 20,
                "Frost glint glyph must render distinctly from falling snowflake")

        let fadeImage = try renderWeatherAmbientImage(effect: .snow, time: 0.14)
        let fadeData = try imageBytes(fadeImage)
        let topBytes = fadeImage.bytesPerRow * 8
        let lowerStart = fadeImage.bytesPerRow * 74
        let topDiff = maximumPixelDifference(Array(plainAmbientData[0..<topBytes]), Array(fadeData[0..<topBytes]))
        let lowerDiff = maximumPixelDifference(Array(plainAmbientData[lowerStart..<fadeData.count]), Array(fadeData[lowerStart..<fadeData.count]))
        #expect(topDiff <= 4, "Top edge of the bottom ambient band must fade cleanly to transparent")
        #expect(lowerDiff > 15, "Lower body of the bottom ambient band must remain visible")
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

    private func renderCircleHandle(isActive: Bool, isDragging: Bool, reduceMotion: Bool = false) throws -> Data {
        let renderer = ImageRenderer(
            content: BoundingBoxCircleHandle(
                diameter: 14,
                strokeWidth: 2,
                isActive: isActive,
                isDragging: isDragging,
                hitSize: 40
            )
            .background(Color.black)
            .environment(\._accessibilityReduceMotion, reduceMotion)
        )
        renderer.scale = 1
        let image = try #require(renderer.cgImage)
        return try #require(image.dataProvider?.data) as Data
    }

    private func renderWeatherInput(effect: SettingsWeatherEffectKind, colorScheme: ColorScheme, isCapsule: Bool = false) throws -> Data {
        try imageBytes(try renderWeatherInputImage(effect: effect, colorScheme: colorScheme, isCapsule: isCapsule))
    }

    private func renderWeatherInputImage(effect: SettingsWeatherEffectKind, colorScheme: ColorScheme, isCapsule: Bool = false) throws -> CGImage {
        let background: Color = colorScheme == .dark ? Color(white: 0.14) : .white
        let shape = isCapsule
            ? AnyShape(Capsule())
            : AnyShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        let renderer = ImageRenderer(
            content: shape
                .fill(background)
                .overlay {
                    SettingsWeatherInputDecoration(
                        cornerRadius: isCapsule ? 17 : 6,
                        isCapsule: isCapsule,
                        effectOverride: effect
                    )
                }
                .frame(width: 220, height: 34)
                .padding(.vertical, 8)
                .background(background)
                .environment(\.colorScheme, colorScheme)
        )
        renderer.scale = 1
        return try #require(renderer.cgImage)
    }

    @Test
    func smartRegionPreviewBorderUsesDashedStrokeWhileDraftsStaySolid() throws {
        #expect(ScreenshotCanvasStyle.smartRegionPreviewDashPattern == [4, 3])
        #expect(ScreenshotCanvasStyle.smartRegionPreviewLineWidth == 1)
        #expect(ScreenshotCanvasStyle.draftDashPattern.isEmpty)

        let outline = Path(ScreenshotRegionOutline.path(
            for: [CGRect(x: 10, y: 10, width: 100, height: 40)],
            cornerRadius: 4
        ))

        func renderStroke(dashed: Bool) throws -> Data {
            let renderer = ImageRenderer(
                content: ZStack {
                    Color.black
                    if dashed {
                        outline.stroke(
                            Color.white,
                            style: StrokeStyle(
                                lineWidth: ScreenshotCanvasStyle.smartRegionPreviewLineWidth,
                                dash: ScreenshotCanvasStyle.smartRegionPreviewDashPattern
                            )
                        )
                    } else {
                        outline.stroke(Color.white, lineWidth: 1.25)
                    }
                }
                .frame(width: 120, height: 60)
            )
            renderer.scale = 1
            return try imageBytes(try #require(renderer.cgImage))
        }

        let dashedPixels = try renderStroke(dashed: true)
        let solidPixels = try renderStroke(dashed: false)
        #expect(maximumPixelDifference(dashedPixels, solidPixels) > 40,
                "Smart region hover preview border must render dashes distinct from a solid stroke")
    }

    private func renderWeatherAmbientImage(
        effect: SettingsWeatherEffectKind,
        time: TimeInterval,
        reduceMotion: Bool = false
    ) throws -> CGImage {
        let renderer = ImageRenderer(
            content: ZStack {
                Color(white: 0.12)
                SettingsWeatherAmbientOverlay(effectOverride: effect, staticTime: time)
            }
            .frame(width: 320, height: SettingsWeatherGeometry.ambientBandHeight)
            .environment(\.colorScheme, .dark)
            .environment(\._accessibilityReduceMotion, reduceMotion)
        )
        renderer.scale = 1
        return try #require(renderer.cgImage)
    }

    private func renderBackdropAtmosphereImage(
        effect: SettingsWeatherEffectKind,
        time: TimeInterval = 0.5,
        reduceMotion: Bool = false
    ) throws -> CGImage {
        let renderer = ImageRenderer(
            content: ZStack {
                Color(white: 0.12)
                Canvas(opaque: false, rendersAsynchronously: false) { context, size in
                    SettingsWeatherAmbientOverlay.drawBackdropAtmosphere(
                        in: context,
                        size: size,
                        time: time,
                        effect: effect,
                        dark: true,
                        reduceMotion: reduceMotion
                    )
                }
            }
            .frame(width: 320, height: SettingsWeatherGeometry.ambientBandHeight)
        )
        renderer.scale = 1
        return try #require(renderer.cgImage)
    }

    private func renderAmbientGlyph(effect: SettingsWeatherEffectKind) throws -> Data {
        let sample = SettingsWeatherGeometry.ParticleSample(
            x: 16,
            y: 16,
            size: 4.5,
            opacity: 1.0,
            streakLength: 0,
            rotationRadians: 0
        )
        let renderer = ImageRenderer(
            content: ZStack {
                Color(white: 0.12)
                Canvas(opaque: false, rendersAsynchronously: false) { context, _ in
                    SettingsWeatherAmbientOverlay.drawParticle(
                        in: context,
                        sample: sample,
                        index: 0,
                        effect: effect,
                        dark: true
                    )
                }
            }
            .frame(width: 32, height: 32)
        )
        renderer.scale = 1
        return try imageBytes(try #require(renderer.cgImage))
    }

    private func imageBytes(_ image: CGImage) throws -> Data {
        try #require(image.dataProvider?.data) as Data
    }

    private func pathElementCount(_ path: CGPath) -> Int {
        var count = 0
        path.applyWithBlock { _ in count += 1 }
        return count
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

    private func maximumPixelDifference<C1: Collection, C2: Collection>(_ first: C1, _ second: C2) -> Int
        where C1.Element == UInt8, C2.Element == UInt8 {
        zip(first, second).map { abs(Int($0) - Int($1)) }.max() ?? 0
    }
}
