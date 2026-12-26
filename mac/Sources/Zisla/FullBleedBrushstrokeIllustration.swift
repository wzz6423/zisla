import AppKit
import SwiftUI

enum FullBleedBrushstrokeTheme: CaseIterable, Equatable, Sendable {
    case updateRelease
    case updateInstalled

    func palette(for colorScheme: ColorScheme, increasedContrast: Bool = false) -> FullBleedBrushstrokePalette {
        let base: FullBleedBrushstrokePalette
        switch (self, colorScheme) {
        case (.updateRelease, .dark):
            base = FullBleedBrushstrokePalette(
                baseTop: .init(r: 0.05, g: 0.27, b: 0.14),
                baseMid: .init(r: 0.12, g: 0.44, b: 0.19),
                baseWarm: .init(r: 0.46, g: 0.68, b: 0.22),
                deepStroke: .init(r: 0.04, g: 0.24, b: 0.13),
                midStroke: .init(r: 0.16, g: 0.52, b: 0.22),
                highlightStroke: .init(r: 0.42, g: 0.72, b: 0.26),
                sunlitTip: .init(r: 0.84, g: 0.89, b: 0.36),
                letterLight: .init(r: 0.96, g: 0.99, b: 0.93),
                letterWarm: .init(r: 0.90, g: 0.96, b: 0.84),
                scrimOpacity: 0.14
            )
        case (.updateRelease, _):
            base = FullBleedBrushstrokePalette(
                baseTop: .init(r: 0.07, g: 0.37, b: 0.18),
                baseMid: .init(r: 0.18, g: 0.57, b: 0.24),
                baseWarm: .init(r: 0.68, g: 0.84, b: 0.28),
                deepStroke: .init(r: 0.06, g: 0.32, b: 0.16),
                midStroke: .init(r: 0.20, g: 0.60, b: 0.24),
                highlightStroke: .init(r: 0.48, g: 0.79, b: 0.28),
                sunlitTip: .init(r: 0.93, g: 0.94, b: 0.44),
                letterLight: .init(r: 0.98, g: 1.00, b: 0.96),
                letterWarm: .init(r: 0.92, g: 0.97, b: 0.86),
                scrimOpacity: 0.10
            )
        case (.updateInstalled, .dark):
            base = FullBleedBrushstrokePalette(
                baseTop: .init(r: 0.09, g: 0.23, b: 0.18),
                baseMid: .init(r: 0.16, g: 0.36, b: 0.26),
                baseWarm: .init(r: 0.36, g: 0.52, b: 0.34),
                deepStroke: .init(r: 0.07, g: 0.19, b: 0.15),
                midStroke: .init(r: 0.19, g: 0.41, b: 0.29),
                highlightStroke: .init(r: 0.37, g: 0.60, b: 0.38),
                sunlitTip: .init(r: 0.66, g: 0.78, b: 0.48),
                letterLight: .init(r: 0.95, g: 0.98, b: 0.94),
                letterWarm: .init(r: 0.88, g: 0.94, b: 0.86),
                scrimOpacity: 0.14
            )
        case (.updateInstalled, _):
            base = FullBleedBrushstrokePalette(
                baseTop: .init(r: 0.14, g: 0.36, b: 0.27),
                baseMid: .init(r: 0.25, g: 0.52, b: 0.36),
                baseWarm: .init(r: 0.56, g: 0.74, b: 0.44),
                deepStroke: .init(r: 0.11, g: 0.30, b: 0.22),
                midStroke: .init(r: 0.26, g: 0.55, b: 0.36),
                highlightStroke: .init(r: 0.48, g: 0.72, b: 0.44),
                sunlitTip: .init(r: 0.82, g: 0.89, b: 0.54),
                letterLight: .init(r: 0.98, g: 1.00, b: 0.96),
                letterWarm: .init(r: 0.91, g: 0.96, b: 0.88),
                scrimOpacity: 0.10
            )
        }
        guard increasedContrast else { return base }
        return FullBleedBrushstrokePalette(
            baseTop: base.baseTop,
            baseMid: base.baseMid,
            baseWarm: base.baseWarm,
            deepStroke: base.deepStroke,
            midStroke: base.midStroke,
            highlightStroke: base.highlightStroke,
            sunlitTip: base.sunlitTip,
            letterLight: base.letterLight,
            letterWarm: base.letterWarm,
            scrimOpacity: max(base.scrimOpacity, 0.34)
        )
    }
}

struct FullBleedBrushstrokePalette: Equatable, Sendable {
    struct RGB: Equatable, Sendable {
        let r: Double
        let g: Double
        let b: Double

        func color(opacity: Double = 1) -> Color {
            Color(red: r, green: g, blue: b, opacity: opacity)
        }
    }

