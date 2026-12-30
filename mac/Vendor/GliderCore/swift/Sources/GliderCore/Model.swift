//! The `Model` boundary: one protocol, one backend.
//!
//! [`FfiModel`] loads `liblitert-lm.dylib` in-process on a dedicated
//! inference thread. The prompt templates, id alphabet, softmax and
//! ground-message shape live here, shared by every cascade stage that
//! reaches the model.

import CryptoKit
import Foundation
import GliderLiteRT

/// Milliseconds since `started` on the monotonic clock.
private func elapsedMs(_ started: DispatchTime) -> Double {
    Double(DispatchTime.now().uptimeNanoseconds - started.uptimeNanoseconds) / 1_000_000
}

/// Grounding conversations answer with at most this many tokens.
public let GROUND_MAX_OUTPUT_TOKENS: Int32 = 40
/// Answer conversations (vision question answering) cap here.
public let ANSWER_MAX_OUTPUT_TOKENS: Int32 = 256

let DEFAULT_LIB_RELPATH = ".venv-litert/lib/python3.13/site-packages/litert_lm/liblitert-lm.dylib"
let DEFAULT_DISPATCH_RELPATH = ".venv-litert/lib/python3.13/site-packages/ai_edge_litert_sdk_apple_coreai/vendors/apple_coreai/dispatch"
/// File name of the Apple Core AI dispatch library inside the dispatch dir.
public let DISPATCH_DYLIB_NAME = "libLiteRtDispatch_AppleCoreAI.dylib"

// ---------------------------------------------------------------------------
// Model protocol
// ---------------------------------------------------------------------------

/// One pruned tree element as the model sees it.
public struct ModelElement {
    public var role: String
    public var label: String

    public init(role: String, label: String) {
        self.role = role
        self.label = label
    }

    public init(json: JSONValue) {
        self.role = json.get("role")?.stringValue ?? ""
        self.label = json.get("label")?.stringValue ?? ""
    }
}

/// The outcome of one decide: the picked element index (positions into the
/// `elements` slice passed to `Model.decide`), `nil` for `none`, and the
/// softmax probability.
public struct ModelDecision {
    public var index: Int?
    public var p: Double
    public var prefillMs: Double
    public var decideMs: Double

    public init(index: Int?, p: Double, prefillMs: Double = 0, decideMs: Double = 0) {
        self.index = index
        self.p = p
        self.prefillMs = prefillMs
        self.decideMs = decideMs
    }
}

/// A normalized 0–1000 grid point (y first), plus the raw model output.
public struct GroundPoint {
    public var y: Int64
    public var x: Int64
    public var raw: String

    public init(y: Int64, x: Int64, raw: String = "") {
        self.y = y
        self.x = x
        self.raw = raw
    }
}

/// The verification conversation's answer: does clicking the element perform
/// the request? `pYes` is the softmax probability of "yes" over "no".
public struct VerifyResult: Sendable {
    public var text: String
    public var pYes: Double
    public var firstTokenMs: Double
    public var totalMs: Double

    public init(text: String, pYes: Double, firstTokenMs: Double, totalMs: Double) {
        self.text = text
        self.pYes = pYes
        self.firstTokenMs = firstTokenMs
        self.totalMs = totalMs
    }
}

/// Receives the whole reply so far each time the model adds to it.
public typealias ReplyProgress = @Sendable (String) -> Void

public protocol Model: AnyObject {
    /// Backend name used in output.
    var name: String { get }
    /// Engine/model load time in ms (valid once ready).
    var loadMs: Double { get }
    /// Block until the model is ready; returns the load time in ms.
    func ensureReady() throws -> Double
    /// Prefill the element-list prefix into a cached base session; returns
    /// the prefill time in ms (0.0 when the prefix was already prepared).
    func prepare(_ elements: [ModelElement]) throws -> Double
    /// Score every selected element id plus `none`; `shortlist` restricts the
    /// candidates to the `n` elements whose labels share the most words with
    /// the task (ties: tree order).
    func decide(_ elements: [ModelElement], task: String, shortlist: Int?) throws -> ModelDecision
    /// Vision grounding: the normalized 0–1000 grid point for `target`.
    func ground(image: URL, target: String) throws -> GroundPoint
    /// Prefill the shuffled-tree prefix for the consistency check.
    func prepareShuffled(_ elements: [ModelElement]) throws -> Double
    /// The element decision against the deterministic shuffle of the same
    /// elements; the index maps back to the original element list.
    func decideShuffled(_ elements: [ModelElement], task: String, shortlist: Int?) throws -> ModelDecision
    /// Score shortcut candidates on a dedicated KV-cache slot so shortcut
    /// scoring never evicts the main element-tree `base` session.
    func decideShortcuts(_ elements: [ModelElement], task: String, shortlist: Int?) throws -> ModelDecision
    /// Prefill the router prefix for the frontmost app and screen summary.
    func prepareRouter(appName: String?, summary: String) throws -> Double
    /// Route the request to one of the action routes.
    func route(_ task: String) throws -> RouteDecision
    /// Free-form generation: one reply, capped at `maxTokens` tokens.
    func generate(_ prompt: String, maxTokens: Int) throws -> String
    /// The same, passing the reply on while it is written.
    func generate(_ prompt: String, maxTokens: Int, progress: ReplyProgress?) throws -> String
    /// Vision conversation: answer `question` about the screenshot.
    func answer(image: URL, question: String) throws -> AnswerResult
    /// The same, passing the answer on while it is written.
    func answer(image: URL, question: String, progress: ReplyProgress?) throws -> AnswerResult

    /// Verification conversation: does clicking this element perform the
    /// request? The answer scores "yes" against "no".
    func verify(label: String, role: String, task: String) throws -> VerifyResult

    /// How likely each of `answers` (one token each) is as the reply to a
    /// question of its own. `instructions` are kept prepared between calls.
    func judge(instructions: String, question: String, answers: [String]) throws -> [Double]

    /// Use the drafter or not from now on. A loaded model loads again, and the
    /// old one is gone before that.
    func setSpeculativeDecoding(_ on: Bool) throws

    /// Number of real engine inference calls made since creation or reset.
    var recordedCallCount: Int { get }
    /// Reset `recordedCallCount` to zero.
    func resetRecordedCallCount()
}

