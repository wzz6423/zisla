import Foundation
import SwiftUI
import WebKit

/// Renders Markdown-generated HTML in a `WKWebView`, enabling true support for **images, tables**
/// and other rich content (which `Text`/`AttributedString` cannot handle). Transparent background
/// blends with the Dynamic Island dark glass; link clicks open in an external browser; reloads
/// only when HTML content changes to avoid losing scroll position during edits.
struct MarkdownWebView: NSViewRepresentable {
    let html: String
    var baseURL: URL?
    var allowedLinkSchemes: Set<String>?
    var onCustomLink: ((URL) -> Bool)?
    var scrollToAnchorID: String?
    var scrollRequestNonce = 0

    func makeNSView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.defaultWebpagePreferences.allowsContentJavaScript = false
        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.navigationDelegate = context.coordinator
        webView.allowsMagnification = false
        // Transparent background — lets the outer container (dark glass) show through.
        // WebKit exposes this transparency switch through KVC without advertising its selector.
        webView.setValue(false, forKey: "drawsBackground")
        webView.underPageBackgroundColor = .clear
        webView.wantsLayer = true
        webView.layer?.backgroundColor = NSColor.clear.cgColor
        return webView
    }

    func updateNSView(_ webView: WKWebView, context: Context) {
        let coordinator = context.coordinator
        coordinator.baseURL = baseURL
        coordinator.allowedLinkSchemes = allowedLinkSchemes
        coordinator.onCustomLink = onCustomLink

        let didReloadHTML = coordinator.lastHTML != html
        if didReloadHTML {
            coordinator.lastHTML = html
            webView.loadHTMLString(html, baseURL: baseURL)
        }

        if let anchorID = scrollToAnchorID, coordinator.lastScrollNonce != scrollRequestNonce {
            coordinator.lastScrollNonce = scrollRequestNonce
            if didReloadHTML {
                coordinator.pendingScrollAnchorID = anchorID
            } else {
                coordinator.pendingScrollAnchorID = nil
                coordinator.scroll(webView, toAnchorID: anchorID)
            }
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(
            baseURL: baseURL,
            allowedLinkSchemes: allowedLinkSchemes,
            onCustomLink: onCustomLink
        )
    }

    final class Coordinator: NSObject, WKNavigationDelegate {
        static let defaultAllowedLinkSchemes: Set<String> = ["https", "http", "mailto"]

        var lastHTML: String?
        var lastScrollNonce = 0
        var pendingScrollAnchorID: String?
        var baseURL: URL?
        var allowedLinkSchemes: Set<String>?
        var onCustomLink: ((URL) -> Bool)?
        var openLink: (URL) -> Void = { NSWorkspace.shared.open($0) }

        init(
            baseURL: URL? = nil,
            allowedLinkSchemes: Set<String>? = nil,
            onCustomLink: ((URL) -> Bool)? = nil
        ) {
            self.baseURL = baseURL
            self.allowedLinkSchemes = allowedLinkSchemes
            self.onCustomLink = onCustomLink
        }

        func allowsExternalLink(_ url: URL) -> Bool {
            let schemes = allowedLinkSchemes ?? Self.defaultAllowedLinkSchemes
            return schemes.contains(url.scheme?.lowercased() ?? "")
        }

        func scroll(_ webView: WKWebView, toAnchorID anchorID: String) {
            webView.callAsyncJavaScript(
                "document.getElementById(id)?.scrollIntoView({behavior:'smooth',block:'start'})",
                arguments: ["id": anchorID],
                in: nil,
                in: .defaultClient
            ) { _ in }
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            guard let anchorID = pendingScrollAnchorID else { return }
            pendingScrollAnchorID = nil
            scroll(webView, toAnchorID: anchorID)
        }

        func webView(
            _ webView: WKWebView,
            decidePolicyFor navigationAction: WKNavigationAction,
            decisionHandler: @escaping @MainActor @Sendable (WKNavigationActionPolicy) -> Void
        ) {
            decisionHandler(navigationPolicy(
                for: navigationAction.request.url,
                isMainFrame: navigationAction.targetFrame?.isMainFrame == true,
                isLink: navigationAction.navigationType == .linkActivated
            ))
        }

        func navigationPolicy(for url: URL?, isMainFrame: Bool, isLink: Bool) -> WKNavigationActionPolicy {
            guard let url else { return .cancel }
            if isLink {
                if let onCustomLink, onCustomLink(url) {
                    return .cancel
                }
                if allowsExternalLink(url) {
                    openLink(url)
                }
                return .cancel
            }
            guard isMainFrame, isAllowedLocalDocumentURL(url) else { return .cancel }
            return .allow
        }

        private func isAllowedLocalDocumentURL(_ url: URL) -> Bool {
            if url.absoluteString == "about:blank" || url.absoluteString.hasPrefix("about:blank#") {
                return true
            }
            guard let baseURL,
                  var candidate = URLComponents(url: url, resolvingAgainstBaseURL: true),
                  var base = URLComponents(url: baseURL, resolvingAgainstBaseURL: true)
            else { return false }
            candidate.fragment = nil
            base.fragment = nil
            return candidate.url == base.url
        }
    }
}
