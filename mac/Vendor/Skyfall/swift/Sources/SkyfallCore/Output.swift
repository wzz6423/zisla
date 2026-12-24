import Foundation
import SkyfallLiteRT

// ---------------------------------------------------------------------------
// skyfall ax-dump / skyfall act
// ---------------------------------------------------------------------------

/// Resolve the model path relative to the repo root.
public func resolvedPaths(model: URL? = nil) -> URL {
    if let model { return model }
    return repoRoot().appendingPathComponent(DEFAULT_LITERT_MODEL)
}

public func loadTasks(task: String?, tasksFile: URL?) throws -> [String] {
    if let task, tasksFile == nil { return [task] }
    if task == nil, let tasksFile {
        let text = try String(contentsOf: tasksFile, encoding: .utf8)
        let tasks = text.split(separator: "\n", omittingEmptySubsequences: false)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty && !$0.hasPrefix("#") }
        if tasks.isEmpty { throw SkyfallError("no tasks in \(tasksFile.path)") }
        return tasks
    }
    if task != nil { throw SkyfallError("pass a task or --tasks-file, not both") }
    throw SkyfallError("pass a task or --tasks-file")
}

public func axDump(treeFile: URL?, pid: Int32? = nil) throws {
    var app: (name: String, pid: Int32)?
    var elements: [Element]
    var walkMs: Double
    if let treeFile {
        let started = DispatchTime.now()
        elements = try parseTreeFile(treeFile)
        walkMs = elapsedMsPublic(started)
    } else {
        let tree = try liveTree(frontPid: pid)
        app = tree.app
        elements = tree.elements
        walkMs = tree.walkMs
    }
    if let app {
        print("App:     \(app.name) (pid \(app.pid))")
    }
    print(toPromptLines(elements))
    for element in elements where element.on != nil {
        print("\(element.label) is \(element.on == true ? "on" : "off")")
    }
    var areas: [ScrollArea] = []
    for area in elements.compactMap(\.area) where !areas.contains(area) { areas.append(area) }
    for area in areas {
        let ends = [area.above ? "above" : nil, area.below ? "below" : nil].compactMap { $0 }
        print("area at \(Int(area.x)),\(Int(area.y)): more \(ends.isEmpty ? "nowhere" : ends.joined(separator: " and "))")
    }
    print("\n\(elements.count) elements, walk \(String(format: "%.1f", walkMs)) ms")
}

// ---------------------------------------------------------------------------
// skyfall act
// ---------------------------------------------------------------------------

public func act(
    task: String?, tasksFile: URL?, treeFile: URL?, image: URL?, threshold: Double,
    noVision: Bool, json: Bool, shortlist: Int?, litertLib: URL?,
    dispatchDir: URL?, model: URL?,
    front: String? = nil, noSafetyCheck: Bool = false, routeThreshold: Double = ROUTE_THRESHOLD
) throws {
    // The open route resolves app names; warm the index while the model
    // loads so the first request doesn't pay for the directory walk.
    AppIndex.prewarm()
    let modelPath = resolvedPaths(model: model)
    guard FileManager.default.fileExists(atPath: modelPath.path) else {
        throw SkyfallError("model not found: \(modelPath.path) (pass --model)")
    }

    let tasks = try loadTasks(task: task, tasksFile: tasksFile)

    // One model serves the whole batch, so later tasks stay warm.
    var model: (any Model)? = try spawnModel(
        model: modelPath, litertLib: litertLib, dispatchDir: dispatchDir
    )
    var decisions: [Decision] = []
    for spoken in tasks {
        let task = withoutCorrectedPart(spoken)
        decisions.append(
            try cascadeRun(
                ActArgs(
                    task: task, treeFile: treeFile, image: image, threshold: threshold,
                    noVision: noVision, shortlist: shortlist,
                    model: modelPath,
                    litertLib: litertLib, dispatchDir: dispatchDir,
                    front: front, noSafetyCheck: noSafetyCheck, routeThreshold: routeThreshold
                ),
                model: &model
            )
        )
    }

    if json {
        // stdout stays exactly the JSON objects; the bench summary goes to
        // stderr so the output stays parseable.
        for decision in decisions {
            print(JSON.stringify(decision.jsonValue))
        }
        FileHandle.standardError.write(Data(batchStats(decisions).utf8))
    } else {
        for decision in decisions {
            printDecision(decision)
            print()
        }
        FileHandle.standardError.write(Data(batchStats(decisions).utf8))
    }
}

