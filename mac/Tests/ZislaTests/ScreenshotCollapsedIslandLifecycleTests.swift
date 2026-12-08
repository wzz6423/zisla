import Foundation
import Testing

struct ScreenshotCollapsedIslandLifecycleTests {
    @Test
    func captureHoldStartsBeforeSessionAndModalCallbacksCanChangeCollapsedIslands() throws {
        let source = try appSource()
        let begin = try #require(source.range(of: "private func beginScreenshot("))
        let prepare = try #require(source.range(of: "controller.onSelectionWillPresent = {", range: begin.upperBound..<source.endIndex))
        let entry = String(source[begin.upperBound..<prepare.lowerBound])
        let hold = try #require(entry.range(of: "setScreenshotLiveCaptureActive(true)"))
        let modal = try #require(entry.range(of: "ScreenshotModalSession.dismissForSelectionPresentation()"))
        let session = try #require(entry.range(of: "setScreenshotSessionActive(true)"))

        #expect(hold.lowerBound < modal.lowerBound, "Modal dismissal must not hide collapsed islands before capture freezes them")
        #expect(hold.lowerBound < session.lowerBound, "Session callbacks must not remove the microphone marker from captured pixels")
    }

    @Test
    func systemFeedbackDoesNotHideOrRepositionItsPanelsWhileCaptureIsPending() throws {
        let source = try appSource()
        let update = try #require(source.range(of: "private func updateSystemAVHUD()"))
        let nextMethod = try #require(source.range(of: "private func ", range: update.upperBound..<source.endIndex))
        let body = String(source[update.upperBound..<nextMethod.lowerBound])
        let hold = try #require(body.range(of: "!isScreenshotLiveCaptureActive"))
        let suppression = try #require(body.range(of: "defer {"))
        #expect(hold.lowerBound < suppression.lowerBound, "Capture must preserve both the marker and ownership of its collapsed row")

        let release = try #require(source.range(of: "private func setScreenshotLiveCaptureActive("))
        let nextReleaseMethod = try #require(source.range(of: "private func ", range: release.upperBound..<source.endIndex))
        let releaseBody = source[release.upperBound..<nextReleaseMethod.lowerBound]
        #expect(releaseBody.contains("isScreenshotLiveCaptureActive = active"))
        #expect(releaseBody.contains("if !active { updateSystemAVHUD() }"), "Capture completion and failure must refresh system feedback")
    }

    @Test
    func microphoneMutePresentationRequiresALiveTransientAndItsPriority() throws {
        let source = try appSource()
        let update = try #require(source.range(of: "private func updateSystemAVHUD()"))
        let nextMethod = try #require(source.range(of: "private func ", range: update.upperBound..<source.endIndex))
        let body = String(source[update.upperBound..<nextMethod.lowerBound])
        let hud = try #require(body.range(of: "guard let hud = model.systemAVControls.hud"))
        let priority = try #require(body.range(of: "prefersSystemAVHUD(createdAt: hud.createdAt"))
        let bubble = try #require(body.range(of: "hud.value == .microphoneMuted(true)"))
        #expect(hud.lowerBound < priority.lowerBound && priority.lowerBound < bubble.lowerBound)
        #expect(!body.contains("model.systemAVControls.input"), "Muted hardware must not recreate an expired transient hint")
    }

    private func appSource() throws -> String {
        let source = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Sources/Zisla/ZislaApp.swift")
        return try String(contentsOf: source, encoding: .utf8)
    }
}
