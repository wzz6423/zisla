import AppKit
import CoreGraphics
import ScreenCaptureKit
import ZislaCore
import ZislaKit

struct MenuBarOverflowDisplay {
    let id: CGDirectDisplayID
    let frame: CGRect
    let scale: CGFloat
    let scope: MenuBarOverflowInventoryScope

    @MainActor
    init?(screen: NSScreen, excluding statusItem: CGRect?) {
        guard let snapshot = ScreenSnapshot(screen: screen) else { return nil }
        id = snapshot.displayID
        let quartzFrame = CGDisplayBounds(snapshot.displayID)
        frame = quartzFrame
        scale = max(1, screen.backingScaleFactor)
        func toQuartz(_ source: CGRect) -> CGRect {
            CGRect(x: quartzFrame.minX + source.minX - snapshot.frame.minX,
                   y: quartzFrame.minY + snapshot.frame.maxY - source.maxY,
                   width: source.width, height: source.height)
        }
        let height = max(snapshot.safeAreaInsets.top, snapshot.menuBarHeightFallback)
        let bar = CGRect(origin: quartzFrame.origin, size: CGSize(width: quartzFrame.width, height: height))
        let areas = [snapshot.auxiliaryTopLeftArea, snapshot.auxiliaryTopRightArea].compactMap { $0.map(toQuartz) }
        scope = MenuBarOverflowInventoryScope(
            menuBarFrame: bar,
            visibleRegions: areas.isEmpty ? [bar] : areas,
            excludedStatusItems: statusItem.map { [toQuartz($0)] } ?? []
        )
    }
}

struct MenuBarOverflowWindow: Equatable {
    let id: CGWindowID
    let pid: pid_t
    let layer: Int32
    let frame: CGRect

    static func onScreen() -> [Self] {
        let descriptions = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
            as? [[String: Any]] ?? []
        return descriptions.compactMap { entry in
            guard let windowID = entry[kCGWindowNumber as String] as? NSNumber,
                  let pid = entry[kCGWindowOwnerPID as String] as? NSNumber,
                  let layer = entry[kCGWindowLayer as String] as? NSNumber,
                  let bounds = entry[kCGWindowBounds as String] as? NSDictionary,
                  let frame = CGRect(dictionaryRepresentation: bounds as CFDictionary)
            else { return nil }
            return Self(id: windowID.uint32Value, pid: pid.int32Value, layer: layer.int32Value, frame: frame)
        }
    }
}

struct MenuBarOverflowCapturePlan: Equatable {
    enum Source: Equatable {
        case itemWindow(MenuBarOverflowWindow)
        case screenMenu(MenuBarOverflowWindow)
    }

    let source: Source
    let bounds: CGRect

    static func make(
        for item: MenuBarOverflowItem, scope: MenuBarOverflowInventoryScope, windows: [MenuBarOverflowWindow]
    ) -> Self? {
        guard let bounds = item.bounds, scope.contains(bounds), bounds.width <= 480 else { return nil }
        let statusLayer = CGWindowLevelForKey(.statusWindow)
        let statusWindows = windows.filter {
            $0.layer == statusLayer && $0.pid == item.pid
                && $0.frame.height <= scope.menuBarFrame.height + 4
                && MenuBarOverflowInventoryScope.matches($0.frame, bounds)
        }
        if statusWindows.count == 1, let window = statusWindows.first {
            return Self(source: .itemWindow(window), bounds: bounds)
        }
        guard statusWindows.isEmpty, item.hasSystemSlot,
              !windows.contains(where: {
                  $0.layer == statusLayer && $0.pid != item.pid && $0.frame.intersects(bounds)
              })
        else {
            return nil
        }
        let menuLayer = CGWindowLevelForKey(.mainMenuWindow)
        guard let menu = windows.first(where: {
            $0.layer == menuLayer && $0.frame.contains(bounds)
                && abs($0.frame.minY - scope.menuBarFrame.minY) <= 1
                && $0.frame.height <= scope.menuBarFrame.height + 4
        }) else { return nil }
        return Self(source: .screenMenu(menu), bounds: bounds)
    }
}

struct MenuBarOverflowPreview {
    let image: CGImage
    let width: CGFloat
    let height: CGFloat
}

enum MenuBarOverflowPreviewCapture {
    @MainActor
    static func capture(
        _ items: [MenuBarOverflowItem], display: MenuBarOverflowDisplay,
        inventory: MenuBarOverflowInventory<AXUIElement>
    ) async -> [MenuBarOverflowItemID: MenuBarOverflowPreview] {
        guard !items.isEmpty, CGPreflightScreenCaptureAccess(),
              let content = try? await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        else { return [:] }
        let windows = MenuBarOverflowWindow.onScreen()
        var previews: [MenuBarOverflowItemID: MenuBarOverflowPreview] = [:]
        for item in items {
            guard !Task.isCancelled, CGPreflightScreenCaptureAccess() else { return [:] }
            guard let plan = MenuBarOverflowCapturePlan.make(for: item, scope: display.scope, windows: windows),
                  await inventory.stillOccupiesMenuSlot(item),
                  let preview = await capture(plan, display: display, content: content),
                  await inventory.stillOccupiesMenuSlot(item),
                  MenuBarOverflowCapturePlan.make(
                      for: item, scope: display.scope, windows: MenuBarOverflowWindow.onScreen()
                  ) == plan
            else { continue }
            previews[item.id] = preview
        }
        return !Task.isCancelled && CGPreflightScreenCaptureAccess() ? previews : [:]
    }

    @MainActor
    private static func capture(
        _ plan: MenuBarOverflowCapturePlan, display: MenuBarOverflowDisplay, content: SCShareableContent
    ) async -> MenuBarOverflowPreview? {
        guard !Task.isCancelled, CGPreflightScreenCaptureAccess() else { return nil }
        let filter: SCContentFilter
        let configuration = SCStreamConfiguration()
        if case let .itemWindow(window) = plan.source,
           let itemWindow = content.windows.first(where: { $0.windowID == window.id }),
           itemWindow.owningApplication?.processID == window.pid {
            filter = SCContentFilter(desktopIndependentWindow: itemWindow)
            configuration.ignoreShadowsSingleWindow = true
            configuration.shouldBeOpaque = false
        } else {
            guard let scDisplay = content.displays.first(where: { $0.displayID == display.id }) else { return nil }
            filter = SCContentFilter(display: scDisplay, excludingWindows: [])
            if #available(macOS 14.2, *) { filter.includeMenuBar = true }
            configuration.sourceRect = plan.bounds.offsetBy(dx: -display.frame.minX, dy: -display.frame.minY)
        }
        configuration.showsCursor = false
        configuration.width = max(1, Int((plan.bounds.width * display.scale).rounded()))
        configuration.height = max(1, Int((plan.bounds.height * display.scale).rounded()))
        guard let image = try? await SCScreenshotManager.captureImage(contentFilter: filter, configuration: configuration)
        else { return nil }
        return MenuBarOverflowPreview(image: image, width: plan.bounds.width, height: plan.bounds.height)
    }
}
