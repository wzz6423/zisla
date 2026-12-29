import AppKit
import SwiftUI
import ZislaCore
import ZislaKit

struct ApplicationVolumeMixerModuleView: View {
    @ObservedObject var service: ApplicationVolumeMixerService
    var controls: SystemAVControls
    @ObservedObject var settingsStore: FeatureSettingsStore
    @Environment(\.islandControlStyle) private var controlStyle
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var showsEmptyApplicationState: Bool {
        settingsStore.settings.applicationVolumeMixingEnabled && (!service.isSupported || service.applications.isEmpty)
    }

    var body: some View {
        GeometryReader { proxy in
            ScrollView {
                ApplicationVolumeContentLayout(
                    minHeight: max(0, proxy.size.height - 24),
                    spacing: 12,
                    fillsLastSubview: showsEmptyApplicationState
                ) {
                    SystemAVControlsView(service: controls, settings: settingsStore.settings.systemAVControls)
                    if settingsStore.settings.applicationVolumeMixingEnabled {
                        AppLocalizedText("应用音量")
                            .font(.system(size: 12, weight: .semibold))
                        if service.isSupported, let errorMessage = service.errorMessage {
                            errorBanner(errorMessage)
                        }
                        if !service.isSupported {
                            EmptyState(
                                symbol: "speaker.slash",
                                title: AppLocalization.text("应用音量混音器"),
                                detail: AppLocalization.text("应用音量需要 macOS 14.4 或更高版本")
                            )
                        } else if service.applications.isEmpty {
                            EmptyState(
                                symbol: "speaker.wave.2",
                                title: AppLocalization.text("暂无正在播放声音的应用"),
                                detail: AppLocalization.text("播放音乐或视频后，应用会显示在这里。")
                            )
                        } else {
                            LazyVStack(alignment: .leading, spacing: 12) {
                                ForEach(service.applications) { application in
                                    applicationRow(application)
                                        .transition(reduceMotion ? .identity : .opacity.combined(with: .offset(y: -4)))
                                }
                            }
                            .animation(reduceMotion ? nil : ZislaMotion.selection, value: service.applications.map(\.id))
                        }
                    }
                }
                .padding(12)
            }
            .thinScrollChrome(softensEdges: true)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    private func errorBanner(_ errorMessage: String) -> some View {
        HStack(spacing: 12) {
            Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                .font(.system(size: 11))
                .foregroundStyle(Color.zislaWarning)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(10)
        .background(Color.fillCard, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Color.strokeCard, lineWidth: 1)
        }
    }

    private func applicationRow(_ application: ApplicationVolumeApplication) -> some View {
        HStack(spacing: 8) {
            Group {
                if let data = application.iconData, let image = NSImage(data: data) {
                    Image(nsImage: image)
                        .resizable()
                        .scaledToFit()
                } else {
                    Image(systemName: "app.fill")
                        .resizable()
                        .scaledToFit()
                        .foregroundStyle(.secondary)
                        .padding(3)
                }
            }
            .frame(width: 32, height: 32)
            .accessibilityHidden(true)
            Text(application.name)
                .font(.system(size: 12, weight: .medium))
                .lineLimit(1)
                .frame(width: 88, alignment: .leading)
                .help(application.name)
            if let statusKey = Self.controlStatus(for: application, errorMessage: service.errorMessage) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 11))
                    .foregroundStyle(Color.zislaWarning)
                    .help(AppLocalization.text(statusKey))
                    .accessibilityLabel(AppLocalization.text(statusKey))
            }
            if controlStyle == .skeuomorphic {
                MechanicalFaderSlider(
                    title: AppLocalization.text("%@ 的音量", application.name),
                    value: application.volume,
                    isEnabled: true,
                    isMuted: application.isMuted,
                    accentColor: .zislaInfo
                ) {
                    service.setVolume($0, for: application.id)
                }
                .frame(minWidth: 50)
            } else {
                Slider(
                    value: Binding(
                        get: { application.volume },
                        set: { service.setVolume($0, for: application.id) }
                    ),
                    in: 0...1,
                    step: 0.01
                )
                .accessibilityLabel(AppLocalization.text("%@ 的音量", application.name))
                .accessibilityValue(application.volume.formatted(.percent.precision(.fractionLength(0))))
                .frame(minWidth: 50)
            }

            Text(application.volume, format: .percent.precision(.fractionLength(0)))
                .font(.system(size: 12, weight: .semibold, design: .monospaced))
                .foregroundStyle(application.isMuted ? .secondary : .primary)
                .frame(width: 36, alignment: .trailing)
                .modifier(IslandReadingMotion(value: (application.volume * 100).rounded()))
                .accessibilityHidden(true)

            if controlStyle == .skeuomorphic {
                MechanicalMuteButton(
                    isMuted: application.isMuted,
                    mutedSymbol: "speaker.slash.fill",
                    unmutedSymbol: "speaker.wave.2.fill",
                    isEnabled: true,
                    size: CGSize(width: 34, height: 28),
                    helpText: AppLocalization.text(application.isMuted ? "取消静音" : "静音"),
                    accessibilityLabelText: AppLocalization.text(
                        application.isMuted ? "取消 %@ 的静音" : "将 %@ 静音",
                        application.name
                    )
                ) {
                    service.toggleMute(for: application.id)
                }
            } else {
                Button {
                    service.toggleMute(for: application.id)
                } label: {
                    Image(systemName: application.isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                        .font(.system(size: 13))
                        .foregroundStyle(application.isMuted ? Color.zislaWarning : .primary)
                        .frame(width: 32, height: 32)
                }
                .buttonStyle(IslandPlainButtonStyle(addsSurface: true))
                .help(AppLocalization.text(application.isMuted ? "取消静音" : "静音"))
                .accessibilityLabel(AppLocalization.text(
                    application.isMuted ? "取消 %@ 的静音" : "将 %@ 静音", application.name
                ))
            }
        }
        .padding(12)
        .background(Color.fillCard, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.strokeCard, lineWidth: 1)
        }
    }

    static func controlStatus(for application: ApplicationVolumeApplication, errorMessage: String?) -> String? {
        guard errorMessage != nil, !application.isControlled,
              application.isMuted || application.volume != 1 else { return nil }
        return "音量调整未生效"
    }
}

