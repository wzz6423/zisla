import AppKit
import SwiftUI
import ZislaCore
import ZislaKit

extension ShelfDropPreset.Action {
    var title: String {
        switch self {
        case .copy: "复制到文件夹"
        case .move: "移动到文件夹"
        case .trash: "移到废纸篓"
        case .zip: ShelfContextAction.compressFiles.title
        case .convert: ShelfContextAction.convertImages.title
        case .resize: ShelfContextAction.resizeImages.title
        case .audioConvert: "转换音频格式"
        case .lanTransfer: "局域网快传"
        }
    }

    var symbol: String {
        switch self {
        case .copy: "folder"
        case .move: "folder.badge.arrow.forward"
        case .trash: "trash"
        case .zip: "doc.zipper"
        case .convert: "photo"
        case .resize: "arrow.down.right.and.arrow.up.left"
        case .audioConvert: "waveform"
        case .lanTransfer: "qrcode"
        }
    }
}

struct ShelfDropPresetSettings: View {
    @Binding var presets: [ShelfDropPreset]
    @State private var draft: ShelfDropPresetDraft?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button {
                draft = ShelfDropPresetDraft(nil)
            } label: {
                Label(AppLocalization.text("添加投放预设"), systemImage: "plus")
            }
            ForEach(presets) { preset in
                HStack(spacing: 10) {
                    Image(systemName: preset.action.symbol).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(verbatim: preset.name)
                            .font(.system(size: 12, weight: .medium))
                        Text(verbatim: preset.destination?.displayPath ?? AppLocalization.text(preset.action.title))
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                    .help(preset.destination?.displayPath ?? AppLocalization.text(preset.action.title))
                    Spacer()
                    Button(AppLocalization.text("编辑")) { draft = ShelfDropPresetDraft(preset) }
                    Button(AppLocalization.text("删除"), role: .destructive) {
                        presets.removeAll { $0.id == preset.id }
                    }
                }
            }
        }
        .controlSize(.small)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.leading, 46)
        .padding(.trailing, 4)
        .padding(.bottom, 8)
        .sheet(item: $draft) { draft in
            ShelfDropPresetEditor(draft: draft) { preset in
                if let index = presets.firstIndex(where: { $0.id == preset.id }) { presets[index] = preset }
                else { presets.append(preset) }
            }
        }
    }
}

struct ShelfDropPresetDraft: Identifiable {
    let id: UUID
    let title: String
    var name: String
    var action: ShelfDropPreset.Action
    var imageFormat: ImageOutputFormat
    var imageMaximumDimension: Int
    var audioFormat: AudioExportFormat
    var destination: ShelfDropPreset.Destination?

    init(_ preset: ShelfDropPreset?) {
        id = preset?.id ?? UUID()
        title = preset == nil ? "添加投放预设" : "编辑投放预设"
        name = preset?.name ?? ""
        action = preset?.action ?? .copy
        imageFormat = preset?.imageFormat ?? .png
        imageMaximumDimension = preset?.imageMaximumDimension ?? 1920
        audioFormat = preset?.audioFormat ?? .m4a
        destination = preset?.destination
    }

    var preset: ShelfDropPreset? {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, !action.requiresDestination || destination != nil,
              action != .resize || (1...150_000).contains(imageMaximumDimension) else { return nil }
        return ShelfDropPreset(id: id, name: name, action: action,
                               destination: action.requiresDestination ? destination : nil,
                               imageFormatIdentifier: action == .convert ? imageFormat.rawValue : nil,
                               imageMaximumDimension: action == .resize ? imageMaximumDimension : nil,
                               audioFormatIdentifier: action == .audioConvert ? audioFormat.rawValue : nil)
    }
}

private struct ShelfDropPresetEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State var draft: ShelfDropPresetDraft
    @State private var errorMessage: String?
    let save: (ShelfDropPreset) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            AppLocalizedText(draft.title).font(.headline)
            TextField(AppLocalization.text("名称"), text: $draft.name)
            Picker(AppLocalization.text("类型"), selection: $draft.action) {
                ForEach(ShelfDropPreset.Action.allCases) { action in
                    AppLocalizedText(action.title).tag(action)
                }
            }
            if draft.action == .convert {
                Picker(AppLocalization.text("选择格式"), selection: $draft.imageFormat) {
                    ForEach(ImageOutputFormat.conversionFormats) { format in
                        Text(verbatim: format.displayName).tag(format)
                    }
                }
            }
            if draft.action == .resize {
                TextField(AppLocalization.text("最长边（像素）"), value: $draft.imageMaximumDimension, format: .number.grouping(.never))
            }
            if draft.action == .audioConvert {
                Picker(AppLocalization.text("选择格式"), selection: $draft.audioFormat) {
                    ForEach(AudioExportFormat.allCases) { format in
                        Text(verbatim: format.title).tag(format)
                    }
                }
            }
            if draft.action.requiresDestination {
                ShelfDropPresetDestinationRow(destinationPath: draft.destination?.displayPath, onChange: chooseDirectory)
            }
            if let errorMessage {
                Text(verbatim: errorMessage).foregroundStyle(.red)
            }
            HStack {
                Spacer()
                Button(AppLocalization.text("取消")) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button(AppLocalization.text("保存")) {
                    guard let preset = draft.preset else { return }
                    save(preset)
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(draft.preset == nil)
            }
        }
        .padding(20)
        .frame(width: 440)
    }

    private func chooseDirectory() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        if let destination = draft.destination {
            panel.directoryURL = try? destination.resolve(presetName: draft.name)
        }
        WindowPlacement.prepareModal(panel, on: WindowPlacement.screenUnderMouse())
        guard panel.runModal() == .OK, let directory = panel.url else { return }
        do {
            draft.destination = try ShelfDropPreset.Destination(directory: directory)
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

struct ShelfDropPresetDestinationRow: View {
    let destinationPath: String?
    let onChange: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                AppLocalizedText("选择目标文件夹")
                if let destinationPath {
                    Text(verbatim: destinationPath)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .truncationMode(.middle)
                        .help(destinationPath)
                } else {
                    AppLocalizedText("未选择")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Button(action: onChange) {
                AppLocalizedText("修改")
            }
            .fixedSize()
        }
    }
}
