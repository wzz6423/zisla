import SwiftUI
import ZislaCore
import ZislaKit

struct MediaProcessingProgressView: View {
    let activity: MediaProcessingActivity
    var completed = 0
    var total = 0
    var itemCount = 0
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var startedAt = Date()

    private var determinateFraction: Double? {
        guard total > 0 else { return nil }
        return min(max(Double(completed) / Double(total), 0), 1)
    }

    private var showsBatchChips: Bool {
        total > 1 || itemCount > 1
    }

    private var visibleChips: Int {
        MediaProcessingArtwork.visibleChipCount(completed: completed, total: total, itemCount: itemCount)
    }

    private var overflowChips: Int {
        MediaProcessingArtwork.overflowChipCount(completed: completed, total: total, itemCount: itemCount)
    }

    var body: some View {
        HStack(spacing: 14) {
            TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion)) { context in
                MediaProcessingArtwork(
                    activity: activity,
                    elapsed: context.date.timeIntervalSince(startedAt),
                    reduceMotion: reduceMotion,
                    progress: determinateFraction
                )
            }
            .frame(width: 136, height: 88)
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 7) {
                if showsBatchChips {
                    chipStack
                        .accessibilityHidden(true)
                }

                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    AppLocalizedText(activity.title)
                        .font(.system(size: 12, weight: .semibold))
                    Spacer(minLength: 4)
                    if let fraction = determinateFraction {
                        Text(fraction, format: .percent.precision(.fractionLength(0)))
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                            .contentTransition(reduceMotion ? .identity : .numericText())
                            .accessibilityHidden(true)
                    }
                }

                Text(total > 0 ? AppLocalization.text("正在处理 %ld / %ld", completed, total) : AppLocalization.text("正在处理…"))
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                    .contentTransition(reduceMotion ? .identity : .numericText())

                if total > 0 {
                    ProgressView(value: Double(completed), total: Double(total))
                        .tint(activity.tint)
                } else {
                    indeterminateTrack
                        .accessibilityHidden(true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .animation(reduceMotion ? nil : ZislaMotion.selection, value: completed)
        .accessibilityElement(children: .combine)
    }

    private var chipStack: some View {
        let palette = chipColors
        return HStack(spacing: 4) {
            ForEach(0..<visibleChips, id: \.self) { index in
                ZStack {
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .fill(palette[index % palette.count].opacity(colorScheme == .dark ? 0.24 : 0.14))
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .strokeBorder(palette[index % palette.count].opacity(colorScheme == .dark ? 0.40 : 0.28), lineWidth: 0.65)
                    Image(systemName: chipSymbol(at: index))
                        .font(.system(size: 8, weight: .semibold))
                        .foregroundStyle(palette[index % palette.count])
                }
                .frame(width: 18, height: 18)
                .transition(reduceMotion ? .opacity : .scale(scale: 0.65).combined(with: .opacity))
            }
            if overflowChips > 0 {
                Text("+\(overflowChips)")
                    .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .contentTransition(reduceMotion ? .identity : .numericText())
                    .padding(.leading, 1)
            }
        }
    }

    private var indeterminateTrack: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion)) { context in
            let elapsed = reduceMotion ? 0 : context.date.timeIntervalSince(startedAt)
            let cycle = fmod(max(0, elapsed) * 0.55, 1.0)
            let eased = cycle * cycle * (3 - 2 * cycle)
            MediaProcessingIndeterminateTrack(
                tint: activity.tint,
                progress: reduceMotion ? 0.5 : eased
            )
        }
    }

    private var chipColors: [Color] {
        switch activity {
        case .pdf: [activity.tint, .orange, .blue]
        case .image: [activity.tint, .pink, .mint]
        case .audio: [activity.tint, .purple, .cyan]
        }
    }

    private func chipSymbol(at index: Int) -> String {
        if index == 0 { return activity.symbol }
        switch activity {
        case .pdf: return index == 1 ? "doc.fill" : "doc.text.fill"
        case .image: return index == 1 ? "photo.fill" : "sparkles"
        case .audio: return index == 1 ? "waveform" : "music.note"
        }
    }
}

