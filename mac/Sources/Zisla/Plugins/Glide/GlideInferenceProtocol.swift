import Foundation
import os.lock

enum GlideNetworkConfiguration {
    private static let values = OSAllocatedUnfairLock(initialState: (url: "", enabled: false))

    static func set(proxyURL: String, enabled: Bool) {
        values.withLock { $0 = (proxyURL, enabled) }
    }

    static var current: (url: String, enabled: Bool) {
        values.withLock { $0 }
    }
}

enum GlideGemma {
    struct Receipt: Codable, Equatable, Sendable {
        let bytes: Int64
        let sha256: String
    }

    static let name = "Zisla Glider · Gemma 4 E2B · Apple Neural Engine"
    static let filename = "zisla-glider-gemma-4-E2B_coreai_4k.litertlm"
    private static let upstreamFilename = "gemma-4-E2B-skyfall_coreai_4k.litertlm"
    static let bytes: Int64 = 3_193_123_456
    static let sha256 = "205e18aeb786ebbc435af080a42545948f90e974969baae90482993c3fc57278"
    static let downloadURLs: [String] = {
        let modelscope = "https://modelscope.cn/models/wzz6423/zisla-glider/resolve/master/" + filename + "?view=false"
        let huggingFace = "https://huggingface.co/wzz6423/zisla-glider/resolve/8852a832151a7ce362f47158166c4313e94f5d89/" + upstreamFilename
        return Locale.current.region?.identifier == "CN" ? [modelscope, huggingFace] : [huggingFace, modelscope]
    }()

    static func receiptURL(in root: URL) -> URL {
        root.appendingPathComponent(filename + ".receipt.json")
    }

    static func expectedArtifact(in root: URL) -> (bytes: Int64, sha256: String) {
        let url = receiptURL(in: root)
        if let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey]),
           values.isRegularFile == true, values.isSymbolicLink != true,
           let data = try? Data(contentsOf: url),
           let receipt = try? JSONDecoder().decode(Receipt.self, from: data),
           receipt.bytes > 0,
           receipt.sha256.count == 64 {
            return (receipt.bytes, receipt.sha256.lowercased())
        }
        return (bytes, sha256)
    }

    static func isInstalled(in root: URL) -> Bool {
        let file = root.appendingPathComponent(filename)
        guard let values = try? file.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey]),
              values.isRegularFile == true, values.isSymbolicLink != true else {
            return false
        }
        let attributes = try? FileManager.default.attributesOfItem(atPath: file.path)
        return attributes?[.size] as? Int64 == expectedArtifact(in: root).bytes
    }
}

struct GlideInferenceRequest: Codable, Sendable {
    struct Element: Codable, Equatable, Sendable {
        let id: Int
        let role: String
        let label: String
        let x: Int
        let y: Int
        var inputFrame: CGRect?

        static func uniqueClickIndex(named name: String, in elements: [Self]) -> Int? {
            let matches = elements.indices.filter { index in
                let element = elements[index]
                return element.label == name && ["AXButton", "AXLink", "AXTab", "AXRow", "AXCell", "AXOutlineRow",
                                                  "AXIncrementor", "AXGroup", "AXStaticText"].contains(element.role)
            }
            return matches.count == 1 ? matches[0] : nil
        }
    }

    let task: String
    let app: String
    let bundleID: String
    let elements: [Element]
    let image: URL
    let done: [String]
    var searchOrigin: CGPoint?
    var screenUnchanged: Bool? = nil

    struct Plan {
        let goal: String
        var query: String?

        // A click's position in the user's sequence matters even when a label repeats.
        var orderedClicks: [String]? {
            var chain = goal[...]
            if let query {
                let prefix = "search for \"\(query)\" then "
                guard chain.hasPrefix(prefix) else { return nil }
                chain = chain.dropFirst(prefix.count)
            }
            let steps = chain.split(separator: /(?i:\s+(?:and )?then\s+)/)
            guard steps.count > 1 || (query != nil && !steps.isEmpty) else { return nil }
            let clicks = steps.compactMap { step in
                step.wholeMatch(of: /(?i:click)\s+(.+)/).map { "click \($0.1)" }
            }
            return clicks.count == steps.count ? clicks : nil
        }

