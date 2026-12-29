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
        #expect(SettingsWeatherEffectKind.resolveLiveWeather(from: snow, weatherEnabled: false) == .none)
        #expect(SettingsWeatherEffectKind.resolveLiveWeather(from: nil, weatherEnabled: true) == .none)

        for symbol in ["snowflake", "cloud.snow.fill", "cloud.sleet.fill", "cloud.hail.fill"] {
            #expect(SettingsWeatherEffectKind.resolveLiveWeather(from: makeSnapshot(symbol: symbol, temperature: 2), weatherEnabled: true) == .snow)
        }
        #expect(SettingsWeatherEffectKind.resolveLiveWeather(from: makeSnapshot(symbol: "cloud.bolt.rain.fill", temperature: 20), weatherEnabled: true) == .storm)
        for symbol in ["cloud.drizzle.fill", "cloud.rain.fill", "cloud.heavyrain.fill"] {
            #expect(SettingsWeatherEffectKind.resolveLiveWeather(from: makeSnapshot(symbol: symbol, temperature: 12), weatherEnabled: true) == .rain)
        }
        #expect(SettingsWeatherEffectKind.resolveLiveWeather(from: makeSnapshot(symbol: "sun.max.fill", temperature: -2), weatherEnabled: true) == .sunny)
        #expect(SettingsWeatherEffectKind.resolveLiveWeather(from: makeSnapshot(symbol: "cloud.sun.fill", temperature: -2), weatherEnabled: true) == .sunny)
        #expect(SettingsWeatherEffectKind.resolveLiveWeather(from: makeSnapshot(symbol: "moon.stars.fill", temperature: -5), weatherEnabled: true) == .clearNight)
        #expect(SettingsWeatherEffectKind.resolveLiveWeather(from: makeSnapshot(symbol: "cloud.fog.fill", temperature: 0), weatherEnabled: true) == .mist)
        #expect(SettingsWeatherEffectKind.resolveLiveWeather(from: makeSnapshot(symbol: "cloud.fill", temperature: 0), weatherEnabled: true) == .mist)
        #expect(SettingsWeatherEffectKind.resolveLiveWeather(from: makeSnapshot(symbol: "questionmark.circle", temperature: 10), weatherEnabled: true) == .none)
        #expect(SettingsWeatherEffectKind.resolveLiveWeather(from: nil, weatherEnabled: false, weatherDebugOverride: .frost) == .frost)
        #expect(SettingsWeatherEffectKind.resolveLiveWeather(from: nil, weatherEnabled: false, weatherDebugOverride: .snow) == .snow)

        #expect(SettingsWeatherEffectKind.resolveInputDecoration(from: snow, weatherEnabled: false) == .none)
        #expect(SettingsWeatherEffectKind.resolveInputDecoration(from: makeSnapshot(symbol: "sun.max.fill", temperature: -2), weatherEnabled: true) == .frost)
        #expect(SettingsWeatherEffectKind.resolveInputDecoration(from: makeSnapshot(symbol: "sun.max.fill", temperature: 18), weatherEnabled: true) == .sunny)
        #expect(SettingsWeatherEffectKind.resolveInputDecoration(from: makeSnapshot(symbol: "cloud.fog.fill", temperature: 0), weatherEnabled: true) == .frost)
        #expect(SettingsWeatherEffectKind.resolveInputDecoration(from: makeSnapshot(symbol: "cloud.fog.fill", temperature: 8), weatherEnabled: true) == .mist)
        #expect(SettingsWeatherEffectKind.resolveInputDecoration(from: makeSnapshot(symbol: "moon.stars.fill", temperature: -5), weatherEnabled: true) == .frost)
        #expect(SettingsWeatherEffectKind.resolveInputDecoration(from: makeSnapshot(symbol: "moon.stars.fill", temperature: 12), weatherEnabled: true) == .clearNight)
        #expect(SettingsWeatherEffectKind.resolveInputDecoration(from: makeSnapshot(symbol: "questionmark.circle", temperature: 10), weatherEnabled: true) == .none)
        #expect(SettingsWeatherEffectKind.resolveInputDecoration(from: nil, weatherEnabled: false, weatherDebugOverride: .frost) == .frost)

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

        // Seasonal fallback when scenery is enabled with weather off or calm warm sun.
        #expect(SettingsWeatherEffectKind.resolveInputDecoration(
            from: nil,
            weatherEnabled: false,
            scenerySeason: .spring,
            sceneryEnabled: true
        ) == .spring)
        #expect(SettingsWeatherEffectKind.resolveInputDecoration(
            from: makeSnapshot(symbol: "sun.max.fill", temperature: 22),
            weatherEnabled: true,
            scenerySeason: .spring,
            sceneryEnabled: true
        ) == .spring)

        // Active precipitation or freezing weather takes precedence over seasonal fallback.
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
        ) == .frost)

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

        #expect(SettingsWeatherGeometry.frostCornerBranches(in: CGRect(x: 0, y: 0, width: 20, height: 14), isLeadingBottom: true).isEmpty)
        #expect(SettingsWeatherGeometry.frostCornerBranches(in: CGRect(x: CGFloat.nan, y: 0, width: 120, height: 30), isLeadingBottom: false).isEmpty)

        for rect in [CGRect(x: 0, y: 0, width: 240, height: 36), CGRect(x: 0, y: 0, width: 100, height: 28), CGRect(x: 0, y: 0, width: 28, height: 18)] {
            for isCapsule in [false, true] {
                let leading = SettingsWeatherGeometry.frostCornerBranches(in: rect, isLeadingBottom: true, isCapsule: isCapsule)
                let trailing = SettingsWeatherGeometry.frostCornerBranches(in: rect, isLeadingBottom: false, isCapsule: isCapsule)
                #expect(!leading.isEmpty && !trailing.isEmpty)
                for branch in leading {
                    #expect(branch.start.x <= rect.minX + rect.width * 0.28 + 0.001)
                    #expect(branch.end.x <= rect.minX + rect.width * 0.28 + 0.001)
                }
                for branch in trailing {
                    #expect(branch.start.x >= rect.maxX - rect.width * 0.28 - 0.001)
                    #expect(branch.end.x >= rect.maxX - rect.width * 0.28 - 0.001)
                }
                let leadingAccents = SettingsWeatherGeometry.seasonalCornerAccents(in: rect, isLeadingBottom: true, isCapsule: isCapsule)
                let trailingAccents = SettingsWeatherGeometry.seasonalCornerAccents(in: rect, isLeadingBottom: false, isCapsule: isCapsule)
                #expect(!leadingAccents.isEmpty && !trailingAccents.isEmpty)
                for accent in leadingAccents {
                    #expect(accent.center.x <= rect.minX + rect.width * 0.28 + 0.001)
                }
                for accent in trailingAccents {
                    #expect(accent.center.x >= rect.maxX - rect.width * 0.28 - 0.001)
                }
            }
        }
        let capsuleFrost = SettingsWeatherGeometry.frostCornerBranches(in: capsuleRect, isLeadingBottom: true, isCapsule: true)
        #expect((capsuleFrost.first?.start.x ?? 0) > 4.0,
                "Capsule frost tendrils must start inside the rounded pill curve so they are not clipped away")

        #expect(SettingsWeatherGeometry.ambientBandHeight >= 136 && SettingsWeatherGeometry.ambientBandHeight <= 170,
                "Settings ambient band must stay within bottom 1/5 to 1/4 of the 680pt window")

        let size = CGSize(width: 400, height: SettingsWeatherGeometry.ambientBandHeight)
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
        for effect in [SettingsWeatherEffectKind.snow, .frost, .rain, .sunny, .spring, .summer, .autumn] {
            let early = try imageBytes(try renderWeatherAmbientImage(effect: effect, time: 0.5))
            let late = try imageBytes(try renderWeatherAmbientImage(effect: effect, time: 2.2))
            #expect(maximumPixelDifference(plainAmbientData, early) > 15, "Ambient \(effect) must render visibly")
            #expect(maximumPixelDifference(early, late) > 10, "Ambient \(effect) must move over time")

            let frozenA = try imageBytes(try renderWeatherAmbientImage(effect: effect, time: 0.5, reduceMotion: true))
            let frozenB = try imageBytes(try renderWeatherAmbientImage(effect: effect, time: 2.2, reduceMotion: true))
            #expect(maximumPixelDifference(frozenA, frozenB) <= 1, "Reduce Motion must freeze ambient \(effect) overlay")
        }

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
                .background(background)
                .environment(\.colorScheme, colorScheme)
        )
        renderer.scale = 1
        let image = try #require(renderer.cgImage)
        return try #require(image.dataProvider?.data) as Data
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
