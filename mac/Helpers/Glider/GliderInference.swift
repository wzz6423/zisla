import CoreGraphics
import CryptoKit
import Foundation
import ImageIO
import os.lock
import Vision
import GliderCore
import GliderOnboarding

@main
struct GliderInference {
    private enum Failure: Error { case unavailable, unsupported }
    private static let minimumUpdatedBytes: Int64 = 1_048_576
    private static let decompositionCache = OSAllocatedUnfairLock<
        (modelID: ObjectIdentifier, task: String, steps: [GlideInferenceRequest.DecomposedStep])?
    >(initialState: nil)

    private static func write(_ line: String) {
        FileHandle.standardOutput.write(Data((line + "\n").utf8))
    }

    private static func proxySession() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        guard ProcessInfo.processInfo.environment["GLIDER_PROXY_ENABLED"] == "1",
              let value = ProcessInfo.processInfo.environment["GLIDER_PROXY_URL"]?.trimmingCharacters(in: .whitespacesAndNewlines),
              let url = URL(string: value), let host = url.host,
              let scheme = url.scheme?.lowercased(), ["http", "https", "socks5", "socks5h"].contains(scheme) else {
            return URLSession(configuration: configuration)
        }
        let port = url.port ?? ((scheme == "socks5" || scheme == "socks5h") ? 1080 : (scheme == "https" ? 443 : 80))
        if scheme == "socks5" || scheme == "socks5h" {
            configuration.connectionProxyDictionary = [
                kCFNetworkProxiesSOCKSEnable as String: true,
                kCFNetworkProxiesSOCKSProxy as String: host,
                kCFNetworkProxiesSOCKSPort as String: port,
            ]
        } else {
            configuration.connectionProxyDictionary = [
                kCFNetworkProxiesHTTPEnable as String: true,
                kCFNetworkProxiesHTTPProxy as String: host,
                kCFNetworkProxiesHTTPPort as String: port,
                kCFNetworkProxiesHTTPSEnable as String: true,
                kCFNetworkProxiesHTTPSProxy as String: host,
                kCFNetworkProxiesHTTPSPort as String: port,
            ]
        }
        return URLSession(configuration: configuration)
    }

    private static func downloadUpdatedModel(into root: URL, urls: [String]) async throws {
        let fileManager = FileManager.default
        try fileManager.createDirectory(at: root, withIntermediateDirectories: true)
        let stagingDir = root.deletingLastPathComponent().appendingPathComponent("staging", isDirectory: true)
        try fileManager.createDirectory(at: stagingDir, withIntermediateDirectories: true)
        let staged = stagingDir.appendingPathComponent("\(GlideGemma.filename).update.\(UUID().uuidString)")
        let destination = root.appendingPathComponent(GlideGemma.filename)
        let receiptFile = GlideGemma.receiptURL(in: root)
        defer { try? fileManager.removeItem(at: staged) }

        let session = proxySession()
        defer { session.invalidateAndCancel() }
        var lastError: Error = Failure.unavailable
        for rawURL in urls {
            guard let url = URL(string: rawURL) else { continue }
            var request = URLRequest(url: url)
            request.cachePolicy = .reloadIgnoringLocalCacheData
            do {
                let (bytes, response) = try await session.bytes(for: request)
                guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
                    throw Failure.unavailable
                }
                try? fileManager.removeItem(at: staged)
                fileManager.createFile(atPath: staged.path, contents: nil)
                let handle = try FileHandle(forWritingTo: staged)
                defer { try? handle.close() }
                let expectedLength = http.expectedContentLength > 0 ? http.expectedContentLength : GlideGemma.bytes
                var received: Int64 = 0
                var lastPercent = -1
                var hasher = SHA256()
                var buffer = Data()
                buffer.reserveCapacity(1 << 20)
                for try await byte in bytes {
                    try Task.checkCancellation()
                    buffer.append(byte)
                    if buffer.count >= (1 << 18) {
                        hasher.update(data: buffer)
                        try handle.write(contentsOf: buffer)
                        received += Int64(buffer.count)
                        buffer.removeAll(keepingCapacity: true)
                        let percent = min(99, Int(received * 100 / max(expectedLength, 1)))
                        if percent != lastPercent {
                            lastPercent = percent
                            write(String(percent))
                        }
                    }
                }
                if !buffer.isEmpty {
                    hasher.update(data: buffer)
                    try handle.write(contentsOf: buffer)
                    received += Int64(buffer.count)
                }
                try handle.synchronize()
                if http.expectedContentLength > 0, received != http.expectedContentLength {
                    throw Failure.unavailable
                }
                guard received >= minimumUpdatedBytes else { throw Failure.unavailable }
                let digest = hasher.finalize().map { String(format: "%02x", $0) }.joined()
                let unpackedTarget = root
                    .appendingPathComponent("unpacked", isDirectory: true)
                    .appendingPathComponent(String(digest.prefix(16)), isDirectory: true)
                let hadUnpacked = fileManager.fileExists(atPath: unpackedTarget.path)
                let pack = try GliderModelPack.validateArchive(at: staged, sha256: digest, into: root)
                let receipt = GlideGemma.Receipt(bytes: received, sha256: digest)
                let receiptData = try JSONEncoder().encode(receipt)
                do {
                    if fileManager.fileExists(atPath: destination.path) {
                        _ = try fileManager.replaceItemAt(destination, withItemAt: staged)
                    } else {
                        try fileManager.moveItem(at: staged, to: destination)
                    }
                    try receiptData.write(to: receiptFile, options: .atomic)
                } catch {
                    if !hadUnpacked {
                        try? fileManager.removeItem(at: pack.directory)
                    }
                    throw error
                }
                cleanupLegacyArtifacts(in: root, keepingDigest: digest)
                write("100")
                return
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                try? fileManager.removeItem(at: staged)
                lastError = error
            }
        }
        throw lastError
    }

    private static func cleanupLegacyArtifacts(in root: URL, keepingDigest digest: String) {
        let fileManager = FileManager.default
        let legacyItems = [
            root.appendingPathComponent(GlideGemma.legacyFilename),
            GlideGemma.receiptURL(in: root, for: GlideGemma.legacyFilename),
            root.appendingPathComponent("litert-cache", isDirectory: true),
        ]
        for item in legacyItems where fileManager.fileExists(atPath: item.path) {
            try? fileManager.removeItem(at: item)
        }
        let unpacked = root.appendingPathComponent("unpacked", isDirectory: true)
        let keepName = String(digest.prefix(16))
        if let children = try? fileManager.contentsOfDirectory(atPath: unpacked.path) {
            for child in children where child != keepName {
                try? fileManager.removeItem(at: unpacked.appendingPathComponent(child))
            }
        }
    }

    static func main() async {
        do {
            let arguments = CommandLine.arguments
            guard arguments.count == 3, ["install", "update", "serve"].contains(arguments[1]) else { throw Failure.unavailable }
            let root = URL(fileURLWithPath: arguments[2], isDirectory: true)
            let expected = GlideGemma.expectedArtifact(in: root)
            let artifact = ModelArtifact(
                id: GlideGemma.filename, group: "model", name: GlideGemma.name, dest: GlideGemma.filename,
                url: GlideGemma.downloadURLs[0], sha256: expected.sha256, bytes: expected.bytes,
                license: "Apache-2.0", licenseURL: "https://www.apache.org/licenses/LICENSE-2.0", gated: false
            )
            let manager = DownloadManager()
            let staged = manager.stagedURL(for: artifact, modelsRoot: root)
            let file = manager.installedURL(artifact, modelsRoot: root)
            let receiptFile = GlideGemma.receiptURL(in: root)
            for url in [root, staged.deletingLastPathComponent(), staged, file, receiptFile] {
                guard (try? FileManager.default.destinationOfSymbolicLink(atPath: url.path)) == nil else {
                    throw Failure.unavailable
                }
            }
            if arguments[1] == "update" {
                try await downloadUpdatedModel(into: root, urls: GlideGemma.downloadURLs)
                return
            }
            if arguments[1] == "install" {
                let installedCurrent = FileManager.default.fileExists(atPath: file.path)
                    && (try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize).map(Int64.init) == expected.bytes
                    && DownloadManager.sha256OfFile(file) == expected.sha256
                if !installedCurrent {
                    manager.onProgress = { progress in
                        write(String(min(99, progress.received * 100 / max(expected.bytes, 1))))
                    }
                    for (index, url) in GlideGemma.downloadURLs.enumerated() {
                        var source = artifact
                        source.url = url
                        do {
                            try await manager.fetch(source, modelsRoot: root)
                            let pack = try GliderModelPack.validateArchive(at: staged, sha256: expected.sha256, into: root)
                            do {
                                try manager.install(source, modelsRoot: root)
                            } catch {
                                try? FileManager.default.removeItem(at: pack.directory)
                                throw error
                            }
                            cleanupLegacyArtifacts(in: root, keepingDigest: expected.sha256)
                            break
                        } catch is CancellationError {
                            throw CancellationError()
                        } catch {
                            try? FileManager.default.removeItem(at: staged)
                            if index == GlideGemma.downloadURLs.count - 1 { throw error }
                        }
                    }
                }
                write("100")
                return
            }
            guard let installedArtifact = GlideGemma.installedArtifact(in: root),
                  DownloadManager.sha256OfFile(installedArtifact.url) == installedArtifact.sha256 else {
                throw Failure.unavailable
            }
            let frameworks = URL(fileURLWithPath: arguments[0]).deletingLastPathComponent()
                .deletingLastPathComponent().appendingPathComponent("Frameworks")
            let library = frameworks.appendingPathComponent("liblitert-lm.dylib")
            let activeFile = installedArtifact.url
            let model: any Model
            if GlideModelPackValidation.hasZipMagic(at: activeFile) {
                let pack = try GliderModelPack.prepare(
                    archiveURL: activeFile,
                    sha256: installedArtifact.sha256,
                    in: root
                )
                model = LlamaModel(pack: pack, frameworksDir: frameworks)
            } else {
                model = try spawnModel(model: activeFile, litertLib: library, dispatchDir: frameworks)
            }
            _ = try model.ensureReady()
            while let line = readLine() {
                let request = try JSONDecoder().decode(GlideInferenceRequest.self, from: Data(line.utf8))
                let reply: GlideInferenceReply
                do {
                    reply = try next(request, model: model, file: activeFile, library: library, frameworks: frameworks)
                } catch Failure.unsupported {
                    reply = .init(step: nil, history: "")
                }
                write(String(decoding: try JSONEncoder().encode(reply), as: UTF8.self))
            }
        } catch {
            exit(EXIT_FAILURE)
        }
    }

    static func next(
        _ request: GlideInferenceRequest, model: any Model, file: URL, library: URL, frameworks: URL
    ) throws -> GlideInferenceReply {
        if request.mode == .predict {
            let prompt = GlideInferenceRequest.predictionPrompt(
                app: request.app,
                elements: request.elements,
                recentCommands: request.recentCommands ?? [],
                languageCode: request.languageCode ?? "zh-Hans"
            )
            let raw = try model.generate(prompt, maxTokens: 24)
            let prediction = GlideInferenceRequest.parsePrediction(
                raw,
                lastCompletedCommand: request.recentCommands?.first
            )
            return GlideInferenceReply(step: nil, history: "", prediction: prediction)
        }
        guard let image = request.image else { throw Failure.unsupported }
        let elements = request.elements.map {
            Element(id: String($0.id), role: $0.role, label: $0.label, x: Double($0.x), y: Double($0.y),
                    width: 0, height: 0, enabled: true)
        }
        let action: PlannedAction
        var directElementID: Int?
        var directVisionPoint: (x: Int, y: Int)?
        var clickCount = 1
        var vision: VisionInfo?
        var review = false
        var complete = false
        var replacingQuery: String?
        var customHistory: String?
        var collectionDoneContext: [String]?
        var allowRepeatHistory = false
        guard let plan = request.plan else { throw Failure.unsupported }
        let remainingClicks = plan.remainingClicks(after: request.done)
        let requestedClick = remainingClicks?.first

        func isAcceptable(_ candidate: PlannedAction) -> Bool {
            switch candidate {
            case .click(let element, let x, let y):
                if GlideInferenceRequest.isPlayerChromeToggle(
                    role: element.role, label: element.label, task: request.task
                ) {
                    return false
                }
                if GlideInferenceRequest.isUnaskedUndoControl(
                    label: element.label, role: element.role, task: request.task
                ) {
                    return false
                }
                if GlideInferenceRequest.isWindowCloseControl(
                    role: element.role, label: element.label, x: Int(x), y: Int(y), task: request.task
                ) {
                    return false
                }
                return "click \(element.label)" != request.done.last
            case .clickPoint(_, _, let target):
                if GlideInferenceRequest.isPlayerChromeToggle(
                    role: "AXButton", label: target, task: request.task
                ) {
                    return false
                }
                return true
            case .answer:
                return !GlideInferenceRequest.isPrematureCompletion(task: request.task, done: request.done)
            case .press(let combo):
                return GlideInferenceRequest.allowsShortcut(combo.keys, in: request.task)
            case .type, .scroll, .point:
                return true
            case .ask, .decline, .open, .openURL, .drag, .highlight:
                return false
            }
        }

        func decomposeSteps(for task: String) throws -> [GlideInferenceRequest.DecomposedStep] {
            let modelID = ObjectIdentifier(model as AnyObject)
            if let cached = decompositionCache.withLock({ $0 }),
               cached.modelID == modelID, cached.task == task {
                return cached.steps
            }
            let raw = try model.generate(GlideInferenceRequest.decomposePrompt(task: task), maxTokens: 32)
            let steps = GlideInferenceRequest.parseDecomposedSteps(raw, task: task)
            decompositionCache.withLock { $0 = (modelID, task, steps) }
            return steps
        }

        func clickableCandidates(query: String, excludeSearchButtons: Bool) -> [GlideInferenceRequest.Element] {
            GlideInferenceRequest.shortlistedCandidates(
                task: request.task,
                query: query,
                done: request.done,
                elements: request.elements,
                excludeTextFields: true,
                excludeSearchButtons: excludeSearchButtons,
                limit: maxModelIds
            )
        }

        func element(from selected: GlideInferenceRequest.Element) throws -> Element {
            let matches = request.elements.filter { $0.id == selected.id }
            guard matches.count == 1 else { throw Failure.unsupported }
            return Element(
                id: String(selected.id), role: selected.role, label: selected.label,
                x: Double(selected.x), y: Double(selected.y), width: 0, height: 0, enabled: true
            )
        }

        var cachedVisualRegions: [GlideInferenceRequest.TextRegion]?
        func visualRegions() -> [GlideInferenceRequest.TextRegion] {
            if let cachedVisualRegions { return cachedVisualRegions }
            let regions = Self.recognizeVisualText(in: image)
            cachedVisualRegions = regions
            return regions
        }

        func emitVisualClick(x: Int, y: Int, label: String, count: Int = 1) -> (action: PlannedAction, directID: Int?) {
            let clampedX = min(999, max(0, x))
            let clampedY = min(999, max(0, y))
            directVisionPoint = (clampedX, clampedY)
            clickCount = count
            return (.clickPoint(x: Double(clampedX), y: Double(clampedY), target: label), nil)
        }

        func visualGroundPoint(target: String, allowTrafficLightZone: Bool = true) -> (x: Int, y: Int)? {
            guard !GlideInferenceRequest.isUnaskedUndoControl(
                      label: target, role: "AXButton", task: request.task
                  ),
                  let point = try? model.ground(image: image, target: target),
                  (0...1000).contains(point.x), (0...1000).contains(point.y) else {
                return nil
            }
            let x = min(999, Int(point.x))
            let y = min(999, Int(point.y))
            guard !GlideInferenceRequest.isWindowCloseControl(
                role: "AXButton", label: target, x: x, y: y, task: request.task
            ) else { return nil }
            if !allowTrafficLightZone && x <= 60 && y <= 45 { return nil }
            return (x, y)
        }

        func recoverNavigation(clickable: [GlideInferenceRequest.Element]) -> (action: PlannedAction, directID: Int?, history: String)? {
            guard GlideInferenceRequest.navigationRecoveryCount(in: request.done) < 3 else {
                if clickable.count >= 8, !request.done.contains("scroll down") {
                    return (.scroll(direction: .down, amount: 4, at: nil), nil, "scroll down")
                }
                return nil
            }
            if let navAX = request.elements.first(where: { elem in
                GlideInferenceRequest.isNavigationRecoveryControl(role: elem.role, label: elem.label)
                    && !GlideInferenceRequest.isWindowCloseControl(
                        role: elem.role, label: elem.label, x: elem.x, y: elem.y, task: request.task
                    )
                    && !request.done.contains("nav: click \(elem.label)")
                    && !request.done.contains("click \(elem.label)")
            }), let chosen = try? element(from: navAX) {
                return (.click(element: chosen, x: chosen.x, y: chosen.y), navAX.id, "nav: click \(navAX.label)")
            }
            if let navOCR = visualRegions().first(where: { region in
                GlideInferenceRequest.isNavigationRecoveryControl(role: "AXButton", label: region.text)
                    && !GlideInferenceRequest.isWindowCloseControl(
                        role: "AXButton", label: region.text, x: region.x, y: region.y, task: request.task
                    )
                    && !request.done.contains("nav: click \(region.text)")
                    && !request.done.contains("click \(region.text)")
            }) {
                let emitted = emitVisualClick(x: navOCR.x, y: navOCR.y, label: navOCR.text)
                return (emitted.action, emitted.directID, "nav: click \(navOCR.text)")
            }
            if !request.done.contains("press Escape") {
                let escape = KeyCombo(modifiers: [], key: "escape")
                return (.press(escape), nil, "press Escape")
            }
            if (request.done.contains("press Escape") || request.screenUnchanged == true),
               !request.done.contains("nav: vision-back") {
                for probe in ["two inward arrows icon at bottom left", "back arrow icon"] {
                    if let point = visualGroundPoint(target: probe, allowTrafficLightZone: false) {
                        let emitted = emitVisualClick(x: point.x, y: point.y, label: probe)
                        return (emitted.action, emitted.directID, "nav: vision-back")
                    }
                }
            }
            if clickable.count >= 8, !request.done.contains("scroll down") {
                return (.scroll(direction: .down, amount: 4, at: nil), nil, "scroll down")
            }
            return nil
        }

        func searchEntry(for queryToType: String) -> (action: PlannedAction, directID: Int?)? {
            let fields = elements.filter {
                searchFieldTarget([$0]) != nil
                    || GlideInferenceRequest.isSearchField(role: $0.role, label: $0.label)
            }
            if let field = fields.first {
                return (.type(text: queryToType, into: field), Int(field.id))
            }
            if replacingQuery != nil || request.done.last.map(GlideInferenceRequest.isSearchTriggerClick) == true {
                return (.type(text: queryToType, into: nil), nil)
            }
            let buttons = elements.filter {
                GlideInferenceRequest.isSearchButton(role: $0.role, label: $0.label)
                    && !request.done.contains("click \($0.label)")
            }
            if let button = buttons.first {
                return (.click(element: button, x: button.x, y: button.y), Int(button.id))
            }
            if let hit = GlideInferenceRequest.bestVisualTextMatch(
                for: "搜索", mode: .searchTrigger, done: request.done, task: request.task, in: visualRegions()
            ) {
                return emitVisualClick(x: hit.x, y: hit.y, label: hit.text)
            }
            if !request.done.contains("click search bar"),
               let point = visualGroundPoint(target: "search bar") {
                return emitVisualClick(x: point.x, y: point.y, label: "search bar")
            }
            return nil
        }

        func resolveClick(
            target: String,
            mode: GlideInferenceRequest.VisualMatchMode,
            threshold: Double,
            isSectionNavigation: Bool = false,
            allowVisionGround: Bool = true,
            allowRecovery: Bool = true,
            effectiveDone: [String]? = nil,
            isCollectionPlayback: Bool = false
        ) throws -> (action: PlannedAction, directID: Int?) {
            let activeDone = effectiveDone ?? request.done
            let rawClickable = clickableCandidates(
                query: target,
                excludeSearchButtons: !GlideInferenceRequest.isSearchButton(role: "AXButton", label: target)
            )
            let clickable = isSectionNavigation
                ? rawClickable.filter { elem in
                    let label = elem.label.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                    if GlideMediaPlaybackState.isPlayLabel(label) { return false }
                    if elem.y >= 700, ["暂停", "暂停播放", "pause", "下一首", "上一首", "next", "previous"].contains(label) {
                        return false
                    }
                    return true
                }
                : rawClickable
            // A row button may have the exact verb while the collection button exists only in the image.
            let expectsCollection = isCollectionPlayback
                || GlideInferenceRequest.targetsCollection(action: target, task: request.task, done: activeDone)
            if expectsCollection, !needsConfirmation(task: request.task, label: target) {
                let buttons = clickable.filter { GlideInferenceRequest.collectionVerb(in: $0.label) == target.lowercased() }
                if let button = buttons.first {
                    let chosen = try element(from: button)
                    return (.click(element: chosen, x: chosen.x, y: chosen.y), button.id)
                }
                let matches = visualRegions().filter {
                    GlideInferenceRequest.collectionVerb(in: $0.text) == target.lowercased()
                        && !request.isSearchInput(x: $0.x, y: $0.y)
                }
                if let hit = GlideInferenceRequest.bestVisualTextMatch(
                    for: target, mode: mode, done: activeDone, task: request.task, in: matches, preferSidebar: false
                ) {
                    return emitVisualClick(x: hit.x, y: hit.y, label: hit.text)
                }
                // Never fall back to a bottom-bar transport Play button when a collection page has not exposed Play All.
                if request.playbackStillPaused != true,
                   target.lowercased() == "播放" || target.lowercased() == "play",
                   let nonTransportPlay = clickable.first(where: { $0.y < 700 && GlideMediaPlaybackState.isPlayLabel($0.label) }) {
                    let chosen = try element(from: nonTransportPlay)
                    return (.click(element: chosen, x: chosen.x, y: chosen.y), nonTransportPlay.id)
                }
                if request.playbackStillPaused != true,
                   GlideInferenceRequest.isPlaybackRequest(request.task),
                   !visualRegions().contains(where: { $0.y < 700 && GlideMediaPlaybackState.isPlayLabel($0.text) }) {
                    throw Failure.unsupported
                }
            }
            // Tier 0: Exact/unique lexical AX match avoids model decide, OCR, and grounding latency.
            if let direct = GlideInferenceRequest.uniqueDirectElement(
                for: target, in: clickable, isSectionNavigation: isSectionNavigation
            ) {
                let chosen = try element(from: direct)
                return (.click(element: chosen, x: chosen.x, y: chosen.y), direct.id)
            }
            if GlideInferenceRequest.isPureMinimizeRequest(target) {
                throw Failure.unsupported
            }
            if !clickable.isEmpty,
               let pick = try? model.decide(
                   clickable.map { ModelElement(role: $0.role, label: $0.label) },
                   task: "click \(target)",
                   shortlist: nil
               ),
               let idx = pick.index, idx < clickable.count, pick.p >= threshold {
                let candidate = clickable[idx]
                let isWeakSubLabel = isSectionNavigation
                    && candidate.label.count < target.count
                    && !candidate.label.localizedCaseInsensitiveContains(target)
                if !isWeakSubLabel {
                    let chosen = try element(from: candidate)
                    return (.click(element: chosen, x: chosen.x, y: chosen.y), candidate.id)
                }
            }
            // Tier 2: Video-frame OCR matching when AX misses or omits custom controls.
            if let hit = GlideInferenceRequest.bestVisualTextMatch(
                for: target, mode: mode, done: activeDone, task: request.task, in: visualRegions(), preferSidebar: isSectionNavigation
            ) {
                return emitVisualClick(x: hit.x, y: hit.y, label: hit.text)
            }
            // Named sections are rendered as text when navigation is visible, whereas vision grounding
            // always emits coordinates even on overlay or detail views that need navigation recovery first.
            if isSectionNavigation, allowRecovery, let recovery = recoverNavigation(clickable: clickable) {
                customHistory = recovery.history
                return (recovery.action, recovery.directID)
            }
            // Tier 3: Multimodal vision grounding on the raw frame (for icon-only buttons).
            if allowVisionGround, let point = visualGroundPoint(target: target) {
                return emitVisualClick(x: point.x, y: point.y, label: target)
            }
            if allowRecovery, let recovery = recoverNavigation(clickable: clickable) {
                customHistory = recovery.history
                return (recovery.action, recovery.directID)
            }
            throw Failure.unsupported
        }

        func resolveResidualAction() -> (action: PlannedAction, directID: Int?)? {
            guard let residual = GlideInferenceRequest.remainingActionTarget(
                task: request.task, done: request.done
            ) else { return nil }
            return try? resolveClick(
                target: residual,
                mode: .click,
                threshold: 0.45,
                isSectionNavigation: false,
                allowVisionGround: false,
                allowRecovery: false
            )
        }

        func executeDecomposed(
            _ steps: [GlideInferenceRequest.DecomposedStep]
        ) throws -> (action: PlannedAction, directID: Int?) {
            // Once a playback click has already started playback, never issue a second playback click.
            if GlideInferenceRequest.isPlaybackRequest(request.task),
               GlideInferenceRequest.hasPerformedPlaybackAction(in: request.done),
               case .playing = GlideMediaPlaybackState.detect(in: request.elements) {
                return (.answer(text: request.task), nil)
            }
            let completed = GlideInferenceRequest.completedStepCount(in: request.done)
            guard completed < steps.count else {
                if steps.count == 1, let residual = resolveResidualAction() {
                    return residual
                }
                return (.answer(text: request.task), nil)
            }
            switch steps[completed] {
            case .key(let combo):
                guard let keyCombo = agentKeys(combo) else { throw Failure.unsupported }
                return (.press(keyCombo), nil)
            case .click(let target):
                if completed == 0, steps.count == 2, case .click(let act) = steps[1],
                   GlideInferenceRequest.isAlreadyInSection(
                       target, actionTarget: act, task: request.task,
                       elements: request.elements, visualRegions: visualRegions()
                   ) {
                    collectionDoneContext = ["click \(target)"]
                    return try resolveClick(
                        target: act,
                        mode: .click,
                        threshold: 0.45,
                        isSectionNavigation: false,
                        effectiveDone: collectionDoneContext
                    )
                }
                let isCollectionPlayback = completed == 1
                    && steps.count == 2
                    && GlideInferenceRequest.isPlaybackRequest(request.task)
                    && (target.lowercased() == "播放" || target.lowercased() == "play")
                return try resolveClick(
                    target: target,
                    mode: .click,
                    threshold: 0.45,
                    isSectionNavigation: steps.count >= 2 && completed == 0,
                    isCollectionPlayback: isCollectionPlayback
                )
            case .find(let name):
                let shortened = GlideInferenceRequest.shortenedSearchQuery(from: name)
                let hasTypedPrimary = request.done.contains("type \"\(name)\"")
                let hasTypedShortened = shortened.map { request.done.contains("type \"\($0)\"") } ?? false
                let activeQuery = hasTypedShortened ? (shortened ?? name) : name
                let clickable = clickableCandidates(query: activeQuery, excludeSearchButtons: true)
                func isResult(_ label: String, x: Int, y: Int) -> Bool {
                    guard !request.isSearchInput(x: x, y: y) else { return false }
                    // A partial name on the initial page is not evidence that a search has taken place.
                    return hasTypedPrimary || label.localizedCaseInsensitiveContains(name)
                }
                let results = clickable.filter { isResult($0.label, x: $0.x, y: $0.y) }
                let ranked = GlideInferenceRequest.bestRankedFindMatch(query: activeQuery, in: results)
                // Prefer a full visible name to a partial AX label. Never match the search value itself.
                if ranked?.label.caseInsensitiveCompare(activeQuery) != .orderedSame,
                   let hit = GlideInferenceRequest.bestVisualTextMatch(
                       for: activeQuery, mode: .find, done: request.done, task: request.task,
                       in: visualRegions().filter { isResult($0.text, x: $0.x, y: $0.y) }
                   ), GlideInferenceRequest.findMatchScore(label: hit.text, query: activeQuery)
                   > GlideInferenceRequest.findMatchScore(label: ranked?.label ?? "", query: activeQuery) {
                    return emitVisualClick(x: hit.x, y: hit.y, label: hit.text)
                }
                if let ranked {
                    let chosen = try element(from: ranked)
                    return (.click(element: chosen, x: chosen.x, y: chosen.y), ranked.id)
                }
                let queryToType: String?
                if !hasTypedPrimary {
                    guard request.done.last?.hasPrefix("type ") != true else { throw Failure.unsupported }
                    queryToType = name
                } else if let shortened, !hasTypedShortened {
                    queryToType = shortened
                } else {
                    queryToType = nil
                }
                if let queryToType {
                    if hasTypedPrimary {
                        guard request.done.last == "type \"\(name)\"" else { throw Failure.unsupported }
                        replacingQuery = name
                    }
                    if let entry = searchEntry(for: queryToType) { return entry }
                }
                guard !hasTypedPrimary else { throw Failure.unsupported }
                if let recovery = recoverNavigation(clickable: clickable) {
                    customHistory = recovery.history
                    return (recovery.action, recovery.directID)
                }
                throw Failure.unsupported
            }
        }

        func fallbackSingleClick(_ steps: [GlideInferenceRequest.DecomposedStep]) throws -> (action: PlannedAction, directID: Int?) {
            guard steps.count == 1, case .click(let target) = steps[0] else {
                throw Failure.unsupported
            }
            if GlideInferenceRequest.completedStepCount(in: request.done) >= 1 {
                if let residual = resolveResidualAction() {
                    return residual
                }
                return (.answer(text: request.task), nil)
            }
            return try resolveClick(target: target, mode: .click, threshold: 0.65)
        }

        if remainingClicks != nil {
            if let requestedClick {
                let name = String(requestedClick.dropFirst("click ".count))
                if let index = GlideInferenceRequest.Element.uniqueClickIndex(named: name, in: request.elements) {
                    let target = elements[index]
                    guard !request.isSearchInput(x: request.elements[index].x, y: request.elements[index].y)
                    else { throw Failure.unsupported }
                    action = .click(element: target, x: target.x, y: target.y)
                } else {
                    let matches = visualRegions().filter {
                        $0.text == name && !request.isSearchInput(x: $0.x, y: $0.y)
                    }
                    guard matches.count == 1, let hit = matches.first else { throw Failure.unsupported }
                    action = emitVisualClick(x: hit.x, y: hit.y, label: name).action
                }
            } else {
                action = .answer(text: request.task)
            }
        } else if let query = plan.query {
            if request.done.contains("type \"\(query)\"") {
                guard plan.orderedClicks == nil else { throw Failure.unsupported }
                if request.done.contains(where: { $0.lowercased() == "press return" || $0 == "press ↩" }) {
                    action = .answer(text: request.task)
                } else {
                    action = .press(KeyCombo(modifiers: [], key: "return"))
                    customHistory = "press return"
                }
            } else {
                guard let entry = searchEntry(for: query) else { throw Failure.unsupported }
                action = entry.action
                directElementID = entry.directID
            }
        } else if GlideInferenceRequest.isPureCloseWindowRequest(request.task) {
            let closeButtons = request.elements.filter { $0.role == GlideWindowButton.close.rawValue }
            guard closeButtons.count == 1, let closeButton = closeButtons.first else {
                throw Failure.unsupported
            }
            let chosen = try element(from: closeButton)
            action = .click(element: chosen, x: chosen.x, y: chosen.y)
            directElementID = closeButton.id
            complete = true
        } else if GlideInferenceRequest.isPureMinimizeRequest(request.task) {
            let clickable = clickableCandidates(query: request.task, excludeSearchButtons: true)
            if let direct = GlideInferenceRequest.uniqueDirectElement(for: "最小化", in: clickable)
                ?? GlideInferenceRequest.uniqueDirectElement(for: "minimize", in: clickable)
                ?? clickable.first(where: { $0.role == GlideWindowButton.minimize.rawValue }) {
                let chosen = try element(from: direct)
                action = .click(element: chosen, x: chosen.x, y: chosen.y)
                directElementID = direct.id
                complete = true
            } else {
                throw Failure.unsupported
            }
        } else if request.bundleID.lowercased() == "com.apple.calculator",
                  let calcTokens = GlideInferenceRequest.calculatorSteps(in: request.task) {
            if request.done.count >= calcTokens.count {
                action = .answer(text: request.task)
            } else {
                let token = calcTokens[request.done.count]
                let aliases: Set<String> = switch token {
                case "×": ["×", "*", "x", "乘", "multiply"]
                case "÷": ["÷", "/", "除", "divide"]
                case "+": ["+", "加", "add"]
                case "-": ["-", "−", "减", "subtract"]
                case "=": ["=", "等于", "equals"]
                default: [token]
                }
                let matches = request.elements.filter { elem in
                    guard elem.role == "AXButton" || elem.role == "AXUnknown" else { return false }
                    return aliases.contains(elem.label.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())
                }
                guard matches.count == 1, let button = matches.first else { throw Failure.unsupported }
                let chosen = try element(from: button)
                action = .click(element: chosen, x: chosen.x, y: chosen.y)
                directElementID = button.id
                allowRepeatHistory = true
            }
        } else if GlideInferenceRequest.isPlaybackRequest(request.task),
                  request.done.isEmpty,
                  !GlideInferenceRequest.isKnownMusicApp(bundleID: request.bundleID, appName: request.app),
                  !GlideInferenceRequest.hasAnyPlaybackControl(in: request.elements) {
            // Never click randomly inside an unrelated app that exposes no AX playback controls.
            throw Failure.unsupported
        } else if let writePayload = GlideInferenceRequest.createAndWritePayload(in: request.task) {
            let hasClickedNew = request.done.contains(where: { entry in
                entry.hasPrefix("click ") && (entry.contains("新建") || entry.contains("新备忘录") || entry.lowercased().contains("new"))
            })
            if !hasClickedNew {
                let buttonRoles: Set<String> = ["AXButton", "AXMenuButton", "AXUnknown"]
                let exactNewLabels: Set<String> = ["新建备忘录", "新备忘录", "新建笔记", "new note"]
                let exactMatches = request.elements.filter {
                    buttonRoles.contains($0.role)
                        && exactNewLabels.contains($0.label.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())
                }
                let broadMatches = exactMatches.isEmpty ? request.elements.filter {
                    buttonRoles.contains($0.role)
                        && ["新建", "new"].contains($0.label.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())
                } : exactMatches
                guard broadMatches.count == 1, let newButton = broadMatches.first else {
                    throw Failure.unsupported
                }
                let chosen = try element(from: newButton)
                action = .click(element: chosen, x: chosen.x, y: chosen.y)
                directElementID = newButton.id
            } else if request.done.contains("type \"\(writePayload)\"") {
                action = .answer(text: request.task)
            } else {
                let areas = elements.filter { $0.role == "AXTextArea" || $0.role == "AXTextField" }
                let focusedArea = request.elements.first {
                    $0.isFocused == true && ($0.role == "AXTextArea" || $0.role == "AXTextField")
                }.flatMap { try? element(from: $0) }
                if let targetArea = focusedArea ?? (areas.count == 1 ? areas[0] : nil) {
                    action = .type(text: writePayload, into: targetArea)
                    directElementID = Int(targetArea.id)
                } else {
                    action = .type(text: writePayload, into: nil)
                }
            }
        } else if GlideInferenceRequest.isPlaySelectedRequest(request.task) {
            let mediaState = GlideMediaPlaybackState.detect(in: request.elements)
            if !request.done.isEmpty {
                switch mediaState {
                case .playing, .unknown:
                    action = .answer(text: request.task)
                case .paused(let playID, let label):
                    if !request.done.contains("click \(label)"),
                       let rawPlay = request.elements.first(where: { $0.id == playID }),
                       let playElement = try? element(from: rawPlay) {
                        action = .click(element: playElement, x: playElement.x, y: playElement.y)
                        directElementID = playID
                    } else {
                        action = .answer(text: request.task)
                    }
                }
            } else {
                let insideSelection: GlideInferenceRequest.Element? = request.selectedRect.flatMap { rect in
                    let matches = request.elements.filter { elem in
                        let point = CGPoint(x: elem.x, y: elem.y)
                        return rect.contains(point) && GlideMediaPlaybackState.isPlayLabel(elem.label)
                    }
                    return matches.count == 1 ? matches[0] : nil
                }
                if let playInside = insideSelection, let chosen = try? element(from: playInside) {
                    action = .click(element: chosen, x: chosen.x, y: chosen.y)
                    directElementID = playInside.id
                } else if let target = GlideInferenceRequest.selectedRowDoubleClickPoint(
                    selectedRect: request.selectedRect,
                    elements: request.elements
                ) {
                    let label = (request.selectedLabel?.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap {
                        $0.isEmpty ? nil : $0
                    } ?? target.label
                    action = emitVisualClick(
                        x: Int(target.point.x.rounded()),
                        y: Int(target.point.y.rounded()),
                        label: label,
                        count: 2
                    ).action
                } else if case .paused(let playID, _) = mediaState,
                          let rawPlay = request.elements.first(where: { $0.id == playID }),
                          let playElement = try? element(from: rawPlay) {
                    action = .click(element: playElement, x: playElement.x, y: playElement.y)
                    directElementID = playID
                } else {
                    throw Failure.unsupported
                }
            }
        } else {
            let firstPart = leadingPart(plan.goal)
            let decomposed = firstPart == nil ? try decomposeSteps(for: request.task) : []
            let usesDecomposed = decomposed.count >= 2
                || decomposed.contains { if case .click = $0 { false } else { true } }
            if usesDecomposed {
                let resolved = try executeDecomposed(decomposed)
                action = resolved.action
                directElementID = resolved.directID
            } else if request.done.isEmpty {
                // Skip router/grounding cascade on empty AX trees when decomposition already yielded a target.
                if elements.isEmpty, decomposed.count == 1 {
                    let fallback = try fallbackSingleClick(decomposed)
                    action = fallback.action
                    directElementID = fallback.directID
                } else {
                    let task = firstPart ?? plan.goal
                    let candidates = screenCandidates(elements, task: task)
                    var args = ActArgs(
                        task: task, treeFile: nil, image: image, threshold: 0.9, noVision: false,
                        shortlist: nil, model: file, litertLib: library, dispatchDir: frameworks
                    )
                    args.overflow = candidates.overflow
                    var active: (any Model)? = model
                    var timings = Timings()
                    let decision = try cascadeDecide(
                        args, elements: candidates.top, frontApp: FrontAppInfo(name: request.app, bundleId: request.bundleID),
                        model: &active, timings: &timings, totalStarted: .now()
                    )
                    if let first = decision.actions.first, isAcceptable(first) {
                        action = first
                        vision = decision.vision
                        complete = !decision.continues && !decision.isFirstPart && decision.actions.count == 1
                            && firstPart == nil
                    } else {
                        let fallback = try fallbackSingleClick(decomposed)
                        action = fallback.action
                        directElementID = fallback.directID
                    }
                }
            } else {
                let planned = try planNextStep(
                    goal: plan.goal, done: request.done, elements: elements, appName: request.app, model: model
                )
                let candidate: PlannedAction? = switch planned.step {
                case .click(let element): .click(element: element, x: element.x, y: element.y)
                case .type(let text, let field): .type(text: text, into: field)
                case .press(let combo): .press(combo)
                case .scroll(let direction, let at): .scroll(direction: direction, amount: 4, at: at)
                case .complete: .answer(text: request.task)
                case .stuck, .ask, .open: nil
                }
                if let candidate, isAcceptable(candidate) {
                    if case .answer = candidate, let residual = resolveResidualAction() {
                        action = residual.action
                        directElementID = residual.directID
                    } else {
                        action = candidate
                    }
                } else if decomposed.count == 1 {
                    let fallback = try fallbackSingleClick(decomposed)
                    action = fallback.action
                    directElementID = fallback.directID
                } else if GlideInferenceRequest.completedStepCount(in: request.done) >= 1 {
                    if let residual = resolveResidualAction() {
                        action = residual.action
                        directElementID = residual.directID
                    } else {
                        action = .answer(text: request.task)
                    }
                } else {
                    throw Failure.unsupported
                }
            }
        }
        var resolvedAction = action
        // Never report done for a playback request while the window still shows a paused Play button
        // and either no playback action has run yet or the caller confirmed playback is still paused.
        if case .answer = resolvedAction,
           GlideInferenceRequest.isPlaybackRequest(request.task),
           (!GlideInferenceRequest.hasPerformedPlaybackAction(in: request.done) || request.playbackStillPaused == true),
           case .paused(let playID, let playLabel) = GlideMediaPlaybackState.detect(in: request.elements) {
            let forceRetry = request.playbackStillPaused == true
            let playCandidates = clickableCandidates(query: "播放", excludeSearchButtons: true)
            let collectionButton = playCandidates.first { candidate in
                guard let verb = GlideInferenceRequest.collectionVerb(in: candidate.label) else { return false }
                return (verb == "播放" || verb == "play")
                    && !request.done.contains("click \(candidate.label)")
                    && !needsConfirmation(task: request.task, label: verb)
                    && GlideInferenceRequest.targetsCollection(action: verb, task: request.task, done: collectionDoneContext ?? request.done)
            }
            if let button = collectionButton, let chosen = try? element(from: button) {
                resolvedAction = .click(element: chosen, x: chosen.x, y: chosen.y)
                directElementID = button.id
            } else if let hit = GlideInferenceRequest.bestVisualTextMatch(
                for: "播放",
                mode: .click,
                done: request.done,
                task: request.task,
                in: visualRegions().filter { region in
                    guard let verb = GlideInferenceRequest.collectionVerb(in: region.text),
                          !request.isSearchInput(x: region.x, y: region.y) else { return false }
                    return (verb == "播放" || verb == "play")
                        && !needsConfirmation(task: request.task, label: verb)
                        && GlideInferenceRequest.targetsCollection(action: verb, task: request.task, done: collectionDoneContext ?? request.done)
                }
            ) {
                let emitted = emitVisualClick(x: hit.x, y: hit.y, label: hit.text)
                resolvedAction = emitted.action
                directElementID = emitted.directID
            } else if !request.done.contains("click \(playLabel)"),
                      let rawPlay = request.elements.first(where: { $0.id == playID }),
                      let playElement = try? element(from: rawPlay) {
                resolvedAction = .click(element: playElement, x: playElement.x, y: playElement.y)
                directElementID = playID
            } else if forceRetry {
                throw Failure.unsupported
            }
        }
        review = Self.windowActionNeedsConfirmation(resolvedAction, task: request.task, frontAppName: request.app)
        // The planner reranks controls and assigns new IDs. Only a unique match can recover Zisla's AX handle.
        func identifier(_ element: Element) throws -> Int {
            if let directElementID, String(directElementID) == element.id,
               request.elements.filter({ $0.id == directElementID }).count == 1 {
                return directElementID
            }
            let matches = elements.filter {
                $0.role == element.role && $0.label == element.label && $0.x == element.x && $0.y == element.y
            }
            guard matches.count == 1, let id = Int(matches[0].id) else { throw Failure.unsupported }
            return id
        }
        func reply(_ kind: String, _ message: String, _ history: String, _ args: Any...) throws -> GlideInferenceReply {
            if kind == "press" || kind == "click" {
                guard !GlideInferenceRequest.isPlayerChromeToggle(
                    role: "AXButton", label: message, task: request.task
                ) else { throw Failure.unsupported }
            }
            if kind == "press" || kind == "click", let verb = GlideInferenceRequest.collectionVerb(in: message),
               !request.task.contains(/全部|所有|(?i:\ball\b)/) {
                guard !needsConfirmation(task: request.task, label: verb),
                      GlideInferenceRequest.targetsCollection(action: verb, task: request.task, done: collectionDoneContext ?? request.done)
                else { throw Failure.unsupported }
            }
            let finalHistory = customHistory ?? history
            guard finalHistory.isEmpty || finalHistory != request.done.last || finalHistory == requestedClick || allowRepeatHistory else {
                throw Failure.unsupported
            }
            let values: [Any] = [kind, String(message.prefix(300)), review] + args
            let data = try JSONSerialization.data(withJSONObject: values)
            return GlideInferenceReply(step: String(decoding: data, as: UTF8.self), history: finalHistory,
                                       complete: complete, replacingQuery: replacingQuery)
        }
        switch resolvedAction {
        case .click(let element, _, _):
            return try reply("press", element.label, "click \(element.label)", identifier(element))
        case .clickPoint(_, _, let target):
            let point = directVisionPoint ?? vision.map { (x: Int($0.x), y: Int($0.y)) }
            guard let point, (0...1000).contains(point.x), (0...1000).contains(point.y) else { throw Failure.unsupported }
            let actionName = clickCount == 2 ? "doubleClick" : "click"
            return try reply(actionName, target, "click \(target)", min(999, point.x), min(999, point.y))
        case .press(let combo):
            guard agentKeyRefusal(combo) == nil else { throw Failure.unsupported }
            return try reply("key", combo.display, "press \(combo.display)", combo.keys)
        case .type(let text, let field):
            guard request.task.contains(text) else { throw Failure.unsupported }
            let history = "type \"\(text)\""
            if let field { return try reply("fill", text, history, identifier(field), text) }
            return try reply("type", text, history, text)
        case .scroll(let direction, let amount, let at):
            let lines = min(12, max(1, amount)) * (direction == .up ? 1 : -1)
            return try reply("scroll", direction == .up ? "↑" : "↓", "scroll \(direction.rawValue)", at?.x ?? 500, at?.y ?? 500, lines)
        case .point(_, let x, let y, let target):
            return try reply("point", target, "", x, y)
        case .answer(let text):
            return try reply("done", text, "")
        case .ask, .decline, .open, .openURL, .drag, .highlight:
            throw Failure.unsupported
        }
    }

    /// Evaluates confirmation using interior display coordinates because window-normalized
    /// 0...1000 positions otherwise trip GliderCore's Dock/menu-extra edge heuristics.
    static func windowActionNeedsConfirmation(
        _ action: PlannedAction,
        task: String,
        frontAppName: String
    ) -> Bool {
        if case .click(let element, _, _) = action,
           element.role == GlideWindowButton.close.rawValue {
            return true
        }
        let normalizedAction: PlannedAction = switch action {
        case .click(let element, _, _):
            .click(
                element: Element(
                    id: element.id,
                    role: element.role,
                    label: element.label,
                    x: 400,
                    y: 400,
                    width: element.width,
                    height: element.height,
                    enabled: element.enabled
                ),
                x: 400,
                y: 400
            )
        case .clickPoint(_, _, let target):
            .clickPoint(x: 400, y: 400, target: target)
        default:
            action
        }
        let reference = [DisplayGeometry(id: 0, x: 0, y: 0, width: 1440, height: 900, captureIndex: 1)]
        return needsConfirmationAction(
            task: task,
            action: normalizedAction,
            frontAppName: frontAppName,
            focused: nil,
            displays: reference
        ) || agentStepNeedsConfirmation(normalizedAction, frontAppName: frontAppName, focused: nil)
    }

    static func recognizeVisualText(in imageURL: URL) -> [GlideInferenceRequest.TextRegion] {
        guard let source = CGImageSourceCreateWithURL(imageURL as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
            return []
        }
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = false
        request.minimumTextHeight = 0.012
        let supported = (try? request.supportedRecognitionLanguages()) ?? []
        let preferred = ["zh-Hans", "zh-Hant", "en-US"].filter { supported.contains($0) }
        if !preferred.isEmpty { request.recognitionLanguages = preferred }
        guard (try? VNImageRequestHandler(cgImage: image).perform([request])) != nil else {
            return []
        }
        return (request.results ?? []).compactMap { observation in
            guard let text = observation.topCandidates(1).first?.string
                .trimmingCharacters(in: .whitespacesAndNewlines),
                !text.isEmpty else { return nil }
            let box = observation.boundingBox
            let x = min(999, max(0, Int((box.midX * 1000).rounded())))
            let y = min(999, max(0, Int(((1 - box.midY) * 1000).rounded())))
            return .init(text: text, x: x, y: y)
        }
    }
}