struct MediaProcessingIndeterminateTrack: View {
    let tint: Color
    let progress: Double
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let dark = colorScheme == .dark
        let trackShape = Capsule(style: .continuous)
        ZStack {
            trackShape
                .fill(Color.primary.opacity(dark ? 0.14 : 0.08))
            GeometryReader { proxy in
                let barWidth = max(36, proxy.size.width * 0.34)
                let span = proxy.size.width + barWidth
                let rawX = -barWidth / 2 + span * CGFloat(progress)
                trackShape
                    .fill(
                        LinearGradient(
                            colors: [tint.opacity(0.35), tint, tint.opacity(0.35)],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(width: barWidth, height: proxy.size.height)
                    .position(x: rawX, y: proxy.size.height / 2)
            }
            .clipShape(trackShape)
        }
        .frame(height: 4)
    }
}

struct MediaProcessingArtwork: View {
    let activity: MediaProcessingActivity
    let elapsed: TimeInterval
    var reduceMotion = false
    var progress: Double? = nil

    @Environment(\.colorScheme) private var colorScheme

    var phase: Double {
        reduceMotion ? 0.56 : (elapsed * 30).rounded(.down).truncatingRemainder(dividingBy: 96) / 96
    }

    /// Maps either determinate job progress or an indeterminate phase onto a tactile [0, 1] choreography curve.
    static func motionProgress(phase: Double, explicitProgress: Double?, reduceMotion: Bool) -> Double {
        if let explicitProgress {
            let clamped = explicitProgress.isFinite ? min(max(explicitProgress, 0), 1) : 0
            let base = 0.08 + clamped * 0.88
            guard !reduceMotion, clamped < 1 else { return base }
            let breath = sin(phase * .pi * 2) * 0.025
            return min(max(base + breath, 0.08), 0.96)
        }
        guard !reduceMotion else { return 0.56 }
        let p = phase.isFinite ? min(max(phase, 0), 1) : 0
        // Smooth cubic ramp with a brief tactile settle beat before resetting.
        if p < 0.72 {
            let t = p / 0.72
            let eased = t * t * (3 - 2 * t)
            return 0.08 + eased * 0.86
        }
        if p < 0.86 {
            let settle = (p - 0.72) / 0.14
            return 0.94 + sin(settle * .pi) * 0.015
        }
        let returnT = (p - 0.86) / 0.14
        let eased = returnT * returnT * (3 - 2 * returnT)
        return 0.94 - eased * 0.86
    }

    static func visibleChipCount(completed: Int, total: Int, itemCount: Int) -> Int {
        let remaining = remainingItemCount(completed: completed, total: total, itemCount: itemCount)
        return min(max(remaining, 1), 3)
    }

    static func overflowChipCount(completed: Int, total: Int, itemCount: Int) -> Int {
        let remaining = remainingItemCount(completed: completed, total: total, itemCount: itemCount)
        return max(0, remaining - 3)
    }

    private static func remainingItemCount(completed: Int, total: Int, itemCount: Int) -> Int {
        if total > 0 {
            return max(1, total - max(0, completed))
        }
        if itemCount > 0 {
            return itemCount
        }
        return 1
    }

