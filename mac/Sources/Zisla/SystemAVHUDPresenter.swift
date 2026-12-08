import AppKit
import SwiftUI
import ZislaCore
import ZislaKit

struct SystemAVHUDPlacement: Equatable {
    let frame: CGRect
    let row: CGRect
    let progress: CGRect?
    let notchGap: CGRect?

    init(layout: ScreenOverlayLayout, style: SystemAVHUDStyle, showsLevel: Bool) {
        let anchor = layout.collapsedFrame
        let screen = layout.screenFrame
        let edge = layout.edge
        let expanded = style == .compactExpanded && showsLevel
        var frame = anchor
        if edge.isVertical {
            frame.size.height = min(screen.height, max(78, anchor.height))
            frame.origin.y = min(max(anchor.midY - frame.height / 2, screen.minY), screen.maxY - frame.height)
            let thickness = max(CompactPillStatusPresentation.minimumThickness, anchor.width)
            frame.size.width = min(screen.width, thickness + (expanded ? VoiceRecordingIslandGeometry.transcriptRowHeight : 0))
            if edge == .right { frame.origin.x = anchor.maxX - frame.width }
        } else {
            frame.size.width = min(screen.width, max(112, anchor.width, layout.centerOcclusionWidth + 104))
            frame.origin.x = min(max(anchor.midX - frame.width / 2, screen.minX), screen.maxX - frame.width)
            frame.size.height = max(24, anchor.height) + (expanded ? VoiceRecordingIslandGeometry.transcriptRowHeight : 0)
            if edge == .top { frame.origin.y = anchor.maxY - frame.height }
        }
        self.frame = frame

        let local = CGRect(origin: .zero, size: frame.size)
        if expanded {
            let collapsed = edge.isVertical
                ? CGSize(width: frame.width - VoiceRecordingIslandGeometry.transcriptRowHeight, height: frame.height)
                : CGSize(width: frame.width, height: max(24, anchor.height))
            let geometry = VoiceRecordingIslandGeometry(collapsedSize: collapsed, availableSize: frame.size, edge: edge)
            row = geometry.topRowFrame
            progress = geometry.transcriptRowFrame
            notchGap = nil
        } else {
            row = showsLevel && !edge.isVertical ? CGRect(x: 0, y: 0, width: local.width, height: local.height - 8) : local
            progress = showsLevel ? CGRect(x: 0, y: local.height - 7, width: local.width, height: 4) : nil
            let occlusion = layout.physicalOcclusionFrame?.intersection(frame)
            notchGap = occlusion.flatMap { $0.isEmpty ? nil : $0.offsetBy(dx: -frame.minX, dy: -frame.minY) }
        }
    }

    static func microphoneMarker(layout: ScreenOverlayLayout, collapsedFrame: CGRect) -> CGRect {
        let size = CollapsedIslandBubbles.height
        let gap: CGFloat = 4
        let screen = layout.screenFrame
        if layout.edge.isVertical {
            let below = collapsedFrame.minY - gap - size
            let y = below >= screen.minY ? below : min(collapsedFrame.maxY + gap, screen.maxY - size)
            return CGRect(x: collapsedFrame.midX - size / 2, y: y, width: size, height: size)
        }
        let right = collapsedFrame.maxX + gap
        let x = right + size <= screen.maxX ? right : max(screen.minX, collapsedFrame.minX - gap - size)
        return CGRect(x: x, y: collapsedFrame.midY - size / 2, width: size, height: size)
    }
}

@MainActor
final class SystemAVHUDPresenter {
    private var panel: IslandPanel?
    private var host: NSHostingView<AppLanguageEnvironment<SystemAVHUDView>>?

    func show(
        _ hud: SystemAVHUD?, microphoneMuted: Bool, layout: ScreenOverlayLayout,
        compactFrame: CGRect?, settings: FeatureSettings, languageStore: AppLanguageStore
    ) {
        let frame: CGRect
        let view: SystemAVHUDView
        if let hud {
            let placement = SystemAVHUDPlacement(layout: layout, style: hud.style, showsLevel: hud.value.level != nil)
            frame = placement.frame
            view = SystemAVHUDView(value: hud.value, placement: placement, edge: layout.edge,
                                   layoutStyle: layout.style, settings: settings)
        } else if microphoneMuted {
            frame = SystemAVHUDPlacement.microphoneMarker(layout: layout, collapsedFrame: compactFrame ?? layout.collapsedFrame)
            view = SystemAVHUDView(value: .microphoneMuted(true), placement: nil, edge: layout.edge,
                                   layoutStyle: layout.style, settings: settings)
        } else {
            hide()
            return
        }

        let root = AppLanguageEnvironment(languageStore: languageStore, content: view)
        if let panel, let host {
            host.rootView = root
            if panel.frame != frame { panel.setFrame(frame, display: true) }
            if !panel.isVisible { panel.orderFrontRegardless() }
        } else {
            let host = NSHostingView(rootView: root)
            host.sizingOptions = []
            let panel = IslandPanel(contentView: host, frame: frame)
            panel.avoidsAppActivation = true
            panel.ignoresMouseEvents = true
            panel.level = NSWindow.Level(rawValue: IslandPanel.onTopLevel.rawValue + 1)
            self.host = host
            self.panel = panel
            panel.orderFrontRegardless()
        }
    }

    func hide() {
        panel?.orderOut(nil)
    }
}

