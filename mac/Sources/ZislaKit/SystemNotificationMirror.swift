import AppKit
import ApplicationServices
import Foundation
import ZislaCore

/// Event-driven reader for live macOS Notification Center banners and alerts using Accessibility.
/// Subscribes only while enabled and Accessibility permission is already granted; never polls or prompts.
@MainActor
public final class SystemNotificationMirror {
    public nonisolated static let noticePrefix = "system-notification-"
    public nonisolated static let fallbackSymbolName = "bell.and.waves.left.and.right"
    public nonisolated static let minimumDisplaySeconds: Double = 6
    public nonisolated static let maximumDisplaySeconds: Double = 12

    nonisolated static let appNameMaxLength = 64
    nonisolated static let titleMaxLength = 80
    nonisolated static let bodyMaxLength = 120
    private nonisolated static let prefixScanMaxScalars = 4_096
    nonisolated static let maxBannersPerWindow = 4
    nonisolated static let maxWalkNodes = 96
    nonisolated static let maxWalkDuration: TimeInterval = 0.15
    nonisolated static let dedupCooldownSeconds: TimeInterval = 10
    nonisolated static let maxRecentFingerprints = 64
    nonisolated static let coalescingDelay: Duration = .milliseconds(80)
    nonisolated static let bannerSubroles: Set<String> = [
        "AXNotificationCenterBanner",
        "AXNotificationCenterAlert",
        "AXNotificationCenterBannerStack",
        "AXNotificationCenterAlertStack",
    ]
    static let sidebarMarkers: Set<String> = [
        "AXNotificationListItems",
        "AXShowHistoryButton",
    ]
    private static let notificationCenterBundleID = "com.apple.notificationcenterui"
    private static let notificationCenterURL = URL(fileURLWithPath: "/System/Library/CoreServices/NotificationCenter.app")
    private static let prunedRoles: Set<String> = ["AXButton", "AXMenuButton", "AXPopUpButton"]
    private static let bidiControlScalars: Set<UInt32> = [
        0x061C, 0x200E, 0x200F,
        0x202A, 0x202B, 0x202C, 0x202D, 0x202E,
        0x2066, 0x2067, 0x2068, 0x2069,
    ]
    private static let trailingSystemSuffixes: Set<String> = [
        "from iphone",
        "stacked",
    ]

    public struct MirroredNotification: Equatable, Sendable {
        public let id: String
        public let appName: String
        public let appBundleIdentifier: String?
        public let title: String
        public let body: String
        public let createdAt: Date

        public init(
            id: String,
            appName: String,
            appBundleIdentifier: String? = nil,
            title: String,
            body: String = "",
            createdAt: Date = Date()
        ) {
            self.id = id
            self.appName = appName
            self.appBundleIdentifier = appBundleIdentifier
            self.title = title
            self.body = body
            self.createdAt = createdAt
        }

        public func makeNotice() -> IslandNotice {
            let resolvedTitle = title.isEmpty ? body : title
            let resolvedDetail = title.isEmpty || body.isEmpty ? nil : body
            return IslandNotice(
                id: "\(SystemNotificationMirror.noticePrefix)\(id)",
                title: resolvedTitle,
                detail: resolvedDetail,
                kind: .info,
                side: .right,
                createdAt: createdAt,
                style: .message,
                appName: appName.isEmpty ? nil : appName,
                appBundleIdentifier: appBundleIdentifier,
                symbolName: SystemNotificationMirror.fallbackSymbolName
            )
        }
    }

    struct BannerSnapshot: Hashable, Sendable {
        var subrole: String
        var title: String?
        var description: String?
        var appIconDescription: String?
        var staticTexts: [String]
    }

    struct WindowSnapshot: Equatable, Sendable {
        var containsSidebarMarker: Bool
        var banners: [BannerSnapshot]
    }

    struct ResolvedApplication: Equatable, Sendable {
        var displayName: String
        var bundleIdentifier: String
    }

