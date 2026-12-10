import SwiftUI
import ZislaCore
import ZislaKit

/// Compact completion summary for the onboarding and settings permission lists.
struct PermissionProgressRing: View {
    @ObservedObject var coordinator: OnboardingPermissionCoordinator
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var granted: Int {
        coordinator.permissions.filter { $0.status == .granted }.count
    }

    private var fraction: Double {
        guard !coordinator.permissions.isEmpty else { return 0 }
        return Double(granted) / Double(coordinator.permissions.count)
    }

    var body: some View {
        VStack(spacing: 5) {
            ProgressRing(
                progress: fraction,
                tint: fraction == 1 ? .zislaSuccess : .accentColor,
                lineWidth: 3,
                size: 46
            )
            Text("\(granted)/\(coordinator.permissions.count)")
                .font(.system(size: 9, weight: .semibold, design: .monospaced))
                .foregroundStyle(.secondary)
                .contentTransition(.numericText())
        }
        .animation(reduceMotion ? nil : ZislaMotion.selection, value: granted)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            AppLocalization.text("已授权") + " \(granted)/\(coordinator.permissions.count)"
        )
    }
}

/// Determinate progress ring used by onboarding permissions and import flows.
struct ProgressRing: View {
    var progress: Double
    var tint: Color = .accentColor
    var lineWidth: CGFloat = 3
    var size: CGFloat = 32

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var fraction: Double { min(max(progress, 0), 1) }

    var body: some View {
        ZStack {
            Circle()
                .stroke(tint.opacity(0.14), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: max(0.0001, fraction))
                .stroke(
                    AngularGradient(
                        colors: [tint.opacity(0.55), tint],
                        center: .center,
                        startAngle: .degrees(-90),
                        endAngle: .degrees(270)
                    ),
                    style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .animation(reduceMotion ? nil : ZislaMotion.selection, value: fraction)
        }
        .frame(width: size, height: size)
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