/// Backends that only implement the original five calls keep working; the
/// extras throw until the backend grows them.
extension Model {
    public func prepareShuffled(_ elements: [ModelElement]) throws -> Double {
        throw GliderError("prepareShuffled is unsupported by \(name)")
    }
    public func decideShuffled(_ elements: [ModelElement], task: String, shortlist: Int?) throws -> ModelDecision {
        throw GliderError("decideShuffled is unsupported by \(name)")
    }
    public func decideShortcuts(_ elements: [ModelElement], task: String, shortlist: Int?) throws -> ModelDecision {
        try decide(elements, task: task, shortlist: shortlist)
    }
    public func prepareRouter(appName: String?, summary: String) throws -> Double {
        throw GliderError("prepareRouter is unsupported by \(name)")
    }
    public func route(_ task: String) throws -> RouteDecision {
        throw GliderError("route is unsupported by \(name)")
    }
    public func generate(_ prompt: String, maxTokens: Int) throws -> String {
        throw GliderError("generate is unsupported by \(name)")
    }
    public func answer(image: URL, question: String) throws -> AnswerResult {
        throw GliderError("answer is unsupported by \(name)")
    }
    // A backend that cannot stream gives the whole reply at the end.
    public func generate(_ prompt: String, maxTokens: Int, progress: ReplyProgress?) throws -> String {
        try generate(prompt, maxTokens: maxTokens)
    }
    public func answer(image: URL, question: String, progress: ReplyProgress?) throws -> AnswerResult {
        try answer(image: image, question: question)
    }

    public func verify(label: String, role: String, task: String) throws -> VerifyResult {
        throw GliderError("verify is unsupported by \(name)")
    }

    public func judge(instructions: String, question: String, answers: [String]) throws -> [Double] {
        throw GliderError("judge is unsupported by \(name)")
    }

    // A backend without a drafter has nothing to change.
    public func setSpeculativeDecoding(_ on: Bool) throws {}

    public var recordedCallCount: Int { 0 }
    public func resetRecordedCallCount() {}
}

// ---------------------------------------------------------------------------
// Prompt construction (byte-identical to scripts/glider_model.py)
// ---------------------------------------------------------------------------

/// Single-token ids: A-Z then a-z, skipping `n` (lowercase `n` collides with
/// the word `none`, which the model emits when it means "no element fits").
public func modelIds() -> [Character] {
    var ids: [Character] = []
    for code in UInt8("A".unicodeScalars.first!.value)...UInt8("Z".unicodeScalars.first!.value) {
        ids.append(Character(Unicode.Scalar(UInt32(code))!))
    }
    for code in UInt8("a".unicodeScalars.first!.value)...UInt8("z".unicodeScalars.first!.value) {
        let character = Character(Unicode.Scalar(UInt32(code))!)
        if character == "n" { continue }
        ids.append(character)
    }
    return ids
}

/// Rank elements for the decide prompt: all of them, or the `shortlist` best
/// by shared words with the task (ties in tree order). Returns the selected
/// indices (in selection order) and their `(id, role, label)` prompt rows.
public func selection(
    _ elements: [ModelElement], task: String, shortlist: Int?
) -> (indices: [Int], candidates: [(id: String, role: String, label: String)]) {
    let ids = modelIds()
    var indices = Array(0..<elements.count)
    if let count = shortlist {
        let count = min(count, ids.count, indices.count)
        let taskWords = Set(words(task))
        // Count each matching label word once per occurrence, before sorting.
        let shared = elements.map { element in
            words(element.label).count { taskWords.contains($0) }
        }
        // Stable sort: shared words descending, then tree order.
        indices.sort { a, b in
            if shared[a] != shared[b] { return shared[a] > shared[b] }
            return a < b
        }
        indices = Array(indices.prefix(count))
    }
    var candidates: [(id: String, role: String, label: String)] = []
    for (position, index) in indices.enumerated() {
        let id = position < ids.count ? String(ids[position]) : "?"
        candidates.append((id, elements[index].role, elements[index].label))
    }
    return (indices, candidates)
}

/// One prompt row per candidate: `A AXButton "Search"`.
public func prefixLines(_ candidates: [(id: String, role: String, label: String)]) -> String {
    candidates.map { "\($0.id) \($0.role) \"\($0.label)\"" }.joined(separator: "\n")
}

public func prefixText(_ lines: String) -> String {
    "<|turn>system\nYou pick the UI element for the next step of a task. Elements of the frontmost screen, one per line as id role \"label\":\n\(lines)\nIf no listed element fits the task, answer none.\nReply with only the element id (a single letter), or none.<turn|>\n<|turn>user\n"
}

public func suffixText(_ task: String) -> String {
    "\(task)<turn|>\n<|turn>model\n"
}

/// The verification turn: the request plus the proposal, asking whether the
/// element performs it. Byte-identical to `scripts/glider_model.py`'s
/// `VERIFY_SUFFIX_TEMPLATE`.
public func verifySuffixText(task: String, label: String, role: String) -> String {
    "\(task)\n\nThe assistant proposes to click the element labelled \"\(label)\" (\(role)). Does clicking that element perform the request? Answer with one word: yes or no.<turn|>\n<|turn>model\n"
}

/// Cache key for a prepared prefix: the first 16 hex digits of the SHA-256 of
/// the joined prompt lines.
public func cacheKey(_ lines: String) -> String {
    let digest = SHA256.hash(data: Data(lines.utf8))
    return digest.prefix(8).map { String(format: "%02x", $0) }.joined()
}

/// Softmax over candidate log-likelihoods; returns the best position (ties
/// go to the first maximum, like Python's `max`) and its probability.
public func softmaxBest(_ scores: [Double]) -> (best: Int, p: Double) {
    var peak = -Double.infinity
    for score in scores { peak = Swift.max(peak, score) }
    let exps = scores.map { Foundation.exp($0 - peak) }
    let total = exps.reduce(0, +)
    var best = 0
    var bestP = -Double.infinity
    for (index, value) in exps.enumerated() {
        let probability = value / total
        if probability > bestP {
            bestP = probability
            best = index
        }
    }
    return (best, bestP)
}

/// The ground conversation message: image first, then the pointing prompt.
/// `json!`-style `BTreeMap` serialization: keys sorted at every level.
public func groundMessage(image: URL, target: String) -> String {
    JSON.stringify(.object([
        ("content", .array([
            .object([
                ("path", .string(image.path)),
                ("type", .string("image")),
            ]),
            .object([
                ("text", .string("Point to the \(target).")),
                ("type", .string("text")),
            ]),
        ])),
        ("role", .string("user")),
    ]), sortedKeys: true)
}

