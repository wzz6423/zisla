import SwiftUI

enum LuminousGlowGeometry {
    static func focusPoint(pointer: CGPoint?, size: CGSize, restingNormalized: CGPoint) -> CGPoint {
        guard size.width > 0, size.height > 0 else { return .zero }
        if let pointer {
            return CGPoint(
                x: min(max(pointer.x, 0), size.width),
                y: min(max(pointer.y, 0), size.height)
            )
        }
        return CGPoint(
            x: size.width * restingNormalized.x,
            y: size.height * restingNormalized.y
        )
    }

    static func unitPoint(for focus: CGPoint, in size: CGSize) -> UnitPoint {
        guard size.width > 0, size.height > 0 else { return .center }
        return UnitPoint(x: focus.x / size.width, y: focus.y / size.height)
    }
}

/// Shared subsurface glow and cursor-following rim illumination rendered inside luminous glass cards.
struct LuminousGlowOverlay<Surface: InsettableShape>: View {
    let shape: Surface
    let primaryColor: Color
    let coreColor: Color
    let secondaryColor: Color?
    let pointer: CGPoint?
    let isActive: Bool
    let isEnabled: Bool
    let restingNormalized: CGPoint
    let driftOffset: CGFloat

    var body: some View {
        let isHovering = pointer != nil && isEnabled
        let visible = (isActive || isHovering) && isEnabled
        GeometryReader { proxy in
            let size = proxy.size
            let baseFocus = LuminousGlowGeometry.focusPoint(
                pointer: isHovering ? pointer : nil,
                size: size,
                restingNormalized: restingNormalized
            )
            let focus = CGPoint(
                x: min(max(baseFocus.x + (isHovering ? 0 : driftOffset), 0), max(1, size.width)),
                y: baseFocus.y
            )
            let unitFocus = LuminousGlowGeometry.unitPoint(for: focus, in: size)
            let radius = max(size.width * 0.56, size.height * 1.15)
            ZStack {
                if visible {
                    if let secondaryColor, isActive {
                        Ellipse()
                            .fill(secondaryColor.opacity(0.62))
                            .frame(width: size.width * 0.68, height: size.height * 1.45)
                            .position(x: focus.x, y: focus.y)
                            .blur(radius: 13)
                    }
                    Ellipse()
                        .fill(primaryColor.opacity(isActive ? 0.72 : 0.30))
                        .frame(
                            width: size.width * (isActive ? 0.46 : 0.42),
                            height: size.height * (isActive ? 1.15 : 1.0)
                        )
                        .position(x: focus.x, y: focus.y)
                        .blur(radius: isActive ? 9 : 10)
                    Ellipse()
                        .fill(coreColor.opacity(isActive ? 0.45 : 0.16))
                        .frame(
                            width: size.width * (isActive ? 0.22 : 0.20),
                            height: size.height * (isActive ? 0.65 : 0.55)
                        )
                        .position(x: focus.x, y: focus.y)
                        .blur(radius: 5)
                    shape.strokeBorder(
                        RadialGradient(
                            colors: [
                                primaryColor.opacity(isActive ? 0.55 : 0.36),
                                primaryColor.opacity(isActive ? 0.18 : 0.08),
                                .clear,
                            ],
                            center: unitFocus,
                            startRadius: 2,
                            endRadius: radius
                        ),
                        lineWidth: 0.9
                    )
                }
            }
            .frame(width: size.width, height: size.height)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Sleek luminous glass card for Keep Display Awake: sun icon and ambient-lit label on the left,
/// stepped diffused golden light flow on the right that smoothly follows the pointer on hover.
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
    @State private var pointerLocation: CGPoint?

    private var pressed: Bool { isPressed && isEnabled }
    private var isHovering: Bool { pointerLocation != nil && isEnabled }
    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 8, style: .continuous) }

