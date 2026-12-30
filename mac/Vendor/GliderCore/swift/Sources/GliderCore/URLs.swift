import Foundation

// ---------------------------------------------------------------------------
// URLs: spoken addresses and search-on-site requests become a validated
// https URL the instant layer can open, instead of hunting for a search box.
// ---------------------------------------------------------------------------

public struct OpenURLRequest: Sendable, Equatable {
    public var url: String
    public var browser: String?

    public init(url: String, browser: String? = nil) {
        self.url = url
        self.browser = browser
    }
}

private let validTLDs: Set<String> = [
    "com", "org", "net", "io", "ai", "dev", "app", "co", "edu", "gov", "gg",
    "tv", "xyz", "me",
]

private let wellKnownSites: [String: String] = [
    "github": "https://github.com",
    "my github": "https://github.com",
    "google": "https://www.google.com",
    "谷歌": "https://www.google.com",
    "youtube": "https://www.youtube.com",
    "twitter": "https://x.com",
    "x": "https://x.com",
    "wikipedia": "https://en.wikipedia.org",
    "arxiv": "https://arxiv.org",
    "arxiv.org": "https://arxiv.org",
    "stack overflow": "https://stackoverflow.com",
    "stackoverflow": "https://stackoverflow.com",
    "hacker news": "https://news.ycombinator.com",
]

private let searchTemplates: [(names: [String], template: String)] = [
    (["github"], "https://github.com/search?q=%@"),
    (["youtube"], "https://www.youtube.com/results?search_query=%@"),
    (["google", "the web", "the internet", "online"], "https://www.google.com/search?q=%@"),
    (["wikipedia"], "https://en.wikipedia.org/w/index.php?search=%@"),
    (["arxiv"], "https://arxiv.org/search/?query=%@&searchtype=all"),
    (["stack overflow", "stackoverflow"], "https://stackoverflow.com/search?q=%@"),
    (["hacker news"], "https://hn.algolia.com/?q=%@"),
]

/// Accept only http(s) URLs with a real host. Everything else is refused.
public func validateHTTPURL(_ raw: String) -> String? {
    var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !text.isEmpty, text.count <= 2048 else { return nil }
    if text.contains(where: { $0.isWhitespace || $0.asciiValue.map({ $0 < 0x20 }) == true }) {
        return nil
    }
    if text.contains("\"") || text.contains("\\") { return nil }
    if !text.contains("://") { text = "https://" + text }
    guard let url = URL(string: text), let scheme = url.scheme?.lowercased(),
        scheme == "http" || scheme == "https",
        let host = url.host, isValidHost(host)
    else { return nil }
    return url.absoluteString
}

private func isValidHost(_ host: String) -> Bool {
    if host.lowercased() == "localhost" { return true }
    if host.contains("..") || host.hasPrefix(".") || host.hasSuffix(".") { return false }
    let labels = host.split(separator: ".")
    guard labels.count >= 2 else { return false }
    if labels.count == 4, labels.allSatisfy({ UInt8($0) != nil }) { return true }
    let tld = labels.last!.lowercased()
    guard Int(tld) == nil else { return false }
    guard validTLDs.contains(tld) || tld.count >= 2 else { return false }
    return labels.allSatisfy { label in
        !label.isEmpty && label.count <= 63
            && label.allSatisfy { $0.isLetter || $0.isNumber || $0 == "-" }
    }
}

// Speech recognition can drop the space after the verb: "Openamazon.com" is
// "open amazon.com", but "openai.com" is an address of its own. Opening the
// wrong one lands on a stranger's site, so an address nobody can tell is
// asked about.

private let gluedVerbs = ["open", "visit", "goto"]
private let popularSites: Set<String> = [
    "www", "amazon", "google", "gmail", "youtube", "github", "gitlab", "reddit", "wikipedia", "facebook",
    "instagram", "twitter", "linkedin", "netflix", "ebay", "apple", "icloud", "microsoft", "bing",
    "yahoo", "stackoverflow", "arxiv", "allegro", "spotify", "twitch", "huggingface", "cnn", "bbc",
    "nytimes", "claude", "anthropic", "chatgpt", "openai", "paypal", "dropbox", "notion", "slack",
    "figma", "booking", "airbnb", "whatsapp", "discord", "pinterest", "tiktok", "walmart", "etsy",
]
private let sitesNamedLikeAVerb: Set<String> = [
    "openai", "opentable", "openstreetmap", "opensea", "opensource", "openweathermap", "openrouter",
    "openlibrary", "openssl", "openssh", "openbsd", "openjdk", "openvpn", "openculture", "opendns",
    "openstack", "opensuse", "opendoor", "openapis",
]