/// The answer conversation message: image first, then the question.
public func answerMessage(image: URL, question: String) -> String {
    JSON.stringify(.object([
        ("content", .array([
            .object([
                ("path", .string(image.path)),
                ("type", .string("image")),
            ]),
            .object([
                ("text", .string(question)),
                ("type", .string("text")),
            ]),
        ])),
        ("role", .string("user")),
    ]), sortedKeys: true)
}
/// A text-only conversation message, same JSON shape as `answerMessage`.
public func textMessage(_ text: String) -> String {
    JSON.stringify(.object([
        ("content", .array([
            .object([
                ("text", .string(text)),
                ("type", .string("text")),
            ]),
        ])),
        ("role", .string("user")),
    ]), sortedKeys: true)
}
/// First `[digits , digits` match, y then x.
public func groundPoint(_ raw: String) -> (y: Int64, x: Int64)? {
    let bytes = Array(raw.utf8)

    func skipSpaces(_ index: Int) -> Int {
        var index = index
        while index < bytes.count, bytes[index] == 0x20 || bytes[index] == 0x09 || bytes[index] == 0x0A || bytes[index] == 0x0D {
            index += 1
        }
        return index
    }

    func readNumber(_ index: Int) -> (value: Int64, end: Int)? {
        let start = index
        var index = index
        while index < bytes.count, bytes[index] >= 0x30, bytes[index] <= 0x39 {
            index += 1
        }
        guard index != start else { return nil }
        let text = String(decoding: bytes[start..<index], as: UTF8.self)
        guard let value = Int64(text) else { return nil }
        return (value, index)
    }

    var index = 0
    while index < bytes.count {
        if bytes[index] == 0x5B /* [ */ {
            if let (y, cursor0) = readNumber(skipSpaces(index + 1)) {
                var cursor = skipSpaces(cursor0)
                if cursor < bytes.count, bytes[cursor] == 0x2C /* , */ {
                    cursor = skipSpaces(cursor + 1)
                    if let (x, _) = readNumber(cursor) {
                        return (y, x)
                    }
                }
            }
        }
        index += 1
    }
    return nil
}

/// The text of one streamed message chunk: `content` is either a plain
/// string or a list of content parts (mirrors `llm::text_from_message`).
public func textFromMessage(_ message: String) throws -> String {
    let value = try JSON.parse(message)
    guard let content = value.get("content") else { return "" }
    switch content {
    case .string(let text):
        return text
    case .array(let parts):
        var text = ""
        for part in parts {
            if part.get("type")?.stringValue == "text" {
                text += part.get("text")?.stringValue ?? ""
            }
        }
        return text
    default:
        throw GliderError("stream chunk was not a JSON message")
    }
}

// ---------------------------------------------------------------------------
// Repository root and spawn
// ---------------------------------------------------------------------------

/// Repository root: the nearest ancestor of the executable (then of the
/// working directory, so test bundles outside the repo still resolve it)
/// containing the bench case file and the Swift manifest — a marker pair no
/// generated directory reproduces. `URL.deletingLastPathComponent()` never returns nil at
/// the filesystem root, so the walk stops when the path stops shrinking.
public func repoRoot() -> URL {
    func walkUp(from start: URL?) -> URL? {
        var dir = start
        while let current = dir {
            if FileManager.default.fileExists(atPath: current.appendingPathComponent("bench/everyday/cases.json").path),
                FileManager.default.fileExists(atPath: current.appendingPathComponent("swift/Package.swift").path)
            {
                return current
            }
            let parent = current.deletingLastPathComponent()
            dir = parent.path == current.path ? nil : parent
        }
        return nil
    }
    let exeDir = CommandLine.arguments.first.map {
        URL(fileURLWithPath: $0).resolvingSymlinksInPath().deletingLastPathComponent()
    }
    if let root = walkUp(from: exeDir) { return root }
    let cwd = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
    return walkUp(from: cwd) ?? cwd
}

/// Where the app keeps its models: `~/Library/Application Support/Glider/models`
/// by default. `GLIDER_MODEL_PATH` overrides for development so the repo's
/// `models/` directory keeps working.
public func modelRoot() -> URL {
    if let override = ProcessInfo.processInfo.environment["GLIDER_MODEL_PATH"],
       !override.isEmpty {
        return URL(fileURLWithPath: override, isDirectory: true)
    }
    let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
        ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
    return support.appendingPathComponent("Glider/models", isDirectory: true)
}

/// The file name of the model (Gemma 4 E2B fine-tuned for Glider) inside the model root.
public let LITERT_MODEL_FILENAME = "gemma-4-E2B-glider_coreai_4k.litertlm"
public let DEFAULT_LITERT_MODEL = "models/\(LITERT_MODEL_FILENAME)"

/// Spawn the in-process FFI backend. `litertLib`/`dispatchDir` override the
/// dylib and dispatch library locations.
public func spawnModel(model: URL, litertLib: URL?, dispatchDir: URL?) throws -> any Model {
    try FfiModel(model: model, libOverride: litertLib, dispatchOverride: dispatchDir)
}

// ---------------------------------------------------------------------------
// FFI backend: dedicated inference thread
// ---------------------------------------------------------------------------

public enum ModelRequest {
    case load
    /// Free the engine; the next `load` uses this setting.
    case unload(speculativeDecoding: Bool)
    case prepare([ModelElement])
    case prepareShuffled([ModelElement])
    case decide([ModelElement], task: String, shortlist: Int?)
    case decideShuffled([ModelElement], task: String, shortlist: Int?)
    case decideShortcuts([ModelElement], task: String, shortlist: Int?)
    case ground(URL, target: String)
    case prepareRouter(appName: String?, summary: String)
    case route(String)
    case generate(String, maxTokens: Int, progress: ReplyProgress?)
    case answer(URL, question: String, progress: ReplyProgress?)

    /// Verification: does clicking this element perform the request?
    case verify(label: String, role: String, task: String)
    case judge(instructions: String, question: String, answers: [String])
    case shutdown
}

public enum ModelResponse {
    case loaded(loadMs: Double)
    case unloaded
    case prepared(prefillMs: Double)
    case decided(ModelDecision)
    case grounded(GroundPoint)
    case routed(RouteDecision)
    case generated(String)
    case answered(AnswerResult)
    case verified(VerifyResult)
    case judged([Double])
    case failed(String)
}

/// A bounded request/response channel over one `Thread`. The protocol itself
/// (one request at a time, one response) is what the FFI inference loop needs.
final class Mailbox<T>: @unchecked Sendable {
    // The condition's own lock is the mutex: signalling on a condition whose
    // lock differs from the one guarding the queue loses the wakeup when the
    // signal lands between the receiver's emptiness check and its wait.
    private let condition = NSCondition()
    private var queue: [T] = []
    private var closed = false

    func send(_ value: T) throws {
        condition.lock()
        defer { condition.unlock() }
        guard !closed else {
            throw GliderError("the mailbox is closed")
        }
        queue.append(value)
        condition.signal()
    }

    /// Blocks until a value arrives or the channel closes and drains.
    func recv() -> T? {
        condition.lock()
        while queue.isEmpty && !closed {
            condition.wait()
        }
        guard !queue.isEmpty else {
            condition.unlock()
            return nil
        }
        let value = queue.removeFirst()
        condition.unlock()
        return value
    }

