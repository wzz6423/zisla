import SwiftUI
import ZislaCore
import ZislaKit

enum SettingsSidebarSelectionStyle {
    static func trailingCornerOffset(radius: CGFloat, opening: CGFloat) -> CGFloat {
        radius - opening * 42
    }

    static func trailingCurveWidth(radius: CGFloat, opening: CGFloat) -> CGFloat {
        radius + opening * 32
    }

    static func restingWidth(viewportWidth: CGFloat, rowWidth: CGFloat, scrollerWidth: CGFloat = 0) -> CGFloat {
        min(max(rowWidth, viewportWidth - 6), viewportWidth - scrollerWidth - 6)
    }

    static func selectionFrame(
        viewportWidth: CGFloat,
        row: CGRect,
        raised: Bool,
        scrollerWidth: CGFloat = 0
    ) -> CGRect {
        CGRect(
            x: 0,
            y: row.minY,
            width: raised ? viewportWidth : restingWidth(
                viewportWidth: viewportWidth,
                rowWidth: row.width,
                scrollerWidth: scrollerWidth
            ),
            height: row.height
        )
    }

    static func neutralTint(colorScheme: ColorScheme) -> Color {
        Color.white.opacity(colorScheme == .dark ? 0.08 : 0)
    }
}

@MainActor
final class SettingsSidebarFocusPulse: ObservableObject {
    @Published private(set) var isRaised = false
    private var lastScrollOffset: CGFloat = 0

    func select(reduceMotion: Bool) {
        let raised = !reduceMotion
        if isRaised != raised { isRaised = raised }
    }

    func observeScrollOffset(_ offset: CGFloat) {
        if abs(offset - lastScrollOffset) > 0.5 { dismiss() }
        lastScrollOffset = offset
    }

    func dismiss() {
        if isRaised { isRaised = false }
    }
}

struct SettingsSelectionGlass<ShapeType: Shape>: View {
    let shape: ShapeType
    var showsShadow = true
    var selected = false
    var glowColor: Color?
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.islandVisualStyle) private var visualStyle
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        let dark = colorScheme == .dark
        ZStack {
            if reduceTransparency {
                shape.fill(Color(nsColor: .controlBackgroundColor))
            } else if visualStyle == .transparent, #available(macOS 26, *) {
                Color.clear.glassEffect(.regular.interactive(!reduceMotion), in: shape)
            } else {
                shape.fill(Color.fillControl)
            }
            if let glowColor {
                RadialGradient(
                    colors: [
                        glowColor.opacity(dark ? 0.28 : 0.20),
                        glowColor.opacity(dark ? 0.10 : 0.06),
                        .clear,
                    ],
                    center: UnitPoint(x: 0.14, y: 0.5),
                    startRadius: 2,
                    endRadius: 88
                )
                .clipShape(shape)
            } else {
                shape.fill(SettingsSidebarSelectionStyle.neutralTint(colorScheme: colorScheme))
            }
        }
        .clipShape(shape)
        .shadow(color: showsShadow ? .black.opacity(colorScheme == .dark ? 0.14 : 0.05) : .clear, radius: 4, y: 2)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

struct SettingsSidebarFocus {
    let groups: [SettingsSectionGroup: [SettingsSection]]
    private let depths: [SettingsSection: CGFloat]

    init(visible: [SettingsSection], selection: SettingsSection?) {
        let groups = Dictionary(grouping: visible, by: \.group)
        self.groups = groups
        let order = SettingsSectionGroup.allCases.flatMap { groups[$0] ?? [] }
        guard let selection, let center = order.firstIndex(of: selection) else {
            depths = [:]
            return
        }
        depths = Dictionary(uniqueKeysWithValues: order.enumerated().map { index, section in
            (section, min(1, CGFloat(abs(index - center)) / 4))
        })
    }

    func depth(of section: SettingsSection) -> CGFloat { depths[section] ?? 0 }
}

struct SettingsSidebarSelection: View {
    let raised: Bool
    var glowColor: Color?

