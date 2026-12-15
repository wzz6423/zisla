import AppKit
import Foundation
import SwiftUI
import Testing
import ZislaCore
import ZislaKit

@testable import Zisla

struct BatteryModuleTests {
    @Test
    func batteryTrendKeepsOnlyContinuousPowerReadingsWithoutFillingMissingValues() {
        let start = Date(timeIntervalSince1970: 1_000)
        let samples = [12.0, nil, 4.0, 8.0].enumerated().map { index, watts in
            BatteryTrendSample(date: start.addingTimeInterval(Double(index) * 5), level: 0.6, systemPowerWatts: watts)
        }
        let trend = BatteryTrendPresentation(samples: samples)
        #expect(trend.levels == [0.6, 0.6, 0.6, 0.6])
        #expect(trend.powerSamples == Array(samples.suffix(2)))
        #expect(trend.powerScale == 8)
        #expect(trend.powerLevels == [0.5, 1])
        let unavailable = BatteryTrendPresentation(samples: Array(samples.prefix(2)))
        #expect(unavailable.powerSamples.isEmpty)
        #expect(unavailable.powerLevels.isEmpty)
    }

    @Test
    func emptyAndZeroPowerTrendsStayFinite() {
        let empty = BatteryTrendPresentation(samples: [])
        #expect(empty.levels.isEmpty)
        #expect(empty.powerLevels.isEmpty)
        let idle = BatteryTrendPresentation(samples: [
            BatteryTrendSample(date: .distantPast, level: 1, systemPowerWatts: 0),
        ])
        #expect(idle.powerLevels == [0])
        #expect(idle.powerScale == 1)
    }

    @Test
    func batteryIsReachableThroughSystemMonitorWithoutSeparateNavigation() {
        var settings = FeatureSettings.default
        settings.systemMonitorEnabled = true
        let modules = IslandModule.enabledOrder(settings)
        #expect(modules.contains(.system))
        #expect(!modules.contains(.battery))
        settings.systemMonitorEnabled = false
        #expect(!IslandModule.enabledOrder(settings).contains(.system))
        #expect(!IslandModule.battery.isEnabled(in: settings))
    }

