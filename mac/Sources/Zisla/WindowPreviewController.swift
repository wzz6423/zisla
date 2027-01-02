import AppKit
import ApplicationServices
import CoreMedia
import Darwin
import ScreenCaptureKit
import SwiftUI
import VideoToolbox
import ZislaCore
import ZislaKit

private typealias AccessibilityWindowIDReader = @convention(c) (AXUIElement, UnsafeMutablePointer<CGWindowID>) -> AXError
private let accessibilityWindowID: AccessibilityWindowIDReader? = {
    guard let handle = dlopen(
        "/System/Library/Frameworks/ApplicationServices.framework/Frameworks/HIServices.framework/HIServices",
        RTLD_LAZY | RTLD_LOCAL
    ) else { return nil }
    defer { dlclose(handle) }
    guard let symbol = dlsym(handle, "_AXUIElementGetWindow") else { return nil }
    return unsafeBitCast(symbol, to: AccessibilityWindowIDReader.self)
}()

enum WindowPreviewSource {
    case dock
    case switcher
}

struct WindowPreviewPeekLayout: Equatable {
    let frame: CGRect
    let cornerRadius: CGFloat
}

struct WindowPreviewLayout {
    static let peekWindowLevel = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.dockWindow)) - 1)

    static func backingScaleFactor(
        for windowFrame: CGRect,
        screens: [(frame: CGRect, scale: CGFloat)]
    ) -> CGFloat {
        guard !screens.isEmpty else { return 2 }
        if let matched = screens.max(by: { lhs, rhs in
            let left = lhs.frame.intersection(windowFrame)
            let right = rhs.frame.intersection(windowFrame)
            let leftArea = left.isNull || left.isEmpty ? 0 : left.width * left.height
            let rightArea = right.isNull || right.isEmpty ? 0 : right.width * right.height
            return leftArea < rightArea
        }) {
            let intersection = matched.frame.intersection(windowFrame)
            if !intersection.isNull, !intersection.isEmpty {
                return matched.scale
            }
        }
        return screens[0].scale
    }

    static func peekLayout(
        for windowFrame: CGRect,
        screens: [(frame: CGRect, visibleFrame: CGRect)],
        fallbackVisibleFrame: CGRect? = nil
    ) -> WindowPreviewPeekLayout? {
        guard !screens.isEmpty,
              windowFrame.origin.x.isFinite, windowFrame.origin.y.isFinite,
              windowFrame.size.width.isFinite, windowFrame.size.height.isFinite,
              windowFrame.width >= 80, windowFrame.height >= 50 else { return nil }
        let matchingScreen = screens.max { lhs, rhs in
            let left = lhs.frame.intersection(windowFrame)
            let right = rhs.frame.intersection(windowFrame)
            let leftArea = left.isNull || left.isEmpty ? 0 : left.width * left.height
            let rightArea = right.isNull || right.isEmpty ? 0 : right.width * right.height
            return leftArea < rightArea
        }
        if let matched = matchingScreen {
            let intersection = matched.frame.intersection(windowFrame)
            if !intersection.isNull, !intersection.isEmpty {
                let isFullScreen = abs(matched.frame.minX - windowFrame.minX) <= 8
                    && abs(matched.frame.maxX - windowFrame.maxX) <= 8
                    && abs(matched.frame.minY - windowFrame.minY) <= 48
                    && abs(matched.frame.maxY - windowFrame.maxY) <= 48
                return WindowPreviewPeekLayout(frame: windowFrame, cornerRadius: isFullScreen ? 0 : 12)
            }
        }
        let fallback = fallbackVisibleFrame ?? screens[0].visibleFrame
        let inset = fallback.insetBy(dx: 24, dy: 24)
        let available = inset.width > 0 && inset.height > 0 ? inset : fallback
        let scale = min(1, available.width / windowFrame.width, available.height / windowFrame.height)
        let size = CGSize(width: windowFrame.width * scale, height: windowFrame.height * scale)
        let origin = CGPoint(
            x: fallback.midX - size.width / 2,
            y: fallback.midY - size.height / 2
        )
        return WindowPreviewPeekLayout(frame: CGRect(origin: origin, size: size), cornerRadius: 12)
    }

    static func switcherAnchor(icon: CGRect, list: CGRect?) -> CGRect {
        guard let list, list.intersects(icon),
              list.height <= icon.height * 6 else { return icon }
        let minY = min(icon.minY, list.minY)
        return CGRect(
            x: icon.minX, y: minY, width: icon.width,
            height: max(icon.maxY, list.maxY) - minY
        )
    }

    static func quartzPoint(for appKitPoint: CGPoint, mainScreenTop: CGFloat) -> CGPoint {
        CGPoint(x: appKitPoint.x, y: mainScreenTop - appKitPoint.y)
    }

    static func appKitFrame(for quartzFrame: CGRect, mainScreenTop: CGFloat) -> CGRect {
        CGRect(
            x: quartzFrame.minX,
            y: mainScreenTop - quartzFrame.maxY,
            width: quartzFrame.width,
            height: quartzFrame.height
        )
    }

    static func frame(
        anchor: CGRect,
        size: CGSize,
        visibleFrame: CGRect,
        isSwitcher: Bool
    ) -> CGRect {
        let gap: CGFloat = 10
        let center = CGPoint(x: anchor.midX, y: anchor.midY)
        let origin: CGPoint
        if isSwitcher {
            let above = anchor.maxY + gap
            let y = above + size.height <= visibleFrame.maxY
                ? above : anchor.minY - size.height - gap
            origin = CGPoint(x: center.x - size.width / 2, y: y)
        } else {
            let distances = [
                anchor.minY - visibleFrame.minY,
                visibleFrame.maxY - anchor.maxY,
                anchor.minX - visibleFrame.minX,
                visibleFrame.maxX - anchor.maxX,
            ]
            switch distances.enumerated().min(by: { $0.element < $1.element })?.offset {
            case 1:
                origin = CGPoint(x: center.x - size.width / 2, y: anchor.minY - size.height - gap)
            case 2:
                origin = CGPoint(x: anchor.maxX + gap, y: center.y - size.height / 2)
            case 3:
                origin = CGPoint(x: anchor.minX - size.width - gap, y: center.y - size.height / 2)
            default:
                origin = CGPoint(x: center.x - size.width / 2, y: anchor.maxY + gap)
            }
        }
        return CGRect(
            x: min(max(origin.x, visibleFrame.minX), visibleFrame.maxX - size.width),
            y: min(max(origin.y, visibleFrame.minY), visibleFrame.maxY - size.height),
            width: size.width,
            height: size.height
        )
    }
}

enum WindowPreviewCapture {
    static func configuration(for frame: CGRect) -> SCStreamConfiguration {
        let configuration = SCStreamConfiguration()
        let scale = min(840 / frame.width, 520 / frame.height, 2)
        configuration.width = max(1, Int(frame.width * scale))
        configuration.height = max(1, Int(frame.height * scale))
        configuration.captureResolution = .best
        configuration.pixelFormat = kCVPixelFormatType_32BGRA
        configuration.ignoreShadowsSingleWindow = true
        configuration.showsCursor = false
        return configuration
    }

    static func peekConfiguration(for frame: CGRect, backingScaleFactor: CGFloat = 2) -> SCStreamConfiguration {
        let configuration = SCStreamConfiguration()
        let clampedScale = max(1, min(backingScaleFactor, 3))
        let width = max(frame.width, 1)
        let height = max(frame.height, 1)
        let scale = min(6144 / width, 6144 / height, clampedScale)
        configuration.width = max(1, Int((width * scale).rounded()))
        configuration.height = max(1, Int((height * scale).rounded()))
        configuration.captureResolution = .best
        configuration.pixelFormat = kCVPixelFormatType_32BGRA
        configuration.ignoreShadowsSingleWindow = true
        configuration.showsCursor = false
        return configuration
    }

    @MainActor
    static func image(
        for frame: CGRect,
        screenFrames: [CGRect],
        companionFrames: [CGRect],
        captureImage: () async throws -> CGImage,
        captureSampleBuffer: () async throws -> CMSampleBuffer
    ) async throws -> NSImage? {
        if WindowPreviewWindowMatch.matchesFullScreenDisplay(
            frame, screenFrames: screenFrames, companionFrames: companionFrames
        ) {
            // Image screenshots fail with -3811 in inactive fullscreen Spaces; sample buffers remain available.
            return croppedCGImage(from: try await captureSampleBuffer()).map { NSImage(cgImage: $0, size: .zero) }
        }
        return croppedCGImage(from: try await captureImage()).map { NSImage(cgImage: $0, size: .zero) }
    }

    nonisolated static func capturedCGImage(
        for frame: CGRect,
        screenFrames: [CGRect],
        companionFrames: [CGRect],
        captureImage: @Sendable () async throws -> CGImage,
        captureSampleBuffer: @Sendable () async throws -> CMSampleBuffer
    ) async throws -> CGImage? {
        if WindowPreviewWindowMatch.matchesFullScreenDisplay(
            frame, screenFrames: screenFrames, companionFrames: companionFrames
        ) {
            // Image screenshots fail with -3811 in inactive fullscreen Spaces; sample buffers remain available.
            return croppedCGImage(from: try await captureSampleBuffer())
        }
        return croppedCGImage(from: try await captureImage())
    }

