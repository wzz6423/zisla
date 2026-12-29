import AppKit
import SwiftUI

@MainActor
enum SettingsControlMetrics {
    static func height(for size: NSControl.ControlSize) -> CGFloat {
        let cell = NSButtonCell(textCell: "")
        cell.controlSize = size
        return cell.cellSize.height
    }
}

struct SettingsTintedBackground: View {
    var tint: Color = .accentColor
    var cornerRadius: CGFloat = 6
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        shape
            .fill(tint.opacity(colorScheme == .dark ? 0.18 : 0.10))
            .overlay {
                shape.strokeBorder(tint.opacity(colorScheme == .dark ? 0.42 : 0.24), lineWidth: 0.5)
            }
    }
}

struct SettingsTintedButtonStyle: ButtonStyle {
    var selected = false
    @Environment(\.controlSize) private var controlSize
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        PressableStyle(hoverScale: 1.018, pressedScale: 0.965)
            .makeBody(configuration: configuration)
            .font(.system(size: controlSize == .small ? 11 : 13, weight: .medium))
            .foregroundStyle(.primary)
            .padding(.horizontal, 11)
            .frame(height: SettingsControlMetrics.height(for: controlSize == .small ? .small : .regular))
            .background { ControlGlassBackground(isCapsule: true, selected: selected) }
            .opacity(isEnabled ? 1 : 0.5)
    }
}

struct SettingsGlassTextFieldStyle: TextFieldStyle {
    @Environment(\.isEnabled) private var isEnabled

    func _body(configuration: TextField<Self._Label>) -> some View {
        configuration
            .textFieldStyle(.plain)
            .padding(.horizontal, 11)
            .padding(.vertical, 4)
            .background { ControlGlassBackground(isCapsule: true) }
            .overlay { SettingsWeatherInputDecoration(isCapsule: true) }
            .opacity(isEnabled ? 1 : 0.5)
    }
}