    struct Dependencies {
        var isTrusted: () -> Bool
        var processes: () -> [pid_t]
        var observeProcesses: (@escaping @MainActor () -> Void) -> () -> Void
        var observeEvents: (pid_t, @escaping @MainActor () -> Void) -> (() -> Void)?
        var readWindows: (pid_t) -> [WindowSnapshot]
        var resolveApplication: (String) -> ResolvedApplication?
        var ownBundleIdentifiers: () -> Set<String>
        var ownApplicationNames: () -> Set<String>
        var scheduleCoalescedRead: (@escaping @MainActor () -> Void) -> () -> Void
        var now: () -> TimeInterval
        var currentDate: () -> Date
    }

    struct ParsedBanner: Equatable {
        var fingerprint: String
        var appName: String
        var appBundleIdentifier: String?
        var title: String
        var body: String
    }

    private struct OwnIdentityKey: Equatable {
        var bundleIdentifiers: Set<String>
        var applicationNames: Set<String>
    }

    private struct CachedBundleNames {
        var displayName: String?
        var matchKeys: Set<String>
    }

    private let dependencies: Dependencies
    private var stopObservingProcesses: (() -> Void)?
    private var observers: [pid_t: () -> Void] = [:]
    private var pendingReads: [pid_t: () -> Void] = [:]
    private var activeFingerprintsByPID: [pid_t: Set<String>] = [:]
    private var cachedParsedBanners: [pid_t: [BannerSnapshot: ParsedBanner?]] = [:]
    private var cachedOwnIdentity: OwnIdentityKey?
    private var recentFingerprints: [(key: String, seenAt: TimeInterval)] = []
    private var nextSequence: UInt64 = 0
    private var generation: UInt64 = 0
    private var onNotification: ((MirroredNotification) -> Void)?

    public convenience init() {
        self.init(dependencies: Self.liveDependencies)
    }

    init(dependencies: Dependencies) {
        self.dependencies = dependencies
    }

    isolated deinit { stop() }

    public static func displayDuration(for notice: IslandNotice) -> Double {
        let text = SideNoticeLayoutEngine.transientCompactPresentation(for: [notice])?.text ?? notice.title
        let font = NSFont.systemFont(ofSize: 11, weight: .medium)
        let measured = (text as NSString).size(withAttributes: [.font: font]).width
        let travel = max(0, measured - CompactPillStatusPresentation.maximumTextLength)
        let seconds = Double(travel) / 32 + 2.4
        return min(maximumDisplaySeconds, max(minimumDisplaySeconds, seconds))
    }

    public func setEnabled(_ enabled: Bool, onNotification: @escaping (MirroredNotification) -> Void) {
        guard enabled else {
            stop()
            return
        }
        self.onNotification = onNotification
        reconcile()
    }

    public func stop() {
        generation &+= 1
        stopObservingProcesses?()
        stopObservingProcesses = nil
        for cancel in pendingReads.values { cancel() }
        pendingReads.removeAll()
        for stop in observers.values { stop() }
        observers.removeAll()
        activeFingerprintsByPID.removeAll()
        cachedParsedBanners.removeAll()
        cachedOwnIdentity = nil
        recentFingerprints.removeAll()
        onNotification = nil
    }

    private func reconcile() {
        guard dependencies.isTrusted(), onNotification != nil else {
            stop()
            return
        }
        if stopObservingProcesses == nil {
            stopObservingProcesses = dependencies.observeProcesses { [weak self] in
                self?.reconcile()
            }
        }
        let processes = Set(dependencies.processes())
        for pid in observers.keys where !processes.contains(pid) {
            pendingReads.removeValue(forKey: pid)?()
            observers.removeValue(forKey: pid)?()
            activeFingerprintsByPID.removeValue(forKey: pid)
            cachedParsedBanners.removeValue(forKey: pid)
        }
        let currentGeneration = generation
        for pid in processes where observers[pid] == nil {
            guard let stopObserver = dependencies.observeEvents(pid, { [weak self] in
                self?.scheduleRead(for: pid, generation: currentGeneration)
            }) else {
                continue
            }
            observers[pid] = stopObserver
            // Seed pre-existing banners so enabling or relaunching never replays old alerts.
            let initial = currentParsedBanners(for: pid)
            activeFingerprintsByPID[pid] = Set(initial.map(\.fingerprint))
        }
    }