    let baseTop: RGB
    let baseMid: RGB
    let baseWarm: RGB
    let deepStroke: RGB
    let midStroke: RGB
    let highlightStroke: RGB
    let sunlitTip: RGB
    let letterLight: RGB
    let letterWarm: RGB
    let scrimOpacity: Double
}

struct FullBleedBrushstrokeStrokeSpec: Equatable, Sendable {
    enum Layer: Int, Equatable, Sendable {
        case canopy
        case body
        case highlight
        case fringe
    }

    enum Tone: Equatable, Sendable {
        case deep
        case mid
        case highlight
        case sunlit
    }

    let layer: Layer
    let tone: Tone
    let anchorX: Double
    let anchorY: Double
    let angle: Double
    let length: Double
    let width: Double
    let opacity: Double
    let flexWeight: Double
    let swayAmplitude: Double
    let swaySpeed: Double
    let phase: Double

    static func strokeSpecs(for theme: FullBleedBrushstrokeTheme) -> [FullBleedBrushstrokeStrokeSpec] {
        let seedOffset: UInt64 = theme == .updateRelease ? 0x5A17_9C21 : 0x3D49_E8B5
        var state = seedOffset
        func nextUnit() -> Double {
            state &+= 0x9E37_79B9_7F4A_7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            z ^= z >> 31
            return Double(z & 0xFFFF_FFFF) / Double(UInt32.max)
        }

        // Irregular organic lower contour mirroring the reference oil-pastel meadow fringe.
        func fringeContour(at x: Double) -> Double {
            let centerDip = exp(-pow((x - 0.56) / 0.14, 2)) * 0.13
            let leftSweep = exp(-pow((x - 0.16) / 0.18, 2)) * 0.05
            let rightSweep = exp(-pow((x - 0.88) / 0.16, 2)) * 0.04
            let ripple = sin(x * 19.0 + (theme == .updateRelease ? 0.4 : 1.7)) * 0.028
            return min(0.89, 0.72 + centerDip + leftSweep + rightSweep + ripple)
        }

        var specs: [FullBleedBrushstrokeStrokeSpec] = []
        specs.reserveCapacity(260)

        for index in 0..<54 {
            let u = (Double(index) + (nextUnit() - 0.5) * 0.7) / 53.0
            let x = -0.05 + u * 1.10
            let y = -0.06 + nextUnit() * 0.44
            let slope = -0.58 + (nextUnit() - 0.5) * 0.46 + (x - 0.5) * 0.18
            specs.append(FullBleedBrushstrokeStrokeSpec(
                layer: .canopy,
                tone: nextUnit() < 0.62 ? .deep : .mid,
                anchorX: x,
                anchorY: y,
                angle: slope,
                length: 0.24 + nextUnit() * 0.18,
                width: 0.085 + nextUnit() * 0.055,
                opacity: 0.74 + nextUnit() * 0.22,
                flexWeight: 0.55,
                swayAmplitude: 0.08,
                swaySpeed: 1.55 + nextUnit() * 0.45,
                phase: nextUnit() * .pi * 2
            ))
        }

        for index in 0..<92 {
            let u = (Double(index) + (nextUnit() - 0.5) * 0.8) / 91.0
            let x = -0.03 + u * 1.06
            let limitY = fringeContour(at: min(max(x, 0), 1)) - 0.07
            let y = 0.04 + nextUnit() * max(0.32, limitY - 0.04)
            let edgeSun = abs(x - 0.5) * 0.85 + y * 0.65
            let tone: Tone = if edgeSun > 0.82 && nextUnit() < 0.55 {
                .highlight
            } else if y < 0.26 && nextUnit() < 0.52 {
                .deep
            } else {
                .mid
            }
            let slope = -0.52 + (nextUnit() - 0.5) * 0.56 + (x > 0.5 ? -0.10 : 0.10)
            specs.append(FullBleedBrushstrokeStrokeSpec(
                layer: .body,
                tone: tone,
                anchorX: x,
                anchorY: y,
                angle: slope,
                length: 0.15 + nextUnit() * 0.14,
                width: 0.038 + nextUnit() * 0.030,
                opacity: 0.60 + nextUnit() * 0.28,
                flexWeight: 0.88,
                swayAmplitude: 0.13,
                swaySpeed: 1.85 + nextUnit() * 0.55,
                phase: nextUnit() * .pi * 2
            ))
        }

        for index in 0..<56 {
            let sideBias = index.isMultiple(of: 3) ? nextUnit() : (index.isMultiple(of: 2) ? nextUnit() * 0.34 : 0.66 + nextUnit() * 0.34)
            let x = -0.02 + sideBias * 1.04
            let limitY = fringeContour(at: min(max(x, 0), 1))
            let y = max(0.24, limitY - 0.34 + nextUnit() * 0.30)
            let tone: Tone = (y > limitY - 0.16 || sideBias < 0.26 || sideBias > 0.78) ? .sunlit : .highlight
            let slope = -0.44 + (nextUnit() - 0.5) * 0.62
            specs.append(FullBleedBrushstrokeStrokeSpec(
                layer: .highlight,
                tone: tone,
                anchorX: x,
                anchorY: y,
                angle: slope,
                length: 0.12 + nextUnit() * 0.11,
                width: 0.024 + nextUnit() * 0.022,
                opacity: 0.56 + nextUnit() * 0.32,
                flexWeight: 1.12,
                swayAmplitude: 0.17,
                swaySpeed: 2.05 + nextUnit() * 0.60,
                phase: nextUnit() * .pi * 2
            ))
        }

        for index in 0..<58 {
            let u = (Double(index) + (nextUnit() - 0.5) * 0.65) / 57.0
            let x = -0.02 + u * 1.04
            let contourY = fringeContour(at: min(max(x, 0), 1))
            let y = contourY - 0.05 + (nextUnit() - 0.5) * 0.08
            let isSideCorner = x < 0.28 || x > 0.74
            let tone: Tone = isSideCorner ? .sunlit : (nextUnit() < 0.52 ? .highlight : .mid)
            let slope = -0.48 + (nextUnit() - 0.5) * 0.68
            specs.append(FullBleedBrushstrokeStrokeSpec(
                layer: .fringe,
                tone: tone,
                anchorX: x,
                anchorY: y,
                angle: slope,
                length: 0.10 + nextUnit() * 0.09,
                width: 0.018 + nextUnit() * 0.018,
                opacity: 0.68 + nextUnit() * 0.28,
                flexWeight: 1.32,
                swayAmplitude: 0.21,
                swaySpeed: 2.25 + nextUnit() * 0.62,
                phase: nextUnit() * .pi * 2
            ))
        }
        return specs
    }
}

