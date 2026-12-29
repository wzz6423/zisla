import AppKit
import ZislaCore
import ZislaKit
import SwiftUI

struct IslandSurfaceRenderingPolicy: Equatable {
    let usesExpandedMaterial: Bool
    let showsCrown: Bool
    let nativeGlassIsCollapsed: Bool

    init(isCollapsed: Bool, usesCompactGlassSurface: Bool) {
        usesExpandedMaterial = !isCollapsed || usesCompactGlassSurface
        showsCrown = !isCollapsed && !usesCompactGlassSurface
        nativeGlassIsCollapsed = isCollapsed && !usesCompactGlassSurface
    }
}

struct VoiceRecordingIslandGeometry: Equatable {
    static let transcriptRowHeight: CGFloat = 20
    static let bottomCornerRadius: CGFloat = 14

    let collapsedSize: CGSize
    let surfaceSize: CGSize
    var edge: IslandEdge = .top

    init(collapsedSize: CGSize, surfaceSize: CGSize) {
        self.collapsedSize = collapsedSize
        self.surfaceSize = surfaceSize
    }

    init(collapsedSize: CGSize, availableSize: CGSize, edge: IslandEdge = .top) {
        self.collapsedSize = collapsedSize
        self.edge = edge
        surfaceSize = CGSize(
            // The available size is already the collapsed pill's overflow width (notch +
            // wings); recording only adds one transcript row below, never a wider bottom.
            width: max(0, availableSize.width),
            height: edge.isVertical ? max(0, availableSize.height) : min(
                max(0, availableSize.height),
                max(0, collapsedSize.height) + Self.transcriptRowHeight
            )
        )
    }

    /// The top row spans the full overflow width: on notched screens the physical notch
    /// covers the center, so the mic and waveform must land in the left/right wings.
    var topRowFrame: CGRect {
        if edge.isVertical {
            let width = min(max(0, collapsedSize.width), surfaceSize.width)
            return CGRect(
                x: edge == .right ? surfaceSize.width - width : 0,
                y: 0, width: width, height: surfaceSize.height
            )
        }
        let height = min(max(0, collapsedSize.height), max(0, surfaceSize.height))
        return CGRect(
            x: 0,
            y: edge == .bottom ? surfaceSize.height - height : 0,
            width: surfaceSize.width,
            height: height
        )
    }

    var transcriptRowFrame: CGRect {
        if edge.isVertical {
            return CGRect(
                x: edge == .left ? topRowFrame.maxX : 0,
                y: 0, width: max(0, surfaceSize.width - topRowFrame.width), height: surfaceSize.height
            )
        }
        return CGRect(
            x: 0,
            y: edge == .bottom ? 0 : topRowFrame.maxY,
            width: surfaceSize.width,
            height: max(0, surfaceSize.height - topRowFrame.height)
        )
    }
}