    private func scheduleRead(for pid: pid_t, generation expectedGeneration: UInt64) {
        guard generation == expectedGeneration, onNotification != nil, observers[pid] != nil else { return }
        pendingReads.removeValue(forKey: pid)?()
        pendingReads[pid] = dependencies.scheduleCoalescedRead { [weak self] in
            self?.processRead(for: pid, generation: expectedGeneration)
        }
    }

    private func processRead(for pid: pid_t, generation expectedGeneration: UInt64) {
        pendingReads.removeValue(forKey: pid)
        guard generation == expectedGeneration, let handler = onNotification, observers[pid] != nil else { return }
        guard dependencies.isTrusted() else {
            stop()
            return
        }
        let banners = currentParsedBanners(for: pid)
        let previous = activeFingerprintsByPID[pid] ?? []
        activeFingerprintsByPID[pid] = Set(banners.map(\.fingerprint))
        let now = dependencies.now()
        pruneRecentFingerprints(now: now)
        let date = dependencies.currentDate()

        for banner in banners {
            guard !previous.contains(banner.fingerprint) else { continue }
            guard !recentFingerprints.contains(where: { $0.key == banner.fingerprint }) else { continue }
            recentFingerprints.append((key: banner.fingerprint, seenAt: now))
            if recentFingerprints.count > Self.maxRecentFingerprints {
                recentFingerprints.removeFirst(recentFingerprints.count - Self.maxRecentFingerprints)
            }
            nextSequence &+= 1
            handler(MirroredNotification(
                id: "\(pid)-\(nextSequence)",
                appName: banner.appName,
                appBundleIdentifier: banner.appBundleIdentifier,
                title: banner.title,
                body: banner.body,
                createdAt: date
            ))
        }
    }

    private func currentParsedBanners(for pid: pid_t) -> [ParsedBanner] {
        let ownBundles = Set(dependencies.ownBundleIdentifiers().map { $0.lowercased() })
        let ownNames = Set(dependencies.ownApplicationNames().map(InstalledApplicationCatalog.matchKey(for:)))
        let identity = OwnIdentityKey(bundleIdentifiers: ownBundles, applicationNames: ownNames)
        if cachedOwnIdentity != identity {
            cachedParsedBanners.removeAll()
            cachedOwnIdentity = identity
        }
        let previousCache = cachedParsedBanners[pid] ?? [:]
        var nextCache: [BannerSnapshot: ParsedBanner?] = [:]
        var parsed: [ParsedBanner] = []
        var seenInSnapshot = Set<String>()
        for window in dependencies.readWindows(pid) {
            guard !window.containsSidebarMarker, window.banners.count <= Self.maxBannersPerWindow else { continue }
            for banner in window.banners {
                let result: ParsedBanner?
                if let cached = previousCache[banner] {
                    result = cached
                } else {
                    result = Self.parse(
                        banner,
                        resolveApplication: dependencies.resolveApplication,
                        ownBundleIdentifiers: ownBundles,
                        ownApplicationNames: ownNames
                    )
                }
                nextCache[banner] = result
                guard let item = result else { continue }
                if seenInSnapshot.insert(item.fingerprint).inserted {
                    parsed.append(item)
                }
            }
        }
        cachedParsedBanners[pid] = nextCache
        return parsed
    }

    private func pruneRecentFingerprints(now: TimeInterval) {
        recentFingerprints.removeAll { now - $0.seenAt >= Self.dedupCooldownSeconds }
    }