    @Test
    func configuredModuleOrderControlsVisibleNavigationOrder() {
        var settings = FeatureSettings.default
        settings.moduleOrder = [.mail, .dashboard, .battery]

        #expect(Array(IslandModule.enabledOrder(settings).prefix(3)) == [
            .mail,
            .dashboard,
            .system,
        ])

        settings.mailEnabled = false
        #expect(Array(IslandModule.enabledOrder(settings).prefix(2)) == [.dashboard, .system])
        settings.mailEnabled = true
        #expect(IslandModule.enabledOrder(settings).first == .mail)
    }

    @Test
    func defaultModuleOrderKeepsTheExistingToolbarSequence() {
        #expect(IslandModule.configuredOrder(.default) == [
            .dashboard, .shelf, .clipboard, .download, .agenda, .toolbox,
            .quickNotes, .aiMonitor, .keyboardSound, .mail, .system, .volumeMixer,
        ])
    }

    @Test
    func groupedTallModuleLayoutsShareHeights() {
        let tallModules: [IslandModule] = [
            .quickNotes, .keyboardSound, .mail, .system, .battery,
        ]

        for module in tallModules {
            #expect(module.layout == IslandModuleLayout.system)
        }

        #expect(IslandModuleLayout.system.islandSize.height == 554)
        #expect(IslandModuleLayout.system.panelSize.height == 558)
        #expect(IslandModuleLayout.resolved(for: .battery, dashboardCardCount: 0) == IslandModuleLayout.system)
    }

    @Test
    func aiModuleSharesKeyboardHeightWithoutChangingCPUHeight() {
        #expect(IslandModule.aiMonitor.layout == IslandModuleLayout.ai)
        #expect(IslandModuleLayout.ai.islandSize.height == IslandModuleLayout.keyboardSound.islandSize.height)
        #expect(IslandModuleLayout.ai.panelSize.height == IslandModuleLayout.keyboardSound.panelSize.height)
        #expect(IslandModuleLayout.system.islandSize.height == 554)
        #expect(IslandModuleLayout.system.panelSize.height == 558)
    }

    @Test(arguments: [false, true]) @MainActor
    func lowPowerModeOverridesFullBatteryIconTint(isCharging: Bool) {
        let snapshot = BatterySnapshot(
            level: 1,
            isCharging: isCharging,
            isPluggedIn: true,
            isCharged: !isCharging,
            timeRemainingMinutes: nil,
            isLowPowerMode: true
        )

        #expect(BatteryDetailView.batteryLevelTint(
            snapshot.level, isLowPowerMode: snapshot.isLowPowerMode
        ) == .yellow)
    }

    @Test(arguments: [0.0, 0.149, 0.15, 0.299], [false, true]) @MainActor
    func lowPowerModeOverridesLowBatteryIconTint(level: Double, isCharging: Bool) {
        let snapshot = BatterySnapshot(
            level: level,
            isCharging: isCharging,
            isPluggedIn: isCharging,
            isCharged: false,
            timeRemainingMinutes: nil,
            isLowPowerMode: true
        )

        #expect(BatteryDetailView.batteryLevelTint(
            snapshot.level, isLowPowerMode: snapshot.isLowPowerMode
        ) == .yellow)
    }

    @Test(arguments: [
        (level: 0.0, tint: Color.zislaError),
        (level: 0.149, tint: Color.zislaError),
        (level: 0.15, tint: Color.zislaWarning),
        (level: 0.299, tint: Color.zislaWarning),
        (level: 0.30, tint: Color.zislaSuccess),
        (level: 1.0, tint: Color.zislaSuccess),
    ], [false, true]) @MainActor
    func nonLowPowerModePreservesBatteryLevelTint(sample: (level: Double, tint: Color), isCharging: Bool) {
        let snapshot = BatterySnapshot(
            level: sample.level,
            isCharging: isCharging,
            isPluggedIn: isCharging,
            isCharged: sample.level == 1 && !isCharging,
            timeRemainingMinutes: nil
        )

        #expect(BatteryDetailView.batteryLevelTint(
            snapshot.level, isLowPowerMode: snapshot.isLowPowerMode
        ) == sample.tint)
        #expect(BatteryDetailView.batteryLevelTint(snapshot.level) == sample.tint)
    }

    @Test
    func onBatteryPowerFlowsFromBatteryToMac() {
        let snapshot = BatterySnapshot(
            level: 0.59,
            isCharging: false,
            isPluggedIn: false,
            isCharged: false,
            timeRemainingMinutes: 180,
            powerWatts: 5.62,
            systemLoadWatts: 5.62,
            batteryFlowWatts: -5.62
        )

        let presentation = LocalPowerFlowPresentation(battery: snapshot)

        #expect(presentation.mode == .onBattery)
        #expect(presentation.topology == .batteryToMac)
        #expect(presentation.topology.height == 96)
        #expect(presentation.systemWatts == 5.62)
        #expect(presentation.batteryRoute == .supplying)
        #expect(!presentation.inputIsRated)
    }

    @Test
    func pluggedInPowerSplitsBetweenBatteryAndMac() {
        let snapshot = BatterySnapshot(
            level: 0.39,
            isCharging: true,
            isPluggedIn: true,
            isCharged: false,
            timeRemainingMinutes: 42,
            powerWatts: 61.2,
            adapterWatts: 84.9,
            adapterRatedWatts: 85,
            systemLoadWatts: 23.7,
            batteryFlowWatts: 61.2
        )

        let presentation = LocalPowerFlowPresentation(battery: snapshot)

        #expect(presentation.mode == .pluggedIn)
        #expect(presentation.topology == .adapterSplit)
        #expect(presentation.topology.height == 176)
        #expect(presentation.inputWatts == 84.9)
        #expect(presentation.batteryWatts == 61.2)
        #expect(presentation.branchWatts.upper == 61.2)
        #expect(presentation.branchWatts.lower == 23.7)
        #expect(presentation.upperFraction == 0.65)
        #expect(presentation.systemWatts == 23.7)
        #expect(presentation.systemWatts == snapshot.systemPowerWatts)
        #expect(presentation.batteryRoute == .charging)
        #expect(!presentation.inputIsRated)
    }

    @Test
    func adapterRatingIsLabeledAsFallbackInsteadOfLiveInput() {
        let snapshot = BatterySnapshot(
            level: 0.87,
            isCharging: false,
            isPluggedIn: true,
            isCharged: false,
            timeRemainingMinutes: nil,
            adapterRatedWatts: 85
        )

        let presentation = LocalPowerFlowPresentation(battery: snapshot)

        #expect(presentation.inputWatts == 85)
        #expect(presentation.inputIsRated)
        #expect(presentation.systemWatts == nil)
        #expect(presentation.batteryWatts == nil)
        #expect(presentation.batteryRoute == .unavailable)
        #expect(presentation.topology == .adapterToMac)
    }

    @Test
    func weakAdapterAndBatteryMergeIntoMac() {
        let snapshot = BatterySnapshot(
            level: 0.38,
            isCharging: false,
            isPluggedIn: true,
            isCharged: false,
            timeRemainingMinutes: nil,
            powerWatts: 20,
            adapterWatts: 30,
            adapterRatedWatts: 35,
            systemLoadWatts: 50,
            batteryFlowWatts: -20
        )

        let presentation = LocalPowerFlowPresentation(battery: snapshot)

        #expect(presentation.topology == .adapterAndBatteryMerge)
        #expect(presentation.topology.height == 176)
        #expect(presentation.inputWatts == 30)
        #expect(presentation.branchWatts.upper == 30)
        #expect(presentation.branchWatts.lower == 20)
        #expect(presentation.upperFraction == 0.6)
        #expect(presentation.batteryWatts == 20)
        #expect(presentation.systemWatts == 50)
        #expect(presentation.batteryRoute == .supplying)
    }

    @Test
    func zeroBatteryFlowUsesAdapterPassThrough() {
        let snapshot = BatterySnapshot(
            level: 1,
            isCharging: false,
            isPluggedIn: true,
            isCharged: true,
            timeRemainingMinutes: nil,
            powerWatts: 0,
            adapterWatts: 23.7,
            systemLoadWatts: 23.7,
            batteryFlowWatts: 0
        )

        let presentation = LocalPowerFlowPresentation(battery: snapshot)

        #expect(presentation.topology == .adapterToMac)
        #expect(presentation.topology.height == 96)
        #expect(presentation.batteryWatts == 0)
        #expect(presentation.batteryRoute == .idle)
    }

    @Test(arguments: [LocalPowerFlowPresentation.Topology.batteryToMac, .adapterToMac, .adapterSplit,
                      .adapterAndBatteryMerge], [LayoutDirection.leftToRight, .rightToLeft])
    func sweepMovesFromSourceToDestinationAfterLaneMirroring(
        topology: LocalPowerFlowPresentation.Topology, direction: LayoutDirection
    ) throws {
        let motion = PowerFlowMotion(topology: topology, layoutDirection: direction,
                                     isInViewport: true, reduceMotion: false)
        let sweep = try #require(motion.sweepDirection(watts: 5.62))
        #expect(motion.branchScaleX == (topology == .adapterAndBatteryMerge ? -1 : 1))
        #expect(sweep * motion.branchScaleX == (direction == .rightToLeft ? -1 : 1))
        for watts: Double? in [nil, 0, -1, .nan, .infinity] {
            #expect(motion.sweepDirection(watts: watts) == nil)
        }
    }

    @Test(arguments: [ColorScheme.light, .dark]) @MainActor
    func powerFlowFillMovesSmoothlyAndKeepsItsColorWhenPaused(scheme: ColorScheme) throws {
        func colors(at time: TimeInterval, direction: CGFloat?) throws -> [NSColor] {
            let fill = PowerFlowFill(startTint: .orange, endTint: .cyan, direction: direction, time: time)
            let renderer = ImageRenderer(content: fill.frame(width: 160, height: 32).environment(\.colorScheme, scheme))
            let bitmap = NSBitmapImageRep(cgImage: try #require(renderer.cgImage))
            return try (0..<160).map { column in
                try #require(bitmap.colorAt(x: column, y: 16)?.usingColorSpace(.sRGB))
            }
        }

        let start = try colors(at: 0, direction: 1)
        let forward = try colors(at: 0.8, direction: 1)
        let reverse = try colors(at: 0.8, direction: -1)
        for frame in [start, forward, reverse] {
            #expect(frame.allSatisfy { abs($0.alphaComponent - start[0].alphaComponent) < 0.01 },
                    "A moving opacity peak looks like a separate beam of light")
            let visibleRed = frame.map { $0.redComponent * $0.alphaComponent }
            #expect(zip(visibleRed, visibleRed.dropFirst()).allSatisfy { abs($0 - $1) < 0.04 })
            #expect(frame[0].redComponent > frame[159].redComponent, "Keep the source and destination colors anchored")
        }
        #expect(forward[120].redComponent > start[120].redComponent + 0.12)
        #expect(reverse[40].redComponent > start[40].redComponent + 0.12)
        #expect(forward[120].redComponent > reverse[120].redComponent + 0.25)
        let wrap = try colors(at: 3.199, direction: 1)
        #expect(zip(start, wrap).allSatisfy { abs($0.redComponent - $1.redComponent) < 0.02 })

        let paused = try colors(at: 0, direction: nil)
        #expect(paused.allSatisfy { (0.30...0.34).contains($0.alphaComponent) })
        #expect(try colors(at: 0.8, direction: nil) == paused)
    }

    @Test
    func onlyMeasuredBranchesCarryMotion() {
        var battery = BatterySnapshot(level: 0.5, isCharging: false, isPluggedIn: true, isCharged: false,
                                      timeRemainingMinutes: nil, adapterRatedWatts: 85,
                                      systemLoadWatts: 20, batteryFlowWatts: -20)
        let merge = LocalPowerFlowPresentation(battery: battery)
        let motion = PowerFlowMotion(topology: merge.topology, layoutDirection: .leftToRight,
                                     isInViewport: true, reduceMotion: false)
        #expect(merge.inputWatts == 85)
        #expect(merge.upperFraction == 0.5)
        #expect(motion.sweepDirection(watts: merge.branchWatts.upper) == nil)
        #expect(motion.sweepDirection(watts: merge.branchWatts.lower) != nil)

        battery.isCharging = true
        battery.batteryFlowWatts = 20
        battery.systemLoadWatts = 0
        let split = LocalPowerFlowPresentation(battery: battery)
        #expect(split.branchWatts.upper == 20)
        #expect(split.branchWatts.lower == 0)
        #expect(split.upperFraction == 0.65)
    }

    @Test(arguments: [false, true])
    func powerFlowRequiresVisibleAreaAndMotionPermission(reduceMotion: Bool) {
        let size = CGSize(width: 430, height: 176)
        for y in [-401, -400, -399, 0, 175, 176, 177] {
            let viewport = CGRect(x: 0, y: y, width: 430, height: 400)
            let visible = PowerFlowMotion.isVisible(size: size, in: viewport)
            let motion = PowerFlowMotion(topology: .batteryToMac, layoutDirection: .leftToRight,
                                         isInViewport: visible, reduceMotion: reduceMotion)
            let shouldRun = !reduceMotion && y > -400 && y < 176
            #expect(motion.isEnabled == shouldRun)
            #expect((motion.sweepDirection(watts: 12) != nil) == shouldRun)
        }
        #expect(!PowerFlowMotion.isVisible(size: size, in: nil))
        #expect(!PowerFlowMotion.isVisible(size: size, in: .zero))
    }

    @Test
    func intermediateBranchGeometryMovesTheJunctionAndPreservesTheGap() {
        let rect = CGRect(x: 0, y: 0, width: 320, height: 176)
        var upper = PowerBranchLaneShape(lane: .upper, upperFraction: 0.35)
        var lower = PowerBranchLaneShape(lane: .lower, upperFraction: 0.35)
        let nearJunction = CGPoint(x: 12, y: 72)
        #expect(!upper.path(in: rect).contains(nearJunction))
        #expect(lower.path(in: rect).contains(nearJunction))
        upper.animatableData = 0.5
        lower.animatableData = 0.5
        #expect(upper.path(in: rect).contains(nearJunction))
        #expect(!lower.path(in: rect).contains(nearJunction))
        let gap = CGPoint(x: 300, y: rect.midY)
        #expect(!upper.path(in: rect).contains(gap))
        #expect(!lower.path(in: rect).contains(gap))
    }

    @Test
    func displaysBatteryHistoryWhileRunningOnBattery() {
        let now = Date(timeIntervalSince1970: 10_000)
        let snapshot = BatterySnapshot(
            level: 0.59,
            isCharging: false,
            isPluggedIn: false,
            isCharged: false,
            timeRemainingMinutes: 180
        )

        let presentation = BatteryHistoryPresentation(
            battery: snapshot,
            lastUnpluggedAt: now.addingTimeInterval(-65 * 60),
            now: now
        )

        #expect(presentation.text == "已脱电使用 1小时5分")
    }

    @Test
    func hidesBatteryHistoryWheneverExternalPowerIsConnected() {
        let now = Date(timeIntervalSince1970: 11_000)
        let lastUnpluggedAt = now.addingTimeInterval(-3_600)

        let charging = BatterySnapshot(
            level: 0.8,
            isCharging: true,
            isPluggedIn: true,
            isCharged: false,
            timeRemainingMinutes: 30
        )
        let pluggedInAndFull = BatterySnapshot(
            level: 1,
            isCharging: false,
            isPluggedIn: true,
            isCharged: true,
            timeRemainingMinutes: nil
        )

        #expect(
            BatteryHistoryPresentation(
                battery: charging,
                lastUnpluggedAt: lastUnpluggedAt,
                now: now
            ).text == nil
        )
        #expect(
            BatteryHistoryPresentation(
                battery: pluggedInAndFull,
                lastUnpluggedAt: lastUnpluggedAt,
                now: now
            ).text == nil
        )
    }

    @Test
    func displaysAvailableBatteryHistoryWhenTimestampIsMissing() {
        let now = Date(timeIntervalSince1970: 12_000)
        let snapshot = BatterySnapshot(
            level: 0.5,
            isCharging: false,
            isPluggedIn: false,
            isCharged: false,
            timeRemainingMinutes: 120
        )

        let onlyUnplugged = BatteryHistoryPresentation(
            battery: snapshot,
            lastUnpluggedAt: now.addingTimeInterval(-60),
            now: now
        )
        let noHistory = BatteryHistoryPresentation(
            battery: snapshot,
            lastUnpluggedAt: nil,
            now: now
        )

        #expect(onlyUnplugged.text == "已脱电使用 1分钟")
        #expect(noHistory.text == nil)
    }
}
