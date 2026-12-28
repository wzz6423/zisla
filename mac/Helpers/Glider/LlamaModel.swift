import CGliderLlama
import CoreGraphics
import CryptoKit
import Foundation
import GliderCore
import ImageIO
import UniformTypeIdentifiers

enum GliderModelPack {
    struct PreparedPack: Sendable {
        let directory: URL
        let modelURL: URL
        let mmprojURL: URL
    }

    static func validateArchive(at archiveURL: URL, sha256: String, into root: URL) throws -> PreparedPack {
        let fileManager = FileManager.default
        guard GlideModelPackValidation.hasZipMagic(at: archiveURL) else {
            throw GliderError("model archive is missing ZIP header")
        }
        let entries = try listArchiveEntries(at: archiveURL)
        guard !entries.isEmpty, entries.count <= 8 else {
            throw GliderError("model archive entry count is invalid")
        }
        for entry in entries {
            guard GlideModelPackValidation.validateFlatEntryName(entry) != nil else {
                throw GliderError("unsafe entry path in model archive")
            }
        }
        guard entries.contains("manifest.json") else {
            throw GliderError("model archive is missing manifest.json")
        }
        let unpackedRoot = root.appendingPathComponent("unpacked", isDirectory: true)
        let targetDir = unpackedRoot.appendingPathComponent(String(sha256.prefix(16)), isDirectory: true)
        let tempDir = unpackedRoot.appendingPathComponent("tmp-\(UUID().uuidString)", isDirectory: true)
        try fileManager.createDirectory(at: unpackedRoot, withIntermediateDirectories: true)
        try fileManager.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? fileManager.removeItem(at: tempDir) }

        try runUnzip(arguments: ["-q", "-o", archiveURL.path, "-d", tempDir.path])

        var fileSizes: [String: Int64] = [:]
        for entry in entries {
            let item = tempDir.appendingPathComponent(entry)
            let values = try item.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey])
            guard values.isRegularFile == true, values.isSymbolicLink != true else {
                throw GliderError("model archive contains non-regular file")
            }
            fileSizes[entry] = Int64(values.fileSize ?? 0)
        }
        let manifestData = try Data(contentsOf: tempDir.appendingPathComponent("manifest.json"))
        guard let manifest = GlideModelPackValidation.validateManifest(manifestData, fileSizes: fileSizes) else {
            throw GliderError("model archive manifest validation failed")
        }
        for gguf in [manifest.model, manifest.mmproj] {
            guard hasGGUFMagic(at: tempDir.appendingPathComponent(gguf)) else {
                throw GliderError("model file is missing GGUF magic header")
            }
        }

        if fileManager.fileExists(atPath: targetDir.path) {
            try fileManager.removeItem(at: targetDir)
        }
        try fileManager.moveItem(at: tempDir, to: targetDir)
        return PreparedPack(
            directory: targetDir,
            modelURL: targetDir.appendingPathComponent(manifest.model),
            mmprojURL: targetDir.appendingPathComponent(manifest.mmproj)
        )
    }

    static func prepare(archiveURL: URL, sha256: String, in root: URL) throws -> PreparedPack {
        let fileManager = FileManager.default
        let targetDir = root
            .appendingPathComponent("unpacked", isDirectory: true)
            .appendingPathComponent(String(sha256.prefix(16)), isDirectory: true)
        let manifestURL = targetDir.appendingPathComponent("manifest.json")
        if let manifestData = try? Data(contentsOf: manifestURL),
           let children = try? fileManager.contentsOfDirectory(atPath: targetDir.path) {
            var sizes: [String: Int64] = [:]
            var valid = true
            for name in children {
                let item = targetDir.appendingPathComponent(name)
                if let values = try? item.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey]),
                   values.isRegularFile == true, values.isSymbolicLink != true {
                    sizes[name] = Int64(values.fileSize ?? 0)
                } else {
                    valid = false
                    break
                }
            }
            if valid, let manifest = GlideModelPackValidation.validateManifest(manifestData, fileSizes: sizes) {
                let modelURL = targetDir.appendingPathComponent(manifest.model)
                let mmprojURL = targetDir.appendingPathComponent(manifest.mmproj)
                if hasGGUFMagic(at: modelURL), hasGGUFMagic(at: mmprojURL) {
                    return PreparedPack(directory: targetDir, modelURL: modelURL, mmprojURL: mmprojURL)
                }
            }
        }
        return try validateArchive(at: archiveURL, sha256: sha256, into: root)
    }

    private static func hasGGUFMagic(at url: URL) -> Bool {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return false }
        defer { try? handle.close() }
        guard let head = try? handle.read(upToCount: 4) else { return false }
        return head.count == 4 && Array(head) == GlideModelPackValidation.ggufMagic
    }

    private static func listArchiveEntries(at archiveURL: URL) throws -> [String] {
        let process = Process()
        let out = Pipe()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/zipinfo")
        process.arguments = ["-1", archiveURL.path]
        process.standardOutput = out
        process.standardError = FileHandle.nullDevice
        try process.run()
        let data = out.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            throw GliderError("zipinfo failed for model archive")
        }
        return String(decoding: data, as: UTF8.self)
            .split(whereSeparator: \.isNewline)
            .map(String.init)
    }

    private static func runUnzip(arguments: [String]) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/unzip")
        process.arguments = arguments
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            throw GliderError("unzip failed for model archive")
        }
    }
}

