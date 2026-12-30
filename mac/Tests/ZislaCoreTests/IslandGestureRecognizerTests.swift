import CoreGraphics
import Foundation
import Testing

@testable import ZislaCore

struct IslandGestureRecognizerTests {
    @Test
    func classifiesVerticalAndHorizontalSwipesAcrossPhasesAndNaturalScrolling() {
        var recognizer = IslandGestureRecognizer()

        // Natural scrolling: fingers down = +deltaY, fingers up = -deltaY, left = -deltaX, right = +deltaX.
        #expect(recognizer.consume(deltaX: 0, deltaY: 14, phase: .began, isMomentum: false, timestamp: 1.0) == nil)
        #expect(recognizer.consume(deltaX: 0, deltaY: 20, phase: .changed, isMomentum: false, timestamp: 1.02) == .down)
        #expect(recognizer.consume(deltaX: 0, deltaY: 40, phase: .changed, isMomentum: false, timestamp: 1.04) == nil)
        #expect(recognizer.consume(deltaX: 0, deltaY: 0, phase: .ended, isMomentum: false, timestamp: 1.06) == nil)

        // Cooldown blocks immediate re-trigger; once elapsed, swipe up succeeds.
        #expect(recognizer.consume(deltaX: 0, deltaY: -40, phase: .began, isMomentum: false, timestamp: 1.15) == nil)
        #expect(recognizer.consume(deltaX: 0, deltaY: -40, phase: .changed, isMomentum: false, timestamp: 1.20) == nil)
        #expect(recognizer.consume(deltaX: 0, deltaY: 0, phase: .ended, isMomentum: false, timestamp: 1.22) == nil)
        #expect(recognizer.consume(deltaX: 0, deltaY: -36, phase: .began, isMomentum: false, timestamp: 1.40) == .up)
        #expect(recognizer.consume(deltaX: 0, deltaY: 0, phase: .ended, isMomentum: false, timestamp: 1.42) == nil)

        // LTR horizontal: swipe left = next, swipe right = previous.
        #expect(recognizer.consume(deltaX: -35, deltaY: 0, phase: .began, isMomentum: false, timestamp: 1.80) == .next)
        #expect(recognizer.consume(deltaX: 0, deltaY: 0, phase: .ended, isMomentum: false, timestamp: 1.82) == nil)
        #expect(recognizer.consume(deltaX: 35, deltaY: 0, phase: .began, isMomentum: false, timestamp: 2.20) == .previous)
        #expect(recognizer.consume(deltaX: 0, deltaY: 0, phase: .ended, isMomentum: false, timestamp: 2.22) == nil)

        // Non-natural scrolling inverts raw deltas so physical swipe down still maps to .down.
        #expect(
            recognizer.consume(
                deltaX: 0,
                deltaY: -36,
                phase: .began,
                isMomentum: false,
                isDirectionInvertedFromDevice: false,
                timestamp: 2.60
            ) == .down
        )
    }

    @Test
    func rtlFlipsHorizontalMappingWithoutAffectingVertical() {
        var recognizer = IslandGestureRecognizer()

        #expect(recognizer.consume(deltaX: 36, deltaY: 0, phase: .began, isMomentum: false, isRightToLeft: true, timestamp: 1.0) == .next)
        _ = recognizer.consume(deltaX: 0, deltaY: 0, phase: .ended, isMomentum: false, timestamp: 1.02)

        #expect(recognizer.consume(deltaX: -36, deltaY: 0, phase: .began, isMomentum: false, isRightToLeft: true, timestamp: 1.4) == .previous)
        _ = recognizer.consume(deltaX: 0, deltaY: 0, phase: .ended, isMomentum: false, timestamp: 1.42)

        #expect(recognizer.consume(deltaX: 0, deltaY: 36, phase: .began, isMomentum: false, isRightToLeft: true, timestamp: 1.8) == .down)
    }

    @Test
    func changedWithoutBeganStartsTrackingWhileRespectingZeroDeltaMomentumRepeatAndAxisDominance() {
        var recognizer = IslandGestureRecognizer()

        // Discrete non-phase mouse wheel.
        #expect(recognizer.consume(deltaX: 0, deltaY: 60, phase: .none, isMomentum: false, timestamp: 1.0) == nil)
        // Zero-delta .changed before .began does not start tracking.
        #expect(recognizer.consume(deltaX: 0, deltaY: 0, phase: .changed, isMomentum: false, timestamp: 1.01) == nil)
        // Momentum events never trigger even without .began.
        #expect(recognizer.consume(deltaX: -60, deltaY: 0, phase: .began, isMomentum: true, timestamp: 1.05) == nil)
        #expect(recognizer.consume(deltaX: -60, deltaY: 0, phase: .changed, isMomentum: true, timestamp: 1.06) == nil)

        // First non-zero .changed without .began tracks and triggers a horizontal swipe.
        #expect(recognizer.consume(deltaX: -16, deltaY: 0, phase: .changed, isMomentum: false, timestamp: 1.10) == nil)
        #expect(recognizer.consume(deltaX: -20, deltaY: 0, phase: .changed, isMomentum: false, timestamp: 1.12) == .next)
        // Further .changed events stay latched until .ended/.cancelled.
        #expect(recognizer.consume(deltaX: -40, deltaY: 0, phase: .changed, isMomentum: false, timestamp: 1.14) == nil)
        #expect(recognizer.consume(deltaX: 0, deltaY: 0, phase: .ended, isMomentum: false, timestamp: 1.16) == nil)

        // Vertical .changed without .began never triggers horizontal direction.
        #expect(recognizer.consume(deltaX: 8, deltaY: -40, phase: .changed, isMomentum: false, timestamp: 1.60) == .up)
        #expect(recognizer.consume(deltaX: -50, deltaY: 0, phase: .changed, isMomentum: false, timestamp: 1.62) == nil)
        #expect(recognizer.consume(deltaX: 0, deltaY: 0, phase: .cancelled, isMomentum: false, timestamp: 1.64) == nil)

        // Diagonal scroll fails dominance ratio (1.35).
        #expect(recognizer.consume(deltaX: 25, deltaY: 20, phase: .began, isMomentum: false, timestamp: 2.0) == nil)
        #expect(recognizer.consume(deltaX: 15, deltaY: 12, phase: .changed, isMomentum: false, timestamp: 2.02) == nil)
        _ = recognizer.consume(deltaX: 0, deltaY: 0, phase: .cancelled, isMomentum: false, timestamp: 2.04)

        // Cancellation resets accumulated delta so next gesture starts cleanly from zero.
        #expect(recognizer.consume(deltaX: 0, deltaY: 20, phase: .began, isMomentum: false, timestamp: 2.5) == nil)
        _ = recognizer.consume(deltaX: 0, deltaY: 0, phase: .cancelled, isMomentum: false, timestamp: 2.52)
        #expect(recognizer.consume(deltaX: 0, deltaY: 20, phase: .began, isMomentum: false, timestamp: 2.6) == nil)
        // Small reversal pulls accumulated delta below threshold (hysteresis).
        #expect(recognizer.consume(deltaX: 0, deltaY: -6, phase: .changed, isMomentum: false, timestamp: 2.62) == nil)
        #expect(recognizer.consume(deltaX: 0, deltaY: 14, phase: .changed, isMomentum: false, timestamp: 2.64) == nil)
        #expect(recognizer.consume(deltaX: 0, deltaY: 8, phase: .changed, isMomentum: false, timestamp: 2.66) == .down)

        // Momentum immediately following trigger is ignored.
        #expect(recognizer.consume(deltaX: 0, deltaY: 80, phase: .changed, isMomentum: true, timestamp: 3.5) == nil)
    }

    @Test
    func cooldownPreventsLateMidGestureTriggerAndHandlesBackwardTimestamp() {
        var recognizer = IslandGestureRecognizer(
            configuration: IslandGestureConfiguration(triggerThreshold: 30, axisDominanceRatio: 1.35, cooldownInterval: 0.3)
        )

        #expect(recognizer.consume(deltaX: 0, deltaY: 35, phase: .began, isMomentum: false, timestamp: 10.0) == .down)
        _ = recognizer.consume(deltaX: 0, deltaY: 0, phase: .ended, isMomentum: false, timestamp: 10.05)

        // Starts inside cooldown at 10.1, then crosses past cooldown at 10.4 in same gesture: stays suppressed.
        #expect(recognizer.consume(deltaX: 0, deltaY: -35, phase: .began, isMomentum: false, timestamp: 10.1) == nil)
        #expect(recognizer.consume(deltaX: 0, deltaY: -35, phase: .changed, isMomentum: false, timestamp: 10.4) == nil)
        _ = recognizer.consume(deltaX: 0, deltaY: 0, phase: .ended, isMomentum: false, timestamp: 10.42)

        // Backward clock jump does not permanently lock out recognition.
        #expect(recognizer.consume(deltaX: 0, deltaY: -35, phase: .began, isMomentum: false, timestamp: 2.0) == .up)
    }

    @Test
    func routerEnforcesZoneSettingsAndUXGuards() {
        let allOn = FeatureSettings.default
        let collapsedIdle = IslandGestureTarget(zone: .collapsed)
        let collapsedMedia = IslandGestureTarget(zone: .collapsed, hasMediaControls: true)
        let collapsedNoticeAndMedia = IslandGestureTarget(zone: .collapsed, hasDismissibleNotice: true, hasMediaControls: true)
        let header = IslandGestureTarget(zone: .expandedHeader)
        let headerScrollable = IslandGestureTarget(zone: .expandedHeader, canScrollHorizontally: true)
        let bodyNonScrollable = IslandGestureTarget(zone: .expandedBody, canScrollVertically: false)
        let bodyScrollable = IslandGestureTarget(zone: .expandedBody, canScrollVertically: true)
        let slider = IslandGestureTarget(zone: .expandedHeader, isInteractiveControl: true)

        #expect(IslandGestureRouter.resolve(direction: .down, target: collapsedIdle, settings: allOn) == nil)
        #expect(IslandGestureRouter.resolve(direction: .up, target: collapsedIdle, settings: allOn) == nil)
        #expect(IslandGestureRouter.resolve(direction: .next, target: collapsedIdle, settings: allOn) == nil)
        #expect(IslandGestureRouter.resolve(direction: .next, target: collapsedMedia, settings: allOn) == .mediaTrack(.next))
        #expect(IslandGestureRouter.resolve(direction: .previous, target: collapsedMedia, settings: allOn) == .mediaTrack(.previous))
        #expect(IslandGestureRouter.resolve(direction: .next, target: collapsedNoticeAndMedia, settings: allOn) == .dismissNotice)
        #expect(IslandGestureRouter.resolve(direction: .up, target: collapsedNoticeAndMedia, settings: allOn) == nil)
        #expect(IslandGestureRouter.resolve(direction: .down, target: collapsedNoticeAndMedia, settings: allOn) == nil)

        #expect(IslandGestureRouter.resolve(direction: .up, target: header, settings: allOn) == nil)
        #expect(IslandGestureRouter.resolve(direction: .down, target: header, settings: allOn) == nil)
        #expect(IslandGestureRouter.resolve(direction: .next, target: header, settings: allOn) == .switchModule(.next))
        #expect(IslandGestureRouter.resolve(direction: .previous, target: header, settings: allOn) == .switchModule(.previous))
        #expect(IslandGestureRouter.resolve(direction: .next, target: headerScrollable, settings: allOn) == nil)

        #expect(IslandGestureRouter.resolve(direction: .up, target: bodyNonScrollable, settings: allOn) == nil)
        #expect(IslandGestureRouter.resolve(direction: .down, target: bodyNonScrollable, settings: allOn) == nil)
        #expect(IslandGestureRouter.resolve(direction: .up, target: bodyScrollable, settings: allOn) == nil)
        #expect(IslandGestureRouter.resolve(direction: .next, target: bodyNonScrollable, settings: allOn) == nil)
        #expect(IslandGestureRouter.resolve(direction: .up, target: slider, settings: allOn) == nil)
        #expect(IslandGestureRouter.resolve(direction: .next, target: slider, settings: allOn) == nil)

        var allOff = allOn
        allOff.islandGestureModuleSwipeEnabled = false
        allOff.islandGestureMediaSwipeEnabled = false
        allOff.islandGestureNoticeDismissEnabled = false
        #expect(!allOff.hasAnyIslandGestureEnabled)
        #expect(IslandGestureRouter.resolve(direction: .down, target: collapsedIdle, settings: allOff) == nil)
        #expect(IslandGestureRouter.resolve(direction: .up, target: header, settings: allOff) == nil)
        #expect(IslandGestureRouter.resolve(direction: .next, target: header, settings: allOff) == nil)
        #expect(IslandGestureRouter.resolve(direction: .next, target: collapsedMedia, settings: allOff) == nil)
        // Turning off notice dismiss allows falling back to media control when both apply.
        var mediaOnly = allOff
        mediaOnly.islandGestureMediaSwipeEnabled = true
        #expect(mediaOnly.hasAnyIslandGestureEnabled)
        #expect(IslandGestureRouter.resolve(direction: .next, target: collapsedNoticeAndMedia, settings: mediaOnly) == .mediaTrack(.next))
    }

    @Test
    func settingsDefaultOnForLegacyPayloadsRoundTripAndRejectInvalidTypes() throws {
        let legacy = try JSONDecoder().decode(FeatureSettings.self, from: Data("{}".utf8))
        #expect(legacy.islandGestureModuleSwipeEnabled)
        #expect(legacy.islandGestureMediaSwipeEnabled)
        #expect(legacy.islandGestureNoticeDismissEnabled)
        #expect(legacy.hasAnyIslandGestureEnabled)

        // Legacy JSON containing the removed expand/collapse key still decodes cleanly.
        for legacyValue in ["true", "false", "\"invalid\""] {
            let decoded = try JSONDecoder().decode(
                FeatureSettings.self,
                from: Data("{\"islandGestureExpandCollapseEnabled\":\(legacyValue)}".utf8)
            )
            #expect(decoded.hasAnyIslandGestureEnabled)
        }

        var configured = legacy
        configured.islandGestureModuleSwipeEnabled = false
        configured.islandGestureMediaSwipeEnabled = true
        configured.islandGestureNoticeDismissEnabled = false
        let encoded = try JSONEncoder().encode(configured)
        let encodedObject = try #require(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        #expect(encodedObject["islandGestureExpandCollapseEnabled"] == nil)
        let restored = try JSONDecoder().decode(FeatureSettings.self, from: encoded)
        #expect(!restored.islandGestureModuleSwipeEnabled)
        #expect(restored.islandGestureMediaSwipeEnabled)
        #expect(!restored.islandGestureNoticeDismissEnabled)
        #expect(restored.hasAnyIslandGestureEnabled)

        for key in [
            "islandGestureModuleSwipeEnabled",
            "islandGestureMediaSwipeEnabled",
            "islandGestureNoticeDismissEnabled",
        ] {
            let invalid = Data("{\"\(key)\":\"yes\"}".utf8)
            #expect(throws: DecodingError.self) {
                try JSONDecoder().decode(FeatureSettings.self, from: invalid)
            }
        }
    }
}