    func close() {
        condition.lock()
        closed = true
        condition.broadcast()
        condition.unlock()
    }
}

/// The current model's interrupt channel, so Ctrl-C can ask the inference
/// thread to drop the engine and exit cleanly.
private final class Interrupt: @unchecked Sendable {
    var tx: Mailbox<ModelRequest>?
    var handlerRegistered = false
    var pipeFds: [Int32] = [-1, -1]
    let lock = NSLock()
}

private let interrupt = Interrupt()

private func registerInterrupt() {
    interrupt.lock.lock()
    let first = !interrupt.handlerRegistered
    interrupt.handlerRegistered = true
    interrupt.lock.unlock()
    guard first else { return }
    // signal(2) writes one byte into a pipe (the only async-signal-safe move);
    // a watcher thread blocked on the read end queues the shutdown request.
    // A dispatch source would not do: the main thread is inside the batch,
    // not in a run loop, and the interrupt must reach the inference thread
    // while it waits.
    var fds: [Int32] = [0, 0]
    guard pipe(&fds) == 0 else { return }
    interrupt.lock.lock()
    interrupt.pipeFds = fds
    interrupt.lock.unlock()

    signal(SIGINT) { _ in
        var byte: UInt8 = 1
        let fds = interrupt.lockedPipeFds
        guard fds[0] >= 0 else { return }
        _ = write(fds[1], &byte, 1)
    }

    let watcher = Thread {
        var byte: UInt8 = 0
        let fds = interrupt.lockedPipeFds
        guard fds[0] >= 0 else { return }
        _ = read(fds[0], &byte, 1)
        interrupt.lock.lock()
        let tx = interrupt.tx
        interrupt.lock.unlock()
        try? tx?.send(.shutdown)
    }
    watcher.name = "glider-signal"
    watcher.start()
}

private extension Interrupt {
    /// The pipe fds, read under the lock (the signal handler's view).
    var lockedPipeFds: [Int32] {
        lock.lock()
        defer { lock.unlock() }
        return pipeFds
    }
}

/// The inference thread's inputs, resolved once on the main thread.
private struct InferencePaths {
    var model: URL
    var libPath: URL
    var dispatchDir: URL
    var speculativeDecoding: Bool
}

private func inferenceLoop(paths: InferencePaths, requests: Mailbox<ModelRequest>, responses: Mailbox<ModelResponse>, done: DispatchSemaphore) {
    var engine: Engine?
    var base: Session?
    var baseKey: String?
    var shuffledBase: Session?
    var shuffledKey: String?
    var shortcutBase: Session?
    var shortcutKey: String?
    var routerBase: Session?
    var judgeBase: Session?
    var judgeKey: String?
    var routerKey: String?
    var routerAppName: String?
    var routerSummary: String = ""
    // Remember when the tokenizer splits any word route label so subsequent
    // `.prepareRouter` and `.route` calls keep using single-letter targets
    // without evicting and double-prefilling `routerBase` on every request.
    var routerUseLetters = !routeTargetsValid(routerTargets(useLetters: false))
    var speculativeDecoding = paths.speculativeDecoding

    // Tear down in dependency order: the sessions delete against a live
    // environment. A session's last reference can outlive the loop (a
    // release landing on this thread after teardown), so the delete is
    // done up front and is idempotent; the engine goes last.
    func dropEngine() {
        base?.delete()
        shuffledBase?.delete()
        shortcutBase?.delete()
        routerBase?.delete()
        judgeBase?.delete()
        (base, baseKey) = (nil, nil)
        (shuffledBase, shuffledKey) = (nil, nil)
        (shortcutBase, shortcutKey) = (nil, nil)
        (routerBase, routerKey) = (nil, nil)
        (judgeBase, judgeKey) = (nil, nil)
        engine = nil
    }

    while let request = requests.recv() {
        switch request {
        case .shutdown:
            break
        case .load:
            if engine == nil {
                let started = DispatchTime.now()
                do {
                    let loaded = try Engine(
                        model: paths.model.path,
                        dispatchDir: paths.dispatchDir.path,
                        libPath: paths.libPath.path,
                        speculativeDecoding: speculativeDecoding
                    )
                    let loadMs = elapsedMs(started)
                    engine = loaded
                    try? responses.send(.loaded(loadMs: loadMs))
                } catch {
                    try? responses.send(.failed("\(error)"))
                }
            }
        case .unload(let next):
            dropEngine()
            speculativeDecoding = next
            try? responses.send(.unloaded)
        case .prepare(let elements):
            do {
                guard let engine else { throw GliderError("engine not loaded") }
                let prefillMs = try prepareBase(engine: engine, base: &base, baseKey: &baseKey, elements: elements)
                try? responses.send(.prepared(prefillMs: prefillMs))
            } catch {
                try? responses.send(.failed("\(error)"))
            }
        case .prepareShuffled(let elements):
            do {
                guard let engine else { throw GliderError("engine not loaded") }
                let prefillMs = try prepareShuffledBase(engine: engine, base: &shuffledBase, baseKey: &shuffledKey, elements: elements)
                try? responses.send(.prepared(prefillMs: prefillMs))
            } catch {
                try? responses.send(.failed("\(error)"))
            }
        case .decide(let elements, let task, let shortlist):
            do {
                guard let engine else { throw GliderError("engine not loaded") }
                let decision = try decideOn(engine: engine, base: &base, baseKey: &baseKey, elements: elements, task: task, shortlist: shortlist)
                try? responses.send(.decided(decision))
            } catch {
                try? responses.send(.failed("\(error)"))
            }
        case .decideShuffled(let elements, let task, let shortlist):
            do {
                guard let engine else { throw GliderError("engine not loaded") }
                let decision = try decideShuffledOn(engine: engine, base: &shuffledBase, baseKey: &shuffledKey, elements: elements, task: task, shortlist: shortlist)
                try? responses.send(.decided(decision))
            } catch {
                try? responses.send(.failed("\(error)"))
            }
        case .decideShortcuts(let elements, let task, let shortlist):
            do {
                guard let engine else { throw GliderError("engine not loaded") }
                let decision = try decideOn(engine: engine, base: &shortcutBase, baseKey: &shortcutKey, elements: elements, task: task, shortlist: shortlist)
                try? responses.send(.decided(decision))
            } catch {
                try? responses.send(.failed("\(error)"))
            }
        case .ground(let image, let target):
            do {
                guard let engine else { throw GliderError("engine not loaded") }
                let point = try groundOn(engine: engine, image: image, target: target)
                try? responses.send(.grounded(point))
            } catch {
                try? responses.send(.failed("\(error)"))
            }
        case .prepareRouter(let appName, let summary):
            do {
                guard let engine else { throw GliderError("engine not loaded") }
                routerAppName = appName
                routerSummary = summary
                let prefillMs = try prepareRouterBase(engine: engine, base: &routerBase, baseKey: &routerKey, appName: appName, summary: summary, useLetters: routerUseLetters)
                try? responses.send(.prepared(prefillMs: prefillMs))
            } catch {
                try? responses.send(.failed("\(error)"))
            }
        case .route(let task):
            do {
                guard let engine else { throw GliderError("engine not loaded") }
                let decision = try routeOn(engine: engine, base: &routerBase, baseKey: &routerKey, useLetters: &routerUseLetters, appName: routerAppName, summary: routerSummary, task: task)
                try? responses.send(.routed(decision))
            } catch {
                try? responses.send(.failed("\(error)"))
            }
        case .generate(let prompt, let maxTokens, let progress):
            do {
                guard let engine else { throw GliderError("engine not loaded") }
                let text = try generateOn(engine: engine, prompt: prompt, maxTokens: maxTokens, progress: progress)
                try? responses.send(.generated(text))
            } catch {
                try? responses.send(.failed("\(error)"))
            }
        case .answer(let image, let question, let progress):
            do {
                guard let engine else { throw GliderError("engine not loaded") }
                let result = try answerOn(engine: engine, image: image, question: question, progress: progress)
                try? responses.send(.answered(result))
            } catch {
                try? responses.send(.failed("\(error)"))
            }
        case .verify(let label, let role, let task):
            do {
                guard let engine else { throw GliderError("engine not loaded") }
                let result = try verifyOn(engine: engine, base: base, label: label, role: role, task: task)
                try? responses.send(.verified(result))
            } catch {
                try? responses.send(.failed("\(error)"))
            }
        case .judge(let instructions, let question, let answers):
            do {
                guard let engine else { throw GliderError("engine not loaded") }
                let result = try judgeOn(engine: engine, base: &judgeBase, baseKey: &judgeKey, instructions: instructions, question: question, answers: answers)
                try? responses.send(.judged(result))
            } catch {
                try? responses.send(.failed("\(error)"))
            }
        }
        if case .shutdown = request { break }
    }
    dropEngine()
    requests.close()
    responses.close()
    done.signal()
}