final class LlamaModel: Model, @unchecked Sendable {
    private let pack: GliderModelPack.PreparedPack
    private let frameworksDir: URL
    private let lock = NSRecursiveLock()
    private var engine: OpaquePointer?
    private var loadMsValue: Double = 0
    private var routerUseLetters: Bool
    private var lastDecidePrefix: String = ""
    private var routerAppName: String?
    private var routerSummaryText: String = ""

    var name: String { "llama-metal" }
    var loadMs: Double { loadMsValue }

    init(pack: GliderModelPack.PreparedPack, frameworksDir: URL) {
        self.pack = pack
        self.frameworksDir = frameworksDir
        self.routerUseLetters = !routeTargetsValid(routerTargets(useLetters: false))
    }

    deinit {
        if let engine {
            glider_llama_free(engine)
        }
    }

    func ensureReady() throws -> Double {
        lock.lock()
        defer { lock.unlock() }
        if engine != nil { return loadMsValue }
        let start = DispatchTime.now()
        guard let created = glider_llama_create(
            pack.modelURL.path,
            pack.mmprojURL.path,
            frameworksDir.path,
            4096
        ) else {
            throw GliderError("failed to initialize llama.cpp Qwen3-VL engine")
        }
        engine = created
        loadMsValue = Double(DispatchTime.now().uptimeNanoseconds - start.uptimeNanoseconds) / 1_000_000
        return loadMsValue
    }

    func prepare(_ elements: [ModelElement]) throws -> Double {
        lock.lock()
        defer { lock.unlock() }
        _ = try ensureReady()
        let selected = selection(elements, task: "", shortlist: nil)
        lastDecidePrefix = prefixText(prefixLines(selected.candidates))
        return 0
    }

    func prepareRouter(appName: String?, summary: String) throws -> Double {
        lock.lock()
        defer { lock.unlock() }
        _ = try ensureReady()
        routerAppName = appName
        routerSummaryText = summary
        return 0
    }

    func decide(_ elements: [ModelElement], task: String, shortlist: Int?) throws -> ModelDecision {
        lock.lock()
        defer { lock.unlock() }
        _ = try ensureReady()
        guard let engine else { throw GliderError("engine not initialized") }
        let started = DispatchTime.now()
        let selected = selection(elements, task: task, shortlist: shortlist)
        let prefix = prefixText(prefixLines(selected.candidates))
        lastDecidePrefix = prefix
        let prompt = GlideChatPrompt.normalizeToChatML(prefix + suffixText(task))
        var targets = selected.candidates.map(\.id)
        targets.append("none")
        let scores = try scoreCandidates(engine: engine, prompt: prompt, targets: targets)
        let (best, p) = softmaxBest(scores)
        let index: Int? = best + 1 == scores.count ? nil : selected.indices[best]
        let elapsed = Double(DispatchTime.now().uptimeNanoseconds - started.uptimeNanoseconds) / 1_000_000
        return ModelDecision(index: index, p: p, prefillMs: 0, decideMs: elapsed)
    }