    var body: some View {
        let travel = Self.motionProgress(phase: phase, explicitProgress: progress, reduceMotion: reduceMotion)
        let dark = colorScheme == .dark
        Canvas { context, size in
            context.translateBy(x: size.width / 2, y: size.height / 2)
            let scale = min(size.width / 240, size.height / 120)
            context.scaleBy(x: scale, y: scale)
            draw(in: context, phase: phase, travel: travel, dark: dark)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func draw(in context: GraphicsContext, phase: Double, travel: Double, dark: Bool) {
        let tint = activity.tint
        let pulse = sin(phase * .pi * 2) * 0.5 + 0.5
        let glow = CGRect(x: -80, y: -45, width: 160, height: 90)
        context.fill(Path(ellipseIn: glow), with: .radialGradient(
            Gradient(colors: [tint.opacity(dark ? 0.20 : 0.15), tint.opacity(0)]), center: .zero, startRadius: 0, endRadius: 80
        ))

        if case .audio(let operation) = activity {
            waveform(operation, in: context, phase: phase, travel: travel)
        } else {
            document(in: context, phase: phase, travel: travel, pulse: pulse, dark: dark)
        }
    }

    private func document(in context: GraphicsContext, phase: Double, travel: Double, pulse: Double, dark: Bool) {
        let tint = activity.tint
        switch activity.effect {
        case .encrypt, .decrypt:
            page(in: context, at: CGPoint(x: -13, y: 0), dark: dark)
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
            page(in: context, lines: true, dark: dark)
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
            // Reserve the tactile archive zipper folder specifically for compression operations.
            drawZipperCompressionFolder(in: context, zipper: travel, dark: dark)
        case .merge, .split:
            let separation = activity.effect == .merge ? 1 - travel : travel
            for index in [-1.0, 0, 1] {
                var sheet = context
                sheet.opacity = index == 0 ? 1 : 0.65
                sheet.translateBy(x: index * (10 + 38 * separation), y: abs(index) * -5)
                sheet.scaleBy(x: 0.75, y: 0.85)
                page(in: sheet, lines: true, dark: dark)
            }
        case .rotate, .transform:
            var rotated = context
            rotated.rotate(by: .degrees(travel * 90))
            if activity.effect == .transform { rotated.scaleBy(x: cos(travel * .pi), y: 1) }
            page(in: rotated, lines: true, dark: dark)
            symbol("arrow.clockwise", in: context, at: CGPoint(x: 53, y: -20), size: 20, color: tint)
        case .resize, .crop:
            var resized = context
            resized.scaleBy(x: 1 - travel * 0.25, y: 1 - travel * 0.25)
            page(in: resized, lines: true, dark: dark)
            let inset = travel * 8
            context.stroke(Path(roundedRect: CGRect(x: -38 + inset, y: -42 + inset, width: 76 - inset * 2, height: 84 - inset * 2), cornerRadius: 3),
                           with: .color(tint), style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
            symbol("arrow.up.left.and.arrow.down.right", in: context, at: CGPoint(x: 49 - inset, y: 34 - inset), size: 17, color: tint)
        case .compare:
            for index in 0..<3 {
                let selected = Int(travel * 2.99) == index
                var candidate = context
                candidate.translateBy(x: Double(index - 1) * 52, y: selected ? -6 : 2)
                candidate.scaleBy(x: 0.58, y: 0.65)
                candidate.opacity = selected ? 1 : 0.35
                page(in: candidate, lines: true, dark: dark)
                if selected { symbol("checkmark.circle.fill", in: context, at: CGPoint(x: Double(index - 1) * 52, y: 39), size: 15, color: tint) }
            }
        case .obscure:
            page(in: context, lines: true, dark: dark)
            for row in 0..<4 {
                for column in 0..<4 {
                    let shade = Double((row * 3 + column) % 5) / 5
                    context.fill(Path(CGRect(x: -20 + column * 10, y: -16 + row * 10, width: 10, height: 10)),
                                 with: .color(tint.opacity((0.3 + shade * 0.6) * travel)))
                }
            }
        case .scan, .text:
            page(in: context, lines: true, dark: dark)
            let scanY = -29 + travel * 58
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
            page(in: background, lines: true, dark: dark)
            symbol("person.crop.square.fill", in: context, at: CGPoint(x: travel * 17, y: -travel * 7), size: 43, color: tint)
            context.stroke(Path(roundedRect: CGRect(x: -26 + travel * 17, y: -28 - travel * 7, width: 52, height: 56), cornerRadius: 9),
                           with: .color(tint.opacity(0.6)), style: StrokeStyle(lineWidth: 1, dash: [3, 4]))
        case .pageNumbers:
            page(in: context, lines: true, dark: dark)
            symbol("number.circle.fill", in: context, at: CGPoint(x: 0, y: 24 - travel * 5), size: 18, color: tint.opacity(0.35 + travel * 0.65))
        case .metadata:
            page(in: context, lines: true, dark: dark)
            symbol("tag.fill", in: context, at: CGPoint(x: 29 - travel * 10, y: 24), size: 27, color: tint)
            for index in 0..<3 {
                line(in: context, from: CGPoint(x: -17, y: -18 + index * 13), to: CGPoint(x: -17 + (10 + 22 * travel), y: Double(-18 + index * 13)),
                     color: tint, width: 3)
            }
        case .convert, .render:
            var source = context
            source.translateBy(x: -25 + travel * 10, y: -7)
            source.opacity = 0.55
            page(in: source, lines: true, dark: dark)
            var output = context
            output.translateBy(x: 22 - travel * 10, y: 7)
            page(in: output, dark: dark)
            symbol(activity.effect == .render ? "photo" : activity.symbol, in: output, at: .zero, size: 26, color: tint)
            symbol("arrow.right", in: context, at: CGPoint(x: 0, y: 45), size: 16, color: tint.opacity(0.45 + pulse * 0.55))
        case .waveform:
            break
        }
    }

    private func drawZipperCompressionFolder(in context: GraphicsContext, zipper: Double, dark: Bool) {
        let tint = activity.tint
        let folderRect = CGRect(x: -72, y: -36, width: 144, height: 76)
        let tabPath = Path { p in
            p.move(to: CGPoint(x: folderRect.minX + 6, y: folderRect.minY + 4))
            p.addLine(to: CGPoint(x: folderRect.minX + 12, y: folderRect.minY - 8))
            p.addLine(to: CGPoint(x: folderRect.minX + 52, y: folderRect.minY - 8))
            p.addLine(to: CGPoint(x: folderRect.minX + 62, y: folderRect.minY + 4))
            p.closeSubpath()
        }
        let bodyPath = Path(roundedRect: folderRect, cornerRadius: 11)
        let shadowRect = folderRect.offsetBy(dx: 0, dy: 3)
        context.fill(Path(roundedRect: shadowRect, cornerRadius: 11), with: .color(.black.opacity(dark ? 0.28 : 0.08)))

        let backFill = dark ? Color(white: 0.24) : Color(white: 0.93)
        let frontFill = dark ? Color(white: 0.16) : Color.white
        let borderColor = dark ? Color.white.opacity(0.18) : Color.black.opacity(0.10)

        context.fill(tabPath, with: .color(backFill))
        context.stroke(tabPath, with: .color(borderColor), lineWidth: 1.0)
        context.fill(bodyPath, with: .color(frontFill))
        context.stroke(bodyPath, with: .color(borderColor), lineWidth: 1.1)

        // Subtle document lines on the left side of the folder echoing the reference card.
        for index in 0..<2 {
            let lineWidth: CGFloat = index == 0 ? 44 : 30
            let lineY = folderRect.minY + 18 + CGFloat(index) * 9
            context.fill(
                Path(roundedRect: CGRect(x: folderRect.minX + 14, y: lineY, width: lineWidth, height: 3.2), cornerRadius: 1.6),
                with: .color(tint.opacity(dark ? 0.34 : 0.24))
            )
        }

        // Tactile zipper track sealing the right seam as compression progresses.
        let seamX: CGFloat = 34
        let topY = folderRect.minY + 6
        let bottomY = folderRect.maxY - 2
        let sliderY = bottomY - 7 - zipper * (bottomY - topY - 16)
        let openHeight = max(0, sliderY - topY)
        let toothColor = dark ? Color.white.opacity(0.42) : Color.black.opacity(0.24)

        // Peeking inner cards tuck into the folder as the zipper rises.
        if openHeight > 4 {
            let tuck = 1.0 - min(1.0, zipper)
            var peekCard = context
            peekCard.translateBy(x: seamX + 12 + tuck * 4, y: topY + openHeight * 0.45)
            peekCard.rotate(by: .degrees(6 * tuck))
            let cardRect = CGRect(x: -10, y: -13, width: 20, height: 26)
            peekCard.fill(Path(roundedRect: cardRect, cornerRadius: 4), with: .color(tint.opacity(dark ? 0.24 : 0.16)))
            peekCard.stroke(Path(roundedRect: cardRect, cornerRadius: 4), with: .color(tint.opacity(0.45)), lineWidth: 0.8)
        }

        var y = bottomY - 3
        var toothIndex = 0
        while y > sliderY + 5 {
            let side: CGFloat = toothIndex.isMultiple(of: 2) ? -3.0 : 0.3
            context.fill(Path(roundedRect: CGRect(x: seamX + side, y: y - 1.2, width: 3.1, height: 1.9), cornerRadius: 0.7),
                         with: .color(toothColor))
            y -= 4.0
            toothIndex += 1
        }

        var openY = sliderY - 5
        while openY >= topY {
            let fraction = (sliderY - openY) / max(1, bottomY - topY)
            let splay = 2.2 + fraction * 9.0
            context.fill(Path(roundedRect: CGRect(x: seamX - splay - 2.4, y: openY - 1.1, width: 2.9, height: 1.8), cornerRadius: 0.7),
                         with: .color(toothColor.opacity(0.85)))
            context.fill(Path(roundedRect: CGRect(x: seamX + splay - 0.5, y: openY - 1.1, width: 2.9, height: 1.8), cornerRadius: 0.7),
                         with: .color(toothColor.opacity(0.85)))
            openY -= 4.4
        }

        let sliderBody = dark ? Color(white: 0.88) : Color(white: 0.18)
        let sliderInner = dark ? Color(white: 0.16) : Color.white
        var pull = context
        pull.translateBy(x: seamX, y: sliderY)
        pull.fill(Path(roundedRect: CGRect(x: -4.8, y: -5.4, width: 9.6, height: 10.4), cornerRadius: 2.8), with: .color(sliderBody))
        pull.fill(Path(roundedRect: CGRect(x: -2.0, y: -2.0, width: 4.0, height: 4.0), cornerRadius: 1.0), with: .color(tint))
        pull.translateBy(x: 0, y: 4.2)
        pull.rotate(by: .radians((1 - zipper) * -0.14))
        pull.fill(Path(roundedRect: CGRect(x: -3.2, y: 0, width: 6.4, height: 14.0), cornerRadius: 3.0), with: .color(sliderBody))
        pull.fill(Path(roundedRect: CGRect(x: -1.3, y: 6.4, width: 2.6, height: 4.6), cornerRadius: 1.1), with: .color(sliderInner))
    }

    private func waveform(_ operation: AudioToolOperation, in context: GraphicsContext, phase: Double, travel: Double) {
        let tint = activity.tint
        let sweepPhase = progress != nil ? travel : phase
        let cursor = (operation == .reverse ? 1 : -1) * (78 - sweepPhase * 156)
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
            case .split, .splitChannels: x += Double(index / 9 - 1) * travel * 12
            case .merge: x += Double(index / 9 - 1) * (1 - travel) * 14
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
            symbol("tag.fill", in: context, at: CGPoint(x: 62 - travel * 18, y: -32), size: 22, color: tint)
        } else {
            symbol(activity.symbol, in: context, at: CGPoint(x: 0, y: 45), size: 17, color: tint.opacity(0.7))
        }
    }

    private func page(in context: GraphicsContext, at center: CGPoint = .zero, lines: Bool = false, dark: Bool = false) {
        let rect = CGRect(x: center.x - 28, y: center.y - 36, width: 56, height: 72)
        let outline = Path(roundedRect: rect, cornerRadius: 8)
        let shadow = Path(roundedRect: rect.offsetBy(dx: 0, dy: 2.5), cornerRadius: 8)
        context.fill(shadow, with: .color(.black.opacity(dark ? 0.24 : 0.07)))
        context.fill(outline, with: .color(dark ? Color(white: 0.17) : Color.white))
        context.fill(outline, with: .color(activity.tint.opacity(dark ? 0.14 : 0.08)))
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
