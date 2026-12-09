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
        @State private var isHovering = false

        var body: some View {
            let activeSurface = addsSurface && style == .skeuomorphic && isEnabled && (isHovering || isPressed)
            Button(configuration)
                .buttonStyle(.plain)
                .background {
                    if activeSurface {
                        IslandButtonSurface(shape: Capsule(), fill: Color.fillControl)
                    }
                }
                .scaleEffect(addsSurface && style == .skeuomorphic && isEnabled && isPressed && !reduceMotion ? 0.96 : 1)
                .offset(y: addsSurface && style == .skeuomorphic && isEnabled && isPressed ? 0.8 : 0)
                .environment(\.islandControlPressed, isEnabled && isPressed)
                .onHover { isHovering = $0 }
                .animation(reduceMotion ? nil : ZislaMotion.hover, value: isHovering)
                .simultaneousGesture(DragGesture(minimumDistance: 0).updating($isPressed) { _, pressed, _ in
                    pressed = true
                })
        }
    }
}

struct IslandBorderedButtonStyle: PrimitiveButtonStyle {
    var prominent = false
    @Environment(\.islandControlStyle) private var style

    @ViewBuilder
    func makeBody(configuration: Configuration) -> some View {
        if style == .skeuomorphic {
            Button(action: configuration.trigger) {
                configuration.label
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background {
                        IslandButtonSurface(shape: Capsule(),
                                            fill: prominent ? Color.accentColor.opacity(0.25) : Color.fillControl)
                    }
            }
            .buttonStyle(IslandPlainButtonStyle())
        } else if prominent {
            Button(configuration).buttonStyle(.borderedProminent)
        } else {
            Button(configuration).buttonStyle(.bordered)
        }
    }
}
