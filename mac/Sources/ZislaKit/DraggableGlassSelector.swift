import SwiftUI
import ZislaCore

/// Pure geometry and drag-physics math for variable-width draggable glass selectors.
public enum DraggableGlassSelectionGeometry {
    public struct LensLayout: Equatable, Sendable {
        public let centerX: CGFloat
        public let width: CGFloat

        public init(centerX: CGFloat, width: CGFloat) {
            self.centerX = centerX
            self.width = width
        }
    }

    /// Resolves the option index corresponding to a horizontal pointer location.
    /// Works identically in left-to-right and right-to-left layouts because measured frames
    /// already reflect visual placement in the selector's coordinate space.
    public static func targetIndex(forLocationX x: CGFloat, frames: [CGRect]) -> Int? {
        guard !frames.isEmpty else { return nil }
        if let direct = frames.firstIndex(where: { x >= $0.minX && x <= $0.maxX }) {
            return direct
        }
        return frames.indices.min { lhs, rhs in
            abs(x - frames[lhs].midX) < abs(x - frames[rhs].midX)
        }
    }

    /// Fallback proportional segment index when measured frames are not yet available.
    public static func fallbackIndex(
        forLocationX x: CGFloat,
        totalWidth: CGFloat,
        optionCount: Int,
        layoutDirection: LayoutDirection = .leftToRight
    ) -> Int? {
        guard optionCount > 0, totalWidth > 0 else { return nil }
        let normalized = min(max(x / totalWidth, 0), 0.999_999)
        let directed = layoutDirection == .rightToLeft ? 1 - normalized : normalized
        return min(max(Int(directed * CGFloat(optionCount)), 0), optionCount - 1)
    }

    /// Preserves the pointer's grab offset when pressing inside the currently selected option
    /// so the lens lifts in place without jumping; returns zero when pressing another option.
    public static func grabOffset(startX: CGFloat, selectedFrame: CGRect) -> CGFloat {
        guard startX >= selectedFrame.minX, startX <= selectedFrame.maxX else { return 0 }
        return startX - selectedFrame.midX
    }

    /// Asymptotic rubber-band damping bounded strictly within `(-limit, +limit)`.
    public static func rubberBand(_ delta: CGFloat, limit: CGFloat) -> CGFloat {
        guard limit > 0, delta != 0 else { return 0 }
        let damped = limit * (1 - exp(-abs(delta) / (limit * 2.5)))
        return delta >= 0 ? damped : -damped
    }

    /// Computes continuous lens center and linearly interpolated width across variable-width
    /// segments, with elastic rubber-band resistance beyond the leading and trailing edges.
    public static func interpolatedLens(
        forCenterX desiredCenterX: CGFloat,
        frames: [CGRect],
        rubberBandLimit: CGFloat = 8
    ) -> LensLayout? {
        guard !frames.isEmpty else { return nil }
        let visualFrames = frames.sorted { $0.midX < $1.midX }
        guard visualFrames.count > 1 else {
            let only = visualFrames[0]
            return LensLayout(
                centerX: only.midX + rubberBand(desiredCenterX - only.midX, limit: rubberBandLimit),
                width: only.width
            )
        }
        let first = visualFrames[0]
        if desiredCenterX <= first.midX {
            return LensLayout(
                centerX: first.midX + rubberBand(desiredCenterX - first.midX, limit: rubberBandLimit),
                width: first.width
            )
        }
        let last = visualFrames[visualFrames.count - 1]
        if desiredCenterX >= last.midX {
            return LensLayout(
                centerX: last.midX + rubberBand(desiredCenterX - last.midX, limit: rubberBandLimit),
                width: last.width
            )
        }
        for index in 0..<(visualFrames.count - 1) {
            let left = visualFrames[index]
            let right = visualFrames[index + 1]
            if desiredCenterX >= left.midX, desiredCenterX <= right.midX {
                let span = right.midX - left.midX
                let t = span > 0 ? min(max((desiredCenterX - left.midX) / span, 0), 1) : 0
                return LensLayout(
                    centerX: desiredCenterX,
                    width: left.width + (right.width - left.width) * t
                )
            }
        }
        return LensLayout(centerX: last.midX, width: last.width)
    }