    static func parse(
        _ banner: BannerSnapshot,
        resolveApplication: (String) -> ResolvedApplication?,
        ownBundleIdentifiers: Set<String>,
        ownApplicationNames: Set<String>
    ) -> ParsedBanner? {
        guard bannerSubroles.contains(banner.subrole) else { return nil }
        let iconDesc = sanitize(banner.appIconDescription ?? "", maxLength: appNameMaxLength)
        let bannerTitle = sanitize(banner.title ?? "", maxLength: appNameMaxLength)
        let bannerDesc = banner.description ?? ""
        let cleanedStaticTexts = banner.staticTexts
            .map { sanitize($0, maxLength: bodyMaxLength) }
            .filter { !$0.isEmpty }
        let descriptionSegments = descriptionParts(from: bannerDesc)
        // Match against untruncated normalized text so long titles do not miss on ellipsis.
        let rawFirstStaticText = banner.staticTexts
            .lazy
            .map { normalize($0, maxScalars: prefixScanMaxScalars) }
            .first { !$0.isEmpty }
        let descriptionAppPrefix = appNamePrefix(from: bannerDesc, firstContent: rawFirstStaticText)

        var resolvedApp: ResolvedApplication?
        var consumedFirstStaticText = false
        if !iconDesc.isEmpty {
            resolvedApp = resolveApplication(iconDesc)
        }
        if resolvedApp == nil, !bannerTitle.isEmpty {
            resolvedApp = resolveApplication(bannerTitle)
        }
        if resolvedApp == nil, !descriptionAppPrefix.isEmpty {
            resolvedApp = resolveApplication(descriptionAppPrefix)
        }
        if resolvedApp == nil, descriptionAppPrefix.isEmpty, let firstText = cleanedStaticTexts.first {
            if let match = resolveApplication(firstText) {
                resolvedApp = match
                consumedFirstStaticText = true
            }
        }
        if resolvedApp == nil, descriptionAppPrefix.isEmpty, let firstSegment = descriptionSegments.first {
            resolvedApp = resolveApplication(firstSegment)
        }

        let rawAppName = resolvedApp?.displayName
            ?? (!iconDesc.isEmpty ? iconDesc : (!bannerTitle.isEmpty ? bannerTitle : descriptionAppPrefix))
        let appName = sanitize(rawAppName, maxLength: appNameMaxLength)
        let appMatchKey = InstalledApplicationCatalog.matchKey(for: appName)

        var contentLines = Array(cleanedStaticTexts.dropFirst(consumedFirstStaticText ? 1 : 0))
        if !appMatchKey.isEmpty, let first = contentLines.first,
           InstalledApplicationCatalog.matchKey(for: first) == appMatchKey {
            contentLines.removeFirst()
        }

        if contentLines.isEmpty, !descriptionSegments.isEmpty {
            var remaining = descriptionSegments
            if !appMatchKey.isEmpty, let first = remaining.first,
               InstalledApplicationCatalog.matchKey(for: first) == appMatchKey {
                remaining.removeFirst()
            }
            while remaining.count > 1,
                  let last = remaining.last,
                  trailingSystemSuffixes.contains(last.lowercased()) {
                remaining.removeLast()
            }
            contentLines = remaining
        }

        guard !contentLines.isEmpty else { return nil }
        let title = sanitize(contentLines[0], maxLength: titleMaxLength)
        let body = sanitize(contentLines.dropFirst().joined(separator: " · "), maxLength: bodyMaxLength)
        let bundleID = resolvedApp?.bundleIdentifier

        if let bundleID, ownBundleIdentifiers.contains(bundleID.lowercased()) {
            return nil
        }
        if !appName.isEmpty, ownApplicationNames.contains(InstalledApplicationCatalog.matchKey(for: appName)) {
            return nil
        }

        let identity = bundleID?.lowercased() ?? InstalledApplicationCatalog.matchKey(for: appName)
        let fingerprint = "\(identity)\u{1F}\(title)\u{1F}\(body)"
        return ParsedBanner(
            fingerprint: fingerprint,
            appName: appName,
            appBundleIdentifier: bundleID,
            title: title,
            body: body
        )
    }

