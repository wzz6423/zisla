import SwiftUI
import ZislaCore

struct IslandPlainButtonStyle: PrimitiveButtonStyle {
    var addsSurface = false

    func makeBody(configuration: Configuration) -> some View {
        PlainButton(configuration: configuration, addsSurface: addsSurface)
    }

    private struct PlainButton: View {
        let configuration: Configuration
        let addsSurface: Bool
        @Environment(\.islandControlStyle) private var style
        @Environment(\.accessibilityReduceMotion) private var reduceMotion
        @Environment(\.isEnabled) private var isEnabled
        @GestureState private var isPressed = false

        var body: some View {
            let pressed = isEnabled && isPressed
            let depressed = pressed && !reduceMotion && (style == .flat || addsSurface)
            Button(configuration)
                .buttonStyle(.plain)
                .opacity(pressed && style == .flat ? 0.72 : 1)
                .background(
                    Color.primary.opacity(pressed && style == .flat ? 0.18 : 0),
                    in: RoundedRectangle(cornerRadius: 6, style: .continuous)
                )
                .scaleEffect(depressed ? (style == .flat ? 0.94 : 0.96) : 1)
                .offset(y: depressed && style == .skeuomorphic ? 0.8 : 0)
                .environment(\.islandControlPressed, pressed)
                .simultaneousGesture(DragGesture(minimumDistance: 0).updating($isPressed) { _, pressed, _ in
                    pressed = true
                })
                .animation(
                    style != .flat || reduceMotion ? nil : (pressed ? ZislaMotion.press : ZislaMotion.hover),
                    value: style == .flat && pressed
                )
        }
    }
}

struct IslandBorderedButtonStyle: PrimitiveButtonStyle {
    var prominent = false

    @ViewBuilder
    func makeBody(configuration: Configuration) -> some View {
        if prominent {
            Button(configuration).buttonStyle(.borderedProminent)
        } else {
            Button(configuration).buttonStyle(.bordered)
        }
    }
}