    /// Area-preserving subtle horizontal stretch while dragging quickly.
    public static func velocityStretch(
        deltaX: CGFloat,
        reduceMotion: Bool,
        maxStretch: CGFloat = 0.06
    ) -> CGSize {
        guard !reduceMotion, maxStretch > 0 else { return CGSize(width: 1, height: 1) }
        let magnitude = abs(deltaX)
        guard magnitude > 0 else { return CGSize(width: 1, height: 1) }
        let amount = maxStretch * min(magnitude / 24, 1)
        let scaleX = 1 + amount
        return CGSize(width: scaleX, height: 1 / sqrt(scaleX))
    }
}

/// Compiled Metal shader loader and optical bevel parameters for the chromatic Liquid Glass lens.
public enum DraggableGlassLensShader {
    public struct OpticalParameters: Equatable, Sendable {
        public let radius: CGFloat
        public let depth: CGFloat
        public let bend: CGFloat
        public let split: CGFloat
        public let zoom: CGFloat

        public init(radius: CGFloat, depth: CGFloat, bend: CGFloat, split: CGFloat, zoom: CGFloat) {
            self.radius = radius
            self.depth = depth
            self.bend = bend
            self.split = split
            self.zoom = zoom
        }
    }

    static let library: ShaderLibrary? = {
        guard let url = Bundle.module.url(forResource: "DraggableGlassLens", withExtension: "metallib") else {
            return nil
        }
        return ShaderLibrary(url: url)
    }()

    public static var isAvailable: Bool {
        library != nil
    }

    /// Computes optical refraction parameters scaled to the lens geometry and animated lift progress.
    public static func parameters(
        for size: CGSize,
        cornerRadius: CGFloat?,
        lift: CGFloat
    ) -> OpticalParameters {
        let clampedLift = min(max(lift, 0), 1)
        let minor = max(1, min(size.width, size.height))
        let radius = min(cornerRadius ?? (minor * 0.5), minor * 0.5)
        let depth = min(minor * 0.30, 18)
        let bend = depth * 0.85 * clampedLift
        // Split matches Glisse's optical dispersion strength (0.2 * dispersion) scaled cleanly to the bevel.
        let split: CGFloat = 0.72 * clampedLift
        let zoom: CGFloat = 1 + (minor > 64 ? 0.03 : 0.06) * clampedLift
        return OpticalParameters(radius: radius, depth: depth, bend: bend, split: split, zoom: zoom)
    }

    static func maximumSampleOffset(
        for size: CGSize,
        cornerRadius: CGFloat?,
        lift: CGFloat
    ) -> CGSize {
        let params = parameters(for: size, cornerRadius: cornerRadius, lift: lift)
        let refractionOffset = params.bend * (1 + params.split)
        return CGSize(
            width: size.width * 0.5 * (1 - 1 / params.zoom) + refractionOffset,
            height: size.height * 0.5 * (1 - 1 / params.zoom) + refractionOffset
        )
    }

    /// Keeps a floor around the composited shader canvas while the lens fades out so the lifted
    /// pill rim and shadow never clip against a shrinking `sampleOffset` border.
    public static func canvasPadding(
        forSampleOffset sampleOffset: CGSize,
        minHorizontal: CGFloat,
        minVertical: CGFloat,
        isEnabled: Bool
    ) -> CGSize {
        guard isEnabled else { return .zero }
        return CGSize(
            width: max(sampleOffset.width, minHorizontal),
            height: max(sampleOffset.height, minVertical)
        )
    }

