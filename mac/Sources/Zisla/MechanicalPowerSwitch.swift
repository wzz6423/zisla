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

    static func driftSeed(for key: String) -> Double {
        var hash: UInt64 = 14_695_981_039_346_656_037
        for byte in key.utf8 {
            hash ^= UInt64(byte)
            hash &*= 1_099_511_628_211
        }
        return Double(hash % 10_000) / 100.0 + 0.37
    }

    static func organicDrift(
        at time: TimeInterval,
        seed: Double,
        amplitudeX: CGFloat,
        amplitudeY: CGFloat
    ) -> CGSize {
        // Sum irrational-ratio harmonics with per-control speed and phase offsets so multiple
        // active cards meander independently instead of oscillating in lockstep.
        let speed = 0.78 + abs(seed).truncatingRemainder(dividingBy: 0.43)
        let t = time * speed
        let p1 = seed * 3.17
        let p2 = seed * 7.43 + 1.13
        let p3 = seed * 5.29 + 2.41
        let p4 = seed * 9.11 + 0.73
        let nx = sin(t * 1.13 + p1) * 0.62 + sin(t * 0.47 + p2) * 0.38
        let ny = cos(t * 0.89 + p3) * 0.58 + sin(t * 1.61 + p4) * 0.42
        return CGSize(width: CGFloat(nx) * amplitudeX, height: CGFloat(ny) * amplitudeY)
    }
}

/// Shared subsurface glow rendered inside toolbox cards: gently drifts at rest while active,
/// and follows the pointer on hover while inactive, with no extra border chrome over the flat fill.
struct LuminousGlowOverlay: View {
    let primaryColor: Color
    let coreColor: Color
    let secondaryColor: Color?
    let pointer: CGPoint?
    let isActive: Bool
    let isEnabled: Bool
    let restingNormalized: CGPoint
    let driftOffset: CGSize

    var body: some View {
        let followsPointer = !isActive && pointer != nil && isEnabled
        let visible = (isActive || followsPointer) && isEnabled
        GeometryReader { proxy in
            let size = proxy.size
            let baseFocus = LuminousGlowGeometry.focusPoint(
                pointer: followsPointer ? pointer : nil,
                size: size,
                restingNormalized: restingNormalized
            )
            let focus = CGPoint(
                x: min(max(baseFocus.x + (isActive ? driftOffset.width : 0), 0), max(1, size.width)),
                y: min(max(baseFocus.y + (isActive ? driftOffset.height : 0), 0), max(1, size.height))
            )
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
                }
            }
            .frame(width: size.width, height: size.height)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Luminous Keep Display Awake card preserving the flat 8pt rounded fill, with sun icon and
/// label on the left, gently flowing golden light on the right when on, and cursor-following
/// hover glow when off.
struct MechanicalPowerSwitch: View {
    let title: String
    let isOn: Bool
    let isEnabled: Bool
    var height: CGFloat = 48
    let action: @MainActor () async -> Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.islandHaptic) private var haptic

