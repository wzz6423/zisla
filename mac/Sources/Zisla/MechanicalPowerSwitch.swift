import SwiftUI

/// Sleek luminous glass card for Keep Display Awake: sun icon and ambient-lit label on the left,
/// stepped diffused golden light flow inside the right edge when enabled (static with Reduce Motion).
struct MechanicalPowerSwitch: View {
    let title: String
    let isOn: Bool
    let isEnabled: Bool
    var height: CGFloat = 48
    let action: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: action) {
            MechanicalPowerSwitchBody(
                title: title,
                isOn: isOn,
                isEnabled: isEnabled,
                height: height,
                reduceMotion: reduceMotion
            )
        }
        .buttonStyle(IslandPlainButtonStyle())
        .disabled(!isEnabled)
        .animation(reduceMotion ? nil : ZislaMotion.selection, value: isOn)
        .accessibilityLabel(title)
        .accessibilityValue(isOn ? "1" : "0")
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .accessibilityIdentifier("toolbox.keepDisplayAwake")
    }
}

private struct MechanicalPowerSwitchBody: View {
    let title: String
    let isOn: Bool
    let isEnabled: Bool
    let height: CGFloat
    let reduceMotion: Bool
    @Environment(\.islandControlPressed) private var isPressed
    @State private var isHovering = false

    private var pressed: Bool { isPressed && isEnabled }
    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 8, style: .continuous) }

    var body: some View {
        ZStack {
            IslandButtonSurface(shape: shape, fill: isOn ? Color.black.opacity(0.34) : Color.fillControl)

            TimelineView(.animation(minimumInterval: 1.0 / 24, paused: !isOn || !isEnabled || reduceMotion)) { context in
                let phase = reduceMotion ? 0 : context.date.timeIntervalSinceReferenceDate
                goldenFlowLayers(phase: phase)
            }
            .accessibilityHidden(true)

            HStack(spacing: 6) {
                ZStack {
                    if isOn || isHovering {
                        Circle()
                            .fill(Color(red: 1.0, green: 0.78, blue: 0.25).opacity(isOn ? 0.36 : 0.14))
                            .frame(width: 20, height: 20)
                            .blur(radius: 4)
                    }
                    Image(systemName: "sun.max.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(
                            isOn
                                ? Color(red: 1.0, green: 0.86, blue: 0.42)
                                : (isHovering ? Color(red: 1.0, green: 0.84, blue: 0.45).opacity(0.85) : .secondary)
                        )
                        .rotationEffect(.degrees(isOn && !reduceMotion ? 45 : (isHovering && !reduceMotion ? 15 : 0)))
                }
                .frame(width: 16, height: 16)

                Text(title)
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(
                        isOn
                            ? AnyShapeStyle(LinearGradient(
                                colors: [Color(red: 1.0, green: 0.92, blue: 0.68), .white],
                                startPoint: .leading,
                                endPoint: .trailing
                            ))
                            : AnyShapeStyle(isHovering ? Color.primary : Color.secondary)
                    )
                    .fitsSingleLine()

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)
        }
        .frame(maxWidth: .infinity)
        .frame(height: height)
        .clipShape(shape)
        .overlay {
            if isOn {
                shape.strokeBorder(
                    LinearGradient(
                        stops: [
                            .init(color: .white.opacity(0.10), location: 0),
                            .init(color: Color(red: 1.0, green: 0.86, blue: 0.44).opacity(pressed ? 0.20 : 0.42), location: 1),
                        ],
                        startPoint: .leading,
                        endPoint: .trailing
                    ),
                    lineWidth: 0.9
                )
            }
        }
        .scaleEffect(pressed && !reduceMotion ? 0.985 : 1)
        .offset(y: pressed ? 0.6 : 0)
        .contentShape(shape)
        .onHover { isHovering = $0 }
        .animation(reduceMotion ? nil : ZislaMotion.hover, value: isHovering)
    }

    /// Stepped Gaussian-blurred right-edge golden light flow inspired by layered luminous glass.
    @ViewBuilder
    private func goldenFlowLayers(phase: TimeInterval) -> some View {
        let wave = reduceMotion ? 0.0 : sin(phase * 2.0)
        GeometryReader { proxy in
            let w = proxy.size.width
            let h = proxy.size.height
            ZStack {
                if isOn {
                    Ellipse()
                        .fill(Color(red: 0.78, green: 0.44, blue: 0.04).opacity(0.68))
                        .frame(width: w * 0.68, height: h * 1.45)
                        .offset(x: w * 0.28 + CGFloat(wave) * 6, y: 0)
                        .blur(radius: 13)
                    Ellipse()
                        .fill(Color(red: 0.98, green: 0.68, blue: 0.12).opacity(0.78))
                        .frame(width: w * 0.42, height: h * 1.15)
                        .offset(x: w * 0.36 - CGFloat(wave) * 7, y: 0)
                        .blur(radius: 8)
                    Ellipse()
                        .fill(Color(red: 1.0, green: 0.92, blue: 0.60).opacity(0.55))
                        .frame(width: w * 0.22, height: h * 0.72)
                        .offset(x: w * 0.43 + CGFloat(wave) * 4, y: -h * 0.06)
                        .blur(radius: 5)
                } else if isHovering {
                    Ellipse()
                        .fill(Color(red: 0.98, green: 0.72, blue: 0.18).opacity(0.18))
                        .frame(width: w * 0.42, height: h * 1.1)
                        .offset(x: w * 0.38, y: 0)
                        .blur(radius: 10)
                }
            }
            .frame(width: w, height: h)
        }
        .allowsHitTesting(false)
    }
}

