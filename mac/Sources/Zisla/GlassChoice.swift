import SwiftUI

struct GlassChoiceMark: View {
    enum Kind { case checkbox, radio }

    let kind: Kind
    let selected: Bool
    @Environment(\.controlSize) private var controlSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.islandControlPressed) private var pressed

    var body: some View {
        let side: CGFloat = controlSize == .mini ? 13 : controlSize == .small ? 15 : 17
        let radius = kind == .radio ? side / 2 : side * 0.29
        ZStack {
            ControlGlassBackground(cornerRadius: radius)
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.2), lineWidth: 0.75)
            if kind == .radio {
                Circle()
                    .fill(Color.accentColor.gradient)
                    .padding(side * 0.23)
                    .scaleEffect(selected ? 1 : 0)
            } else {
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(Color.accentColor.gradient)
                    .padding(0.7)
                    .opacity(selected ? 0.9 : 0)
                CompletionCheckmark()
                    .trim(from: 0, to: selected ? 1 : 0)
                    .stroke(.white, style: StrokeStyle(lineWidth: side * 0.12, lineCap: .round, lineJoin: .round))
            }
        }
        .frame(width: side, height: side)
        .scaleEffect(!reduceMotion && pressed ? 0.85 : 1)
        .animation(reduceMotion ? nil : ZislaMotion.press, value: pressed)
        .animation(reduceMotion ? nil : ZislaMotion.selection, value: selected)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

struct GlassCheckboxStyle: ToggleStyle {
    var iconOnly = false
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: {
            HStack(spacing: 6) {
                GlassChoiceMark(kind: .checkbox, selected: configuration.isOn)
                if !iconOnly { configuration.label }
            }
            .contentShape(Rectangle())
            .opacity(isEnabled ? 1 : 0.5)
        }
        .buttonStyle(PressableStyle(hoverScale: 1, pressedScale: 1))
        .accessibilityRepresentation {
            Toggle(isOn: configuration.$isOn) { configuration.label }
                .toggleStyle(.checkbox)
        }
    }
}