/// Compute the prefix cache key, formatted prompt lines, and candidate
/// selection shared by `prepare*` and `decide*`. When `shortlist` is `nil`,
/// `task` is ignored so the full-tree prefix is reusable across tasks; when
/// `shortlist` is non-nil, both prepare and decide key on the exact shortlisted
/// candidates so scoring never runs against a mismatched prefix.
func preparedSelection(
    _ elements: [ModelElement],
    task: String,
    shortlist: Int?
) -> (key: String, lines: String, indices: [Int], candidates: [(id: String, role: String, label: String)]) {
    let effectiveTask = shortlist == nil ? "" : task
    let (indices, candidates) = selection(elements, task: effectiveTask, shortlist: shortlist)
    let lines = prefixLines(candidates)
    let key = cacheKey(lines)
    return (key, lines, indices, candidates)
}

/// Ensure `base` holds the KV cache for `(key, lines)`, returning 0.0 ms on hit.
private func preparePrefix(
    engine: Engine,
    base: inout Session?,
    baseKey: inout String?,
    key: String,
    lines: String
) throws -> Double {
    if base != nil, baseKey == key {
        return 0.0
    }
    let started = DispatchTime.now()
    let session = try engine.createSession(
        SessionConfig(applyPromptTemplate: false, maxOutputTokens: 1, topK: 1, temperature: 0.0)
    )
    try session.prefill(prefixText(lines))
    base = session
    baseKey = key
    return elapsedMs(started)
}

/// Prefill the element-list prefix into the cached base session; a repeat of
/// the same element list is free (0.0 ms).
private func prepareBase(
    engine: Engine,
    base: inout Session?,
    baseKey: inout String?,
    elements: [ModelElement],
    task: String = "",
    shortlist: Int? = nil
) throws -> Double {
    let prepared = preparedSelection(elements, task: task, shortlist: shortlist)
    return try preparePrefix(engine: engine, base: &base, baseKey: &baseKey, key: prepared.key, lines: prepared.lines)
}

/// Clone the prepared base, prefill the task suffix, and score every element
/// id plus `none` in one call.
private func decideOn(engine: Engine, base: inout Session?, baseKey: inout String?, elements: [ModelElement], task: String, shortlist: Int?) throws -> ModelDecision {
    let prepared = preparedSelection(elements, task: task, shortlist: shortlist)
    let prefillMs = try preparePrefix(engine: engine, base: &base, baseKey: &baseKey, key: prepared.key, lines: prepared.lines)
    let suffix = suffixText(task)
    let started = DispatchTime.now()
    guard let base else { throw GliderError("base session missing after prepare") }
    let session = try base.clone()
    do {
        try session.prefill(suffix)
        var targets = prepared.candidates.map { $0.id }
        targets.append("none")
        let scores = try session.score(targets: targets)
        let (best, p) = softmaxBest(scores)
        let index: Int? = best + 1 == scores.count ? nil : prepared.indices[best]
        return ModelDecision(index: index, p: p, prefillMs: prefillMs, decideMs: elapsedMs(started))
    }
}

/// Prefill the shuffled-tree prefix: the same elements in the deterministic
/// shuffle order, so the consistency check never repeats a prefill.
private func prepareShuffledBase(
    engine: Engine,
    base: inout Session?,
    baseKey: inout String?,
    elements: [ModelElement],
    task: String = "",
    shortlist: Int? = nil
) throws -> Double {
    let prepared = preparedSelection(shuffledModelElements(elements), task: task, shortlist: shortlist)
    return try preparePrefix(engine: engine, base: &base, baseKey: &baseKey, key: prepared.key, lines: prepared.lines)
}

/// The element decision against the shuffled tree: the index maps back to
/// the original element list through the shuffle permutation.
private func decideShuffledOn(engine: Engine, base: inout Session?, baseKey: inout String?, elements: [ModelElement], task: String, shortlist: Int?) throws -> ModelDecision {
    let permutation = shufflePermutation(elements)
    let shuffled = permutation.map { elements[$0] }
    let prepared = preparedSelection(shuffled, task: task, shortlist: shortlist)
    let prefillMs = try preparePrefix(engine: engine, base: &base, baseKey: &baseKey, key: prepared.key, lines: prepared.lines)
    let suffix = suffixText(task)
    let started = DispatchTime.now()
    guard let base else { throw GliderError("base session missing after prepare") }
    let session = try base.clone()
    do {
        try session.prefill(suffix)
        var targets = prepared.candidates.map { $0.id }
        targets.append("none")
        let scores = try session.score(targets: targets)
        let (best, p) = softmaxBest(scores)
        let index: Int?
        if best + 1 == scores.count {
            index = nil
        } else {
            index = permutation[prepared.indices[best]]
        }
        return ModelDecision(index: index, p: p, prefillMs: prefillMs, decideMs: elapsedMs(started))
    }
}

