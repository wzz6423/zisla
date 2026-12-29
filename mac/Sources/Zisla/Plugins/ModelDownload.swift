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
        progress: Int?,
        installed: Bool,
        failed: Bool = false,
        start: @escaping () -> Void,
        update: @escaping () -> Void,
        cancel: @escaping () -> Void
    ) -> Self {
        let phase: Phase = if let progress {
            .working(Double(progress) / 100)
        } else if installed && !failed {
            .completed
        } else {
            .idle
        }
        let titleKey = if progress != nil {
            "下载"
        } else if installed {
            failed ? "更新失败" : "更新模型"
        } else {
            failed ? "下载失败" : "下载"
        }
        return Self(
            title: AppLocalization.text(titleKey),
            symbol: progress == nil && installed ? "arrow.clockwise" : "arrow.down",
            phase: phase,
            compact: true,
            action: progress == nil ? (installed ? update : start) : nil,
            cancel: progress == nil ? nil : cancel
        )
    }
}

#if DEBUG
    enum ModelUpdateDebugPreview {
        static let environmentKey = "ZISLA_DEBUG_MODEL_UPDATE"
        static let stepCount = 100
        static let stepDuration: Duration = .milliseconds(60)

        static func isEnabled(
            environment: [String: String] = ProcessInfo.processInfo.environment
        ) -> Bool {
            environment[environmentKey] == "1"
        }

        @MainActor
        static func simulate(
            pause: @MainActor (Duration) async throws -> Void = { try await Task.sleep(for: $0) },
            progress: @MainActor (Int) -> Void
        ) async throws {
            for percent in 1...stepCount {
                try await pause(stepDuration)
                try Task.checkCancellation()
                progress(percent)
            }
        }
    }
#endif