    func decideShuffled(_ elements: [ModelElement], task: String, shortlist: Int?) throws -> ModelDecision {
        lock.lock()
        defer { lock.unlock() }
        _ = try ensureReady()
        guard let engine else { throw GliderError("engine not initialized") }
        let started = DispatchTime.now()
        let permutation = shufflePermutation(elements)
        let shuffled = permutation.map { elements[$0] }
        let selected = selection(shuffled, task: task, shortlist: shortlist)
        let prompt = GlideChatPrompt.normalizeToChatML(prefixText(prefixLines(selected.candidates)) + suffixText(task))
        var targets = selected.candidates.map(\.id)
        targets.append("none")
        let scores = try scoreCandidates(engine: engine, prompt: prompt, targets: targets)
        let (best, p) = softmaxBest(scores)
        let index: Int? = best + 1 == scores.count ? nil : permutation[selected.indices[best]]
        let elapsed = Double(DispatchTime.now().uptimeNanoseconds - started.uptimeNanoseconds) / 1_000_000
        return ModelDecision(index: index, p: p, prefillMs: 0, decideMs: elapsed)
    }

    func route(_ task: String) throws -> RouteDecision {
        lock.lock()
        defer { lock.unlock() }
        _ = try ensureReady()
        guard let engine else { throw GliderError("engine not initialized") }
        let started = DispatchTime.now()
        while true {
            let prefix = routerPrefixText(appName: routerAppName, summary: routerSummaryText, useLetters: routerUseLetters)
            let prompt = GlideChatPrompt.normalizeToChatML(prefix + "<|turn>user\n" + suffixText(task))
            let targets = routerTargets(useLetters: routerUseLetters)
            do {
                let scores = try scoreCandidates(engine: engine, prompt: prompt, targets: targets)
                let (best, p) = softmaxBest(scores)
                let route = routeFromTarget(targets[best], useLetters: routerUseLetters)
                let elapsed = Double(DispatchTime.now().uptimeNanoseconds - started.uptimeNanoseconds) / 1_000_000
                return RouteDecision(route: route, p: p, prefillMs: 0, routeMs: elapsed)
            } catch ScoreError.multiToken {
                if !routerUseLetters {
                    routerUseLetters = true
                    continue
                }
                throw GliderError("router letter targets failed single-token scoring")
            }
        }
    }

    func verify(label: String, role: String, task: String) throws -> VerifyResult {
        lock.lock()
        defer { lock.unlock() }
        _ = try ensureReady()
        guard let engine else { throw GliderError("engine not initialized") }
        let started = DispatchTime.now()
        let prefix = lastDecidePrefix.isEmpty ? "<|turn>user\n" : lastDecidePrefix
        let prompt = GlideChatPrompt.normalizeToChatML(
            prefix + verifySuffixText(task: task, label: label, role: role)
        )
        let scores = try scoreCandidates(engine: engine, prompt: prompt, targets: ["yes", "no"])
        let (best, p) = softmaxBest(scores)
        let elapsed = Double(DispatchTime.now().uptimeNanoseconds - started.uptimeNanoseconds) / 1_000_000
        return VerifyResult(
            text: best == 0 ? "yes" : "no",
            pYes: best == 0 ? p : 1 - p,
            firstTokenMs: elapsed,
            totalMs: elapsed
        )
    }

    func judge(instructions: String, question: String, answers: [String]) throws -> [Double] {
        lock.lock()
        defer { lock.unlock() }
        _ = try ensureReady()
        guard let engine else { throw GliderError("engine not initialized") }
        let prompt = "<|im_start|>system\n\(instructions)<|im_end|>\n<|im_start|>user\n\(question)<|im_end|>\n<|im_start|>assistant\n"
        let scores = try scoreCandidates(engine: engine, prompt: prompt, targets: answers)
        let peak = scores.max() ?? 0
        let weights = scores.map { exp($0 - peak) }
        let total = weights.reduce(0, +)
        return weights.map { $0 / total }
    }

