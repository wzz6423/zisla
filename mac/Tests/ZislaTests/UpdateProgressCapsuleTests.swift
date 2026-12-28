import SwiftUI
import Testing
import ZislaCore

@testable import Zisla

@MainActor
struct UpdateProgressCapsuleTests {
    @Test(arguments: [Double?.none, .some(.nan), .some(.infinity), .some(-.infinity)])
    func unavailableProgressHasNoPercentage(_ value: Double?) {
        #expect(UpdateProgressCapsule.Phase.working(value).progress == nil)
    }

    @Test
    func modelDownloadShowsOnlyActionsForTheCurrentStage() {
        var starts = 0
        var updates = 0
        var cancels = 0
        func control(_ percent: Int?, installed: Bool = false, failed: Bool = false) -> UpdateProgressCapsule {
            .modelDownload(
                progress: percent,
                installed: installed,
                failed: failed,
                start: { starts += 1 },
                update: { updates += 1 },
                cancel: { cancels += 1 }
            )
        }
        let idle = control(nil)
        #expect(idle.compact && idle.phase == .idle && idle.title == AppLocalization.text("下载"))
        #expect(idle.symbol == "arrow.down" && idle.cancel == nil)
        idle.action?()
        let downloadFailed = control(nil, failed: true)
        #expect(downloadFailed.phase == .idle && downloadFailed.title == AppLocalization.text("下载失败"))
        #expect(downloadFailed.symbol == "arrow.down" && downloadFailed.cancel == nil)
        downloadFailed.action?()
        let activeNew = control(42, installed: false)
        #expect(activeNew.compact && activeNew.phase == .working(0.42))
        #expect(activeNew.title == AppLocalization.text("下载") && activeNew.symbol == "arrow.down" && activeNew.action == nil)
        activeNew.cancel?()
        let activeInstalled = control(42, installed: true)
        #expect(activeInstalled.compact && activeInstalled.phase == .working(0.42))
        #expect(activeInstalled.title == AppLocalization.text("下载") && activeInstalled.symbol == "arrow.down" && activeInstalled.action == nil)
        activeInstalled.cancel?()
        let installed = control(nil, installed: true)
        #expect(installed.compact && installed.phase == .completed && installed.title == AppLocalization.text("更新模型"))
        #expect(installed.symbol == "arrow.clockwise" && installed.cancel == nil)
        installed.action?()
        let updateFailed = control(nil, installed: true, failed: true)
        #expect(updateFailed.phase == .idle && updateFailed.title == AppLocalization.text("更新失败"))
        #expect(updateFailed.symbol == "arrow.clockwise" && updateFailed.cancel == nil)
        updateFailed.action?()
        #expect(starts == 2 && updates == 2 && cancels == 2)
    }