/// Sleek luminous glass toggle card that preserves the clean rounded-rect silhouette and adds
/// localized ambient edge glow and icon illumination when active or hovered.
struct LuminousToggleCard: View {
    let title: String
    let symbol: String
    let isOn: Bool
    let isDisabled: Bool
    let accentColor: Color
    var height: CGFloat = 48
    let action: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: action) {
            LuminousToggleCardBody(
                title: title,
                symbol: symbol,
                isOn: isOn,
                isDisabled: isDisabled,
                accentColor: accentColor,
                height: height,
                reduceMotion: reduceMotion
            )
        }
        .buttonStyle(IslandPlainButtonStyle())
        .disabled(isDisabled)
        .animation(reduceMotion ? nil : ZislaMotion.selection, value: isOn)
    }
}

private struct LuminousToggleCardBody: View {
    let title: String
    let symbol: String
    let isOn: Bool
    let isDisabled: Bool
    let accentColor: Color
    let height: CGFloat
    let reduceMotion: Bool
    @Environment(\.islandControlPressed) private var isPressed
    @State private var isHovering = false

    private var pressed: Bool { isPressed && !isDisabled }
    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 8, style: .continuous) }

    var body: some View {
        ZStack {
            IslandButtonSurface(
                shape: shape,
                fill: isOn ? Color.black.opacity(0.28) : Color.fillControl
            )

            GeometryReader { proxy in
                let w = proxy.size.width
                let h = proxy.size.height
                ZStack {
                    if isOn && !isDisabled {
                        Ellipse()
                            .fill(accentColor.opacity(0.45))
                            .frame(width: w * 0.58, height: h * 1.35)
                            .offset(x: w * 0.30, y: 0)
                            .blur(radius: 12)
                        Ellipse()
                            .fill(accentColor.opacity(0.65))
                            .frame(width: w * 0.30, height: h * 0.90)
                            .offset(x: w * 0.38, y: 0)
                            .blur(radius: 7)
                        Ellipse()
                            .fill(Color.white.opacity(0.12))
                            .frame(width: w * 0.16, height: h * 0.50)
                            .offset(x: w * 0.43, y: -h * 0.08)
                            .blur(radius: 5)
                    } else if isHovering && !isDisabled {
                        Ellipse()
                            .fill(accentColor.opacity(0.16))
                            .frame(width: w * 0.45, height: h * 1.1)
                            .offset(x: w * 0.36, y: 0)
                            .blur(radius: 10)
                    }
                }
                .frame(width: w, height: h)
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)

            HStack(spacing: 6) {
                ZStack {
                    if isOn && !isDisabled {
                        Circle()
                            .fill(accentColor.opacity(0.38))
                            .frame(width: 18, height: 18)
                            .blur(radius: 4)
                    }
                    Image(systemName: symbol)
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(
                            isDisabled
                                ? Color.secondary.opacity(0.45)
                                : (isOn ? accentColor : (isHovering ? .primary : .secondary))
                        )
                }
                .frame(width: 16, height: 16)

                Text(title)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(
                        isDisabled
                            ? Color.secondary.opacity(0.5)
                            : (isOn ? .primary : (isHovering ? .primary : .secondary))
                    )
                    .fitsSingleLine()

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)
        }
        .frame(maxWidth: .infinity)
        .frame(height: height)
        .clipShape(shape)
        .overlay {
            if isOn && !isDisabled {
                shape.strokeBorder(
                    LinearGradient(
                        colors: [.white.opacity(0.08), accentColor.opacity(0.45)],
                        startPoint: .leading,
                        endPoint: .trailing
                    ),
                    lineWidth: 0.85
                )
            }
        }
        .scaleEffect(pressed && !reduceMotion ? 0.985 : 1)
        .offset(y: pressed ? 0.6 : 0)
        .contentShape(shape)
        .onHover { isHovering = $0 }
        .animation(reduceMotion ? nil : ZislaMotion.hover, value: isHovering)
    }
}

