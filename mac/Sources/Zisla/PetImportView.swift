import SwiftUI
import ZislaCore
import ZislaKit

struct PetImportView: View {
    let sourceURL: URL
    var onImported: (PetLibrary.Entry) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var name: String
    @State private var isImporting = false
    @State private var preview: CGImage?
    @State private var isPreviewLoading = true
    @State private var errorMessage: String?

    init(sourceURL: URL, onImported: @escaping (PetLibrary.Entry) -> Void) {
        self.sourceURL = sourceURL
        self.onImported = onImported
        _name = State(initialValue: String(sourceURL.deletingPathExtension().lastPathComponent.prefix(80)))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            AppLocalizedText("导入宠物")
                .font(.headline)
            HStack(alignment: .top, spacing: 18) {
                previewPane
                VStack(alignment: .leading, spacing: 10) {
                    Text(sourceURL.lastPathComponent)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .foregroundStyle(.secondary)
                    TextField(AppLocalization.text("宠物名称"), text: $name)
                        .textFieldStyle(.roundedBorder)
                        .disabled(isImporting)
                    AppLocalizedText("支持图片和视频，动画最长 30 秒，文件最大 100 MB。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            if let errorMessage {
                Text(errorMessage)
                    .font(.caption)
                    .foregroundStyle(Color.zislaError)
                    .textSelection(.enabled)
            }
            HStack {
                if isImporting {
                    SpinningProgressRing(lineWidth: 1.8, size: 14)
                }
                Spacer()
                Button(AppLocalization.text("取消")) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                    .disabled(isImporting)
                Button(AppLocalization.text("导入宠物"), action: importPet)
                    .keyboardShortcut(.defaultAction)
                    .disabled(isImporting || name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(24)
        .frame(width: 480)
        .interactiveDismissDisabled(isImporting)
        .task {
            let image = try? await PetMediaImporter.previewImage(from: sourceURL)
            guard !Task.isCancelled else { return }
            preview = image
            isPreviewLoading = false
        }
    }

    private var previewPane: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.primary.opacity(0.05))
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.6)
            if let preview {
                Image(decorative: preview, scale: 1)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .padding(6)
                    .transition(reduceMotion ? .opacity : .scale(scale: 0.92).combined(with: .opacity))
            } else if isPreviewLoading {
                ProgressView()
                    .controlSize(.small)
            } else {
                Image(systemName: "photo")
                    .foregroundStyle(.secondary)
            }
            if isImporting {
                Color.black.opacity(0.18)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                SpinningProgressRing(lineWidth: 3, size: 42)
            }
        }
        .frame(width: 132, height: 132)
        .animation(reduceMotion ? nil : ZislaMotion.selection, value: preview != nil)
        .animation(reduceMotion ? nil : ZislaMotion.selection, value: isImporting)
        .accessibilityHidden(true)
    }

    private func importPet() {
        isImporting = true
        errorMessage = nil
        Task {
            defer { isImporting = false }
            do {
                let entry = try await PetMediaImporter.importPet(from: sourceURL, name: name)
                onImported(entry)
                dismiss()
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}
