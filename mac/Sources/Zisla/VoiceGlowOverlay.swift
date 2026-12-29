@preconcurrency import AVFoundation
import SwiftUI
import ZislaCore

/// Real-time audio RMS extraction and asymmetric attack/release smoothing for the voice island glow.
enum VoiceAudioLevelMeter {
    static let floorDecibels: Float = -50
    static let ceilingDecibels: Float = -6
    static let attackTimeConstant: TimeInterval = 0.065
    static let releaseTimeConstant: TimeInterval = 0.22

    /// Extracts a normalized `0...1` perceptual loudness level from an audio PCM buffer.
    nonisolated static func normalizedLevel(from buffer: AVAudioPCMBuffer) -> Float {
        let frameCount = Int(buffer.frameLength)
        guard frameCount > 0 else { return 0 }
        let channelCount = max(1, Int(buffer.format.channelCount))

        var sumSquares: Double = 0
        var sampleCount = 0

        if let floatChannels = buffer.floatChannelData {
            for channel in 0..<channelCount {
                let samples = floatChannels[channel]
                for index in 0..<frameCount {
                    let value = samples[index]
                    guard value.isFinite else { continue }
                    let doubleValue = Double(value)
                    sumSquares += doubleValue * doubleValue
                    sampleCount += 1
                }
            }
        } else if let int16Channels = buffer.int16ChannelData {
            let scale = 1.0 / Double(Int16.max)
            for channel in 0..<channelCount {
                let samples = int16Channels[channel]
                for index in 0..<frameCount {
                    let normalized = Double(samples[index]) * scale
                    sumSquares += normalized * normalized
                    sampleCount += 1
                }
            }
        } else if let int32Channels = buffer.int32ChannelData {
            let scale = 1.0 / Double(Int32.max)
            for channel in 0..<channelCount {
                let samples = int32Channels[channel]
                for index in 0..<frameCount {
                    let normalized = Double(samples[index]) * scale
                    sumSquares += normalized * normalized
                    sampleCount += 1
                }
            }
        }

        guard sampleCount > 0 else { return 0 }
        let rms = Float(sqrt(sumSquares / Double(sampleCount)))
        return normalizedLevel(fromRMS: rms)
    }

    nonisolated static func normalizedLevel(fromRMS rms: Float) -> Float {
        guard rms.isFinite, rms > 0 else { return 0 }
        let decibels = 20 * log10(rms)
        let span = ceilingDecibels - floorDecibels
        guard span > 0 else { return 0 }
        return min(1, max(0, (decibels - floorDecibels) / span))
    }

    /// Asymmetric exponential envelope matching LeiBox Voice Glow's quick rise and smooth falloff.
    nonisolated static func smoothed(current: Float, target: Float, dt: TimeInterval) -> Float {
        let safeCurrent = current.isFinite ? min(1, max(0, current)) : 0
        let safeTarget = target.isFinite ? min(1, max(0, target)) : 0
        guard dt.isFinite, dt > 0 else { return safeTarget }
        let timeConstant = safeTarget >= safeCurrent ? attackTimeConstant : releaseTimeConstant
        let factor = Float(1 - exp(-dt / timeConstant))
        let next = safeCurrent + (safeTarget - safeCurrent) * factor
        return next < 0.004 && safeTarget == 0 ? 0 : min(1, max(0, next))
    }
}

/// Luminous voice-reactive edge glow inspired by LeiBox's Voice Glow.
///
/// Renders nothing when `level <= 0.001` so idle/silent surfaces and pixel-exact layout tests remain unaffected.
struct VoiceGlowOverlay: View {
    let level: CGFloat
    let isRecording: Bool
    let edge: IslandEdge
    var staticTime: TimeInterval? = nil

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    private var clampedLevel: CGFloat {
        level.isFinite ? min(1, max(0, level)) : 0
    }

