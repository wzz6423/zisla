import Foundation
import GliderCore
import GliderOnboarding

@main
struct GliderInference {
    private enum Failure: Error { case unavailable, unsupported }

    private static func write(_ line: String) {
        FileHandle.standardOutput.write(Data((line + "\n").utf8))
    }

    static func main() async {
        do {
            let arguments = CommandLine.arguments
            guard arguments.count == 3, ["install", "serve"].contains(arguments[1]) else { throw Failure.unavailable }
            let root = URL(fileURLWithPath: arguments[2], isDirectory: true)
            let artifact = ModelArtifact(
                id: GlideGemma.filename, group: "model", name: GlideGemma.name, dest: GlideGemma.filename,
                url: GlideGemma.downloadURLs[0], sha256: GlideGemma.sha256, bytes: GlideGemma.bytes,
                license: "Apache-2.0", licenseURL: "https://www.apache.org/licenses/LICENSE-2.0", gated: false
            )
            let manager = DownloadManager()
            let staged = manager.stagedURL(for: artifact, modelsRoot: root)
            let file = manager.installedURL(artifact, modelsRoot: root)
            for url in [root, staged.deletingLastPathComponent(), staged, file] {
                guard (try? FileManager.default.destinationOfSymbolicLink(atPath: url.path)) == nil else {
                    throw Failure.unavailable
                }
            }
            let installed = manager.isPresent(artifact, modelsRoot: root) && manager.isInstalled(artifact, modelsRoot: root)
            if arguments[1] == "install" {
                if !installed {
                    manager.onProgress = { progress in
                        write(String(min(99, progress.received * 100 / GlideGemma.bytes)))
                    }
                    for (index, url) in GlideGemma.downloadURLs.enumerated() {
                        var source = artifact
                        source.url = url
                        do {
                            try await manager.fetch(source, modelsRoot: root)
                            try manager.install(source, modelsRoot: root)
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
            guard installed else { throw Failure.unavailable }
            let frameworks = URL(fileURLWithPath: arguments[0]).deletingLastPathComponent()
                .deletingLastPathComponent().appendingPathComponent("Frameworks")
            let library = frameworks.appendingPathComponent("liblitert-lm.dylib")
            let model = try spawnModel(model: file, litertLib: library, dispatchDir: frameworks)
            _ = try model.ensureReady()
            while let line = readLine() {
                let request = try JSONDecoder().decode(GlideInferenceRequest.self, from: Data(line.utf8))
                let reply: GlideInferenceReply
                do {
                    reply = try next(request, model: model, file: file, library: library, frameworks: frameworks)
                } catch Failure.unsupported {
                    reply = .init(step: nil, history: "")
                }
                write(String(decoding: try JSONEncoder().encode(reply), as: UTF8.self))
            }
        } catch {
            exit(EXIT_FAILURE)
        }
    }

    private static func next(
        _ request: GlideInferenceRequest, model: any Model, file: URL, library: URL, frameworks: URL
    ) throws -> GlideInferenceReply {
        let elements = request.elements.map {
            Element(id: String($0.id), role: $0.role, label: $0.label, x: Double($0.x), y: Double($0.y),
                    width: 0, height: 0, enabled: true)
        }
        let action: PlannedAction
        var vision: VisionInfo?
        var review = false
        var complete = false
        if request.done.isEmpty {
            let candidates = screenCandidates(elements, task: request.task)
            var args = ActArgs(
                task: request.task, treeFile: nil, image: request.image, threshold: 0.9, noVision: false,
                shortlist: nil, model: file, litertLib: library, dispatchDir: frameworks
            )
            args.overflow = candidates.overflow
            var active: (any Model)? = model
            var timings = Timings()
            let decision = try cascadeDecide(
                args, elements: candidates.top, frontApp: FrontAppInfo(name: request.app, bundleId: request.bundleID),
                model: &active, timings: &timings, totalStarted: .now()
            )
            guard let first = decision.actions.first else { throw Failure.unsupported }
            action = first
            vision = decision.vision
            review = decision.needsConfirmation
            complete = !decision.continues && !decision.isFirstPart && decision.actions.count == 1
                && leadingPart(request.task) == nil
        } else {
            let planned = try planNextStep(
                goal: request.task, done: request.done, elements: elements, appName: request.app, model: model
            )
            switch planned.step {
            case .click(let element): action = .click(element: element, x: element.x, y: element.y)
            case .type(let text, let field): action = .type(text: text, into: field)
            case .press(let combo): action = .press(combo)
            case .scroll(let direction, let at): action = .scroll(direction: direction, amount: 4, at: at)
            case .complete: action = .answer(text: request.task)
            case .stuck, .ask, .open: throw Failure.unsupported
            }
        }
        review = review || agentStepNeedsConfirmation(action, frontAppName: request.app, focused: nil)
        // The planner reranks controls and assigns new IDs. Only a unique match can recover Zisla's AX handle.
        func identifier(_ element: Element) throws -> Int {
            let matches = elements.filter {
                $0.role == element.role && $0.label == element.label && $0.x == element.x && $0.y == element.y
            }
            guard matches.count == 1, let id = Int(matches[0].id) else { throw Failure.unsupported }
            return id
        }
        func reply(_ kind: String, _ message: String, _ history: String, _ args: Any...) throws -> GlideInferenceReply {
            guard history.isEmpty || history != request.done.last else { throw Failure.unsupported }
            let values: [Any] = [kind, String(message.prefix(300)), review] + args
            let data = try JSONSerialization.data(withJSONObject: values)
            return GlideInferenceReply(step: String(decoding: data, as: UTF8.self), history: history, complete: complete)
        }
        switch action {
        case .click(let element, _, _):
            return try reply("press", element.label, "click \(element.label)", identifier(element))
        case .clickPoint(_, _, let target):
            guard let vision, (0...1000).contains(vision.x), (0...1000).contains(vision.y) else { throw Failure.unsupported }
            return try reply("click", target, "click \(target)", min(999, vision.x), min(999, vision.y))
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
}
