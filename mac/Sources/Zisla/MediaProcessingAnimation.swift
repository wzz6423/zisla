import SwiftUI
import ZislaCore
import ZislaKit

struct MediaProcessingProgressView: View {
    let activity: MediaProcessingActivity
    var completed = 0
    var total = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var startedAt = Date()

    var body: some View {
        HStack(spacing: 14) {
            TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion)) { context in
                MediaProcessingArtwork(activity: activity, elapsed: context.date.timeIntervalSince(startedAt), reduceMotion: reduceMotion)
            }
            .frame(width: 136, height: 88)
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 8) {
                AppLocalizedText(activity.title)
                    .font(.system(size: 12, weight: .semibold))
                Text(total > 0 ? AppLocalization.text("正在处理 %ld / %ld", completed, total) : AppLocalization.text("正在处理…"))
                    .font(.system(size: 11)).foregroundStyle(.secondary).monospacedDigit()
                if total > 0 {
                    ProgressView(value: Double(completed), total: Double(total))
                        .tint(activity.tint)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .accessibilityElement(children: .combine)
    }
}

struct MediaProcessingArtwork: View {
    let activity: MediaProcessingActivity
    let elapsed: TimeInterval
    var reduceMotion = false

    var phase: Double {
        reduceMotion ? 0.56 : (elapsed * 30).rounded(.down).truncatingRemainder(dividingBy: 96) / 96
    }

