import SwiftUI
import ZislaCore
import ZislaKit

struct ScreenRecordingMediaLibraryView: View {
    @ObservedObject var model: ScreenRecordingStudioModel
    @State var grouping: RecordingMediaGrouping = .none
    @State var timeGranularity: RecordingMediaTimeGranularity = .day
    @Environment(\.locale) private var locale

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(AppLocalization.text("素材库")).font(.headline)
                Spacer()
                Button(action: model.importVideo) { Image(systemName: "plus") }
                    .buttonStyle(SettingsTintedButtonStyle())
                    .help(AppLocalization.text("导入素材"))
                    .accessibilityLabel(AppLocalization.text("导入素材"))
                    .accessibilityIdentifier("screenRecording.importMedia")
                    .disabled(model.isBusy || model.isChoosingFile || model.isRecording || model.exporter.isExporting)
            }
            Picker(AppLocalization.text("分组"), selection: $grouping) {
                ForEach(RecordingMediaGrouping.allCases) { option in
                    Text(AppLocalization.text(option.title)).tag(option)
                }
            }
            .settingsGlassMenuPicker()
            .accessibilityIdentifier("screenRecording.mediaGrouping")
            if grouping == .importedAt || grouping == .capturedAt {
                Picker(AppLocalization.text("时间粒度"), selection: $timeGranularity) {
                    ForEach(RecordingMediaTimeGranularity.allCases) { option in
                        Text(AppLocalization.text(option.title)).tag(option)
                    }
                }
                .settingsGlassMenuPicker()
                .accessibilityIdentifier("screenRecording.mediaTimeGranularity")
            }
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 6) {
                    ForEach(RecordingMediaLibraryGrouping.groups(assets: model.mediaAssets,
                                                                 grouping: grouping, granularity: timeGranularity)) { group in
                        if let date = group.date {
                            Text(dateTitle(date)).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                                .padding(.top, 4)
                                .accessibilityIdentifier("screenRecording.mediaGroup." + group.id)
                        } else if let title = group.title {
                            Text(AppLocalization.text(title)).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                                .padding(.top, 4)
                                .accessibilityIdentifier("screenRecording.mediaGroup." + group.id)
                        }
                        ForEach(group.assets) { asset in mediaRow(asset) }
                    }
                    ScreenRecordingRemovedMediaLibraryView(model: model)
                }
            }
            .thinScrollChrome()
            if model.mediaAssets.isEmpty {
                Button(AppLocalization.text("导入素材"), action: model.importVideo)
                    .buttonStyle(SettingsTintedButtonStyle())
                    .frame(maxWidth: .infinity)
                    .disabled(model.isBusy || model.isChoosingFile || model.isRecording || model.exporter.isExporting)
            }
        }
        .padding(12)
        .background(Color(nsColor: .windowBackgroundColor))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("screenRecording.mediaLibrary")
    }

    private func dateTitle(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = locale
        let template: String
        switch timeGranularity {
        case .hour: template = "yMMMdj"
        case .day: template = "yMMMd"
        case .month: template = "yMMMM"
        case .year: template = "y"
        }
        formatter.setLocalizedDateFormatFromTemplate(template)
        return formatter.string(from: date)
    }

    private func mediaRow(_ asset: RecordingMediaAsset) -> some View {
        HStack(spacing: 8) {
            Button { model.selectMediaAsset(asset.id) } label: {
                HStack(spacing: 8) {
                    Image(systemName: symbol(asset.kind)).font(.system(size: 20))
                        .frame(width: 30, height: 36).foregroundStyle(Color.accentColor)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(asset.name).font(.system(size: 11, weight: .medium))
                            .lineLimit(2).truncationMode(.middle)
                        Text(asset.kind == .image ? "\(asset.width) × \(asset.height)" : ScreenRecordingStudioView.clock(asset.duration))
                            .font(.system(size: 10, design: .monospaced)).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!model.canEdit)
            .draggable(asset.id.uuidString)
            .accessibilityIdentifier("screenRecording.mediaAsset." + asset.id.uuidString)
            Button { _ = model.addAssetToTimeline(asset.id, trackID: model.selectedTimelineClip?.trackID) } label: {
                Image(systemName: "plus.circle")
            }
            .buttonStyle(.borderless)
            .disabled(!model.canEdit)
            .help(AppLocalization.text("添加到时间线"))
            .accessibilityLabel(AppLocalization.text("添加到时间线"))
            .accessibilityIdentifier("screenRecording.addMedia." + asset.id.uuidString)
            Button { model.removeMediaAsset(asset.id) } label: {
                Image(systemName: "minus.circle")
            }
            .buttonStyle(.borderless)
            .disabled(!model.canEdit)
            .help(AppLocalization.text("移除素材"))
            .accessibilityLabel(AppLocalization.text("移除素材"))
            .accessibilityIdentifier("screenRecording.removeMedia." + asset.id.uuidString)
        }
        .padding(7)
        .background(Color.accentColor.opacity(model.selectedMediaAssetID == asset.id ? 0.12 : 0.03),
                    in: RoundedRectangle(cornerRadius: 7))
        .contextMenu {
            Button(AppLocalization.text("移除素材")) { model.removeMediaAsset(asset.id) }
                .disabled(!model.canEdit)
        }
    }

    private func symbol(_ kind: RecordingMediaKind) -> String {
        switch kind {
        case .video: "film"
        case .image: "photo"
        case .audio: "waveform"
        }
    }
}
