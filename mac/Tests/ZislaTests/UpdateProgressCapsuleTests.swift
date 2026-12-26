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
        var cancels = 0
        func control(_ percent: Int?, installed: Bool = false, failed: Bool = false) -> UpdateProgressCapsule {
            .modelDownload(progress: percent, installed: installed, failed: failed,
                           start: { starts += 1 }, cancel: { cancels += 1 })
        }
        let idle = control(nil)
        #expect(idle.compact && idle.phase == .idle && idle.cancel == nil)
        idle.action?()
        let active = control(42, installed: true)
        #expect(active.compact && active.phase == .working(0.42) && active.action == nil)
        active.cancel?()
        let failed = control(nil, failed: true)
        #expect(failed.phase == .idle && failed.title == AppLocalization.text("下载失败") && failed.action != nil)
        let completed = control(nil, installed: true)
        #expect(completed.phase == .completed && completed.action == nil && completed.cancel == nil)
        #expect(starts == 1 && cancels == 1)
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
}