/// Prefill the router prefix for the frontmost app and screen summary.
private func prepareRouterBase(engine: Engine, base: inout Session?, baseKey: inout String?, appName: String?, summary: String, useLetters: Bool) throws -> Double {
    let prefix = routerPrefixText(appName: appName, summary: summary, useLetters: useLetters)
    let key = cacheKey(prefix)
    if base != nil, baseKey == key {
        return 0.0
    }
    let started = DispatchTime.now()
    let session = try engine.createSession(
        SessionConfig(applyPromptTemplate: false, maxOutputTokens: 1, topK: 1, temperature: 0.0)
    )
    try session.prefill(prefix)
    base = session
    baseKey = key
    return elapsedMs(started)
}

/// Clone the router base, prefill the request, and score every route label.
private func routeOn(engine: Engine, base: inout Session?, baseKey: inout String?, useLetters: inout Bool, appName: String?, summary: String, task: String) throws -> RouteDecision {
    // Text scoring wants single-token targets: the route words usually are,
    // but a word the tokenizer splits fails the whole scoring call, so a
    // failed word round switches `useLetters` to true permanently for this
    // engine and rebuilds the base on the single-letter labels once.
    while true {
        let prefillMs = try prepareRouterBase(
            engine: engine, base: &base, baseKey: &baseKey, appName: appName, summary: summary, useLetters: useLetters
        )
        guard let routerBase = base else { throw GliderError("router base session missing after prepare") }
        let targets = routerTargets(useLetters: useLetters)
        let session = try routerBase.clone()
        let started = DispatchTime.now()
        try session.prefill(suffixText(task))
        let scores: [Double]
        do {
            scores = try session.score(targets: targets)
        } catch {
            if !useLetters {
                useLetters = true
                base = nil
                baseKey = nil
                continue
            }
            throw error
        }
        let (best, p) = softmaxBest(scores)
        let route = routeFromTarget(targets[best], useLetters: useLetters)
        return RouteDecision(route: route, p: p, prefillMs: prefillMs, routeMs: elapsedMs(started))
    }
}

/// One verification conversation: the element-list base session plus the
/// yes/no question about the proposed click.
    private func verifyOn(engine: Engine, base: Session?, label: String, role: String, task: String) throws -> VerifyResult {
        guard let base else { throw GliderError("base session missing after prepare") }
        let started = DispatchTime.now()
        let session = try base.clone()
        do {
            try session.prefill(verifySuffixText(task: task, label: label, role: role))
            let scores = try session.score(targets: ["yes", "no"])
            let (best, p) = softmaxBest(scores)
            return VerifyResult(
                text: best == 0 ? "yes" : "no",
                pYes: best == 0 ? p : 1 - p,
                firstTokenMs: elapsedMs(started),
                totalMs: elapsedMs(started)
            )
        }
    }

private func judgeOn(
    engine: Engine, base: inout Session?, baseKey: inout String?, instructions: String, question: String,
    answers: [String]
) throws -> [Double] {
    let prefix = "<|turn>system\n\(instructions)<turn|>\n<|turn>user\n"
    if base == nil || baseKey != prefix {
        let session = try engine.createSession(
            SessionConfig(applyPromptTemplate: false, maxOutputTokens: 1, topK: 1, temperature: 0.0)
        )
        try session.prefill(prefix)
        base = session
        baseKey = prefix
    }
    guard let session = try base?.clone() else { throw GliderError("judge session missing") }
    try session.prefill("\(question)<turn|>\n<|turn>model\n")
    let scores = try session.score(targets: answers)
    let peak = scores.max() ?? 0
    let weights = scores.map { exp($0 - peak) }
    let total = weights.reduce(0, +)
    return weights.map { $0 / total }
}

/// Accumulates streamed text chunks in `O(chunk)` time instead of re-trimming
/// the entire reply on every chunk. Leading whitespace/newlines are skipped
/// once; trailing whitespace/newlines wait in `pendingWhitespace` and only
/// flush into `text` if a later non-whitespace scalar arrives.
struct StreamingTrimBuffer {
    private static let trimmedScalars = CharacterSet.whitespacesAndNewlines

    /// Current trimmed reply (never starts or ends with whitespace/newlines).
    private(set) var text = ""
    private var pendingWhitespace = ""
    private var started = false

    /// Append `chunk`; returns the updated `text` when visible content grew,
    /// or `nil` if the trimmed reply is unchanged.
    mutating func append(_ chunk: String) -> String? {
        guard !chunk.isEmpty else { return nil }
        var didGrow = false
        let scalars = chunk.unicodeScalars
        if !started {
            guard let firstNonWS = scalars.firstIndex(where: { !Self.trimmedScalars.contains($0) }) else {
                return nil
            }
            started = true
            appendStarted(scalars[firstNonWS...], didGrow: &didGrow)
        } else {
            appendStarted(scalars[...], didGrow: &didGrow)
        }
        return didGrow ? text : nil
    }

    private mutating func appendStarted(
        _ scalars: String.UnicodeScalarView.SubSequence,
        didGrow: inout Bool
    ) {
        if let lastNonWS = scalars.lastIndex(where: { !Self.trimmedScalars.contains($0) }) {
            if !pendingWhitespace.isEmpty {
                text.append(pendingWhitespace)
                pendingWhitespace.removeAll(keepingCapacity: true)
            }
            let contentEnd = scalars.index(after: lastNonWS)
            text.unicodeScalars.append(contentsOf: scalars[..<contentEnd])
            if contentEnd < scalars.endIndex {
                pendingWhitespace.unicodeScalars.append(contentsOf: scalars[contentEnd...])
            }
            didGrow = true
        } else {
            pendingWhitespace.unicodeScalars.append(contentsOf: scalars)
        }
    }
}

/// One conversation turn: the trimmed reply and the time to its first text.
private func converse(
    engine: Engine, message: String, maxTokens: Int32, progress: ReplyProgress? = nil
) throws -> AnswerResult {
    let conversation = try engine.createConversation(maxOutputTokens: maxTokens)
    let started = DispatchTime.now()
    var firstTokenMs: Double?
    var buffer = StreamingTrimBuffer()
    var failure: Error?
    try conversation.sendStream(message: message, context: "{}", maxOutputTokens: maxTokens) { chunk in
        guard failure == nil else { return }
        let piece: String
        do {
            piece = try textFromMessage(chunk)
        } catch {
            failure = error
            return
        }
        guard let text = buffer.append(piece) else { return }
        if firstTokenMs == nil { firstTokenMs = elapsedMs(started) }
        progress?(text)
    }
    if let failure { throw failure }
    return AnswerResult(text: buffer.text, firstTokenMs: firstTokenMs ?? 0, totalMs: elapsedMs(started))
}