        func remainingClicks(after done: [String]) -> ArraySlice<String>? {
            guard let orderedClicks else { return nil }
            var history = done[...]
            if let query {
                guard let index = done.lastIndex(of: "type \"\(query)\"") else { return nil }
                history = done[(index + 1)...]
                if history.first?.lowercased() == "press return" { history = history.dropFirst() }
            }
            guard orderedClicks.starts(with: history) else { return nil }
            return orderedClicks.dropFirst(history.count)
        }
    }

    // GliderCore tracks completed searches and clicks using English verbs. Keep labels and payloads verbatim.
    var plan: Plan? {
        guard task.rangeOfCharacter(from: .controlCharacters) == nil,
              task.contains(/^(?:搜索|搜一下|点击|(?i:search for)\s+)/) else { return Plan(goal: task) }
        let boundary = /(?:[，,]\s*)?(?:然后|接着|并且|并|再)\s*(?=点击)|[，,]\s*(?=点击)|(?i:\s+(?:and then|then|and)\s+(?=click\s))/
        var parts = task.split(separator: boundary).map { $0.trimmingCharacters(in: .whitespaces) }
        if parts.count == 1, task.contains(/^(?i:search for)\s+/) { return Plan(goal: task) }
        var query: String?
        if let search = parts.first?.wholeMatch(of: /(?:搜索|搜一下|(?i:search for)\s+)\s*(.*)/) {
            var text = String(search.1).trimmingCharacters(in: .whitespaces)
            if text.wholeMatch(of: /「.+」|“.+”|".+"/) != nil {
                text = String(text.dropFirst().dropLast())
            }
            guard !text.isEmpty, !text.contains(/["“”「」]|然后|接着|并且|[，；;]/) else { return nil }
            query = text
            parts[0] = "search for \"\(text)\""
        }
        let goal = parts.map { part in
            if let click = part.wholeMatch(of: /点击\s*(.+)/) { return "click \(click.1)" }
            return part
        }.joined(separator: " then ")
        return Plan(goal: goal, query: query)
    }
}

struct GlideInferenceReply: Codable, Sendable {
    let step: String?
    let history: String
    var complete = false
    var replacingQuery: String?
}

extension GlideInferenceRequest {
    enum DecomposedStep: Equatable, Sendable {
        case click(String)
        case find(String)
        case key(String)
    }

    static let allowedDecomposedKeys: Set<String> = [
        "cmd+m", "cmd+w", "cmd+s", "cmd+z", "cmd+f", "cmd+a", "escape",
    ]

    private static let textInputRoles: Set<String> = [
        "AXTextField", "AXTextArea", "AXSearchField", "AXComboBox",
    ]

    private static let undoChineseVerbs: [(verb: String, allowedTokens: [String])] = [
        ("删除", ["删", "删除"]),
        ("移除", ["移除", "移掉"]),
        ("清空", ["清空"]),
        ("清除", ["清除"]),
        ("卸载", ["卸载"]),
        ("退群", ["退群", "退出群"]),
        ("解散", ["解散"]),
        ("拉黑", ["拉黑"]),
        ("屏蔽", ["屏蔽"]),
        ("举报", ["举报"]),
        ("重置", ["重置"]),
        ("取消", ["取消"]),
    ]

    private static let undoEnglishVerbs: Set<String> = [
        "delete", "remove", "trash", "erase", "clear", "reset", "unsubscribe",
        "block", "leave", "quit", "unlike", "unfavorite", "unstar", "unpin", "cancel",
    ]

    private static let rankingStopWords: Set<String> = [
        "the", "and", "for", "of", "in", "on", "to", "a", "an", "my", "this", "that", "it",
        "open", "find", "click", "press", "select", "play", "view", "enter", "search",
        "group", "channel", "project", "file", "page", "item", "list",
    ]

    static func isSearchField(role: String, label: String) -> Bool {
        if role == "AXSearchField" { return true }
        guard role == "AXTextField" || role == "AXComboBox" else { return false }
        let lowered = label.lowercased()
        return lowered.contains("搜索") || lowered.contains("查找") || lowered.contains("search")
    }

    struct TextRegion: Equatable, Sendable {
        let text: String
        let x: Int
        let y: Int
    }

    enum VisualMatchMode: Equatable, Sendable {
        case click
        case find
        case searchTrigger
    }

    static func isSearchButton(role: String, label: String) -> Bool {
        guard role == "AXButton" else { return false }
        let normalized = label.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return normalized.count <= 16 && (normalized.hasPrefix("搜索") || normalized.hasPrefix("查找")
            || normalized == "search" || normalized.hasPrefix("search "))
    }

    static func isSearchTriggerClick(_ entry: String) -> Bool {
        guard entry.hasPrefix("click ") else { return false }
        return isSearchButton(role: "AXButton", label: String(entry.dropFirst("click ".count)))
    }

    func isSearchInput(x: Int, y: Int) -> Bool {
        let point = CGPoint(x: x, y: y)
        if elements.contains(where: { $0.inputFrame?.contains(point) == true }) { return true }
        // Custom search bars may expose only the text we just typed, with no AX field.
        guard let searchOrigin, done.contains(where: { $0.hasPrefix("type ") }) else { return false }
        return abs(point.y - searchOrigin.y) <= 20 && abs(point.x - searchOrigin.x) <= 180
    }

    static func isNavigationHistoryEntry(_ entry: String) -> Bool {
        entry.hasPrefix("nav: ") || entry == "press Escape" || entry.hasPrefix("scroll ")
    }

    static func nonSearchClickCount(in done: [String]) -> Int {
        done.count { $0.hasPrefix("click ") && !isSearchTriggerClick($0) && !$0.hasPrefix("nav: ") }
    }

    static func completedStepCount(in done: [String]) -> Int {
        done.count { entry in
            if isNavigationHistoryEntry(entry) { return false }
            if entry.hasPrefix("click ") { return !isSearchTriggerClick(entry) }
            if entry.hasPrefix("press ") { return entry.lowercased() != "press return" }
            return false
        }
    }

    static func navigationRecoveryCount(in done: [String]) -> Int {
        done.count { $0.hasPrefix("nav: ") || $0 == "press Escape" }
    }

    static func isWindowCloseControl(role: String, label: String, x: Int, y: Int, task: String) -> Bool {
        let loweredTask = task.lowercased()
        guard !loweredTask.contains("关闭"), !loweredTask.contains("close") else { return false }
        if role == "AXCloseButton" { return true }
        let normalized = label.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if ["关闭", "关闭窗口", "close", "close window"].contains(normalized) { return true }
        guard !textInputRoles.contains(role),
              !["AXRow", "AXCell", "AXOutlineRow", "AXLink", "AXTab"].contains(role) else { return false }
        return x <= 30 && y <= 40
    }

    static func isNavigationRecoveryControl(role: String, label: String) -> Bool {
        guard role != "AXCloseButton", !textInputRoles.contains(role) else { return false }
        let normalized = label.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !normalized.isEmpty, normalized.count <= 16 else { return false }
        if ["关闭", "删除", "移除", "清空", "close", "delete", "remove", "clear"]
            .contains(where: { normalized.contains($0) }) { return false }
        let exact: Set<String> = [
            "收起", "返回", "后退", "退回", "显示边栏", "展开边栏", "侧边栏", "主页", "首页",
            "back", "collapse", "return", "sidebar", "show sidebar", "home",
        ]
        return exact.contains(normalized)
    }

    static func isUnaskedUndoControl(label: String, role: String, task: String) -> Bool {
        guard !textInputRoles.contains(role) else { return false }
        if undoChineseVerbs.contains(where: { entry in
            label.contains(entry.verb) && !entry.allowedTokens.contains(where: { task.contains($0) })
        }) {
            return true
        }
        let labelWords = Set(asciiWords(label))
        let taskWords = Set(asciiWords(task))
        return labelWords.contains { word in
            undoEnglishVerbs.contains(word) && !taskWords.contains(word)
        }
    }

    static func isPrematureCompletion(task: String, done: [String]) -> Bool {
        guard let last = done.last(where: { !$0.isEmpty }) else { return true }
        let loweredTask = task.lowercased()
        let taskWords = Set(asciiWords(task))
        let asksForSelection = ["打开", "进入", "播放", "点击", "点开", "选择", "查看", "找到", "查找"]
            .contains { loweredTask.contains($0) }
            || !taskWords.isDisjoint(with: ["open", "click", "select", "play", "view", "enter", "find"])
        guard asksForSelection else { return false }
        if last.hasPrefix("type ") { return true }
        if last.lowercased() == "press return" { return true }
        return isSearchTriggerClick(last)
    }

    static func hasFindMatch(label: String, query: String) -> Bool {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        let text = label.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if text == trimmed.lowercased() { return true }
        if ["未找到", "没有找到", "无匹配", "没有匹配", "no results", "no matches", "nothing found"]
            .contains(where: text.hasPrefix) { return false }
        let queryBigrams = cjkBigrams(trimmed)
        let queryTokens = asciiWords(trimmed).filter { $0.count >= 2 && !rankingStopWords.contains($0) }
        if !queryBigrams.isEmpty || !queryTokens.isEmpty {
            if !queryBigrams.isEmpty && !cjkBigrams(label).isDisjoint(with: queryBigrams) {
                return true
            }
            if !queryTokens.isEmpty {
                let labelWords = asciiWords(label)
                return queryTokens.contains { token in
                    labelWords.contains { $0 == token || (token.count >= 3 && $0.hasPrefix(token)) }
                }
            }
            return false
        }
        return label.range(of: trimmed, options: [.caseInsensitive, .diacriticInsensitive]) != nil
    }

    static func findMatchScore(label: String, query: String) -> Int {
        let trimmedLabel = label.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedLabel.isEmpty, !trimmedQuery.isEmpty,
              hasFindMatch(label: trimmedLabel, query: trimmedQuery) else { return 0 }
        let loweredLabel = trimmedLabel.lowercased()
        let loweredQuery = trimmedQuery.lowercased()
        let queryBigrams = cjkBigrams(trimmedQuery)
        let labelBigrams = cjkBigrams(trimmedLabel)
        let matchedBigrams = queryBigrams.intersection(labelBigrams).count
        let queryTokens = asciiWords(trimmedQuery).filter { $0.count >= 2 && !rankingStopWords.contains($0) }
        let labelWords = asciiWords(trimmedLabel)
        let matchedTokens = queryTokens.count { token in
            labelWords.contains { $0 == token || (token.count >= 3 && $0.hasPrefix(token)) }
        }
        var score = matchedBigrams * 12 + matchedTokens * 8
        let hasFeatures = !queryBigrams.isEmpty || !queryTokens.isEmpty
        if hasFeatures && matchedBigrams == queryBigrams.count && matchedTokens == queryTokens.count {
            score += 100
        }
        if loweredLabel == loweredQuery {
            score += 80
        } else if loweredLabel.contains(loweredQuery) {
            score += 40
        }
        if let firstBigram = leadingCJKBigram(trimmedQuery), loweredLabel.hasPrefix(firstBigram) {
            score += 20
        } else if let firstToken = queryTokens.first, loweredLabel.hasPrefix(firstToken) {
            score += 20
        }
        score -= min(trimmedLabel.count, 120) / 15
        return max(1, score)
    }

    static func bestRankedFindMatch(query: String, in candidates: [Element]) -> Element? {
        var best: (element: Element, score: Int)?
        for candidate in candidates {
            let score = findMatchScore(label: candidate.label, query: query)
            guard score > 0 else { continue }
            if let current = best, score <= current.score { continue }
            best = (candidate, score)
        }
        return best?.element
    }

    static func bestVisualTextMatch(
        for target: String,
        mode: VisualMatchMode,
        done: [String],
        task: String,
        in regions: [TextRegion]
    ) -> TextRegion? {
        let trimmedTarget = target.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedTarget.isEmpty else { return nil }
        let loweredTarget = trimmedTarget.lowercased()
        let targetBigrams = cjkBigrams(trimmedTarget)
        let targetTokens = asciiWords(trimmedTarget).filter { $0.count >= 2 && !rankingStopWords.contains($0) }

        var best: (region: TextRegion, score: Int)?
        for region in regions {
            let text = region.text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty,
                  (0...999).contains(region.x),
                  (0...999).contains(region.y),
                  !isAlreadyClicked(label: text, done: done),
                  !isUnaskedUndoControl(label: text, role: "AXButton", task: task),
                  !isWindowCloseControl(role: "AXButton", label: text, x: region.x, y: region.y, task: task)
            else { continue }
            let lowered = text.lowercased()
            let score: Int
            switch mode {
            case .searchTrigger:
                if ["搜索", "search", "查找", "搜索框", "搜索栏"].contains(lowered) {
                    score = 30
                } else if isSearchButton(role: "AXButton", label: text) {
                    score = 18
                } else {
                    score = 0
                }
                guard score > 0 else { continue }
            case .click:
                var candidate = 0
                if lowered == loweredTarget {
                    candidate = 40
                } else if lowered.contains(loweredTarget)
                            || (text.count >= 2 && loweredTarget.contains(lowered)) {
                    candidate = 24
                } else {
                    let bigramHits = cjkBigrams(text).intersection(targetBigrams).count
                    let textWords = Set(asciiWords(text))
                    let tokenHits = targetTokens.count { token in
                        textWords.contains(token) || (token.count >= 3 && lowered.contains(token))
                    }
                    candidate = bigramHits * 12 + tokenHits * 10
                }
                candidate -= min(text.count, 40) / 8
                guard candidate >= 12 else { continue }
                score = candidate
            case .find:
                let candidate = findMatchScore(label: text, query: trimmedTarget)
                guard candidate > 0 else { continue }
                score = candidate
            }
            if let current = best, score <= current.score { continue }
            best = (TextRegion(text: text, x: region.x, y: region.y), score)
        }
        return best?.region
    }

    static func shortenedSearchQuery(from query: String) -> String? {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        // Split mixed CJK/ASCII queries into contiguous script runs first so compound names relax safely.
        var cjkRuns: [String] = []
        var asciiRuns: [String] = []
        var current = ""
        var currentIsCJK: Bool?
        func flush() {
            guard !current.isEmpty, let isCJKRun = currentIsCJK else { return }
            if isCJKRun { cjkRuns.append(current) } else { asciiRuns.append(current) }
            current = ""
            currentIsCJK = nil
        }
        for ch in trimmed {
            if isCJK(ch) {
                if currentIsCJK == false { flush() }
                current.append(ch)
                currentIsCJK = true
            } else if ch.isASCII && (ch.isLetter || ch.isNumber) {
                if currentIsCJK == true { flush() }
                current.append(ch)
                currentIsCJK = false
            } else {
                flush()
            }
        }
        flush()

        var candidate: String?
        if !cjkRuns.isEmpty && !asciiRuns.isEmpty {
            candidate = cjkRuns.first(where: { $0.count >= 2 }) ?? asciiRuns.first(where: { $0.count >= 3 })
        } else {
            let parts = trimmed.split(whereSeparator: \.isWhitespace).map(String.init)
            if parts.count >= 2 {
                let significant = parts.filter { word in
                    let lowered = word.lowercased()
                    return word.count >= 3 && !rankingStopWords.contains(lowered)
                }
                candidate = significant.first
            }
        }
        guard let candidate,
              candidate != trimmed,
              let range = trimmed.range(of: candidate, options: [.caseInsensitive, .diacriticInsensitive]) else {
            return nil
        }
        let verbatim = String(trimmed[range])
        return verbatim == trimmed ? nil : verbatim
    }

    private static func leadingCJKBigram(_ text: String) -> String? {
        let chars = Array(text)
        guard chars.count >= 2 else { return nil }
        for i in 0..<(chars.count - 1) where isCJK(chars[i]) && isCJK(chars[i + 1]) {
            return String([chars[i], chars[i + 1]])
        }
        return nil
    }

    static func shortlistedCandidates(
        task: String,
        query: String,
        done: [String],
        elements: [Element],
        excludeTextFields: Bool = false,
        excludeSearchButtons: Bool = false,
        limit: Int = 51
    ) -> [Element] {
        guard limit > 0 else { return [] }
        let queryBigrams = cjkBigrams(query)
        let queryTokens = asciiWords(query).filter { $0.count >= 2 && !rankingStopWords.contains($0) }
        let filtered = elements.enumerated().filter { _, element in
            let searchField = isSearchField(role: element.role, label: element.label)
            if excludeTextFields && textInputRoles.contains(element.role) { return false }
            if excludeSearchButtons && isSearchButton(role: element.role, label: element.label) { return false }
            // Never drop a search field just because a search button sharing the same label was clicked.
            if !searchField && isAlreadyClicked(label: element.label, done: done) { return false }
            if isUnaskedUndoControl(label: element.label, role: element.role, task: task) { return false }
            if isWindowCloseControl(role: element.role, label: element.label, x: element.x, y: element.y, task: task) {
                return false
            }
            return true
        }
        var searchSlots: [(index: Int, element: Element)] = []
        var others: [(index: Int, score: Int, element: Element)] = []
        for (index, element) in filtered {
            if !excludeTextFields,
               isSearchField(role: element.role, label: element.label)
                || isSearchButton(role: element.role, label: element.label) {
                searchSlots.append((index, element))
            } else {
                let score = relevanceScore(
                    label: element.label,
                    taskBigrams: queryBigrams,
                    taskTokens: queryTokens
                )
                others.append((index, score, element))
            }
        }
        let pinned = Array(searchSlots.prefix(min(4, limit)))
        let remainingBudget = limit - pinned.count
        let rankedOthers = others.sorted { lhs, rhs in
            if lhs.score != rhs.score { return lhs.score > rhs.score }
            return lhs.index < rhs.index
        }.prefix(remainingBudget)
        return pinned.map(\.element) + rankedOthers.map(\.element)
    }

    static func decomposePrompt(task: String) -> String {
        """
        Convert a user desktop instruction into 1 or 2 UI steps separated by |.
        Syntax:
        - click <short button/tab label copied verbatim from Input>
        - find <core target name copied verbatim from Input, without verbs or generic category words>
        - key <cmd+m|cmd+w|cmd+s|cmd+z|cmd+f|cmd+a|escape>
        Rules:
        1. Never put a full sentence after click.
        2. For "<verb><tab/list>的<items>" or "<verb> my <tab/list> <items>", ALWAYS split into: click <tab/list> | click <verb>.
        3. For "<action1>并<action2>" or "<action1> and <action2>", split into 2 steps (use key cmd+m for minimize/最小化, key cmd+w for close/关闭, key cmd+s for save/保存).
        4. Never translate words between Chinese and English. Output ONLY the steps line.

        Input: 导出归档的文件
        Output: click 归档 | click 导出

        Input: 打印我收藏的表格
        Output: click 我收藏 | click 打印

        Input: 查看最近下载的文档
        Output: click 最近下载 | click 查看

        Input: export my starred files
        Output: click starred | click export

        Input: 暂停下载任务并最小化
        Output: click 暂停 | key cmd+m

        Input: pause download and minimize
        Output: click pause | key cmd+m

        Input: 找到星河的频道并打开
        Output: find 星河

        Input: 搜索项目青松并打开
        Output: find 青松

        Input: find the channel Blue Sky and open it
        Output: find Blue Sky

        Input: 点击设置
        Output: click 设置

        Input: \(task)
        Output:
        """
    }

    static func parseDecomposedSteps(_ raw: String, task: String) -> [DecomposedStep] {
        guard raw.utf8.count <= 512 else { return [] }
        var lines = raw
            .split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        if let first = lines.first?.lowercased(), ["```", "```text", "```json"].contains(first) {
            lines.removeFirst()
            if lines.last == "```" { lines.removeLast() }
        }
        guard var line = lines.first,
              !line.isEmpty,
              line.rangeOfCharacter(from: .controlCharacters) == nil else { return [] }
        if let prefix = line.prefixMatch(of: /^(?i:steps\s*:|output\s*:|步骤\s*[：:])\s*/) {
            line.removeFirst(prefix.0.count)
        }
        let parts = line.split(separator: "|", omittingEmptySubsequences: false)
            .map { $0.trimmingCharacters(in: .whitespaces) }
        guard (1...3).contains(parts.count) else { return [] }
        var steps: [DecomposedStep] = []
        for part in parts {
            if let match = part.wholeMatch(of: /(?i:key)\s+([a-z0-9+]+)/) {
                let combo = String(match.1).lowercased()
                guard allowedDecomposedKeys.contains(combo) else { return [] }
                steps.append(.key(combo))
                continue
            }
            let isClick: Bool
            var phrase: String
            if let match = part.wholeMatch(of: /(?i:click)\s+(.+)/) {
                isClick = true
                phrase = String(match.1)
            } else if let match = part.wholeMatch(of: /(?i:find)\s+(.+)/) {
                isClick = false
                phrase = String(match.1)
            } else {
                return []
            }
            phrase = phrase.trimmingCharacters(in: .whitespaces)
            if phrase.wholeMatch(of: /「.+」|“.+”|".+"/) != nil {
                phrase = String(phrase.dropFirst().dropLast()).trimmingCharacters(in: .whitespaces)
            }
            guard !phrase.isEmpty,
                  phrase.count <= 128,
                  phrase.rangeOfCharacter(from: .controlCharacters.union(.newlines)) == nil,
                  let range = task.range(of: phrase, options: [.caseInsensitive, .diacriticInsensitive]) else {
                return []
            }
            // Keep the user's exact slice so model output cannot inject altered targets or search terms.
            let verbatim = String(task[range])
            steps.append(isClick ? .click(verbatim) : .find(verbatim))
        }
        return steps
    }

    private static func isAlreadyClicked(label: String, done: [String]) -> Bool {
        done.contains { entry in
            entry == "click \(label)" || entry.hasPrefix("click \(label) (")
                || entry == "nav: click \(label)" || entry.hasPrefix("nav: click \(label) (")
        }
    }

    private static func asciiWords(_ text: String) -> [String] {
        String(text.lowercased().map { $0.isASCII && ($0.isLetter || $0.isNumber) ? $0 : " " })
            .split(separator: " ", omittingEmptySubsequences: true)
            .map(String.init)
    }

    private static func cjkBigrams(_ text: String) -> Set<String> {
        let chars = Array(text)
        guard chars.count >= 2 else { return [] }
        var result = Set<String>()
        for i in 0..<(chars.count - 1) where isCJK(chars[i]) && isCJK(chars[i + 1]) {
            result.insert(String([chars[i], chars[i + 1]]))
        }
        return result
    }

    private static func isCJK(_ character: Character) -> Bool {
        guard let scalar = character.unicodeScalars.first, character.unicodeScalars.count == 1 else { return false }
        return (0x4E00...0x9FFF).contains(scalar.value) || (0x3400...0x4DBF).contains(scalar.value)
    }

    private static func relevanceScore(
        label: String,
        taskBigrams: Set<String>,
        taskTokens: [String]
    ) -> Int {
        var score = 0
        if !taskBigrams.isEmpty {
            let labelBigrams = cjkBigrams(label)
            score += labelBigrams.intersection(taskBigrams).count * 10
        }
        if !taskTokens.isEmpty {
            let loweredLabel = label.lowercased()
            let labelWords = Set(asciiWords(label))
            for token in taskTokens {
                if labelWords.contains(token) {
                    score += 10
                } else if token.count >= 3, loweredLabel.contains(token) {
                    score += 6
                }
            }
        }
        return score
    }
}
