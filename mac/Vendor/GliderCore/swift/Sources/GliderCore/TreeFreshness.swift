import ApplicationServices
import Foundation
// ---------------------------------------------------------------------------
// Round 10 phase 3: the live tree, kept fresh with an AXObserver.
//
// The front app's notifications (focus, window, value, layout changes)
// invalidate the cached walk; between notifications the walk is reused for
// up to `maxAgeMs`, so repeated requests in one conversation stop paying a
// full AX walk per request.
// ---------------------------------------------------------------------------
public final class TreeFreshness: @unchecked Sendable {
    /// A cached walk older than this is re-walked anyway when no AX
    /// notifications have been observed recently. When the app is actively
    /// changing (notifications arriving), we trust the observer and use a
    /// longer TTL — the observer will mark the cache stale on the next change.
    public static let maxAgeMsIdle: Double = 2000
    public static let maxAgeMsActive: Double = 10000

    private let lock = NSLock()
    private let observeLock = NSLock()
    private var cachedTree: LiveTree?
    /// The app the cached walk belongs to: another app's request never gets it.
    private var cachedPid: pid_t = 0
    private var webArea: AXRef?
    private let walker: @Sendable (pid_t, Int32?) throws -> LiveTree
    private var cachedAtMs: Double = 0
    private var stale = true
    private var observer: AXObserver?
    private var observedPid: pid_t = 0
    private var notificationCountValue = 0
    private var lastNotificationAtMs: Double?
    private var windowChange: (@Sendable () -> Void)?

    /// Called on the main thread when another window of the observed app gets
    /// the focus.
    public var onWindowChange: (@Sendable () -> Void)? {
        get { lock.lock(); defer { lock.unlock() }; return windowChange }
        set { lock.lock(); defer { lock.unlock() }; windowChange = newValue }
    }

    public init() {
        walker = { try GliderCore.liveTree(excludePid: $1, frontPid: $0) }
    }

    /// Tests: a scripted walk instead of the live AX tree.
    init(walker: @escaping @Sendable (pid_t, Int32?) throws -> LiveTree) {
        self.walker = walker
    }

    /// Walk and cache. A change that arrives while the walk runs may or may
    /// not be in its result, so such a walk is returned but stays stale. The
    /// cache is keyed by the app the walk actually read.
    private func walkAndCache(
        frontPid: pid_t, excludePid: Int32?
    ) throws -> (tree: LiveTree, walkMs: Double) {
        lock.lock()
        let changesBefore = notificationCountValue
        lock.unlock()
        let startedMs = Self.uptimeMs()
        let tree = try walker(frontPid, excludePid)
        let walkMs = Self.uptimeMs() - startedMs
        lock.lock()
        cachedTree = tree
        cachedPid = tree.app?.pid ?? frontPid
        webArea = tree.webArea
        cachedAtMs = startedMs
        stale = notificationCountValue != changesBefore
        lock.unlock()
        return (tree, walkMs)
    }

    /// True while the last walked page is still loading.
    public var isLoading: Bool {
        lock.lock()
        let area = webArea
        lock.unlock()
        return area.map(webAreaIsLoading) ?? false
    }

    /// The effective max age: longer when AX notifications are arriving
    /// (the observer keeps the cache fresh), shorter when idle.
    private var effectiveMaxAgeMs: Double {
        lock.lock()
        defer { lock.unlock() }
        if let lastNotif = lastNotificationAtMs {
            let sinceNotif = Self.uptimeMs() - lastNotif
            // If a notification arrived within the last second, the app is
            // active — trust the observer with a longer TTL.
            if sinceNotif < 1000 {
                return Self.maxAgeMsActive
            }
        }
        return Self.maxAgeMsIdle
    }

    /// How many AX notifications have arrived (used to detect screen settle
    /// after a live step).
    public var notificationCount: Int {
        lock.lock()
        defer { lock.unlock() }
        return notificationCountValue
    }

    /// The uptime ms of the latest AX notification, when any.
    public var lastNotificationMs: Double? {
        lock.lock()
        defer { lock.unlock() }
        return lastNotificationAtMs
    }

    /// Force a live AX walk, bypassing the cache: live mode re-reads the tree
    /// before every step. Also re-points the observer at `frontPid`.
    public func freshTree(
        frontPid: pid_t, excludePid: Int32?
    ) throws -> (tree: LiveTree, walkMs: Double) {
        lock.lock()
        stale = true
        cachedTree = nil
        lock.unlock()
        observe(frontPid)
        let (tree, walkMs) = try walkAndCache(frontPid: frontPid, excludePid: excludePid)
        return (tree, walkMs)
    }