/// The island's visual surface: a solid-black top that smoothly fades into a
/// translucent lower body adapted to `islandSurfaceTone`. Day mode transitions
/// toward a lighter off-white translucent bottom; night mode keeps a deeper
/// smoked-gray translucent bottom for comfortable contrast in dark mode.
struct IslandSurface<Content: View>: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.islandSurfaceTone) private var surfaceTone
    @Environment(\.layoutDirection) private var layoutDirection
    @ViewBuilder private let content: () -> Content
    private let isCollapsed: Bool
    private let collapsedSize: CGSize
    private let expandedSize: CGSize
    private let visualStyle: IslandVisualStyle
    private let notchBackground: IslandNotchBackground
    private let usesCompactGlassSurface: Bool
    private let showsLiquidMetalRim: Bool
    private let collapsedTopCornerRadius: CGFloat
    private let bottomCornerRadius: CGFloat?
    private let collapsedCenterOffsetX: CGFloat
    private let resultSweep: AIResultSweepController?
    private let layoutStyle: IslandLayoutStyle
    private let collapsedFrame: CGRect?
    private let edge: IslandEdge
    private let contentTopInset: CGFloat
    private let scenery: IslandSceneryConfiguration?
    private let revealAnimation: Animation
    private let recycleAnimation: Animation
    private let materialReleaseWait: (@Sendable () async -> Void)?
    @State private var holdsExpandedMaterial: Bool
    @State private var heldCrownMode: HeldCrownMode
    @State private var collapseExpandedSize: CGSize?
    @State private var collapseMaterialReleaseTask: Task<Void, Never>?

    private enum HeldCrownMode: Equatable {
        case none
        case full
        case compact
    }

    init(
        isCollapsed: Bool = false,
        collapsedSize: CGSize = CGSize(width: 240, height: 34),
        expandedSize: CGSize = CGSize(width: 748, height: 324),
        visualStyle: IslandVisualStyle = .frosted,
        notchBackground: IslandNotchBackground = .black,
        usesCompactGlassSurface: Bool = false,
        showsLiquidMetalRim: Bool = false,
        collapsedTopCornerRadius: CGFloat = 5,
        bottomCornerRadius: CGFloat? = nil,
        collapsedCenterOffsetX: CGFloat = 0,
        resultSweep: AIResultSweepController? = nil,
        layoutStyle: IslandLayoutStyle = .notch,
        collapsedFrame: CGRect? = nil,
        edge: IslandEdge = .top,
        contentTopInset: CGFloat = IslandDashboardLayout.contentTopInset,
        scenery: IslandSceneryConfiguration? = nil,
        revealAnimation: Animation = ZislaMotion.islandReveal,
        recycleAnimation: Animation = ZislaMotion.islandRecycle,
        materialReleaseWait: (@Sendable () async -> Void)? = nil,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.isCollapsed = isCollapsed
        self.collapsedSize = collapsedSize
        self.expandedSize = expandedSize
        self.visualStyle = visualStyle
        self.notchBackground = notchBackground
        self.usesCompactGlassSurface = usesCompactGlassSurface
        self.showsLiquidMetalRim = showsLiquidMetalRim
        self.collapsedTopCornerRadius = collapsedTopCornerRadius
        self.bottomCornerRadius = bottomCornerRadius
        self.collapsedCenterOffsetX = collapsedCenterOffsetX
        self.resultSweep = resultSweep
        self.layoutStyle = layoutStyle
        self.collapsedFrame = collapsedFrame
        self.edge = edge
        self.contentTopInset = contentTopInset
        self.scenery = scenery
        self.revealAnimation = revealAnimation
        self.recycleAnimation = recycleAnimation
        self.materialReleaseWait = materialReleaseWait
        self.content = content
        let policy = IslandSurfaceRenderingPolicy(
            isCollapsed: isCollapsed,
            usesCompactGlassSurface: usesCompactGlassSurface
        )
        _holdsExpandedMaterial = State(initialValue: policy.usesExpandedMaterial)
        let initialCrown: HeldCrownMode = if policy.showsCrown {
            .full
        } else if usesCompactGlassSurface {
            .compact
        } else {
            .none
        }
        _heldCrownMode = State(initialValue: initialCrown)
    }

    private var renderingPolicy: IslandSurfaceRenderingPolicy {
        IslandSurfaceRenderingPolicy(
            isCollapsed: isCollapsed,
            usesCompactGlassSurface: usesCompactGlassSurface
        )
    }

    /// Compact surfaces may keep their pill radius while reusing the standard reveal path.
    private var rimBottomCornerRadius: CGFloat {
        bottomCornerRadius
            ?? (effectiveCrownMode == .compact
                ? VoiceRecordingIslandGeometry.bottomCornerRadius
                : IslandSurfaceGeometry.expandedBottomCornerRadius)
    }

    private var maskIsCollapsed: Bool {
        isCollapsed && !usesCompactGlassSurface
    }

    private var showsExpandedMaterial: Bool {
        renderingPolicy.usesExpandedMaterial || (!reduceMotion && holdsExpandedMaterial)
    }

    private var currentCrownMode: HeldCrownMode {
        if renderingPolicy.showsCrown {
            return .full
        }
        if usesCompactGlassSurface {
            return .compact
        }
        return .none
    }

    private var effectiveCrownMode: HeldCrownMode {
        let current = currentCrownMode
        if current != .none {
            return current
        }
        if !reduceMotion, holdsExpandedMaterial {
            return heldCrownMode
        }
        return .none
    }

    private var effectiveExpandedSize: CGSize {
        if maskIsCollapsed, !reduceMotion, holdsExpandedMaterial, let collapseExpandedSize {
            return collapseExpandedSize
        }
        return expandedSize
    }

    var body: some View {
        // Lay out the surface from the animated parent frame and place module content in an overlay
        // so a taller destination page never expands the mask before the height spring runs.
        // Keep `unifiedSurface` inside a concrete container so switching between collapsed and
        // expanded materials does not reset the structural identity of `.mask` and drop the
        // expand/collapse reveal animation.
        ZStack(alignment: .top) {
            unifiedSurface
            if showsExpandedMaterial, effectiveCrownMode == .full, let scenery {
                IslandSceneryBackdropView(
                    configuration: scenery,
                    isActive: !isCollapsed,
                    surfaceTone: surfaceTone,
                    reduceTransparency: reduceTransparency
                )
                .environment(\.layoutDirection, layoutDirection)
            }
        }
        .allowsHitTesting(false)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .overlay(alignment: edge == .bottom ? .bottom : .top) {
            content()
                .environment(\.layoutDirection, layoutDirection)
        }
        .overlay {
            if showsLiquidMetalRim, !maskIsCollapsed, renderingPolicy.usesExpandedMaterial, !reduceTransparency {
                GlideIslandHalo(style: layoutStyle, radius: rimBottomCornerRadius)
            }
        }
        .overlay(alignment: .top) {
            if maskIsCollapsed, let resultSweep {
                if layoutStyle == .pill {
                    let frame = collapsedFrame ?? CGRect(
                        x: (expandedSize.width - collapsedSize.width) / 2,
                        y: 0, width: collapsedSize.width, height: collapsedSize.height
                    )
                    AIResultSweepOverlay(controller: resultSweep, edge: edge)
                        .frame(width: frame.width, height: frame.height)
                        .position(x: frame.midX, y: frame.midY)
                } else {
                    AIResultSweepOverlay(controller: resultSweep, edge: edge)
                }
            }
        }
        // Keeps the mask's layout size fixed, redrawing only the outline within its canvas — if the
        // mask view's frame changes during animation, SwiftUI/AppKit layout interpolation briefly shifts the outline leftward.
        .mask {
            IslandRevealMask(
                collapsedSize: collapsedSize,
                expandedSize: effectiveExpandedSize,
                isCollapsed: maskIsCollapsed,
                collapsedTopCornerRadius: collapsedTopCornerRadius,
                expandedBottomCornerRadius: rimBottomCornerRadius,
                collapsedCenterOffsetX: collapsedCenterOffsetX,
                layoutStyle: layoutStyle,
                collapsedFrame: collapsedFrame
            )
            .animation(
                reduceMotion
                    ? nil
                    // Collapse folds straight back into the pill; expand gets a spring with a hint
                    // of bounce, matching the iOS Dynamic Island reveal feel.
                    : maskIsCollapsed
                    ? recycleAnimation
                    : revealAnimation,
                value: maskIsCollapsed
            )
        }
        .onChange(of: renderingPolicy.usesExpandedMaterial) { _, usesExpanded in
            collapseMaterialReleaseTask?.cancel()
            collapseMaterialReleaseTask = nil
            if usesExpanded {
                collapseExpandedSize = expandedSize
                holdsExpandedMaterial = true
                heldCrownMode = currentCrownMode
            } else if reduceMotion {
                collapseExpandedSize = nil
                holdsExpandedMaterial = false
                heldCrownMode = .none
            } else {
                let wait = materialReleaseWait
                collapseMaterialReleaseTask = Task { @MainActor in
                    if let wait {
                        await wait()
                    } else {
                        try? await Task.sleep(for: ZislaMotion.islandRecycleSettleDelay)
                    }
                    guard !Task.isCancelled else { return }
                    holdsExpandedMaterial = false
                    heldCrownMode = .none
                    collapseExpandedSize = nil
                    collapseMaterialReleaseTask = nil
                }
            }
        }
        .onChange(of: currentCrownMode) { _, mode in
            if mode != .none {
                heldCrownMode = mode
            } else if reduceMotion {
                heldCrownMode = .none
            }
        }
        .onChange(of: expandedSize) { _, newSize in
            if renderingPolicy.usesExpandedMaterial {
                collapseExpandedSize = newSize
            }
        }
        .onDisappear {
            collapseMaterialReleaseTask?.cancel()
            collapseMaterialReleaseTask = nil
        }
        .environment(\.layoutDirection, .leftToRight)
    }

    // MARK: - Island surface

    @ViewBuilder
    private var unifiedSurface: some View {
        if showsExpandedMaterial {
            if effectiveCrownMode == .compact, layoutStyle == .pill, edge.isVertical {
                compactSideSurface
            } else {
                switch visualStyle {
                case .frosted:
                    frostedSurface
                case .transparent:
                    transparentSurface
                }
            }
        } else {
            collapsedSurface
        }
    }

    private var compactSideSurface: some View {
        let crownWidth = collapsedSize.width
        let blendWidth = min(expandedSize.width, crownWidth + 60)
        return ZStack {
            if reduceTransparency {
                Color(white: surfaceTone.compactSideOpaqueWhite)
            } else if visualStyle == .transparent {
                transparentLiquidGlassShell
            } else {
                glassBody
                frostedBodyVeil
            }
            LinearGradient(
                stops: [
                    .init(color: .black, location: 0),
                    .init(color: .black, location: min(1, crownWidth / max(1, expandedSize.width))),
                    .init(color: .clear, location: min(1, blendWidth / max(1, expandedSize.width)))
                ],
                startPoint: edge == .left ? .leading : .trailing,
                endPoint: edge == .left ? .trailing : .leading
            )
        }
    }

    private var frostedSurface: some View {
        ZStack(alignment: .top) {
            Color.black
            if !reduceTransparency {
                // Bottom transmissive frosted glass tinted by the active day/night surface tone.
                glassBody
                // Keep the veil below the crown so `IslandCrownFade`'s zero-slope curve has no seam.
                frostedBodyVeil
                // Solid-black crown on top + smooth transition. Deliberately no ambient light
                // overlays: their additive plusLighter white reads as blurry line-shaped patches
                // on the glass rather than ambience, so the surface stays a smooth gradient.
                if effectiveCrownMode == .full {
                    crown
                } else if effectiveCrownMode == .compact {
                    compactCrown
                }
            } else {
                // Accessibility: opaque black → day/night vertical gradient.
                surfaceGradient
            }
        }
    }

    @ViewBuilder
    private var transparentSurface: some View {
        if reduceTransparency {
            ZStack(alignment: .top) {
                Color.black
                surfaceGradient
            }
        } else {
            ZStack(alignment: .top) {
                transparentLiquidGlassShell
                // Same reasoning as `frostedSurface`: no additive white overlays on the glass.
                if effectiveCrownMode == .full {
                    liquidGlassBodyVeil
                    transparentCrown
                } else if effectiveCrownMode == .compact {
                    compactCrown
                }
            }
        }
    }

    @ViewBuilder
    private var collapsedSurface: some View {
        if layoutStyle == .pill {
            GeometryReader { proxy in
                let frame = collapsedFrame ?? CGRect(
                    x: (proxy.size.width - collapsedSize.width) / 2,
                    y: 0, width: collapsedSize.width, height: collapsedSize.height
                )
                IslandCollapsedMaterial(style: notchBackground)
                    .frame(width: frame.width, height: frame.height)
                    .position(x: frame.midX, y: frame.midY)
            }
        } else if reduceTransparency {
            Color.black
        } else {
            Group {
                switch notchBackground {
                case .black:
                    Color.black
                case .frosted:
                    VisualEffectBackground(alphaValue: 0.92, material: .popover)
                case .liquidGlass:
                    IslandCollapsedMaterial(style: .liquidGlass)
                }
            }
            .frame(width: collapsedSize.width, height: collapsedSize.height)
            .offset(x: collapsedCenterOffsetX)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
    }

    /// Solid-black crown on top + smooth downward transition.
    /// The solid-black section covers NowPlayingHeader + toolbar (white text); below it an eased gradient fades black into the smoked frosted glass.
    /// The blend follows `IslandCrownFade`'s smoothstep curve so it meets the solid crown above and the flat glass below with zero slope, rather than ending a straight ramp on a slope break the eye renders as a white edge.
    /// Crown adapts to the expanded surface height: full size above the floor, compressed below.
    private var crown: some View {
        let metrics = IslandCrownGeometry.crownMetrics(
            forSurfaceHeight: expandedSize.height,
            blendHeight: crownBlend,
            contentTopInset: contentTopInset
        )
        return IslandCrownSurface(
            solidHeight: metrics.solidHeight,
            blendHeight: metrics.blendHeight,
            peakOpacity: crownOpacity
        )
        .allowsHitTesting(false)
    }

    /// Visually stays black while allowing the transparent panel to retain a very faint translucency.
    private let crownOpacity: CGFloat = 0.98
    /// Crown-to-frosted-glass blend height. Extended to 60pt for a smoother black → smoked merge.
    private let crownBlend: CGFloat = 60

    /// Compact recording crown: the collapsed pill row stays solid black while the single added
    /// transcript row fades the black into the glass below — a one-row miniature of the expanded
    /// crown → glass transition, in either visual style. Scales with the (dynamic) collapsed
    /// height instead of the fixed chrome metrics, which would fill the whole 54pt surface
    /// with solid black.
    private var compactCrown: some View {
        let solidHeight = min(max(0, collapsedSize.height), max(0, expandedSize.height))
        let blendHeight = max(0, expandedSize.height - solidHeight)
        return IslandCrownSurface(
            solidHeight: solidHeight,
            blendHeight: blendHeight,
            peakOpacity: compactCrownOpacity
        )
        .scaleEffect(x: 1, y: edge == .bottom ? -1 : 1)
        .allowsHitTesting(false)
    }

    /// Liquid Glass keeps the recording crown fully opaque, matching the expanded transparent
    /// crown; frosted retains its faint translucency.
    private var compactCrownOpacity: CGFloat {
        visualStyle == .transparent ? 1 : crownOpacity
    }

    /// Island surface base: transmissive smoked frosted glass.
    ///
    /// `.glassEffect(.regular)` is dropped for large-area backgrounds — it collapses to
    /// solid black in dark colorScheme (Liquid Glass is designed for floating controls, not
    /// full-surface backgrounds). Instead, `NSVisualEffectView` with `.hudWindow` +
    /// `.behindWindow` + dark appearance is used: truly transmissive through the desktop
    /// behind the window, rendering as smoked semi-transparent frosted glass in dark mode —
    /// no white bloom, no pure black, stable and predictable. The solid-black crown handles
    /// the transition at the top.
    private var glassBody: some View {
        VisualEffectBackground()
    }

    // MARK: - Transparent glass (macOS 27 / Liquid Glass approximation)

    /// The clear layer keeps the lower edge refractive; the regular overlay (masked to fade
    /// out toward the bottom) gives the body its smoked contrast — on the full expanded
    /// surface and the compact recording surface alike.
    private var transparentLiquidGlassShell: some View {
        // Keep the original shell through the fold instead of mounting a second glass layer.
        let isCompactGlass = effectiveCrownMode == .compact
        let shellCornerRadius = isCompactGlass
            ? VoiceRecordingIslandGeometry.bottomCornerRadius
            : IslandSurfaceGeometry.expandedBottomCornerRadius

        return ZStack {
            NativeLiquidGlassShell(
                isCollapsed: renderingPolicy.nativeGlassIsCollapsed,
                material: .clear,
                cornerRadius: shellCornerRadius,
                surfaceTone: surfaceTone
            )

            if isCompactGlass {
                // The recording surface uses only `.clear` with a tone-matched gradient overlay.
                LinearGradient(
                    stops: Self.gradientStops(from: surfaceTone.compactLiquidGlassOverlayStops),
                    startPoint: .top,
                    endPoint: .bottom
                )
            } else {
                // The expanded surface uses `.regular` material with a mask.
                NativeLiquidGlassShell(
                    isCollapsed: renderingPolicy.nativeGlassIsCollapsed,
                    material: .regular,
                    cornerRadius: shellCornerRadius,
                    surfaceTone: surfaceTone
                )
                .mask(alignment: .bottom) {
                    LinearGradient(
                        stops: Self.gradientStops(from: IslandSurfaceTone.expandedLiquidGlassMaskStops),
                        startPoint: .top,
                        endPoint: .bottom
                    )
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var frostedBodyVeil: some View {
        LinearGradient(
            stops: Self.gradientStops(from: surfaceTone.frostedBodyVeilStops),
            startPoint: .top,
            endPoint: .bottom
        )
        .allowsHitTesting(false)
    }

    private var liquidGlassBodyVeil: some View {
        LinearGradient(
            stops: Self.gradientStops(from: surfaceTone.liquidGlassBodyVeilStops),
            startPoint: .top,
            endPoint: .bottom
        )
        .allowsHitTesting(false)
    }

    private static func gradientStops(from specs: [IslandSurfaceTone.GradientStopSpec]) -> [Gradient.Stop] {
        specs.map { .init(color: Color(white: $0.white).opacity($0.opacity), location: $0.location) }
    }

    /// The top remains completely opaque: Liquid Glass starts below the crown, where the module content lives.
    private var transparentCrown: some View {
        let metrics = IslandCrownGeometry.crownMetrics(
            forSurfaceHeight: expandedSize.height,
            blendHeight: transparentCrownBlend,
            contentTopInset: contentTopInset
        )
        return IslandCrownSurface(
            solidHeight: metrics.solidHeight,
            blendHeight: metrics.blendHeight,
            peakOpacity: 1
        )
        .allowsHitTesting(false)
    }

    private let transparentCrownBlend = IslandCrownGeometry.crownBlendHeight

    // MARK: - Surface gradient (accessibility: opaque black → day/night tone)

    /// Accessibility (Reduce Transparency) mode: opaque black → day/night vertical gradient,
    /// removes frosted glass and transparency while preserving contrast for light-colored text.
    private var surfaceGradient: some View {
        LinearGradient(
            stops: Self.gradientStops(from: surfaceTone.opaqueFallbackStops),
            startPoint: .top,
            endPoint: .bottom
        )
    }
}

/// One drawing primitive prevents independently antialiased edges from exposing the glass
/// when the crown and its parent frame are animating together.
struct IslandCrownSurface: View, Animatable {
    var solidHeight: CGFloat
    var blendHeight: CGFloat
    let peakOpacity: CGFloat

    // Resolve the gradient against the interpolated lengths, not the destination layout.
    nonisolated var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { .init(solidHeight, blendHeight) }
        set {
            solidHeight = newValue.first
            blendHeight = newValue.second
        }
    }

    var gradientStops: [Gradient.Stop] {
        let height = solidHeight + blendHeight
        let denominator = height == 0 ? 1 : height
        return IslandCrownFade.curve.map {
            .init(
                color: .black.opacity(peakOpacity * $0.alpha),
                location: (solidHeight + blendHeight * $0.location) / denominator
            )
        }
    }

    var body: some View {
        LinearGradient(stops: gradientStops, startPoint: .top, endPoint: .bottom)
            .frame(height: solidHeight + blendHeight)
    }
}

struct IslandRevealMask: Shape {
    let collapsedSize: CGSize
    let expandedSize: CGSize
    let collapsedTopCornerRadius: CGFloat
    let expandedBottomCornerRadius: CGFloat
    let collapsedCenterOffsetX: CGFloat
    let layoutStyle: IslandLayoutStyle
    let collapsedFrame: CGRect?
    private var revealProgress: CGFloat

    init(
        collapsedSize: CGSize,
        expandedSize: CGSize,
        isCollapsed: Bool,
        collapsedTopCornerRadius: CGFloat = 5,
        expandedBottomCornerRadius: CGFloat = IslandSurfaceGeometry.expandedBottomCornerRadius,
        collapsedCenterOffsetX: CGFloat = 0,
        layoutStyle: IslandLayoutStyle = .notch,
        collapsedFrame: CGRect? = nil
    ) {
        self.collapsedSize = collapsedSize
        self.expandedSize = expandedSize
        self.collapsedTopCornerRadius = collapsedTopCornerRadius
        self.expandedBottomCornerRadius = expandedBottomCornerRadius
        self.collapsedCenterOffsetX = collapsedCenterOffsetX
        self.layoutStyle = layoutStyle
        self.collapsedFrame = collapsedFrame
        revealProgress = isCollapsed ? 0 : 1
    }

    var animatableData: CGFloat {
        get { revealProgress }
        set { revealProgress = newValue }
    }

    func path(in rect: CGRect) -> Path {
        if layoutStyle == .pill {
            let start = collapsedFrame ?? CGRect(
                x: rect.midX - collapsedSize.width / 2,
                y: rect.minY, width: collapsedSize.width, height: collapsedSize.height
            )
            let progress = min(1, max(0, revealProgress))
            let frame = CGRect(
                x: start.minX + (rect.minX - start.minX) * progress,
                y: start.minY + (rect.minY - start.minY) * progress,
                width: start.width + (rect.width - start.width) * progress,
                height: start.height + (rect.height - start.height) * progress
            )
            let radius = min(start.width, start.height) / 2
            return RoundedRectangle(cornerRadius: radius + (expandedBottomCornerRadius - radius) * progress)
                .path(in: frame)
        }
        let transform = IslandSurfaceTransform(
            collapsedSize: collapsedSize,
            expandedSize: expandedSize,
            revealProgress: revealProgress
        )
        let visibleFrame = transform.visibleFrame(in: rect.size)
        let frame = CGRect(
            x: rect.midX - visibleFrame.width / 2
                + IslandSurfaceTransform.collapsedCenterOffset(
                    collapsedCenterOffsetX,
                    revealProgress: revealProgress
                ),
            y: rect.minY,
            width: visibleFrame.width,
            height: visibleFrame.height
        )
        let progress = min(1, max(0, revealProgress))

        return IslandSilhouette(
            topCornerRadius: collapsedTopCornerRadius * (1 - progress),
            bottomCornerRadius: 14
                + (expandedBottomCornerRadius - 14) * progress
        )
        .path(in: frame)
    }
}

struct GlideIslandHalo: View {
    let style: IslandLayoutStyle
    let radius: CGFloat

    var body: some View {
        IridescentPerimeterHalo(
            shape: IslandSilhouette(topCornerRadius: style == .pill ? radius : 0, bottomCornerRadius: radius)
        )
        // Extend the notch sides past the display so the top stroke and its blur stay offscreen.
        .padding(.top, style == .notch ? -20 : 0)
        .clipped()
    }
}

/// Island outline: expanded state sits flush with the top of the screen; bottom uses a continuous large corner radius.
struct IslandSilhouette: InsettableShape {
    var topCornerRadius: CGFloat = 0
    var bottomCornerRadius: CGFloat = 34
    var insetAmount: CGFloat = 0

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { .init(topCornerRadius, bottomCornerRadius) }
        set {
            topCornerRadius = newValue.first
            bottomCornerRadius = newValue.second
        }
    }

    func path(in rect: CGRect) -> Path {
        let r = rect.insetBy(dx: insetAmount, dy: insetAmount)
        let topRadius = max(0, min(topCornerRadius - insetAmount, r.height / 2, r.width / 2))
        let bottomRadius = max(0, min(bottomCornerRadius - insetAmount, r.height / 2, r.width / 2))
        return UnevenRoundedRectangle(
            cornerRadii: .init(
                topLeading: topRadius,
                bottomLeading: bottomRadius,
                bottomTrailing: bottomRadius,
                topTrailing: topRadius
            ),
            style: .continuous
        )
        .path(in: r)
    }

    func inset(by amount: CGFloat) -> some InsettableShape {
        var shape = self
        shape.insetAmount += amount
        return shape
    }
}

struct VisualEffectBackground: NSViewRepresentable {
    /// 0…1; lower values make the material more transmissive; nil uses the system default (1.0).
    var alphaValue: CGFloat? = nil
    var material: NSVisualEffectView.Material = .hudWindow
    var blendingMode: NSVisualEffectView.BlendingMode = .behindWindow

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = material
        view.blendingMode = blendingMode
        view.state = .active
        // Resolve each semantic material against the app's fixed dark appearance.
        view.appearance = NSAppearance(named: .darkAqua)
        if let alphaValue {
            view.alphaValue = alphaValue
        }
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.material = material
        nsView.blendingMode = blendingMode
        // Sync alpha on style switch so a reused NSView doesn't keep the old transmissivity.
        nsView.alphaValue = alphaValue ?? 1
    }
}

/// Module-level liquid glass pane (composer input, cards): the same native renderer as the
/// island's transparent shell, so panes refract the desktop instead of overlaying flat darkness.
/// macOS 26+ only — `IslandGlassSurface` falls back to the frosted material on older systems.
struct LiquidGlassPaneBackground: NSViewRepresentable {
    var cornerRadius: CGFloat
    var appearance: NSAppearance.Name? = nil
    var material: NativeLiquidGlassMaterial = .clear

    func makeNSView(context: Context) -> NSView {
        guard #available(macOS 26.0, *) else { return NSView() }
        let view = NSGlassEffectView()
        // Same trick as the island shell: a transparent content host guarantees the full
        // compositing path so the pane doesn't render as just an edge.
        let host = NSView(frame: view.bounds)
        host.autoresizingMask = [.width, .height]
        host.wantsLayer = true
        host.layer?.backgroundColor = NSColor.clear.cgColor
        view.contentView = host
        configure(view)
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        guard #available(macOS 26.0, *), let view = nsView as? NSGlassEffectView else { return }
        configure(view)
    }

    @available(macOS 26.0, *)
    private func configure(_ view: NSGlassEffectView) {
        // Keep `tintColor = nil` so `.regular` adds native backdrop diffusion without a smoked gray coat.
        view.appearance = appearance.flatMap(NSAppearance.init(named:))
        view.style = material == .regular ? .regular : .clear
        view.tintColor = nil
        view.cornerRadius = cornerRadius
    }
}

/// Uses the system Liquid Glass renderer only as an optical shell. Keeping content out of the
/// native view avoids its large-surface white wash while retaining the real refraction effect.
enum NativeLiquidGlassMaterial {
    case regular
    case clear
}

struct NativeLiquidGlassShell: NSViewRepresentable {
    let isCollapsed: Bool
    let material: NativeLiquidGlassMaterial
    let cornerRadius: CGFloat
    let surfaceTone: IslandSurfaceTone

    init(
        isCollapsed: Bool,
        material: NativeLiquidGlassMaterial = .regular,
        cornerRadius: CGFloat = IslandSurfaceGeometry.expandedBottomCornerRadius,
        surfaceTone: IslandSurfaceTone = .day
    ) {
        self.isCollapsed = isCollapsed
        self.material = material
        self.cornerRadius = cornerRadius
        self.surfaceTone = surfaceTone
    }

    func makeNSView(context: Context) -> NSView {
        if #available(macOS 26.0, *) {
            let view = LiquidGlassShellView()
            configure(view)
            view.setCollapsed(isCollapsed)
            return view
        }
        return NSView()
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        if #available(macOS 26.0, *), let glass = nsView as? LiquidGlassShellView {
            configure(glass)
            glass.setCollapsed(isCollapsed)
        }
    }

    @available(macOS 26.0, *)
    private func configure(_ view: LiquidGlassShellView) {
        // Pin the native shell to dark appearance so light-mode host windows such as
        // CommandPaletteWindow do not wash out white island content.
        view.appearance = NSAppearance(named: .darkAqua)
        switch material {
        case .regular:
            let tint = surfaceTone.regularLiquidGlassTint
            view.style = .regular
            view.tintColor = NSColor(white: tint.white, alpha: tint.alpha)
        case .clear:
            view.style = .clear
            view.tintColor = nil
        }
        view.alphaValue = 1
        view.cornerRadius = cornerRadius
        view.installTransparentContentHostIfNeeded()
    }
}