    private static func normalize(_ raw: String, maxScalars: Int? = nil) -> String {
        var filtered = String.UnicodeScalarView()
        let scalars = raw.unicodeScalars
        filtered.reserveCapacity(min(scalars.count, maxScalars ?? scalars.count))
        var count = 0
        for scalar in scalars {
            if let maxScalars, count >= maxScalars { break }
            count += 1
            if bidiControlScalars.contains(scalar.value) { continue }
            let isWhitespace = scalar.properties.isWhitespace
            if scalar.properties.generalCategory == .control && !isWhitespace { continue }
            filtered.append(scalar)
        }
        return String(filtered)
            .split { $0.isWhitespace || $0.isNewline }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }

    static func sanitize(_ raw: String, maxLength: Int) -> String {
        let collapsed = normalize(raw)
        guard collapsed.count > maxLength else { return collapsed }
        let end = collapsed.index(collapsed.startIndex, offsetBy: maxLength)
        return String(collapsed[..<end]) + "…"
    }

    private static func descriptionParts(from raw: String) -> [String] {
        raw.split { $0 == "," || $0 == "，" }
            .map { sanitize(String($0), maxLength: bodyMaxLength) }
            .filter { !$0.isEmpty }
    }

    /// macOS 27 banners omit AXImage/AXTitle and prepend "<appName> <firstText>, ..." inside AXDescription.
    private static func appNamePrefix(from description: String, firstContent: String?) -> String {
        guard let firstContent, !firstContent.isEmpty else { return "" }
        let normalizedDescription = normalize(description, maxScalars: prefixScanMaxScalars)
        guard !normalizedDescription.isEmpty else { return "" }
        let needle = " " + firstContent
        var searchStart = normalizedDescription.startIndex
        while let range = normalizedDescription.range(of: needle, range: searchStart..<normalizedDescription.endIndex) {
            let prefix = normalizedDescription[..<range.lowerBound]
            if prefix.contains(",") || prefix.contains("，") { return "" }
            let remainder = normalizedDescription[range.upperBound...].drop(while: \.isWhitespace)
            if remainder.isEmpty || remainder.first == "," || remainder.first == "，" {
                return sanitize(String(prefix), maxLength: appNameMaxLength)
            }
            searchStart = normalizedDescription.index(after: range.lowerBound)
        }
        return ""
    }

    static func walk<Node>(
        _ root: Node,
        maxNodes: Int = maxWalkNodes,
        maxDuration: TimeInterval = maxWalkDuration,
        children: (Node) -> [Node],
        now: () -> TimeInterval = { ProcessInfo.processInfo.systemUptime },
        visit: (Node) -> Bool
    ) {
        var queue = [root]
        var index = 0
        let deadline = now() + maxDuration
        while index < queue.count, index < maxNodes, now() < deadline {
            let node = queue[index]
            index += 1
            guard visit(node) else { continue }
            let remaining = maxNodes - queue.count
            if remaining > 0 {
                queue.append(contentsOf: children(node).prefix(remaining))
            }
        }
    }

    private static var liveDependencies: Dependencies {
        Dependencies(
            isTrusted: { AccessibilityPermission.isTrusted },
            processes: {
                NSWorkspace.shared.runningApplications.filter {
                    $0.bundleIdentifier == notificationCenterBundleID && $0.bundleURL == notificationCenterURL
                }.map(\.processIdentifier)
            },
            observeProcesses: { changed in
                let observation = NSWorkspace.shared.observe(\.runningApplications, options: [.new]) { _, _ in
                    Task { @MainActor in changed() }
                }
                return { observation.invalidate() }
            },
            observeEvents: { pid, onEvent in
                guard let observer = EventObserver(processIdentifier: pid, onEvent: onEvent) else { return nil }
                return { observer.stop() }
            },
            readWindows: readLiveWindows(pid:),
            resolveApplication: resolveLiveApplication(named:),
            ownBundleIdentifiers: {
                var ids: Set<String> = ["dev.wzz.zisla", "com.wzz.zisla"]
                if let bundleID = Bundle.main.bundleIdentifier, !bundleID.isEmpty {
                    ids.insert(bundleID)
                }
                return ids
            },
            ownApplicationNames: { ["Zisla", "zisla"] },
            scheduleCoalescedRead: { action in
                let task = Task { @MainActor in
                    do {
                        try await Task.sleep(for: coalescingDelay)
                    } catch {
                        return
                    }
                    action()
                }
                return { task.cancel() }
            },
            now: { ProcessInfo.processInfo.systemUptime },
            currentDate: Date.init
        )
    }

