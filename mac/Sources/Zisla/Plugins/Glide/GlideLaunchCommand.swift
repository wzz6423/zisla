import AppKit
import ZislaKit

/// Only the user's own text may select another app. Screen text and model actions never enter this parser.
enum GlideLaunchCommand: Equatable {
    case application(String)
    case defaultBrowser
    case webURL(URL)
    case settingsPane(URL)
    case folder(URL)
    case running(pid_t, String)

    struct MinimizeTarget: Equatable, Sendable {
        let pid: pid_t
        let bundleID: String
    }

    enum MinimizePlan: Equatable, Sendable {
        case frontmostWindow
        case runningApps([MinimizeTarget])
        case unresolvedTarget
    }

    typealias WindowTask = (app: Self, goal: String)

    struct Application {
        let names: Set<String>
        let bundleID: String
        let pid: pid_t?
    }

    private static let cryptexApplicationsDirectory = URL(
        fileURLWithPath: "/System/Volumes/Preboot/Cryptexes/App/System/Applications"
    )

    private static let knownBrowserBundleIDs: Set<String> = [
        "com.apple.safari",
        "com.google.chrome",
        "company.thebrowser.browser",
        "org.mozilla.firefox",
        "com.microsoft.edgemac",
        "com.brave.browser",
    ]

    private static let systemSettingsAliases: Set<String> = [
        "系统设置", "系统偏好设置", "system settings", "system preferences",
    ]

    private static let systemSettingsBundleID = "com.apple.systempreferences"

    private static let systemSettingsPanes: [(keys: [String], urls: [String])] = [
        (["蓝牙", "bluetooth"], [
            "x-apple.systempreferences:com.apple.BluetoothSettings",
            "x-apple.systempreferences:com.apple.preferences.Bluetooth",
        ]),
        (["wi-fi", "wifi", "无线局域网", "无线网络"], [
            "x-apple.systempreferences:com.apple.wifi-settings-extension",
            "x-apple.systempreferences:com.apple.preference.network",
        ]),
        (["显示器", "displays", "display"], [
            "x-apple.systempreferences:com.apple.Displays-Settings.extension",
            "x-apple.systempreferences:com.apple.preference.displays",
        ]),
        (["声音", "sound"], [
            "x-apple.systempreferences:com.apple.Sound-Settings.extension",
            "x-apple.systempreferences:com.apple.preference.sound",
        ]),
        (["通知", "notifications", "notification"], [
            "x-apple.systempreferences:com.apple.Notifications-Settings.extension",
            "x-apple.systempreferences:com.apple.preference.notifications",
        ]),
        (["键盘", "keyboard"], [
            "x-apple.systempreferences:com.apple.Keyboard-Settings.extension",
            "x-apple.systempreferences:com.apple.preference.keyboard",
        ]),
        (["辅助功能", "accessibility"], [
            "x-apple.systempreferences:com.apple.Accessibility-Settings.extension",
            "x-apple.systempreferences:com.apple.preference.universalaccess",
        ]),
        (["隐私与安全性", "隐私和安全", "隐私", "privacy & security", "privacy and security", "privacy"], [
            "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension",
            "x-apple.systempreferences:com.apple.preference.security",
        ]),
        (["通用", "general"], [
            "x-apple.systempreferences:com.apple.General-Settings.extension",
            "x-apple.systempreferences:com.apple.SystemProfiler.AboutExtension",
        ]),
    ]

    private static let finderAliases: Set<String> = ["访达", "finder"]

    private static let finderStandardFolders: [(keys: [String], directory: FileManager.SearchPathDirectory)] = [
        (["下载文件夹", "下载目录", "下载", "downloads folder", "downloads"], .downloadsDirectory),
        (["文稿文件夹", "文稿目录", "文稿", "documents folder", "documents"], .documentDirectory),
        (["桌面文件夹", "桌面目录", "桌面", "desktop folder", "desktop"], .desktopDirectory),
        (["图片文件夹", "图片", "pictures folder", "pictures"], .picturesDirectory),
        (["影片文件夹", "影片", "视频文件夹", "movies folder", "movies"], .moviesDirectory),
        (["音乐文件夹", "音乐目录", "music folder"], .musicDirectory),
    ]

    static func canAutoLaunch(bundleIdentifier: String) -> Bool {
        if bundleIdentifier.lowercased() == systemSettingsBundleID { return true }
        return !GlideInput.requiresReview(bundleIdentifier: bundleIdentifier)
    }