    var body: some View {
        Canvas { context, size in
            context.translateBy(x: size.width / 2, y: size.height / 2)
            let scale = min(size.width / 240, size.height / 120)
            context.scaleBy(x: scale, y: scale)
            draw(in: context, phase: phase)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func draw(in context: GraphicsContext, phase: Double) {
        let tint = activity.tint
        let pulse = sin(phase * .pi * 2) * 0.5 + 0.5
        let glow = CGRect(x: -80, y: -45, width: 160, height: 90)
        context.fill(Path(ellipseIn: glow), with: .radialGradient(
            Gradient(colors: [tint.opacity(0.18), tint.opacity(0)]), center: .zero, startRadius: 0, endRadius: 80
        ))

        if case .audio(let operation) = activity {
            waveform(operation, in: context, phase: phase)
        } else {
            document(in: context, phase: phase, pulse: pulse)
        }
    }

    private func document(in context: GraphicsContext, phase: Double, pulse: Double) {
        let tint = activity.tint
        let travel = (1 - cos(phase * .pi * 2)) / 2
        switch activity.effect {
        case .encrypt, .decrypt:
            page(in: context, at: CGPoint(x: -13, y: 0))
            for row in 0..<4 {
                for column in 0..<4 {
                    let x = -30 + Double(column) * 11
                    let y = -18 + Double(row) * 12
                    let cipher = activity.effect == .encrypt ? travel : 1 - travel
                    context.fill(Path(roundedRect: CGRect(x: x, y: y, width: 5 + (1 - cipher) * 4, height: 3 + cipher * 3), cornerRadius: 1.5),
                                 with: .color(tint.opacity(0.3 + cipher * 0.65)))
                }
            }
            var lock = context
            lock.translateBy(x: 32, y: 15)
            let openness = activity.effect == .encrypt ? 1 - travel : travel
            let shackle = Path { path in
                path.move(to: CGPoint(x: -9, y: -3))
                path.addLine(to: CGPoint(x: -9, y: -13 - 9 * openness))
                path.addQuadCurve(to: CGPoint(x: 9, y: -13 - 9 * openness), control: CGPoint(x: 0, y: -33 - 9 * openness))
                path.addLine(to: CGPoint(x: 9, y: -3 - 9 * openness))
            }
            lock.stroke(shackle, with: .color(tint), style: StrokeStyle(lineWidth: 3.5, lineCap: .round))
            lock.fill(Path(roundedRect: CGRect(x: -16, y: -4, width: 32, height: 25), cornerRadius: 6), with: .color(tint))
            lock.fill(Path(roundedRect: CGRect(x: -2, y: 4, width: 4, height: 9), cornerRadius: 2), with: .color(.black.opacity(0.6)))
        case .watermark:
            page(in: context, lines: true)
            for index in 0..<3 {
                var mark = context
                mark.opacity = min(1, max(0, travel * 3 - Double(index) * 0.55))
                mark.translateBy(x: -10 + Double(index) * 10, y: -19 + Double(index) * 19)
                mark.rotate(by: .degrees(-28))
                mark.stroke(Path(roundedRect: CGRect(x: -18, y: -6, width: 36, height: 12), cornerRadius: 2), with: .color(tint), lineWidth: 1.5)
                mark.stroke(Path(CGRect(x: -12, y: -1, width: 24, height: 2)), with: .color(tint.opacity(0.7)), lineWidth: 1)
            }
            symbol("seal.fill", in: context, at: CGPoint(x: 24, y: -37 + travel * 22), size: 24, color: tint)
        case .compress:
            var compressed = context
            compressed.scaleBy(x: 1 - 0.28 * travel, y: 1 - 0.22 * travel)
            page(in: compressed, lines: true)
            for side in [-1.0, 1.0] {
                symbol(side < 0 ? "chevron.right.2" : "chevron.left.2", in: context,
                       at: CGPoint(x: side * (64 - travel * 23), y: 0), size: 15, color: tint.opacity(0.5 + travel * 0.5))
            }
            for index in 0..<4 {
                let width = 10 - Double(index) * 1.8
                context.fill(Path(roundedRect: CGRect(x: -28 + Double(index) * 17, y: 42, width: width, height: 3), cornerRadius: 1.5),
                             with: .color(tint.opacity(0.25 + travel * 0.6)))
            }
        case .merge, .split:
            let separation = activity.effect == .merge ? 1 - travel : travel
            for index in [-1.0, 0, 1] {
                var sheet = context
                sheet.opacity = index == 0 ? 1 : 0.6
                sheet.translateBy(x: index * (10 + 38 * separation), y: abs(index) * -5)
                sheet.scaleBy(x: 0.75, y: 0.85)
                page(in: sheet, lines: true)
            }
        case .rotate, .transform:
            var rotated = context
            rotated.rotate(by: .degrees(travel * 90))
            if activity.effect == .transform { rotated.scaleBy(x: cos(travel * .pi), y: 1) }
            page(in: rotated, lines: true)
            symbol("arrow.clockwise", in: context, at: CGPoint(x: 53, y: -20), size: 20, color: tint)
        case .resize, .crop:
            var resized = context
            resized.scaleBy(x: 1 - travel * 0.25, y: 1 - travel * 0.25)
            page(in: resized, lines: true)
            let inset = travel * 8
            context.stroke(Path(roundedRect: CGRect(x: -38 + inset, y: -42 + inset, width: 76 - inset * 2, height: 84 - inset * 2), cornerRadius: 3),
                           with: .color(tint), style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
            symbol("arrow.up.left.and.arrow.down.right", in: context, at: CGPoint(x: 49 - inset, y: 34 - inset), size: 17, color: tint)
        case .compare:
            for index in 0..<3 {
                let selected = Int(phase * 3) == index
                var candidate = context
                candidate.translateBy(x: Double(index - 1) * 52, y: selected ? -6 : 2)
                candidate.scaleBy(x: 0.58, y: 0.65)
                candidate.opacity = selected ? 1 : 0.35
                page(in: candidate, lines: true)
                if selected { symbol("checkmark.circle.fill", in: context, at: CGPoint(x: Double(index - 1) * 52, y: 39), size: 15, color: tint) }
            }
        case .obscure:
            page(in: context, lines: true)
            for row in 0..<4 {
                for column in 0..<4 {
                    let shade = Double((row * 3 + column) % 5) / 5
                    context.fill(Path(CGRect(x: -20 + column * 10, y: -16 + row * 10, width: 10, height: 10)),
                                 with: .color(tint.opacity((0.3 + shade * 0.6) * travel)))
                }
            }
        case .scan, .text:
            page(in: context, lines: true)
            let scanY = -29 + phase * 58
            context.fill(Path(CGRect(x: -31, y: scanY - 10, width: 62, height: 10)),
                         with: .linearGradient(Gradient(colors: [.clear, tint.opacity(0.28)]),
                                               startPoint: CGPoint(x: 0, y: scanY - 10), endPoint: CGPoint(x: 0, y: scanY)))
            line(in: context, from: CGPoint(x: -35, y: scanY), to: CGPoint(x: 35, y: scanY), color: tint, width: 2)
            if activity.effect == .text {
                for index in 0..<3 {
                    line(in: context, from: CGPoint(x: 43, y: -14 + index * 13), to: CGPoint(x: 43 + 16 * travel, y: Double(-14 + index * 13)),
                         color: tint.opacity(0.7), width: 3)
                }
            }
        case .extract:
            var background = context
            background.opacity = 1 - travel * 0.8
            page(in: background, lines: true)
            symbol("person.crop.square.fill", in: context, at: CGPoint(x: travel * 17, y: -travel * 7), size: 43, color: tint)
            context.stroke(Path(roundedRect: CGRect(x: -26 + travel * 17, y: -28 - travel * 7, width: 52, height: 56), cornerRadius: 9),
                           with: .color(tint.opacity(0.6)), style: StrokeStyle(lineWidth: 1, dash: [3, 4]))
        case .pageNumbers:
            page(in: context, lines: true)
            symbol("number.circle.fill", in: context, at: CGPoint(x: 0, y: 24 - travel * 5), size: 18, color: tint.opacity(0.35 + travel * 0.65))
        case .metadata:
            page(in: context, lines: true)
            symbol("tag.fill", in: context, at: CGPoint(x: 29 - travel * 10, y: 24), size: 27, color: tint)
            for index in 0..<3 {
                line(in: context, from: CGPoint(x: -17, y: -18 + index * 13), to: CGPoint(x: -17 + (10 + 22 * travel), y: Double(-18 + index * 13)),
                     color: tint, width: 3)
            }
        case .convert, .render:
            var source = context
            source.translateBy(x: -25 + travel * 10, y: -7)
            source.opacity = 0.5
            page(in: source, lines: true)
            var output = context
            output.translateBy(x: 22 - travel * 10, y: 7)
            page(in: output)
            symbol(activity.effect == .render ? "photo" : activity.symbol, in: output, at: .zero, size: 26, color: tint)
            symbol("arrow.right", in: context, at: CGPoint(x: 0, y: 45), size: 16, color: tint.opacity(0.45 + pulse * 0.55))
        case .waveform:
            break
        }
    }

    private func waveform(_ operation: AudioToolOperation, in context: GraphicsContext, phase: Double) {
        let tint = activity.tint
        let travel = (1 - cos(phase * .pi * 2)) / 2
        let cursor = (operation == .reverse ? 1 : -1) * (78 - phase * 156)
        for index in 0..<27 {
            let position = Double(index) / 26
            var x = -78 + position * 156
            let carrier = abs(sin(Double(index) * 1.7 + 0.6))
            var height = 8 + carrier * 40
            var opacity = 0.35 + (x < cursor ? 0.6 : 0)
            switch operation {
            case .compress: x *= 1 - travel * 0.38
            case .convert: height *= 0.65 + 0.35 * abs(sin(position * 5 + phase * .pi * 2))
            case .trim: opacity *= position < travel * 0.22 || position > 1 - travel * 0.22 ? 0.12 : 1
            case .removeSegment: x += position < 0.5 ? travel * 12 : -travel * 12; opacity *= abs(position - 0.5) < 0.12 ? 1 - travel : 1
            case .split, .splitChannels: x += Double(index / 9 - 1) * travel * 10
            case .merge: x += Double(index / 9 - 1) * (1 - travel) * 12
            case .mix: height = 10 + abs(sin(position * 15 + phase * .pi * 2) + sin(position * 23)) * 24
            case .extract: height *= 0.6 + travel * 0.4
            case .volume: height *= 0.4 + travel * 0.8
            case .normalize: height += (30 - height) * travel
            case .fade: height *= 0.1 + min(position, 1 - position) * (1.8 - travel)
            case .speed: x *= 1 - travel * 0.4; height = 8 + abs(sin(Double(index) * 1.7 + phase * .pi * 6)) * 40
            case .pitch: height = 8 + abs(sin(Double(index) * (1.7 + travel))) * 40
            case .reverse: x = -x
            case .denoise: height = height * 0.75 + abs(sin(Double(index) * 9)) * 15 * (1 - travel)
            case .removeSilence: x *= 1 - travel * 0.25; if index % 8 < 2 { height *= 1 - travel * 0.95 }
            case .equalizer: height *= 0.5 + abs(sin(position * .pi * 2 + phase * .pi * 2))
            case .dynamics: height = min(height, 46 - travel * 25)
            case .echo: height *= 1 - position * travel * 0.8
            case .channels: height *= index.isMultiple(of: 2) ? 0.4 + travel * 0.6 : 1 - travel * 0.6
            case .vocalReduction: height *= 1 - sin(position * .pi) * travel * 0.9
            case .metadata: height *= 0.8
            case .repeatAudio: height = 8 + abs(sin(Double(index % 9) * 1.7 + phase * .pi * 2)) * 35
            case .insertSilence: if abs(position - 0.5) < travel * 0.2 { height = 2 }
            case .generateSilence: height = 2; opacity = 0.3 + abs(sin(position * .pi - phase * .pi)) * 0.6
            case .generateTone: height = 4 + abs(sin(position * .pi * 4 + phase * .pi * 2)) * 40
            }
            context.fill(Path(roundedRect: CGRect(x: x - 1.5, y: -height / 2, width: 3, height: height), cornerRadius: 1.5), with: .color(tint.opacity(opacity)))
        }
        line(in: context, from: CGPoint(x: cursor, y: -33), to: CGPoint(x: cursor, y: 33), color: tint.opacity(0.8), width: 1)
        if operation == .metadata {
            symbol("tag.fill", in: context, at: CGPoint(x: 62 - travel * 15, y: -32), size: 20, color: tint)
        } else {
            symbol(activity.symbol, in: context, at: CGPoint(x: 0, y: 43), size: 16, color: tint.opacity(0.7))
        }
    }

    private func page(in context: GraphicsContext, at center: CGPoint = .zero, lines: Bool = false) {
        let rect = CGRect(x: center.x - 28, y: center.y - 36, width: 56, height: 72)
        let outline = Path(roundedRect: rect, cornerRadius: 8)
        context.fill(outline, with: .color(activity.tint.opacity(0.1)))
        context.stroke(outline, with: .linearGradient(Gradient(colors: [activity.tint.opacity(0.9), activity.tint.opacity(0.3)]),
                                                      startPoint: CGPoint(x: rect.minX, y: rect.minY), endPoint: CGPoint(x: rect.maxX, y: rect.maxY)), lineWidth: 1.5)
        if lines {
            for index in 0..<4 {
                line(in: context, from: CGPoint(x: center.x - 17, y: center.y - 19 + Double(index) * 12),
                     to: CGPoint(x: center.x + (index == 3 ? 4 : 17), y: center.y - 19 + Double(index) * 12),
                     color: activity.tint.opacity(0.25), width: 3)
            }
        }
    }

    private func symbol(_ name: String, in context: GraphicsContext, at center: CGPoint, size: CGFloat, color: Color) {
        context.draw(Text(Image(systemName: name)).font(.system(size: size, weight: .medium)).foregroundColor(color), at: center)
    }

    private func line(in context: GraphicsContext, from start: CGPoint, to end: CGPoint, color: Color, width: CGFloat) {
        let path = Path { path in path.move(to: start); path.addLine(to: end) }
        context.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: .round))
    }
}
