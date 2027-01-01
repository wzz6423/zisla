import Foundation

public enum LiveActivityCLICommand: Equatable, Sendable {
    case push(LiveActivityPayload)
    case update(LiveActivityPayload)
    case remove(id: String)
    case list
}

public enum CLICommand: Sendable {
    case update(AIProgressTask)
    case finish(id: String, failed: Bool, detail: String?)
    case remove(id: String)
    case clear
    case list
    case usage(AIUsageSample)
    case notify(IslandNotice)
    case message(MessageNotification)
    case cardUpdate(ScriptStatusCard)
    case cardList
    case cardRemove(id: String)
    case liveActivity(LiveActivityCLICommand)
    case responsePoll(taskID: String?, provider: AIProvider?, since: Date?, consume: Bool)
    case responseWait(taskID: String?, provider: AIProvider?, timeoutSeconds: Int, since: Date?)
    case responseClear(taskID: String?, provider: AIProvider?)
    case help
}

public enum CLIParseError: Error, Equatable, Sendable, CustomStringConvertible {
    case missingSubcommand
    case unknownSubcommand(String)
    case unexpectedArgument(String)
    case unknownOption(String)
    case duplicateOption(String)
    case missingOption(String)
    case invalidValue(option: String, value: String)
    case progressOutOfRange(Double)
    case unknownProvider(String)
    case unknownNoticeKind(String)
    case unknownNoticeSide(String)
    case invalidCardField(String)
    case multipleCardActions

    public var description: String {
        switch self {
        case .missingSubcommand:
            return "缺少子命令。可用：update/finish/remove/clear/list/usage/notify/message/card-update/card-list/card-remove/live-activity/response-poll/response-wait/response-clear/help"
        case let .unknownSubcommand(name):
            return "未知子命令 '\(name)'。运行 `zislactl help` 查看用法。"
        case let .unexpectedArgument(value):
            return "不支持的位置参数 '\(value)'。"
        case let .unknownOption(option):
            return "当前子命令不支持参数 \(option)。"
        case let .duplicateOption(option):
            return "参数 \(option) 重复了。每个参数只能写一次。"
        case let .missingOption(option):
            return "缺少必填参数 \(option)。"
        case let .invalidValue(option, value):
            return "参数 \(option) 的值 '\(value)' 非法。"
        case let .progressOutOfRange(value):
            return "进度 \(value) 超出范围，应在 0–100 之间。"
        case let .unknownProvider(value):
            return "未知的 provider '\(value)'。支持：claude/codex/gemini/grok/gpt/copilot/qwen/coder。"
        case let .unknownNoticeKind(value):
            return "未知的 kind '\(value)'。支持：info/success/warning/error。"
        case let .unknownNoticeSide(value):
            return "未知的 side '\(value)'。支持：left/right。"
        case let .invalidCardField(option):
            return "参数 \(option) 不符合状态卡片的限制。运行 `zislactl help` 查看用法。"
        case .multipleCardActions:
            return "每张状态卡片仅支持一个操作。"
        }
    }
}