/// Painterly cream-white oil-pastel dab sampled from the centered version lettering glyph mask.
struct FullBleedBrushstrokeTitleDab: Equatable, Sendable {
    let anchorX: Double
    let anchorY: Double
    let angle: Double
    let length: Double
    let width: Double
    let usesWarmTone: Bool
    let opacity: Double
    let phase: Double
}

enum FullBleedBrushstrokeTitleSampler {
    @MainActor
    private static var cache: [String: [FullBleedBrushstrokeTitleDab]] = [:]

    @MainActor
    static func dabs(for title: String) -> [FullBleedBrushstrokeTitleDab] {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        if let cached = cache[trimmed] {
            return cached
        }
        if cache.count >= 24 {
            cache.removeAll(keepingCapacity: true)
        }
        let generated = sampleGlyphDabs(for: trimmed)
        cache[trimmed] = generated
        return generated
    }

    private static func sampleGlyphDabs(for text: String) -> [FullBleedBrushstrokeTitleDab] {
        let bmpW = 320
        let bmpH = 84
        var alphaPixels = [UInt8](repeating: 0, count: bmpW * bmpH)
        let colorSpace = CGColorSpaceCreateDeviceGray()
        guard let ctx = CGContext(
            data: &alphaPixels,
            width: bmpW,
            height: bmpH,
            bitsPerComponent: 8,
            bytesPerRow: bmpW,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.none.rawValue
        ) else { return [] }

        ctx.setFillColor(gray: 0, alpha: 1)
        ctx.fill(CGRect(x: 0, y: 0, width: bmpW, height: bmpH))

        let baseFont = NSFont.systemFont(ofSize: 48, weight: .heavy)
        let roundedDescriptor = baseFont.fontDescriptor.withDesign(.rounded) ?? baseFont.fontDescriptor
        var fontSize: CGFloat = 48
        var font = NSFont(descriptor: roundedDescriptor, size: fontSize) ?? baseFont
        var attributes: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: NSColor.white,
        ]
        var measured = (text as NSString).size(withAttributes: attributes)
        let maxW = CGFloat(bmpW) * 0.84
        if measured.width > maxW, measured.width > 0 {
            fontSize = max(18, floor(fontSize * (maxW / measured.width)))
            font = NSFont(descriptor: roundedDescriptor, size: fontSize) ?? NSFont.systemFont(ofSize: fontSize, weight: .heavy)
            attributes[.font] = font
            measured = (text as NSString).size(withAttributes: attributes)
        }

