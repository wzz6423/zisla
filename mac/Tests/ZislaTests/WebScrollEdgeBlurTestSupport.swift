import Testing
import WebKit

@MainActor
enum WebScrollEdgeBlurTestSupport {
    static func waitForEdges(in webView: WKWebView, topHidden: Bool, bottomHidden: Bool) async throws -> [String: Any] {
        var lastState = "No decoration"
        for _ in 0..<100 {
            if let state = try await webView.evaluateJavaScript("""
            (() => {
              const host = document.getElementById('zisla-scroll-edge-blur');
              const shadow = host?.shadowRoot;
              if (!shadow) return null;
              const top = shadow.querySelector('.top');
              const bottom = shadow.querySelector('.bottom');
              return { topHidden: top.hidden, bottomHidden: bottom.hidden,
                       topY: top.getBoundingClientRect().top, bottomY: bottom.getBoundingClientRect().bottom,
                       viewport: innerHeight, offset: scrollY, height: document.documentElement.scrollHeight,
                       pointerEvents: getComputedStyle(host).pointerEvents,
                       edgePointerEvents: [top, ...top.children].map(layer => getComputedStyle(layer).pointerEvents),
                       outsideEditor: !host.closest('#editor'),
                       filters: [...top.children].map(layer => getComputedStyle(layer).backdropFilter),
                       masks: [...top.children].map(layer => getComputedStyle(layer).maskImage) };
            })()
            """) as? [String: Any] {
                lastState = String(describing: state)
                if state["topHidden"] as? Bool == topHidden, state["bottomHidden"] as? Bool == bottomHidden {
                    if !topHidden { #expect(state["topY"] as? Double == 0) }
                    if !bottomHidden { #expect(state["bottomY"] as? Double == state["viewport"] as? Double) }
                    return state
                }
            }
            try await Task.sleep(for: .milliseconds(10))
        }
        throw EdgeStateError.didNotSettle(topHidden: topHidden, bottomHidden: bottomHidden, actual: lastState)
    }

    static func expectProgressiveBlur(_ state: [String: Any]) {
        #expect(state["pointerEvents"] as? String == "none")
        #expect(state["edgePointerEvents"] as? [String] == Array(repeating: "none", count: 4))
        #expect(state["outsideEditor"] as? Bool == true)
        #expect(state["filters"] as? [String] == ["blur(2px)", "blur(4px)", "blur(6px)"],
                "Hidden edges must blur the backdrop at increasing strengths, not merely fade the content")
        let masks = state["masks"] as? [String] ?? []
        #expect(masks.count == 3 && Set(masks).count == 3 && masks.allSatisfy { $0.contains("linear-gradient") })
    }

    private enum EdgeStateError: Error {
        case didNotSettle(topHidden: Bool, bottomHidden: Bool, actual: String)
    }
}