    private static var runningBundleNamesCache: [URL: CachedBundleNames] = [:]

    private static func resolveLiveApplication(named candidate: String) -> ResolvedApplication? {
        let key = InstalledApplicationCatalog.matchKey(for: candidate)
        guard !key.isEmpty else { return nil }
        let runningApps = NSWorkspace.shared.runningApplications

        // Pass 1: match in-memory process names without Bundle or directory reads.
        for app in runningApps {
            guard let bundleID = app.bundleIdentifier, !bundleID.isEmpty else { continue }
            let names = [
                app.localizedName,
                app.bundleURL?.deletingPathExtension().lastPathComponent,
            ].compactMap { $0 }.filter { !$0.isEmpty }
            if names.contains(where: { InstalledApplicationCatalog.matchKey(for: $0) == key }) {
                return ResolvedApplication(displayName: names.first ?? candidate, bundleIdentifier: bundleID)
            }
        }

        // Pass 2: match the background-scanned catalog (includes InfoPlist.loctable names).
        let catalog = InstalledApplicationCatalog.shared.currentApplications
        if let installed = InstalledApplicationCatalog.application(named: candidate, in: catalog) {
            return ResolvedApplication(displayName: installed.displayName, bundleIdentifier: installed.bundleIdentifier)
        }

        // Pass 3: consult per-URL cached Bundle metadata at most once per running bundle URL.
        for app in runningApps {
            guard let bundleID = app.bundleIdentifier, !bundleID.isEmpty,
                  let bundleURL = app.bundleURL
            else { continue }
            let cached = cachedBundleNames(for: bundleURL)
            if cached.matchKeys.contains(key) {
                let localized = app.localizedName.flatMap { $0.isEmpty ? nil : $0 }
                return ResolvedApplication(displayName: localized ?? cached.displayName ?? candidate, bundleIdentifier: bundleID)
            }
        }
        if catalog.isEmpty {
            InstalledApplicationCatalog.shared.refresh()
        }
        return nil
    }

    private static func cachedBundleNames(for bundleURL: URL) -> CachedBundleNames {
        if let cached = runningBundleNamesCache[bundleURL] {
            return cached
        }
        let bundle = Bundle(url: bundleURL)
        let names = [
            bundle?.localizedInfoDictionary?["CFBundleDisplayName"] as? String,
            bundle?.localizedInfoDictionary?["CFBundleName"] as? String,
            bundle?.infoDictionary?["CFBundleDisplayName"] as? String,
            bundle?.infoDictionary?["CFBundleName"] as? String,
        ].compactMap { $0 }.filter { !$0.isEmpty }
        let entry = CachedBundleNames(
            displayName: names.first,
            matchKeys: Set(names.map(InstalledApplicationCatalog.matchKey(for:)))
        )
        runningBundleNamesCache[bundleURL] = entry
        return entry
    }

    private static func attribute(_ name: String, from element: AXUIElement) -> CFTypeRef? {
        AXUIElementSetMessagingTimeout(element, 0.02)
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success ? value : nil
    }

    private static func stringAttribute(_ name: String, from element: AXUIElement) -> String? {
        guard let value = attribute(name, from: element) as? String, !value.isEmpty else { return nil }
        return value
    }