    static func image(from capture: CGImage) -> NSImage? {
        croppedCGImage(from: capture).map { NSImage(cgImage: $0, size: .zero) }
    }

    nonisolated static func croppedCGImage(from capture: CGImage) -> CGImage? {
        let width = capture.width
        let height = capture.height
        guard width > 0, height > 0 else { return nil }
        switch capture.alphaInfo {
        case .none, .noneSkipFirst, .noneSkipLast:
            return capture
        default:
            break
        }
        let bounds: (minX: Int, minY: Int, maxX: Int, maxY: Int)?
        if let alphaOffset = alphaByteOffset(for: capture),
           let data = capture.dataProvider?.data,
           let pointer = CFDataGetBytePtr(data),
           CFDataGetLength(data) >= height * capture.bytesPerRow {
            bounds = opaqueBounds(
                bytes: pointer,
                width: width,
                height: height,
                bytesPerRow: capture.bytesPerRow,
                alphaOffset: alphaOffset
            )
        } else {
            bounds = fallbackOpaqueBounds(for: capture, width: width, height: height)
        }
        guard let bounds else { return nil }
        if bounds.minX == 0 && bounds.minY == 0 && bounds.maxX == width - 1 && bounds.maxY == height - 1 {
            return capture
        }
        return capture.cropping(to: CGRect(
            x: bounds.minX,
            y: bounds.minY,
            width: bounds.maxX - bounds.minX + 1,
            height: bounds.maxY - bounds.minY + 1
        ))
    }

    nonisolated private static func croppedCGImage(from sample: CMSampleBuffer) -> CGImage? {
        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sample) else { return nil }
        var capture: CGImage?
        _ = VTCreateCGImageFromCVPixelBuffer(pixelBuffer, options: nil, imageOut: &capture)
        return capture.flatMap { croppedCGImage(from: $0) }
    }

    nonisolated private static func alphaByteOffset(for capture: CGImage) -> Int? {
        guard capture.bitsPerComponent == 8,
              capture.bitsPerPixel == 32,
              capture.bytesPerRow >= capture.width * 4 else { return nil }
        let byteOrder = capture.bitmapInfo.intersection(.byteOrderMask)
        switch (byteOrder, capture.alphaInfo) {
        case (.byteOrder32Little, .premultipliedFirst),
             (.byteOrder32Little, .first),
             (.byteOrder32Big, .premultipliedLast),
             (.byteOrder32Big, .last),
             (.byteOrderDefault, .premultipliedLast),
             (.byteOrderDefault, .last):
            return 3
        case (.byteOrder32Little, .premultipliedLast),
             (.byteOrder32Little, .last),
             (.byteOrder32Big, .premultipliedFirst),
             (.byteOrder32Big, .first),
             (.byteOrderDefault, .premultipliedFirst),
             (.byteOrderDefault, .first):
            return 0
        default:
            return nil
        }
    }

    nonisolated private static func opaqueBounds(
        bytes: UnsafePointer<UInt8>,
        width: Int,
        height: Int,
        bytesPerRow: Int,
        alphaOffset: Int
    ) -> (minX: Int, minY: Int, maxX: Int, maxY: Int)? {
        var minY: Int?
        var maxY = 0
        var minX = 0
        var maxX = width - 1
        // Scan inward from each edge so opaque Retina captures stop on the first perimeter rows.
        topScan: for y in 0..<height {
            let row = y * bytesPerRow + alphaOffset
            for x in 0..<width where bytes[row + x * 4] != 0 {
                minY = y
                break topScan
            }
        }
        guard let top = minY else { return nil }
        bottomScan: for y in stride(from: height - 1, through: top, by: -1) {
            let row = y * bytesPerRow + alphaOffset
            for x in 0..<width where bytes[row + x * 4] != 0 {
                maxY = y
                break bottomScan
            }
        }
        leftScan: for x in 0..<width {
            let column = x * 4 + alphaOffset
            for y in top...maxY where bytes[y * bytesPerRow + column] != 0 {
                minX = x
                break leftScan
            }
        }
        rightScan: for x in stride(from: width - 1, through: minX, by: -1) {
            let column = x * 4 + alphaOffset
            for y in top...maxY where bytes[y * bytesPerRow + column] != 0 {
                maxX = x
                break rightScan
            }
        }
        return (minX, top, maxX, maxY)
    }

    nonisolated private static func fallbackOpaqueBounds(
        for capture: CGImage,
        width: Int,
        height: Int
    ) -> (minX: Int, minY: Int, maxX: Int, maxY: Int)? {
        let bytesPerRow = width * 4
        var pixels = [UInt8](repeating: 0, count: bytesPerRow * height)
        guard let context = CGContext(
            data: &pixels,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: bytesPerRow,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        context.draw(capture, in: CGRect(x: 0, y: 0, width: width, height: height))
        return pixels.withUnsafeBufferPointer { buffer in
            guard let baseAddress = buffer.baseAddress else { return nil }
            return opaqueBounds(
                bytes: baseAddress,
                width: width,
                height: height,
                bytesPerRow: bytesPerRow,
                alphaOffset: 3
            )
        }
    }
}

struct WindowPreviewImageCache {
    private struct Key: Hashable {
        let processIdentifier: pid_t
        let windowID: CGWindowID
    }

    private var cachedSnapshots: [Key: WindowPreviewSnapshot] = [:]
    private var order: [Key] = []
    private let limit: Int

    init(limit: Int = 24) {
        self.limit = limit
    }

    mutating func reconcile(
        _ snapshots: [WindowPreviewSnapshot], processIdentifier: pid_t,
        presentWindowIDs: (pid_t) -> Set<CGWindowID>?
    ) -> [WindowPreviewSnapshot] {
        let currentIDs = Set(snapshots.map(\.id))
        let liveIDs = order.contains(where: {
            $0.processIdentifier == processIdentifier && !currentIDs.contains($0.windowID)
        }) ? presentWindowIDs(processIdentifier) : nil
        if let liveIDs {
            order.removeAll { key in
                guard key.processIdentifier == processIdentifier && !currentIDs.contains(key.windowID)
                    && !liveIDs.contains(key.windowID) else { return false }
                cachedSnapshots.removeValue(forKey: key)
                return true
            }
        }
        let current = snapshots.map { snapshot in
            let key = Key(processIdentifier: processIdentifier, windowID: snapshot.id)
            if snapshot.image != nil {
                cachedSnapshots[key] = snapshot
                order.removeAll { $0 == key }
                order.append(key)
                if order.count > limit {
                    cachedSnapshots.removeValue(forKey: order.removeFirst())
                }
                return snapshot
            }
            return WindowPreviewSnapshot(
                id: snapshot.id, title: snapshot.title, frame: snapshot.frame, image: cachedSnapshots[key]?.image
            )
        }
        // ScreenCaptureKit can omit windows in inactive full-screen Spaces; sort by creation-assigned
        // window ID so older windows stay on the left and newly opened windows appear on the right.
        let cached = order.compactMap { key -> WindowPreviewSnapshot? in
            guard key.processIdentifier == processIdentifier, !currentIDs.contains(key.windowID),
                  liveIDs?.contains(key.windowID) == true else { return nil }
            return cachedSnapshots[key]
        }
        return (current + cached).sorted { $0.id < $1.id }
    }

    mutating func remove(processIdentifier: pid_t) {
        order.removeAll { key in
            guard key.processIdentifier == processIdentifier else { return false }
            cachedSnapshots.removeValue(forKey: key)
            return true
        }
    }

    mutating func removeAll() {
        cachedSnapshots.removeAll()
        order.removeAll()
    }
}

struct WindowPreviewSelection {
    let processIdentifier: pid_t
    let appName: String
    let icon: NSImage?
    let anchor: CGRect
    let source: WindowPreviewSource
}

struct WindowPreviewSnapshot: Identifiable {
    let id: CGWindowID
    let title: String
    let frame: CGRect
    let image: NSImage?

    func accessibilityTitle(for appName: String) -> String {
        let caption = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return caption.isEmpty || caption == appName ? appName : caption
    }
}

struct WindowPreviewPeekState {
    let processIdentifier: pid_t
    let windowID: CGWindowID
    let frame: CGRect
    let image: NSImage
    let isHighResolution: Bool
}

struct WindowPreviewAccessibleWindow {
    let id: CGWindowID?
    let frame: CGRect?
    var isMain: Bool = false
}

extension WindowPreviewAccessibleWindow {
    init(
        element: AXUIElement,
        frame: CGRect?,
        isMain: Bool = false,
        copyWindowID: ((AXUIElement, UnsafeMutablePointer<CGWindowID>) -> AXError)? = accessibilityWindowID
    ) {
        var identifier: CGWindowID = 0
        let result = copyWindowID?(element, &identifier)
        self.init(id: result == .success ? identifier : nil, frame: frame, isMain: isMain)
    }
}

struct WindowPreviewWindowMatch {
    static let qqMusicBundleIdentifier = "com.tencent.QQMusicMac"

