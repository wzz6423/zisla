import AppKit
import SwiftUI

struct MailRefreshScrollView<Content: View>: View {
    let isEnabled: Bool
    let onRefresh: @MainActor () -> Void
    @ViewBuilder var content: () -> Content

    @State private var viewportWidth: CGFloat?

    var body: some View {
        GeometryReader { geometry in
            ScrollView(.vertical) {
                content()
                    .frame(maxWidth: viewportWidth)
                    .frame(maxWidth: .infinity, minHeight: geometry.size.height, alignment: .leading)
                    .background(MailPullToRefresh(isEnabled: isEnabled, onRefresh: onRefresh) {
                        viewportWidth = $0
                    })
            }
            .scrollIndicators(.visible)
            .thinScrollChrome(softensEdges: true)
        }
    }
}

private struct MailPullToRefresh: NSViewRepresentable {
    let isEnabled: Bool
    let onRefresh: @MainActor () -> Void
    let onViewportWidthChange: @MainActor (CGFloat) -> Void

    func makeNSView(context: Context) -> MailPullToRefreshHost {
        MailPullToRefreshHost(isEnabled: isEnabled, onRefresh: onRefresh,
                              onViewportWidthChange: onViewportWidthChange)
    }

    func updateNSView(_ nsView: MailPullToRefreshHost, context: Context) {
        nsView.isEnabled = isEnabled
        nsView.onRefresh = onRefresh
        nsView.onViewportWidthChange = onViewportWidthChange
    }
}

@MainActor
final class MailPullToRefreshHost: NSView {
    var isEnabled: Bool
    var onRefresh: @MainActor () -> Void
    var onViewportWidthChange: @MainActor (CGFloat) -> Void
    private var monitor: Any?
    private var viewportObservation: NSKeyValueObservation?
    private var gesture = MailPullToRefreshGesture()

    init(isEnabled: Bool, onRefresh: @escaping @MainActor () -> Void,
         onViewportWidthChange: @escaping @MainActor (CGFloat) -> Void = { _ in }) {
        self.isEnabled = isEnabled
        self.onRefresh = onRefresh
        self.onViewportWidthChange = onViewportWidthChange
        super.init(frame: .zero)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        viewportObservation = nil
        stopMonitoring()
        guard window != nil else { return }
        if let scrollView = enclosingScrollView, let document = scrollView.documentView {
            // Legacy scrollbars consume width after SwiftUI has proposed the row width.
            viewportObservation = scrollView.contentView.observe(\.frame, options: [.initial]) { [weak self, weak document] clip, _ in
                MainActor.assumeIsolated {
                    if let document {
                        document.setFrameSize(NSSize(width: clip.bounds.width, height: document.frame.height))
                    }
                    // Update SwiftUI's row proposal after AppKit finishes changing the scrollbar gutter.
                    DispatchQueue.main.async { [weak self] in
                        guard let self, let viewport = self.enclosingScrollView?.contentView else { return }
                        self.onViewportWidthChange(viewport.bounds.width)
                    }
                }
            }
        }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
            MainActor.assumeIsolated { self?.handle(event) }
            return event
        }
    }

    private func stopMonitoring() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        gesture = MailPullToRefreshGesture()
    }

    func handle(_ event: NSEvent) {
        guard isEnabled, let window, event.window === window,
              let scrollView = enclosingScrollView,
              scrollView.bounds.contains(scrollView.convert(event.locationInWindow, from: nil)) else { return }
        if gesture.consume(
            deltaY: event.scrollingDeltaY,
            phase: event.phase,
            momentumPhase: event.momentumPhase,
            isAtTop: scrollView.contentView.bounds.minY <= 0
        ) {
            onRefresh()
        }
    }
}

struct MailPullToRefreshGesture {
    private var distance: CGFloat = 0
    private var hasTriggered = false

    mutating func consume(deltaY: CGFloat, phase: NSEvent.Phase, momentumPhase: NSEvent.Phase, isAtTop: Bool) -> Bool {
        if phase == .began { self = Self() }
        if phase == .ended || phase == .cancelled {
            self = Self()
            return false
        }
        guard momentumPhase.isEmpty else { return false }
        guard isAtTop, deltaY > 0 else {
            distance = 0
            return false
        }
        guard !hasTriggered else { return false }
        distance += deltaY
        guard distance >= 60 else { return false }
        if phase.isEmpty {
            distance = 0
        } else {
            hasTriggered = true
        }
        return true
    }
}
