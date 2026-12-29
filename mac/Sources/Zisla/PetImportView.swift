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
    @State private var preview: PetImportScan?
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
            previewPane
            VStack(alignment: .leading, spacing: 8) {
                TextField(AppLocalization.text("宠物名称"), text: $name)
                    .textFieldStyle(SettingsGlassTextFieldStyle())
                    .disabled(isImporting)
                AppLocalizedText("支持图片和视频，动画最长 30 秒，文件最大 100 MB。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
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
            if let image = try? await PetMediaImporter.previewImage(from: sourceURL) {
                let scan = await PetImportScan(image: image, reduceMotion: reduceMotion)
                guard !Task.isCancelled else { return }
                preview = scan
            }
            isPreviewLoading = false
        }
    }

    private var previewPane: some View {
        KeyframeAnimator(initialValue: CGFloat.zero, trigger: preview != nil) { progress in
            previewCard(progress: reduceMotion && preview != nil ? 1 : progress)
        } keyframes: { _ in
            LinearKeyframe(1, duration: reduceMotion ? 0 : 2.4)
        }
    }

    private func previewCard(progress: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            ZStack {
                Color.primary.opacity(0.045)
                if let preview {
                    preview.image(at: progress)
                } else if isPreviewLoading {
                    ProgressView().controlSize(.small)
                } else {
                    Image(systemName: "photo").foregroundStyle(.secondary)
                }
            }
            .frame(height: 242)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .accessibilityHidden(true)
            Text(verbatim: sourceURL.lastPathComponent)
                .font(.system(.callout, design: .monospaced, weight: .medium))
                .lineLimit(1)
                .truncationMode(.middle)
            Capsule()
                .fill(Color.primary.opacity(0.1))
                .overlay(alignment: .leading) {
                    Capsule().fill(Color.primary.opacity(0.75)).scaleEffect(x: progress, anchor: .leading)
                }
                .frame(height: 4)
                .accessibilityHidden(true)
        }
        .padding(12)
        .background(Color.fillControl, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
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