public enum CLIParser {
    public static func parse(arguments: [String], now: Date = Date()) throws -> CLICommand {
        guard let subcommand = arguments.first else { throw CLIParseError.missingSubcommand }
        let tokens = Array(arguments.dropFirst())

        switch subcommand {
        case "update":
            return try parseUpdate(
                parseOptions(tokens, allowed: ["--id", "--provider", "--title", "--progress", "--detail", "--status", "--queued", "--pid"]),
                now: now
            )
        case "finish":
            return try parseFinish(parseOptions(tokens, allowed: ["--id", "--failed", "--detail"]))
        case "remove":
            return .remove(id: try require(parseOptions(tokens, allowed: ["--id"]), "--id"))
        case "clear":
            _ = try parseOptions(tokens, allowed: [])
            return .clear
        case "list":
            _ = try parseOptions(tokens, allowed: [])
            return .list
        case "usage":
            return try parseUsage(
                parseOptions(tokens, allowed: ["--provider", "--input-tokens", "--output-tokens", "--cost", "--model", "--timestamp"]),
                now: now
            )
        case "notify":
            return try parseNotify(parseOptions(tokens, allowed: ["--title", "--detail", "--kind", "--side"]), now: now)
        case "message":
            return try parseMessage(
                parseOptions(tokens, allowed: ["--app", "--sender", "--content", "--app-bundle-id"]),
                now: now
            )
        case "card-update":
            return try parseCardUpdate(parseOptions(tokens, allowed: [
                "--id", "--title", "--value", "--status", "--ttl",
                "--open-https", "--copy-ssh-target", "--copy-ssh-command", "--stop-tcp-port",
            ]), now: now)
        case "card-list":
            _ = try parseOptions(tokens, allowed: [])
            return .cardList
        case "card-remove":
            return .cardRemove(id: try cardID(parseOptions(tokens, allowed: ["--id"])))
        case "live-activity":
            return .liveActivity(try parseLiveActivity(tokens))
        case "response-poll":
            return try parseResponsePoll(parseOptions(tokens, allowed: ["--id", "--provider", "--since", "--consume"]))
        case "response-wait":
            return try parseResponseWait(parseOptions(tokens, allowed: ["--id", "--provider", "--timeout", "--since"]))
        case "response-clear":
            return try parseResponseClear(parseOptions(tokens, allowed: ["--id", "--provider"]))
        case "help", "--help", "-h":
            _ = try parseOptions(tokens, allowed: [])
            return .help
        default: throw CLIParseError.unknownSubcommand(subcommand)
        }
    }

    /// `--failed` and `--queued` stay flags. Every other option consumes the next token, even when it
    /// starts with `--`, unless that token is a flag of the same subcommand: an empty unquoted shell
    /// variable must not turn `--detail $EMPTY --failed` into a successful finish.
    private static let flagOptions: Set<String> = ["--failed", "--queued", "--show-in-collapsed", "--consume"]

    /// Repeated options are rejected so a later copy cannot silently replace an earlier one.
    private static func parseOptions(
        _ tokens: [String],
        allowed: Set<String>
    ) throws -> [String: String] {
        var options: [String: String] = [:]
        var index = 0
        while index < tokens.count {
            let token = tokens[index]
            guard token.hasPrefix("--") else { throw CLIParseError.unexpectedArgument(token) }
            let (name, inlineValue) = splitOption(token)
            guard allowed.contains(name) else { throw CLIParseError.unknownOption(name) }
            guard options[name] == nil else { throw CLIParseError.duplicateOption(name) }

            if flagOptions.contains(name) {
                if let inlineValue {
                    options[name] = inlineValue
                    index += 1
                } else if index + 1 < tokens.count, !tokens[index + 1].hasPrefix("--") {
                    options[name] = tokens[index + 1]
                    index += 2
                } else {
                    options[name] = ""
                    index += 1
                }
            } else if let inlineValue {
                options[name] = inlineValue
                index += 1
            } else if index + 1 < tokens.count, !isFlag(tokens[index + 1], allowed: allowed) {
                options[name] = tokens[index + 1]
                index += 2
            } else {
                options[name] = ""
                index += 1
            }
        }
        return options
    }

    private static func splitOption(_ token: String) -> (name: String, inlineValue: String?) {
        guard token.hasPrefix("--") else { return (token, nil) }
        let body = token.dropFirst(2)
        guard let separator = body.firstIndex(of: "=") else { return (token, nil) }
        return ("--" + body[..<separator], String(body[body.index(after: separator)...]))
    }

    private static func isFlag(_ token: String, allowed: Set<String>) -> Bool {
        let name = splitOption(token).name
        return flagOptions.contains(name) && allowed.contains(name)
    }

    /// A bare flag means true; `--flag=false` and `--flag false` turn it off. Anything else is rejected
    /// instead of silently picking a state.
    private static func flag(_ options: [String: String], _ key: String) throws -> Bool {
        switch options[key] {
        case nil, "false":
            return false
        case "", "true":
            return true
        case let raw?:
            throw CLIParseError.invalidValue(option: key, value: raw)
        }
    }

