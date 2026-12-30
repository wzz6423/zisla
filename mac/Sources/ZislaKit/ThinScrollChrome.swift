import AppKit
import CoreImage.CIFilterBuiltins
import SwiftUI

/// Narrows the native scroller behind SwiftUI's `ScrollView`.
public extension View {
    func thinScrollChrome(
        visibleWhenScrollable: Bool = true,
        scrollerStyle: NSScroller.Style = .legacy,
        autohidesScrollers: Bool = true,
        softensEdges: Bool = false
    ) -> some View {
        background(ThinScrollChromeConfigurator(
            visibleWhenScrollable: visibleWhenScrollable,
            scrollerStyle: scrollerStyle,
            autohidesScrollers: autohidesScrollers,
            softensEdges: softensEdges
        ))
    }
}

private struct ThinScrollChromeConfigurator: NSViewRepresentable {
    let visibleWhenScrollable: Bool
    let scrollerStyle: NSScroller.Style
    let autohidesScrollers: Bool
    let softensEdges: Bool

    func makeNSView(context: Context) -> ThinScrollChromeHost {
        ThinScrollChromeHost(visibleWhenScrollable: visibleWhenScrollable, scrollerStyle: scrollerStyle,
                             autohidesScrollers: autohidesScrollers, softensEdges: softensEdges)
    }

    func updateNSView(_ nsView: ThinScrollChromeHost, context: Context) {
        nsView.updateConfiguration(
            visibleWhenScrollable: visibleWhenScrollable,
            scrollerStyle: scrollerStyle,
            autohidesScrollers: autohidesScrollers,
            softensEdges: softensEdges
        )
    }
}

@MainActor
final class ThinScrollChromeHost: NSView {
    private weak var configuredScrollView: NSScrollView?
    private weak var observedWindow: NSWindow?
    private weak var observedScrollViewForNotifications: NSScrollView?
    private var styleObservation: NSKeyValueObservation?
    private var scrollViewObservations: [NSKeyValueObservation] = []
    private var scrollerObservations: [NSKeyValueObservation] = []
    private var pendingApply = false
    private var isApplying = false
    private var visibleWhenScrollable: Bool
    private var scrollerStyle: NSScroller.Style
    private var autohidesScrollers: Bool
    private var softensEdges: Bool

    private static func isHostingContainer(_ view: NSView) -> Bool {
        String(describing: type(of: view)).contains("Hosting")
    }

