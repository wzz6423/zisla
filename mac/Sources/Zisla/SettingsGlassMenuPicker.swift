import SwiftUI

extension View {
    func settingsGlassMenuPicker() -> some View {
        pickerStyle(.menu)
            .buttonStyle(.borderless)
            .padding(.horizontal, 10)
            .padding(.vertical, 3)
            .background {
                ControlGlassBackground(isCapsule: true)
            }
    }
}