    @Test
    func modelDownloadLocalizationCoversAllLanguages() throws {
        let packageRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let localizationRoot = packageRoot.appendingPathComponent("Resources/Localization", isDirectory: true)
        let keys = ["下载", "下载失败", "更新模型", "更新失败"]
        for language in AppLanguage.allCases {
            let url = localizationRoot.appendingPathComponent("\(language.rawValue).lproj/Localizable.strings")
            let table = try #require(NSDictionary(contentsOf: url) as? [String: String])
            for key in keys {
                let value = try #require(table[key], "Missing '\(key)' in \(language.rawValue)")
                #expect(!value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
    }

    @Test
    func determinateProgressStaysInsideTheTrack() {
        #expect(UpdateProgressCapsule.Phase.working(-0.1).progress == 0)
        #expect(UpdateProgressCapsule.Phase.working(0.42).progress == 0.42)
        #expect(UpdateProgressCapsule.Phase.working(1.1).progress == 1)
        #expect(UpdateProgressCapsule.Phase.completed.progress == nil)
    }

    @Test
    func cancellationLobeHasATaperedWaistWithAContinuousCenter() {
        let bounds = CGRect(x: 0, y: 0, width: 150, height: 28)
        let idle = UpdateProgressCapsule.Outline(connection: 0).path(in: bounds)
        let working = UpdateProgressCapsule.Outline(connection: 1).path(in: bounds)
        let waistX = bounds.maxX - bounds.height

        #expect(idle.contains(CGPoint(x: waistX, y: 2)))
        #expect(!working.contains(CGPoint(x: waistX, y: 2)))
        #expect(working.contains(CGPoint(x: waistX, y: bounds.midY)))
        #expect(working.contains(CGPoint(x: bounds.maxX - bounds.height / 2, y: 2)))
    }

    @Test
    func narrowCapsulesPreserveAnUnbrokenShape() {
        let bounds = CGRect(x: 0, y: 0, width: 39, height: 22)
        let path = UpdateProgressCapsule.Outline(connection: 1).path(in: bounds)
        #expect(path.contains(CGPoint(x: bounds.midX, y: bounds.midY)))
        #expect(path.boundingRect == bounds)
    }

    @Test
    func discoveryAndCompletionKeysOnlySweepOnce() {
        let idle = UpdateProgressCapsule.Presentation(stage: .idle, rippleID: nil, title: "Check")
        let discovered = UpdateProgressCapsule.Presentation(stage: .idle, rippleID: "new-1", title: "Download")
        let downloading = UpdateProgressCapsule.Presentation(stage: .working, rippleID: "new-1", title: "Downloading")
        let completed = UpdateProgressCapsule.Presentation(stage: .completed, rippleID: "ready-1", title: "Install")
        let implicitCompletion = UpdateProgressCapsule.Presentation(stage: .completed, rippleID: nil, title: "Ready")
        let stableCompletion = UpdateProgressCapsule.Presentation(stage: .completed, rippleID: "new-1", title: "Restart")
        let resetAfterCompletion = UpdateProgressCapsule.Presentation(stage: .idle, rippleID: "new-1", title: "Download")

        #expect(!discovered.startsRipple(after: idle))
        #expect(!discovered.startsRipple(after: discovered, initial: true))
        #expect(!discovered.startsRipple(after: discovered))
        #expect(!downloading.startsRipple(after: discovered))
        #expect(completed.startsRipple(after: downloading))
        #expect(!completed.startsRipple(after: completed))
        #expect(stableCompletion.startsRipple(after: downloading))
        #expect(!resetAfterCompletion.startsRipple(after: stableCompletion))
        #expect(implicitCompletion.startsRipple(after: downloading))
        #expect(!implicitCompletion.startsRipple(after: idle))
    }

    @Test
    func completedUpdateWithAnAvailableVersionSweepsOnItsInitialPresentation() {
        let completed = UpdateProgressCapsule.Presentation(stage: .completed, rippleID: "ready-1", title: "Restart")

        #expect(completed.startsRipple(after: completed, initial: true))
        #expect(!completed.startsRipple(after: completed))
    }

    #if DEBUG
        @Test
        func modelUpdateDebugPreviewSimulatesSixSecondDownloadAndCancellation() async throws {
            #expect(ModelUpdateDebugPreview.isEnabled(environment: ["ZISLA_DEBUG_MODEL_UPDATE": "1"]))
            for value in [nil, "", "0", "true", " 1"] {
                let env = value.map { ["ZISLA_DEBUG_MODEL_UPDATE": $0] } ?? [:]
                #expect(!ModelUpdateDebugPreview.isEnabled(environment: env))
            }

            var reported: [Int] = []
            var elapsed = Duration.zero
            try await ModelUpdateDebugPreview.simulate(
                pause: { elapsed += $0 },
                progress: { reported.append($0) }
            )
            #expect(reported == Array(1...100))
            #expect(elapsed == .seconds(6))

            var cancelledProgress: [Int] = []
            var steps = 0
            do {
                try await ModelUpdateDebugPreview.simulate(
                    pause: { _ in
                        steps += 1
                        if steps == 10 { throw CancellationError() }
                    },
                    progress: { cancelledProgress.append($0) }
                )
                Issue.record("Expected CancellationError when pause cancels simulation")
            } catch is CancellationError {
                #expect(cancelledProgress == Array(1...9))
            }
        }
    #endif
}