struct ApplicationVolumeContentLayout: Layout {
    let minHeight: CGFloat
    var spacing: CGFloat = 12
    let fillsLastSubview: Bool

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.replacingUnspecifiedDimensions().width
        guard !subviews.isEmpty else { return CGSize(width: width, height: max(0, minHeight)) }
        let naturalHeight = subviews.reduce(CGFloat.zero) { total, subview in
            total + subview.sizeThatFits(ProposedViewSize(width: width, height: nil)).height
        } + CGFloat(max(0, subviews.count - 1)) * spacing
        return CGSize(width: width, height: max(naturalHeight, minHeight))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard !subviews.isEmpty else { return }
        var y = bounds.minY
        let lastIndex = subviews.count - 1
        for index in 0..<subviews.count {
            let subview = subviews[index]
            let naturalHeight = subview.sizeThatFits(ProposedViewSize(width: bounds.width, height: nil)).height
            let height = index == lastIndex && fillsLastSubview
                ? max(naturalHeight, bounds.maxY - y)
                : naturalHeight
            subview.place(
                at: CGPoint(x: bounds.minX, y: y),
                anchor: .topLeading,
                proposal: ProposedViewSize(width: bounds.width, height: height)
            )
            y += height + spacing
        }
    }
}

struct MixerControlGrid: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.replacingUnspecifiedDimensions().width
        let frames = frames(width: width, subviews: subviews)
        return CGSize(width: width, height: frames.last?.maxY ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (index, frame) in frames(width: bounds.width, subviews: subviews).enumerated() {
            subviews[index].place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                                  proposal: ProposedViewSize(frame.size))
        }
    }

    private func frames(width: CGFloat, subviews: Subviews) -> [CGRect] {
        let columns = width >= 276 * 2 + 8 ? 2 : 1
        var frames = [CGRect]()
        var y: CGFloat = 0
        for start in stride(from: 0, to: subviews.count, by: columns) {
            let count = min(columns, subviews.count - start)
            let itemWidth = (width - CGFloat(count - 1) * 8) / CGFloat(count)
            let height = (start..<(start + count)).map {
                subviews[$0].sizeThatFits(ProposedViewSize(width: itemWidth, height: nil)).height
            }.max()!
            for column in 0..<count {
                frames.append(CGRect(x: CGFloat(column) * (itemWidth + 8), y: y, width: itemWidth, height: height))
            }
            y += height + 8
        }
        return frames
    }
}