        let drawRect = CGRect(
            x: (CGFloat(bmpW) - measured.width) * 0.5,
            y: (CGFloat(bmpH) - measured.height) * 0.5,
            width: measured.width,
            height: measured.height
        )
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
        (text as NSString).draw(in: drawRect, withAttributes: attributes)
        NSGraphicsContext.restoreGraphicsState()

        // Find tight filled glyph bounds so the version lettering sits centered in the meadow.
        var minX = bmpW, maxX = -1, minY = bmpH, maxY = -1
        for y in 0..<bmpH {
            for x in 0..<bmpW where alphaPixels[y * bmpW + x] > 110 {
                if x < minX { minX = x }
                if x > maxX { maxX = x }
                if y < minY { minY = y }
                if y > maxY { maxY = y }
            }
        }
        guard maxX >= minX, maxY >= minY else { return [] }

        var hashState: UInt64 = 0x71E4_B3A9
        for scalar in text.unicodeScalars {
            hashState = (hashState &* 131) &+ UInt64(scalar.value)
        }
        func nextUnit() -> Double {
            hashState &+= 0x9E37_79B9_7F4A_7C15
            var z = hashState
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            z ^= z >> 31
            return Double(z & 0xFFFF_FFFF) / Double(UInt32.max)
        }

        let glyphW = Double(maxX - minX + 1)
        let glyphH = Double(maxY - minY + 1)
        let step = max(3, Int((sqrt((glyphW * glyphH) / 340.0)).rounded()))
        let targetWidthFraction = min(0.76, max(0.34, glyphW / 290.0))
        let targetHeightFraction = 0.35

        var result: [FullBleedBrushstrokeTitleDab] = []
        result.reserveCapacity(360)
        var y = minY
        while y <= maxY {
            var x = minX
            while x <= maxX {
                if alphaPixels[y * bmpW + x] > 120 {
                    let u = (Double(x - minX) + (nextUnit() - 0.5) * Double(step) * 0.55) / max(1, glyphW)
                    let v = (Double(y - minY) + (nextUnit() - 0.5) * Double(step) * 0.55) / max(1, glyphH)
                    let anchorX = 0.5 + (u - 0.5) * targetWidthFraction
                    // Center painted version in the rich upper-middle band of the meadow (like "Welcome" in the video).
                    let anchorY = 0.39 + (v - 0.5) * targetHeightFraction
                    result.append(FullBleedBrushstrokeTitleDab(
                        anchorX: anchorX,
                        anchorY: anchorY,
                        angle: -0.45 + (nextUnit() - 0.5) * 1.1,
                        length: 0.048 + nextUnit() * 0.030,
                        width: 0.026 + nextUnit() * 0.018,
                        usesWarmTone: nextUnit() < 0.35,
                        opacity: 0.86 + nextUnit() * 0.14,
                        phase: nextUnit() * .pi * 2
                    ))
                }
                x += step
            }
            y += step
        }
        return result
    }
}

enum FullBleedBrushstrokeInteraction {
    struct Snapshot: Equatable, Sendable {
        let pointer: CGPoint?
        let velocity: CGVector

        static let empty = Snapshot(pointer: nil, velocity: .zero)
    }

    struct BristleState: Equatable, Sendable {
        var offsetX: Double = 0
        var offsetY: Double = 0
        var angleOffset: Double = 0
        var vx: Double = 0
        var vy: Double = 0
        var vAngle: Double = 0

        var isAtRest: Bool {
            abs(offsetX) < 0.02 && abs(offsetY) < 0.02 && abs(angleOffset) < 0.002
                && abs(vx) < 0.05 && abs(vy) < 0.05 && abs(vAngle) < 0.01
        }
    }

    struct SpringField: Equatable, Sendable {
        var bristles: [BristleState]
        var titleDabs: [BristleState]

        init(count: Int, titleDabCount: Int = 0) {
            bristles = Array(repeating: BristleState(), count: count)
            titleDabs = Array(repeating: BristleState(), count: titleDabCount)
        }

        mutating func reset() {
            for idx in bristles.indices { bristles[idx] = BristleState() }
            for idx in titleDabs.indices { titleDabs[idx] = BristleState() }
        }

