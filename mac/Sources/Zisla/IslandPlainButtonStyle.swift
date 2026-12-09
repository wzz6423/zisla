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
        @Environment(\.isEnabled) private var isEnabled
        @GestureState private var isPressed = false

        var body: some View {
            Button(configuration)
                .buttonStyle(.plain)
                .background {
                    if addsSurface && style == .skeuomorphic {
                        IslandButtonSurface(shape: Capsule(), fill: Color.fillControl)
                    }
                }
                .offset(y: addsSurface && style == .skeuomorphic && isEnabled && isPressed ? 1 : 0)
                .environment(\.islandControlPressed, isEnabled && isPressed)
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