    var body: some View {
        if isRecording, clampedLevel > 0.001 {
            Group {
                if reduceTransparency {
                    reducedTransparencyBar
                } else if reduceMotion {
                    glowCanvas(at: 0)
                } else if let staticTime {
                    glowCanvas(at: staticTime)
                } else {
                    TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { context in
                        glowCanvas(at: context.date.timeIntervalSinceReferenceDate)
                    }
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }

    private var reducedTransparencyBar: some View {
        GeometryReader { proxy in
            let thickness = 1.5 + clampedLevel * 2.0
            let bar = Rectangle()
                .fill(Color.cyan.opacity(0.65 + Double(clampedLevel) * 0.35))
            switch edge {
            case .top:
                bar.frame(width: proxy.size.width * (0.4 + clampedLevel * 0.6), height: thickness)
                    .position(x: proxy.size.width / 2, y: proxy.size.height - thickness / 2)
            case .bottom:
                bar.frame(width: proxy.size.width * (0.4 + clampedLevel * 0.6), height: thickness)
                    .position(x: proxy.size.width / 2, y: thickness / 2)
            case .left:
                bar.frame(width: thickness, height: proxy.size.height * (0.4 + clampedLevel * 0.6))
                    .position(x: proxy.size.width - thickness / 2, y: proxy.size.height / 2)
            case .right:
                bar.frame(width: thickness, height: proxy.size.height * (0.4 + clampedLevel * 0.6))
                    .position(x: thickness / 2, y: proxy.size.height / 2)
            }
        }
    }

    private func glowCanvas(at time: TimeInterval) -> some View {
        let intensity = Double(clampedLevel)
        return Canvas { context, size in
            guard size.width > 0, size.height > 0 else { return }
            let lobes: [(basePos: Double, speed: Double, phase: Double, radiusRatio: Double, color: Color)] = [
                (0.28, 1.35, 0.0, 0.38, Color(red: 0.28, green: 0.78, blue: 1.0)),
                (0.52, -1.05, 1.8, 0.44, Color(red: 0.36, green: 0.56, blue: 1.0)),
                (0.74, 1.55, 3.4, 0.36, Color(red: 0.62, green: 0.46, blue: 1.0)),
            ]
            for lobe in lobes {
                let drift = reduceMotion ? 0 : sin(time * lobe.speed + lobe.phase) * 0.10
                let normalizedAxis = min(0.92, max(0.08, lobe.basePos + drift))
                let center: CGPoint
                let radius: CGFloat
                switch edge {
                case .top:
                    center = CGPoint(x: size.width * normalizedAxis, y: size.height + 2)
                    radius = max(size.width * lobe.radiusRatio, size.height * 0.55) * (0.65 + 0.55 * clampedLevel)
                case .bottom:
                    center = CGPoint(x: size.width * normalizedAxis, y: -2)
                    radius = max(size.width * lobe.radiusRatio, size.height * 0.55) * (0.65 + 0.55 * clampedLevel)
                case .left:
                    center = CGPoint(x: size.width + 2, y: size.height * normalizedAxis)
                    radius = max(size.height * lobe.radiusRatio, size.width * 0.35) * (0.65 + 0.55 * clampedLevel)
                case .right:
                    center = CGPoint(x: -2, y: size.height * normalizedAxis)
                    radius = max(size.height * lobe.radiusRatio, size.width * 0.35) * (0.65 + 0.55 * clampedLevel)
                }
                let alpha = (0.14 + intensity * 0.34)
                let ellipseWidth = edge.isVertical ? radius * 1.1 : radius * 2
                let ellipseHeight = edge.isVertical ? radius * 2 : radius * 1.1
                context.fill(
                    Path(ellipseIn: CGRect(
                        x: center.x - ellipseWidth / 2,
                        y: center.y - ellipseHeight / 2,
                        width: ellipseWidth,
                        height: ellipseHeight
                    )),
                    with: .radialGradient(
                        Gradient(stops: [
                            .init(color: lobe.color.opacity(alpha), location: 0),
                            .init(color: lobe.color.opacity(alpha * 0.45), location: 0.45),
                            .init(color: .clear, location: 1),
                        ]),
                        center: center,
                        startRadius: 0,
                        endRadius: radius
                    )
                )
            }
        }
        .blendMode(.screen)
        .drawingGroup()
    }
}