    private static func uptimeMs() -> Double {
        Double(DispatchTime.now().uptimeNanoseconds) / 1_000_000
    }

    /// The live tree of `frontPid`, served from the cache while fresh.
    /// `walkMs` is the cost of the walk itself (0 when the cache answered).
    public func liveTree(
        frontPid: pid_t, excludePid: Int32?
    ) throws -> (tree: LiveTree, walkMs: Double, cached: Bool) {
        let now = Self.uptimeMs()
        let maxAge = effectiveMaxAgeMs
        lock.lock()
        let fresh = cachedTree != nil && cachedPid == frontPid && !stale && now - cachedAtMs < maxAge
        let cached = fresh ? cachedTree : nil
        lock.unlock()
        if let cached {
            return (
                LiveTree(app: cached.app, elements: cached.elements, walkMs: 0), 0, true
            )
        }
        observe(frontPid)
        let (tree, walkMs) = try walkAndCache(frontPid: frontPid, excludePid: excludePid)
        return (tree, walkMs, false)
    }

    /// Point the observer at `pid`'s app (multi-step live plans cross apps).
    public func observeApp(_ pid: pid_t) {
        observe(pid)
    }

    /// Register the observer for `pid`'s front app; re-points when the front
    /// app changes (multi-step live plans cross apps).
    private func observe(_ pid: pid_t) {
        // Without the grant every call below is refused, and macOS 27.3 takes
        // each one for a permission request.
        guard pid > 0, AXIsProcessTrusted() else { return }
        // One re-point at a time: two overlapping calls must not both create
        // observers or leave a superseded one's source installed.
        observeLock.lock()
        defer { observeLock.unlock() }
        lock.lock()
        let same = observedPid == pid && observer != nil
        if same {
            lock.unlock()
            return
        }
        let oldObserver = self.observer
        self.observer = nil
        observedPid = pid
        lock.unlock()
        if let oldObserver {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(oldObserver), .commonModes)
        }
        var observer: AXObserver?
        guard
            AXObserverCreate(pid, notificationCallback, &observer) == .success,
            let observer
        else { return }
        CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes)
        let context = Unmanaged.passUnretained(self).toOpaque()
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, axMessagingTimeout)
        // App-level: focus, windows, sheets, menus, and content changes
        // anywhere in the app. An app that does not support one just
        // refuses the registration.
        for name in [
            "AXFocusedUIElementChanged", "AXFocusedWindowChanged", "AXMainWindowChanged",
            "AXWindowCreated", "AXWindowMoved", "AXWindowResized", "AXSheetCreated", "AXMenuOpened", "AXMenuClosed",
            "AXValueChanged", "AXTitleChanged", "AXLayoutChanged", "AXRowCountChanged",
            "AXSelectedRowsChanged", "AXSelectedChildrenChanged", "AXLoadComplete",
        ] {
            AXObserverAddNotification(observer, app, name as CFString, context)
        }
        // Element-level: the focused element's value and layout changes.
        var focusedRef: CFTypeRef?
        if AXUIElementCopyAttributeValue(
            app, kAXFocusedUIElementAttribute as CFString, &focusedRef
        ) == .success, let focused = (focusedRef as! AXUIElement?) {
            AXUIElementSetMessagingTimeout(focused, axMessagingTimeout)
            for name in ["AXValueChanged", "AXLayoutChanged", "AXTitleChanged"] {
                AXObserverAddNotification(observer, focused, name as CFString, context)
            }
        }
        lock.lock()
        let current = observedPid == pid
        if current { self.observer = observer }
        lock.unlock()
        if !current {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes)
        }
    }

    /// Mark the cached walk stale: the front app changed.
    func noteChange() {
        lock.lock()
        stale = true
        notificationCountValue += 1
        lastNotificationAtMs = Self.uptimeMs()
        lock.unlock()
    }
}

private func notificationCallback(
    observer: AXObserver, element: AXUIElement, notification: CFString,
    context: UnsafeMutableRawPointer?
) {
    guard let context else { return }
    let freshness = Unmanaged<TreeFreshness>.fromOpaque(context).takeUnretainedValue()
    freshness.noteChange()
    if ["AXFocusedWindowChanged", "AXMainWindowChanged"].contains(notification as String) {
        freshness.onWindowChange?()
    }
}