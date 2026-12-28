import SwiftUI
import ZislaCore

struct ControlGlassBackground: View {
    var cornerRadius: CGFloat = 6
    var isCapsule = false
    var selected = false
    var interactive = true
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.islandVisualStyle) private var visualStyle
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        let dark = colorScheme == .dark
        Group {
            if isCapsule {
                surface(in: Capsule(), dark: dark)
            } else {
                surface(in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous), dark: dark)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func surface<ShapeType: Shape>(in shape: ShapeType, dark: Bool) -> some View {
        ZStack {
            if reduceTransparency {
                shape.fill(Color(nsColor: .controlBackgroundColor))
            } else if visualStyle == .transparent, #available(macOS 26, *) {
                Color.clear.glassEffect(
                    interactive ? .regular.interactive(!reduceMotion) : .regular,
                    in: shape
                )
            } else {
                shape.fill(Color.fillControl)
            }
            if selected {
                shape.fill(Color.accentColor.opacity(dark ? 0.18 : 0.11))
            }
        }
        .clipShape(shape)
    }
}