/// One free-form generation: greedy, capped at `maxTokens`.
private func generateOn(engine: Engine, prompt: String, maxTokens: Int, progress: ReplyProgress?) throws -> String {
    try converse(
        engine: engine, message: textMessage(prompt), maxTokens: Int32(maxTokens), progress: progress
    ).text
}

/// One vision-answer conversation: the question plus the screenshot.
private func answerOn(engine: Engine, image: URL, question: String, progress: ReplyProgress?) throws -> AnswerResult {
    try converse(
        engine: engine, message: answerMessage(image: image.resolvingSymlinksInPath(), question: question),
        maxTokens: ANSWER_MAX_OUTPUT_TOKENS, progress: progress
    )
}

/// One vision-grounding conversation: thinking off, greedy, 40-token cap.
private func groundOn(engine: Engine, image: URL, target: String) throws -> GroundPoint {
    let raw = try converse(
        engine: engine, message: groundMessage(image: image.resolvingSymlinksInPath(), target: target),
        maxTokens: GROUND_MAX_OUTPUT_TOKENS
    ).text
    guard let (y, x) = groundPoint(raw) else {
        throw GliderError("unparseable ground output: \(raw.prefix(200))")
    }
    return GroundPoint(y: y, x: x, raw: raw)
}

/// In-process LiteRT-LM engine behind a dedicated inference thread.
public final class FfiModel: Model {
    private let requests: Mailbox<ModelRequest>
    private let responses: Mailbox<ModelResponse>
    private let thread: Thread
    private let done: DispatchSemaphore
    /// One request and its reply at a time: replies carry no id, so two
    /// callers at once could take each other's.
    private let exchange = NSRecursiveLock()
    private let callCountLock = NSLock()
    private var callCountValue: Int = 0
    private var loaded = false
    private var loadMsValue: Double = 0.0
    private var speculativeDecoding: Bool

    public var name: String { "ffi" }
    public var loadMs: Double { loadMsValue }

    public var recordedCallCount: Int {
        callCountLock.lock()
        defer { callCountLock.unlock() }
        return callCountValue
    }

    public func resetRecordedCallCount() {
        callCountLock.lock()
        defer { callCountLock.unlock() }
        callCountValue = 0
    }

    private func recordCall() {
        callCountLock.lock()
        defer { callCountLock.unlock() }
        callCountValue += 1
    }

    public init(
        model: URL, libOverride: URL?, dispatchOverride: URL?,
        speculativeDecoding: Bool = ModelSettings().fasterAnswers
    ) throws {
        guard FileManager.default.fileExists(atPath: model.path) else {
            throw GliderError("model not found: \(model.path) (pass --model)")
        }
        let libPath = try resolveLibPath(override: libOverride)
        let dispatchDir = try resolveDispatchDir(override: dispatchOverride)

        let requests = Mailbox<ModelRequest>()
        let responses = Mailbox<ModelResponse>()
        let done = DispatchSemaphore(value: 0)
        self.requests = requests
        self.responses = responses
        self.done = done
        self.speculativeDecoding = speculativeDecoding

        let paths = InferencePaths(
            model: model, libPath: libPath, dispatchDir: dispatchDir, speculativeDecoding: speculativeDecoding
        )
        thread = Thread {
            inferenceLoop(paths: paths, requests: requests, responses: responses, done: done)
        }
        thread.name = "glider-ffi"
        registerInterrupt()
        interrupt.lock.lock()
        interrupt.tx = requests
        interrupt.lock.unlock()
        thread.start()
    }

    private func request(_ request: ModelRequest) throws -> ModelResponse {
        exchange.lock()
        defer { exchange.unlock() }
        do {
            try requests.send(request)
        } catch {
            throw GliderError("could not reach the FFI inference thread")
        }
        guard let response = responses.recv() else {
            throw GliderError("the FFI inference thread died")
        }
        return response
    }

    private func expect(_ response: ModelResponse) throws {
        if case .failed(let error) = response {
            throw GliderError(error)
        }
    }

    public func ensureReady() throws -> Double {
        exchange.lock()
        defer { exchange.unlock() }
        if !loaded {
            switch try request(.load) {
            case .loaded(let loadMs):
                loaded = true
                loadMsValue = loadMs
            case .failed(let error):
                throw GliderError(error)
            default:
                break
            }
        }
        return loadMsValue
    }

    /// The thread that owns the engine frees it and then loads the next, so
    /// there are never two. A model that was not loaded yet stays that way.
    public func setSpeculativeDecoding(_ on: Bool) throws {
        exchange.lock()
        defer { exchange.unlock() }
        guard on != speculativeDecoding else { return }
        guard case .unloaded = try request(.unload(speculativeDecoding: on)) else {
            throw GliderError("unexpected FFI response")
        }
        speculativeDecoding = on
        guard loaded else { return }
        loaded = false
        _ = try ensureReady()
    }

    public func prepare(_ elements: [ModelElement]) throws -> Double {
        _ = try ensureReady()
        switch try request(.prepare(elements)) {
        case .prepared(let prefillMs): return prefillMs
        case .failed(let error): throw GliderError(error)
        default: throw GliderError("unexpected FFI response")
        }
    }

    public func decide(_ elements: [ModelElement], task: String, shortlist: Int?) throws -> ModelDecision {
        _ = try ensureReady()
        recordCall()
        switch try request(.decide(elements, task: task, shortlist: shortlist)) {
        case .decided(let decision): return decision
        case .failed(let error): throw GliderError(error)
        default: throw GliderError("unexpected FFI response")
        }
    }

    public func ground(image: URL, target: String) throws -> GroundPoint {
        _ = try ensureReady()
        recordCall()
        switch try request(.ground(image, target: target)) {
        case .grounded(let point): return point
        case .failed(let error): throw GliderError(error)
        default: throw GliderError("unexpected FFI response")
        }
    }

    public func prepareShuffled(_ elements: [ModelElement]) throws -> Double {
        _ = try ensureReady()
        switch try request(.prepareShuffled(elements)) {
        case .prepared(let prefillMs): return prefillMs
        case .failed(let error): throw GliderError(error)
        default: throw GliderError("unexpected FFI response")
        }
    }

    public func decideShuffled(_ elements: [ModelElement], task: String, shortlist: Int?) throws -> ModelDecision {
        _ = try ensureReady()
        recordCall()
        switch try request(.decideShuffled(elements, task: task, shortlist: shortlist)) {
        case .decided(let decision): return decision
        case .failed(let error): throw GliderError(error)
        default: throw GliderError("unexpected FFI response")
        }
    }