/// Interactive luminous glass action card for Clean Screen / Clean Keyboard and tool shortcuts.
/// Preserves the clean rounded silhouette while adding playful hover light-sweep and active rim glow.
struct LuminousActionCard<Surface: InsettableShape>: View {
    let title: String
    let symbol: String
    let shape: Surface
    let accentColor: Color
    var isActive: Bool = false
    var height: CGFloat = 48
    var rotatesIconOnHover: Bool = false
    let action: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: action) {
            LuminousActionCardBody(
                title: title,
                symbol: symbol,
                shape: shape,
                accentColor: accentColor,
                isActive: isActive,
                height: height,
                rotatesIconOnHover: rotatesIconOnHover,
                reduceMotion: reduceMotion
            )
        }
        .buttonStyle(IslandPlainButtonStyle())
        .clipShape(shape)
    }
}

private struct LuminousActionCardBody<Surface: InsettableShape>: View {
    let title: String
    let symbol: String
    let shape: Surface
    let accentColor: Color
    let isActive: Bool
    let height: CGFloat
    let rotatesIconOnHover: Bool
    let reduceMotion: Bool
    @Environment(\.islandControlPressed) private var isPressed
    @Environment(\.isEnabled) private var isEnabled
    @State private var isHovering = false

    private var pressed: Bool { isPressed && isEnabled }

    var body: some View {
        ZStack {
            IslandButtonSurface(
                shape: shape,
                fill: isActive ? Color.black.opacity(0.28) : Color.fillCard
            )

            GeometryReader { proxy in
                let w = proxy.size.width
                let h = proxy.size.height
                ZStack {
                    if isActive {
                        Ellipse()
                            .fill(accentColor.opacity(0.38))
                            .frame(width: w * 0.65, height: h * 1.1)
                            .offset(x: 0, y: h * 0.35)
                            .blur(radius: 12)
                    } else if isHovering && isEnabled {
                        // Subtle bottom-rim subsurface bloom inspired by roving luminous pills.
                        Ellipse()
                            .fill(accentColor.opacity(0.26))
                            .frame(width: w * 0.58, height: h * 0.9)
                            .offset(x: 0, y: h * 0.40)
                            .blur(radius: 10)
                    }
                }
                .frame(width: w, height: h)
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)

            HStack(spacing: 5) {
                ZStack {
                    if (isActive || isHovering) && isEnabled {
                        Circle()
                            .fill(accentColor.opacity(isActive ? 0.38 : 0.22))
                            .frame(width: 18, height: 18)
                            .blur(radius: 4)
                    }
                    Image(systemName: symbol)
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(
                            isActive ? accentColor : (isHovering && isEnabled ? accentColor : .primary)
                        )
                        .rotationEffect(.degrees(rotatesIconOnHover && isHovering && isEnabled && !reduceMotion ? 32 : 0))
                        .scaleEffect(isHovering && isEnabled && !reduceMotion ? 1.08 : 1)
                }
                .frame(width: 16, height: 16)

                Text(title)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(isActive ? accentColor : .primary)
                    .fitsSingleLine()
            }
            .padding(.horizontal, 8)
        }
        .frame(maxWidth: .infinity)
        .frame(height: height)
        .clipShape(shape)
        .overlay {
            if (isActive || isHovering) && isEnabled {
                shape.strokeBorder(
                    LinearGradient(
                        colors: [.clear, accentColor.opacity(isActive ? 0.45 : 0.28)],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 0.85
                )
            }
        }
        .scaleEffect(pressed && !reduceMotion ? 0.985 : 1)
        .offset(y: pressed ? 0.6 : 0)
        .contentShape(shape)
        .onHover { isHovering = $0 }
        .animation(reduceMotion ? nil : ZislaMotion.hover, value: isHovering)
        .animation(reduceMotion ? nil : ZislaMotion.selection, value: isActive)
    }
}