/// Nearest-rank median and p90, matching `scripts/eval_cascade.sh`.
public func evalStats(_ values: [Double]) -> (median: Double, p90: Double) {
    if values.isEmpty { return (0.0, 0.0) }
    let sorted = values.sorted()
    let total = sorted.count
    let median = sorted[(total - 1) / 2]
    var rank = Int((0.9 * Double(total)))
    if 0.9 * Double(total) > Double(rank) { rank += 1 }
    let p90 = sorted[max(0, min(rank - 1, total - 1))]
    return (median, p90)
}

/// Batch bench numbers: median/p90 of prepare, decide, and ground.
public func batchStats(_ decisions: [Decision]) -> String {
    var out = ""
    let groups: [(String, [Double?])] = [
        ("prepare", decisions.map { $0.timings.prepareMs }),
        ("decide", decisions.map { $0.timings.decideMs }),
        ("ground", decisions.map { $0.timings.groundMs }),
    ]
    for (label, optional) in groups {
        let values = optional.compactMap { $0 }
        if values.isEmpty {
            out += "\(label): —\n"
        } else {
            let (median, p90) = evalStats(values)
            out += String(format: "\(label): median %.1f ms · p90 %.1f ms\n", median, p90)
        }
    }
    return out
}

public func printDecision(_ decision: Decision) {
    print("Task:    \(decision.task)")
    print("Stage:   \(decision.stage.rawValue)")
    if let route = decision.route {
        print("Route:   \(route)\(decision.continues ? " · continues" : "")")
    }
    if !decision.actions.isEmpty {
        print("Actions:")
        for (index, action) in decision.actions.enumerated() {
            print("  \(index + 1). \(action.description)")
        }
    }
    if let element = decision.element {
        let (x, y) = (element.x, element.y)
        print(
            String(
                format: "Element: %@ · %@ · %@ · frame (%.0f, %.0f) %.0f×%.0f pt",
                element.id, element.role, debugQuote(element.label), x, y, element.width, element.height
            )
        )
    } else {
        print("Element: —")
    }
    if let click = decision.click {
        print(String(format: "Click:   (%.1f, %.1f) pt", click.x, click.y))
    } else {
        print("Click:   —")
    }
    if let p = decision.p {
        print(String(format: "Confidence: %.3f", p))
    } else {
        print("Confidence: —")
    }
    print("Needs confirmation: \(decision.needsConfirmation ? "yes" : "no")")
    if let vision = decision.vision {
        print(
            "Vision:  \(vision.image.path) · target \(debugQuote(vision.target)) · grid (y \(vision.y), x \(vision.x)) · \(debugQuote(vision.raw)) raw"
        )
    }
    if let note = decision.note {
        print("Note:    \(note)")
    }
    func opt(_ value: Double?) -> String {
        value.map { String(format: "%.1f ms", $0) } ?? "—"
    }
    print(
        "Timings: load \(opt(decision.timings.loadMs)) · ax walk \(opt(decision.timings.axWalkMs)) · rule \(opt(decision.timings.ruleMs)) · prepare \(opt(decision.timings.prepareMs)) · route \(opt(decision.timings.routeMs)) · decide \(opt(decision.timings.decideMs)) · safety \(opt(decision.timings.safetyMs)) · verify \(opt(decision.timings.verifyMs)) · capture \(opt(decision.timings.captureMs)) · read text \(opt(decision.timings.readTextMs)) · ground \(opt(decision.timings.groundMs)) · answer \(opt(decision.timings.answerMs)) · total \(String(format: "%.1f", decision.timings.totalMs)) ms"
    )
    print("Preview only — no input sent.")
}