    var body: some View {
        let radius: CGFloat = 9
        let outline = Outline(radius: radius, lift: raised ? 1 : 0)
        SettingsSelectionGlass(shape: outline, showsShadow: false, selected: true, glowColor: glowColor)
            .mask {
                // Fade the glass rim into the detail pane as the trailing corners open.
                LinearGradient(
                    stops: raised
                        ? [
                            .init(color: .white, location: 0),
                            .init(color: .white, location: 0.72),
                            .init(color: .clear, location: 1),
                        ]
                        : [
                            .init(color: .white, location: 0),
                            .init(color: .white, location: 1),
                        ],
                    startPoint: .leading,
                    endPoint: .trailing
                )
            }
    }

    struct Outline: Shape {
        let radius: CGFloat
        var lift: CGFloat
        var animatableData: CGFloat {
            get { lift }
            set { lift = newValue }
        }

        var layoutDirectionBehavior: LayoutDirectionBehavior { .mirrors }

        func path(in rect: CGRect) -> Path {
            // The trailing corners turn inside out as the row joins the detail pane.
            let end = SettingsSidebarSelectionStyle.trailingCornerOffset(radius: radius, opening: lift)
            let curveWidth = min(
                SettingsSidebarSelectionStyle.trailingCurveWidth(radius: radius, opening: lift),
                max(radius, rect.width * 0.36)
            )
            let left = rect.minX, right = rect.maxX, top = rect.minY, bottom = rect.maxY
            return Path { path in
                path.move(to: CGPoint(x: right, y: top + end))
                path.addQuadCurve(to: CGPoint(x: right - curveWidth, y: top), control: CGPoint(x: right, y: top))
                path.addLine(to: CGPoint(x: left + radius, y: top))
                path.addQuadCurve(to: CGPoint(x: left, y: top + radius), control: CGPoint(x: left, y: top))
                path.addLine(to: CGPoint(x: left, y: bottom - radius))
                path.addQuadCurve(to: CGPoint(x: left + radius, y: bottom), control: CGPoint(x: left, y: bottom))
                path.addLine(to: CGPoint(x: right - curveWidth, y: bottom))
                path.addQuadCurve(to: CGPoint(x: right, y: bottom - end), control: CGPoint(x: right, y: bottom))
                if lift == 0 { path.closeSubpath() }
            }
        }
    }
}

struct ToolOperationSidebarList<Item: Identifiable & Equatable>: View {
    let items: [Item]
    let selection: Item
    let title: (Item) -> String
    let symbol: (Item) -> String
    var detail: ((Item) -> String)? = nil
    var anchor: ((Item) -> SettingsSearchAnchor)? = nil
    var isDisabled = false
    var scrollable = false
    var searchTarget: SettingsSearchAnchor? = nil
    let onSelect: (Item) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @StateObject private var focusPulse = SettingsSidebarFocusPulse()
    @Namespace private var selectionNamespace