@available(macOS 26.0, *)
private final class LiquidGlassShellView: NSGlassEffectView {
    private var isCollapsed = true
    private var refreshGeneration = 0

    func setCollapsed(_ isCollapsed: Bool) {
        let didExpand = self.isCollapsed && !isCollapsed
        self.isCollapsed = isCollapsed
        guard didExpand else { return }

        refreshGeneration &+= 1
        scheduleRevealRefreshes()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard window != nil, !isCollapsed else { return }
        refreshGeneration &+= 1
        scheduleRevealRefreshes()
    }

    /// NSGlassEffectView guarantees its full compositing path for `contentView`; an empty shell
    /// may otherwise render only an edge until an interaction causes a later compositor pass.
    func installTransparentContentHostIfNeeded() {
        guard contentView == nil else { return }

        let host = NSView(frame: bounds)
        host.autoresizingMask = [.width, .height]
        host.wantsLayer = true
        host.layer?.backgroundColor = NSColor.clear.cgColor
        contentView = host
    }

    private func scheduleRevealRefreshes() {
        let generation = refreshGeneration
        refreshAfterReveal(generation: generation, delay: 0)
        refreshAfterReveal(generation: generation, delay: 0.24)
    }

    private func refreshAfterReveal(generation: Int, delay: TimeInterval) {
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            guard let self, self.refreshGeneration == generation, !self.isCollapsed,
                  self.window != nil
            else { return }
            self.needsLayout = true
            self.layoutSubtreeIfNeeded()
            self.needsDisplay = true
            self.displayIfNeeded()
        }
    }
}

