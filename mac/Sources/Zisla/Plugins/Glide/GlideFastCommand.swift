import CoreGraphics
import Foundation

/// Only a direct user instruction may authorize repeated input. Model replies keep their step limit.
final class GlideClickPlan {
    let label: String
    let point: CGPoint?
    var remaining: Int?
    var target: GlideTarget?

    init?(_ instruction: String, selection: GlideSelection? = nil) {
        let text = instruction.trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: "。.!！")))
        guard text.count <= 160, text.rangeOfCharacter(from: .controlCharacters) == nil else { return nil }
        let raw: Substring
        if let match = text.wholeMatch(of: /(?:请帮我|帮我|请)?\s*(连点|(?:连续|持续|一直|重复|反复)?(?:点击|点按|点))\s*(.*?)(?:\s*([0-9零一二两三四五六七八九十百千万]+)\s*[次下])?/) {
            guard match.3 != nil || !["点击", "点按", "点"].contains(match.1) else { return nil }
            raw = match.2
            if let count = match.3, count.contains(/[0-9]/) {
                remaining = Int(count) ?? 0
            } else if let count = match.3 {
                let formatter = NumberFormatter()
                formatter.locale = Locale(identifier: "zh_Hans")
                formatter.numberStyle = .spellOut
                remaining = formatter.number(from: String(count))?.intValue ?? 0
            }
        } else if let match = text.wholeMatch(of: /(?i:click)\s+(.*?)\s+([0-9]+)\s+(?i:times)/) {
            raw = match.1
            remaining = Int(match.2) ?? 0
        } else if let match = text.wholeMatch(of: /(?i:keep clicking|repeatedly click)\s+(.+)/) {
            raw = match.1
        } else { return nil }

        var name = raw.trimmingCharacters(in: .whitespaces)
        guard !name.contains(/然后|接着|并且|再点|[，,；;]|(?i:\s+then\s+|\s+and\s+)/) else { return nil }
        if name.wholeMatch(of: /「.+」|“.+”|".+"/) != nil {
            name = String(name.dropFirst().dropLast())
        }
        if ["", "这里", "此处", "这个", "这个按钮", "选中目标", "here", "this"].contains(name.lowercased()) {
            name = ""
        }
        if let selection {
            point = name.isEmpty || name == selection.label ? selection.clickPoint : nil
            label = point == nil ? "" : selection.chipTitle
        } else {
            point = nil
            label = name
        }
    }
}

enum GlideFastCommand {
    enum Control { case stop, pause, resume }

    static func control(_ instruction: String) -> Control? {
        switch instruction.lowercased().trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: "。.!！"))) {
        case "停", "停止", "停下", "停下来", "停止点击", "停止连点", "别点了", "取消", "stop", "stop clicking", "cancel": .stop
        case "暂停", "暂停点击", "暂停连点", "pause": .pause
        case "继续", "继续点击", "继续连点", "继续点", "resume", "continue": .resume
        default: nil
        }
    }
}