    func generate(_ prompt: String, maxTokens: Int) throws -> String {
        lock.lock()
        defer { lock.unlock() }
        _ = try ensureReady()
        guard let engine else { throw GliderError("engine not initialized") }
        let chatPrompt = GlideChatPrompt.normalizeToChatML(prompt)
        let cap = max(64, maxTokens * 16 + 64)
        var buffer = [CChar](repeating: 0, count: cap)
        let rc = glider_llama_generate(engine, chatPrompt, Int32(maxTokens), &buffer, Int32(cap))
        guard rc == 0 else { throw GliderError("llama generation failed") }
        let raw = buffer.withUnsafeBufferPointer { ptr in
            String(cString: ptr.baseAddress!)
        }
        return raw.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func ground(image: URL, target: String) throws -> GroundPoint {
        lock.lock()
        defer { lock.unlock() }
        _ = try ensureReady()
        guard let engine else { throw GliderError("engine not initialized") }
        let resizedURL = try Self.downscaleImageIfNeeded(image, maxDimension: 960)
        defer {
            if resizedURL != image {
                try? FileManager.default.removeItem(at: resizedURL)
            }
        }
        // Matches V3.5 training prompt format with mtmd's default media marker.
        let userText = "<__media__>Point to the \(target).\nReply ONLY with normalized [y, x] coordinates in 0..1000 (y first, x second)."
        let prompt = "<|im_start|>user\n\(userText)<|im_end|>\n<|im_start|>assistant\n"
        var buffer = [CChar](repeating: 0, count: 512)
        let rc = glider_llama_vision_generate(
            engine,
            resizedURL.path,
            prompt,
            GROUND_MAX_OUTPUT_TOKENS,
            &buffer,
            Int32(buffer.count)
        )
        guard rc == 0 else { throw GliderError("llama vision grounding failed") }
        let raw = buffer.withUnsafeBufferPointer { ptr in
            String(cString: ptr.baseAddress!)
        }.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let (y, x) = groundPoint(raw) else {
            throw GliderError("unparseable ground output: \(raw.prefix(200))")
        }
        return GroundPoint(y: y, x: x, raw: raw)
    }

    func answer(image: URL, question: String) throws -> AnswerResult {
        lock.lock()
        defer { lock.unlock() }
        _ = try ensureReady()
        guard let engine else { throw GliderError("engine not initialized") }
        let started = DispatchTime.now()
        let resizedURL = try Self.downscaleImageIfNeeded(image, maxDimension: 960)
        defer {
            if resizedURL != image {
                try? FileManager.default.removeItem(at: resizedURL)
            }
        }
        let prompt = "<|im_start|>user\n<__media__>\(question)<|im_end|>\n<|im_start|>assistant\n"
        var buffer = [CChar](repeating: 0, count: 4096)
        let rc = glider_llama_vision_generate(
            engine,
            resizedURL.path,
            prompt,
            ANSWER_MAX_OUTPUT_TOKENS,
            &buffer,
            Int32(buffer.count)
        )
        guard rc == 0 else { throw GliderError("llama vision answer failed") }
        let raw = buffer.withUnsafeBufferPointer { ptr in
            String(cString: ptr.baseAddress!)
        }.trimmingCharacters(in: .whitespacesAndNewlines)
        let elapsed = Double(DispatchTime.now().uptimeNanoseconds - started.uptimeNanoseconds) / 1_000_000
        return AnswerResult(text: raw, firstTokenMs: elapsed, totalMs: elapsed)
    }

    private enum ScoreError: Error { case multiToken }

    private func scoreCandidates(engine: OpaquePointer, prompt: String, targets: [String]) throws -> [Double] {
        let cStrings: [UnsafeMutablePointer<CChar>?] = targets.map { strdup($0) }
        defer {
            for ptr in cStrings { free(ptr) }
        }
        var scores = [Float](repeating: 0, count: targets.count)
        let rc = cStrings.withUnsafeBufferPointer { buf in
            buf.baseAddress!.withMemoryRebound(to: UnsafePointer<CChar>?.self, capacity: targets.count) { ptr in
                glider_llama_score(engine, prompt, ptr, Int32(targets.count), &scores)
            }
        }
        if rc == -2 { throw ScoreError.multiToken }
        guard rc == 0 else { throw GliderError("llama scoring failed") }
        return scores.map(Double.init)
    }

    private static func downscaleImageIfNeeded(_ sourceURL: URL, maxDimension: Int) throws -> URL {
        guard let source = CGImageSourceCreateWithURL(sourceURL as CFURL, nil),
              let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = props[kCGImagePropertyPixelWidth] as? Int,
              let height = props[kCGImagePropertyPixelHeight] as? Int else {
            return sourceURL
        }
        if max(width, height) <= maxDimension {
            return sourceURL
        }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: maxDimension,
            kCGImageSourceCreateThumbnailWithTransform: true,
        ]
        guard let thumb = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            return sourceURL
        }
        let tempURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("glider-ground-\(UUID().uuidString).jpg")
        guard let dest = CGImageDestinationCreateWithURL(
            tempURL as CFURL,
            UTType.jpeg.identifier as CFString,
            1,
            nil
        ) else {
            return sourceURL
        }
        CGImageDestinationAddImage(dest, thumb, [kCGImageDestinationLossyCompressionQuality: 0.9] as CFDictionary)
        guard CGImageDestinationFinalize(dest) else {
            try? FileManager.default.removeItem(at: tempURL)
            return sourceURL
        }
        return tempURL
    }
}