    static func shader(
        lensRect: CGRect,
        cornerRadius: CGFloat?,
        lift: CGFloat,
        darkMode: Bool,
        preservesTransparency: Bool
    ) -> Shader? {
        guard let library else { return nil }
        let clampedLift = min(max(lift, 0), 1)
        let params = parameters(for: lensRect.size, cornerRadius: cornerRadius, lift: clampedLift)
        return library.draggableGlassLens(
            .float4(Float(lensRect.midX), Float(lensRect.midY), Float(lensRect.width), Float(lensRect.height)),
            .float(Float(params.radius)),
            .float(Float(params.depth)),
            .float(Float(params.bend)),
            .float(Float(params.split)),
            .float(Float(params.zoom)),
            .float(darkMode ? 1 : 0),
            .float(preservesTransparency ? 1 : 0),
            .float(Float(clampedLift))
        )
    }
}

private struct ChromaticGlassLensEffect: AnimatableModifier {
    var centerX: CGFloat
    var centerY: CGFloat
    var width: CGFloat
    var height: CGFloat
    var lift: CGFloat
    let cornerRadius: CGFloat?
    let darkMode: Bool
    let preservesTransparency: Bool
    let isActive: Bool
    let minHorizontalPadding: CGFloat
    let minVerticalPadding: CGFloat

    nonisolated var animatableData: AnimatablePair<AnimatablePair<CGFloat, CGFloat>, AnimatablePair<CGFloat, AnimatablePair<CGFloat, CGFloat>>> {
        get {
            AnimatablePair(
                AnimatablePair(centerX, centerY),
                AnimatablePair(width, AnimatablePair(height, lift))
            )
        }
        set {
            centerX = newValue.first.first
            centerY = newValue.first.second
            width = newValue.second.first
            height = newValue.second.second.first
            lift = newValue.second.second.second
        }
    }

    func body(content: Content) -> some View {
        let enabled = isActive && lift > 0.005 && width > 1 && height > 1
        let sampleOffset = DraggableGlassLensShader.maximumSampleOffset(
            for: CGSize(width: width, height: height),
            cornerRadius: cornerRadius,
            lift: lift
        )
        let canvasPadding = DraggableGlassLensShader.canvasPadding(
            forSampleOffset: sampleOffset,
            minHorizontal: minHorizontalPadding,
            minVertical: minVerticalPadding,
            isEnabled: enabled
        )
        let paddedRect = CGRect(
            x: centerX + canvasPadding.width - width / 2,
            y: centerY + canvasPadding.height - height / 2,
            width: width,
            height: height
        )
        if let shader = DraggableGlassLensShader.shader(
            lensRect: paddedRect,
            cornerRadius: cornerRadius,
            lift: lift,
            darkMode: darkMode,
            preservesTransparency: preservesTransparency
        ) {
            content
                .padding(.horizontal, canvasPadding.width)
                .padding(.vertical, canvasPadding.height)
                // Keep preview fills and details in the same source layer for the shader.
                .compositingGroup()
                .layerEffect(shader, maxSampleOffset: sampleOffset, isEnabled: enabled)
                .padding(.horizontal, -canvasPadding.width)
                .padding(.vertical, -canvasPadding.height)
        } else {
            content
        }
    }
}

public enum DraggableGlassTrackStyle: Equatable, Sendable {
    /// Soft neutral capsule track for settings, toolbars, and standalone windows.
    case capsule
    case toolbar
    /// Subtle translucent capsule track for controls rendered on the dark Dynamic Island.
    case island
    /// No outer track; used when options already sit inside a framed card group.
    case none
}

private struct DraggableGlassSegmentFramesKey: PreferenceKey {
    static var defaultValue: [Int: CGRect] { [:] }

    static func reduce(value: inout [Int: CGRect], nextValue: () -> [Int: CGRect]) {
        value.merge(nextValue(), uniquingKeysWith: { _, latest in latest })
    }
}

