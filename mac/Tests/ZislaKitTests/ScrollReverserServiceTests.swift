import CoreGraphics
import Foundation
import Testing
@testable import ZislaKit

struct ScrollReverserServiceTests {
    @Test
    func transformAppliesAllFourDeviceAxisCombinationsIndependently() {
        let discrete = ScrollEventDeltas(
            isContinuous: false,
            verticalLine: 3,
            horizontalLine: -2,
            verticalPoint: 30,
            horizontalPoint: -20,
            verticalFixedPoint: 196_608,
            horizontalFixedPoint: -131_072
        )
        let continuous = ScrollEventDeltas(
            isContinuous: true,
            scrollPhase: 2,
            verticalLine: 5,
            horizontalLine: -4,
            verticalPoint: 50,
            horizontalPoint: -40,
            verticalFixedPoint: 327_680,
            horizontalFixedPoint: -262_144
        )

        let cases: [(ScrollReverserConfiguration, ScrollEventDeltas, ScrollEventDeltas?)] = [
            (
                ScrollReverserConfiguration(reverseMouseVertical: true, reverseMouseHorizontal: false, reverseTrackpadVertical: false, reverseTrackpadHorizontal: false),
                discrete,
                ScrollEventDeltas(isContinuous: false, verticalLine: -3, horizontalLine: -2, verticalPoint: -30, horizontalPoint: -20, verticalFixedPoint: -196_608, horizontalFixedPoint: -131_072)
            ),
            (
                ScrollReverserConfiguration(reverseMouseVertical: false, reverseMouseHorizontal: true, reverseTrackpadVertical: false, reverseTrackpadHorizontal: false),
                discrete,
                ScrollEventDeltas(isContinuous: false, verticalLine: 3, horizontalLine: 2, verticalPoint: 30, horizontalPoint: 20, verticalFixedPoint: 196_608, horizontalFixedPoint: 131_072)
            ),
            (
                ScrollReverserConfiguration(reverseMouseVertical: true, reverseMouseHorizontal: true, reverseTrackpadVertical: false, reverseTrackpadHorizontal: false),
                continuous,
                nil
            ),
            (
                ScrollReverserConfiguration(reverseMouseVertical: false, reverseMouseHorizontal: false, reverseTrackpadVertical: true, reverseTrackpadHorizontal: false),
                continuous,
                ScrollEventDeltas(isContinuous: true, scrollPhase: 2, verticalLine: -5, horizontalLine: -4, verticalPoint: -50, horizontalPoint: -40, verticalFixedPoint: -327_680, horizontalFixedPoint: -262_144)
            ),
            (
                ScrollReverserConfiguration(reverseMouseVertical: false, reverseMouseHorizontal: false, reverseTrackpadVertical: false, reverseTrackpadHorizontal: true),
                continuous,
                ScrollEventDeltas(isContinuous: true, scrollPhase: 2, verticalLine: 5, horizontalLine: 4, verticalPoint: 50, horizontalPoint: 40, verticalFixedPoint: 327_680, horizontalFixedPoint: 262_144)
            ),
            (
                ScrollReverserConfiguration(reverseMouseVertical: false, reverseMouseHorizontal: false, reverseTrackpadVertical: true, reverseTrackpadHorizontal: true),
                discrete,
                nil
            ),
        ]

        for (config, input, expected) in cases {
            #expect(
                ScrollReverserTransform.transform(
                    input,
                    configuration: config,
                    frontmostBundleIdentifier: "com.apple.Safari"
                ) == expected
            )
        }
    }

    @Test
    func transformHandlesZeroAndMinIntegerOverflowSafely() {
        let deltas = ScrollEventDeltas(
            isContinuous: false,
            verticalLine: .min,
            horizontalLine: 0,
            verticalPoint: .min,
            horizontalPoint: 0,
            verticalFixedPoint: 0,
            horizontalFixedPoint: .min
        )
        let config = ScrollReverserConfiguration(
            reverseMouseVertical: true,
            reverseMouseHorizontal: true
        )
        let transformed = ScrollReverserTransform.transform(
            deltas,
            configuration: config,
            frontmostBundleIdentifier: nil
        )
        #expect(transformed == ScrollEventDeltas(
            isContinuous: false,
            verticalLine: .max,
            horizontalLine: 0,
            verticalPoint: .max,
            horizontalPoint: 0,
            verticalFixedPoint: 0,
            horizontalFixedPoint: .max
        ))
        #expect(ScrollReverserTransform.negate(Int64(0)) == 0)
        #expect(ScrollReverserTransform.negate(Int32(0)) == 0)
    }

    @Test
    func transformReturnsNilForZeroDeltaEventsOnEnabledAxes() {
        let verticalOnly = ScrollReverserConfiguration(reverseMouseVertical: true, reverseMouseHorizontal: false)
        let bothAxes = ScrollReverserConfiguration(reverseMouseVertical: true, reverseMouseHorizontal: true)
        let trackpadVertical = ScrollReverserConfiguration(reverseMouseVertical: false, reverseTrackpadVertical: true)

        let phaseEnd = ScrollEventDeltas(isContinuous: true, scrollPhase: 4, momentumPhase: 0)
        let momentumEnd = ScrollEventDeltas(isContinuous: true, scrollPhase: 0, momentumPhase: 3)
        let syntheticZero = ScrollEventDeltas(isContinuous: false)
        let horizontalOnlyDelta = ScrollEventDeltas(isContinuous: false, horizontalLine: 2, horizontalPoint: 20, horizontalFixedPoint: 131_072)

        #expect(ScrollReverserTransform.transform(phaseEnd, configuration: trackpadVertical, frontmostBundleIdentifier: nil) == nil)
        #expect(ScrollReverserTransform.transform(momentumEnd, configuration: trackpadVertical, frontmostBundleIdentifier: nil) == nil)
        #expect(ScrollReverserTransform.transform(syntheticZero, configuration: bothAxes, frontmostBundleIdentifier: nil) == nil)
        #expect(ScrollReverserTransform.transform(horizontalOnlyDelta, configuration: verticalOnly, frontmostBundleIdentifier: nil) == nil)

        let reversedHorizontal = ScrollReverserTransform.transform(horizontalOnlyDelta, configuration: bothAxes, frontmostBundleIdentifier: nil)
        #expect(reversedHorizontal?.horizontalLine == -2)
        #expect(reversedHorizontal?.horizontalPoint == -20)
        #expect(reversedHorizontal?.horizontalFixedPoint == -131_072)
        #expect(reversedHorizontal?.verticalLine == 0)
    }

    @Test
    func transformRespectsCaseInsensitiveExcludedBundleIDs() {
        let config = ScrollReverserConfiguration(
            reverseMouseVertical: true,
            excludedBundleIDs: ["  Com.Example.CAD "]
        )
        let deltas = ScrollEventDeltas(isContinuous: false, verticalLine: 4, verticalPoint: 40, verticalFixedPoint: 262_144)
        #expect(ScrollReverserTransform.transform(deltas, configuration: config, frontmostBundleIdentifier: "com.example.cad") == nil)
        #expect(ScrollReverserTransform.transform(deltas, configuration: config, frontmostBundleIdentifier: " COM.EXAMPLE.CAD ") == nil)
        #expect(ScrollReverserTransform.transform(deltas, configuration: config, frontmostBundleIdentifier: "com.example.other")?.verticalLine == -4)
    }

    @Test
    func smoothScrollMouseIsClassifiedAsMouseAndPhasedEventsAsTrackpad() throws {
        let mouseOnlyConfig = ScrollReverserConfiguration(
            reverseMouseVertical: true,
            reverseMouseHorizontal: false,
            reverseTrackpadVertical: false,
            reverseTrackpadHorizontal: false
        )
        let trackpadOnlyConfig = ScrollReverserConfiguration(
            reverseMouseVertical: false,
            reverseMouseHorizontal: false,
            reverseTrackpadVertical: true,
            reverseTrackpadHorizontal: false
        )

        let smoothMouse = ScrollEventDeltas(isContinuous: true, scrollPhase: 0, momentumPhase: 0, verticalLine: 4, verticalPoint: 40)
        #expect(!smoothMouse.isTrackpadScroll)
        #expect(ScrollReverserTransform.transform(smoothMouse, configuration: mouseOnlyConfig, frontmostBundleIdentifier: nil)?.verticalPoint == -40)
        #expect(ScrollReverserTransform.transform(smoothMouse, configuration: trackpadOnlyConfig, frontmostBundleIdentifier: nil) == nil)

        let activeTrackpad = ScrollEventDeltas(isContinuous: true, scrollPhase: 2, momentumPhase: 0, verticalLine: 4, verticalPoint: 40)
        #expect(activeTrackpad.isTrackpadScroll)
        #expect(ScrollReverserTransform.transform(activeTrackpad, configuration: mouseOnlyConfig, frontmostBundleIdentifier: nil) == nil)
        #expect(ScrollReverserTransform.transform(activeTrackpad, configuration: trackpadOnlyConfig, frontmostBundleIdentifier: nil)?.verticalPoint == -40)

        let momentumTrackpad = ScrollEventDeltas(isContinuous: true, scrollPhase: 0, momentumPhase: 2, verticalLine: 4, verticalPoint: 40)
        #expect(momentumTrackpad.isTrackpadScroll)
        #expect(ScrollReverserTransform.transform(momentumTrackpad, configuration: mouseOnlyConfig, frontmostBundleIdentifier: nil) == nil)
        #expect(ScrollReverserTransform.transform(momentumTrackpad, configuration: trackpadOnlyConfig, frontmostBundleIdentifier: nil)?.verticalPoint == -40)

        let cgEvent = try #require(
            CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 1, wheel1: 8, wheel2: 0, wheel3: 0)
        )
        cgEvent.setIntegerValueField(.scrollWheelEventIsContinuous, value: 1)
        cgEvent.setIntegerValueField(.scrollWheelEventScrollPhase, value: 0)
        cgEvent.setIntegerValueField(.scrollWheelEventMomentumPhase, value: 3)
        let parsed = ScrollEventDeltas(event: cgEvent)
        #expect(parsed.scrollPhase == 0)
        #expect(parsed.momentumPhase == 3)
        #expect(parsed.isTrackpadScroll)
    }

    @Test
    func cachedActiveApplicationUpdatesExcludedMatchingWithoutQueryingFrontmostOnTapCallback() throws {
        let tracker = PortInvalidationTracker()
        let port = try makeTrackedMachPort(tracker: tracker)
        defer { CFMachPortInvalidate(port) }

        var frontmostQueries = 0
        var removedObservers = 0
        var notifyAppChange: ((String?) -> Void)?
        let observerToken = NSObject()

        let service = ScrollReverserService(
            configuration: ScrollReverserConfiguration(
                reverseMouseVertical: true,
                excludedBundleIDs: ["com.example.excluded"]
            ),
            backend: .init(
                currentPermissions: { ScrollReverserPermissions(accessibility: true) },
                createEventTap: { _, _ in port },
                createRunLoopSource: { CFMachPortCreateRunLoopSource(kCFAllocatorDefault, $0, 0) },
                addRunLoopSource: { _ in },
                removeRunLoopSource: { _ in },
                enableTap: { _, _ in },
                invalidatePort: { CFMachPortInvalidate($0) },
                frontmostBundleIdentifier: {
                    frontmostQueries += 1
                    return "com.apple.Safari"
                },
                observeActiveApplication: { handler in
                    notifyAppChange = handler
                    return observerToken
                },
                removeObserver: { token in
                    if (token as AnyObject) === observerToken {
                        removedObservers += 1
                    }
                    notifyAppChange = nil
                }
            )
        )

        #expect(service.start() == .running)
        #expect(frontmostQueries == 1)

        let deltas = ScrollEventDeltas(isContinuous: false, verticalLine: 3)
        #expect(service.handleTapEvent(type: .scrollWheel, deltas: deltas)?.verticalLine == -3)

        notifyAppChange?("COM.EXAMPLE.EXCLUDED")
        #expect(service.handleTapEvent(type: .scrollWheel, deltas: deltas) == nil)

        notifyAppChange?("com.apple.Finder")
        #expect(service.handleTapEvent(type: .scrollWheel, deltas: deltas)?.verticalLine == -3)
        #expect(frontmostQueries == 1)

        service.stop()
        #expect(removedObservers == 1)
    }

    @Test
    func targetPIDOverridesFrontmostExclusionAndTracksLaunchTerminateLifecycle() throws {
        let tracker = PortInvalidationTracker()
        let port = try makeTrackedMachPort(tracker: tracker)
        defer { CFMachPortInvalidate(port) }

        var frontmostQueries = 0
        var runningAppQueries = 0
        var removedTokens: [ObjectIdentifier] = []
        var notifyActive: ((String?) -> Void)?
        var notifyLaunch: ((pid_t, String?) -> Void)?
        var notifyTerminate: ((pid_t) -> Void)?
        let activeToken = NSObject()
        let launchToken = NSObject()
        let terminateToken = NSObject()

        let service = ScrollReverserService(
            configuration: ScrollReverserConfiguration(
                reverseMouseVertical: true,
                excludedBundleIDs: ["com.example.excluded"]
            ),
            backend: .init(
                currentPermissions: { ScrollReverserPermissions(accessibility: true) },
                createEventTap: { _, _ in port },
                createRunLoopSource: { CFMachPortCreateRunLoopSource(kCFAllocatorDefault, $0, 0) },
                addRunLoopSource: { _ in },
                removeRunLoopSource: { _ in },
                enableTap: { _, _ in },
                invalidatePort: { CFMachPortInvalidate($0) },
                frontmostBundleIdentifier: {
                    frontmostQueries += 1
                    return "com.apple.Safari"
                },
                runningApplications: {
                    runningAppQueries += 1
                    return [
                        101: "com.apple.Safari",
                        202: "COM.EXAMPLE.EXCLUDED",
                    ]
                },
                observeActiveApplication: { handler in
                    notifyActive = handler
                    return activeToken
                },
                observeApplicationLaunch: { handler in
                    notifyLaunch = handler
                    return launchToken
                },
                observeApplicationTerminate: { handler in
                    notifyTerminate = handler
                    return terminateToken
                },
                removeObserver: { token in
                    removedTokens.append(ObjectIdentifier(token as AnyObject))
                }
            )
        )

        #expect(service.start() == .running)
        #expect(frontmostQueries == 1)
        #expect(runningAppQueries == 1)

        let deltas = ScrollEventDeltas(isContinuous: false, verticalLine: 3, verticalPoint: 30, verticalFixedPoint: 196_608)

        // Excluded unfocused target window overrides non-excluded frontmost app.
        #expect(service.handleTapEvent(type: .scrollWheel, deltas: deltas, targetPID: 202) == nil)

        // Non-excluded unfocused target window overrides excluded frontmost app.
        notifyActive?("com.example.excluded")
        #expect(service.handleTapEvent(type: .scrollWheel, deltas: deltas, targetPID: 101)?.verticalLine == -3)

        // Fallback to cached frontmost app when targetPID <= 0 or unknown.
        #expect(service.handleTapEvent(type: .scrollWheel, deltas: deltas, targetPID: 0) == nil)
        #expect(service.handleTapEvent(type: .scrollWheel, deltas: deltas, targetPID: -1) == nil)
        #expect(service.handleTapEvent(type: .scrollWheel, deltas: deltas, targetPID: 99999) == nil)

        notifyActive?("com.apple.Finder")
        #expect(service.handleTapEvent(type: .scrollWheel, deltas: deltas, targetPID: 99999)?.verticalLine == -3)

        // Launch adds excluded PID; terminate removes it and falls back to frontmost.
        notifyLaunch?(303, "com.example.excluded")
        #expect(service.handleTapEvent(type: .scrollWheel, deltas: deltas, targetPID: 303) == nil)
        notifyTerminate?(303)
        #expect(service.handleTapEvent(type: .scrollWheel, deltas: deltas, targetPID: 303)?.verticalLine == -3)

        // Reusing a PID with a nil bundle ID removes its stale excluded mapping.
        notifyLaunch?(202, nil)
        #expect(service.handleTapEvent(type: .scrollWheel, deltas: deltas, targetPID: 202)?.verticalLine == -3)

        // Live CGEvent reads .eventTargetUnixProcessID directly without extra IPC.
        let event = try #require(
            CGEvent(scrollWheelEvent2Source: nil, units: .line, wheelCount: 1, wheel1: 3, wheel2: 0, wheel3: 0)
        )
        event.setIntegerValueField(.eventTargetUnixProcessID, value: 404)
        notifyLaunch?(404, "com.example.excluded")
        service.handleLiveEvent(type: .scrollWheel, event: event)
        #expect(event.getIntegerValueField(.scrollWheelEventDeltaAxis1) == 3)

        notifyTerminate?(404)
        service.handleLiveEvent(type: .scrollWheel, event: event)
        #expect(event.getIntegerValueField(.scrollWheelEventDeltaAxis1) == -3)

        // Zero-delta phase-end live event stays untouched.
        let zeroEvent = try #require(
            CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 1, wheel1: 0, wheel2: 0, wheel3: 0)
        )
        zeroEvent.setIntegerValueField(.scrollWheelEventIsContinuous, value: 1)
        zeroEvent.setIntegerValueField(.scrollWheelEventScrollPhase, value: 4)
        service.handleLiveEvent(type: .scrollWheel, event: zeroEvent)
        #expect(zeroEvent.getIntegerValueField(.scrollWheelEventDeltaAxis1) == 0)
        #expect(zeroEvent.getIntegerValueField(.scrollWheelEventPointDeltaAxis1) == 0)
        #expect(zeroEvent.getIntegerValueField(.scrollWheelEventFixedPtDeltaAxis1) == 0)

        #expect(frontmostQueries == 1)
        #expect(runningAppQueries == 1)

        service.stop()
        #expect(removedTokens.count == 3)
        #expect(removedTokens.contains(ObjectIdentifier(activeToken)))
        #expect(removedTokens.contains(ObjectIdentifier(launchToken)))
        #expect(removedTokens.contains(ObjectIdentifier(terminateToken)))
    }

    @Test
    func concurrentConfigurationAndActiveAppUpdatesRemainSafeDuringTapHandling() async throws {
        let tracker = PortInvalidationTracker()
        let port = try makeTrackedMachPort(tracker: tracker)
        defer { CFMachPortInvalidate(port) }

        let service = ScrollReverserService(
            configuration: ScrollReverserConfiguration(
                reverseMouseVertical: true,
                excludedBundleIDs: ["com.example.excluded"]
            ),
            backend: .init(
                currentPermissions: { ScrollReverserPermissions(accessibility: true) },
                createEventTap: { _, _ in port },
                createRunLoopSource: { CFMachPortCreateRunLoopSource(kCFAllocatorDefault, $0, 0) },
                addRunLoopSource: { _ in },
                removeRunLoopSource: { _ in },
                enableTap: { _, _ in },
                invalidatePort: { CFMachPortInvalidate($0) },
                frontmostBundleIdentifier: { "com.apple.Safari" }
            )
        )
        #expect(service.start() == .running)
        defer { service.stop() }

        let deltas = ScrollEventDeltas(isContinuous: false, verticalLine: 2)
        await withTaskGroup(of: Void.self) { group in
            group.addTask {
                for index in 0..<500 {
                    service.updateConfiguration(
                        ScrollReverserConfiguration(
                            reverseMouseVertical: index.isMultiple(of: 2),
                            excludedBundleIDs: ["com.example.excluded"]
                        )
                    )
                }
            }
            group.addTask {
                for index in 0..<500 {
                    service.updateActiveBundleIdentifier(
                        index.isMultiple(of: 3) ? "com.example.excluded" : "com.apple.Safari"
                    )
                }
            }
            group.addTask {
                for _ in 0..<500 {
                    let result = service.handleTapEvent(type: .scrollWheel, deltas: deltas)
                    #expect(result == nil || result?.verticalLine == -2)
                }
            }
        }
    }

    @Test
    func applyUpdatesCGEventDeltasWithoutClobberingUntouchedAxis() throws {
        let event = try #require(
            CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 2, wheel1: 12, wheel2: 7, wheel3: 0)
        )
        event.setIntegerValueField(.scrollWheelEventIsContinuous, value: 0)
        event.setIntegerValueField(.scrollWheelEventDeltaAxis1, value: 3)
        event.setIntegerValueField(.scrollWheelEventDeltaAxis2, value: 2)
        event.setIntegerValueField(.scrollWheelEventPointDeltaAxis1, value: 30)
        event.setIntegerValueField(.scrollWheelEventPointDeltaAxis2, value: 20)
        event.setIntegerValueField(.scrollWheelEventFixedPtDeltaAxis1, value: 196_608)
        event.setIntegerValueField(.scrollWheelEventFixedPtDeltaAxis2, value: 131_072)

        let config = ScrollReverserConfiguration(reverseMouseVertical: true, reverseMouseHorizontal: false)
        let original = ScrollEventDeltas(event: event)
        let transformed = try #require(
            ScrollReverserTransform.transform(original, configuration: config, frontmostBundleIdentifier: "com.apple.Finder")
        )
        ScrollReverserTransform.apply(transformed, to: event, axes: config.axesToReverse(for: original))

        let result = ScrollEventDeltas(event: event)
        #expect(result.verticalLine == -3)
        #expect(result.verticalPoint == -30)
        #expect(result.verticalFixedPoint == -196_608)
        #expect(result.horizontalLine == 2)
        #expect(result.horizontalPoint == 20)
        #expect(result.horizontalFixedPoint == 131_072)
    }

    @Test
    func applyPreservesFractionalFixedPointPrecisionAndHandlesHorizontalShiftWheel() throws {
        let fractionalEvent = try #require(
            CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 1, wheel1: 0, wheel2: 0, wheel3: 0)
        )
        fractionalEvent.setIntegerValueField(.scrollWheelEventIsContinuous, value: 1)
        fractionalEvent.setIntegerValueField(.scrollWheelEventDeltaAxis1, value: 0)
        fractionalEvent.setIntegerValueField(.scrollWheelEventFixedPtDeltaAxis1, value: -16_384)
        fractionalEvent.setIntegerValueField(.scrollWheelEventPointDeltaAxis1, value: -1)
        let mouseVertical = ScrollReverserConfiguration(reverseMouseVertical: true, reverseMouseHorizontal: false)
        let fractionalOriginal = ScrollEventDeltas(event: fractionalEvent)
        let fractionalTransformed = try #require(
            ScrollReverserTransform.transform(fractionalOriginal, configuration: mouseVertical, frontmostBundleIdentifier: nil)
        )
        ScrollReverserTransform.apply(fractionalTransformed, to: fractionalEvent, axes: (vertical: true, horizontal: false))
        #expect(fractionalEvent.getIntegerValueField(.scrollWheelEventFixedPtDeltaAxis1) == 16_384)
        #expect(fractionalEvent.getDoubleValueField(.scrollWheelEventFixedPtDeltaAxis1) == 0.25)
        #expect(fractionalEvent.getIntegerValueField(.scrollWheelEventPointDeltaAxis1) == 1)

        // Horizontal wheel / Shift+wheel carries deltas on Axis2 only.
        let horizontalEvent = try #require(
            CGEvent(scrollWheelEvent2Source: nil, units: .line, wheelCount: 2, wheel1: 0, wheel2: 4, wheel3: 0)
        )
        horizontalEvent.setIntegerValueField(.scrollWheelEventIsContinuous, value: 0)
        horizontalEvent.setIntegerValueField(.scrollWheelEventDeltaAxis1, value: 0)
        horizontalEvent.setIntegerValueField(.scrollWheelEventDeltaAxis2, value: 4)
        horizontalEvent.setIntegerValueField(.scrollWheelEventFixedPtDeltaAxis1, value: 0)
        horizontalEvent.setIntegerValueField(.scrollWheelEventFixedPtDeltaAxis2, value: 262_144)
        horizontalEvent.setIntegerValueField(.scrollWheelEventPointDeltaAxis1, value: 0)
        horizontalEvent.setIntegerValueField(.scrollWheelEventPointDeltaAxis2, value: 40)
        let horizontalConfig = ScrollReverserConfiguration(reverseMouseVertical: false, reverseMouseHorizontal: true)
        let horizontalOriginal = ScrollEventDeltas(event: horizontalEvent)
        let horizontalTransformed = try #require(
            ScrollReverserTransform.transform(horizontalOriginal, configuration: horizontalConfig, frontmostBundleIdentifier: nil)
        )
        ScrollReverserTransform.apply(horizontalTransformed, to: horizontalEvent, axes: (vertical: false, horizontal: true))
        let horizontalResult = ScrollEventDeltas(event: horizontalEvent)
        #expect(horizontalResult.verticalLine == 0)
        #expect(horizontalResult.horizontalLine == -4)
        #expect(horizontalResult.horizontalFixedPoint == -262_144)
        #expect(horizontalResult.horizontalPoint == -40)
    }

    @Test
    func startRefusesWithoutAccessibilityPermissionAndDoesNotCreateTap() {
        var createdTap = false
        let service = ScrollReverserService(
            backend: .init(
                currentPermissions: { ScrollReverserPermissions(accessibility: false) },
                createEventTap: { _, _ in
                    createdTap = true
                    return nil
                },
                createRunLoopSource: { _ in nil },
                addRunLoopSource: { _ in },
                removeRunLoopSource: { _ in },
                enableTap: { _, _ in },
                invalidatePort: { _ in },
                frontmostBundleIdentifier: { nil }
            )
        )

        #expect(service.start() == .permissionRequired)
        #expect(!service.isRunning)
        #expect(!createdTap)
    }

    @Test
    func startReturnsFailedWhenEventTapCreationFails() {
        let service = ScrollReverserService(
            backend: .init(
                currentPermissions: { ScrollReverserPermissions(accessibility: true) },
                createEventTap: { _, _ in nil },
                createRunLoopSource: { _ in nil },
                addRunLoopSource: { _ in },
                removeRunLoopSource: { _ in },
                enableTap: { _, _ in },
                invalidatePort: { _ in },
                frontmostBundleIdentifier: { nil }
            )
        )

        #expect(service.start() == .failed)
        #expect(!service.isRunning)
    }

    @Test
    func startInvalidatesPortWhenRunLoopSourceCreationFails() throws {
        let tracker = PortInvalidationTracker()
        let port = try makeTrackedMachPort(tracker: tracker)
        defer { CFMachPortInvalidate(port) }

        var invalidatedCount = 0
        var addedSource = false
        let service = ScrollReverserService(
            backend: .init(
                currentPermissions: { ScrollReverserPermissions(accessibility: true) },
                createEventTap: { _, _ in port },
                createRunLoopSource: { _ in nil },
                addRunLoopSource: { _ in addedSource = true },
                removeRunLoopSource: { _ in },
                enableTap: { _, _ in },
                invalidatePort: {
                    invalidatedCount += 1
                    CFMachPortInvalidate($0)
                },
                frontmostBundleIdentifier: { nil }
            )
        )

        #expect(service.start() == .failed)
        #expect(!service.isRunning)
        #expect(!addedSource)
        #expect(invalidatedCount == 1)
        #expect(!CFMachPortIsValid(port))
        #expect(tracker.invalidationCount == 1)
    }

    @Test
    func stopAndDeinitDisableDetachAndInvalidatePortOnce() throws {
        let tracker = PortInvalidationTracker()
        let port = try makeTrackedMachPort(tracker: tracker)
        defer { CFMachPortInvalidate(port) }

        var enableStates: [Bool] = []
        var sourceEvents: [String] = []
        var invalidatedCount = 0

        let backend = ScrollReverserService.Backend(
            currentPermissions: { ScrollReverserPermissions(accessibility: true) },
            createEventTap: { _, _ in port },
            createRunLoopSource: { CFMachPortCreateRunLoopSource(kCFAllocatorDefault, $0, 0) },
            addRunLoopSource: { _ in sourceEvents.append("add") },
            removeRunLoopSource: { _ in sourceEvents.append("remove") },
            enableTap: { _, enabled in enableStates.append(enabled) },
            invalidatePort: {
                invalidatedCount += 1
                CFMachPortInvalidate($0)
            },
            frontmostBundleIdentifier: { "com.apple.Safari" }
        )

        do {
            let service = ScrollReverserService(backend: backend)
            #expect(service.start() == .running)
            #expect(service.start() == .running)
            #expect(service.isRunning)
            #expect(sourceEvents == ["add"])
            #expect(enableStates == [true])

            #expect(service.handleTapEvent(type: .tapDisabledByTimeout, deltas: ScrollEventDeltas(isContinuous: false)) == nil)
            #expect(service.handleTapEvent(type: .tapDisabledByUserInput, deltas: ScrollEventDeltas(isContinuous: false)) == nil)
            #expect(enableStates == [true, true, true])

            let reversed = service.handleTapEvent(
                type: .scrollWheel,
                deltas: ScrollEventDeltas(isContinuous: false, verticalLine: 2, verticalPoint: 20, verticalFixedPoint: 131_072)
            )
            #expect(reversed?.verticalLine == -2)
            #expect(service.handleTapEvent(type: .mouseMoved, deltas: ScrollEventDeltas(isContinuous: false, verticalLine: 2)) == nil)

            service.updateConfiguration(ScrollReverserConfiguration(reverseMouseVertical: false))
            #expect(service.handleTapEvent(type: .scrollWheel, deltas: ScrollEventDeltas(isContinuous: false, verticalLine: 2)) == nil)

            service.stop()
            service.stop()
            #expect(!service.isRunning)
            #expect(sourceEvents == ["add", "remove"])
            #expect(enableStates == [true, true, true, false])
            #expect(invalidatedCount == 1)
            #expect(!CFMachPortIsValid(port))
            #expect(tracker.invalidationCount == 1)
        }

        let deinitTracker = PortInvalidationTracker()
        let deinitPort = try makeTrackedMachPort(tracker: deinitTracker)
        defer { CFMachPortInvalidate(deinitPort) }
        var deinitEnableStates: [Bool] = []
        var deinitSourceEvents: [String] = []
        var deinitInvalidations = 0
        do {
            let service = ScrollReverserService(
                backend: .init(
                    currentPermissions: { ScrollReverserPermissions(accessibility: true) },
                    createEventTap: { _, _ in deinitPort },
                    createRunLoopSource: { CFMachPortCreateRunLoopSource(kCFAllocatorDefault, $0, 0) },
                    addRunLoopSource: { _ in deinitSourceEvents.append("add") },
                    removeRunLoopSource: { _ in deinitSourceEvents.append("remove") },
                    enableTap: { _, enabled in deinitEnableStates.append(enabled) },
                    invalidatePort: {
                        deinitInvalidations += 1
                        CFMachPortInvalidate($0)
                    },
                    frontmostBundleIdentifier: { nil }
                )
            )
            #expect(service.start() == .running)
        }

        #expect(deinitSourceEvents == ["add", "remove"])
        #expect(deinitEnableStates == [true, false])
        #expect(deinitInvalidations == 1)
        #expect(!CFMachPortIsValid(deinitPort))
        #expect(deinitTracker.invalidationCount == 1)
    }

    private func makeTrackedMachPort(tracker: PortInvalidationTracker) throws -> CFMachPort {
        var context = CFMachPortContext(
            version: 0,
            info: Unmanaged.passRetained(tracker).toOpaque(),
            retain: { pointer in
                guard let pointer else { return nil }
                _ = Unmanaged<PortInvalidationTracker>.fromOpaque(pointer).retain()
                return UnsafeRawPointer(pointer)
            },
            release: { pointer in
                guard let pointer else { return }
                Unmanaged<PortInvalidationTracker>.fromOpaque(pointer).release()
            },
            copyDescription: nil
        )
        let port = try #require(
            CFMachPortCreate(
                kCFAllocatorDefault,
                { _, _, _, _ in },
                &context,
                nil
            )
        )
        CFMachPortSetInvalidationCallBack(port) { _, info in
            guard let info else { return }
            Unmanaged<PortInvalidationTracker>.fromOpaque(info).takeUnretainedValue().invalidationCount += 1
        }
        return port
    }
}

private final class PortInvalidationTracker {
    var invalidationCount = 0
}
