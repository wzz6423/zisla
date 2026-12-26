import SwiftUI
import ZislaCore

struct ModelDownload: Identifiable, Equatable {
    let id: String
    let title: String
    let progress: Int

    static func active(glider: Int?, lipSense: Int?, lipSenseMandarin: Int? = nil) -> [Self] {
        [
            glider.map { Self(id: GlidePlugin.id, title: GlidePlugin.name, progress: $0) },
            lipSense.map { Self(id: LipReadingPlugin.id, title: AppLocalization.text(LipReadingPlugin.titleKey), progress: $0) },
            lipSenseMandarin.map {
                Self(id: LipReadingPlugin.id + ".zh", title: AppLocalization.text("LipSense（中文）"), progress: $0)
            },
        ].compactMap { $0 }
    }
}

extension UpdateProgressCapsule {
    static func modelDownload(
        progress: Int?, installed: Bool, failed: Bool = false,
        start: @escaping () -> Void, cancel: @escaping () -> Void
    ) -> Self {
        let phase = progress.map { Phase.working(Double($0) / 100) } ?? (installed ? .completed : .idle)
        return Self(
            title: AppLocalization.text(phase == .completed ? "下载完成" : (failed ? "下载失败" : "下载")),
            symbol: phase == .completed ? "checkmark" : "arrow.down",
            phase: phase, compact: true, action: phase == .idle ? start : nil, cancel: progress == nil ? nil : cancel
        )
    }
}