    private static func parseUpdate(_ options: [String: String], now: Date) throws -> CLICommand {
        let id = try require(options, "--id")
        let provider = try requireProvider(options)
        let title = try require(options, "--title")

        var progress: Double?
        if let raw = options["--progress"], !raw.isEmpty {
            guard let percent = Double(raw) else {
                throw CLIParseError.invalidValue(option: "--progress", value: raw)
            }
            guard (0...100).contains(percent) else {
                throw CLIParseError.progressOutOfRange(percent)
            }
            progress = percent / 100
        }

        let queued = try flag(options, "--queued")
        let status: AIProgressStatus
        if let raw = options["--status"] {
            guard let parsed = AIProgressStatus(rawValue: raw.lowercased()), parsed.isActive else {
                throw CLIParseError.invalidValue(option: "--status", value: raw)
            }
            status = parsed
        } else {
            status = queued ? .queued : .running
        }
        return .update(AIProgressTask(
            id: id, provider: provider, title: title,
            detail: options["--detail"], progress: progress,
            status: status,
            updatedAt: now,
            processIdentifier: try optionalProcessIdentifier(options["--pid"])
        ))
    }

    private static func parseFinish(_ options: [String: String]) throws -> CLICommand {
        let id = try require(options, "--id")
        let failed = try flag(options, "--failed")
        return .finish(id: id, failed: failed, detail: options["--detail"])
    }

    private static func parseUsage(_ options: [String: String], now: Date) throws -> CLICommand {
        let provider = try requireProvider(options)
        let input = try requireNonNegativeInt(options, "--input-tokens")
        let output = try requireNonNegativeInt(options, "--output-tokens")
        guard !input.addingReportingOverflow(output).overflow else {
            throw CLIParseError.invalidValue(option: "--output-tokens", value: "\(output)")
        }
        var cost: Double?
        if let raw = options["--cost"], !raw.isEmpty {
            guard let value = Double(raw), value.isFinite, value >= 0 else {
                throw CLIParseError.invalidValue(option: "--cost", value: raw)
            }
            cost = value
        }
        let timestamp: Date
        if let raw = options["--timestamp"] {
            guard let value = Double(raw), value.isFinite, value >= 0 else {
                throw CLIParseError.invalidValue(option: "--timestamp", value: raw)
            }
            let parsed = Date(timeIntervalSince1970: value)
            guard parsed.timeIntervalSinceReferenceDate.isFinite else {
                throw CLIParseError.invalidValue(option: "--timestamp", value: raw)
            }
            timestamp = parsed
        } else {
            timestamp = now
        }
        return .usage(AIUsageSample(
            provider: provider, timestamp: timestamp,
            inputTokens: input, outputTokens: output,
            costUSD: cost, model: options["--model"]
        ))
    }

    private static func parseNotify(_ options: [String: String], now: Date) throws -> CLICommand {
        let title = try require(options, "--title")
        let kind: NoticeKind
        if let raw = options["--kind"], !raw.isEmpty {
            guard let parsed = NoticeKind(token: raw) else { throw CLIParseError.unknownNoticeKind(raw) }
            kind = parsed
        } else {
            kind = .info
        }
        let side: NoticeSide
        if let raw = options["--side"], !raw.isEmpty {
            guard let parsed = NoticeSide(token: raw) else { throw CLIParseError.unknownNoticeSide(raw) }
            side = parsed
        } else {
            side = .right
        }
        return .notify(IslandNotice(
            title: title, detail: options["--detail"],
            kind: kind, side: side, createdAt: now
        ))
    }

    private static func parseMessage(_ options: [String: String], now: Date) throws -> CLICommand {
        let app = try require(options, "--app")
        let sender = try require(options, "--sender")
        let content = try require(options, "--content")
        let bundleID = options["--app-bundle-id"]
        return .message(MessageNotification(
            appName: app,
            sender: sender,
            content: content,
            appBundleIdentifier: bundleID,
            createdAt: now
        ))
    }