    init(visibleWhenScrollable: Bool, scrollerStyle: NSScroller.Style = .legacy, autohidesScrollers: Bool = true,
         softensEdges: Bool = false) {
        self.visibleWhenScrollable = visibleWhenScrollable
        self.scrollerStyle = scrollerStyle
        self.autohidesScrollers = autohidesScrollers
        self.softensEdges = softensEdges
        super.init(frame: .zero)
        isHidden = true
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(preferredScrollerStyleDidChange),
            name: NSScroller.preferredScrollerStyleDidChangeNotification,
            object: nil
        )
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        invalidateCachedScrollView()
        applyImmediatelyAndScheduleFollowUp()
    }

    override func viewDidMoveToSuperview() {
        super.viewDidMoveToSuperview()
        invalidateCachedScrollView()
        applyImmediatelyAndScheduleFollowUp()
    }

    override func layout() {
        super.layout()
        applyImmediatelyAndScheduleFollowUp()
    }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        if configuredScrollView == nil || (configuredScrollView.map { !isMatchingScrollView($0) } ?? false) {
            applyImmediatelyAndScheduleFollowUp()
        }
    }

    override func setFrameOrigin(_ newOrigin: NSPoint) {
        super.setFrameOrigin(newOrigin)
        if configuredScrollView == nil || (configuredScrollView.map { !isMatchingScrollView($0) } ?? false) {
            applyImmediatelyAndScheduleFollowUp()
        }
    }

    @objc private func preferredScrollerStyleDidChange(_ notification: Notification) {
        invalidateCachedScrollView()
        scheduleApply()
    }

    @objc private func windowDidUpdate(_ notification: Notification) {
        applyIfNeeded()
    }

    @objc private func observedScrollGeometryDidChange(_ notification: Notification) {
        guard let scrollView = configuredScrollView else { return }
        if !isThinScroller(scrollView.verticalScroller)
            || !isThinScroller(scrollView.horizontalScroller)
            || !matchesScrollerConfiguration(on: scrollView) {
            scheduleApply()
        }
    }

    private func updateWindowUpdateObservation() {
        let shouldObserve = configuredScrollView == nil ? window : nil
        guard observedWindow !== shouldObserve else { return }
        let center = NotificationCenter.default
        if let observedWindow {
            center.removeObserver(self, name: NSWindow.didUpdateNotification, object: observedWindow)
        }
        observedWindow = shouldObserve
        if let shouldObserve {
            center.addObserver(
                self,
                selector: #selector(windowDidUpdate),
                name: NSWindow.didUpdateNotification,
                object: shouldObserve
            )
        }
    }

    private func updateScrollGeometryObservation(for scrollView: NSScrollView) {
        guard observedScrollViewForNotifications !== scrollView else { return }
        let center = NotificationCenter.default
        if let previous = observedScrollViewForNotifications {
            center.removeObserver(self, name: NSView.frameDidChangeNotification, object: previous)
            center.removeObserver(self, name: NSView.frameDidChangeNotification, object: previous.contentView)
            center.removeObserver(self, name: NSView.boundsDidChangeNotification, object: previous.contentView)
        }
        observedScrollViewForNotifications = scrollView
        scrollView.postsFrameChangedNotifications = true
        scrollView.contentView.postsFrameChangedNotifications = true
        scrollView.contentView.postsBoundsChangedNotifications = true
        center.addObserver(self, selector: #selector(observedScrollGeometryDidChange), name: NSView.frameDidChangeNotification, object: scrollView)
        center.addObserver(self, selector: #selector(observedScrollGeometryDidChange), name: NSView.frameDidChangeNotification, object: scrollView.contentView)
        center.addObserver(self, selector: #selector(observedScrollGeometryDidChange), name: NSView.boundsDidChangeNotification, object: scrollView.contentView)
    }

    private func invalidateCachedScrollView() {
        let center = NotificationCenter.default
        if let previous = observedScrollViewForNotifications {
            center.removeObserver(self, name: NSView.frameDidChangeNotification, object: previous)
            center.removeObserver(self, name: NSView.frameDidChangeNotification, object: previous.contentView)
            center.removeObserver(self, name: NSView.boundsDidChangeNotification, object: previous.contentView)
        }
        observedScrollViewForNotifications = nil
        configuredScrollView = nil
        styleObservation = nil
        scrollViewObservations.removeAll()
        scrollerObservations.removeAll()
        updateWindowUpdateObservation()
    }

    func updateConfiguration(
        visibleWhenScrollable: Bool,
        scrollerStyle: NSScroller.Style,
        autohidesScrollers: Bool,
        softensEdges: Bool
    ) {
        self.visibleWhenScrollable = visibleWhenScrollable
        self.scrollerStyle = scrollerStyle
        self.autohidesScrollers = autohidesScrollers
        self.softensEdges = softensEdges
        applyImmediatelyAndScheduleFollowUp()
    }

    private func applyImmediatelyAndScheduleFollowUp() {
        applyIfNeeded()
        scheduleApply()
    }

    func scheduleApply() {
        guard !pendingApply else { return }
        pendingApply = true
        DispatchQueue.main.async { [weak self] in
            self?.pendingApply = false
            self?.applyIfNeeded()
        }
    }

    func applyIfNeeded() {
        guard !isApplying else { return }
        isApplying = true
        defer { isApplying = false }
        if let scrollView = configuredScrollView, scrollView.window != nil,
           isMatchingScrollView(scrollView),
           isThinScroller(scrollView.verticalScroller),
           isThinScroller(scrollView.horizontalScroller),
           hasMatchingEdgeBlur(on: scrollView),
           matchesScrollerConfiguration(on: scrollView) {
            return
        }
        if let scrollView = configuredScrollView, !isMatchingScrollView(scrollView) {
            invalidateCachedScrollView()
        }
        guard let scrollView = nearestScrollView() else {
            updateWindowUpdateObservation()
            return
        }
        if configuredScrollView === scrollView,
           isThinScroller(scrollView.verticalScroller),
           isThinScroller(scrollView.horizontalScroller),
           hasMatchingEdgeBlur(on: scrollView),
           matchesScrollerConfiguration(on: scrollView) {
            return
        }
        ThinScrollChrome.apply(
            to: scrollView,
            visibleWhenScrollable: visibleWhenScrollable,
            scrollerStyle: scrollerStyle,
            autohidesScrollers: autohidesScrollers,
            softensEdges: softensEdges
        )
        styleObservation = scrollView.observe(\.scrollerStyle) { [weak self] _, _ in
            MainActor.assumeIsolated { self?.scheduleApply() }
        }
        scrollViewObservations = [
            scrollView.observe(\.verticalScroller) { [weak self] _, _ in
                MainActor.assumeIsolated { self?.scheduleApply() }
            },
            scrollView.observe(\.horizontalScroller) { [weak self] _, _ in
                MainActor.assumeIsolated { self?.scheduleApply() }
            },
            scrollView.observe(\.hasVerticalScroller) { [weak self] _, _ in
                MainActor.assumeIsolated { self?.scheduleApply() }
            },
            scrollView.observe(\.autohidesScrollers) { [weak self] _, _ in
                MainActor.assumeIsolated { self?.scheduleApply() }
            },
        ]
        scrollerObservations = [\NSScrollView.verticalScroller?.controlSize, \.horizontalScroller?.controlSize].map { keyPath in
            scrollView.observe(keyPath) { [weak self] _, _ in
                MainActor.assumeIsolated { self?.scheduleApply() }
            }
        }
        configuredScrollView = scrollView
        updateScrollGeometryObservation(for: scrollView)
        updateWindowUpdateObservation()
    }

    private func matchesScrollerConfiguration(on scrollView: NSScrollView) -> Bool {
        if visibleWhenScrollable {
            return scrollView.scrollerStyle == scrollerStyle
                && scrollView.autohidesScrollers == autohidesScrollers
                && scrollView.hasVerticalScroller
        }
        return scrollerStyle != .overlay || scrollView.scrollerStyle == .overlay
    }

    private func isThinScroller(_ scroller: NSScroller?) -> Bool {
        guard let scroller else { return true }
        return scroller is ThinScroller && scroller.controlSize == .mini
    }

    private func hasMatchingEdgeBlur(on scrollView: NSScrollView) -> Bool {
        scrollView.subviews.contains { $0 is ScrollEdgeBlur } == softensEdges
    }

    private func isMatchingScrollView(_ scrollView: NSScrollView) -> Bool {
        if isDescendant(of: scrollView) {
            if bounds.width > 0, bounds.height > 0 {
                return nearestScrollView() === scrollView
            }
            return true
        }
        if bounds.isEmpty, scrollView.superview === superview,
           let superview, !Self.isHostingContainer(superview) {
            return true
        }
        guard bounds.width > 0, bounds.height > 0 else { return false }
        let frame = convert(scrollView.bounds, from: scrollView)
        let overlap = bounds.intersection(frame)
        return overlap.width > 0 && overlap.height > 0
    }

    private func nearestScrollView() -> NSScrollView? {
        // SwiftUI often attaches the background to a sibling of the ScrollView wrapper; walk up then scan downward.
        // Require non-zero overlap for sibling scans so split layouts never lock onto an unrelated ScrollView.
        var node: NSView? = superview
        while let view = node {
            if let scrollView = view as? NSScrollView { return scrollView }
            if bounds.width > 0, bounds.height > 0,
               let found = firstDescendant(ofType: NSScrollView.self, in: view) {
                return found
            }
            if bounds.isEmpty, view === superview, !Self.isHostingContainer(view),
               let direct = view.subviews.first(where: { $0 is NSScrollView }) as? NSScrollView {
                return direct
            }
            if bounds.isEmpty, Self.isHostingContainer(view) {
                return nil
            }
            node = view.superview
        }
        return nil
    }

    private func firstDescendant<T: NSView>(ofType type: T.Type, in root: NSView) -> T? {
        var queue = ArraySlice(root.subviews)
        var nearest: T?
        var largestOverlap: CGFloat = 0
        while let view = queue.popFirst() {
            if let match = view as? T {
                let frame = convert(match.bounds, from: match)
                let overlap = bounds.intersection(frame)
                let area = overlap.width * overlap.height
                if overlap.width > 0, overlap.height > 0, area > largestOverlap {
                    nearest = match
                    largestOverlap = area
                }
            } else {
                queue.append(contentsOf: view.subviews)
            }
        }
        return nearest
    }
}

@MainActor
public enum ThinScrollChrome {
    /// Noticeably narrower than the system default width.
    nonisolated static let width: CGFloat = 3

    public nonisolated static let webStyle = """
    ::-webkit-scrollbar { width: 3px; }
    ::-webkit-scrollbar-thumb { background: rgba(128,128,128,0.65); border-radius: 1.5px; }
    """

    // WebKit owns its scrolling surface; decorate it without replacing the editable document or its selection.
    public nonisolated static let webEdgeBlurScript = #"""
    (() => {
      if (document.getElementById('zisla-scroll-edge-blur')) return;
      const host = document.createElement('span');
      host.id = 'zisla-scroll-edge-blur';
      host.setAttribute('aria-hidden', 'true');
      host.setAttribute('inert', '');
      // A box after the editor makes WebKit append a newline to selected block text.
      host.style.cssText = 'all:initial!important;display:contents!important;pointer-events:none!important;';
      const shadow = host.attachShadow({ mode: 'open' });
      const style = document.createElement('style');
      style.textContent = `
        .edge { position:fixed; z-index:2147483647; left:0; right:3px; height:min(48px, 50vh); }
        .top { top:0; }
        .bottom { bottom:0; transform:rotate(180deg); }
        i { position:absolute; inset:0; }
        i:nth-child(1) { backdrop-filter:blur(2px); -webkit-backdrop-filter:blur(2px); mask-image:linear-gradient(#000, transparent); }
        i:nth-child(2) { backdrop-filter:blur(4px); -webkit-backdrop-filter:blur(4px); mask-image:linear-gradient(#000, transparent 72%); }
        i:nth-child(3) { backdrop-filter:blur(6px); -webkit-backdrop-filter:blur(6px); mask-image:linear-gradient(#000, transparent 44%); }
      `;
      shadow.append(style);
      const edge = name => {
        const element = document.createElement('span');
        element.className = `edge ${name}`;
        element.hidden = true;
        for (let index = 0; index < 3; index += 1) element.append(document.createElement('i'));
        shadow.append(element);
        return element;
      };
      const top = edge('top');
      const bottom = edge('bottom');
      document.documentElement.append(host);
      const update = () => {
        const root = document.scrollingElement;
        if (!root) return;
        const hasContentAbove = root.scrollTop > 0.5;
        const hasContentBelow = root.scrollTop + root.clientHeight < root.scrollHeight - 0.5;
        top.hidden = !hasContentAbove;
        bottom.hidden = !hasContentBelow;
        const depth = Math.min(48, root.clientHeight / 2);
        const topStops = hasContentAbove ? `transparent 0px, black ${depth}px` : 'black 0px';
        const bottomStops = hasContentBelow ? 'transparent 100%' : 'black 100%';
        root.style.webkitMaskImage = `linear-gradient(to bottom, ${topStops}, black calc(100% - ${depth}px), ${bottomStops})`;
        root.style.webkitMaskSize = `100% ${root.clientHeight}px`;
        root.style.webkitMaskPosition = `0 ${root.scrollTop}px`;
        root.style.webkitMaskRepeat = 'no-repeat';
      };
      window.addEventListener('scroll', update, { passive: true });
      window.addEventListener('resize', update, { passive: true });
      const observer = new ResizeObserver(update);
      observer.observe(document.documentElement, { box: 'border-box' });
      if (document.body) observer.observe(document.body, { box: 'border-box' });
      update();
    })();
    """#

    public static func apply(
        to scrollView: NSScrollView,
        visibleWhenScrollable: Bool = true,
        scrollerStyle: NSScroller.Style = .legacy,
        autohidesScrollers: Bool = true,
        softensEdges: Bool = false
    ) {
        let previousStyle = scrollView.scrollerStyle
        if visibleWhenScrollable {
            scrollView.scrollerStyle = scrollerStyle
            scrollView.autohidesScrollers = autohidesScrollers
            scrollView.hasVerticalScroller = true
        } else if scrollerStyle == .overlay {
            scrollView.scrollerStyle = .overlay
        }
        let styleChanged = scrollView.scrollerStyle != previousStyle
        scrollView.scrollerKnobStyle = .default

        var replacedScroller = false
        if visibleWhenScrollable && scrollView.verticalScroller == nil {
            let scroller = ThinScroller()
            scroller.controlSize = .mini
            scrollView.verticalScroller = scroller
            replacedScroller = true
        }
        for keyPath in [\NSScrollView.verticalScroller, \.horizontalScroller] {
            guard let current = scrollView[keyPath: keyPath] else { continue }
            if current is ThinScroller {
                current.controlSize = .mini
            } else {
                let scroller = ThinScroller()
                scroller.controlSize = .mini
                scrollView[keyPath: keyPath] = scroller
                replacedScroller = true
            }
        }
        if replacedScroller || styleChanged {
            scrollView.tile()
            scrollView.reflectScrolledClipView(scrollView.contentView)
            scrollView.verticalScroller?.needsDisplay = true
            scrollView.horizontalScroller?.needsDisplay = true
        }
        if softensEdges {
            ScrollEdgeBlur.install(on: scrollView)
        } else {
            ScrollEdgeBlur.remove(from: scrollView)
        }
    }
}

struct ScrollEdgeBlurGeometry: Equatable {
    let viewSize: CGSize
    let contentRect: CGRect
    let scrollerColumn: CGRect?
    let top: Bool
    let bottom: Bool

    func makeFadeMask(isFlipped: Bool) -> CALayer {
        let mask = CALayer()
        mask.frame = CGRect(origin: .zero, size: viewSize)
        var frame = contentRect
        if !isFlipped { frame.origin.y = viewSize.height - frame.maxY }
        let gradient = CAGradientLayer()
        gradient.frame = frame
        gradient.colors = [top ? NSColor.clear.cgColor : NSColor.black.cgColor, NSColor.black.cgColor,
                           NSColor.black.cgColor, bottom ? NSColor.clear.cgColor : NSColor.black.cgColor]
        let depth = min(48, contentRect.height / 2) / contentRect.height
        gradient.locations = [0, NSNumber(value: depth), NSNumber(value: 1 - depth), 1]
        gradient.startPoint = CGPoint(x: 0, y: isFlipped ? 0 : 1)
        gradient.endPoint = CGPoint(x: 0, y: isFlipped ? 1 : 0)
        mask.addSublayer(gradient)
        let outside = CAShapeLayer()
        outside.frame = mask.bounds
        let path = CGMutablePath()
        path.addRect(mask.bounds)
        path.addRect(frame)
        outside.path = path
        outside.fillRule = .evenOdd
        mask.addSublayer(outside)
        if let scrollerColumn {
            let column = CALayer()
            column.frame = CGRect(x: scrollerColumn.minX, y: frame.minY,
                                  width: scrollerColumn.width, height: frame.height)
            column.backgroundColor = NSColor.black.cgColor
            mask.addSublayer(column)
        }
        return mask
    }

    func makeFilters() -> [CIFilter] {
        // AppKit serializes built-in filters to the render server; custom CIFilter outputImage overrides are not executed there.
        let extent = CGRect(origin: .zero, size: viewSize)
        let edgeHeight = min(48, contentRect.height / 2)
        // AppKit content-filter masks use physical top-down viewport coordinates.
        let top = CIFilter.linearGradient()
        top.point0 = CGPoint(x: 0, y: contentRect.minY + edgeHeight)
        top.point1 = CGPoint(x: 0, y: contentRect.minY)
        top.color0 = .black
        top.color1 = self.top ? .white : .black
        let bottom = CIFilter.linearGradient()
        bottom.point0 = CGPoint(x: 0, y: contentRect.maxY - edgeHeight)
        bottom.point1 = CGPoint(x: 0, y: contentRect.maxY)
        bottom.color0 = .black
        bottom.color1 = self.bottom ? .white : .black
        let edges = CIFilter.maximumCompositing()
        edges.inputImage = top.outputImage
        edges.backgroundImage = bottom.outputImage
        var mask = edges.outputImage!.cropped(to: contentRect)
            .composited(over: CIImage(color: .black)).cropped(to: extent)
        if let scrollerColumn {
            mask = CIImage(color: .black).cropped(to: scrollerColumn).composited(over: mask)
        }
        // Fade alone preserves the original Retina text and line sampling in the viewport center.
        let fade = CIFilter.blendWithMask()
        fade.backgroundImage = CIImage(color: .clear).cropped(to: extent)
        fade.maskImage = mask.applyingFilter("CIColorInvert")
        return [fade]
    }

    func makeBlurLayers(isFlipped: Bool) -> [CALayer] {
        // A whole-viewport variable blur resamples even its zero-mask center; restrict backdrop sampling to the edges.
        let depth = min(48, contentRect.height / 2)
        return [(top, true), (bottom, false)].compactMap { enabled, top in
            guard enabled else { return nil }
            var frame = CGRect(x: contentRect.minX, y: top ? contentRect.minY : contentRect.maxY - depth,
                               width: contentRect.width, height: depth)
            if !isFlipped { frame.origin.y = viewSize.height - frame.maxY }
            let layer = CALayer()
            layer.frame = frame
            let blur = CIFilter.gaussianBlur()
            blur.radius = 8
            layer.backgroundFilters = [blur]
            let mask = CAGradientLayer()
            mask.frame = layer.bounds
            mask.colors = [NSColor.black.cgColor, NSColor.clear.cgColor]
            mask.startPoint = CGPoint(x: 0, y: top == isFlipped ? 0 : 1)
            mask.endPoint = CGPoint(x: 0, y: top == isFlipped ? 1 : 0)
            if let scrollerColumn {
                let cutout = CAShapeLayer()
                cutout.frame = mask.bounds
                let path = CGMutablePath()
                path.addRect(mask.bounds)
                path.addRect(CGRect(x: scrollerColumn.minX - frame.minX, y: 0,
                                    width: scrollerColumn.width, height: frame.height))
                cutout.path = path
                cutout.fillRule = .evenOdd
                mask.mask = cutout
            }
            layer.mask = mask
            return layer
        }
    }
}

@MainActor
final class ScrollEdgeBlur: NSView {
    private(set) var geometry: ScrollEdgeBlurGeometry?
    private var filters: [CIFilter] = []
    private var fadeMask: CALayer?
    private var fadeGradient: CAGradientLayer?
    private weak var maskedLayer: CALayer?
    private var blurLayers: [CALayer] = []
    private var topBlurLayer: CALayer?
    private var bottomBlurLayer: CALayer?
    private weak var scrollView: NSScrollView?
    private var documentObservation: NSKeyValueObservation?

    static func install(on scrollView: NSScrollView) {
        if let installed = scrollView.subviews.first(where: { $0 is ScrollEdgeBlur }) as? ScrollEdgeBlur {
            installed.update()
        } else {
            scrollView.addSubview(ScrollEdgeBlur(scrollView: scrollView))
        }
    }

    static func remove(from scrollView: NSScrollView) {
        for subview in scrollView.subviews where subview is ScrollEdgeBlur {
            subview.removeFromSuperview()
        }
    }

    private init(scrollView: NSScrollView) {
        self.scrollView = scrollView
        super.init(frame: .zero)
        isHidden = true
        documentObservation = scrollView.contentView.observe(\.documentView) { [weak self] _, _ in
            MainActor.assumeIsolated { self?.observeDocument() }
        }
        observeDocument()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidMoveToSuperview() {
        super.viewDidMoveToSuperview()
        if superview == nil {
            removeFilter()
            NotificationCenter.default.removeObserver(self)
            documentObservation = nil
        }
    }

    private func observeDocument() {
        let center = NotificationCenter.default
        center.removeObserver(self)
        guard let scrollView else { return }
        // NSView's native scrolling and sizing methods post notifications rather than KVO changes.
        let clip = scrollView.contentView
        clip.postsBoundsChangedNotifications = true
        clip.postsFrameChangedNotifications = true
        center.addObserver(self, selector: #selector(geometryDidChange), name: NSView.boundsDidChangeNotification, object: clip)
        center.addObserver(self, selector: #selector(geometryDidChange), name: NSView.frameDidChangeNotification, object: clip)
        if let document = scrollView.documentView {
            document.postsFrameChangedNotifications = true
            center.addObserver(self, selector: #selector(geometryDidChange), name: NSView.frameDidChangeNotification, object: document)
        }
        update()
    }

    @objc private func geometryDidChange(_ notification: Notification) {
        update()
    }

    private func removeFilter() {
        scrollView?.contentFilters.removeAll { filter in filters.contains { $0 === filter } }
        filters = []
        if let fadeMask, maskedLayer?.mask === fadeMask { maskedLayer?.mask = nil }
        fadeMask = nil
        fadeGradient = nil
        maskedLayer = nil
        blurLayers.forEach { $0.removeFromSuperlayer() }
        blurLayers = []
        topBlurLayer = nil
        bottomBlurLayer = nil
        geometry = nil
    }

    func update() {
        guard let scrollView, let document = scrollView.documentView,
              scrollView.bounds.width > 0, scrollView.contentView.bounds.height > 0 else {
            removeFilter()
            return
        }
        let visible = scrollView.documentVisibleRect
        let hiddenBefore = visible.minY > document.bounds.minY + 0.5
        let hiddenAfter = visible.maxY < document.bounds.maxY - 0.5
        let hiddenTop = document.isFlipped ? hiddenBefore : hiddenAfter
        let hiddenBottom = document.isFlipped ? hiddenAfter : hiddenBefore
        guard hiddenTop || hiddenBottom else {
            removeFilter()
            return
        }
        var contentRect = scrollView.convert(scrollView.contentView.bounds, from: scrollView.contentView)
        contentRect.origin.x -= scrollView.bounds.minX
        contentRect.origin.y = scrollView.isFlipped
            ? contentRect.minY - scrollView.bounds.minY
            : scrollView.bounds.maxY - contentRect.maxY
        var scrollerColumn: CGRect?
        if let scroller = scrollView.verticalScroller as? ThinScroller {
            let knob = scrollView.convert(scroller.thinKnobRect, from: scroller)
            // Only the painted knob needs protection; excluding its full native frame leaves cards with a hard edge.
            let overlap = contentRect.intersection(CGRect(x: knob.minX - scrollView.bounds.minX, y: contentRect.minY,
                                                          width: knob.width, height: contentRect.height))
            if !overlap.isEmpty { scrollerColumn = overlap }
        }
        let geometry = ScrollEdgeBlurGeometry(
            viewSize: scrollView.bounds.size, contentRect: contentRect, scrollerColumn: scrollerColumn,
            top: hiddenTop, bottom: hiddenBottom
        )
        if self.geometry == geometry,
           filters.allSatisfy({ filter in scrollView.contentFilters.contains { $0 === filter } }),
           (fadeMask != nil
               ? maskedLayer === scrollView.layer && maskedLayer?.mask === fadeMask && fadeMask?.frame == maskedLayer?.bounds
               : scrollView.layer?.mask != nil),
           blurLayers.allSatisfy({ $0.superlayer === scrollView.layer }) { return }
        if let previous = self.geometry,
           previous.viewSize == geometry.viewSize,
           previous.contentRect == geometry.contentRect,
           previous.scrollerColumn == geometry.scrollerColumn,
           let fadeMask,
           let fadeGradient,
           maskedLayer === scrollView.layer,
           maskedLayer?.mask === fadeMask,
           fadeMask.frame == maskedLayer?.bounds,
           let topBlurLayer,
           let bottomBlurLayer,
           topBlurLayer.superlayer === scrollView.layer,
           bottomBlurLayer.superlayer === scrollView.layer {
            // Update edge visibility in place so short trackpad swipes never tear down and
            // reallocate CoreImage gaussian blur layers synchronously during scrolling.
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            fadeGradient.colors = [
                geometry.top ? NSColor.clear.cgColor : NSColor.black.cgColor,
                NSColor.black.cgColor,
                NSColor.black.cgColor,
                geometry.bottom ? NSColor.clear.cgColor : NSColor.black.cgColor,
            ]
            topBlurLayer.isHidden = !geometry.top
            bottomBlurLayer.isHidden = !geometry.bottom
            CATransaction.commit()
            self.geometry = geometry
            return
        }
        removeFilter()
        self.geometry = geometry
        scrollView.wantsLayer = true
        let layer = scrollView.layer!
        if layer.mask == nil {
            // A compositor mask avoids filtering the entire settings viewport on every scroll frame.
            let mask = geometry.makeFadeMask(isFlipped: layer.isGeometryFlipped)
            mask.frame = layer.bounds
            fadeMask = mask
            fadeGradient = mask.sublayers?.first as? CAGradientLayer
            maskedLayer = layer
            layer.mask = mask
        } else {
            // Preserve masks owned by AppKit or another decorator without nesting unsupported layer masks.
            filters = geometry.makeFilters()
            scrollView.contentFilters.append(contentsOf: filters)
        }
        let bothEdges = ScrollEdgeBlurGeometry(
            viewSize: geometry.viewSize,
            contentRect: geometry.contentRect,
            scrollerColumn: geometry.scrollerColumn,
            top: true,
            bottom: true
        )
        let created = bothEdges.makeBlurLayers(isFlipped: layer.isGeometryFlipped)
        if created.count == 2 {
            created[0].isHidden = !geometry.top
            created[1].isHidden = !geometry.bottom
            topBlurLayer = created[0]
            bottomBlurLayer = created[1]
        }
        blurLayers = created
        blurLayers.forEach { layer.addSublayer($0) }
    }
}

private final class ThinScrollerBackingLayer: CALayer {
    private var sublayerObservations: [NSKeyValueObservation] = []
    private var isRefreshing = false
    private var isApplyingMask = false

    override init() {
        super.init()
    }

    override init(layer: Any) {
        super.init(layer: layer)
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
    }

    override var bounds: CGRect {
        didSet {
            if oldValue.size != bounds.size {
                refreshMasks()
            }
        }
    }

    override func addSublayer(_ layer: CALayer) {
        super.addSublayer(layer)
        refreshMasks()
    }

    override func insertSublayer(_ layer: CALayer, at idx: UInt32) {
        super.insertSublayer(layer, at: idx)
        refreshMasks()
    }

    override func replaceSublayer(_ oldLayer: CALayer, with newLayer: CALayer) {
        super.replaceSublayer(oldLayer, with: newLayer)
        refreshMasks()
    }

    func refreshMasks() {
        guard !isRefreshing, let subs = sublayers, !subs.isEmpty else { return }
        isRefreshing = true
        defer { isRefreshing = false }
        sublayerObservations.removeAll(keepingCapacity: true)
        for (index, sub) in subs.enumerated() {
            let isTrack = subs.count >= 2 && index == 0
            applyMask(to: sub, isTrack: isTrack)
            nonisolated(unsafe) weak var weakSelf = self
            nonisolated(unsafe) weak var weakSub = sub
            sublayerObservations.append(
                sub.observe(\.bounds, options: [.new]) { _, _ in
                    guard let owner = weakSelf, let layer = weakSub else { return }
                    owner.applyMask(to: layer, isTrack: isTrack)
                }
            )
            sublayerObservations.append(
                sub.observe(\.mask, options: [.new]) { _, _ in
                    guard let owner = weakSelf, let layer = weakSub else { return }
                    guard layer.mask == nil || !(layer.mask is CAShapeLayer) else { return }
                    owner.applyMask(to: layer, isTrack: isTrack)
                }
            )
        }
    }

    private func applyMask(to sublayer: CALayer, isTrack: Bool) {
        guard !isApplyingMask else { return }
        isApplyingMask = true
        defer { isApplyingMask = false }
        // Disable implicit Core Animation transactions so scrolling never trails the knob mask.
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let mask = (sublayer.mask as? CAShapeLayer) ?? CAShapeLayer()
        mask.frame = sublayer.bounds
        if isTrack {
            mask.path = CGPath(rect: .zero, transform: nil)
        } else {
            let b = sublayer.bounds
            let vertical = bounds.height >= bounds.width
            let thickness = min(ThinScrollChrome.width, vertical ? b.width : b.height)
            let rect: CGRect
            if vertical {
                rect = CGRect(x: floor((b.width - thickness) / 2), y: 0, width: thickness, height: b.height)
            } else {
                rect = CGRect(x: 0, y: floor((b.height - thickness) / 2), width: b.width, height: thickness)
            }
            let radius = min(rect.width, rect.height) / 2
            mask.path = (rect.width > 0 && rect.height > 0)
                ? CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
                : CGPath(rect: .zero, transform: nil)
        }
        if sublayer.mask !== mask {
            sublayer.mask = mask
        }
        CATransaction.commit()
    }
}

@MainActor
final class ThinScroller: NSScroller {
    override class var isCompatibleWithOverlayScrollers: Bool { true }

    override func makeBackingLayer() -> CALayer { ThinScrollerBackingLayer() }

    override func layout() {
        super.layout()
        (layer as? ThinScrollerBackingLayer)?.refreshMasks()
    }

    var thinKnobRect: CGRect {
        // Keep native layout metrics: shrinking the control clips AppKit's backing layers.
        var knob = rect(for: .knob)
        if bounds.height > bounds.width {
            let centerX = knob.width > 0 ? knob.midX : bounds.midX
            knob.origin.x = floor(centerX - ThinScrollChrome.width / 2)
            knob.size.width = ThinScrollChrome.width
        } else {
            let centerY = knob.height > 0 ? knob.midY : bounds.midY
            knob.origin.y = floor(centerY - ThinScrollChrome.width / 2)
            knob.size.height = ThinScrollChrome.width
        }
        return knob
    }

    override func drawKnob() {
        NSColor.secondaryLabelColor.setFill()
        NSBezierPath(
            roundedRect: thinKnobRect,
            xRadius: ThinScrollChrome.width / 2,
            yRadius: ThinScrollChrome.width / 2
        ).fill()
    }

    override func drawKnobSlot(in slotRect: NSRect, highlight flag: Bool) {
        // Do not draw the slot background to avoid a wide color band beside the thin bar.
    }
}