/// Dock-style interactive selector whose selection thumb lifts into a refractive Liquid Glass
/// lens while pressed or dragged, while also supporting direct clicks and accessibility actions.
public struct DraggableGlassSelector<Option: Hashable, OptionContent: View>: View {
    @Binding private var selection: Option
    private let options: [Option]
    private let selectionID: String
    private let trackStyle: DraggableGlassTrackStyle
    private let cornerRadius: CGFloat?
    private let trackInset: CGFloat
    private let spacing: CGFloat
    private let selectionExtraBounce: CGFloat
    private let fillsWidth: Bool
    private let keepsIntrinsicWidth: Bool
    private let usesGlassSelection: Bool
    private let usesLiquidGlass: Bool
    private let glowColor: Color?
    private let accessibilityLabel: (Option) -> String
    private let optionAccessibilityIdentifier: ((Option) -> String)?
    private let optionIsEnabled: (Option) -> Bool
    private let optionHelp: ((Option) -> String)?
    private let chromaticLensBounds: ((CGRect) -> CGRect)?
    private let onDragSelectionChange: (() -> Void)?
    private let optionContent: (Option, Bool) -> OptionContent

    private static var lensHorizontalExpansion: CGFloat { 16 }
    private static var lensVerticalExpansion: CGFloat { 10 }
    private static var frostedDragHorizontalExpansion: CGFloat { 6 }
    private static var frostedDragVerticalExpansion: CGFloat { 4 }

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.isEnabled) private var isEnabled

    @State private var segmentFrames: [Int: CGRect] = [:]
    @State private var containerWidth: CGFloat = 0
    @State private var isPressing = false
    @State private var hasDragged = false
    @State private var dragCenterX: CGFloat?
    @State private var grabOffset: CGFloat?
    @State private var dragHighlightedIndex: Int?
    @State private var previousDragX: CGFloat?
    @State private var stretch = CGSize(width: 1, height: 1)

    public init(
        selection: Binding<Option>,
        options: [Option],
        selectionID: String,
        trackStyle: DraggableGlassTrackStyle = .capsule,
        cornerRadius: CGFloat? = nil,
        trackInset: CGFloat = 3,
        spacing: CGFloat = 2,
        selectionExtraBounce: CGFloat = 0.08,
        fillsWidth: Bool = false,
        keepsIntrinsicWidth: Bool = true,
        usesGlassSelection: Bool = true,
        usesLiquidGlass: Bool = true,
        glowColor: Color? = nil,
        chromaticLensBounds: ((CGRect) -> CGRect)? = nil,
        accessibilityLabel: @escaping (Option) -> String,
        optionAccessibilityIdentifier: ((Option) -> String)? = nil,
        optionIsEnabled: @escaping (Option) -> Bool = { _ in true },
        optionHelp: ((Option) -> String)? = nil,
        onDragSelectionChange: (() -> Void)? = nil,
        @ViewBuilder content: @escaping (_ option: Option, _ isActive: Bool) -> OptionContent
    ) {
        _selection = selection
        self.options = options
        self.selectionID = selectionID
        self.trackStyle = trackStyle
        self.cornerRadius = cornerRadius
        self.trackInset = trackInset
        self.spacing = spacing
        self.selectionExtraBounce = selectionExtraBounce
        self.fillsWidth = fillsWidth
        self.keepsIntrinsicWidth = keepsIntrinsicWidth
        self.usesGlassSelection = usesGlassSelection
        self.usesLiquidGlass = usesLiquidGlass
        self.glowColor = glowColor
        self.chromaticLensBounds = chromaticLensBounds
        self.accessibilityLabel = accessibilityLabel
        self.optionAccessibilityIdentifier = optionAccessibilityIdentifier
        self.optionIsEnabled = optionIsEnabled
        self.optionHelp = optionHelp
        self.onDragSelectionChange = onDragSelectionChange
        optionContent = content
    }

    private var coordinateSpaceName: String {
        "draggable-glass-selector-\(selectionID)"
    }

    private var orderedFrames: [CGRect] {
        guard segmentFrames.count >= options.count else { return [] }
        var result: [CGRect] = []
        result.reserveCapacity(options.count)
        for index in options.indices {
            guard let frame = segmentFrames[index] else { return [] }
            result.append(frame)
        }
        return result
    }

    private var selectedIndex: Int {
        options.firstIndex(of: selection) ?? 0
    }

    private var activeIndex: Int {
        if isPressing, let dragHighlightedIndex, options.indices.contains(dragHighlightedIndex) {
            return dragHighlightedIndex
        }
        return selectedIndex
    }

    private var activeFrame: CGRect? {
        let frames = orderedFrames
        guard frames.indices.contains(activeIndex) else { return nil }
        return frames[activeIndex]
    }

    private var usesChromaticLens: Bool {
        usesGlassSelection && usesLiquidGlass && !reduceTransparency && DraggableGlassLensShader.isAvailable
    }

    private func draggedThumbFrame(
        horizontalExpansion: CGFloat,
        verticalExpansion: CGFloat,
        boundsTransform: ((CGRect) -> CGRect)? = nil
    ) -> CGRect? {
        let frames = orderedFrames
        guard !frames.isEmpty else { return nil }
        let baseFrame = frames.indices.contains(activeIndex) ? frames[activeIndex] : frames[0]
        let bounds = boundsTransform?(baseFrame) ?? baseFrame
        let desiredCenter = dragCenterX ?? baseFrame.midX
        guard let interpolated = DraggableGlassSelectionGeometry.interpolatedLens(
            forCenterX: desiredCenter,
            frames: frames
        ) else {
            return nil
        }
        let widthScale = baseFrame.width > 0 ? bounds.width / baseFrame.width : 1
        let width = (interpolated.width * widthScale + horizontalExpansion) * stretch.width
        let height = (bounds.height + verticalExpansion) * stretch.height
        return CGRect(
            x: interpolated.centerX + bounds.midX - baseFrame.midX - width / 2,
            y: bounds.midY - height / 2,
            width: width,
            height: height
        )
    }

    public static func resolvedChromaticTarget(
        isLensActive: Bool,
        draggedFrame: CGRect?,
        restingFrame: CGRect?
    ) -> CGRect {
        if isLensActive {
            return draggedFrame ?? restingFrame ?? .zero
        }
        return restingFrame ?? .zero
    }

    public var body: some View {
        let chromaticLensActive = isPressing && usesChromaticLens
        let restingChromaticFrame = activeFrame.map { chromaticLensBounds?($0) ?? $0 }
        let chromaticTarget = Self.resolvedChromaticTarget(
            isLensActive: chromaticLensActive,
            draggedFrame: draggedThumbFrame(
                horizontalExpansion: Self.lensHorizontalExpansion,
                verticalExpansion: Self.lensVerticalExpansion,
                boundsTransform: chromaticLensBounds
            ),
            restingFrame: restingChromaticFrame
        )
        let isFrostedDrag = isPressing && !usesChromaticLens
        let isToolbarLens = chromaticLensActive && trackStyle == .toolbar
        let backgroundThumbFrame: CGRect? = if isToolbarLens {
            chromaticTarget
        } else if isFrostedDrag {
            draggedThumbFrame(
                horizontalExpansion: Self.frostedDragHorizontalExpansion,
                verticalExpansion: Self.frostedDragVerticalExpansion
            )
        } else {
            activeFrame
        }
        let baseContent = HStack(spacing: spacing) {
            ForEach(Array(options.enumerated()), id: \.offset) { index, option in
                optionButton(option, index: index)
            }
        }
        .padding(trackInset)
        .background {
            // Mirror the track inside the lens shader layer only while the chromatic lens is active,
            // so the curved bevel refracts track borders without isolating resting native Liquid Glass.
            trackBackground
                .opacity(chromaticLensActive ? 1 : 0)
        }
        .modifier(
            ChromaticGlassLensEffect(
                centerX: chromaticTarget.midX,
                centerY: chromaticTarget.midY,
                width: chromaticTarget.width,
                height: chromaticTarget.height,
                lift: chromaticLensActive ? 1 : 0,
                cornerRadius: cornerRadius.map { $0 + 3 },
                darkMode: colorScheme == .dark,
                preservesTransparency: trackStyle == .toolbar,
                isActive: usesChromaticLens,
                minHorizontalPadding: Self.lensHorizontalExpansion * 0.5 + 12,
                minVerticalPadding: Self.lensVerticalExpansion * 0.5 + 14
            )
        )
        .animation(
            reduceMotion ? nil : .interactiveSpring(response: 0.18, dampingFraction: 0.84),
            value: chromaticTarget
        )
        .animation(
            reduceMotion ? nil : .spring(response: 0.24, dampingFraction: 1.0),
            value: chromaticLensActive
        )
        .background {
            if let thumb = backgroundThumbFrame {
                restingThumb(height: thumb.height, isRaised: isFrostedDrag && trackStyle != .toolbar)
                    .frame(width: thumb.width, height: thumb.height)
                    .position(x: thumb.midX, y: thumb.midY)
                    .opacity(chromaticLensActive && !isToolbarLens ? 0 : 1)
                    .animation(
                        reduceMotion
                            ? nil
                            : (isFrostedDrag || isToolbarLens
                                ? .interactiveSpring(response: 0.18, dampingFraction: 0.84)
                                : (isPressing ? nil : .snappy(duration: 0.26, extraBounce: selectionExtraBounce))),
                        value: thumb
                    )
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.10), value: chromaticLensActive)
            }
        }
        .background {
            trackBackground
                .opacity(chromaticLensActive ? 0 : 1)
        }
        .background {
            GeometryReader { proxy in
                Color.clear
                    .onAppear { containerWidth = proxy.size.width }
                    .onChange(of: proxy.size.width) { _, width in containerWidth = width }
            }
        }
        .onPreferenceChange(DraggableGlassSegmentFramesKey.self) { updated in
            if segmentFrames != updated {
                segmentFrames = updated
            }
        }
        .contentShape(Rectangle())
        .highPriorityGesture(
            DragGesture(minimumDistance: 0, coordinateSpace: .named(coordinateSpaceName))
                .onChanged(handleDragChanged)
                .onEnded(handleDragEnded),
            including: isEnabled ? .all : .subviews
        )
        .coordinateSpace(name: coordinateSpaceName)
        .zIndex(isPressing ? 10 : 0)
        .accessibilityIdentifier(selectionID)
        .onChange(of: isEnabled) { _, enabled in
            if !enabled { resetDragState() }
        }
        .onDisappear {
            resetDragState()
        }

        if fillsWidth {
            baseContent.frame(maxWidth: .infinity)
        } else if keepsIntrinsicWidth {
            baseContent.keepsIntrinsicWidth()
        } else {
            baseContent
        }
    }

    private func optionButton(_ option: Option, index: Int) -> some View {
        let isSelected = selection == option
        let isActive = activeIndex == index
        let isFrostedPress = isPressing && !usesChromaticLens && isActive
        let button = Button {
            select(option)
        } label: {
            optionContent(option, isActive)
                .scaleEffect(!reduceMotion && isFrostedPress ? 1.02 : 1)
                .animation(reduceMotion ? nil : .snappy(duration: 0.18), value: isFrostedPress)
                .frame(maxWidth: fillsWidth ? .infinity : nil)
                .contentShape(Rectangle())
                .background {
                    GeometryReader { proxy in
                        Color.clear.preference(
                            key: DraggableGlassSegmentFramesKey.self,
                            value: [index: proxy.frame(in: .named(coordinateSpaceName))]
                        )
                    }
                }
        }
        .buttonStyle(.plain)
        .disabled(!optionIsEnabled(option))
        .accessibilityLabel(accessibilityLabel(option))
        .accessibilityIdentifier(optionAccessibilityIdentifier?(option) ?? "")
        .accessibilityAddTraits(isSelected ? .isSelected : [])

        return Group {
            if let helpText = optionHelp?(option) {
                button.help(helpText)
            } else {
                button
            }
        }
    }

    @ViewBuilder
    private var trackBackground: some View {
        let dark = colorScheme == .dark
        switch trackStyle {
        case .toolbar:
            Capsule().strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.5)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        case .capsule:
            ZStack {
                Capsule().fill(Color.primary.opacity(dark ? 0.09 : 0.055))
                Capsule().strokeBorder(Color.primary.opacity(dark ? 0.09 : 0.06), lineWidth: 0.5)
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        case .island:
            Capsule()
                .fill(Color.primary.opacity(0.10))
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        case .none:
            EmptyView()
        }
    }

    private func thumbShape(height: CGFloat) -> RoundedRectangle {
        let radius = cornerRadius ?? (height / 2)
        return RoundedRectangle(cornerRadius: radius, style: .continuous)
    }

    @ViewBuilder
    private func restingThumb(height: CGFloat, isRaised: Bool) -> some View {
        let shape = thumbShape(height: height)
        let dark = colorScheme == .dark
        if usesGlassSelection {
            ZStack {
                if reduceTransparency {
                    shape.fill(Color(nsColor: .controlBackgroundColor))
                    if isRaised {
                        shape.strokeBorder(Color.accentColor.opacity(0.65), lineWidth: 1.25)
                    }
                } else if usesLiquidGlass, #available(macOS 26.0, *) {
                    Color.clear.glassEffect((trackStyle == .toolbar ? Glass.clear : .regular).interactive(!reduceMotion), in: shape)
                } else {
                    // Frosted mode matches `SettingsSelectionGlass` / `ControlGlassBackground` matte fill.
                    shape.fill(
                        isRaised
                            ? Color.primary.opacity(dark ? 0.16 : 0.13)
                            : Color.primary.opacity(0.10)
                    )
                    shape.strokeBorder(
                        LinearGradient(
                            stops: [
                                .init(color: .white.opacity(dark ? 0.22 : 0.65), location: 0),
                                .init(color: .primary.opacity(dark ? 0.08 : 0.06), location: 1),
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: isRaised ? 0.9 : 0.5
                    )
                }
                if let glowColor {
                    RadialGradient(
                        colors: [
                            glowColor.opacity(dark ? 0.28 : 0.20),
                            glowColor.opacity(dark ? 0.10 : 0.06),
                            .clear,
                        ],
                        center: UnitPoint(x: 0.18, y: 0.5),
                        startRadius: 2,
                        endRadius: 84
                    )
                    .clipShape(shape)
                } else if usesLiquidGlass {
                    shape.fill(Color.white.opacity(dark ? 0.08 : 0))
                }
            }
            .clipShape(shape)
            .shadow(
                color: trackStyle == .toolbar ? .clear : .black.opacity(dark ? (isRaised ? 0.26 : 0.16) : (isRaised ? 0.10 : 0.05)),
                radius: isRaised ? 7 : 3.5,
                y: isRaised ? 3 : 1.5
            )
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        } else {
            shape
                .fill(Color.white.opacity(isRaised ? 0.22 : 0.16))
                .overlay {
                    if isRaised {
                        shape.strokeBorder(.white.opacity(0.28), lineWidth: 0.75)
                    }
                }
                .shadow(color: .black.opacity(isRaised ? 0.24 : 0.14), radius: isRaised ? 6 : 2, y: isRaised ? 2.5 : 1)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }

    private func handleDragChanged(_ value: DragGesture.Value) {
        guard isEnabled, !options.isEmpty else { return }
        let frames = orderedFrames
        let locationX = value.location.x

        if !isPressing {
            let pressedIndex = resolvedOptionIndex(forLocationX: value.startLocation.x, frames: frames)
            let initialGrab: CGFloat
            if let pressedIndex, frames.indices.contains(pressedIndex) {
                initialGrab = DraggableGlassSelectionGeometry.grabOffset(
                    startX: value.startLocation.x,
                    selectedFrame: frames[pressedIndex]
                )
            } else {
                initialGrab = 0
            }
            grabOffset = initialGrab
            previousDragX = locationX
            hasDragged = false
            dragCenterX = nil
            dragHighlightedIndex = pressedIndex
            if reduceMotion {
                isPressing = true
            } else {
                withAnimation(.spring(response: 0.26, dampingFraction: 0.74)) {
                    isPressing = true
                }
            }
        }

        if !hasDragged, abs(value.translation.width) >= 3 {
            hasDragged = true
        }

        if hasDragged {
            let offset = grabOffset ?? 0
            let centerX = locationX - offset
            dragCenterX = centerX

            let deltaX = locationX - (previousDragX ?? locationX)
            previousDragX = locationX
            stretch = DraggableGlassSelectionGeometry.velocityStretch(
                deltaX: deltaX,
                reduceMotion: reduceMotion
            )

            dragHighlightedIndex = resolvedOptionIndex(forLocationX: centerX, frames: frames)
        } else {
            previousDragX = locationX
            dragHighlightedIndex = resolvedOptionIndex(forLocationX: locationX, frames: frames)
        }
    }

    private func handleDragEnded(_ value: DragGesture.Value) {
        guard isEnabled, !options.isEmpty else {
            resetDragState()
            return
        }
        let frames = orderedFrames
        let targetX = hasDragged ? value.location.x - (grabOffset ?? 0) : value.location.x
        let target = resolvedOptionIndex(forLocationX: targetX, frames: frames)
        let feedback = hasDragged ? onDragSelectionChange : nil
        if let target, options.indices.contains(target) {
            select(options[target], feedback: feedback)
        }
        resetDragState()
    }

    private func resolvedOptionIndex(forLocationX x: CGFloat, frames: [CGRect]) -> Int? {
        if !frames.isEmpty {
            guard let index = DraggableGlassSelectionGeometry.targetIndex(forLocationX: x, frames: frames),
                  options.indices.contains(index), optionIsEnabled(options[index]) else { return nil }
            return index
        }
        let innerWidth = max(0, containerWidth - trackInset * 2)
        guard let index = DraggableGlassSelectionGeometry.fallbackIndex(
            forLocationX: x - trackInset,
            totalWidth: innerWidth,
            optionCount: options.count,
            layoutDirection: layoutDirection
        ), options.indices.contains(index), optionIsEnabled(options[index]) else { return nil }
        return index
    }

    private func resetDragState() {
        let clear = {
            isPressing = false
            hasDragged = false
            dragCenterX = nil
            grabOffset = nil
            dragHighlightedIndex = nil
            previousDragX = nil
            stretch = CGSize(width: 1, height: 1)
        }
        if reduceMotion {
            clear()
        } else {
            withAnimation(.spring(response: 0.28, dampingFraction: 0.78)) {
                clear()
            }
        }
    }

    private func select(_ option: Option, feedback: (() -> Void)? = nil) {
        guard isEnabled else { return }
        withAnimation(reduceMotion ? nil : .snappy(duration: 0.26, extraBounce: 0.08)) {
            Self.commit(option, to: $selection, feedback: feedback)
        }
    }

    static func commit(_ option: Option, to selection: Binding<Option>, feedback: (() -> Void)?) {
        guard selection.wrappedValue != option else { return }
        selection.wrappedValue = option
        if selection.wrappedValue == option { feedback?() }
    }
}

/// Compact text segmented picker backed by `DraggableGlassSelector`, shared with `KeyboardKit`.
/// Each option sizes tightly to its content with no extra blank padding.
public struct DraggableGlassSegmentedPicker<Option: Hashable>: View {
    @Binding private var selection: Option
    private let options: [Option]
    private let title: (Option) -> String
    private let selectionID: String
    private let keepsIntrinsicWidth: Bool

    public init(
        selection: Binding<Option>,
        options: [Option],
        title: @escaping (Option) -> String,
        selectionID: String,
        keepsIntrinsicWidth: Bool = true
    ) {
        _selection = selection
        self.options = options
        self.title = title
        self.selectionID = selectionID
        self.keepsIntrinsicWidth = keepsIntrinsicWidth
    }

    public var body: some View {
        DraggableGlassSelector(
            selection: $selection,
            options: options,
            selectionID: selectionID,
            keepsIntrinsicWidth: keepsIntrinsicWidth,
            accessibilityLabel: title
        ) { option, isActive in
            Text(title(option))
                .fitsSingleLine()
                .font(.system(size: 11, weight: isActive ? .semibold : .medium))
                .foregroundStyle(isActive ? Color.primary : Color.secondary)
                .padding(.horizontal, 11)
                .frame(minHeight: 22)
        }
    }
}
