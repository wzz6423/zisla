import AppKit
import SwiftUI
import Testing
import ZislaCore
import ZislaKit

@testable import Zisla

@MainActor
@Suite(.serialized)
struct CollapsedMessageNoticeTests {
    @Test(arguments: [IslandEdge.top, .right])
    func dismissingAMessageInTheCollapsedIslandRemovesBothQueueEntries(edge: IslandEdge) async throws {
        let releaseAccessibility = EnhancedAccessibilityTestScope.acquire()
        defer { releaseAccessibility() }
        let queue = SideNoticeQueue()
        defer { queue.removeAll() }
        let message = MessageNotification(appName: "Messages", sender: "Jing", content: "The build is ready")
        let pair = message.makeNotices()
        queue.enqueue(pair.left, expiresAfter: nil)
        queue.enqueue(pair.right, expiresAfter: nil)
        let presentation = try #require(SideNoticeLayoutEngine.transientCompactPresentation(for: queue.left + queue.right))
        let length = presentation.length(thickness: 32, edge: edge)
        let size = edge.isVertical ? CGSize(width: 32, height: length) : CGSize(width: length, height: 32)
        let host = NSHostingView(rootView: CompactPillStatusContent(
            presentation: presentation, text: presentation.text, edge: edge, visualizationStyle: .waveform,
            item: nil, date: .distantPast, queue: queue
        ))
        host.sizingOptions = []
        let window = NSWindow(contentRect: CGRect(origin: .zero, size: size),
                              styleMask: .borderless, backing: .buffered, defer: false)
        window.contentView = host
        window.isReleasedWhenClosed = false
        defer { window.close() }
        for _ in 0..<3 {
            host.layoutSubtreeIfNeeded()
            await withCheckedContinuation { continuation in DispatchQueue.main.async { continuation.resume() } }
        }

        let dismiss = try #require(accessibleDescendant(in: host, identifier: "notice.dismiss"))
        let selector = NSSelectorFromString("accessibilityPerformPress")
        try #require(dismiss.responds(to: selector))
        _ = dismiss.perform(selector)
        await withCheckedContinuation { continuation in DispatchQueue.main.async { continuation.resume() } }
        #expect(queue.left.isEmpty && queue.right.isEmpty)
        #expect(!window.isVisible)
    }

    private func accessibleDescendant(in root: NSObject, identifier: String) -> NSObject? {
        var visited = Set<ObjectIdentifier>()
        func find(_ element: NSObject) -> NSObject? {
            guard visited.insert(ObjectIdentifier(element)).inserted else { return nil }
            if element.responds(to: NSSelectorFromString("accessibilityIdentifier")),
               element.value(forKey: "accessibilityIdentifier") as? String == identifier {
                return element
            }
            guard element.responds(to: NSSelectorFromString("accessibilityChildren")) else { return nil }
            let children = element.value(forKey: "accessibilityChildren") as? [NSObject] ?? []
            for child in children {
                if let match = find(child) { return match }
            }
            return nil
        }
        return find(root)
    }
}