struct SystemAVHUDView: View {
    let value: SystemAVHUD.Value
    let placement: SystemAVHUDPlacement?
    let edge: IslandEdge
    let layoutStyle: IslandLayoutStyle
    let settings: FeatureSettings
    @Environment(\.locale) private var locale

    var body: some View {
        if let placement {
            let size = placement.frame.size
            let expanded = placement.progress.map { $0.height > 4 } == true
            IslandSurface(isCollapsed: !expanded, collapsedSize: expanded ? placement.row.size : size,
                          expandedSize: size, visualStyle: settings.islandVisualStyle, notchBackground: settings.islandNotchBackground,
                          usesCompactGlassSurface: expanded, layoutStyle: layoutStyle,
                          collapsedFrame: layoutStyle == .pill
                              ? (expanded ? placement.row : CGRect(origin: .zero, size: size)) : nil, edge: edge) {
                ZStack(alignment: .topLeading) {
                    row
                        .frame(width: placement.row.width, height: placement.row.height)
                        .position(x: placement.row.midX, y: placement.row.midY)
                    if let level = value.level, let progress = placement.progress {
                        meter(level, size: progress.size, gap: placement.notchGap)
                            .position(x: progress.midX, y: progress.midY)
                    }
                }
            }
            .frame(width: size.width, height: size.height)
            .environment(\.layoutDirection, .leftToRight)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(AppLocalization.text(value.label))
            .accessibilityValue(reading)
        } else {
            MicrophoneMuteMarker()
                .background(.black, in: Capsule())
        }
    }

    private var glyph: some View {
        Image(systemName: value.symbol)
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(value == .microphoneMuted(true) ? Color.zislaError : .white)
    }

    private var reading: Text {
        if let level = value.level {
            Text(level, format: .percent.precision(.fractionLength(0)))
        } else {
            Text(AppLocalization.string(value == .capsLock(true) || value == .microphoneMuted(false) ? "已开启" : "已关闭", locale: locale))
        }
    }

    private var row: some View {
        let layout = edge.isVertical ? AnyLayout(VStackLayout(spacing: 2)) : AnyLayout(HStackLayout(spacing: 4))
        return layout {
            glyph
            Spacer(minLength: 0)
            reading
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .lineLimit(1)
                .minimumScaleFactor(0.65)
                .foregroundStyle(.white)
        }
        .padding(edge.isVertical ? .vertical : .horizontal, 10)
    }

    private func meter(_ level: Double, size: CGSize, gap: CGRect?) -> some View {
        Canvas { context, _ in
            let vertical = edge.isVertical && size.height > 4
            let width = vertical ? size.height : size.width
            let inset = vertical || size.height == 4 ? min(8, width / 4) : 12
            let depth: CGFloat = 3
            let leftEnd = gap.map { min(width - inset, max(inset, $0.minX - 3)) } ?? (width - inset)
            let rightStart = gap.map { min(width - inset, max(leftEnd, $0.maxX + 3)) } ?? leftEnd
            let segments = [inset..<leftEnd, rightStart..<(width - inset)]
            let total = segments.reduce(0) { $0 + $1.upperBound - $1.lowerBound }
            var remaining = total * level
            for segment in segments where !segment.isEmpty {
                let length = segment.upperBound - segment.lowerBound
                func path(_ length: CGFloat) -> Path {
                    let rect = vertical
                        ? CGRect(x: (size.width - depth) / 2, y: size.height - segment.lowerBound - length,
                                 width: depth, height: length)
                        : CGRect(x: segment.lowerBound, y: (size.height - depth) / 2, width: length, height: depth)
                    return Path(roundedRect: rect, cornerRadius: depth / 2)
                }
                context.fill(path(length), with: .color(.white.opacity(0.24)))
                let fill = min(remaining, length)
                if fill > 0 { context.fill(path(fill), with: .color(.white)) }
                remaining -= fill
            }
        }
        .frame(width: size.width, height: size.height)
    }
}

struct MicrophoneMuteMarker: View {
    var body: some View {
        Image(systemName: SystemAVHUD.Value.microphoneMuted(true).symbol)
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(Color.zislaError)
            .frame(width: CollapsedIslandBubbles.height, height: CollapsedIslandBubbles.height)
            .accessibilityLabel(AppLocalization.text("麦克风已静音"))
    }
}

extension SystemAVHUD.Value {
    var level: Double? {
        switch self {
        case .outputVolume(let level, let muted): muted ? 0 : level
        case .displayBrightness(let level), .keyboardBacklight(let level): level
        case .microphoneMuted, .capsLock: nil
        }
    }

    var label: String {
        switch self {
        case .outputVolume: "系统输出音量"
        case .displayBrightness: "屏幕亮度"
        case .keyboardBacklight: "键盘背光"
        case .microphoneMuted: "麦克风"
        case .capsLock: "大写锁定"
        }
    }

    var symbol: String {
        switch self {
        case .outputVolume(_, true): "speaker.slash.fill"
        case .outputVolume: "speaker.wave.2.fill"
        case .displayBrightness: "sun.max.fill"
        case .keyboardBacklight: "sun.min.fill"
        case .microphoneMuted(let muted): muted ? "mic.slash.fill" : "mic.fill"
        case .capsLock(let enabled): enabled ? "capslock.fill" : "capslock"
        }
    }
}