    static func previewWindowIDs(
        candidates: [(id: CGWindowID, frame: CGRect)],
        accessibleWindows: [WindowPreviewAccessibleWindow]?,
        bundleIdentifier: String?,
        frontmostWindowIDs: () -> [CGWindowID]?
    ) -> Set<CGWindowID> {
        var identifiers = Set(candidates.map(\.id))
        guard bundleIdentifier == qqMusicBundleIdentifier else { return identifiers }
        var queriedOrder = false
        var frontOrder: [CGWindowID]?
        for candidate in candidates {
            let group = candidates.filter { $0.frame == candidate.frame }
            guard group.count > 1 else { continue }
            let groupIDs = Set(group.map(\.id))
            let accessible = (accessibleWindows ?? []).filter { window in
                window.id.map(groupIDs.contains) == true
            }
            guard !accessible.isEmpty else { continue }
            if !queriedOrder {
                frontOrder = frontmostWindowIDs()
                queriedOrder = true
            }
            let mainIDs = accessible.filter(\.isMain).compactMap(\.id)
            let liveIDs = accessible.compactMap(\.id)
            let preferred = frontOrder?.first(where: groupIDs.contains)
                ?? (mainIDs.count == 1 ? mainIDs.first : (liveIDs.count == 1 ? liveIDs.first : nil))
            guard let preferred else { continue }
            // QQ Music presents its playback page above an identically framed homepage.
            identifiers.subtract(groupIDs.subtracting([preferred]))
        }
        return identifiers
    }