    private struct SelectionBounds: PreferenceKey {
        static var defaultValue: Anchor<CGRect>? { nil }
        static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
            value = nextValue() ?? value
        }
    }

    var body: some View {
        let raised = focusPulse.isRaised && !reduceMotion
        Group {
            if scrollable {
                SettingsSearchScrollView(target: searchTarget, resetID: "", scrollerStyle: .overlay) {
                    rows(raised: raised)
                        .padding(.bottom, 4)
                        .environment(\.settingsScrollTopRecedeEnabled, true)
                        .padding(.trailing, 6)
                        .background(
                            SidebarDocumentWidth(scrollersHidden: raised) { offset in
                                focusPulse.observeScrollOffset(offset)
                            }
                            .frame(width: 0, height: 0)
                        )
                }
            } else {
                rows(raised: raised)
            }
        }
        .backgroundPreferenceValue(SelectionBounds.self) { anchor in
            if raised, let anchor {
                GeometryReader { geometry in
                    let row = geometry[anchor]
                    SettingsSidebarSelection(raised: raised)
                        .frame(width: geometry.size.width, height: row.height)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .position(x: geometry.size.width / 2, y: row.midY)
                        .animation(ZislaMotion.selection, value: selection)
                        .animation(reduceMotion ? nil : .smooth(duration: raised ? 0.32 : 0.56), value: raised)
                }
                .clipped()
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
        }
        .background(
            ToolOperationFocusDismissMonitor(isActive: raised) {
                focusPulse.dismiss()
            }
        )
    }

    private func rows(raised: Bool) -> some View {
        let selectedIndex = raised ? items.firstIndex(of: selection) : nil
        return VStack(alignment: .leading, spacing: 4) {
            ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                let selected = item == selection
                let depth: CGFloat = selectedIndex.map { min(1, CGFloat(abs(index - $0)) / 4) } ?? 0
                rowButton(item: item, selected: selected, raised: raised, depth: depth)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .animation(reduceMotion ? nil : ZislaMotion.selection, value: selection)
        .animation(reduceMotion ? nil : .smooth(duration: raised ? 0.18 : 0.36), value: raised)
    }

    @ViewBuilder
    private func rowButton(item: Item, selected: Bool, raised: Bool, depth: CGFloat) -> some View {
        let button = Button {
            focusPulse.select(reduceMotion: reduceMotion)
            onSelect(item)
        } label: {
            let label = HStack(spacing: 6) {
                Image(systemName: symbol(item))
                    .skeuomorphicSymbolMotion(symbol(item))
                Text(AppLocalization.text(title(item)))
            }
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(selected ? Color.accentColor : Color.primary)

            Group {
                if scrollable {
                    label.settingsScrollTopRecede(topZone: 56, bottomZone: 64, scaleRange: 0.78...1.16, anchor: .leading)
                } else {
                    label
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(minHeight: 36)
            .padding(.horizontal, 10)
            .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .background {
                if selected && !raised {
                    SettingsSelectionGlass(shape: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .matchedGeometryEffect(id: "tool-operation-selection", in: selectionNamespace)
                }
            }
            .skeuomorphicHoverGroup()
        }
        .buttonStyle(PressableStyle(hoverScale: 1.018, pressedScale: 0.965))
        .disabled(isDisabled)
        .blur(radius: depth * 2.9)
        .opacity(1 - depth * 0.46)

        let base = Group {
            if scrollable {
                button
            } else {
                button.settingsScrollTopRecede(topZone: 56, bottomZone: 64)
            }
        }
        .anchorPreference(key: SelectionBounds.self, value: .bounds) { selected ? $0 : nil }
        .accessibilityAddTraits(selected ? .isSelected : [])

        if let anchor = anchor?(item), let detail = detail?(item) {
            base.settingsSearchAnchor(anchor).help(AppLocalization.text(detail))
        } else if let anchor = anchor?(item) {
            base.settingsSearchAnchor(anchor)
        } else if let detail = detail?(item) {
            base.help(AppLocalization.text(detail))
        } else {
            base
        }
    }
}

private struct ToolOperationFocusDismissMonitor: NSViewRepresentable {
    let isActive: Bool
    let onDismiss: () -> Void

    func makeNSView(context: Context) -> MonitorView {
        let view = MonitorView()
        view.onDismiss = onDismiss
        view.isActive = isActive
        return view
    }

    func updateNSView(_ view: MonitorView, context: Context) {
        view.onDismiss = onDismiss
        view.isActive = isActive
    }

    static func dismantleNSView(_ view: MonitorView, coordinator: ()) {
        view.tearDown()
    }

    final class MonitorView: NSView {
        var onDismiss: (() -> Void)?
        var isActive = false {
            didSet {
                if isActive { installMonitorIfNeeded() } else { removeMonitor() }
            }
        }
        private var monitor: Any?

        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if window == nil {
                removeMonitor()
            } else if isActive {
                installMonitorIfNeeded()
            }
        }

        private func installMonitorIfNeeded() {
            guard monitor == nil, window != nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: [.scrollWheel, .leftMouseDown]) { [weak self] event in
                guard let self, self.isActive, let window = self.window, event.window === window else {
                    return event
                }
                switch event.type {
                case .scrollWheel:
                    if abs(event.scrollingDeltaY) > 0.5 || abs(event.scrollingDeltaX) > 0.5 {
                        self.onDismiss?()
                    }
                case .leftMouseDown:
                    // Dismiss focus blur when clicking outside the operation list (e.g. blank area or detail pane).
                    let location = self.convert(event.locationInWindow, from: nil)
                    if !self.bounds.contains(location) {
                        self.onDismiss?()
                    }
                default:
                    break
                }
                return event
            }
        }

        private func removeMonitor() {
            if let monitor {
                NSEvent.removeMonitor(monitor)
                self.monitor = nil
            }
        }

        func tearDown() {
            isActive = false
            onDismiss = nil
            removeMonitor()
        }
    }
}