    private static func parseCardUpdate(_ options: [String: String], now: Date) throws -> CLICommand {
        let id = try cardID(options)
        let title = try require(options, "--title")
        let value = try require(options, "--value")
        let status = options["--status"]
        for (option, text, maximumBytes) in [("--title", title, 256), ("--value", value, 256), ("--status", status, 128)] {
            if let text, !ScriptStatusCard.isValidText(text, maximumBytes: maximumBytes) {
                throw CLIParseError.invalidCardField(option)
            }
        }

        let expiresAt: Date?
        if let raw = options["--ttl"] {
            guard let seconds = Int(raw), (1...ScriptStatusCard.maximumTTL).contains(seconds) else {
                throw CLIParseError.invalidCardField("--ttl")
            }
            expiresAt = now.addingTimeInterval(TimeInterval(seconds))
        } else {
            expiresAt = nil
        }

        let actionOptions = ["--open-https", "--copy-ssh-target", "--copy-ssh-command", "--stop-tcp-port"]
            .filter { options[$0] != nil }
        guard actionOptions.count <= 1 else { throw CLIParseError.multipleCardActions }
        let action: ScriptStatusCard.Action?
        if let option = actionOptions.first {
            let raw = try require(options, option)
            switch option {
            case "--open-https": action = .openHTTPS(raw)
            case "--copy-ssh-target": action = .copySSHTarget(raw)
            case "--copy-ssh-command": action = .copySSHCommand(raw)
            default:
                guard let port = UInt16(raw), port > 0 else { throw CLIParseError.invalidCardField(option) }
                action = .stopTCPPort(port)
            }
            guard action?.isValid == true else { throw CLIParseError.invalidCardField(option) }
        } else {
            action = nil
        }
        return .cardUpdate(ScriptStatusCard(id: id, title: title, value: value, status: status, expiresAt: expiresAt, action: action))
    }

    private static func cardID(_ options: [String: String]) throws -> String {
        let id = try require(options, "--id")
        guard ScriptStatusCard.isValidID(id) else { throw CLIParseError.invalidCardField("--id") }
        return id
    }

    private static func parseLiveActivity(_ tokens: [String]) throws -> LiveActivityCLICommand {
        guard let action = tokens.first else {
            throw CLIParseError.missingSubcommand
        }
        let rest = Array(tokens.dropFirst())
        switch action {
        case "list":
            _ = try parseOptions(rest, allowed: [])
            return .list
        case "remove":
            let options = try parseOptions(rest, allowed: ["--id"])
            return .remove(id: try cardID(options))
        case "push", "update":
            let options = try parseOptions(rest, allowed: [
                "--id", "--source", "--title", "--subtitle", "--value",
                "--symbol", "--progress", "--tone", "--ttl", "--priority",
                "--show-in-collapsed", "--action-url",
            ])
            let payload = try buildLiveActivityPayload(options)
            return action == "push" ? .push(payload) : .update(payload)
        default:
            throw CLIParseError.unknownSubcommand("live-activity \(action)")
        }
    }

    private static func buildLiveActivityPayload(_ options: [String: String]) throws -> LiveActivityPayload {
        let id = try cardID(options)
        let source = try require(options, "--source")
        let title = try require(options, "--title")
        let value = try require(options, "--value")
        let subtitle = options["--subtitle"]
        let symbol = options["--symbol"]

        let progress: Double?
        if let raw = options["--progress"] {
            guard let parsed = Double(raw), parsed.isFinite, (0...1).contains(parsed) else {
                throw CLIParseError.invalidValue(option: "--progress", value: raw)
            }
            progress = parsed
        } else {
            progress = nil
        }

        let tone: LiveActivityTone
        if let raw = options["--tone"] {
            guard let parsed = LiveActivityTone(token: raw) else {
                throw CLIParseError.invalidValue(option: "--tone", value: raw)
            }
            tone = parsed
        } else {
            tone = .info
        }

        let ttlSeconds: Int?
        if let raw = options["--ttl"] {
            guard let parsed = Int(raw), (1...LiveActivityPayload.maximumTTLSeconds).contains(parsed) else {
                throw CLIParseError.invalidValue(option: "--ttl", value: raw)
            }
            ttlSeconds = parsed
        } else {
            ttlSeconds = nil
        }

        let priority: Int
        if let raw = options["--priority"] {
            guard let parsed = Int(raw),
                  (LiveActivityPayload.minimumPriority...LiveActivityPayload.maximumPriority).contains(parsed)
            else {
                throw CLIParseError.invalidValue(option: "--priority", value: raw)
            }
            priority = parsed
        } else {
            priority = 0
        }

        let showInCollapsed = try flag(options, "--show-in-collapsed")
        let actionURL = options["--action-url"]
        let payload = LiveActivityPayload(
            id: id, source: source, title: title, subtitle: subtitle, value: value,
            symbol: symbol, progress: progress, tone: tone, ttlSeconds: ttlSeconds,
            priority: priority, showInCollapsed: showInCollapsed, actionURL: actionURL
        )
        do {
            try payload.validate()
        } catch let error as LiveActivityValidationError {
            switch error {
            case let .invalidField(field):
                throw CLIParseError.invalidValue(option: "--\(field)", value: options["--\(field)"] ?? "")
            case .invalidActionURL:
                throw CLIParseError.invalidValue(option: "--action-url", value: actionURL ?? "")
            default:
                throw CLIParseError.invalidValue(option: "--payload", value: error.description)
            }
        }
        return payload
    }