        mutating func step(
            dt rawDT: TimeInterval,
            size: CGSize,
            specs: [FullBleedBrushstrokeStrokeSpec],
            titleDabSpecs: [FullBleedBrushstrokeTitleDab] = [],
            snapshot: Snapshot,
            reduceMotion: Bool
        ) {
            if bristles.count != specs.count {
                bristles = Array(repeating: BristleState(), count: specs.count)
            }
            if titleDabs.count != titleDabSpecs.count {
                titleDabs = Array(repeating: BristleState(), count: titleDabSpecs.count)
            }
            guard !reduceMotion, size.width.isFinite, size.height.isFinite, size.width > 0, size.height > 0 else {
                reset()
                return
            }
            let dt = min(max(rawDT.isFinite ? rawDT : 0, 0), 1.0 / 24.0)
            guard dt > 0 else { return }

            let pointerPx: CGPoint?
            let velPx: CGVector
            if let pointer = snapshot.pointer, pointer.x.isFinite, pointer.y.isFinite {
                pointerPx = CGPoint(x: pointer.x * size.width, y: pointer.y * size.height)
                velPx = CGVector(
                    dx: min(max(snapshot.velocity.dx, -4.5), 4.5) * size.width,
                    dy: min(max(snapshot.velocity.dy, -4.5), 4.5) * size.height
                )
            } else {
                pointerPx = nil
                velPx = .zero
            }

            let brushRadius = min(max(min(size.width, size.height) * 0.46, 36), 60)

            for idx in specs.indices {
                let spec = specs[idx]
                let stiffness = 62.0 + spec.flexWeight * 20.0
                let damping = 2.0 * 0.50 * sqrt(stiffness)
                integrateParticle(
                    &bristles[idx],
                    anchorX: spec.anchorX * size.width,
                    anchorY: spec.anchorY * size.height,
                    flexWeight: spec.flexWeight,
                    stiffness: stiffness,
                    damping: damping,
                    brushRadius: brushRadius,
                    pointerPx: pointerPx,
                    velPx: velPx,
                    dt: dt
                )
            }

            // White painted lettering dabs scatter crisply under the cursor and snap back cleanly.
            let letterRadius = brushRadius * 0.82
            for idx in titleDabSpecs.indices {
                let dab = titleDabSpecs[idx]
                let stiffness = 92.0
                let damping = 2.0 * 0.54 * sqrt(stiffness)
                integrateParticle(
                    &titleDabs[idx],
                    anchorX: dab.anchorX * size.width,
                    anchorY: dab.anchorY * size.height,
                    flexWeight: 1.15,
                    stiffness: stiffness,
                    damping: damping,
                    brushRadius: letterRadius,
                    pointerPx: pointerPx,
                    velPx: velPx,
                    dt: dt
                )
            }
        }

        private func integrateParticle(
            _ state: inout BristleState,
            anchorX: Double,
            anchorY: Double,
            flexWeight: Double,
            stiffness: Double,
            damping: Double,
            brushRadius: Double,
            pointerPx: CGPoint?,
            velPx: CGVector,
            dt: TimeInterval
        ) {
            let cx = anchorX + state.offsetX
            let cy = anchorY + state.offsetY

            var ax = -stiffness * state.offsetX - damping * state.vx
            var ay = -stiffness * state.offsetY - damping * state.vy
            var aAngle = -stiffness * 1.05 * state.angleOffset - damping * state.vAngle

            if let p = pointerPx {
                let dx = cx - p.x
                let dy = cy - p.y
                let dist = hypot(dx, dy)
                if dist < brushRadius {
                    let ratio = 1.0 - dist / brushRadius
                    let falloff = ratio * ratio * flexWeight
                    let partX = dx / hypot(dx, 12.0)
                    let partY = dy / hypot(dy, 12.0)
                    // Viscous brush drag + stiffness-scaled parting disperse strokes directly along the cursor wake.
                    ax += (velPx.dx * 6.5 + stiffness * 22.0 * partX) * falloff
                    ay += (velPx.dy * 6.0 + stiffness * 16.0 * partY) * falloff
                    aAngle += (velPx.dx * 0.065 + partX * 36.0) * falloff
                }
            }

            state.vx = min(max(state.vx + ax * dt, -760), 760)
            state.vy = min(max(state.vy + ay * dt, -640), 640)
            state.vAngle = min(max(state.vAngle + aAngle * dt, -24), 24)
            state.offsetX = min(max(state.offsetX + state.vx * dt, -28), 28)
            state.offsetY = min(max(state.offsetY + state.vy * dt, -22), 22)
            state.angleOffset = min(max(state.angleOffset + state.vAngle * dt, -1.1), 1.1)

            if state.isAtRest && pointerPx == nil {
                state = BristleState()
            }
        }
    }
}

@MainActor
final class FullBleedBrushstrokePointer {
    private var pointer: CGPoint?
    private var velocity: CGVector = .zero
    private var lastSampleTimestamp: TimeInterval?
    private var lastStepTimestamp: TimeInterval?
    private var field: FullBleedBrushstrokeInteraction.SpringField

    init(strokeCount: Int, titleDabCount: Int = 0) {
        self.field = FullBleedBrushstrokeInteraction.SpringField(count: strokeCount, titleDabCount: titleDabCount)
    }

