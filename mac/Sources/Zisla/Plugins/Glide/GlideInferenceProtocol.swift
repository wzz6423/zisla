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

    static let name = "Zisla Glider · Qwen3-VL 2B · Metal"
    static let filename = "zisla-glider-qwen3vl-2b-v35_q4km.zip"
    static let displaySize = "1.93 GB"
    static let bytes: Int64 = 1_926_811_176
    static let sha256 = "db71ae270d678425d8d74fd87920823b30fdc91168f4b0ca492a4ba98487aad6"
    static let legacyFilename = "zisla-glider-gemma-4-E2B_coreai_4k.litertlm"
    static let legacyBytes: Int64 = 3_193_123_456
    static let legacySHA256 = "205e18aeb786ebbc435af080a42545948f90e974969baae90482993c3fc57278"
    static let downloadURLs: [String] = downloadURLs(isMainlandChina: Locale.current.region?.identifier == "CN")

    static func downloadURLs(isMainlandChina: Bool) -> [String] {
        let modelscope = "https://modelscope.cn/models/wzz6423/zisla-glider/resolve/master/" + filename + "?view=false"
        let huggingFace = "https://huggingface.co/wzz6423/zisla-glider/resolve/main/" + filename
        return isMainlandChina ? [modelscope, huggingFace] : [huggingFace, modelscope]
    }

    static func receiptURL(in root: URL) -> URL {
        receiptURL(in: root, for: filename)
    }

    static func receiptURL(in root: URL, for targetFilename: String) -> URL {
        root.appendingPathComponent(targetFilename + ".receipt.json")
    }

    private static func readReceipt(in root: URL, for targetFilename: String) -> (bytes: Int64, sha256: String)? {
        let url = receiptURL(in: root, for: targetFilename)
        guard let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey]),
              values.isRegularFile == true, values.isSymbolicLink != true,
              let data = try? Data(contentsOf: url),
              let receipt = try? JSONDecoder().decode(Receipt.self, from: data),
              receipt.bytes > 0,
              receipt.sha256.count == 64 else {
            return nil
        }
        return (receipt.bytes, receipt.sha256.lowercased())
    }

    private static func isRegularFile(at url: URL, expectedBytes: Int64) -> Bool {
        guard expectedBytes > 0,
              let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey]),
              values.isRegularFile == true, values.isSymbolicLink != true else {
            return false
        }
        let attributes = try? FileManager.default.attributesOfItem(atPath: url.path)
        return attributes?[.size] as? Int64 == expectedBytes
    }

    static func expectedArtifact(in root: URL) -> (bytes: Int64, sha256: String) {
        readReceipt(in: root, for: filename) ?? (bytes, sha256)
    }

    static func installedArtifact(in root: URL) -> (url: URL, filename: String, bytes: Int64, sha256: String, isLegacy: Bool)? {
        let currentExpected = expectedArtifact(in: root)
        let currentFile = root.appendingPathComponent(filename)
        if isRegularFile(at: currentFile, expectedBytes: currentExpected.bytes) {
            return (currentFile, filename, currentExpected.bytes, currentExpected.sha256, false)
        }
        let legacyExpected = readReceipt(in: root, for: legacyFilename) ?? (legacyBytes, legacySHA256)
        let legacyFile = root.appendingPathComponent(legacyFilename)
        if isRegularFile(at: legacyFile, expectedBytes: legacyExpected.bytes) {
            return (legacyFile, legacyFilename, legacyExpected.bytes, legacyExpected.sha256, true)
        }
        return nil
    }

    static func isInstalled(in root: URL) -> Bool {
        installedArtifact(in: root) != nil
    }
}

enum GlideModelPackValidation {
    struct Manifest: Codable, Equatable, Sendable {
        let format: String
        let model: String
        let mmproj: String
    }

    static let expectedFormat = "glider-llama-gguf-v1"
    static let zipMagic: [UInt8] = [0x50, 0x4B, 0x03, 0x04]
    static let ggufMagic: [UInt8] = [0x47, 0x47, 0x55, 0x46]

    static func hasZipMagic(_ data: Data) -> Bool {
        data.count >= 4 && Array(data.prefix(4)) == zipMagic
    }

    static func hasZipMagic(at url: URL) -> Bool {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return false }
        defer { try? handle.close() }
        guard let head = try? handle.read(upToCount: 4) else { return false }
        return hasZipMagic(head)
    }

    /// Accepts only flat, safe filenames so archive extraction cannot escape the destination directory.
    static func validateFlatEntryName(_ raw: String) -> String? {
        guard !raw.isEmpty, raw.count <= 128,
              raw != ".", raw != "..",
              !raw.contains("/"), !raw.contains("\\"), !raw.contains(".."), !raw.contains(":"),
              raw.rangeOfCharacter(from: .controlCharacters) == nil else {
            return nil
        }
        return raw
    }

    static func validateManifest(_ data: Data, fileSizes: [String: Int64]) -> Manifest? {
        guard let manifest = try? JSONDecoder().decode(Manifest.self, from: data),
              manifest.format == expectedFormat,
              let model = validateFlatEntryName(manifest.model),
              let mmproj = validateFlatEntryName(manifest.mmproj),
              model != mmproj,
              model.hasSuffix(".gguf"),
              mmproj.hasSuffix(".gguf"),
              let modelSize = fileSizes[model], modelSize >= 1024,
              let mmprojSize = fileSizes[mmproj], mmprojSize >= 1024 else {
            return nil
        }
        return Manifest(format: manifest.format, model: model, mmproj: mmproj)
    }
}

