import Foundation
import ZislaCore

/// State directory: prefers Application Support/zisla; targets `zisla-debug` when `ZISLA_DEBUG=1`,
/// when invoked from inside `zisla-debug.app`, or (in Debug builds) when `ZISLA_DEBUG_AI_INLINE_APPROVAL=1`.
func defaultStateDirectory(
    environment: [String: String] = ProcessInfo.processInfo.environment,
    executablePath: String = Bundle.main.executableURL?.path ?? CommandLine.arguments.first ?? "",
    migrate: Bool = true
) -> URL {
    let inDebugAppBundle = executablePath.contains("/")
        && URL(fileURLWithPath: executablePath)
        .resolvingSymlinksInPath()
        .standardizedFileURL
        .path
        .contains("/zisla-debug.app/")
    var usesDebugDirectory = environment["ZISLA_DEBUG"] == "1" || inDebugAppBundle
    #if DEBUG
        usesDebugDirectory = usesDebugDirectory || environment["ZISLA_DEBUG_AI_INLINE_APPROVAL"] == "1"
    #endif
    return LegacyAppDataMigration.applicationSupportDirectory(isDebugBuild: usesDebugDirectory, migrate: migrate)
}

func makeHelpText() -> String {
    """
    zislactl — 向灵动岛推送 AI 进度、用量、通知与状态卡片

    用法：
      update  --id <id> --provider <claude|codex|gemini|grok|gpt|copilot|qwen|coder> --title <标题>
              [--progress <0-100>] [--detail <文本>] [--pid <进程 PID>]
              [--status <running|queued|blocked|error>] [--queued]
      finish  --id <id> [--failed] [--detail <文本>]
      remove  --id <id>
      clear
      list
      usage   --provider <名> --input-tokens <n> --output-tokens <n>
              [--cost <美元>] [--model <名>] [--timestamp <Unix 秒>]
      notify  --title <标题> [--detail <文本>] [--kind <info|success|warning|error>]
              [--side <left|right>]
      message --app <应用名> --sender <发件人> --content <正文>
              [--app-bundle-id <bundle id>]
      card-update --id <id> --title <标题> --value <值>
                  [--status <短状态>] [--ttl <1-604800 秒>]
                  [--open-https <URL> | --copy-ssh-target <[user@]host> |
                   --copy-ssh-command <[user@]host> | --stop-tcp-port <1-65535>]
      card-list
      card-remove --id <id>
      live-activity push|update --id <id> --source <来源> --title <标题> --value <值>
                  [--subtitle <副标题>] [--symbol <SF Symbol>] [--progress <0-1>]
                  [--tone <neutral|info|success|warning|error>] [--ttl <1-604800 秒>]
                  [--priority <-1000..1000>] [--show-in-collapsed] [--action-url <URL>]
      live-activity remove --id <id>
      live-activity list
      response-poll  [--id <id>] [--provider <名>] [--since <Unix 秒>] [--consume]
      response-wait  (--id <id> | --provider <名>) [--timeout <1-3600 秒>] [--since <Unix 秒>]
      response-clear [--id <id>] [--provider <名>]
      help

    参数写法：
      --key value 或 --key=value；每个参数只能写一次。
      值可以以 -- 开头，但 --failed、--queued、--consume 不会被当作值；要传这类字面值请写 --detail=--failed。
      --failed、--queued、--consume 单独出现表示开启，写 =false 或 false 表示关闭。

    推送的状态卡片会直接显示在灵动岛的「首页」，最多 32 张。
    ID 以 ASCII 字母或数字开头，最多 64 字节，可包含 . _ -。
    标题和值各最多 256 字节，状态最多 128 字节，均为单行文本。
    省略 --ttl 时，卡片持续显示至移除。同一 ID 的更新会替换整张卡片。
    card-list 以 JSON Lines 输出当前卡片，expiresAt 使用 Unix 秒。
    response-poll / response-wait 以 JSON Lines 输出岛内审批或快捷回复（createdAt 使用 Unix 秒）；response-wait 超时返回退出码 75。

    状态数据库：\(defaultStateDirectory(migrate: false).appendingPathComponent("ai-state.sqlite").path)
    环境变量：设置 ZISLA_DEBUG=1 可指向调试版目录（zisla-debug）。
    """
}

func makeJSONLinesEncoder() -> JSONEncoder {
    let encoder = JSONEncoder()
    encoder.dateEncodingStrategy = .secondsSince1970
    encoder.outputFormatting = [.sortedKeys]
    return encoder
}

func printError(_ message: String) {
    FileHandle.standardError.write(Data((message + "\n").utf8))
}