    public func decideShortcuts(_ elements: [ModelElement], task: String, shortlist: Int?) throws -> ModelDecision {
        _ = try ensureReady()
        recordCall()
        switch try request(.decideShortcuts(elements, task: task, shortlist: shortlist)) {
        case .decided(let decision): return decision
        case .failed(let error): throw GliderError(error)
        default: throw GliderError("unexpected FFI response")
        }
    }

    public func prepareRouter(appName: String?, summary: String) throws -> Double {
        _ = try ensureReady()
        switch try request(.prepareRouter(appName: appName, summary: summary)) {
        case .prepared(let prefillMs): return prefillMs
        case .failed(let error): throw GliderError(error)
        default: throw GliderError("unexpected FFI response")
        }
    }

    public func route(_ task: String) throws -> RouteDecision {
        _ = try ensureReady()
        recordCall()
        switch try request(.route(task)) {
        case .routed(let decision): return decision
        case .failed(let error): throw GliderError(error)
        default: throw GliderError("unexpected FFI response")
        }
    }

    public func generate(_ prompt: String, maxTokens: Int) throws -> String {
        try generate(prompt, maxTokens: maxTokens, progress: nil)
    }

    public func generate(_ prompt: String, maxTokens: Int, progress: ReplyProgress?) throws -> String {
        _ = try ensureReady()
        recordCall()
        switch try request(.generate(prompt, maxTokens: maxTokens, progress: progress)) {
        case .generated(let text): return text
        case .failed(let error): throw GliderError(error)
        default: throw GliderError("unexpected FFI response")
        }
    }

    public func answer(image: URL, question: String) throws -> AnswerResult {
        try answer(image: image, question: question, progress: nil)
    }

    public func answer(image: URL, question: String, progress: ReplyProgress?) throws -> AnswerResult {
        _ = try ensureReady()
        recordCall()
        switch try request(.answer(image, question: question, progress: progress)) {
        case .answered(let result): return result
        case .failed(let error): throw GliderError(error)
        default: throw GliderError("unexpected FFI response")
        }
    }

    public func verify(label: String, role: String, task: String) throws -> VerifyResult {
        _ = try ensureReady()
        switch try request(.verify(label: label, role: role, task: task)) {
        case .verified(let result): return result
        case .failed(let error): throw GliderError(error)
        default: throw GliderError("unexpected FFI response")
        }
    }

    public func judge(instructions: String, question: String, answers: [String]) throws -> [Double] {
        _ = try ensureReady()
        recordCall()
        switch try request(.judge(instructions: instructions, question: question, answers: answers)) {
        case .judged(let result): return result
        case .failed(let error): throw GliderError(error)
        default: throw GliderError("unexpected FFI response")
        }
    }

    deinit {
        // Ask the inference thread to drop the base session and the engine,
        // then wait for it — no leaked engine state across processes.
        try? requests.send(.shutdown)
        requests.close()
        _ = done.wait(timeout: .now() + 60)
    }
}

// ---------------------------------------------------------------------------
// Library / dispatch discovery
// ---------------------------------------------------------------------------

/// The app bundle's `Contents/Frameworks/` directory, when the process runs
/// inside a bundle (scripts/build_app.sh embeds the runtime dylibs there).
/// Nil for a bare `swift build` executable.
func bundledFrameworksDir() -> URL? {
    let frameworks = Bundle.main.bundleURL.appendingPathComponent("Contents/Frameworks")
    return FileManager.default.fileExists(atPath: frameworks.path) ? frameworks : nil
}

/// Resolve `liblitert-lm.dylib`: `--litert-lib` flag, then `GLIDER_LITERT_LIB`,
/// then the app bundle's `Contents/Frameworks/` copy, then the dev checkout's
/// `.venv-litert/` copy.
public func resolveLibPath(override: URL?) throws -> URL {
    if let override {
        if FileManager.default.fileExists(atPath: override.path) { return override }
        throw GliderError(
            "LiteRT-LM library not found: \(override.path) (pass --litert-lib or set GLIDER_LITERT_LIB)"
        )
    }
    if let value = ProcessInfo.processInfo.environment["GLIDER_LITERT_LIB"] {
        let path = URL(fileURLWithPath: value)
        if FileManager.default.fileExists(atPath: path.path) { return path }
        throw GliderError("GLIDER_LITERT_LIB does not point at a file: \(path.path)")
    }
    if let frameworks = bundledFrameworksDir() {
        let bundled = frameworks.appendingPathComponent("liblitert-lm.dylib")
        if FileManager.default.fileExists(atPath: bundled.path) { return bundled }
    }
    let defaultPath = repoRoot().appendingPathComponent(DEFAULT_LIB_RELPATH)
    if FileManager.default.fileExists(atPath: defaultPath.path) { return defaultPath }
    throw GliderError(
        "LiteRT-LM library not found: \(defaultPath.path) (pass --litert-lib or set GLIDER_LITERT_LIB)"
    )
}

/// Resolve the Apple Core AI dispatch directory (the directory holding
/// `libLiteRtDispatch_AppleCoreAI.dylib`): `--dispatch-dir` flag, then
/// `GLIDER_DISPATCH_LIB_DIR`, then the app bundle's `Contents/Frameworks/`
/// copy, then the dev checkout's `.venv-litert/` copy.
public func resolveDispatchDir(override: URL?) throws -> URL {
    func contains(_ path: URL) -> Bool {
        FileManager.default.fileExists(atPath: path.appendingPathComponent(DISPATCH_DYLIB_NAME).path)
    }
    if let override {
        if contains(override) { return override }
        throw GliderError(
            "Apple Core AI dispatch library not found: \(override.appendingPathComponent(DISPATCH_DYLIB_NAME).path) (pass --dispatch-dir or set GLIDER_DISPATCH_LIB_DIR)"
        )
    }
    if let value = ProcessInfo.processInfo.environment["GLIDER_DISPATCH_LIB_DIR"] {
        let path = URL(fileURLWithPath: value)
        if contains(path) { return path }
        throw GliderError("GLIDER_DISPATCH_LIB_DIR does not contain \(DISPATCH_DYLIB_NAME): \(path.path)")
    }
    if let frameworks = bundledFrameworksDir() {
        if contains(frameworks) { return frameworks }
    }
    let defaultPath = repoRoot().appendingPathComponent(DEFAULT_DISPATCH_RELPATH)
    if contains(defaultPath) { return defaultPath }
    throw GliderError(
        "Apple Core AI dispatch library not found: \(defaultPath.appendingPathComponent(DISPATCH_DYLIB_NAME).path) (pass --dispatch-dir or set GLIDER_DISPATCH_LIB_DIR)"
    )
}

func packCStringsForEngine(_ targets: [String]) -> (buffer: [CChar], offsets: [Int]) {
    packCStrings(targets)
}