enum GlideChatPrompt {
    /// Converts legacy Gemma `<|turn>...<turn|>` prompts emitted by GliderCore into Qwen3-VL ChatML turns.
    static func normalizeToChatML(_ prompt: String) -> String {
        if prompt.contains("<|im_start|>") {
            return prompt
        }
        guard prompt.contains("<|turn>") else {
            return "<|im_start|>user\n\(prompt)<|im_end|>\n<|im_start|>assistant\n"
        }
        if prompt.hasPrefix("<|turn>system\n"), !prompt.contains("<|turn>user\n") {
            let body = prompt
                .replacingOccurrences(of: "<|turn>system\n", with: "")
                .replacingOccurrences(of: "<turn|>\n", with: "")
                .replacingOccurrences(of: "<turn|>", with: "")
            return "<|im_start|>user\n\(body)<|im_end|>\n<|im_start|>assistant\n"
        }
        var output = prompt
            .replacingOccurrences(of: "<|turn>system\n", with: "<|im_start|>system\n")
            .replacingOccurrences(of: "<|turn>user\n", with: "<|im_start|>user\n")
            .replacingOccurrences(of: "<|turn>model\n", with: "<|im_start|>assistant\n")
            .replacingOccurrences(of: "<turn|>\n", with: "<|im_end|>\n")
            .replacingOccurrences(of: "<turn|>", with: "<|im_end|>")
        if !output.hasSuffix("<|im_start|>assistant\n") {
            output += "<|im_start|>assistant\n"
        }
        return output
    }
}

enum GlideWindowButton: String, Sendable {
    case close = "AXCloseButton"
    case minimize = "AXMinimizeButton"

    static func requestsClose(_ task: String) -> Bool {
        task.contains(/关闭(?:当前|这个)?窗口|(?i:\bclose\s+(?:(?:the|this)\s+)?(?:current\s+)?window\b)/)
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
        var isSelected: Bool? = nil
        var isFocused: Bool? = nil
        var frame: CGRect? = nil

        static func uniqueClickIndex(named name: String, in elements: [Self]) -> Int? {
            let matches = elements.indices.filter { index in
                let element = elements[index]
                return element.label == name && ["AXButton", "AXLink", "AXTab", "AXRow", "AXCell", "AXOutlineRow",
                                                 "AXIncrementor", "AXGroup", "AXStaticText", "AXMinimizeButton",
                                                 "AXUnknown"].contains(element.role)
            }
            return matches.count == 1 ? matches[0] : nil
        }
    }

    enum Mode: String, Codable, Sendable {
        case step
        case predict
    }

    let task: String
    let app: String
    let bundleID: String
    let elements: [Element]
    let image: URL?
    let done: [String]
    var searchOrigin: CGPoint?
    var screenUnchanged: Bool? = nil
    var mode: Mode? = nil
    var languageCode: String? = nil
    var recentCommands: [String]? = nil
    var selectedRect: CGRect? = nil
    var selectedLabel: String? = nil
    var playbackStillPaused: Bool? = nil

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
            let quoted = text.wholeMatch(of: /「.+」|“.+”|".+"/) != nil
            if quoted {
                text = String(text.dropFirst().dropLast())
            }
            guard !text.isEmpty, !text.contains(/["“”「」]/) else { return nil }
            // A verb inside the query is literal unless a separate action follows it.
            if parts.count == 1, !quoted,
               let next = text.firstMatch(of: /.+?(?:然后|接着|并且|并|再|之后|[，,]|(?=.{1,4}(?:这个|这些|该)))\s*(.+)$/),
               Self.asksForSelection(String(next.1)) { return Plan(goal: task) }
            guard quoted || !text.contains(/然后|接着|并且|[，；;]/) else { return nil }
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
    var prediction: String? = nil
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

    static func allowsShortcut(_ key: String, in task: String) -> Bool {
        guard key.hasPrefix("cmd+") else { return true }
        return task.lowercased().matches(of: /(?:^|[^a-z0-9+])(?:cmd\+|command\+|⌘)([a-z])(?![a-z0-9+])/).contains {
            key == "cmd+" + $0.1
        }
    }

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

    static func isPureCloseWindowRequest(_ task: String) -> Bool {
        let trailing = CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "。.!！?？"))
        let cleaned = task.trimmingCharacters(in: trailing)
        guard !cleaned.isEmpty,
              cleaned.wholeMatch(
                  of: /^(?:请帮我|帮我|请|(?i:please\s+))?(?:关闭(?:当前|这个|此)?(?:的?窗口)?|(?i:close\s+(?:(?:the|this|current)\s+)?window))$/
              ) != nil else {
            return false
        }
        return cleaned.contains("窗口") || cleaned.lowercased().contains("window")
    }

