import AppKit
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
                       mask: getComputedStyle(document.documentElement).webkitMaskImage,
                       maskSize: parseFloat(getComputedStyle(document.documentElement).webkitMaskSize.split(' ').pop()),
                       maskPosition: parseFloat(getComputedStyle(document.documentElement).webkitMaskPosition.split(' ').pop()),
                       pointerEvents: getComputedStyle(host).pointerEvents,
                       edgePointerEvents: [top, ...top.children].map(layer => getComputedStyle(layer).pointerEvents),
                       outsideEditor: !host.closest('#editor'),
                       filters: [...top.children].map(layer => getComputedStyle(layer).backdropFilter),
                       masks: [...top.children].map(layer => getComputedStyle(layer).maskImage) };
            })()
            """) as? [String: Any] {
                lastState = String(describing: state)
                if state["topHidden"] as? Bool == topHidden, state["bottomHidden"] as? Bool == bottomHidden {
                    let mask = try #require(state["mask"] as? String)
                    #expect(mask.contains("linear-gradient"))
                    let transparentStops = mask.components(separatedBy: "rgba(0, 0, 0, 0)").count - 1
                    #expect(transparentStops == (topHidden ? 0 : 1) + (bottomHidden ? 0 : 1),
                            "Only clipped edges must receive a transparent fade stop")
                    #expect(state["maskSize"] as? Double == state["viewport"] as? Double)
                    #expect(state["maskPosition"] as? Double == state["offset"] as? Double)
                    if !topHidden { #expect(state["topY"] as? Double == 0) }
                    if !bottomHidden { #expect(state["bottomY"] as? Double == state["viewport"] as? Double) }
                    return state
                }
            }
            try await Task.sleep(for: .milliseconds(10))
        }
        throw EdgeStateError.didNotSettle(topHidden: topHidden, bottomHidden: bottomHidden, actual: lastState)
    }

    static func expectPaintedFade(in webView: WKWebView, topFaded: Bool, bottomFaded: Bool) async throws {
        let image = try await webView.takeSnapshot(configuration: nil)
        let bitmap = try #require(image.tiffRepresentation.flatMap(NSBitmapImageRep.init(data:)))
        let scale = CGFloat(bitmap.pixelsHigh) / webView.bounds.height
        let x = bitmap.pixelsWide / 2
        func alpha(at distanceFromTop: CGFloat) throws -> CGFloat {
            let y = min(bitmap.pixelsHigh - 1, max(0, Int((distanceFromTop * scale).rounded())))
            return try #require(bitmap.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB)?.alphaComponent)
        }
        let center = try alpha(at: webView.bounds.height / 2)
        let topEdge = try alpha(at: 14)
        let topMiddle = try alpha(at: 20)
        let topInner = try alpha(at: 32)
        let bottomEdge = try alpha(at: webView.bounds.height - 14)
        let bottomMiddle = try alpha(at: webView.bounds.height - 20)
        let bottomInner = try alpha(at: webView.bounds.height - 32)
        if topFaded {
            #expect(topInner + 0.1 < center, "The painted top transition must extend beyond the old 24-point strip")
            #expect(topEdge + 0.1 < topMiddle && topMiddle + 0.1 < center,
                    "The live scroll surface must fade the clipped top content progressively: \(topEdge), \(topMiddle), \(center)")
        } else {
            #expect(topEdge > 0.95 && center > 0.95,
                    "The reached top edge must remain fully clear: \(topEdge), \(center)")
        }
        if bottomFaded {
            #expect(bottomInner + 0.1 < center, "The painted bottom transition must extend beyond the old 24-point strip")
            #expect(bottomEdge + 0.1 < bottomMiddle && bottomMiddle + 0.1 < center,
                    "The live scroll surface must fade the clipped bottom content progressively: \(bottomEdge), \(bottomMiddle), \(center)")
        } else {
            #expect(bottomEdge > 0.95 && center > 0.95,
                    "The reached bottom edge must remain fully clear: \(bottomEdge), \(center)")
        }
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