    func record(normalizedPoint: CGPoint, at timestamp: TimeInterval) {
        guard normalizedPoint.x.isFinite, normalizedPoint.y.isFinite, timestamp.isFinite else { return }
        let clamped = CGPoint(x: min(max(normalizedPoint.x, 0), 1), y: min(max(normalizedPoint.y, 0), 1))
        if let prev = pointer, let lastSampleTimestamp, timestamp > lastSampleTimestamp {
            let dt = max(timestamp - lastSampleTimestamp, 1.0 / 240.0)
            let rawVX = (clamped.x - prev.x) / dt
            let rawVY = (clamped.y - prev.y) / dt
            velocity = CGVector(
                dx: velocity.dx * 0.40 + min(max(rawVX, -5.0), 5.0) * 0.60,
                dy: velocity.dy * 0.40 + min(max(rawVY, -5.0), 5.0) * 0.60
            )
        } else {
            velocity = .zero
        }
        pointer = clamped
        lastSampleTimestamp = timestamp
    }

    func clear() {
        pointer = nil
        velocity = .zero
        lastSampleTimestamp = nil
    }

    func reset() {
        clear()
        lastStepTimestamp = nil
        field.reset()
    }

    func advance(
        at timestamp: TimeInterval,
        size: CGSize,
        specs: [FullBleedBrushstrokeStrokeSpec],
        titleDabSpecs: [FullBleedBrushstrokeTitleDab],
        reduceMotion: Bool
    ) -> FullBleedBrushstrokeInteraction.SpringField {
        let activeVelocity: CGVector
        if let lastSampleTimestamp, timestamp - lastSampleTimestamp > 0.10 {
            activeVelocity = .zero
        } else {
            activeVelocity = velocity
        }
        let snapshot = FullBleedBrushstrokeInteraction.Snapshot(pointer: pointer, velocity: activeVelocity)
        let dt = lastStepTimestamp.map { max(0, timestamp - $0) } ?? (1.0 / 60.0)
        lastStepTimestamp = timestamp
        field.step(
            dt: dt,
            size: size,
            specs: specs,
            titleDabSpecs: titleDabSpecs,
            snapshot: snapshot,
            reduceMotion: reduceMotion
        )
        return field
    }
}

struct FullBleedBrushstrokeCanvas: View {
    let theme: FullBleedBrushstrokeTheme
    let elapsed: TimeInterval
    var title: String = ""
    var revealProgress: CGFloat = 1
    var hoverPoint: CGPoint? = nil
    var hoverVelocity: CGVector = .zero
    var pointer: FullBleedBrushstrokePointer? = nil
    let colorScheme: ColorScheme
    var reduceMotion = false
    var increasedContrast = false

    private static let cachedSpecs: [FullBleedBrushstrokeTheme: [FullBleedBrushstrokeStrokeSpec]] = [
        .updateRelease: FullBleedBrushstrokeStrokeSpec.strokeSpecs(for: .updateRelease),
        .updateInstalled: FullBleedBrushstrokeStrokeSpec.strokeSpecs(for: .updateInstalled),
    ]

    private static let unitBristlePath: Path = {
        var p = Path()
        p.move(to: CGPoint(x: -0.5, y: 0))
        p.addQuadCurve(to: CGPoint(x: 0.5, y: 0), control: CGPoint(x: -0.05, y: -0.52))
        p.addQuadCurve(to: CGPoint(x: -0.5, y: 0), control: CGPoint(x: 0.08, y: 0.48))
        p.closeSubpath()
        return p
    }()

    private static let grainSpecks: [(x: Double, y: Double, r: Double, alpha: Double, phase: Double)] = (0..<48).map { idx in
        let a = Double((idx * 37 + 11) % 97) / 97.0
        let b = Double((idx * 53 + 23) % 89) / 89.0
        return (
            x: 0.03 + a * 0.94,
            y: 0.04 + b * 0.64,
            r: 0.65 + Double(idx % 3) * 0.40,
            alpha: 0.14 + Double(idx % 4) * 0.06,
            phase: Double(idx) * 0.7
        )
    }