    private static func parseResponsePoll(_ options: [String: String]) throws -> CLICommand {
        let taskID = try optionalTaskID(options["--id"])
        let provider = try optionalProvider(options["--provider"])
        let since = try optionalUnixTimestamp(options["--since"], option: "--since")
        let consume = try flag(options, "--consume")
        return .responsePoll(taskID: taskID, provider: provider, since: since, consume: consume)
    }

    private static func parseResponseWait(_ options: [String: String]) throws -> CLICommand {
        let taskID = try optionalTaskID(options["--id"])
        let provider = try optionalProvider(options["--provider"])
        guard taskID != nil || provider != nil else {
            throw CLIParseError.missingOption("--id / --provider")
        }
        let timeoutSeconds: Int
        if let raw = options["--timeout"] {
            guard let parsed = Int(raw), (1...AITaskResponse.maximumWaitTimeoutSeconds).contains(parsed) else {
                throw CLIParseError.invalidValue(option: "--timeout", value: raw)
            }
            timeoutSeconds = parsed
        } else {
            timeoutSeconds = AITaskResponse.defaultWaitTimeoutSeconds
        }
        let since = try optionalUnixTimestamp(options["--since"], option: "--since")
        return .responseWait(taskID: taskID, provider: provider, timeoutSeconds: timeoutSeconds, since: since)
    }

    private static func parseResponseClear(_ options: [String: String]) throws -> CLICommand {
        .responseClear(
            taskID: try optionalTaskID(options["--id"]),
            provider: try optionalProvider(options["--provider"])
        )
    }

    private static func optionalProvider(_ raw: String?) throws -> AIProvider? {
        guard let raw else { return nil }
        guard let parsed = AIProvider(token: raw) else {
            throw CLIParseError.unknownProvider(raw)
        }
        return parsed
    }

    private static func optionalTaskID(_ raw: String?) throws -> String? {
        guard let raw else { return nil }
        guard AITaskResponse.isValidTaskID(raw) else {
            throw CLIParseError.invalidValue(option: "--id", value: raw)
        }
        return raw
    }

    private static func optionalUnixTimestamp(_ raw: String?, option: String) throws -> Date? {
        guard let raw else { return nil }
        guard let value = Double(raw), value.isFinite, value >= 0 else {
            throw CLIParseError.invalidValue(option: option, value: raw)
        }
        return Date(timeIntervalSince1970: value)
    }

    // MARK: - Value helpers

    private static func require(_ options: [String: String], _ key: String) throws -> String {
        guard let value = options[key], !value.isEmpty else {
            throw CLIParseError.missingOption(key)
        }
        return value
    }

    private static func requireInt(_ options: [String: String], _ key: String) throws -> Int {
        let raw = try require(options, key)
        guard let value = Int(raw) else {
            throw CLIParseError.invalidValue(option: key, value: raw)
        }
        return value
    }

    private static func requireNonNegativeInt(_ options: [String: String], _ key: String) throws -> Int {
        let raw = try require(options, key)
        guard let value = Int(raw), value >= 0 else {
            throw CLIParseError.invalidValue(option: key, value: raw)
        }
        return value
    }

    private static func optionalProcessIdentifier(_ raw: String?) throws -> Int32? {
        guard let raw else { return nil }
        guard let value = Int32(raw), value > 0 else {
            throw CLIParseError.invalidValue(option: "--pid", value: raw)
        }
        return value
    }

    private static func requireProvider(_ options: [String: String]) throws -> AIProvider {
        let raw = try require(options, "--provider")
        guard let provider = AIProvider(token: raw) else {
            throw CLIParseError.unknownProvider(raw)
        }
        return provider
    }
}