    static func presentWindowIDs(
        processIdentifier: pid_t,
        windowInfo: [[String: Any]],
        accessibleWindows: [WindowPreviewAccessibleWindow]?,
        screenFrames: [CGRect],
        mainScreenTop: CGFloat,
        bundleIdentifier: String? = nil,
        frontmostWindowIDs: () -> [CGWindowID]? = { nil }
    ) -> Set<CGWindowID>? {
        guard let accessibleWindows else { return nil }
        let applicationWindows = windowInfo.compactMap { info -> (id: CGWindowID, frame: CGRect, isOnScreen: Bool)? in
            guard (info[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value == processIdentifier,
                  (info[kCGWindowLayer as String] as? NSNumber)?.intValue == 0,
                  let identifier = (info[kCGWindowNumber as String] as? NSNumber)?.uint32Value,
                  let bounds = info[kCGWindowBounds as String] as? NSDictionary,
                  let frame = CGRect(dictionaryRepresentation: bounds as CFDictionary) else { return nil }
            return (identifier, WindowPreviewLayout.appKitFrame(for: frame, mainScreenTop: mainScreenTop),
                    (info[kCGWindowIsOnscreen as String] as? NSNumber)?.boolValue == true)
        }
        let accessibleFrames = accessibleWindows.compactMap(\.frame)
        let companionFrames = applicationWindows.map(\.frame)
        let candidates = applicationWindows.filter { window in
            window.frame.width >= 80 && window.frame.height >= 50 && isPreviewCandidate(
                frame: window.frame, isOnScreen: window.isOnScreen, accessibleWindows: accessibleFrames,
                screenFrames: screenFrames, companionFrames: companionFrames,
                windowID: window.id, accessibleWindowIdentities: accessibleWindows
            )
        }
        return previewWindowIDs(
            candidates: candidates.map { ($0.id, $0.frame) }, accessibleWindows: accessibleWindows,
            bundleIdentifier: bundleIdentifier, frontmostWindowIDs: frontmostWindowIDs
        )
    }

    static func isPreviewCandidate(
        frame: CGRect,
        isOnScreen: Bool,
        accessibleWindows: [CGRect]?,
        screenFrames: [CGRect] = [],
        companionFrames: [CGRect] = [],
        windowID: CGWindowID? = nil,
        accessibleWindowIdentities: [WindowPreviewAccessibleWindow]? = nil
    ) -> Bool {
        // Browsers expose toolbar surfaces as layer-zero windows with extreme aspect ratios.
        guard frame.width <= frame.height * 6, frame.height <= frame.width * 6 else { return false }
        if let windowID, let accessibleWindowIdentities, !accessibleWindowIdentities.isEmpty {
            if accessibleWindowIdentities.contains(where: { $0.id == windowID }) { return true }
            if accessibleWindowIdentities.contains(where: {
                $0.id != nil && framesMatch($0.frame, frame, tolerance: 8)
            }) { return false }
            return accessibleWindowIdentities.contains(where: {
                $0.id == nil && framesMatch($0.frame, frame, tolerance: 8)
            }) || matchesFullScreenDisplay(frame, screenFrames: screenFrames, companionFrames: companionFrames)
        }
        if let accessibleWindows, !accessibleWindows.isEmpty {
            if accessibleWindows.contains(where: {
                abs($0.minX - frame.minX) <= 8 && abs($0.minY - frame.minY) <= 8
                    && abs($0.width - frame.width) <= 8 && abs($0.height - frame.height) <= 8
            }) { return true }
            // AX can omit full-screen windows even while reporting the app's ordinary windows.
            return matchesFullScreenDisplay(frame, screenFrames: screenFrames, companionFrames: companionFrames)
        }
        return isOnScreen || matchesFullScreenDisplay(frame, screenFrames: screenFrames, companionFrames: companionFrames)
    }

    fileprivate static func matchesFullScreenDisplay(_ frame: CGRect, screenFrames: [CGRect], companionFrames: [CGRect]) -> Bool {
        // Full-screen browsers can split their top chrome into separate layer-zero windows.
        let headers = companionFrames.filter { $0.width > $0.height * 6 }.sorted { $0.minY < $1.minY }
        return screenFrames.contains { screen in
            guard abs(screen.minX - frame.minX) <= 8 && abs(screen.maxX - frame.maxX) <= 8
                && abs(screen.minY - frame.minY) <= 48 else { return false }
            var top = frame.maxY
            for header in headers where abs(screen.minX - header.minX) <= 8 && abs(screen.maxX - header.maxX) <= 8
                && header.minY <= top + 8 && header.maxY <= screen.maxY + 8 {
                top = max(top, header.maxY)
            }
            return abs(screen.maxY - top) <= 48
        }
    }

    static func canActivateWithoutAccessibilityWindow(
        frame: CGRect,
        isOnlyPreview: Bool,
        screenFrames: [CGRect],
        companionFrames: [CGRect] = []
    ) -> Bool {
        isOnlyPreview && matchesFullScreenDisplay(frame, screenFrames: screenFrames, companionFrames: companionFrames)
    }

    static func currentTarget(
        windowID: CGWindowID,
        processIdentifier: pid_t,
        mainScreenTop: CGFloat
    ) -> (title: String, frame: CGRect, companionFrames: [CGRect])? {
        guard let windowInfo = CGWindowListCopyWindowInfo(
            .optionAll, kCGNullWindowID
        ) as? [[String: Any]] else { return nil }
        return currentTarget(
            windowID: windowID, processIdentifier: processIdentifier,
            windowInfo: windowInfo, mainScreenTop: mainScreenTop
        )
    }

    static func currentTarget(
        windowID: CGWindowID,
        processIdentifier: pid_t,
        windowInfo: [[String: Any]],
        mainScreenTop: CGFloat
    ) -> (title: String, frame: CGRect, companionFrames: [CGRect])? {
        guard let info = windowInfo.first(where: {
                  ($0[kCGWindowNumber as String] as? NSNumber)?.uint32Value == windowID
                      && ($0[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value == processIdentifier
              }), let bounds = info[kCGWindowBounds as String] as? NSDictionary,
              let frame = CGRect(dictionaryRepresentation: bounds as CFDictionary) else { return nil }
        let companionFrames = windowInfo.compactMap { window -> CGRect? in
            guard (window[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value == processIdentifier,
                  (window[kCGWindowLayer as String] as? NSNumber)?.intValue == 0,
                  let bounds = window[kCGWindowBounds as String] as? NSDictionary,
                  let frame = CGRect(dictionaryRepresentation: bounds as CFDictionary) else { return nil }
            return WindowPreviewLayout.appKitFrame(for: frame, mainScreenTop: mainScreenTop)
        }
        return (
            info[kCGWindowName as String] as? String ?? "",
            WindowPreviewLayout.appKitFrame(for: frame, mainScreenTop: mainScreenTop),
            companionFrames
        )
    }

    static func index(
        title: String,
        frame: CGRect,
        candidates: [(title: String?, frame: CGRect?)],
        screenFrames: [CGRect] = [],
        isOnlyPreview: Bool = false,
        companionFrames: [CGRect] = [],
        windowID: CGWindowID? = nil,
        candidateWindowIDs: [CGWindowID?] = []
    ) -> Int? {
        if let windowID, let index = candidateWindowIDs.firstIndex(where: { $0 == windowID }) {
            return index
        }
        let fallbackIndices = candidates.indices.filter {
            windowID == nil || $0 >= candidateWindowIDs.count || candidateWindowIDs[$0] == nil
        }
        if isOnlyPreview, candidates.count == 1, fallbackIndices.contains(0), candidates[0].frame == nil,
           matchesFullScreenDisplay(frame, screenFrames: screenFrames, companionFrames: companionFrames) {
            return 0
        }
        let nearby = fallbackIndices.filter {
            framesMatch(candidates[$0].frame, frame, tolerance: 8)
        }
        if nearby.count == 1 { return nearby.first }
        let matches = fallbackIndices.filter {
            (candidates[$0].title == title || (title.isEmpty && candidates[$0].title == nil))
                && framesMatch(candidates[$0].frame, frame, tolerance: 16)
        }
        if matches.count == 1 { return matches.first }
        let ranked = matches.sorted {
            distance(candidates[$0].frame, to: frame) < distance(candidates[$1].frame, to: frame)
        }
        guard let first = ranked.first,
              distance(candidates[first].frame, to: frame).isFinite,
              distance(candidates[first].frame, to: frame) < distance(candidates[ranked[1]].frame, to: frame)
        else { return nil }
        return first
    }

    private static func framesMatch(_ candidate: CGRect?, _ target: CGRect, tolerance: CGFloat) -> Bool {
        guard let candidate else { return false }
        return abs(candidate.minX - target.minX) <= tolerance
            && abs(candidate.minY - target.minY) <= tolerance
            && abs(candidate.width - target.width) <= tolerance
            && abs(candidate.height - target.height) <= tolerance
    }

    private static func distance(_ candidate: CGRect?, to target: CGRect) -> CGFloat {
        guard let candidate else { return .infinity }
        return abs(candidate.minX - target.minX) + abs(candidate.minY - target.minY)
            + abs(candidate.width - target.width) + abs(candidate.height - target.height)
    }
}

final class WindowPreviewPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    // Mirror IslandPanel so native glass remains refractive without taking focus.
    @objc(_hasActiveAppearance)
    private func previewHasActiveAppearance() -> Bool { true }
}

final class WindowPreviewPeekPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

final class WindowPreviewHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

@MainActor
final class WindowPreviewController: ObservableObject {
    @MainActor
    struct Dependencies {
        var hasPermissions: () -> Bool = {
            AccessibilityPermission.isTrusted && CGPreflightScreenCaptureAccess()
        }
        var requestPermissions: () -> Void = {
            _ = AccessibilityPermission.promptIfNeeded()
            if !CGPreflightScreenCaptureAccess() { _ = CGRequestScreenCaptureAccess() }
        }
        var addGlobalMonitor: (@escaping (NSEvent) -> Void) -> Any? = {
            NSEvent.addGlobalMonitorForEvents(matching: eventMask, handler: $0)
        }
        var addLocalMonitor: (@escaping (NSEvent) -> NSEvent?) -> Any? = {
            NSEvent.addLocalMonitorForEvents(matching: eventMask, handler: $0)
        }
        var removeMonitor: (Any) -> Void = { NSEvent.removeMonitor($0) }
        var addSpaceChangeObserver: (@escaping @MainActor () -> Void) -> Any = { action in
            NSWorkspace.shared.notificationCenter.addObserver(
                forName: NSWorkspace.activeSpaceDidChangeNotification,
                object: NSWorkspace.shared,
                queue: .main
            ) { _ in
                MainActor.assumeIsolated { action() }
            }
        }
        var addApplicationActivationObserver: (@escaping @MainActor () -> Void) -> Any = { action in
            NSWorkspace.shared.notificationCenter.addObserver(
                forName: NSWorkspace.didActivateApplicationNotification,
                object: NSWorkspace.shared,
                queue: .main
            ) { _ in
                MainActor.assumeIsolated { action() }
            }
        }
        var addApplicationTerminationObserver: (@escaping @MainActor (pid_t) -> Void) -> Any = { action in
            NSWorkspace.shared.notificationCenter.addObserver(
                forName: NSWorkspace.didTerminateApplicationNotification,
                object: NSWorkspace.shared,
                queue: .main
            ) { notification in
                guard let application = notification.userInfo?[NSWorkspace.applicationUserInfoKey]
                    as? NSRunningApplication else { return }
                MainActor.assumeIsolated { action(application.processIdentifier) }
            }
        }
        var removeWorkspaceObserver: (Any) -> Void = {
            NSWorkspace.shared.notificationCenter.removeObserver($0)
        }
        var frontmostProcessIdentifier: () -> pid_t? = {
            NSWorkspace.shared.frontmostApplication?.processIdentifier
        }
        var presentWindowIDs: (pid_t) -> Set<CGWindowID>? = { processIdentifier in
            guard let windows = CGWindowListCopyWindowInfo(.optionAll, kCGNullWindowID)
                as? [[String: Any]] else { return nil }
            let screenFrames = NSScreen.screens.map(\.frame)
            let bundleIdentifier = NSRunningApplication(processIdentifier: processIdentifier)?.bundleIdentifier
            return WindowPreviewWindowMatch.presentWindowIDs(
                processIdentifier: processIdentifier, windowInfo: windows,
                accessibleWindows: WindowPreviewController.accessibleWindows(
                    processIdentifier: processIdentifier,
                    readsMainWindow: bundleIdentifier == WindowPreviewWindowMatch.qqMusicBundleIdentifier
                ),
                screenFrames: screenFrames,
                mainScreenTop: screenFrames.first?.maxY ?? 0,
                bundleIdentifier: bundleIdentifier,
                frontmostWindowIDs: { WindowPreviewController.frontmostWindowIDs(processIdentifier: processIdentifier) }
            )
        }
        var timer: (TimeInterval, Bool, @escaping @MainActor () -> Void) -> Timer = { interval, repeats, action in
            Timer.scheduledTimer(withTimeInterval: interval, repeats: repeats) { _ in
                MainActor.assumeIsolated { action() }
            }
        }
        var captureWindows: (pid_t) async throws -> [WindowPreviewSnapshot] = {
            try await WindowPreviewController.captureWindows(processIdentifier: $0)
        }
        var capturePeekImage: (pid_t, CGWindowID) async throws -> NSImage? = {
            try await WindowPreviewController.capturePeekImage(processIdentifier: $0, windowID: $1)
        }
        var isPointerInPanel: (WindowPreviewController) -> Bool = {
            guard let panel = $0.panel, panel.isVisible else { return false }
            return panel.frame.contains(NSEvent.mouseLocation)
        }
        var dockSelection: () -> WindowPreviewSelection? = { WindowPreviewController.dockSelectionAtPointer() }
        var dockMenuIsOpen: () -> Bool = {
            WindowPreviewController.dockMenuIsOpen(processIdentifier:
                NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock").first?.processIdentifier)
        }
        var switcherSelection: () -> WindowPreviewSelection? = { WindowPreviewController.switcherSelection() }
        var commandPressed: () -> Bool = { CGEventSource.flagsState(.combinedSessionState).contains(.maskCommand) }
        var present: (WindowPreviewController, WindowPreviewSelection?) -> Void = { controller, selection in
            if let selection { controller.updatePanel(for: selection) } else { controller.panel?.orderOut(nil) }
        }
        var presentPeek: (WindowPreviewController, WindowPreviewPeekState?) -> Void = { controller, state in
            controller.updatePeekPanel(for: state)
        }
        var orderPanelFront: (NSPanel) -> Void = { $0.orderFrontRegardless() }
        var orderPeekPanelFront: (NSPanel) -> Void = { $0.orderFrontRegardless() }
        var activate: (pid_t, WindowPreviewSnapshot, Bool) -> Void = {
            WindowPreviewController.activate($1, processIdentifier: $0, isOnlyPreview: $2)
        }
    }

    private static let eventMask: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDown, .rightMouseDown, .keyDown, .flagsChanged]
    @Published private(set) var appName = ""
    @Published private(set) var appIcon: NSImage?
    @Published private(set) var windows: [WindowPreviewSnapshot] = []
    @Published private(set) var visualStyle: IslandVisualStyle = .transparent
    @Published private(set) var hoveredWindowID: CGWindowID?
    @Published private(set) var peekState: WindowPreviewPeekState?
    @Published private(set) var peekCornerRadius: CGFloat = 12

    private var enabled = false
    private var globalMonitor: Any?
    private var localMonitor: Any?
    private var spaceChangeObserver: Any?
    private var applicationActivationObserver: Any?
    private var applicationTerminationObserver: Any?
    private var needsSpaceRefront = false
    private var switcherTimer: Timer?
    private var hoverTimer: Timer?
    private var dismissTimer: Timer?
    private var peekTimer: Timer?
    private var peekDismissTimer: Timer?
    private var captureTimer: Timer?
    private var prefetchTimer: Timer?
    private var transitionTimers: [pid_t: Timer] = [:]
    private(set) var captureTask: Task<Void, Never>?
    private(set) var peekCaptureTask: Task<Void, Never>?
    private(set) var prefetchTask: Task<Void, Never>?
    private var generation = 0
    private var peekGeneration = 0
    private var prefetchGeneration = 0
    private var prefetchProcessIdentifier: pid_t?
    private var imageCache = WindowPreviewImageCache()
    private var lastPointerProbe: TimeInterval = 0
    private var selection: WindowPreviewSelection?
    private var panel: NSPanel?
    private var peekPanel: NSPanel?
    private let dependencies: Dependencies

    var showsAppHeader: Bool { selection?.source == .dock }

    init(dependencies: Dependencies = Dependencies()) {
        self.dependencies = dependencies
    }

    func setVisualStyle(_ style: IslandVisualStyle) {
        guard visualStyle != style else { return }
        visualStyle = style
    }

    func configure(enabled: Bool, requestPermissions: Bool = false) {
        let wasEnabled = self.enabled
        self.enabled = enabled
        if enabled {
            if !wasEnabled && requestPermissions { dependencies.requestPermissions() }
            refreshPermissions()
        } else {
            stopMonitoring()
        }
    }

    func refreshPermissions() {
        guard enabled else { return }
        if dependencies.hasPermissions() {
            startMonitoring()
        } else {
            stopMonitoring()
        }
    }

    func stop() {
        enabled = false
        stopMonitoring()
    }

    private func startMonitoring() {
        guard globalMonitor == nil else { return }
        globalMonitor = dependencies.addGlobalMonitor { [weak self] event in
            MainActor.assumeIsolated { self?.handle(event) }
        }
        localMonitor = dependencies.addLocalMonitor { [weak self] event in
            MainActor.assumeIsolated { self?.handle(event) }
            return event
        }
        if globalMonitor == nil || localMonitor == nil {
            stopMonitoring()
            return
        }
        spaceChangeObserver = dependencies.addSpaceChangeObserver { [weak self] in
            self?.clearPeek()
            self?.needsSpaceRefront = true
            self?.scheduleForegroundCapture(afterTransition: true)
        }
        applicationActivationObserver = dependencies.addApplicationActivationObserver { [weak self] in
            self?.scheduleForegroundCapture(afterTransition: true)
        }
        applicationTerminationObserver = dependencies.addApplicationTerminationObserver { [weak self] processIdentifier in
            guard let self else { return }
            self.transitionTimers.removeValue(forKey: processIdentifier)?.invalidate()
            if self.prefetchProcessIdentifier == processIdentifier {
                self.cancelForegroundCapture()
            }
            self.imageCache.remove(processIdentifier: processIdentifier)
            if self.selection?.processIdentifier == processIdentifier { self.clearSelection() }
        }
        scheduleForegroundCapture()
    }

    private func stopMonitoring() {
        if let globalMonitor { dependencies.removeMonitor(globalMonitor) }
        if let localMonitor { dependencies.removeMonitor(localMonitor) }
        if let spaceChangeObserver { dependencies.removeWorkspaceObserver(spaceChangeObserver) }
        if let applicationActivationObserver { dependencies.removeWorkspaceObserver(applicationActivationObserver) }
        if let applicationTerminationObserver { dependencies.removeWorkspaceObserver(applicationTerminationObserver) }
        globalMonitor = nil
        localMonitor = nil
        spaceChangeObserver = nil
        applicationActivationObserver = nil
        applicationTerminationObserver = nil
        needsSpaceRefront = false
        transitionTimers.values.forEach { $0.invalidate() }
        transitionTimers.removeAll()
        cancelForegroundCapture()
        imageCache.removeAll()
        switcherTimer?.invalidate()
        switcherTimer = nil
        hoverTimer?.invalidate()
        hoverTimer = nil
        dismissTimer?.invalidate()
        dismissTimer = nil
        clearSelection()
    }

    private func handle(_ event: NSEvent) {
        if event.type == .mouseMoved {
            guard switcherTimer == nil,
                  event.timestamp - lastPointerProbe >= 0.08 else { return }
            lastPointerProbe = event.timestamp
        }
        guard enabled, dependencies.hasPermissions() else {
            stopMonitoring()
            return
        }
        switch event.type {
        case .mouseMoved:
            handlePointer()
        case .keyDown:
            if event.keyCode == 48 && event.modifierFlags.contains(.command) {
                beginSwitcher()
            } else if event.keyCode == 53 && switcherTimer != nil {
                endSwitcher()
            }
        case .flagsChanged:
            if event.modifierFlags.contains(.command) {
                beginSwitcher()
            } else if switcherTimer != nil {
                endSwitcher()
            }
        case .leftMouseDown, .rightMouseDown:
            if switcherTimer == nil,
               event.type == .rightMouseDown || event.modifierFlags.contains(.control) {
                hoverTimer?.invalidate()
                clearSelection()
                return
            }
            if event.type == .leftMouseDown, !event.modifierFlags.contains(.control),
               let clicked = dependencies.dockSelection() {
                deferCaptures(for: clicked.processIdentifier)
            }
            if switcherTimer == nil && !dependencies.isPointerInPanel(self) {
                scheduleDismiss()
            }
        default:
            break
        }
    }

    private func handlePointer() {
        if dependencies.dockMenuIsOpen() {
            hoverTimer?.invalidate()
            clearSelection()
            return
        }
        if dependencies.isPointerInPanel(self) {
            dismissTimer?.invalidate()
            dismissTimer = nil
            return
        }
        clearPeek()
        guard let hovered = dependencies.dockSelection() else {
            hoverTimer?.invalidate()
            hoverTimer = nil
            scheduleDismiss()
            return
        }
        dismissTimer?.invalidate()
        dismissTimer = nil
        if selection?.source == .dock && selection?.processIdentifier == hovered.processIdentifier {
            return
        }
        hoverTimer?.invalidate()
        let processIdentifier = hovered.processIdentifier
        hoverTimer = dependencies.timer(0.22, false) { [weak self] in
            guard let self, !self.dependencies.dockMenuIsOpen(),
                  let current = self.dependencies.dockSelection(),
                  current.processIdentifier == processIdentifier else { return }
            self.hoverTimer = nil
            self.select(current)
        }
    }

    func scheduleDismiss() {
        guard selection?.source == .dock, dismissTimer == nil else { return }
        dismissTimer = dependencies.timer(0.25, false) { [weak self] in
            self?.dismissTimer = nil
            self?.clearSelection()
        }
    }

    func beginSwitcher() {
        guard switcherTimer == nil else { return }
        hoverTimer?.invalidate()
        hoverTimer = nil
        clearSelection()
        switcherTimer = dependencies.timer(0.12, true) { [weak self] in
            guard let self else { return }
            guard self.enabled, self.dependencies.hasPermissions() else {
                self.stopMonitoring()
                return
            }
            if !self.dependencies.commandPressed() {
                self.endSwitcher()
                return
            }
            if let selected = self.dependencies.switcherSelection() {
                self.select(selected)
            } else {
                self.clearSelection()
            }
        }
        switcherTimer?.fire()
    }

    private func endSwitcher() {
        switcherTimer?.invalidate()
        switcherTimer = nil
        clearSelection()
    }

    func select(_ next: WindowPreviewSelection) {
        guard enabled, dependencies.hasPermissions() else {
            stopMonitoring()
            return
        }
        if prefetchProcessIdentifier == next.processIdentifier { cancelForegroundCapture() }
        if selection?.processIdentifier == next.processIdentifier && selection?.source == next.source {
            if selection?.anchor != next.anchor {
                selection = next
                dependencies.present(self, next)
            }
            return
        }
        clearSelection()
        selection = next
        appName = next.appName
        appIcon = next.icon
        captureTimer = dependencies.timer(1, true) { [weak self] in
            self?.refreshWindows()
        }
        refreshWindows()
    }

    private func clearSelection() {
        clearPeek()
        dismissTimer?.invalidate()
        dismissTimer = nil
        generation &+= 1
        captureTask?.cancel()
        captureTask = nil
        captureTimer?.invalidate()
        captureTimer = nil
        selection = nil
        windows = []
        appName = ""
        appIcon = nil
        dependencies.present(self, nil)
    }

    func hoverPreview(_ snapshot: WindowPreviewSnapshot) {
        guard enabled, dependencies.hasPermissions(),
              selection?.source == .dock,
              let current = windows.first(where: { $0.id == snapshot.id }) else { return }
        peekDismissTimer?.invalidate()
        peekDismissTimer = nil
        if let active = peekState {
            hoveredWindowID = current.id
            if active.windowID == current.id
                && active.processIdentifier == selection?.processIdentifier
                && (active.isHighResolution || peekCaptureTask != nil) {
                return
            }
            peekTimer?.invalidate()
            peekTimer = nil
            beginPeek(for: current)
            return
        }
        if hoveredWindowID == current.id && (peekTimer != nil || peekCaptureTask != nil) {
            return
        }
        hoveredWindowID = current.id
        peekGeneration &+= 1
        peekCaptureTask?.cancel()
        peekCaptureTask = nil
        peekTimer?.invalidate()
        let targetID = current.id
        peekTimer = dependencies.timer(0.15, false) { [weak self] in
            guard let self else { return }
            self.peekTimer = nil
            guard self.selection?.source == .dock,
                  self.hoveredWindowID == targetID,
                  let latest = self.windows.first(where: { $0.id == targetID }) else { return }
            self.beginPeek(for: latest)
        }
    }

    func unhoverPreview(windowID: CGWindowID) {
        guard hoveredWindowID == windowID else { return }
        hoveredWindowID = nil
        peekTimer?.invalidate()
        peekTimer = nil
        guard peekState != nil || peekCaptureTask != nil else { return }
        peekDismissTimer?.invalidate()
        peekDismissTimer = dependencies.timer(0.1, false) { [weak self] in
            guard let self else { return }
            self.peekDismissTimer = nil
            guard self.hoveredWindowID == nil else { return }
            self.clearPeek()
        }
    }

    private func beginPeek(for snapshot: WindowPreviewSnapshot) {
        guard enabled, dependencies.hasPermissions(),
              let selection, selection.source == .dock else { return }
        peekGeneration &+= 1
        let currentGeneration = peekGeneration
        peekCaptureTask?.cancel()
        peekCaptureTask = nil
        let processIdentifier = selection.processIdentifier
        let windowID = snapshot.id
        if let image = snapshot.image {
            let state = WindowPreviewPeekState(
                processIdentifier: processIdentifier,
                windowID: windowID,
                frame: snapshot.frame,
                image: image,
                isHighResolution: false
            )
            peekState = state
            dependencies.presentPeek(self, state)
        } else if peekState != nil {
            peekState = nil
            dependencies.presentPeek(self, nil)
        }
        let capturePeekImage = dependencies.capturePeekImage
        peekCaptureTask = Task { [weak self] in
            defer {
                if self?.peekGeneration == currentGeneration { self?.peekCaptureTask = nil }
            }
            let image = try? await capturePeekImage(processIdentifier, windowID)
            guard !Task.isCancelled, let self, self.peekGeneration == currentGeneration else { return }
            guard self.enabled, self.dependencies.hasPermissions() else {
                self.stopMonitoring()
                return
            }
            let isSameTarget = self.hoveredWindowID == windowID
                || (self.hoveredWindowID == nil
                    && self.peekState?.windowID == windowID
                    && self.peekState?.processIdentifier == processIdentifier)
            guard let image,
                  self.selection?.source == .dock,
                  self.selection?.processIdentifier == processIdentifier,
                  isSameTarget,
                  let latest = self.windows.first(where: { $0.id == windowID }) else { return }
            let upgraded = WindowPreviewPeekState(
                processIdentifier: processIdentifier,
                windowID: windowID,
                frame: latest.frame,
                image: image,
                isHighResolution: true
            )
            self.peekState = upgraded
            self.dependencies.presentPeek(self, upgraded)
        }
    }

    func clearPeek() {
        hoveredWindowID = nil
        peekTimer?.invalidate()
        peekTimer = nil
        peekDismissTimer?.invalidate()
        peekDismissTimer = nil
        peekGeneration &+= 1
        peekCaptureTask?.cancel()
        peekCaptureTask = nil
        guard peekState != nil else { return }
        peekState = nil
        dependencies.presentPeek(self, nil)
    }

    private func reconcilePeekAfterRefresh() {
        guard let currentPeek = peekState else { return }
        guard selection?.source == .dock,
              currentPeek.processIdentifier == selection?.processIdentifier,
              let latest = windows.first(where: { $0.id == currentPeek.windowID }) else {
            clearPeek()
            return
        }
        let updatedImage = currentPeek.isHighResolution ? currentPeek.image : (latest.image ?? currentPeek.image)
        guard latest.frame != currentPeek.frame || updatedImage !== currentPeek.image else { return }
        let updated = WindowPreviewPeekState(
            processIdentifier: currentPeek.processIdentifier,
            windowID: currentPeek.windowID,
            frame: latest.frame,
            image: updatedImage,
            isHighResolution: currentPeek.isHighResolution
        )
        peekState = updated
        dependencies.presentPeek(self, updated)
    }

    private func scheduleForegroundCapture(afterTransition: Bool = false) {
        guard enabled, dependencies.hasPermissions() else { return }
        if afterTransition, let processIdentifier = dependencies.frontmostProcessIdentifier() {
            deferCaptures(for: processIdentifier)
            return
        }
        cancelForegroundCapture()
        prefetchTimer = dependencies.timer(0.2, false) { [weak self] in
            self?.prefetchTimer = nil
            self?.captureForegroundApplication()
        }
    }

    private func deferCaptures(for processIdentifier: pid_t) {
        cancelForegroundCapture()
        transitionTimers[processIdentifier]?.invalidate()
        if selection?.processIdentifier == processIdentifier {
            clearPeek()
            generation &+= 1
            captureTask?.cancel()
            captureTask = nil
            windows = []
            dependencies.present(self, nil)
        }
        // Dock restoration outlasts the hover delay; both capture paths must wait for it.
        transitionTimers[processIdentifier] = dependencies.timer(0.8, false) { [weak self] in
            guard let self else { return }
            self.transitionTimers.removeValue(forKey: processIdentifier)
            if self.selection?.processIdentifier == processIdentifier {
                self.refreshWindows()
            } else {
                self.captureForegroundApplication()
            }
        }
    }

    private func cancelForegroundCapture() {
        prefetchTimer?.invalidate()
        prefetchTimer = nil
        prefetchGeneration &+= 1
        prefetchTask?.cancel()
        prefetchTask = nil
        prefetchProcessIdentifier = nil
    }

    private func captureForegroundApplication(retriesRemaining: Int = 3) {
        guard enabled, dependencies.hasPermissions(),
              let processIdentifier = dependencies.frontmostProcessIdentifier(),
              processIdentifier != getpid(),
              transitionTimers[processIdentifier] == nil,
              selection?.processIdentifier != processIdentifier else { return }
        cancelForegroundCapture()
        let currentGeneration = prefetchGeneration
        prefetchProcessIdentifier = processIdentifier
        let captureWindows = dependencies.captureWindows
        prefetchTask = Task { [weak self] in
            var retryScheduled = false
            defer {
                if self?.prefetchGeneration == currentGeneration {
                    self?.prefetchTask = nil
                    if !retryScheduled { self?.prefetchProcessIdentifier = nil }
                }
            }
            let snapshots: [WindowPreviewSnapshot]
            do {
                try Task.checkCancellation()
                snapshots = try await captureWindows(processIdentifier)
            } catch {
                snapshots = []
            }
            guard !Task.isCancelled, let self, self.prefetchGeneration == currentGeneration,
                  self.enabled, self.dependencies.hasPermissions() else { return }
            _ = self.imageCache.reconcile(
                snapshots, processIdentifier: processIdentifier,
                presentWindowIDs: self.dependencies.presentWindowIDs
            )
            if retriesRemaining > 0, snapshots.isEmpty || snapshots.contains(where: { $0.image == nil }) {
                retryScheduled = true
                self.prefetchTimer = self.dependencies.timer(0.4, false) { [weak self] in
                    guard let self, self.dependencies.frontmostProcessIdentifier() == processIdentifier else { return }
                    self.captureForegroundApplication(retriesRemaining: retriesRemaining - 1)
                }
            }
        }
    }

    private func refreshWindows() {
        guard enabled, dependencies.hasPermissions() else {
            stopMonitoring()
            return
        }
        guard let selection, captureTask == nil,
              transitionTimers[selection.processIdentifier] == nil else { return }
        let currentGeneration = generation
        let captureWindows = dependencies.captureWindows
        captureTask = Task { [weak self] in
            defer {
                if self?.generation == currentGeneration { self?.captureTask = nil }
            }
            do {
                try Task.checkCancellation()
                let snapshots = try await captureWindows(selection.processIdentifier)
                guard !Task.isCancelled, let self, self.generation == currentGeneration else { return }
                guard self.dependencies.hasPermissions() else {
                    self.stopMonitoring()
                    return
                }
                self.windows = self.imageCache.reconcile(
                    snapshots, processIdentifier: selection.processIdentifier,
                    presentWindowIDs: self.dependencies.presentWindowIDs
                )
                self.reconcilePeekAfterRefresh()
                self.dependencies.present(self, self.selection)
            } catch {
                guard !Task.isCancelled, let self, self.generation == currentGeneration else { return }
                if !self.dependencies.hasPermissions() {
                    self.stopMonitoring()
                } else {
                    self.windows = self.imageCache.reconcile(
                        [], processIdentifier: selection.processIdentifier,
                        presentWindowIDs: self.dependencies.presentWindowIDs
                    )
                    self.reconcilePeekAfterRefresh()
                    self.dependencies.present(self, self.selection)
                }
            }
        }
    }

    private struct ScreenshotRequest: @unchecked Sendable {
        // ScreenCaptureKit does not annotate these objects as Sendable; each request is immutable and single-use.
        let filter: SCContentFilter
        let configuration: SCStreamConfiguration
    }

    private static func captureWindows(processIdentifier: pid_t) async throws -> [WindowPreviewSnapshot] {
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false)
        try Task.checkCancellation()
        let bundleIdentifier = NSRunningApplication(processIdentifier: processIdentifier)?.bundleIdentifier
        let accessibleWindows = Self.accessibleWindows(
            processIdentifier: processIdentifier,
            readsMainWindow: bundleIdentifier == WindowPreviewWindowMatch.qqMusicBundleIdentifier
        )
        let accessibleFrames = accessibleWindows?.compactMap(\.frame)
        let screenFrames = NSScreen.screens.map(\.frame)
        let mainScreenTop = screenFrames.first?.maxY ?? 0
        let applicationWindows = content.windows.filter { $0.owningApplication?.processID == processIdentifier }
        let companionFrames = applicationWindows.filter { $0.windowLayer == 0 }.map {
            WindowPreviewLayout.appKitFrame(for: $0.frame, mainScreenTop: mainScreenTop)
        }
        var candidates = applicationWindows.filter {
            guard $0.windowLayer == 0 && $0.frame.width >= 80 && $0.frame.height >= 50 else { return false }
            let frame = WindowPreviewLayout.appKitFrame(for: $0.frame, mainScreenTop: mainScreenTop)
            return WindowPreviewWindowMatch.isPreviewCandidate(
                frame: frame, isOnScreen: $0.isOnScreen, accessibleWindows: accessibleFrames,
                screenFrames: screenFrames, companionFrames: companionFrames,
                windowID: $0.windowID, accessibleWindowIdentities: accessibleWindows
            )
        }
        let identifiers = WindowPreviewWindowMatch.previewWindowIDs(
            candidates: candidates.map {
                ($0.windowID, WindowPreviewLayout.appKitFrame(for: $0.frame, mainScreenTop: mainScreenTop))
            },
            accessibleWindows: accessibleWindows,
            bundleIdentifier: bundleIdentifier,
            frontmostWindowIDs: { Self.frontmostWindowIDs(processIdentifier: processIdentifier) }
        )
        candidates.removeAll { !identifiers.contains($0.windowID) }
        var snapshots: [WindowPreviewSnapshot] = []
        for window in candidates {
            try Task.checkCancellation()
            let request = ScreenshotRequest(
                filter: SCContentFilter(desktopIndependentWindow: window),
                configuration: WindowPreviewCapture.configuration(for: window.frame)
            )
            let frame = WindowPreviewLayout.appKitFrame(for: window.frame, mainScreenTop: mainScreenTop)
            let image = (try? await WindowPreviewCapture.capturedCGImage(
                for: frame, screenFrames: screenFrames, companionFrames: companionFrames,
                captureImage: {
                    try await SCScreenshotManager.captureImage(
                        contentFilter: request.filter,
                        configuration: request.configuration
                    )
                },
                captureSampleBuffer: {
                    try await SCScreenshotManager.captureSampleBuffer(
                        contentFilter: request.filter,
                        configuration: request.configuration
                    )
                }
            )).map { NSImage(cgImage: $0, size: .zero) }
            try Task.checkCancellation()
            snapshots.append(WindowPreviewSnapshot(
                id: window.windowID,
                title: window.title ?? "",
                frame: frame,
                image: image
            ))
        }
        return snapshots
    }

    private static func capturePeekImage(processIdentifier: pid_t, windowID: CGWindowID) async throws -> NSImage? {
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false)
        try Task.checkCancellation()
        let applicationWindows = content.windows.filter { $0.owningApplication?.processID == processIdentifier }
        guard let window = applicationWindows.first(where: { $0.windowID == windowID }) else { return nil }
        let screenFrames = NSScreen.screens.map(\.frame)
        let mainScreenTop = screenFrames.first?.maxY ?? 0
        let companionFrames = applicationWindows.filter { $0.windowLayer == 0 }.map {
            WindowPreviewLayout.appKitFrame(for: $0.frame, mainScreenTop: mainScreenTop)
        }
        let frame = WindowPreviewLayout.appKitFrame(for: window.frame, mainScreenTop: mainScreenTop)
        let backingScaleFactor = WindowPreviewLayout.backingScaleFactor(
            for: frame,
            screens: NSScreen.screens.map { (frame: $0.frame, scale: $0.backingScaleFactor) }
        )
        let request = ScreenshotRequest(
            filter: SCContentFilter(desktopIndependentWindow: window),
            configuration: WindowPreviewCapture.peekConfiguration(
                for: window.frame,
                backingScaleFactor: backingScaleFactor
            )
        )
        return try await WindowPreviewCapture.capturedCGImage(
            for: frame, screenFrames: screenFrames, companionFrames: companionFrames,
            captureImage: {
                try await SCScreenshotManager.captureImage(
                    contentFilter: request.filter,
                    configuration: request.configuration
                )
            },
            captureSampleBuffer: {
                try await SCScreenshotManager.captureSampleBuffer(
                    contentFilter: request.filter,
                    configuration: request.configuration
                )
            }
        ).map { NSImage(cgImage: $0, size: .zero) }
    }

    private func updatePanel(for selection: WindowPreviewSelection) {
        guard !windows.isEmpty else {
            panel?.orderOut(nil)
            return
        }
        let screen = NSScreen.screens.first { $0.frame.intersects(selection.anchor) }
            ?? WindowPlacement.screenUnderMouse()
        guard let screen else { return }
        let width = min(CGFloat(windows.count) * 202 + 24, min(screen.visibleFrame.width - 24, 840))
        let height: CGFloat = showsAppHeader ? 168 : 141
        let frame = WindowPreviewLayout.frame(
            anchor: selection.anchor,
            size: CGSize(width: width, height: height),
            visibleFrame: screen.visibleFrame,
            isSwitcher: selection.source == .switcher
        )
        let panel = panel ?? makePanel()
        panel.setFrame(frame, display: true)
        if !panel.isVisible || needsSpaceRefront {
            dependencies.orderPanelFront(panel)
            needsSpaceRefront = false
        }
    }

    func makePanel() -> NSPanel {
        let panel = WindowPreviewPanel(
            contentRect: .zero,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.level = .popUpMenu
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .canJoinAllApplications, .stationary]
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        panel.contentView = WindowPreviewHostingView(rootView: WindowPreviewView(controller: self))
        self.panel = panel
        return panel
    }

    private func updatePeekPanel(for state: WindowPreviewPeekState?) {
        guard let state else {
            peekPanel?.orderOut(nil)
            return
        }
        let screens = NSScreen.screens.map { (frame: $0.frame, visibleFrame: $0.visibleFrame) }
        let activeScreen = selection.flatMap { anchorSelection in
            NSScreen.screens.first { $0.frame.intersects(anchorSelection.anchor) }
        } ?? WindowPlacement.screenUnderMouse()
        guard let layout = WindowPreviewLayout.peekLayout(
            for: state.frame,
            screens: screens,
            fallbackVisibleFrame: activeScreen?.visibleFrame
        ) else {
            peekPanel?.orderOut(nil)
            return
        }
        if peekCornerRadius != layout.cornerRadius {
            peekCornerRadius = layout.cornerRadius
        }
        let panel = peekPanel ?? makePeekPanel()
        let wasVisible = panel.isVisible
        let previousScreen = panel.screen
        panel.setFrame(layout.frame, display: true)
        if !wasVisible {
            if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
                panel.alphaValue = 1
                dependencies.orderPeekPanelFront(panel)
            } else {
                panel.alphaValue = 0
                dependencies.orderPeekPanelFront(panel)
                NSAnimationContext.runAnimationGroup { context in
                    context.duration = 0.12
                    panel.animator().alphaValue = 1
                }
            }
        } else if panel.screen != previousScreen {
            dependencies.orderPeekPanelFront(panel)
        }
    }

    func makePeekPanel() -> NSPanel {
        let panel = WindowPreviewPeekPanel(
            contentRect: .zero,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.level = WindowPreviewLayout.peekWindowLevel
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .canJoinAllApplications, .stationary, .ignoresCycle]
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        panel.ignoresMouseEvents = true
        panel.animationBehavior = .none
        panel.contentView = NSHostingView(rootView: WindowPreviewPeekView(controller: self))
        peekPanel = panel
        return panel
    }

    static func dockMenuIsOpen(
        processIdentifier: pid_t?,
        attribute: @MainActor (String, AXUIElement) -> CFTypeRef? = WindowPreviewController.attribute
    ) -> Bool {
        guard let processIdentifier,
              let children = attribute(kAXChildrenAttribute, AXUIElementCreateApplication(processIdentifier))
              as? [AXUIElement] else { return false }
        return children.contains { attribute(kAXRoleAttribute, $0) as? String == kAXMenuRole as String }
    }

    private static func dockSelectionAtPointer() -> WindowPreviewSelection? {
        guard let dock = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock").first
        else { return nil }
        let pointer = NSEvent.mouseLocation
        let quartzPoint = WindowPreviewLayout.quartzPoint(
            for: pointer,
            mainScreenTop: NSScreen.screens.first?.frame.maxY ?? 0
        )
        var hit: AXUIElement?
        guard AXUIElementCopyElementAtPosition(
                  AXUIElementCreateApplication(dock.processIdentifier),
                  Float(quartzPoint.x), Float(quartzPoint.y), &hit
              ) == .success,
              let item = hit,
              Self.attributeString(kAXSubroleAttribute, from: item) == "AXApplicationDockItem",
              let frame = Self.frame(of: item),
              frame.insetBy(dx: -6, dy: -6).contains(pointer) else { return nil }
        return selection(for: item, source: .dock, anchor: frame)
    }

    private static func switcherSelection() -> WindowPreviewSelection? {
        guard let dock = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock").first,
              let list = Self.findSwitcher(in: AXUIElementCreateApplication(dock.processIdentifier), depth: 5),
              let selected = Self.attribute(kAXSelectedChildrenAttribute, from: list) as? [AXUIElement],
              let item = selected.first,
              let frame = Self.frame(of: item) else { return nil }
        return selection(
            for: item, source: .switcher,
            anchor: WindowPreviewLayout.switcherAnchor(icon: frame, list: Self.frame(of: list))
        )
    }

    private static func selection(
        for element: AXUIElement,
        source: WindowPreviewSource,
        anchor: CGRect
    ) -> WindowPreviewSelection? {
        let url = (Self.attribute(kAXURLAttribute, from: element) as? NSURL)?.absoluteURL
        let bundleIdentifier = url.flatMap { Bundle(url: $0)?.bundleIdentifier }
        let title = Self.attributeString(kAXTitleAttribute, from: element)
        let app = bundleIdentifier.flatMap {
            NSRunningApplication.runningApplications(withBundleIdentifier: $0).first
        } ?? NSWorkspace.shared.runningApplications.first { $0.localizedName == title }
        guard let app, !app.isTerminated else { return nil }
        return WindowPreviewSelection(
            processIdentifier: app.processIdentifier,
            appName: app.localizedName ?? title ?? "",
            icon: app.icon,
            anchor: anchor,
            source: source
        )
    }

    private static func findSwitcher(in element: AXUIElement, depth: Int) -> AXUIElement? {
        if attributeString(kAXSubroleAttribute, from: element) == "AXProcessSwitcherList" { return element }
        guard depth > 0,
              let children = attribute(kAXChildrenAttribute, from: element) as? [AXUIElement] else { return nil }
        for child in children {
            if let found = findSwitcher(in: child, depth: depth - 1) { return found }
        }
        return nil
    }

    private static func attribute(_ name: String, from element: AXUIElement) -> CFTypeRef? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success else { return nil }
        return value
    }

    private static func frontmostWindowIDs(processIdentifier: pid_t) -> [CGWindowID]? {
        guard let windows = CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID)
            as? [[String: Any]] else { return nil }
        return windows.compactMap { window in
            guard (window[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value == processIdentifier else { return nil }
            return (window[kCGWindowNumber as String] as? NSNumber)?.uint32Value
        }
    }

    private static func accessibleWindows(
        processIdentifier: pid_t,
        readsMainWindow: Bool = false
    ) -> [WindowPreviewAccessibleWindow]? {
        let windows = Self.attribute(
            kAXWindowsAttribute, from: AXUIElementCreateApplication(processIdentifier)
        ) as? [AXUIElement]
        return windows?.map {
            WindowPreviewAccessibleWindow(
                element: $0, frame: Self.frame(of: $0),
                isMain: readsMainWindow && (Self.attribute(kAXMainAttribute, from: $0) as? Bool == true)
            )
        }
    }

    private static func attributeString(_ name: String, from element: AXUIElement) -> String? {
        attribute(name, from: element) as? String
    }

    private static func frame(of element: AXUIElement) -> CGRect? {
        guard let position = attribute(kAXPositionAttribute, from: element),
              let size = attribute(kAXSizeAttribute, from: element),
              CFGetTypeID(position) == AXValueGetTypeID(),
              CFGetTypeID(size) == AXValueGetTypeID() else { return nil }
        var origin = CGPoint.zero
        var dimensions = CGSize.zero
        guard AXValueGetValue(position as! AXValue, .cgPoint, &origin),
              AXValueGetValue(size as! AXValue, .cgSize, &dimensions) else { return nil }
        let mainTop = NSScreen.screens.first?.frame.maxY ?? 0
        return WindowPreviewLayout.appKitFrame(
            for: CGRect(origin: origin, size: dimensions),
            mainScreenTop: mainTop
        )
    }

    func activate(_ snapshot: WindowPreviewSnapshot) {
        guard let selection, let current = windows.first(where: { $0.id == snapshot.id }) else { return }
        let isOnlyPreview = windows.count == 1
        endSwitcher()
        deferCaptures(for: selection.processIdentifier)
        dependencies.activate(selection.processIdentifier, current, isOnlyPreview)
    }

    private static func activate(_ snapshot: WindowPreviewSnapshot, processIdentifier: pid_t, isOnlyPreview: Bool) {
        guard let app = NSRunningApplication(processIdentifier: processIdentifier),
              let target = WindowPreviewWindowMatch.currentTarget(
                  windowID: snapshot.id,
                  processIdentifier: processIdentifier,
                  mainScreenTop: NSScreen.screens.first?.frame.maxY ?? 0
              ) else { return }
        let appElement = AXUIElementCreateApplication(processIdentifier)
        let axWindows = Self.attribute(kAXWindowsAttribute, from: appElement) as? [AXUIElement] ?? []
        let screenFrames = NSScreen.screens.map(\.frame)
        if axWindows.isEmpty {
            guard WindowPreviewWindowMatch.canActivateWithoutAccessibilityWindow(
                frame: target.frame, isOnlyPreview: isOnlyPreview, screenFrames: screenFrames,
                companionFrames: target.companionFrames
            ) else { return }
            _ = app.activate()
            return
        }
        let candidates = axWindows.map {
            (title: Self.attributeString(kAXTitleAttribute, from: $0), frame: Self.frame(of: $0))
        }
        let identities = axWindows.map { WindowPreviewAccessibleWindow(element: $0, frame: nil).id }
        let index = WindowPreviewWindowMatch.index(
            title: target.title,
            frame: target.frame,
            candidates: candidates,
            screenFrames: screenFrames,
            isOnlyPreview: isOnlyPreview,
            companionFrames: target.companionFrames,
            windowID: snapshot.id,
            candidateWindowIDs: identities
        )
        guard let index else { return }
        _ = app.activate()
        let window = axWindows[index]
        _ = AXUIElementSetAttributeValue(window, kAXMinimizedAttribute as CFString, kCFBooleanFalse)
        _ = AXUIElementPerformAction(window, kAXRaiseAction as CFString)
    }
}

struct WindowPreviewHoverTracker: NSViewRepresentable {
    let onHover: (Bool) -> Void

    final class TrackingView: NSView {
        var onHover: ((Bool) -> Void)?
        private var trackingArea: NSTrackingArea?

        override func updateTrackingAreas() {
            super.updateTrackingAreas()
            if let trackingArea { removeTrackingArea(trackingArea) }
            // Keep hover tracking active while another application owns focus.
            let area = NSTrackingArea(
                rect: .zero,
                options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                owner: self,
                userInfo: nil
            )
            addTrackingArea(area)
            trackingArea = area
        }

        override func mouseEntered(with event: NSEvent) {
            onHover?(true)
        }

        override func mouseExited(with event: NSEvent) {
            onHover?(false)
        }

        override func hitTest(_ point: NSPoint) -> NSView? { nil }
    }

    func makeNSView(context: Context) -> TrackingView {
        let view = TrackingView()
        view.onHover = onHover
        return view
    }

    func updateNSView(_ view: TrackingView, context: Context) {
        view.onHover = onHover
    }
}

struct WindowPreviewPeekView: View {
    @ObservedObject var controller: WindowPreviewController

    var body: some View {
        if let peek = controller.peekState,
           let cgImage = peek.image.cgImage(forProposedRect: nil, context: nil, hints: nil) {
            let radius = controller.peekCornerRadius
            let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
            Image(decorative: cgImage, scale: 1)
                .resizable()
                .interpolation(.high)
                .scaledToFit()
                // Back translucent vibrancy captures with an opaque window surface to prevent bleed-through.
                .background(Color(nsColor: .windowBackgroundColor))
                .clipShape(shape)
                .overlay {
                    if radius > 0 {
                        shape.strokeBorder(Color.white.opacity(0.28), lineWidth: 1)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

struct WindowPreviewView: View {
    @ObservedObject var controller: WindowPreviewController
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    static func usesNativeGlass(reduceTransparency: Bool, visualStyle: IslandVisualStyle) -> Bool {
        guard !reduceTransparency, visualStyle == .transparent else { return false }
        if #available(macOS 26.0, *) { return true }
        return false
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            if controller.showsAppHeader {
                HStack(spacing: 7) {
                    if let icon = controller.appIcon {
                        Image(nsImage: icon)
                            .resizable()
                            .frame(width: 18, height: 18)
                    }
                    Text(controller.appName)
                        .font(.system(size: 12, weight: .semibold))
                        .lineLimit(1)
                }
            }
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: 12) {
                    ForEach(controller.windows) { snapshot in
                        let isHovered = controller.hoveredWindowID == snapshot.id
                        Button {
                            controller.activate(snapshot)
                        } label: {
                            Group {
                                if let image = snapshot.image {
                                    Image(nsImage: image)
                                        .resizable()
                                        .scaledToFit()
                                } else {
                                    Image(systemName: "macwindow")
                                        .font(.system(size: 32))
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .frame(width: 190, height: 114)
                            .background(
                                isHovered ? Color.accentColor.opacity(0.14) : Color.black.opacity(0.1),
                                in: RoundedRectangle(cornerRadius: 7)
                            )
                            .overlay {
                                if isHovered {
                                    RoundedRectangle(cornerRadius: 7)
                                        .strokeBorder(Color.accentColor.opacity(0.85), lineWidth: 2)
                                }
                            }
                            .background {
                                WindowPreviewHoverTracker { hovering in
                                    if hovering {
                                        controller.hoverPreview(snapshot)
                                    } else {
                                        controller.unhoverPreview(windowID: snapshot.id)
                                    }
                                }
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(snapshot.accessibilityTitle(for: controller.appName))
                    }
                }
            }
            .scrollIndicators(.hidden)
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background {
            Self.previewBackground(
                reduceTransparency: reduceTransparency,
                visualStyle: controller.visualStyle
            )
        }
    }

    @ViewBuilder
    static func previewBackground(reduceTransparency: Bool, visualStyle: IslandVisualStyle) -> some View {
        if reduceTransparency {
            RoundedRectangle(cornerRadius: 12)
                .fill(Color(nsColor: .windowBackgroundColor))
        } else if usesNativeGlass(reduceTransparency: reduceTransparency, visualStyle: visualStyle) {
            LiquidGlassPaneBackground(cornerRadius: 12)
        } else {
            RoundedRectangle(cornerRadius: 12)
                .fill(.regularMaterial)
        }
    }
}
