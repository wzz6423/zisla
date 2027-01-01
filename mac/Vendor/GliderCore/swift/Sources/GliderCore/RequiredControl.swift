/// A button or named field approved by the person. A menu item, switch,
/// pointed control or row-specific choice has its own way to identify it.
public enum RequiredControl: Sendable {
    case button(String)
    case namedField(String)

    public static func confirmed(_ action: PlannedAction) -> RequiredControl? {
        guard let target = action.targetElement, !target.isPointed, target.menu == nil,
            target.context == nil, target.on == nil
        else { return nil }
        let name = normalizeLabel(target.label)
        guard !name.isEmpty else { return nil }
        switch action {
        case .click where target.role == "AXButton": return .button(name)
        case .type where isTextField(target.role): return .namedField(name)
        default: return nil
        }
    }

    /// Finding the original element is not enough if another match appeared
    /// while the confirmation was on screen. One that was there `before`, when
    /// the question was asked, is no surprise: the person chose between them.
    public func recheck(_ target: Element, in elements: [Element], before: [Element] = []) -> Element? {
        let matches = elements.filter { element in
            guard element.enabled, element.menu == nil, element.on == nil,
                element.width > 0, element.height > 0
            else { return false }
            switch self {
            case .button(let name):
                return element.role == "AXButton" && normalizeLabel(element.label) == name
            case .namedField(let name):
                return isTextField(element.role) && normalizeLabel(element.label) == name
            }
        }
        let known = [target] + before
        let hasNewMatch = matches.contains { match in
            if case .missing = relocateExactly(match, in: known) { true } else { false }
        }
        guard !hasNewMatch, case .found(let current) = relocateExactly(target, in: matches),
            current.label == target.label, current.dialog == target.dialog
        else { return nil }
        if case .namedField = self, isSecretField(current.label) || isSecret(current) { return nil }
        return current
    }
}
