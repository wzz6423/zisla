import Foundation
import Testing
import WebKit
import XCTest
@testable import Zisla
@testable import ZislaKit

@MainActor
struct MarkdownWebViewTests {
    @Test
    func defaultAllowedLinkSchemesFailClosedAndRespectOverrides() throws {
        let defaultCoordinator = MarkdownWebView(html: "<p>hi</p>").makeCoordinator()
        for allowed in ["https://example.com", "HTTPS://example.com", "http://example.com", "mailto:user@example.com"] {
            let url = try #require(URL(string: allowed))
            #expect(defaultCoordinator.allowsExternalLink(url), "Expected default policy to allow \(allowed)")
        }
        for rejected in [
            "javascript:alert(1)",
            "vbscript:msgbox(1)",
            "data:text/html,hi",
            "file:///etc/passwd",
            "zisla://action",
            "relative/path",
        ] {
            let url = try #require(URL(string: rejected))
            #expect(!defaultCoordinator.allowsExternalLink(url), "Expected default policy to reject \(rejected)")
        }

        let explicit = MarkdownWebView(html: "<p>hi</p>", allowedLinkSchemes: ["https", "zisla"]).makeCoordinator()
        #expect(explicit.allowsExternalLink(try #require(URL(string: "https://example.com"))))
        #expect(explicit.allowsExternalLink(try #require(URL(string: "zisla://action"))))
        #expect(!explicit.allowsExternalLink(try #require(URL(string: "http://example.com"))))
        #expect(!explicit.allowsExternalLink(try #require(URL(string: "mailto:user@example.com"))))

        let empty = MarkdownWebView(html: "<p>hi</p>", allowedLinkSchemes: []).makeCoordinator()
        #expect(!empty.allowsExternalLink(try #require(URL(string: "https://example.com"))))
    }

    @Test
    func navigationPolicyOnlyAllowsLocalMainFrameLoadsAndOpensAllowedLinks() throws {
        var opened: [URL] = []
        let coordinator = MarkdownWebView(html: "<p>hi</p>").makeCoordinator()
        coordinator.openLink = { opened.append($0) }

        #expect(coordinator.navigationPolicy(for: URL(string: "about:blank"), isMainFrame: true, isLink: false) == .allow)
        #expect(coordinator.navigationPolicy(for: URL(string: "about:blank#section"), isMainFrame: true, isLink: false) == .allow)
        #expect(coordinator.navigationPolicy(for: URL(string: "about:blank"), isMainFrame: false, isLink: false) == .cancel)
        #expect(coordinator.navigationPolicy(for: URL(string: "https://example.com/redirect"), isMainFrame: true, isLink: false) == .cancel)
        #expect(coordinator.navigationPolicy(for: URL(string: "file:///etc/passwd"), isMainFrame: true, isLink: false) == .cancel)
        #expect(coordinator.navigationPolicy(for: nil, isMainFrame: true, isLink: false) == .cancel)
        #expect(opened.isEmpty)

        let unsafeURL = try #require(URL(string: "javascript:alert(1)"))
        #expect(coordinator.navigationPolicy(for: unsafeURL, isMainFrame: true, isLink: true) == .cancel)
        #expect(opened.isEmpty)

        let safeURL = try #require(URL(string: "https://example.com/page"))
        #expect(coordinator.navigationPolicy(for: safeURL, isMainFrame: true, isLink: true) == .cancel)
        #expect(opened == [safeURL])

        let baseURL = URL(fileURLWithPath: "/tmp/zisla-note/")
        let baseCoordinator = MarkdownWebView(html: "<p>hi</p>", baseURL: baseURL).makeCoordinator()
        baseCoordinator.openLink = { opened.append($0) }
        #expect(baseCoordinator.navigationPolicy(for: baseURL, isMainFrame: true, isLink: false) == .allow)
        #expect(baseCoordinator.navigationPolicy(for: URL(string: "\(baseURL.absoluteString)#top"), isMainFrame: true, isLink: false) == .allow)
        #expect(baseCoordinator.navigationPolicy(for: baseURL, isMainFrame: false, isLink: false) == .cancel)
        #expect(baseCoordinator.navigationPolicy(for: URL(fileURLWithPath: "/tmp/zisla-note/other.html"), isMainFrame: true, isLink: false) == .cancel)
        #expect(baseCoordinator.navigationPolicy(for: URL(fileURLWithPath: "/tmp/zisla-note-evil/"), isMainFrame: true, isLink: false) == .cancel)

        let webBaseURL = try #require(URL(string: "https://example.com/doc"))
        let webBaseCoordinator = MarkdownWebView(html: "<p>hi</p>", baseURL: webBaseURL).makeCoordinator()
        #expect(webBaseCoordinator.navigationPolicy(for: webBaseURL, isMainFrame: true, isLink: false) == .allow)
        #expect(webBaseCoordinator.navigationPolicy(for: URL(string: "https://example.com/doc#s1"), isMainFrame: true, isLink: false) == .allow)
        #expect(webBaseCoordinator.navigationPolicy(for: URL(string: "https://example.com/doc/sub"), isMainFrame: true, isLink: false) == .cancel)
        #expect(webBaseCoordinator.navigationPolicy(for: URL(string: "https://example.com/doc?redirect=1"), isMainFrame: true, isLink: false) == .cancel)
        #expect(webBaseCoordinator.navigationPolicy(for: URL(string: "https://example.com.evil.com/doc"), isMainFrame: true, isLink: false) == .cancel)
    }