    static func settingsPaneURL(
        for rawPane: String,
        canOpen: (URL) -> Bool = { NSWorkspace.shared.urlForApplication(toOpen: $0) != nil }
    ) -> URL? {
        let key = InstalledApplicationCatalog.matchKey(for: rawPane)
            .replacing(/(?:的)?(?:页面|设置|面板)$|(?i:\s+(?:settings|pane|page))$|^的/, with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { return nil }
        guard let entry = systemSettingsPanes.first(where: { $0.keys.contains(key) }) else { return nil }
        for rawURL in entry.urls {
            guard let url = URL(string: rawURL),
                  url.scheme?.lowercased() == "x-apple.systempreferences",
                  canOpen(url) else { continue }
            return url
        }
        return nil
    }

    static func finderFolderURL(
        for rawFolder: String,
        directoryLookup: (FileManager.SearchPathDirectory) -> URL? = {
            FileManager.default.urls(for: $0, in: .userDomainMask).first
        }
    ) -> URL? {
        let key = InstalledApplicationCatalog.matchKey(for: rawFolder)
            .replacing(/^的/, with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard let entry = finderStandardFolders.first(where: { $0.keys.contains(key) }) else { return nil }
        return directoryLookup(entry.directory)
    }

    static func preferredPlaybackApplication(
        for instruction: String,
        frontmostBundleID: String?,
        applications: [Application],
        blockedBundleIdentifiers: Set<String> = []
    ) -> Application? {
        guard GlideInferenceRequest.isMediaControlCommand(instruction),
              parse(instruction) == nil,
              launchParts(in: instruction, applications: applications) == nil else {
            return nil
        }
        let front = (frontmostBundleID ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if GlideInferenceRequest.isKnownMusicBundle(front) || knownBrowserBundleIDs.contains(front) {
            return nil
        }
        let runningMusic = applications.filter { app in
            app.pid != nil
                && GlideInferenceRequest.isKnownMusicBundle(app.bundleID)
                && !isBundleBlocked(app.bundleID, in: blockedBundleIdentifiers)
        }
        return runningMusic.count == 1 ? runningMusic[0] : nil
    }

    static func isBundleBlocked(_ bundleIdentifier: String?, in blocked: Set<String>) -> Bool {
        guard let bundleIdentifier,
              let normalized = GlideOptions.normalizedBundleIdentifier(bundleIdentifier) else { return false }
        return blocked.contains { $0.caseInsensitiveCompare(normalized) == .orderedSame }
    }

    private static func extraApplications() -> [InstalledApplication] {
        // InstalledApplicationCatalog skips /Applications/Safari.app symlinks pointing into Cryptexes.
        let contents = (try? FileManager.default.contentsOfDirectory(
            at: cryptexApplicationsDirectory,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles, .skipsSubdirectoryDescendants]
        )) ?? []
        return contents.compactMap { url in
            guard url.pathExtension == "app",
                  let bundle = Bundle(url: url),
                  let bundleIdentifier = bundle.bundleIdentifier,
                  !bundleIdentifier.isEmpty else { return nil }
            let info = bundle.infoDictionary ?? [:]
            let localizedInfo = bundle.localizedInfoDictionary ?? [:]
            let fileBaseName = url.deletingPathExtension().lastPathComponent
            let candidates = [
                localizedInfo["CFBundleDisplayName"] as? String,
                localizedInfo["CFBundleName"] as? String,
                info["CFBundleDisplayName"] as? String,
                info["CFBundleName"] as? String,
                fileBaseName,
            ].compactMap { $0 }
            guard let displayName = candidates.first else { return nil }
            return InstalledApplication(
                bundleIdentifier: bundleIdentifier,
                displayName: displayName,
                matchKeys: Set(candidates.map(InstalledApplicationCatalog.matchKey(for:)))
            )
        }
    }

    @MainActor
    private static func resolveApplication(named name: String) async -> InstalledApplication? {
        if let app = await InstalledApplicationCatalog.shared.application(named: name) {
            return app
        }
        let extra = extraApplications()
        if let match = InstalledApplicationCatalog.application(named: name, in: extra) {
            return match
        }
        let key = InstalledApplicationCatalog.matchKey(for: name)
        if systemSettingsAliases.contains(key) {
            return InstalledApplication(
                bundleIdentifier: systemSettingsBundleID,
                displayName: "System Settings",
                matchKeys: systemSettingsAliases
            )
        }
        return nil
    }

    @MainActor
    static func applications() -> [Application] {
        let catalog = InstalledApplicationCatalog.shared.currentApplications + extraApplications()
        let running = NSWorkspace.shared.runningApplications.filter {
            $0.activationPolicy == .regular && $0.processIdentifier != getpid() && !$0.isTerminated
        }
        let registered = Dictionary(grouping: catalog, by: \.bundleIdentifier)
        var result = running.compactMap { app -> Application? in
            guard let bundle = app.bundleIdentifier else { return nil }
            let aliases = [app.localizedName, app.bundleURL?.deletingPathExtension().lastPathComponent].compactMap { $0 }
            var names = Set(aliases.map(InstalledApplicationCatalog.matchKey(for:)))
            for item in registered[bundle] ?? [] { names.formUnion(item.matchKeys) }
            if bundle.lowercased() == systemSettingsBundleID { names.formUnion(systemSettingsAliases) }
            return Application(names: names, bundleID: bundle, pid: app.processIdentifier)
        }
        let active = Set(result.map(\.bundleID))
        for item in catalog where !active.contains(item.bundleIdentifier) {
            var keys = item.matchKeys
            if item.bundleIdentifier.lowercased() == systemSettingsBundleID { keys.formUnion(systemSettingsAliases) }
            result.append(Application(names: keys, bundleID: item.bundleIdentifier, pid: nil))
        }
        return result
    }

    private static func isASCIIAlphaNumeric(_ ch: Character) -> Bool {
        ch.isASCII && (ch.isLetter || ch.isNumber)
    }

    private static func fold(_ ch: Character) -> String {
        String(ch).folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
    }

    private static func matchRange(of name: String, in text: String, atEnd: Bool) -> Range<String.Index>? {
        let nameChars = Array(name)
        guard !nameChars.isEmpty else { return nil }
        if !atEnd {
            var idx = text.startIndex
            var prevNameChar: Character?
            for nameChar in nameChars {
                if let prev = prevNameChar,
                   !prev.isWhitespace,
                   !nameChar.isWhitespace,
                   !(isASCIIAlphaNumeric(prev) && isASCIIAlphaNumeric(nameChar)) {
                    while idx < text.endIndex, text[idx].isWhitespace {
                        idx = text.index(after: idx)
                    }
                }
                guard idx < text.endIndex, fold(text[idx]) == fold(nameChar) else { return nil }
                idx = text.index(after: idx)
                prevNameChar = nameChar
            }
            return text.startIndex..<idx
        }
        var idx = text.endIndex
        var nextNameChar: Character?
        for nameChar in nameChars.reversed() {
            if let next = nextNameChar,
               !next.isWhitespace,
               !nameChar.isWhitespace,
               !(isASCIIAlphaNumeric(nameChar) && isASCIIAlphaNumeric(next)) {
                while idx > text.startIndex {
                    let before = text.index(before: idx)
                    guard text[before].isWhitespace else { break }
                    idx = before
                }
            }
            guard idx > text.startIndex else { return nil }
            let before = text.index(before: idx)
            guard fold(text[before]) == fold(nameChar) else { return nil }
            idx = before
            nextNameChar = nameChar
        }
        return idx..<text.endIndex
    }

    private static func namedApp(
        in text: String, applications: [Application], atEnd: Bool = false, allowsTypo: Bool = false
    ) -> (app: Application, range: Range<String.Index>)? {
        var best: (Application, Range<String.Index>)?
        var length = 0
        var ambiguous = false
        for app in applications {
            for name in app.names where name.count >= max(2, length) {
                guard let range = matchRange(of: name, in: text, atEnd: atEnd) else { continue }
                let before = atEnd ? text[..<range.lowerBound].last : name.last
                let after = atEnd ? name.first : text[range.upperBound...].first
                if let before, let after, before.isASCII, after.isASCII,
                   before.isLetter || before.isNumber, after.isLetter || after.isNumber { continue }
                if name.count == length, let previous = best?.0 {
                    if previous.bundleID != app.bundleID || previous.pid != app.pid { ambiguous = true }
                } else {
                    best = (app, range)
                    length = name.count
                    ambiguous = false
                }
            }
        }
        if best == nil, !ambiguous, allowsTypo {
            let tokenRange: Range<String.Index>?
            if !atEnd {
                var idx = text.startIndex
                while idx < text.endIndex, isASCIIAlphaNumeric(text[idx]) {
                    idx = text.index(after: idx)
                }
                tokenRange = idx > text.startIndex ? text.startIndex..<idx : nil
            } else {
                var idx = text.endIndex
                while idx > text.startIndex {
                    let before = text.index(before: idx)
                    guard isASCIIAlphaNumeric(text[before]) else { break }
                    idx = before
                }
                tokenRange = idx < text.endIndex ? idx..<text.endIndex : nil
            }
            if let tokenRange {
                let tokenChars = Array(text[tokenRange]).map { fold($0).lowercased() }
                if tokenChars.count >= 5, let firstToken = tokenChars.first {
                    for app in applications {
                        for name in app.names where name.allSatisfy(\.isASCII) && name.count >= 6 {
                            let nameChars = Array(name).map { fold($0).lowercased() }
                            guard abs(tokenChars.count - nameChars.count) <= 1,
                                  nameChars.first == firstToken,
                                  editDistance(tokenChars, nameChars) == 1 else { continue }
                            if let previous = best?.0 {
                                if previous.bundleID != app.bundleID || previous.pid != app.pid {
                                    ambiguous = true
                                }
                            } else {
                                best = (app, tokenRange)
                            }
                        }
                    }
                }
            }
        }
        return ambiguous ? nil : best
    }

    private static func editDistance(_ a: [String], _ b: [String]) -> Int {
        var prev = Array(0...b.count)
        for i in 1...a.count {
            var curr = Array(repeating: 0, count: b.count + 1)
            curr[0] = i
            for j in 1...b.count {
                let cost = a[i - 1] == b[j - 1] ? 0 : 1
                curr[j] = min(prev[j] + 1, curr[j - 1] + 1, prev[j - 1] + cost)
            }
            prev = curr
        }
        return prev[b.count]
    }

    private struct WebSiteEntry {
        let keys: [String]
        let home: String
        let searchTemplate: String?
        let isTranslation: Bool
    }

    private static let webSites: [WebSiteEntry] = [
        .init(keys: ["百度翻译", "baidu translate"], home: "https://fanyi.baidu.com/",
              searchTemplate: "https://fanyi.baidu.com/#auto/zh/%@", isTranslation: true),
        .init(keys: ["有道翻译", "youdao translate"], home: "https://fanyi.youdao.com/",
              searchTemplate: nil, isTranslation: true),
        .init(keys: ["谷歌翻译", "google translate"], home: "https://translate.google.com/",
              searchTemplate: "https://translate.google.com/?sl=auto&tl=zh-CN&text=%@", isTranslation: true),
        .init(keys: ["deepl"], home: "https://www.deepl.com/translator",
              searchTemplate: "https://www.deepl.com/translator#en/zh/%@", isTranslation: true),
        .init(keys: ["百度", "baidu"], home: "https://www.baidu.com/",
              searchTemplate: "https://www.baidu.com/s?wd=%@", isTranslation: false),
        .init(keys: ["必应", "bing"], home: "https://www.bing.com/",
              searchTemplate: "https://www.bing.com/search?q=%@", isTranslation: false),
        .init(keys: ["谷歌", "google"], home: "https://www.google.com/",
              searchTemplate: "https://www.google.com/search?q=%@", isTranslation: false),
        .init(keys: ["知乎", "zhihu"], home: "https://www.zhihu.com/",
              searchTemplate: "https://www.zhihu.com/search?type=content&q=%@", isTranslation: false),
        .init(keys: ["b站", "bilibili", "哔哩哔哩"], home: "https://www.bilibili.com/",
              searchTemplate: "https://search.bilibili.com/all?keyword=%@", isTranslation: false),
        .init(keys: ["github"], home: "https://github.com/",
              searchTemplate: "https://github.com/search?q=%@", isTranslation: false),
        .init(keys: ["youtube"], home: "https://www.youtube.com/",
              searchTemplate: "https://www.youtube.com/results?search_query=%@", isTranslation: false),
        .init(keys: ["小红书"], home: "https://www.xiaohongshu.com/",
              searchTemplate: "https://www.xiaohongshu.com/search_result?keyword=%@", isTranslation: false),
        .init(keys: ["豆瓣"], home: "https://www.douban.com/",
              searchTemplate: "https://www.douban.com/search?q=%@", isTranslation: false),
        .init(keys: ["维基百科"], home: "https://zh.wikipedia.org/",
              searchTemplate: "https://zh.wikipedia.org/w/index.php?search=%@", isTranslation: false),
        .init(keys: ["wikipedia"], home: "https://en.wikipedia.org/",
              searchTemplate: "https://en.wikipedia.org/w/index.php?search=%@", isTranslation: false),
    ]

    private static let strictQueryValueAllowed: CharacterSet = {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        return allowed
    }()

    private static func findWebSite(key rawSite: String) -> WebSiteEntry? {
        let normalized = InstalledApplicationCatalog.matchKey(for: rawSite)
        return webSites.first { $0.keys.contains(normalized) }
    }

    private static func matchWebSitePrefix(in body: String) -> (entry: WebSiteEntry, range: Range<String.Index>)? {
        var best: (WebSiteEntry, Range<String.Index>, Int)?
        for entry in webSites {
            for key in entry.keys where key.count >= (best?.2 ?? 0) {
                guard let range = matchRange(of: key, in: body, atEnd: false) else { continue }
                let before = key.last
                let after = body[range.upperBound...].first
                if let before, let after, isASCIIAlphaNumeric(before), isASCIIAlphaNumeric(after) { continue }
                best = (entry, range, key.count)
            }
        }
        return best.map { ($0.0, $0.1) }
    }

    private static func hasLocalApplication(named rawName: String, in applications: [Application]) -> Bool {
        let normalized = InstalledApplicationCatalog.matchKey(for: rawName)
        return applications.contains { $0.names.contains(normalized) }
    }

    static func webTask(forSite site: String, goal: String) -> WindowTask? {
        guard let entry = findWebSite(key: site),
              let homeURL = URL(string: entry.home),
              homeURL.scheme?.lowercased() == "https",
              homeURL.host != nil else { return nil }
        let trimmedGoal = goal.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedGoal.isEmpty else { return (.webURL(homeURL), "") }
        let hasSecondaryAction = trimmedGoal.contains(/然后|接着|并且|并|点击|播放|(?i:\s+(?:and|then)\s+)/)
        if let template = entry.searchTemplate,
           !hasSecondaryAction,
           let match = trimmedGoal.wholeMatch(
               of: /^(?:请帮我|帮我|请)?(?:搜索|搜一下|查一下|查|查找|翻译|(?i:search\s+for|search|look\s+up|translate))\s*(.+)$/
           ) {
            var query = String(match.1).trimmingCharacters(in: .whitespacesAndNewlines)
            if query.wholeMatch(of: /「.+」|“.+”|".+"/) != nil {
                query = String(query.dropFirst().dropLast()).trimmingCharacters(in: .whitespacesAndNewlines)
            }
            if entry.isTranslation {
                query = query.replacing(
                    /(?:的意思|是什么意思|怎么翻译|怎么读|的中文|的英文|(?i:\s+meaning|\s+in\s+(?:chinese|english)))[？?。.!！]*$/,
                    with: ""
                ).trimmingCharacters(in: .whitespacesAndNewlines)
            }
            guard !query.isEmpty,
                  let encoded = query.addingPercentEncoding(withAllowedCharacters: strictQueryValueAllowed),
                  let url = URL(string: String(format: template, encoded)),
                  url.scheme?.lowercased() == "https",
                  url.host != nil else {
                return (.webURL(homeURL), trimmedGoal)
            }
            return (.webURL(url), "")
        }
        return (.webURL(homeURL), trimmedGoal)
    }

    private static func resolveRunningMinimizeTarget(
        _ rawSegment: String,
        applications: [Application]
    ) -> MinimizeTarget? {
        let segment = rawSegment
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacing(/(?:的)?窗口$|(?i:\s+window)$/, with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !segment.isEmpty else { return nil }
        let running = applications.filter { $0.pid != nil }
        if let match = namedApp(in: segment, applications: running, atEnd: false, allowsTypo: false),
           match.range == segment.startIndex..<segment.endIndex,
           let pid = match.app.pid {
            return MinimizeTarget(pid: pid, bundleID: match.app.bundleID)
        }
        if let match = namedApp(in: segment, applications: running, atEnd: false, allowsTypo: true),
           match.range == segment.startIndex..<segment.endIndex,
           let pid = match.app.pid {
            return MinimizeTarget(pid: pid, bundleID: match.app.bundleID)
        }
        if segment.count >= 4, segment.allSatisfy(isASCIIAlphaNumeric) {
            let prefix = segment.lowercased()
            var matched: MinimizeTarget?
            var ambiguous = false
            for app in running {
                guard let pid = app.pid else { continue }
                let hasPrefix = app.names.contains { name in
                    name.allSatisfy(\.isASCII) && name.lowercased().hasPrefix(prefix)
                }
                guard hasPrefix else { continue }
                let target = MinimizeTarget(pid: pid, bundleID: app.bundleID)
                if let existing = matched {
                    if existing != target { ambiguous = true }
                } else {
                    matched = target
                }
            }
            if !ambiguous, let matched { return matched }
        }
        return nil
    }

    static func minimizePlan(in input: String, applications: [Application]) -> MinimizePlan? {
        guard input.rangeOfCharacter(from: .controlCharacters) == nil else { return nil }
        let body: String
        if let disposal = input.wholeMatch(of: /^\s*(?:请帮我|帮我|请)?(?:把|将)\s*(.+?)\s*(?:的?窗口)?\s*最小化[。.!！?？\s]*$/) {
            body = String(disposal.1)
        } else if let lead = input.prefixMatch(of: /^\s*(?:请帮我|帮我|请|(?i:please\s+))?(?:最小化|(?i:minimize)(?:\s+|$))/) {
            body = String(input[lead.range.upperBound...])
        } else {
            return nil
        }
        if body.contains(/打开|启动|关闭|播放|暂停|停止|搜索|查找|找到|点击|输入|切换|(?i:\b(?:open|launch|close|play|pause|stop|search|find|click|type|switch)\b)/) {
            return nil
        }
        let trailingTrim = CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "。.!！?？"))
        let remainder = body.trimmingCharacters(in: trailingTrim)
        if remainder.isEmpty
            || remainder.wholeMatch(of: /^(?:当前|这个|此)(?:的?窗口)?$|^窗口$|^(?i:(?:the\s+|this\s+|current\s+)?window)$/) != nil {
            return .frontmostWindow
        }
        if let single = resolveRunningMinimizeTarget(remainder, applications: applications) {
            return .runningApps([single])
        }
        let separator = /\s*(?:[，,、；;]\s*(?:然后|接着|再)?\s*(?:最小化|(?i:minimize\s+))?|(?:和|与|以及|跟|及|并|并且|然后|接着|再)\s*(?:最小化|(?i:minimize\s+))?|\s+(?i:(?:and\s+then|and|then)|&)\s+(?:(?i:minimize\s+))?)\s*/
        let parts = remainder.split(separator: separator, omittingEmptySubsequences: true).map(String.init)
        guard !parts.isEmpty else { return .unresolvedTarget }
        var targets: [MinimizeTarget] = []
        for part in parts {
            guard let target = resolveRunningMinimizeTarget(part, applications: applications) else {
                return .unresolvedTarget
            }
            if !targets.contains(target) {
                targets.append(target)
            }
        }
        return targets.isEmpty ? .unresolvedTarget : .runningApps(targets)
    }

    static func isMinimizedOutcome(
        axMinimized: Bool?,
        windowID: CGWindowID,
        onScreenWindowIDs: Set<CGWindowID>?
    ) -> Bool {
        if axMinimized == true { return true }
        if let onScreenWindowIDs, !onScreenWindowIDs.contains(windowID) { return true }
        return false
    }

    static func onScreenWindowIDs() -> Set<CGWindowID>? {
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else {
            return nil
        }
        var ids = Set<CGWindowID>()
        ids.reserveCapacity(list.count)
        for entry in list {
            if let num = entry[kCGWindowNumber as String] as? NSNumber {
                ids.insert(CGWindowID(num.uint32Value))
            }
        }
        return ids
    }

    @MainActor
    static func performMinimize(
        _ plan: MinimizePlan,
        blockedBundleIdentifiers: Set<String> = [],
        fallbackPID: () -> pid_t?
    ) async throws {
        try Task.checkCancellation()
        try GlideInput.checkSecureInput()
        switch plan {
        case .unresolvedTarget:
            throw GlideError.unresolved
        case .frontmostWindow:
            guard let pid = fallbackPID() else { throw GlideError.unresolved }
            if let app = NSRunningApplication(processIdentifier: pid),
               isBundleBlocked(app.bundleIdentifier, in: blockedBundleIdentifiers) {
                throw GlideError.blockedApp
            }
            try await minimizeApplication(pid: pid, expectedBundleID: nil, blockedBundleIdentifiers: blockedBundleIdentifiers)
        case .runningApps(let targets):
            for target in targets {
                try Task.checkCancellation()
                if isBundleBlocked(target.bundleID, in: blockedBundleIdentifiers) {
                    throw GlideError.blockedApp
                }
                try await minimizeApplication(pid: target.pid, expectedBundleID: target.bundleID, blockedBundleIdentifiers: blockedBundleIdentifiers)
            }
        }
    }

    @MainActor
    private static func confirmMinimized(
        element: AXUIElement,
        windowID: CGWindowID,
        polls: Int,
        delayMs: Int
    ) async -> Bool {
        for _ in 0..<polls {
            var value: CFTypeRef?
            let axMinimized: Bool? = AXUIElementCopyAttributeValue(
                element, kAXMinimizedAttribute as CFString, &value
            ) == .success ? (value as? Bool) : nil
            if isMinimizedOutcome(
                axMinimized: axMinimized,
                windowID: windowID,
                onScreenWindowIDs: onScreenWindowIDs()
            ) {
                return true
            }
            try? await Task.sleep(for: .milliseconds(delayMs))
        }
        return false
    }

    @MainActor
    private static func minimizeApplication(
        pid: pid_t,
        expectedBundleID: String?,
        blockedBundleIdentifiers: Set<String> = []
    ) async throws {
        guard let app = NSRunningApplication(processIdentifier: pid),
              !app.isTerminated,
              expectedBundleID == nil || app.bundleIdentifier == expectedBundleID else {
            throw GlideError.changed
        }
        if isBundleBlocked(app.bundleIdentifier, in: blockedBundleIdentifiers) {
            throw GlideError.blockedApp
        }
        let resolved: (window: GlideWindow, element: AXUIElement)
        do {
            resolved = try GlideWindow.resolve(pid: pid)
        } catch GlideError.changed {
            let appElement = AXUIElementCreateApplication(pid)
            AXUIElementSetMessagingTimeout(appElement, 0.25)
            let windows: [AXUIElement] = GlideWindow.queryWindowsWakingIfEmpty(
                query: {
                    var raw: CFTypeRef?
                    guard AXUIElementCopyAttributeValue(appElement, kAXWindowsAttribute as CFString, &raw) == .success,
                          let list = raw as? [AXUIElement] else { return [] }
                    return list
                },
                wake: { GlideAccessibility.wakeElectronIfNeeded(pid: pid) }
            )
            var roles: [String?] = []
            var minimizedFlags: [Bool?] = []
            for window in windows {
                var role: CFTypeRef?
                var minAttr: CFTypeRef?
                let roleOK = AXUIElementCopyAttributeValue(window, kAXRoleAttribute as CFString, &role) == .success
                let minOK = AXUIElementCopyAttributeValue(window, kAXMinimizedAttribute as CFString, &minAttr) == .success
                roles.append(roleOK ? role as? String : nil)
                minimizedFlags.append(minOK ? minAttr as? Bool : nil)
            }
            if firstMinimizedWindowIndex(roles: roles, minimized: minimizedFlags) != nil {
                return
            }
            throw GlideError.unresolved
        }
        let window = resolved.window
        let element = resolved.element
        if AXUIElementSetAttributeValue(element, kAXMinimizedAttribute as CFString, kCFBooleanTrue) == .success,
           await confirmMinimized(element: element, windowID: window.id, polls: 12, delayMs: 50) {
            return
        }
        var minButtonRef: CFTypeRef?
        if AXUIElementCopyAttributeValue(element, kAXMinimizeButtonAttribute as CFString, &minButtonRef) == .success,
           let minButtonRef, CFGetTypeID(minButtonRef) == AXUIElementGetTypeID() {
            let minButton = unsafeDowncast(minButtonRef, to: AXUIElement.self)
            if AXUIElementPerformAction(minButton, kAXPressAction as CFString) == .success,
               await confirmMinimized(element: element, windowID: window.id, polls: 6, delayMs: 40) {
                return
            }
        }
        if let control = try? await GlideAccessibility.findMinimizeControl(in: window, appName: app.localizedName ?? "") {
            if AXUIElementPerformAction(control.ref, kAXPressAction as CFString) == .success,
               await confirmMinimized(element: element, windowID: window.id, polls: 4, delayMs: 40) {
                return
            }
            let click = GlideStep.Action.click(control.center, count: 1)
            try? await GlideInput.post(click, in: window)
            if await confirmMinimized(element: element, windowID: window.id, polls: 4, delayMs: 40) {
                return
            }
            try? await GlideInput.postForegroundFallback(click, in: window, windowElement: element)
            if await confirmMinimized(element: element, windowID: window.id, polls: 6, delayMs: 50) {
                return
            }
        }
        throw GlideError.unresolved
    }

    // Keep the remainder verbatim, including case, spaces and punctuation in text to enter.
    static func launchParts(in input: String, applications: [Application] = []) -> (app: String, followUp: String)? {
        guard input.rangeOfCharacter(from: .controlCharacters) == nil,
              let lead = input.prefixMatch(of: /^\s*(?:请帮我|帮我|请|(?i:please\s+))?(?:打开|启动|(?i:open\s+|launch\s+))\s*/)
        else { return nil }
        let body = String(input[lead.range.upperBound...])
        let connector = /(?:[，,]\s*)?(?:并且|然后|接着|并|(?i:\s+(?:and then|and|then)\s+))|[，,]/
        if let match = namedApp(in: body, applications: applications) {
            let tail = body[match.range.upperBound...]
            let start = tail.prefixMatch(of: connector)?.range.upperBound ?? tail.startIndex
            var goal = tail[start...].trimmingCharacters(in: .whitespaces)
            if goal.hasPrefix("的"), goal.count >= 2 {
                goal.removeFirst()
                goal = goal.trimmingCharacters(in: .whitespaces)
            }
            guard !goal.isEmpty else { return nil }
            return (String(lead.0) + body[match.range], goal)
        }
        // Match known web sites before keyword splitting so site names containing "翻译" stay intact.
        if let webMatch = matchWebSitePrefix(in: body) {
            let tail = body[webMatch.range.upperBound...]
            let start = tail.prefixMatch(of: connector)?.range.upperBound ?? tail.startIndex
            let goal = tail[start...].trimmingCharacters(in: .whitespaces)
            if !goal.isEmpty {
                return (String(lead.0) + body[webMatch.range], goal)
            }
        }
        // The application catalog may still be warming up. Split only on explicit UI instructions.
        let boundary = body.dropFirst().firstMatch(of: /(?=(?:搜索|搜一下|查一下|翻译|输入|点击|找到|查找)\s*\S)/)?.range
        let join = body.firstMatch(of: connector)?.range
        guard let split = [join, boundary].compactMap({ $0 }).min(by: { $0.lowerBound < $1.lowerBound }) else { return nil }
        let app = String(lead.0) + body[..<split.lowerBound]
        let goal = body[split.upperBound...].trimmingCharacters(in: .whitespaces)
        guard !goal.isEmpty, parse(app) != nil else { return nil }
        return (app, goal)
    }

    static func firstApp(in input: String) -> Self? {
        launchParts(in: input).flatMap { parse($0.app) }
    }

    static func task(
        in input: String,
        applications: [Application],
        frontmostBundleID: String? = nil,
        canOpenURL: (URL) -> Bool = { NSWorkspace.shared.urlForApplication(toOpen: $0) != nil },
        directoryLookup: (FileManager.SearchPathDirectory) -> URL? = {
            FileManager.default.urls(for: $0, in: .userDomainMask).first
        }
    ) -> WindowTask? {
        guard input.rangeOfCharacter(from: .controlCharacters) == nil else { return nil }
        if let parts = launchParts(in: input, applications: applications), let app = parse(parts.app) {
            if case .application(let name) = app {
                let normalizedName = InstalledApplicationCatalog.matchKey(for: name)
                if systemSettingsAliases.contains(normalizedName) {
                    if let paneURL = settingsPaneURL(for: parts.followUp, canOpen: canOpenURL) {
                        return (.settingsPane(paneURL), "")
                    }
                    // Open System Settings cleanly instead of navigating panes by blind clicks.
                    return (.application(name), "")
                }
                if finderAliases.contains(normalizedName),
                   let folderURL = finderFolderURL(for: parts.followUp, directoryLookup: directoryLookup) {
                    return (.folder(folderURL), "")
                }
                if !hasLocalApplication(named: name, in: applications),
                   let web = webTask(forSite: name, goal: parts.followUp) {
                    return web
                }
            }
            return (app, parts.followUp)
        }
        if let app = parse(input) {
            if case .application(let name) = app {
                let normalizedName = InstalledApplicationCatalog.matchKey(for: name)
                for alias in systemSettingsAliases where normalizedName.hasPrefix(alias) && normalizedName != alias {
                    let remainder = String(normalizedName.dropFirst(alias.count))
                    if let paneURL = settingsPaneURL(for: remainder, canOpen: canOpenURL) {
                        return (.settingsPane(paneURL), "")
                    }
                    return (.application(alias), "")
                }
                if !hasLocalApplication(named: name, in: applications),
                   let web = webTask(forSite: name, goal: "") {
                    return web
                }
            }
            return (app, "")
        }

        if let preferred = preferredPlaybackApplication(
            for: input, frontmostBundleID: frontmostBundleID, applications: applications
        ), let pid = preferred.pid {
            return (.running(pid, preferred.bundleID), input.trimmingCharacters(in: .whitespacesAndNewlines))
        }

        // An implicit reference can only bind an already running process, never start one.
        let body = input.replacing(/^((?:请帮我|帮我|请)?(?:在|用)|(?i:in\s+))\s*/, with: "")
        if let match = namedApp(in: body, applications: applications), let pid = match.app.pid {
            let goal = String(body[match.range.upperBound...]).replacing(/^\s*(?:里|中)?[，,：:]?\s*/, with: "")
            guard !goal.isEmpty else { return nil }
            return (.running(pid, match.app.bundleID), goal)
        }
        if body != input, let webMatch = matchWebSitePrefix(in: body) {
            let siteName = String(body[webMatch.range])
            let goal = String(body[webMatch.range.upperBound...]).replacing(/^\s*(?:里|中|上)?[，,：:]?\s*/, with: "")
            if !hasLocalApplication(named: siteName, in: applications),
               goal.contains(/^(?:请帮我|帮我|请)?(?:搜索|搜一下|查一下|查|查找|翻译|(?i:search\s+for|search|look\s+up|translate))/),
               let web = webTask(forSite: siteName, goal: goal) {
                return web
            }
        }
        let trailingTrim = CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "。.!！?？"))
        let cleaned = input.trimmingCharacters(in: trailingTrim)
        let allowsTrailingApp = cleaned.contains(/然后|并|接着|(?i:\s+(?:then|and)\s+)/)
            || cleaned.contains(/^(?:请帮我|帮我|请|(?i:please\s+))?(?:最小化|(?i:minimize\s+))/)
        let allowsTypo = cleaned.contains(/(?:最小化|(?i:minimize))\s*[A-Za-z0-9]+$/)
        guard allowsTrailingApp,
              !cleaned.contains(/搜索|输入|查找|找到|点击|(?i:\b(?:search|type|find|click)\b)/),
              let match = namedApp(in: cleaned, applications: applications, atEnd: true, allowsTypo: allowsTypo), let pid = match.app.pid
        else { return nil }
        return (.running(pid, match.app.bundleID), cleaned[..<match.range.lowerBound].trimmingCharacters(in: .whitespaces))
    }

    static func windowTasks(in input: String, applications: [Application] = []) -> [WindowTask] {
        let boundary = /[，,、；;。]?\s*(?:然后|接着|之后|再)\s*(?=打开|启动)|,?\s+(?i:(?:and )?then\s+(?=open |launch ))/
        let parts = input.split(separator: boundary, omittingEmptySubsequences: false)
        guard parts.count > 1, input.rangeOfCharacter(from: .controlCharacters) == nil else { return [] }
        var tasks: [WindowTask] = []
        for part in parts {
            let trimmed = part.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, trimmed.count(where: { "\"“”「」".contains($0) }).isMultiple(of: 2),
                  let task = task(in: trimmed, applications: applications) else { return [] }
            tasks.append(task)
        }
        return tasks
    }

    static func parse(_ input: String) -> Self? {
        guard input.rangeOfCharacter(from: .controlCharacters) == nil else { return nil }
        let punctuation = CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "。.!！?？"))
        let text = InstalledApplicationCatalog.matchKey(for: input).trimmingCharacters(in: punctuation)
        guard text.count <= 80,
              let match = text.wholeMatch(of: /(?:请帮我|帮我|请|please\s+)?(?:打开|启动|open\s+|launch\s+)\s*(.+)/)
        else { return nil }
        let name = match.1.trimmingCharacters(in: .whitespaces)
        if name.wholeMatch(of: /(?:默认)?(?:浏览器|网页)|(?:the\s+)?(?:default\s+)?browser/) != nil { return .defaultBrowser }
        guard !name.isEmpty, !name.contains(/[\/:，,;；"“”「」]|然后|并且|并|接着|\s+(?:and|then)\s+/) else { return nil }
        return .application(name)
    }

    @MainActor
    func perform(
        blockedBundleIdentifiers: Set<String> = [],
        onLaunched: (NSRunningApplication) throws -> Void
    ) async throws -> Bool {
        try Task.checkCancellation()
        try GlideInput.checkSecureInput()
        let id: String
        switch self {
        case .application(let name):
            guard let app = await Self.resolveApplication(named: name) else { return false }
            if Self.isBundleBlocked(app.bundleIdentifier, in: blockedBundleIdentifiers) {
                throw GlideError.blockedApp
            }
            guard Self.canAutoLaunch(bundleIdentifier: app.bundleIdentifier) else { return false }
            id = app.bundleIdentifier
        case .defaultBrowser:
            guard let probe = URL(string: "https://example.com"),
                  let appURL = NSWorkspace.shared.urlForApplication(toOpen: probe),
                  let bundle = Bundle(url: appURL)?.bundleIdentifier else { throw GlideError.launch }
            if Self.isBundleBlocked(bundle, in: blockedBundleIdentifiers) {
                throw GlideError.blockedApp
            }
            id = bundle
        case .webURL(let url):
            guard url.scheme?.lowercased() == "https", url.host != nil,
                  let browserURL = NSWorkspace.shared.urlForApplication(toOpen: url) else { throw GlideError.launch }
            if let browserBundle = Bundle(url: browserURL)?.bundleIdentifier,
               Self.isBundleBlocked(browserBundle, in: blockedBundleIdentifiers) {
                throw GlideError.blockedApp
            }
            try Task.checkCancellation()
            try GlideInput.checkSecureInput()
            let config = NSWorkspace.OpenConfiguration()
            let app = try await NSWorkspace.shared.open([url], withApplicationAt: browserURL, configuration: config)
            try Task.checkCancellation()
            Self.unminimizeIfNeeded(pid: app.processIdentifier)
            try onLaunched(app)
            return true
        case .settingsPane(let url):
            if Self.isBundleBlocked(Self.systemSettingsBundleID, in: blockedBundleIdentifiers) {
                throw GlideError.blockedApp
            }
            guard url.scheme?.lowercased() == "x-apple.systempreferences",
                  NSWorkspace.shared.urlForApplication(toOpen: url) != nil else { throw GlideError.launch }
            try Task.checkCancellation()
            try GlideInput.checkSecureInput()
            let config = NSWorkspace.OpenConfiguration()
            let app = try await NSWorkspace.shared.open(url, configuration: config)
            try Task.checkCancellation()
            Self.unminimizeIfNeeded(pid: app.processIdentifier)
            try onLaunched(app)
            return true
        case .folder(let url):
            if Self.isBundleBlocked("com.apple.finder", in: blockedBundleIdentifiers) {
                throw GlideError.blockedApp
            }
            guard url.isFileURL else { throw GlideError.launch }
            try Task.checkCancellation()
            try GlideInput.checkSecureInput()
            let config = NSWorkspace.OpenConfiguration()
            let app = try await NSWorkspace.shared.open(url, configuration: config)
            try Task.checkCancellation()
            Self.unminimizeIfNeeded(pid: app.processIdentifier)
            try onLaunched(app)
            return true
        case .running(let pid, let bundle):
            if Self.isBundleBlocked(bundle, in: blockedBundleIdentifiers) {
                throw GlideError.blockedApp
            }
            guard let app = NSRunningApplication(processIdentifier: pid), !app.isTerminated,
                  app.bundleIdentifier == bundle else { throw GlideError.changed }
            try onLaunched(app)
            return true
        }
        try Task.checkCancellation()
        try GlideInput.checkSecureInput()
        guard let app = await AppModel.launchInstalledApplication(bundleIdentifier: id, activates: false),
              app.bundleIdentifier == id else { throw GlideError.launch }
        try Task.checkCancellation()
        try onLaunched(app)
        for _ in 0..<30 {
            try Task.checkCancellation()
            if app.isTerminated { break }
            if app.isFinishedLaunching {
                Self.unminimizeIfNeeded(pid: app.processIdentifier)
                return true
            }
            try await Task.sleep(for: .milliseconds(50))
        }
        throw GlideError.launch
    }

    static func firstMinimizedWindowIndex(roles: [String?], minimized: [Bool?]) -> Int? {
        for index in 0..<min(roles.count, minimized.count) {
            if roles[index] == kAXWindowRole, minimized[index] == true {
                return index
            }
        }
        return nil
    }

    private static func unminimizeIfNeeded(pid: pid_t) {
        if (try? GlideWindow.resolve(pid: pid)) != nil { return }
        let appElement = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(appElement, 0.35)
        var rawWindows: CFTypeRef?
        guard AXUIElementCopyAttributeValue(appElement, kAXWindowsAttribute as CFString, &rawWindows) == .success,
              let windows = rawWindows as? [AXUIElement] else { return }
        var roles: [String?] = []
        var minimizedFlags: [Bool?] = []
        roles.reserveCapacity(windows.count)
        minimizedFlags.reserveCapacity(windows.count)
        for window in windows {
            var role: CFTypeRef?
            var minimized: CFTypeRef?
            let roleOK = AXUIElementCopyAttributeValue(window, kAXRoleAttribute as CFString, &role) == .success
            let minOK = AXUIElementCopyAttributeValue(window, kAXMinimizedAttribute as CFString, &minimized) == .success
            roles.append(roleOK ? role as? String : nil)
            minimizedFlags.append(minOK ? minimized as? Bool : nil)
        }
        guard let index = firstMinimizedWindowIndex(roles: roles, minimized: minimizedFlags) else { return }
        _ = AXUIElementSetAttributeValue(windows[index], kAXMinimizedAttribute as CFString, kCFBooleanFalse)
    }
}