/// Returns the process exit code: 0 on success, non-zero on failure with an actionable message printed to stderr.
func run(arguments: [String]) -> Int32 {
    let command: CLICommand
    do {
        command = try CLIParser.parse(arguments: arguments)
    } catch let error as CLIParseError {
        printError("错误：\(error.description)")
        return 64 // EX_USAGE
    } catch {
        printError("错误：\(error.localizedDescription)")
        return 64
    }

    if case .help = command {
        print(makeHelpText())
        return 0
    }

    let repository = AIStateRepository(directoryURL: defaultStateDirectory())
    do {
        switch command {
        case let .update(task):
            try repository.upsert(task)
            let pct = task.progress.map { " \(Int(($0 * 100).rounded()))%" } ?? ""
            print("已更新任务 \(task.id)（\(task.provider.rawValue)）\(task.title)\(pct)")

        case let .finish(id, failed, detail):
            try repository.finish(id: id, failed: failed, detail: detail, at: Date())
            print("任务 \(id) 已标记为\(failed ? "失败" : "完成")")

        case let .remove(id):
            let removed = try repository.remove(id: id)
            if removed {
                print("已移除任务 \(id)")
            } else {
                printError("错误：未找到任务 \(id)")
                return 65 // EX_DATAERR
            }

        case .clear:
            try repository.clearTasks()
            print("已清空所有任务")

        case .list:
            let state = try repository.load()
            if state.tasks.isEmpty {
                print("（无进行中的任务）")
            } else {
                for task in state.tasks {
                    let pct = task.progress.map { "\(Int(($0 * 100).rounded()))%" } ?? "--"
                    print("[\(task.status.rawValue)] \(task.id) \(task.provider.rawValue) \(task.title) \(pct)")
                }
            }

        case let .usage(sample):
            try repository.recordUsage(sample)
            print("已记录用量：\(sample.provider.rawValue) \(sample.totalTokens) tokens")

        case let .notify(notice):
            try repository.enqueueNotice(notice)
            print("已发送通知：\(notice.title)")

        case let .message(message):
            let pair = message.makeNotices()
            try repository.enqueueNotices([pair.left, pair.right])
            print("已发送消息通知：\(message.appName) · \(message.sender)")

        case let .cardUpdate(card):
            try repository.upsertScriptStatusCard(card)
            print("已更新状态卡片 \(card.id)")

        case .cardList:
            let encoder = makeJSONLinesEncoder()
            for card in try repository.loadScriptStatusCards() {
                print(String(decoding: try encoder.encode(card), as: UTF8.self))
            }

        case let .cardRemove(id):
            guard try repository.removeScriptStatusCard(id: id) else {
                printError("错误：未找到状态卡片 \(id)")
                return 65
            }
            print("已移除状态卡片 \(id)")

        case let .liveActivity(liveCommand):
            return try runLiveActivity(liveCommand, repository: repository)

        case let .responsePoll(taskID, provider, since, consume):
            let encoder = makeJSONLinesEncoder()
            for response in try repository.loadTaskResponses(
                taskID: taskID,
                provider: provider,
                since: since,
                consume: consume
            ) {
                print(String(decoding: try encoder.encode(response), as: UTF8.self))
            }

        case let .responseWait(taskID, provider, timeoutSeconds, since):
            let encoder = makeJSONLinesEncoder()
            guard let response = try repository.waitForTaskResponse(
                taskID: taskID,
                provider: provider,
                since: since,
                timeout: TimeInterval(timeoutSeconds)
            ) else {
                let target = [taskID, provider?.rawValue].compactMap { $0 }.joined(separator: " / ")
                printError("错误：等待任务 \(target) 响应超时")
                return 75 // EX_TEMPFAIL
            }
            print(String(decoding: try encoder.encode(response), as: UTF8.self))

        case let .responseClear(taskID, provider):
            let count = try repository.clearTaskResponses(taskID: taskID, provider: provider)
            let target = [taskID, provider?.rawValue].compactMap { $0 }.joined(separator: " / ")
            if !target.isEmpty {
                print("已清空任务 \(target) 的 \(count) 条响应")
            } else {
                print("已清空 \(count) 条任务响应")
            }

        case .help:
            print(makeHelpText())
        }
        return 0
    } catch let error as AIStateRepositoryError {
        switch error {
        case .corruptedState:
            printError("错误：AI 状态数据库中存在无法解析的数据")
        case let .taskNotFound(id):
            printError("错误：未找到任务 \(id)")
        case let .storageFailure(message):
            printError("错误：AI 状态数据库操作失败：\(message)")
        }
        return 65
    } catch {
        printError("错误：\(error.localizedDescription)")
        return 70 // EX_SOFTWARE
    }
}

func runLiveActivity(_ command: LiveActivityCLICommand, repository: AIStateRepository) throws -> Int32 {
    let request: LiveActivityRequest = switch command {
    case let .push(payload): LiveActivityRequest(command: .push, payload: payload)
    case let .update(payload): LiveActivityRequest(command: .update, payload: payload)
    case let .remove(id): LiveActivityRequest(command: .remove, id: id)
    case .list: LiveActivityRequest(command: .list)
    }
    let socketURL = LiveActivityPaths.socketURL(in: repository.directoryURL)
    let encoder = LiveActivityResponse.makeEncoder()

    switch LiveActivitySocketClient.send(request, socketURL: socketURL) {
    case let .response(response):
        guard response.ok else {
            printError("错误：\(response.error ?? "实时活动请求被拒绝")")
            return 65
        }
        switch command {
        case .list:
            for record in response.activities ?? [] {
                print(String(decoding: try encoder.encode(record), as: UTF8.self))
            }
        case let .push(payload):
            print("已推送实时活动 \(payload.id)")
        case let .update(payload):
            print("已更新实时活动 \(payload.id)")
        case let .remove(id):
            print("已移除实时活动 \(id)")
        }
        return 0
    case let .failed(reason):
        printError("错误：实时活动本地套接字通信失败：\(reason)")
        return 70
    case .unavailable:
        // App is not running; fall back cleanly to the local SQLite store.
        switch command {
        case let .push(payload):
            _ = try repository.pushLiveActivity(payload)
            print("已推送实时活动 \(payload.id)")
        case let .update(payload):
            guard try repository.updateLiveActivity(payload) != nil else {
                printError("错误：未找到实时活动 \(payload.id)")
                return 65
            }
            print("已更新实时活动 \(payload.id)")
        case let .remove(id):
            guard try repository.removeLiveActivity(id: id) else {
                printError("错误：未找到实时活动 \(id)")
                return 65
            }
            print("已移除实时活动 \(id)")
        case .list:
            for record in try repository.loadLiveActivities() {
                print(String(decoding: try encoder.encode(record), as: UTF8.self))
            }
        }
        return 0
    }
}

exit(run(arguments: Array(CommandLine.arguments.dropFirst())))
