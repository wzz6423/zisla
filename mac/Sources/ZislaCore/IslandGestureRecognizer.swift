import CoreGraphics
import Foundation

public enum IslandScrollPhase: Equatable, Sendable {
    case none
    case began
    case changed
    case ended
    case cancelled
}

public enum IslandGestureDirection: Equatable, Sendable {
    case up
    case down
    case previous
    case next
}

public struct IslandGestureConfiguration: Equatable, Sendable {
    public var triggerThreshold: CGFloat
    public var axisDominanceRatio: CGFloat
    public var cooldownInterval: TimeInterval

    public init(
        triggerThreshold: CGFloat = 32,
        axisDominanceRatio: CGFloat = 1.35,
        cooldownInterval: TimeInterval = 0.25
    ) {
        self.triggerThreshold = max(1, triggerThreshold)
        self.axisDominanceRatio = max(1, axisDominanceRatio)
        self.cooldownInterval = max(0, cooldownInterval)
    }

    public static let `default` = IslandGestureConfiguration()
}

/// Pure state machine that classifies phase-based trackpad two-finger scroll/swipe events
/// into discrete island gestures while ignoring momentum, discrete wheels, and diagonal drift.
public struct IslandGestureRecognizer: Sendable {
    public let configuration: IslandGestureConfiguration
    private var isTracking = false
    private var hasTriggered = false
    private var accumulatedX: CGFloat = 0
    private var accumulatedY: CGFloat = 0
    private var lastTriggerTime: TimeInterval?

    public init(configuration: IslandGestureConfiguration = .default) {
        self.configuration = configuration
    }

    public mutating func reset() {
        isTracking = false
        hasTriggered = false
        accumulatedX = 0
        accumulatedY = 0
        lastTriggerTime = nil
    }

    public mutating func consume(
        deltaX: CGFloat,
        deltaY: CGFloat,
        phase: IslandScrollPhase,
        isMomentum: Bool,
        isDirectionInvertedFromDevice: Bool = true,
        isRightToLeft: Bool = false,
        timestamp: TimeInterval
    ) -> IslandGestureDirection? {
        guard !isMomentum else { return nil }

        switch phase {
        case .none:
            return nil
        case .ended, .cancelled:
            isTracking = false
            hasTriggered = false
            accumulatedX = 0
            accumulatedY = 0
            return nil
        case .began:
            isTracking = true
            hasTriggered = false
            accumulatedX = 0
            accumulatedY = 0
        case .changed:
            guard isTracking, !hasTriggered else { return nil }
        }

        // Convert raw scroll deltas into physical finger movement direction.
        let sign: CGFloat = isDirectionInvertedFromDevice ? 1 : -1
        accumulatedX += deltaX * sign
        accumulatedY += deltaY * sign

        let absX = abs(accumulatedX)
        let absY = abs(accumulatedY)
        let dominant = max(absX, absY)
        guard dominant >= configuration.triggerThreshold else { return nil }

        if let lastTriggerTime,
           timestamp >= lastTriggerTime,
           timestamp - lastTriggerTime < configuration.cooldownInterval {
            // Latch until gesture end so a cooled-down swipe does not fire late mid-gesture.
            hasTriggered = true
            return nil
        }

        let direction: IslandGestureDirection
        if absX >= absY * configuration.axisDominanceRatio {
            let swipedRight = accumulatedX > 0
            if isRightToLeft {
                direction = swipedRight ? .next : .previous
            } else {
                direction = swipedRight ? .previous : .next
            }
        } else if absY >= absX * configuration.axisDominanceRatio {
            direction = accumulatedY > 0 ? .down : .up
        } else {
            return nil
        }

        hasTriggered = true
        lastTriggerTime = timestamp
        return direction
    }
}

public enum IslandGestureZone: Equatable, Sendable {
    case collapsed
    case expandedHeader
    case expandedBody
}

public struct IslandGestureTarget: Equatable, Sendable {
    public var zone: IslandGestureZone
    public var canScrollVertically: Bool
    public var canScrollHorizontally: Bool
    public var isInteractiveControl: Bool
    public var hasDismissibleNotice: Bool
    public var hasMediaControls: Bool

    public init(
        zone: IslandGestureZone,
        canScrollVertically: Bool = false,
        canScrollHorizontally: Bool = false,
        isInteractiveControl: Bool = false,
        hasDismissibleNotice: Bool = false,
        hasMediaControls: Bool = false
    ) {
        self.zone = zone
        self.canScrollVertically = canScrollVertically
        self.canScrollHorizontally = canScrollHorizontally
        self.isInteractiveControl = isInteractiveControl
        self.hasDismissibleNotice = hasDismissibleNotice
        self.hasMediaControls = hasMediaControls
    }
}

public enum IslandGestureHorizontalStep: Equatable, Sendable {
    case previous
    case next
}

public enum IslandGestureAction: Equatable, Sendable {
    case expand
    case collapse
    case switchModule(IslandGestureHorizontalStep)
    case mediaTrack(IslandGestureHorizontalStep)
    case dismissNotice
}

public enum IslandGestureRouter {
    public static func resolve(
        direction: IslandGestureDirection,
        target: IslandGestureTarget,
        settings: FeatureSettings
    ) -> IslandGestureAction? {
        guard !target.isInteractiveControl else { return nil }

        switch target.zone {
        case .collapsed:
            switch direction {
            case .down:
                return settings.islandGestureExpandCollapseEnabled ? .expand : nil
            case .up:
                return nil
            case .previous, .next:
                if target.hasDismissibleNotice && settings.islandGestureNoticeDismissEnabled {
                    return .dismissNotice
                }
                if target.hasMediaControls && settings.islandGestureMediaSwipeEnabled {
                    return .mediaTrack(direction == .next ? .next : .previous)
                }
                return nil
            }

        case .expandedHeader:
            switch direction {
            case .up:
                return settings.islandGestureExpandCollapseEnabled ? .collapse : nil
            case .down:
                return nil
            case .previous, .next:
                guard settings.islandGestureModuleSwipeEnabled, !target.canScrollHorizontally else {
                    return nil
                }
                return .switchModule(direction == .next ? .next : .previous)
            }

        case .expandedBody:
            // Never hijack vertical scrolling inside scrollable module content — under natural
            // scrolling, swiping fingers up at minY == 0 scrolls further down into the list.
            if direction == .up,
               settings.islandGestureExpandCollapseEnabled,
               !target.canScrollVertically {
                return .collapse
            }
            return nil
        }
    }
}