    private static func childElements(_ element: AXUIElement) -> [AXUIElement] {
        var children: CFArray?
        AXUIElementSetMessagingTimeout(element, 0.02)
        guard AXUIElementCopyAttributeValues(element, kAXChildrenAttribute as CFString, 0, maxWalkNodes, &children) == .success else {
            return []
        }
        return children as? [AXUIElement] ?? []
    }

    private static func readLiveWindows(pid: pid_t) -> [WindowSnapshot] {
        let app = AXUIElementCreateApplication(pid)
        guard let windows = attribute(kAXWindowsAttribute, from: app) as? [AXUIElement] else { return [] }
        return windows.prefix(8).map { window in
            var containsSidebarMarker = false
            var banners: [BannerSnapshot] = []
            walk(window, children: childElements) { element in
                let subrole = stringAttribute(kAXSubroleAttribute, from: element)
                let identifier = stringAttribute(kAXIdentifierAttribute, from: element)
                if let subrole, sidebarMarkers.contains(subrole) {
                    containsSidebarMarker = true
                    return false
                }
                if let identifier,
                   sidebarMarkers.contains(identifier) || identifier.contains("Widget") || identifier.contains("Chrono") {
                    containsSidebarMarker = true
                    return false
                }
                if let subrole, bannerSubroles.contains(subrole) {
                    banners.append(readBanner(from: element, subrole: subrole))
                    // Avoid descending into an already extracted banner subtree.
                    return false
                }
                return true
            }
            return WindowSnapshot(containsSidebarMarker: containsSidebarMarker, banners: banners)
        }
    }

    private static func readBanner(from root: AXUIElement, subrole: String) -> BannerSnapshot {
        var iconDescription: String?
        var staticTexts: [String] = []
        walk(root, children: childElements) { element in
            let role = stringAttribute(kAXRoleAttribute, from: element) ?? ""
            if prunedRoles.contains(role) { return false }
            if role == kAXImageRole, iconDescription == nil {
                iconDescription = stringAttribute(kAXDescriptionAttribute, from: element)
                    ?? stringAttribute(kAXTitleAttribute, from: element)
                return false
            }
            if role == kAXStaticTextRole || role == "AXHeading" {
                if let text = stringAttribute(kAXValueAttribute, from: element)
                    ?? stringAttribute(kAXTitleAttribute, from: element)
                    ?? stringAttribute(kAXDescriptionAttribute, from: element) {
                    staticTexts.append(text)
                }
                return false
            }
            return true
        }
        return BannerSnapshot(
            subrole: subrole,
            title: stringAttribute(kAXTitleAttribute, from: root),
            description: stringAttribute(kAXDescriptionAttribute, from: root),
            appIconDescription: iconDescription,
            staticTexts: staticTexts
        )
    }

    @MainActor
    private final class EventObserver {
        private let observer: AXObserver
        private let application: AXUIElement
        private let onEvent: () -> Void

        init?(processIdentifier: pid_t, onEvent: @escaping () -> Void) {
            var observer: AXObserver?
            guard AXObserverCreate(processIdentifier, { _, _, _, context in
                guard let context else { return }
                MainActor.assumeIsolated {
                    Unmanaged<EventObserver>.fromOpaque(context).takeUnretainedValue().onEvent()
                }
            }, &observer) == .success, let observer else { return nil }
            self.observer = observer
            self.application = AXUIElementCreateApplication(processIdentifier)
            self.onEvent = onEvent
            let context = Unmanaged.passUnretained(self).toOpaque()
            guard AXObserverAddNotification(observer, application, kAXWindowCreatedNotification as CFString, context) == .success else {
                return nil
            }
            // Modern macOS hosts banners inside a persistent SwiftUI overlay window.
            _ = AXObserverAddNotification(observer, application, kAXCreatedNotification as CFString, context)
            _ = AXObserverAddNotification(observer, application, kAXLayoutChangedNotification as CFString, context)
            CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes)
        }

        func stop() {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes)
        }

        isolated deinit { stop() }
    }
}