/// An address that starts with a verb: the two ways to read it, and whether
/// it is clear that the verb is one. Nil when nothing is in doubt.
private func gluedAddress(_ text: String) -> (verb: String, address: String, clear: Bool)? {
    let token = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        .replacingOccurrences(of: " dot ", with: ".")
        .prefix { !$0.isWhitespace }.trimmingCharacters(in: CharacterSet(charactersIn: ".,!?"))
    let labels = token.prefix { $0 != "/" }.split(separator: ".").map(String.init)
    guard labels.count >= 2, !sitesNamedLikeAVerb.contains(labels[0]), validateHTTPURL(token) != nil,
        let verb = gluedVerbs.first(where: { labels[0].hasPrefix($0) })
    else { return nil }
    let first = labels[0].dropFirst(verb.count)
    guard first.count >= 2, first.first != "-" else { return nil }
    let clear = popularSites.contains(String(first)) || (labels.count > 2 && popularSites.contains(labels[labels.count - 2]))
    return (verb, String(token.dropFirst(verb.count)), clear)
}

/// The question for an address that may or may not start with a verb.
public func addressQuestion(_ text: String) -> String? {
    guard let glued = gluedAddress(text), !glued.clear else { return nil }
    return "Is it \u{201C}\(glued.address)\u{201D} or \u{201C}\(glued.verb)\(glued.address)\u{201D}? Say \u{201C}open\u{201D} and then the address."
}

/// Turn a spoken request into an https URL when it names a site or a search.
public func parseOpenURL(_ text: String) -> OpenURLRequest? {
    var lowered = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    while lowered.hasSuffix(".") { lowered = String(lowered.dropLast()).trimmingCharacters(in: .whitespaces) }
    lowered = lowered.replacingOccurrences(of: " dot ", with: ".")
    if let glued = gluedAddress(lowered) {
        guard glued.clear else { return nil }
        lowered = "open " + lowered.dropFirst(glued.verb.count)
    }

    var browser: String?
    if let range = lowered.range(of: " in ") ?? lowered.range(of: " on ") ?? lowered.range(of: " using ") {
        let tail = String(lowered[range.upperBound...]).trimmingCharacters(in: .whitespaces)
        if ["safari", "chrome", "google chrome", "firefox", "brave", "edge", "arc", "ardia"].contains(tail) {
            browser = tail == "google chrome" ? "chrome" : tail
            lowered = String(lowered[..<range.lowerBound]).trimmingCharacters(in: .whitespaces)
        }
    }

    if let search = parseSearch(lowered) {
        return OpenURLRequest(url: search, browser: browser)
    }

    let verbs = [
        "open ", "go to ", "navigate to ", "visit ", "browse to ", "launch ",
        "pull up ", "take me to ",
        "打开", "打開", "访问", "訪問", "进入", "進入", "前往", "浏览", "瀏覽",
    ]
    var rest = lowered
    var hadVerb = false
    for verb in verbs where rest.hasPrefix(verb) {
        rest = String(rest.dropFirst(verb.count)).trimmingCharacters(in: .whitespaces)
        hadVerb = true
        break
    }
    for prefix in ["the ", "my "] where rest.hasPrefix(prefix) {
        rest = String(rest.dropFirst(prefix.count))
    }
    for suffix in [
        " website", " site", " homepage", " page",
        "官方网站", "官方網站", "官网", "官網", "网站", "網站", "主页", "主頁", "首页", "首頁",
    ] where rest.hasSuffix(suffix) {
        rest = String(rest.dropLast(suffix.count)).trimmingCharacters(in: .whitespaces)
    }
    guard hadVerb || rest.contains(".") else { return nil }
    if let known = wellKnownSites[rest], let url = validateHTTPURL(known) {
        return OpenURLRequest(url: url, browser: browser)
    }
    if rest.contains("."), let url = validateHTTPURL(rest) {
        return OpenURLRequest(url: url, browser: browser)
    }
    return nil
}

private func parseSearch(_ lowered: String) -> String? {
    let prefixes = [
        "search for ", "search ", "look up ", "find ",
    ]
    var rest = lowered
    var matched = false
    for prefix in prefixes where rest.hasPrefix(prefix) {
        rest = String(rest.dropFirst(prefix.count))
        matched = true
        break
    }
    guard matched else { return nil }
    for (names, template) in searchTemplates {
        for name in names {
            let markers = [" on \(name)", " in \(name)", " \(name) for "]
            for marker in markers {
                if let range = rest.range(of: marker) {
                    var query = String(rest[..<range.lowerBound]).trimmingCharacters(in: .whitespaces)
                    if marker.hasSuffix(" for ") {
                        query = String(rest[range.upperBound...]).trimmingCharacters(in: .whitespaces)
                    }
                    if query.hasPrefix("for ") { query = String(query.dropFirst(4)) }
                    guard !query.isEmpty else { return nil }
                    let encoded = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? query
                    return String(format: template, encoded)
                }
            }
            if rest.hasPrefix("\(name) for ") {
                let query = String(rest.dropFirst("\(name) for ".count)).trimmingCharacters(in: .whitespaces)
                guard !query.isEmpty else { return nil }
                let encoded = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? query
                return String(format: template, encoded)
            }
        }
    }
    return nil
}