    static func isPureMinimizeRequest(_ task: String) -> Bool {
        let trailing = CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "。.!！?？"))
        let cleaned = task.trimmingCharacters(in: trailing)
        guard !cleaned.isEmpty,
              cleaned.prefixMatch(of: /^(?:请帮我|帮我|请|(?i:please\s+))?(?:最小化|(?i:minimize)(?:\s+|$))/) != nil else {
            return false
        }
        return !cleaned.contains(/打开|启动|关闭|播放|暂停|停止|搜索|查找|找到|点击|输入|切换|然后|并|接着|(?i:\b(?:open|launch|close|play|pause|stop|search|find|click|type|switch|and|then)\b)/)
    }

    static func isWindowCloseControl(role: String, label: String, x: Int, y: Int, task: String) -> Bool {
        if role == GlideWindowButton.close.rawValue { return !GlideWindowButton.requestsClose(task) }
        if role == GlideWindowButton.minimize.rawValue { return false }
        let normalized = label.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if ["最小化", "minimize", "最小化窗口", "minimize window"].contains(normalized) { return false }
        let loweredTask = task.lowercased()
        guard !loweredTask.contains("关闭"), !loweredTask.contains("close") else { return false }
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

    static func isPlayerChromeToggle(role: String, label: String, task: String) -> Bool {
        guard !textInputRoles.contains(role) else { return false }
        let normalized = label.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !normalized.isEmpty else { return false }
        let loweredTask = task.lowercased()
        let taskWords = Set(asciiWords(task))
        let allowsMode = ["模式", "循环", "随机", "顺序", "洗牌", "mode", "repeat", "shuffle", "loop", "autoplay"]
            .contains { loweredTask.contains($0) }
            || !taskWords.isDisjoint(with: ["mode", "repeat", "shuffle", "loop", "autoplay"])
        if allowsMode { return false }
        let chineseTerms = ["播放模式", "单曲循环", "列表循环", "顺序播放", "随机播放", "心动模式", "循环播放", "单曲播放", "洗牌"]
        if chineseTerms.contains(where: { normalized.contains($0) }) { return true }
        let englishPhrases = ["play mode", "playback mode", "auto play", "autoplay"]
        if englishPhrases.contains(where: { normalized.contains($0) }) { return true }
        let labelWords = Set(asciiWords(label))
        return !labelWords.isDisjoint(with: ["repeat", "shuffle", "loop"])
    }

    static let knownMusicBundleIDs: Set<String> = [
        "com.tencent.qqmusicmac",
        "com.netease.163music",
        "com.apple.music",
        "com.spotify.client",
        "com.kugou.mac",
        "com.kuwo.mac",
    ]

    static func isKnownMusicBundle(_ bundleID: String) -> Bool {
        knownMusicBundleIDs.contains(bundleID.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())
    }

    static func isKnownMusicApp(bundleID: String, appName: String) -> Bool {
        if isKnownMusicBundle(bundleID) { return true }
        let name = appName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !name.isEmpty else { return false }
        return ["music", "音乐", "spotify", "itunes", "podcast", "播客", "iina", "vlc", "quicktime"]
            .contains { name.contains($0) }
    }

    static func isMediaControlCommand(_ task: String) -> Bool {
        if isPlaybackRequest(task) { return true }
        let lowered = task.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let exactChinese: Set<String> = ["暂停", "暂停播放", "停止播放", "继续播放", "下一首", "上一首", "切歌"]
        if exactChinese.contains(lowered) { return true }
        return lowered.wholeMatch(of: /^(?:pause|stop|resume|next|previous)(?:\s+(?:playback|music|song|track))?$/) != nil
    }

    static func hasAnyPlaybackControl(in elements: [Element], visualRegions: [TextRegion] = []) -> Bool {
        if GlideMediaPlaybackState.detect(in: elements) != .unknown { return true }
        let transportTerms: Set<String> = ["上一首", "下一首", "暂停", "暂停播放", "previous", "next", "pause", "pause playback"]
        for elem in elements where !textInputRoles.contains(elem.role) {
            if isPlayerChromeToggle(role: elem.role, label: elem.label, task: "") { continue }
            let verb = collectionVerb(in: elem.label)
            if verb == "播放" || verb == "play" { return true }
            let norm = elem.label.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if GlideMediaPlaybackState.isPlayLabel(norm) || transportTerms.contains(norm) { return true }
        }
        for region in visualRegions {
            if isPlayerChromeToggle(role: "AXButton", label: region.text, task: "") { continue }
            let verb = collectionVerb(in: region.text)
            if verb == "播放" || verb == "play" { return true }
            let norm = region.text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if GlideMediaPlaybackState.isPlayLabel(norm) || transportTerms.contains(norm) { return true }
        }
        return false
    }

    static func calculatorSteps(in task: String) -> [String]? {
        let trimmed = task.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.rangeOfCharacter(from: .controlCharacters) == nil else { return nil }
        guard let match = trimmed.wholeMatch(
            of: /^(?:请帮我|帮我|请)?(?:计算|算一下|求|(?i:calculate|compute))?\s*([\d.\s+\-*\/×÷加减乘除乘以除以加上减去]+?)\s*(?:等于多少|等于|=|[？?。.!！])?$/
        ) else { return nil }
        var expr = String(match.1)
        expr = expr
            .replacingOccurrences(of: "乘以", with: "×")
            .replacingOccurrences(of: "除以", with: "÷")
            .replacingOccurrences(of: "加上", with: "+")
            .replacingOccurrences(of: "减去", with: "-")
            .replacingOccurrences(of: "乘", with: "×")
            .replacingOccurrences(of: "除", with: "÷")
            .replacingOccurrences(of: "加", with: "+")
            .replacingOccurrences(of: "减", with: "-")
            .replacingOccurrences(of: "*", with: "×")
            .replacingOccurrences(of: "/", with: "÷")
            .replacingOccurrences(of: " ", with: "")
        let allowed = Set("0123456789.+-×÷")
        let operators = Set("+-×÷")
        guard !expr.isEmpty, expr.count <= 24, expr.allSatisfy({ allowed.contains($0) }),
              expr.contains(where: { operators.contains($0) }),
              expr.contains(where: { $0.isASCII && $0.isNumber }),
              let first = expr.first, let last = expr.last,
              !operators.contains(first), !operators.contains(last) else { return nil }
        return expr.map(String.init) + ["="]
    }

    static func createAndWritePayload(in task: String) -> String? {
        let trimmed = task.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.rangeOfCharacter(from: .controlCharacters) == nil else { return nil }
        guard let match = trimmed.wholeMatch(
            of: /^(?:请帮我|帮我|请)?(?:新建|创建)(?:一条|一个|新)?(?:笔记|备忘录|文档|草稿)(?:并|然后|接着|[，,])?\s*(?:写上|写入|写|输入|内容为?)\s*(.+)$/
        ) else { return nil }
        var payload = String(match.1).trimmingCharacters(in: .whitespacesAndNewlines)
        if payload.wholeMatch(of: /「.+」|“.+”|".+"/) != nil {
            payload = String(payload.dropFirst().dropLast()).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        guard !payload.isEmpty, payload.count <= 128, task.contains(payload) else { return nil }
        return payload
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

    private static func asksForSelection(_ task: String) -> Bool {
        let loweredTask = task.lowercased()
        let taskWords = Set(asciiWords(task))
        return ["打开", "进入", "播放", "点击", "点开", "选择", "查看", "找到", "查找"]
            .contains { loweredTask.contains($0) }
            || !taskWords.isDisjoint(with: ["open", "click", "select", "play", "view", "enter", "find"])
    }

    static func isPrematureCompletion(task: String, done: [String]) -> Bool {
        guard let last = done.last(where: { !$0.isEmpty }) else { return true }
        guard asksForSelection(task) else { return false }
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

    private static func isNavigationSectionMismatch(label: String, target: String) -> Bool {
        let normalizedLabel = label.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let normalizedTarget = target.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard normalizedLabel != normalizedTarget else { return false }
        let cjkPrefixes = ["最近", "本地", "历史"]
        if cjkPrefixes.contains(where: { normalizedLabel.hasPrefix($0) && !normalizedTarget.contains($0) }) {
            return true
        }
        let cjkSuffixes = ["列表", "记录", "历史", "管理"]
        if cjkSuffixes.contains(where: { normalizedLabel.hasSuffix($0) && !normalizedTarget.contains($0) }) {
            return true
        }
        let labelWords = Set(asciiWords(normalizedLabel))
        let targetWords = Set(asciiWords(normalizedTarget))
        let englishMarkers: Set<String> = ["recent", "recently", "history", "playlist", "list"]
        return englishMarkers.contains { labelWords.contains($0) && !targetWords.contains($0) }
    }

    static func uniqueDirectElement(
        for target: String,
        in candidates: [Element],
        isSectionNavigation: Bool = false
    ) -> Element? {
        let normalized = target.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard normalized.count >= 2 else { return nil }

        let targetHasAction = ["播放", "play", "暂停", "pause", "删除", "delete", "下载", "download"]
            .contains { normalized.contains($0) }
        let eligible = isSectionNavigation
            ? candidates.filter { candidate in
                let label = candidate.label.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                let isBottomTransport = candidate.y >= 700
                    && (GlideMediaPlaybackState.isPlayLabel(label)
                        || ["暂停", "暂停播放", "pause", "下一首", "上一首", "next", "previous"].contains(label))
                if isBottomTransport { return false }
                if !targetHasAction {
                    return !label.contains("播放") && !label.contains("play")
                }
                return !GlideMediaPlaybackState.isPlayLabel(label)
            }
            : candidates

        let exact = eligible.filter {
            $0.label.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == normalized
        }
        if exact.count == 1 { return exact[0] }
        if isSectionNavigation, exact.count > 1 {
            let nonStatic = exact.filter { $0.role != "AXStaticText" }
            if nonStatic.count == 1 { return nonStatic[0] }
            let pool = nonStatic.isEmpty ? exact : nonStatic
            let sidebar = pool.filter { $0.x <= 250 }
            if sidebar.count == 1, pool.contains(where: { $0.x > 250 }) {
                return sidebar[0]
            }
        }

        // Window controls often expose only the verb, without the object in the user's instruction.
        if let intent = normalized.wholeMatch(of: /(.+?)(?:(?:当前|这个)?窗口|\s+(?:(?:the|this)\s+)?(?:current\s+)?window)/) {
            let buttons = eligible.filter {
                GlideWindowButton(rawValue: $0.role) != nil && $0.label.lowercased() == intent.1
            }
            if buttons.count == 1 { return buttons[0] }
        }
        if normalized == "最小化" || normalized.hasPrefix("最小化")
            || normalized == "minimize" || normalized.hasPrefix("minimize ") {
            let minimizeRoles: Set<String> = ["AXMinimizeButton", "AXButton", "AXUnknown"]
            let buttons = eligible.filter { candidate in
                let label = candidate.label.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                return minimizeRoles.contains(candidate.role) && (label == "最小化" || label == "minimize")
            }
            if buttons.count == 1 { return buttons[0] }
        }

        let isPureASCII = normalized.allSatisfy(\.isASCII)
        let prefixed = eligible.filter { candidate in
            let label = candidate.label.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if isPureASCII {
                return label == normalized || label.hasPrefix(normalized + " ")
            }
            return label.hasPrefix(normalized)
        }
        if prefixed.count == 1 { return prefixed[0] }

        if isSectionNavigation || normalized.contains("的") {
            let contained = eligible.filter { candidate in
                let label = candidate.label.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                return label.count >= 2 && normalized.contains(label)
            }
            if contained.count == 1 { return contained[0] }
            if isSectionNavigation {
                let normStripped = normalized.replacingOccurrences(of: "的", with: "")
                if normStripped.count >= 2 {
                    let possessive = eligible.filter { candidate in
                        let label = candidate.label
                            .replacing(/\s*(?:[·•]\s*\d+|[(（]\s*\d+\s*[首项条个]?\s*[)）]|\s+\d+)$/, with: "")
                            .trimmingCharacters(in: .whitespacesAndNewlines)
                            .lowercased()
                        let labelStripped = label.replacingOccurrences(of: "的", with: "")
                        return labelStripped == normStripped
                    }
                    if possessive.count == 1 { return possessive[0] }
                }
                let countStrippedMatches = eligible.filter { candidate in
                    let label = candidate.label
                        .replacing(/\s*(?:[·•]\s*\d+|[(（]\s*\d+\s*[首项条个]?\s*[)）]|\s+\d+)$/, with: "")
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                        .lowercased()
                    return label.count >= 2
                        && !GlideMediaPlaybackState.isPlayLabel(label)
                        && !["更多", "more"].contains(label)
                        && normalized.contains(label)
                }
                if countStrippedMatches.count == 1 { return countStrippedMatches[0] }
            }
        }
        return nil
    }

    static func remainingActionTarget(task: String, done: [String]) -> String? {
        let clickedLabels = done.compactMap { entry -> String? in
            guard entry.hasPrefix("click "), !isSearchTriggerClick(entry) else { return nil }
            let raw = String(entry.dropFirst("click ".count))
            let base = raw.range(of: " (").map { String(raw[..<$0.lowerBound]) } ?? raw
            let trimmed = base.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : trimmed
        }
        guard clickedLabels.count == 1, let rawClicked = clickedLabels.first else { return nil }
        let clicked = rawClicked
            .replacing(/\s*(?:[·•]\s*\d+|[(（]\s*\d+\s*[首项条个]?\s*[)）]|\s+\d+)$/, with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clicked.isEmpty else { return nil }

        let trimmedTask = task.trimmingCharacters(in: .whitespacesAndNewlines)
        var anchorRange = trimmedTask.range(of: clicked, options: [.caseInsensitive, .diacriticInsensitive])
        if anchorRange == nil, let separator = clicked.range(of: "的") {
            let section = String(clicked[..<separator.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
            if section.count >= 2 {
                anchorRange = trimmedTask.range(of: section, options: [.caseInsensitive, .diacriticInsensitive])
            }
        }
        if anchorRange == nil {
            let strippedDe = clicked.replacingOccurrences(of: "的", with: "")
            if strippedDe != clicked, strippedDe.count >= 2 {
                anchorRange = trimmedTask.range(of: strippedDe, options: [.caseInsensitive, .diacriticInsensitive])
            }
        }
        if anchorRange == nil {
            let strippedWo = clicked.replacing(/^(?:我的|我)/, with: "")
            if strippedWo != clicked, strippedWo.count >= 2 {
                anchorRange = trimmedTask.range(of: strippedWo, options: [.caseInsensitive, .diacriticInsensitive])
            }
        }
        guard let anchorRange else { return nil }

        var prefix = String(trimmedTask[..<anchorRange.lowerBound])
            .trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(.punctuationCharacters))

        for filler in ["帮我", "请", "麻烦", "please ", "help me "] {
            if prefix.lowercased().hasPrefix(filler) {
                prefix = String(prefix.dropFirst(filler.count))
                    .trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(.punctuationCharacters))
            }
        }
        for trailing in [" my", " the", " a", " an"] {
            if prefix.lowercased().hasSuffix(trailing) {
                prefix = String(prefix.dropLast(trailing.count))
                    .trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(.punctuationCharacters))
            }
        }
        guard prefix.count >= 2, prefix.count <= 16 else { return nil }
        let loweredPrefix = prefix.lowercased()
        if clicked.lowercased() == loweredPrefix || loweredPrefix.hasPrefix(clicked.lowercased()) {
            return nil
        }

        let pureNavigationVerbs: Set<String> = [
            "点击", "点", "点开", "按", "按下", "选择", "打开", "进入", "切换", "切换到", "前往", "去", "到",
            "找到", "查找", "搜索",
            "click", "tap", "press", "select", "open", "enter", "go", "go to", "switch", "switch to",
            "find", "search",
        ]
        return pureNavigationVerbs.contains(loweredPrefix) ? nil : prefix
    }

    static func collectionVerb(in label: String) -> String? {
        var name = label.trimmingCharacters(in: .whitespacesAndNewlines)
        // Strip leading OCR icon glyphs (e.g. play triangles or bullets) before matching collection verbs.
        while let first = name.first, !first.isLetter && !first.isNumber {
            name.removeFirst()
        }
        name = name
            .replacing(/\s*(?:[·•]\s*\d+|[(（]\s*\d+\s*[首项条个]?\s*[)）]|\d+\s*[首项条个]?)$/, with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        let verb: String?
        if name.hasPrefix("全部") {
            verb = String(name.dropFirst(2))
        } else if name.hasSuffix("全部") {
            verb = String(name.dropLast(2))
        } else if name.hasSuffix(" all") {
            verb = String(name.dropLast(4))
        } else {
            verb = nil
        }
        let cleaned = verb?.trimmingCharacters(in: .whitespacesAndNewlines)
        return cleaned?.isEmpty == false ? cleaned : nil
    }

    static func targetsCollection(action: String, task: String, done: [String]) -> Bool {
        guard completedStepCount(in: done) == 1,
              let click = done.last(where: { $0.hasPrefix("click ") && !isSearchTriggerClick($0) }),
              !isUnaskedUndoControl(label: action, role: "AXButton", task: "") else { return false }
        var section = String(click.dropFirst("click ".count))
            .replacing(/\s*(?:[·•]\s*\d+|[(（]\s*\d+\s*[首项条个]?\s*[)）]|\s+\d+)$/, with: "")
        if section.count >= 3, section.hasSuffix("的") {
            section = String(section.dropLast())
        }
        let goal = task.lowercased()
        let sectionLower = section.lowercased()
        let strippedSection = sectionLower.replacingOccurrences(of: "的", with: "")
        let strippedWo = sectionLower.replacing(/^(?:我的|我)/, with: "")
        let matchKey: String
        let range: Range<String.Index>
        if let direct = goal.range(of: sectionLower) {
            matchKey = section
            range = direct
        } else if strippedSection != sectionLower, strippedSection.count >= 2, let relaxed = goal.range(of: strippedSection) {
            matchKey = strippedSection
            range = relaxed
        } else if strippedWo != sectionLower, strippedWo.count >= 2, let relaxed = goal.range(of: strippedWo) {
            matchKey = strippedWo
            range = relaxed
        } else {
            return false
        }
        guard section.count >= 2,
              let verb = remainingActionTarget(task: goal, done: ["click \(matchKey)"]),
              verb == action.lowercased() || verb == action.lowercased() + "我" else { return false }
        let items = goal[range.upperBound...]
        if items.contains(/第|这|那|当前|选中|首|末|最后|[一二三四五六七八九十\d]/) {
            return false
        }
        if items.hasPrefix("的") {
            return !items.isEmpty
        }
        if items.hasPrefix("里") || items.hasPrefix("中") {
            return true
        }
        if items.isEmpty && isPlaybackRequest(task) {
            return true
        }
        return goal[..<range.lowerBound].hasSuffix(" my ") && items.wholeMatch(of: /\s+[a-z]+s/) != nil
    }

    static func isAlreadyInSection(
        _ section: String,
        actionTarget: String,
        task: String,
        elements: [Element],
        visualRegions: [TextRegion]
    ) -> Bool {
        let sec = section.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard sec.count >= 2 else { return false }
        func matchesSection(_ raw: String) -> Bool {
            let norm = raw
                .replacing(/\s*(?:[·•]\s*\d+|[(（]\s*\d+\s*[首项条个]?\s*[)）]|\s+\d+)$/, with: "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .lowercased()
            if norm == sec { return true }
            return norm.hasSuffix(sec) && norm.count <= sec.count + 2 && norm.hasPrefix("我")
        }
        let sectionActive = elements.contains { elem in
            (elem.isSelected == true && matchesSection(elem.label))
                || (elem.x >= 200 && elem.y <= 260 && matchesSection(elem.label))
        } || visualRegions.contains { region in
            region.x >= 200 && region.y <= 260 && matchesSection(region.text)
        }
        let actionLower = actionTarget.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let hasCollectionButton = elements.contains { collectionVerb(in: $0.label) == actionLower }
            || visualRegions.contains { collectionVerb(in: $0.text) == actionLower }
        return sectionActive && hasCollectionButton && targetsCollection(action: actionTarget, task: task, done: ["click \(section)"])
    }

    static func hasPerformedPlaybackAction(in done: [String]) -> Bool {
        done.contains { entry in
            guard entry.hasPrefix("click ") else { return false }
            let raw = String(entry.dropFirst("click ".count))
            let label = raw.range(of: " (").map { String(raw[..<$0.lowerBound]) } ?? raw
            return GlideMediaPlaybackState.isPlayLabel(label)
                || collectionVerb(in: label) == "播放"
                || collectionVerb(in: label) == "play"
        }
    }

    static func bestVisualTextMatch(
        for target: String,
        mode: VisualMatchMode,
        done: [String],
        task: String,
        in regions: [TextRegion],
        preferSidebar: Bool = false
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
                  !isPlayerChromeToggle(role: "AXButton", label: text, task: task),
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
                guard !isNavigationSectionMismatch(label: text, target: trimmedTarget) else { continue }
                var candidate = 0
                if lowered == loweredTarget {
                    candidate = 40
                } else if lowered.hasPrefix(loweredTarget) {
                    candidate = 30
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
            if let current = best {
                let isBetterSidebarTie = preferSidebar
                    && score == current.score
                    && region.x <= 250
                    && current.region.x > 250
                if score < current.score || (score == current.score && !isBetterSidebarTie) {
                    continue
                }
            }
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
            if isPlayerChromeToggle(role: element.role, label: element.label, task: task) { return false }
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
        Rules:
        1. Never put a full sentence after click.
        2. For "<verb><tab/list>的<items>" or "<verb> my <tab/list> <items>", ALWAYS split into: click <tab/list> | click <verb>.
        3. For "<action1>并<action2>" or "<action1> and <action2>", split into 2 steps using visible controls, never shortcuts.
        4. Never translate words between Chinese and English. Output ONLY the steps line.

        Input: 导出归档的文件
        Output: click 归档 | click 导出

        Input: 导出我归档的文件
        Output: click 我归档 | click 导出

        Input: 分享我置顶的笔记
        Output: click 我置顶 | click 分享

        Input: 打印我收藏的表格
        Output: click 我收藏 | click 打印

        Input: 查看最近下载的文档
        Output: click 最近下载 | click 查看

        Input: print my starred notes
        Output: click starred | click print

        Input: export my starred files
        Output: click starred | click export

        Input: 冻结编辑并折叠
        Output: click 冻结 | click 折叠

        Input: expand the panel and pin it
        Output: click expand | click pin

        Input: 找到竹林QA的目录里并打开
        Output: find 竹林QA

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
                guard allowedDecomposedKeys.contains(combo), allowsShortcut(combo, in: task) else { return [] }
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
            var verbatim = String(task[range])
            // Drop trailing Chinese possessive particle merged by BPE tokenization when more text follows.
            if verbatim.count >= 3, verbatim.hasSuffix("的"), range.upperBound < task.endIndex {
                verbatim = String(verbatim.dropLast())
            }
            steps.append(isClick ? .click(verbatim) : .find(verbatim))
        }
        let bareGenericVerbs: Set<String> = [
            "打开", "点击", "点", "点开", "进入", "切换",
            "open", "click", "tap", "press",
        ]
        if steps.count == 1, case .click(let label) = steps[0],
           bareGenericVerbs.contains(label.lowercased()) {
            let trimmedTask = task.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmedTask.count > label.count {
                if let prefixRange = trimmedTask.range(
                    of: label, options: [.anchored, .caseInsensitive, .diacriticInsensitive]
                ) {
                    let remainder = String(trimmedTask[prefixRange.upperBound...])
                        .trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(.punctuationCharacters))
                    let demonstrativePrefix = /^(?:这个|那个|这里|那里|它|此|(?i:this|that|it|here|there)(?![a-z0-9]))/
                    if (2...24).contains(remainder.count),
                       !remainder.contains(/然后|接着|并且|并|(?i:\s+(?:and|then)\s+)/),
                       remainder.prefixMatch(of: demonstrativePrefix) == nil {
                        return [.click(remainder)]
                    }
                }
                return []
            }
        }
        // The model sometimes returns only the collection and omits the verb that precedes it.
        if steps.count == 1, case .click(let label) = steps[0],
           let action = remainingActionTarget(task: task, done: ["click \(label)"]) {
            steps.append(.click(action))
        }
        // Fix backwards verb-first decompositions like "click 播放 | click 喜欢" for collection requests.
        if steps.count == 2,
           case .click(let first) = steps[0],
           case .click(let second) = steps[1],
           !task.contains(/然后|接着|并且|并|(?i:\s+(?:and|then)\s+)/),
           remainingActionTarget(task: task, done: ["click \(second)"])?.lowercased() == first.lowercased(),
           targetsCollection(action: first, task: task, done: ["click \(second)"]) {
            return [.click(second), .click(first)]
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

    private static let blockedPredictionTerms: [String] = [
        "password", "passcode", "secret", "token", "api key", "credit card",
        "密码", "口令", "验证码", "支付", "付款", "转账", "银行卡",
        "send", "pay", "buy", "发送", "购买", "删除", "清空",
    ]

    static func predictionPrompt(
        app: String,
        elements: [Element],
        recentCommands: [String],
        languageCode: String
    ) -> String {
        var seen = Set<String>()
        var labels: [String] = []
        for element in elements {
            let clean = element.label
                .components(separatedBy: .controlCharacters)
                .joined()
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard !clean.isEmpty,
                  !isUnaskedUndoControl(label: clean, role: element.role, task: ""),
                  seen.insert(clean.lowercased()).inserted else { continue }
            labels.append(clean)
            if labels.count >= 24 { break }
        }
        let historyText = recentCommands.prefix(3)
            .map {
                $0.components(separatedBy: .controlCharacters)
                    .joined()
                    .trimmingCharacters(in: .whitespacesAndNewlines)
            }
            .filter { !$0.isEmpty }
            .joined(separator: " | ")
        let controlsText = labels.joined(separator: ", ")
        return """
        Predict ONE short next desktop command the user is most likely to ask for in the current app.
        Language: \(languageCode)
        App: \(app)
        Recent commands: \(historyText.isEmpty ? "none" : historyText)
        Visible controls: \(controlsText.isEmpty ? "none" : controlsText)
        Rules:
        1. Output ONLY ONE short command phrase (2-24 characters), single line, no quotes, numbering, or explanation.
        2. Prefer actions matching the visible controls or continuing the recent commands.
        3. Never suggest deleting, sending, paying, buying, quitting, or entering passwords/secrets.
        Next command:
        """
    }

    static func isPlaybackRequest(_ task: String) -> Bool {
        let lowered = task.lowercased()
        let blocked = ["暂停", "停止", "静音", "歌词", "pause", "stop", "mute", "lyrics"]
        if blocked.contains(where: { lowered.contains($0) }) { return false }
        if ["播放", "播一下", "放一下", "继续播放", "放这首"].contains(where: { lowered.contains($0) }) {
            return true
        }
        let words = Set(asciiWords(task))
        return !words.isDisjoint(with: ["play", "resume"])
    }

    static func isPlaySelectedRequest(_ task: String) -> Bool {
        guard isPlaybackRequest(task) else { return false }
        let lowered = task.lowercased()
        return ["我选择", "我选中", "选中的", "选择的", "这首", "这曲", "当前歌曲",
                "selected", "this song", "this track", "chosen"]
            .contains { lowered.contains($0) }
    }

    static func selectedRowDoubleClickPoint(
        selectedRect: CGRect?,
        elements: [Element]
    ) -> (point: CGPoint, label: String)? {
        if let rect = selectedRect, rect.width > 0, rect.height > 0,
           rect.minX.isFinite, rect.minY.isFinite, rect.width.isFinite, rect.height.isFinite,
           CGRect(x: 0, y: 0, width: 999, height: 999).intersects(rect) {
            let clipped = rect.intersection(CGRect(x: 0, y: 0, width: 999, height: 999))
            // Target 55% horizontally to stay clear of left-side album thumbnails that open lyrics views.
            let x = min(999, max(0, clipped.minX + clipped.width * 0.55))
            let y = min(999, max(0, clipped.midY))
            return (CGPoint(x: x, y: y), "selected song")
        }
        let rowRoles: Set<String> = ["AXRow", "AXOutlineRow", "AXCell", "AXGroup"]
        let selectedRows = elements.filter { $0.isSelected == true && rowRoles.contains($0.role) }
        guard selectedRows.count == 1, let row = selectedRows.first else { return nil }
        if let rect = row.frame, rect.width > 0, rect.height > 0,
           rect.minX.isFinite, rect.minY.isFinite, rect.width.isFinite, rect.height.isFinite {
            let x = min(999, max(0, rect.minX + rect.width * 0.55))
            let y = min(999, max(0, rect.midY))
            return (CGPoint(x: x, y: y), row.label.isEmpty ? "selected song" : row.label)
        }
        return (CGPoint(x: row.x, y: row.y), row.label.isEmpty ? "selected song" : row.label)
    }

    static func parsePrediction(_ raw: String, lastCompletedCommand: String? = nil) -> String? {
        guard raw.utf8.count <= 256 else { return nil }
        var lines = raw
            .split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        while let first = lines.first?.lowercased(), first.hasPrefix("```") {
            lines.removeFirst()
            if lines.last == "```" { lines.removeLast() }
        }
        guard var cleaned = lines.first,
              !cleaned.isEmpty,
              cleaned.rangeOfCharacter(from: .controlCharacters) == nil else { return nil }
        if let bullet = cleaned.prefixMatch(of: /^(?:[-*•]\s+|\d+[.)]\s+)/) {
            cleaned.removeFirst(bullet.0.count)
        }
        if let prefix = cleaned.prefixMatch(of: /^(?i:next command\s*:|prediction\s*:|output\s*:|预测\s*[：:]|建议\s*[：:])\s*/) {
            cleaned.removeFirst(prefix.0.count)
        }
        cleaned = cleaned.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.wholeMatch(of: /"[^"]+"|“[^”]+”|「[^」]+」|'[^']+'/) != nil {
            cleaned = String(cleaned.dropFirst().dropLast()).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        guard cleaned.count >= 2,
              cleaned.count <= 48,
              cleaned.rangeOfCharacter(from: .controlCharacters.union(.newlines)) == nil else { return nil }
        if let last = lastCompletedCommand?.trimmingCharacters(in: .whitespacesAndNewlines),
           !last.isEmpty,
           cleaned.caseInsensitiveCompare(last) == .orderedSame {
            return nil
        }
        guard !isUnaskedUndoControl(label: cleaned, role: "AXButton", task: "") else { return nil }
        let lowered = cleaned.lowercased()
        let words = Set(asciiWords(cleaned))
        if blockedPredictionTerms.contains(where: { term in
            if term.allSatisfy(\.isASCII) && !term.contains(" ") {
                return words.contains(term)
            }
            return lowered.contains(term)
        }) {
            return nil
        }
        return cleaned
    }
}

enum GlideMediaPlaybackState: Equatable, Sendable {
    case playing(controlID: Int, label: String)
    case paused(controlID: Int, label: String)
    case unknown

    private static let candidateRoles: Set<String> = [
        "AXButton", "AXCheckBox", "AXSwitch", "AXRadioButton", "AXGroup", "AXMenuButton", "AXUnknown",
    ]

    private static let pauseLabels: Set<String> = [
        "暂停", "暂停播放", "pause", "pause playback", "pause song", "pause track",
    ]

    private static let playLabels: Set<String> = [
        "播放", "继续播放", "开始播放", "play", "resume", "play song", "play track",
    ]

    static func isPlayLabel(_ label: String) -> Bool {
        let normalized = label.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return !normalized.isEmpty && playLabels.contains(normalized)
    }

    static func detect(in elements: [GlideInferenceRequest.Element]) -> Self {
        var pausedCandidates: [(element: GlideInferenceRequest.Element, isTransportBar: Bool)] = []
        var playCandidates: [(element: GlideInferenceRequest.Element, isTransportBar: Bool)] = []

        for element in elements where candidateRoles.contains(element.role) {
            let normalized = element.label.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard !normalized.isEmpty else { continue }
            let isTransportBar = element.y >= 700 || element.y <= 140
            if pauseLabels.contains(normalized) {
                pausedCandidates.append((element, isTransportBar))
            } else if playLabels.contains(normalized) {
                playCandidates.append((element, isTransportBar))
            }
        }

        if let pause = pausedCandidates.first(where: \.isTransportBar) ?? pausedCandidates.first {
            return .playing(controlID: pause.element.id, label: pause.element.label)
        }
        if let play = playCandidates.first(where: \.isTransportBar) ?? playCandidates.first {
            return .paused(controlID: play.element.id, label: play.element.label)
        }
        return .unknown
    }
}