// `IconButton` has been moved to DesignSystem.swift (unified implementation with size and activation-state tokens).

/// Standalone surface matching the expanded Dynamic Island's active material without its top crown.
struct StandaloneExpandedIslandBackground: View {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    let visualStyle: IslandVisualStyle
    let surfaceTone: IslandSurfaceTone
    let cornerRadius: CGFloat

    private var stops: ([IslandSurfaceTone.GradientStopSpec]) -> [Gradient.Stop] {
        { specs in
            specs.map { .init(color: Color(white: $0.white).opacity($0.opacity), location: $0.location) }
        }
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        Group {
            if reduceTransparency {
                LinearGradient(
                    stops: stops(surfaceTone.opaqueFallbackStops),
                    startPoint: .top,
                    endPoint: .bottom
                )
            } else if visualStyle == .transparent, #available(macOS 26.0, *) {
                ZStack {
                    NativeLiquidGlassShell(
                        isCollapsed: false,
                        material: .clear,
                        cornerRadius: cornerRadius,
                        surfaceTone: surfaceTone
                    )
                    NativeLiquidGlassShell(
                        isCollapsed: false,
                        material: .regular,
                        cornerRadius: cornerRadius,
                        surfaceTone: surfaceTone
                    )
                    .mask(alignment: .bottom) {
                        LinearGradient(
                            stops: stops(IslandSurfaceTone.expandedLiquidGlassMaskStops),
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    }
                    LinearGradient(
                        stops: stops(surfaceTone.liquidGlassBodyVeilStops),
                        startPoint: .top,
                        endPoint: .bottom
                    )
                }
            } else {
                ZStack {
                    Color.black.opacity(0.35)
                    VisualEffectBackground()
                    LinearGradient(
                        stops: stops(surfaceTone.frostedBodyVeilStops),
                        startPoint: .top,
                        endPoint: .bottom
                    )
                }
                .overlay {
                    shape.strokeBorder(.white.opacity(0.14), lineWidth: 1)
                }
            }
        }
        .clipShape(shape)
        .allowsHitTesting(false)
    }
}