    var body: some View {
        Button {
            Task {
                if await action() { haptic(.levelChange) }
            }
        } label: {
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
            shape.fill(Color.fillControl)

            TimelineView(.animation(minimumInterval: 1.0 / 24, paused: !isOn || !isEnabled || reduceMotion)) { context in
                let t = context.date.timeIntervalSinceReferenceDate
                let drift = reduceMotion
                    ? CGSize.zero
                    : LuminousGlowGeometry.organicDrift(
                        at: t,
                        seed: LuminousGlowGeometry.driftSeed(for: "keepDisplayAwake.\(title)"),
                        amplitudeX: 8,
                        amplitudeY: 3.2
                    )
                LuminousGlowOverlay(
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
            }
            .frame(maxWidth: .infinity, alignment: isOn ? .leading : .center)
            .padding(.horizontal, 12)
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

/// Luminous toggle card preserving the flat 8pt rounded fill, with gentle ambient light drift
/// while on and cursor-following hover glow while off.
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
            shape.fill(Color.fillControl)

            TimelineView(.animation(minimumInterval: 1.0 / 24, paused: !isOn || isDisabled || reduceMotion)) { context in
                let t = context.date.timeIntervalSinceReferenceDate
                let drift = reduceMotion
                    ? CGSize.zero
                    : LuminousGlowGeometry.organicDrift(
                        at: t,
                        seed: LuminousGlowGeometry.driftSeed(for: "toggle.\(symbol).\(title)"),
                        amplitudeX: 7,
                        amplitudeY: 3.0
                    )
                LuminousGlowOverlay(
                    primaryColor: accentColor,
                    coreColor: .white,
                    secondaryColor: accentColor.opacity(0.72),
                    pointer: pointerLocation,
                    isActive: isOn,
                    isEnabled: !isDisabled,
                    restingNormalized: CGPoint(x: 0.86, y: 0.50),
                    driftOffset: drift
                )
            }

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
            }
            .frame(maxWidth: .infinity, alignment: isOn ? .leading : .center)
            .padding(.horizontal, 12)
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
/// Follows the pointer while idle and drifts gently in place when active (e.g. keyboard cleaning).
struct LuminousActionCard<Surface: InsettableShape>: View {
    let title: String
    let symbol: String
    let shape: Surface
    let accentColor: Color
    var isActive: Bool = false
    var height: CGFloat = 48
    var rotatesIconOnHover: Bool = false
    var iconAnimation: MechanicalActionIconKind?
    var usesPureWhiteIdleIcon = false
    let action: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var burstToken = 0

    var body: some View {
        Button {
            burstToken += 1
            action()
        } label: {
            LuminousActionCardBody(
                title: title,
                symbol: symbol,
                shape: shape,
                accentColor: accentColor,
                isActive: isActive,
                height: height,
                rotatesIconOnHover: rotatesIconOnHover,
                iconAnimation: iconAnimation,
                usesPureWhiteIdleIcon: usesPureWhiteIdleIcon,
                burstToken: burstToken,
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
    let iconAnimation: MechanicalActionIconKind?
    let usesPureWhiteIdleIcon: Bool
    let burstToken: Int
    let reduceMotion: Bool
    @Environment(\.islandControlPressed) private var isPressed
    @Environment(\.isEnabled) private var isEnabled
    @State private var pointerLocation: CGPoint?

    private var pressed: Bool { isPressed && isEnabled }
    private var isHovering: Bool { pointerLocation != nil && isEnabled }

    var body: some View {
        ZStack {
            shape.fill(Color.fillCard)

            TimelineView(.animation(minimumInterval: 1.0 / 24, paused: !isActive || !isEnabled || reduceMotion)) { context in
                let t = context.date.timeIntervalSinceReferenceDate
                let drift = reduceMotion
                    ? CGSize.zero
                    : LuminousGlowGeometry.organicDrift(
                        at: t,
                        seed: LuminousGlowGeometry.driftSeed(for: "action.\(symbol).\(title)"),
                        amplitudeX: 11,
                        amplitudeY: 2.6
                    )
                LuminousGlowOverlay(
                    primaryColor: accentColor,
                    coreColor: accentColor.opacity(0.60),
                    secondaryColor: nil,
                    pointer: pointerLocation,
                    isActive: isActive,
                    isEnabled: isEnabled,
                    restingNormalized: CGPoint(x: 0.50, y: 0.96),
                    driftOffset: drift
                )
            }

            HStack(spacing: 5) {
                ZStack {
                    if (isActive || isHovering) && isEnabled {
                        Circle()
                            .fill(accentColor.opacity(isActive ? 0.38 : 0.22))
                            .frame(width: 18, height: 18)
                            .blur(radius: 4)
                    }
                    if let iconAnimation {
                        MechanicalActionIcon(
                            kind: iconAnimation,
                            accentColor: accentColor,
                            isHovered: isHovering && isEnabled,
                            isActive: isActive && isEnabled,
                            burstToken: burstToken,
                            size: 16,
                            usesPureWhiteIdleStyle: usesPureWhiteIdleIcon
                        )
                    } else {
                        Image(systemName: symbol)
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(
                                isActive ? accentColor : (isHovering && isEnabled ? accentColor : .primary)
                            )
                            .rotationEffect(.degrees(rotatesIconOnHover && isHovering && isEnabled && !reduceMotion ? 32 : 0))
                            .scaleEffect(isHovering && isEnabled && !reduceMotion ? 1.08 : 1)
                    }
                }
                .frame(width: 16, height: 16)

                Text(title)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(isActive ? Color.white : Color.primary)
                    .shadow(color: isActive ? .black.opacity(0.38) : .clear, radius: 1.2, y: 0.5)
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