    var body: some View {
        let palette = theme.palette(for: colorScheme, increasedContrast: increasedContrast)
        let specs = Self.cachedSpecs[theme] ?? FullBleedBrushstrokeStrokeSpec.strokeSpecs(for: theme)
        let titleDabs = FullBleedBrushstrokeTitleSampler.dabs(for: title)
        let safeElapsed = elapsed.isFinite ? elapsed : 0
        let safeReveal = revealProgress.isFinite ? min(max(Double(revealProgress), 0), 1) : 1
        let time = reduceMotion ? 0 : safeElapsed

        Canvas(opaque: false) { context, size in
            guard size.width.isFinite, size.height.isFinite, size.width > 0, size.height > 0 else { return }

            let field: FullBleedBrushstrokeInteraction.SpringField
            if let pointer {
                field = pointer.advance(
                    at: time,
                    size: size,
                    specs: specs,
                    titleDabSpecs: titleDabs,
                    reduceMotion: reduceMotion
                )
            } else if !reduceMotion, let hoverPoint, hoverPoint.x.isFinite, hoverPoint.y.isFinite {
                let clamped = CGPoint(x: min(max(hoverPoint.x, 0), 1), y: min(max(hoverPoint.y, 0), 1))
                let snap = FullBleedBrushstrokeInteraction.Snapshot(pointer: clamped, velocity: hoverVelocity)
                var simulated = FullBleedBrushstrokeInteraction.SpringField(count: specs.count, titleDabCount: titleDabs.count)
                for _ in 0..<8 {
                    simulated.step(
                        dt: 1.0 / 60.0,
                        size: size,
                        specs: specs,
                        titleDabSpecs: titleDabs,
                        snapshot: snap,
                        reduceMotion: false
                    )
                }
                field = simulated
            } else {
                field = FullBleedBrushstrokeInteraction.SpringField(count: specs.count, titleDabCount: titleDabs.count)
            }

            let yScale = 0.26 + 0.74 * safeReveal
            let baseDim = max(size.height, size.width * 0.24)

            // Upper-edge underpainting seals top corners seamlessly without any smooth lower blob edge.
            let topCapHeight = size.height * 0.52 * yScale
            context.fill(
                Path(CGRect(x: 0, y: 0, width: size.width, height: topCapHeight)),
                with: .linearGradient(
                    Gradient(stops: [
                        .init(color: palette.baseTop.color(opacity: 0.96), location: 0.0),
                        .init(color: palette.baseMid.color(opacity: 0.88), location: 0.62),
                        .init(color: palette.baseMid.color(opacity: 0.0), location: 1.0),
                    ]),
                    startPoint: CGPoint(x: size.width * 0.5, y: 0),
                    endPoint: CGPoint(x: size.width * 0.5, y: max(1, topCapHeight))
                )
            )

            // Draw oil-pastel meadow strokes with continuous diagonal rolling wind + spring brush parting.
            for index in specs.indices {
                let spec = specs[index]
                let bristle = field.bristles[index]
                let windWave: Double
                if reduceMotion {
                    windWave = 0
                } else {
                    let phaseA: Double = spec.anchorX * 7.2 - time * 2.15
                    let phaseB: Double = spec.anchorY * 2.6 + spec.phase * 0.35
                    let primary: Double = sin(phaseA + phaseB)
                    let gust: Double = cos(spec.anchorX * 3.6 - time * 1.15) * 0.45
                    windWave = (primary + gust) * spec.flexWeight
                }
                let cx = spec.anchorX * size.width + windWave * 4.5 + bristle.offsetX
                let cy = spec.anchorY * size.height * yScale + windWave * 1.8 + bristle.offsetY
                let length = spec.length * baseDim * 1.35
                let width = max(2.0, spec.width * baseDim * 1.15)
                let rotation = spec.angle + windWave * spec.swayAmplitude + bristle.angleOffset

                let rgb: FullBleedBrushstrokePalette.RGB = switch spec.tone {
                case .deep: palette.deepStroke
                case .mid: palette.midStroke
                case .highlight: palette.highlightStroke
                case .sunlit: palette.sunlitTip
                }

                var strokeContext = context
                strokeContext.translateBy(x: cx, y: cy)
                strokeContext.rotate(by: .radians(rotation))
                let path = Self.unitBristlePath.applying(CGAffineTransform(scaleX: length, y: width))
                strokeContext.fill(path, with: .color(rgb.color(opacity: spec.opacity)))
            }

            // Subtle contrast scrim behind centered painted version lettering.
            let scrimRect = CGRect(x: 0, y: 0, width: size.width, height: size.height * 0.68)
            context.fill(
                Path(scrimRect),
                with: .linearGradient(
                    Gradient(stops: [
                        .init(color: Color.black.opacity(palette.scrimOpacity * 0.85), location: 0),
                        .init(color: Color.black.opacity(palette.scrimOpacity), location: 0.48),
                        .init(color: .clear, location: 1),
                    ]),
                    startPoint: CGPoint(x: size.width * 0.5, y: 0),
                    endPoint: CGPoint(x: size.width * 0.5, y: size.height * 0.68)
                )
            )

            // Draw centered painterly cream-white version lettering made of interactive pastel dabs (1:1 with reference "Welcome").
            let dabBase = min(size.width * 0.32, size.height)
            for index in titleDabs.indices {
                let dab = titleDabs[index]
                let spring = index < field.titleDabs.count ? field.titleDabs[index] : .init()
                let idleX = reduceMotion ? 0 : sin(time * 2.2 + dab.phase + dab.anchorX * 6.0) * 0.9
                let idleY = reduceMotion ? 0 : cos(time * 1.9 + dab.phase) * 0.6
                let idleAngle = reduceMotion ? 0 : sin(time * 2.4 + dab.phase) * 0.06
                let cx = dab.anchorX * size.width + idleX + spring.offsetX
                let cy = dab.anchorY * size.height * yScale + idleY + spring.offsetY
                let length = max(4.2, dab.length * dabBase)
                let width = max(2.6, dab.width * dabBase)
                let rgb = dab.usesWarmTone ? palette.letterWarm : palette.letterLight

                var dabContext = context
                dabContext.translateBy(x: cx, y: cy)
                dabContext.rotate(by: .radians(dab.angle + idleAngle + spring.angleOffset))
                let path = Self.unitBristlePath.applying(CGAffineTransform(scaleX: length, y: width))
                dabContext.fill(path, with: .color(rgb.color(opacity: dab.opacity)))
            }

            // Chalky pastel specks drift softly across the canopy.
            for speck in Self.grainSpecks {
                let r = speck.r
                let driftX = reduceMotion ? 0 : sin(time * 1.4 + speck.phase) * 2.0
                let sx = speck.x * size.width + driftX
                let sy = speck.y * size.height * yScale
                context.fill(
                    Path(ellipseIn: CGRect(x: sx - r, y: sy - r, width: r * 2, height: r * 2)),
                    with: .color(Color.white.opacity(speck.alpha * (colorScheme == .dark ? 0.65 : 1.0)))
                )
            }
        }
        .accessibilityHidden(true)
    }
}