    @Test
    func renderedMarkdownDocumentBlocksScriptsFramesAndRedirectsInWebView() async throws {
        let html = MarkdownHTMLRenderer.html(fromNotesHTML: """
        <meta http-equiv="refresh" content="0;url=data:text/html,redirected">
        <script>window.compromised = true</script>
        <iframe src="data:text/html,<p>frame-content</p>"></iframe>
        <p>Safe note</p>
        """)
        let configuration = WKWebViewConfiguration()
        configuration.defaultWebpagePreferences.allowsContentJavaScript = false
        let webView = WKWebView(frame: CGRect(x: 0, y: 0, width: 320, height: 240), configuration: configuration)
        let coordinator = MarkdownWebView(html: html).makeCoordinator()
        var opened: [URL] = []
        coordinator.openLink = { opened.append($0) }
        webView.navigationDelegate = coordinator
        defer { webView.stopLoading() }

        let finished = XCTestExpectation(description: "Rendered Markdown HTML finishes loading")
        let observation = webView.observe(\.isLoading, options: .new) { _, change in
            if change.newValue == false { finished.fulfill() }
        }
        defer { observation.invalidate() }
        webView.loadHTMLString(html, baseURL: nil)
        try #require(await XCTWaiter.fulfillment(of: [finished], timeout: 10) == .completed)

        let result = try #require(await webView.evaluateJavaScript("""
        (() => ({
          compromised: Boolean(window.compromised),
          frame: document.querySelector('iframe')?.contentDocument?.body?.innerText ?? '',
          text: document.body.innerText
        }))()
        """) as? [String: Any])
        #expect(result["compromised"] as? Bool == false)
        #expect(result["frame"] as? String == "")
        #expect((result["text"] as? String)?.contains("Safe note") == true)
        #expect(webView.url?.absoluteString == "about:blank")
        #expect(opened.isEmpty)
    }

    @Test
    func customLinkHandlerInterceptsHandledSchemesBeforeExternalOpen() throws {
        var customHandled: [URL] = []
        var opened: [URL] = []
        let coordinator = MarkdownWebView(html: "<p>hi</p>") { url in
            if url.scheme == "folio-task" {
                customHandled.append(url)
                return true
            }
            return false
        }.makeCoordinator()
        coordinator.openLink = { opened.append($0) }

        let taskURL = try #require(URL(string: "folio-task://toggle/3"))
        #expect(coordinator.navigationPolicy(for: taskURL, isMainFrame: true, isLink: true) == .cancel)
        #expect(customHandled == [taskURL])
        #expect(opened.isEmpty)

        let httpsURL = try #require(URL(string: "https://example.com"))
        #expect(coordinator.navigationPolicy(for: httpsURL, isMainFrame: true, isLink: true) == .cancel)
        #expect(opened == [httpsURL])
    }
}
