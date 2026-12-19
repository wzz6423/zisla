import CoreGraphics
import Foundation

/// Offline ~1ms deterministic router for unambiguous, non-destructive commands.
/// Skips screen encoding and LLM inference completely for instant response and zero GPU/CPU overhead.
enum GlideFastCommand {
    struct Match: Equatable, Sendable {
        let action: GlideStep.Action
        let message: String
    }

    /// Returns a direct local action only for short, single-intent, non-destructive instructions.
    /// Compound instructions (containing conjunctions or multiple clauses) always fall through to the planner.
    static func match(_ instruction: String, hasSelectedTarget: Bool = false) -> Match? {
        guard !hasSelectedTarget else { return nil }
        let trimmed = instruction.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.count <= 32 else { return nil }
        let normalized = trimmed
            .lowercased()
            .trimmingCharacters(in: CharacterSet(charactersIn: "。.!！?？,，、"))
        guard !normalized.isEmpty else { return nil }

        // Never intercept multi-step or compound commands.
        let compoundMarkers = ["然后", "并且", "再去", "再点", "再输", "之后", "接着", "并", " and ", " then ", ",", "，", ";", "；"]
        if compoundMarkers.contains(where: { normalized.contains($0) }) { return nil }

        let center = CGPoint(x: 500, y: 500)
        switch normalized {
        case "往下滚", "向下滚", "向下滚动", "往下滚动", "往下滑", "向下滑", "下翻", "往下翻", "向下翻页",
             "scroll down", "page down":
            return Match(action: .scroll(center, -7), message: trimmed)
        case "往上滚", "向上滚", "向上滚动", "往上滚动", "往上滑", "向上滑", "上翻", "往上翻", "向上翻页",
             "scroll up", "page up":
            return Match(action: .scroll(center, 7), message: trimmed)
        case "新建标签", "新建标签页", "开个新标签", "new tab", "open new tab":
            return Match(action: .key(.newTab), message: trimmed)
        case "查找", "页内查找", "页面查找", "find", "find on page":
            return Match(action: .key(.find), message: trimmed)
        case "地址栏", "聚焦地址栏", "选中地址栏", "address bar", "focus address bar":
            return Match(action: .key(.address), message: trimmed)
        case "撤销", "撤回", "undo":
            return Match(action: .key(.undo), message: trimmed)
        case "全选", "select all":
            return Match(action: .key(.selectAll), message: trimmed)
        case "上一项", "左移", "left", "arrow left":
            return Match(action: .key(.left), message: trimmed)
        case "下一项", "右移", "right", "arrow right":
            return Match(action: .key(.right), message: trimmed)
        case "上移", "up", "arrow up":
            return Match(action: .key(.up), message: trimmed)
        case "下移", "down", "arrow down":
            return Match(action: .key(.down), message: trimmed)
        case "tab", "下一个焦点", "切换焦点":
            return Match(action: .key(.tab), message: trimmed)
        default:
            return nil
        }
    }
}