struct FullBleedBrushstrokeHeader: View {
    let theme: FullBleedBrushstrokeTheme
    var title: String = ""
    var hoverInteractive = true
    var revealsOnAppear = false

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast
    @State private var startedAt = Date()
    @State private var revealProgress: CGFloat
    @State private var pointer: FullBleedBrushstrokePointer

    init(
        theme: FullBleedBrushstrokeTheme,
        title: String = "",
        hoverInteractive: Bool = true,
        revealsOnAppear: Bool = false
    ) {
        self.theme = theme
        self.title = title
        self.hoverInteractive = hoverInteractive
        self.revealsOnAppear = revealsOnAppear
        _revealProgress = State(initialValue: revealsOnAppear ? 0 : 1)
        _pointer = State(initialValue: FullBleedBrushstrokePointer(
            strokeCount: FullBleedBrushstrokeStrokeSpec.strokeSpecs(for: theme).count,
            titleDabCount: FullBleedBrushstrokeTitleSampler.dabs(for: title).count
        ))
    }

    var body: some View {
        GeometryReader { proxy in
            Group {
                if reduceMotion {
                    FullBleedBrushstrokeCanvas(
                        theme: theme,
                        elapsed: 0,
                        title: title,
                        revealProgress: 1,
                        colorScheme: colorScheme,
                        reduceMotion: true,
                        increasedContrast: contrast == .increased
                    )
                } else {
                    TimelineView(.animation(minimumInterval: 1.0 / 60.0)) { context in
                        FullBleedBrushstrokeCanvas(
                            theme: theme,
                            elapsed: context.date.timeIntervalSince(startedAt),
                            title: title,
                            revealProgress: revealProgress,
                            pointer: pointer,
                            colorScheme: colorScheme,
                            reduceMotion: false,
                            increasedContrast: contrast == .increased
                        )
                    }
                }
            }
            .contentShape(Rectangle())
            .onContinuousHover(coordinateSpace: .local) { phase in
                guard hoverInteractive, !reduceMotion else {
                    pointer.reset()
                    return
                }
                let now = Date().timeIntervalSince(startedAt)
                switch phase {
                case .active(let location):
                    let width = max(proxy.size.width, 1)
                    let height = max(proxy.size.height, 1)
                    pointer.record(
                        normalizedPoint: CGPoint(x: location.x / width, y: location.y / height),
                        at: now
                    )
                case .ended:
                    pointer.clear()
                }
            }
        }
        .onAppear {
            guard revealsOnAppear else { return }
            if reduceMotion {
                revealProgress = 1
            } else {
                startedAt = Date()
                withAnimation(.smooth(duration: 0.72)) {
                    revealProgress = 1
                }
            }
        }
        .onChange(of: reduceMotion) { _, reducesMotion in
            if reducesMotion {
                revealProgress = 1
                pointer.reset()
            }
        }
        .allowsHitTesting(hoverInteractive && !reduceMotion)
        .accessibilityHidden(true)
    }
}
