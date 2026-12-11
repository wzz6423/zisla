import SwiftUI
import ZislaCore
import ZislaKit

struct CompletionCheckmark: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.width * 0.29, y: rect.height * 0.51))
        path.addLine(to: CGPoint(x: rect.width * 0.45, y: rect.height * 0.66))
        path.addLine(to: CGPoint(x: rect.width * 0.72, y: rect.height * 0.36))
        return path
    }
}

/// Indeterminate rotating ring for work whose progress is unavailable.
struct SpinningProgressRing: View {
    var tint: Color = .accentColor
    var lineWidth: CGFloat = 3.2
    var size: CGFloat = 42

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isSpinning = false

    var body: some View {
        Circle()
            .trim(from: 0.08, to: 0.72)
            .stroke(
                AngularGradient(colors: [tint.opacity(0.18), tint], center: .center),
                style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
            )
            .rotationEffect(.degrees(isSpinning ? 360 : 0))
            .animation(
                reduceMotion ? nil : .linear(duration: 0.95).repeatForever(autoreverses: false),
                value: isSpinning
            )
            .frame(width: size, height: size)
            .onAppear { isSpinning = true }
    }
}

/// One-shot water ripple for a completed download or import.
struct WaterRippleCompletion: View {
    var tint: Color = .zislaSuccess
    var size: CGFloat = 24

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var progress: CGFloat = 0

    var body: some View {
        ZStack {
            Circle()
                .fill(tint.opacity(0.14 * (1 - progress)))
                .scaleEffect(0.72 + progress * 0.5)
            Circle()
                .stroke(tint.opacity(0.55 * (1 - progress)), lineWidth: 1.4)
                .scaleEffect(0.5 + progress * 1.05)
            Circle()
                .stroke(tint.opacity(0.35 * (1 - progress)), lineWidth: 1)
                .scaleEffect(0.4 + progress * 0.65)
                .opacity(progress > 0.12 ? 1 : 0)
            Image(systemName: "checkmark")
                .font(.system(size: size * 0.36, weight: .bold))
                .foregroundStyle(tint)
                .scaleEffect(0.72 + progress * 0.28)
        }
        .frame(width: size, height: size)
        .onAppear {
            withAnimation(reduceMotion ? nil : ZislaMotion.selection) {
                progress = 1
            }
        }
        .accessibilityHidden(true)
    }
}