    var body: some View {
        ZStack {
            IslandButtonSurface(shape: shape, fill: Color.fillControl)

            TimelineView(.animation(minimumInterval: 1.0 / 24, paused: !isOn || !isEnabled || reduceMotion || isHovering)) { context in
                let drift = reduceMotion ? 0 : CGFloat(sin(context.date.timeIntervalSinceReferenceDate * 2.0)) * 7
                LuminousGlowOverlay(
                    shape: shape,
                    primaryColor: Color(red: 0.98, green: 0.68, blue: 0.12),
                    coreColor: Color(red: 1.0, green: 0.92, blue: 0.60),
                    secondaryColor: Color(red: 0.78, green: 0.44, blue: 0.04),
                    pointer: pointerLocation,
                    isActive: isOn,
                    isEnabled: isEnabled,
                    restingNormalized: CGPoint(x: 0.86, y: 0.50),
                    driftOffset: drift
                )
            }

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
        .scaleEffect(pressed && !reduceMotion ? 0.985 : 1)
        .offset(y: pressed ? 0.6 : 0)
        .contentShape(shape)
        .onContinuousHover(coordinateSpace: .local) { phase in
            switch phase {
            case let .active(location):
                pointerLocation = location
            case .ended:
                pointerLocation = nil
            }
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: pointerLocation)
    }
}

/// Sleek luminous glass toggle card that preserves the clean rounded-rect silhouette and adds
/// cursor-following ambient edge glow and icon illumination when active or hovered.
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
    @State private var pointerLocation: CGPoint?

    private var pressed: Bool { isPressed && !isDisabled }
    private var isHovering: Bool { pointerLocation != nil && !isDisabled }
    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 8, style: .continuous) }

    var body: some View {
        ZStack {
            IslandButtonSurface(shape: shape, fill: Color.fillControl)

            LuminousGlowOverlay(
                shape: shape,
                primaryColor: accentColor,
                coreColor: .white,
                secondaryColor: accentColor.opacity(0.72),
                pointer: pointerLocation,
                isActive: isOn,
                isEnabled: !isDisabled,
                restingNormalized: CGPoint(x: 0.86, y: 0.50),
                driftOffset: 0
            )

            HStack(spacing: 6) {
                ZStack {
                    if (isOn || isHovering) && !isDisabled {
                        Circle()
                            .fill(accentColor.opacity(isOn ? 0.38 : 0.16))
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
        .scaleEffect(pressed && !reduceMotion ? 0.985 : 1)
        .offset(y: pressed ? 0.6 : 0)
        .contentShape(shape)
        .onContinuousHover(coordinateSpace: .local) { phase in
            switch phase {
            case let .active(location):
                pointerLocation = location
            case .ended:
                pointerLocation = nil
            }
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: pointerLocation)
    }
}

/// Interactive luminous glass action card for Clean Screen / Clean Keyboard and tool shortcuts.
/// Preserves the clean rounded silhouette while tracking the pointer with a soft luminous glow.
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
    @State private var pointerLocation: CGPoint?

    private var pressed: Bool { isPressed && isEnabled }
    private var isHovering: Bool { pointerLocation != nil && isEnabled }

    var body: some View {
        ZStack {
            IslandButtonSurface(shape: shape, fill: Color.fillCard)

            LuminousGlowOverlay(
                shape: shape,
                primaryColor: accentColor,
                coreColor: .white,
                secondaryColor: nil,
                pointer: pointerLocation,
                isActive: isActive,
                isEnabled: isEnabled,
                restingNormalized: CGPoint(x: 0.50, y: 0.85),
                driftOffset: 0
            )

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
        .scaleEffect(pressed && !reduceMotion ? 0.985 : 1)
        .offset(y: pressed ? 0.6 : 0)
        .contentShape(shape)
        .onContinuousHover(coordinateSpace: .local) { phase in
            switch phase {
            case let .active(location):
                pointerLocation = location
            case .ended:
                pointerLocation = nil
            }
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: pointerLocation)
        .animation(reduceMotion ? nil : ZislaMotion.selection, value: isActive)
    }
}
