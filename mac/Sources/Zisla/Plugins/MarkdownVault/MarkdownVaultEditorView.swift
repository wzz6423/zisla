import AppKit
import SwiftUI
import ZislaKit

struct MarkdownVaultEditorView: NSViewRepresentable {
    let noteID: String?
    let text: String
    let isDark: Bool
    let frontmatterTemplate: String
    let focusRequestNonce: Int
    let jumpToLine: Int?
    let jumpRequestNonce: Int
    let pendingAction: MarkdownFormatAction?
    let actionNonce: Int
    let onTextChange: (String) -> Void
    let onSave: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView()
        scrollView.drawsBackground = false
        scrollView.borderType = .noBorder
        scrollView.hasHorizontalScroller = false
        scrollView.hasVerticalScroller = true
        scrollView.scrollerStyle = .overlay
        scrollView.autohidesScrollers = true

        let textView = FolioTextView()
        textView.delegate = context.coordinator
        textView.drawsBackground = false
        textView.backgroundColor = .clear
        textView.isRichText = false
        textView.importsGraphics = false
        textView.allowsUndo = true
        textView.usesFindBar = true
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.isAutomaticSpellingCorrectionEnabled = false
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.textContainer?.widthTracksTextView = true
        textView.textContainer?.containerSize = NSSize(width: 0, height: CGFloat.greatestFiniteMagnitude)
        textView.textContainerInset = NSSize(width: 10, height: 10)
        textView.font = NSFont.monospacedSystemFont(ofSize: 12, weight: .regular)
        textView.insertionPointColor = isDark ? .white : .controlAccentColor
        textView.string = text
        textView.coordinator = context.coordinator

        scrollView.documentView = textView
        ThinScrollChrome.apply(
            to: scrollView,
            visibleWhenScrollable: true,
            scrollerStyle: .overlay,
            autohidesScrollers: true,
            softensEdges: true
        )

        context.coordinator.textView = textView
        context.coordinator.lastNoteID = noteID
        context.coordinator.applySyntaxHighlighting(isDark: isDark)
        context.coordinator.lastFocusNonce = focusRequestNonce
        context.coordinator.lastJumpNonce = jumpRequestNonce
        context.coordinator.lastActionNonce = actionNonce
        if text.isEmpty, focusRequestNonce > 0 {
            DispatchQueue.main.async { [weak textView] in
                guard let textView, let window = textView.window else { return }
                (window as? IslandPanel)?.takeKeyboardFocus()
                window.makeFirstResponder(textView)
            }
        }
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        let coordinator = context.coordinator
        coordinator.parent = self
        guard let textView = coordinator.textView else { return }

        let noteChanged = coordinator.lastNoteID != noteID
        coordinator.lastNoteID = noteID

        let appearanceChanged = coordinator.lastIsDark != isDark
        coordinator.lastIsDark = isDark
        if appearanceChanged {
            textView.insertionPointColor = isDark ? .white : .controlAccentColor
        }

        if noteChanged || (!textView.hasMarkedText() && textView.string != text) {
            coordinator.isUpdatingProgrammatically = true
            let savedSelection = textView.selectedRange()
            textView.string = text
            let maxLen = (text as NSString).length
            let restoredLoc = noteChanged ? 0 : min(savedSelection.location, maxLen)
            let restoredLen = noteChanged ? 0 : min(savedSelection.length, maxLen - restoredLoc)
            textView.setSelectedRange(NSRange(location: restoredLoc, length: restoredLen))
            if noteChanged {
                // Prevent Cmd+Z in the newly selected note from restoring the previous note's text.
                textView.undoManager?.removeAllActions()
            }
            coordinator.isUpdatingProgrammatically = false
            coordinator.applySyntaxHighlighting(isDark: isDark)
        } else if appearanceChanged {
            coordinator.applySyntaxHighlighting(isDark: isDark)
        }

        if coordinator.lastActionNonce != actionNonce {
            coordinator.lastActionNonce = actionNonce
            if let action = pendingAction {
                coordinator.applyFormatAction(action)
            }
        }

        if coordinator.lastJumpNonce != jumpRequestNonce {
            coordinator.lastJumpNonce = jumpRequestNonce
            if let line = jumpToLine,
               let offset = MarkdownVaultEditorLogic.lineStartLocation(forLine: line, in: textView.string) {
                let range = NSRange(location: offset, length: 0)
                textView.setSelectedRange(range)
                textView.scrollRangeToVisible(range)
                textView.window?.makeFirstResponder(textView)
            }
        }

        if coordinator.lastFocusNonce != focusRequestNonce {
            coordinator.lastFocusNonce = focusRequestNonce
            DispatchQueue.main.async { [weak textView] in
                guard let textView, let window = textView.window else { return }
                (window as? IslandPanel)?.takeKeyboardFocus()
                window.makeFirstResponder(textView)
            }
        }
    }

    @MainActor
    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: MarkdownVaultEditorView
        weak var textView: FolioTextView?
        var isUpdatingProgrammatically = false
        var lastNoteID: String?
        var lastIsDark: Bool
        var lastFocusNonce = 0
        var lastJumpNonce = 0
        var lastActionNonce = 0

        init(parent: MarkdownVaultEditorView) {
            self.parent = parent
            lastNoteID = parent.noteID
            lastIsDark = parent.isDark
        }

        func textDidChange(_ notification: Notification) {
            guard !isUpdatingProgrammatically, let textView else { return }
            let updated = textView.string
            parent.onTextChange(updated)
            if !textView.hasMarkedText() {
                applySyntaxHighlighting(isDark: parent.isDark)
            }
        }

        func applyFormatAction(_ action: MarkdownFormatAction) {
            guard let textView, !textView.hasMarkedText() else { return }
            let result = MarkdownVaultEditorLogic.apply(
                action,
                to: textView.string,
                selection: textView.selectedRange(),
                frontmatterTemplate: parent.frontmatterTemplate
            )
            applyEdit(result, to: textView)
            textView.window?.makeFirstResponder(textView)
        }

        func applyEdit(_ result: MarkdownEditResult, to textView: NSTextView) {
            let current = textView.string as NSString
            let target = result.text as NSString
            guard current as String != target as String else {
                textView.setSelectedRange(result.selectionRange)
                return
            }

            // Replace only the minimal differing slice so native undo stays crisp.
            var prefixLen = 0
            let minLen = min(current.length, target.length)
            while prefixLen < minLen, current.character(at: prefixLen) == target.character(at: prefixLen) {
                prefixLen += 1
            }
            var currentSuffix = current.length
            var targetSuffix = target.length
            while currentSuffix > prefixLen,
                  targetSuffix > prefixLen,
                  current.character(at: currentSuffix - 1) == target.character(at: targetSuffix - 1) {
                currentSuffix -= 1
                targetSuffix -= 1
            }

            let replaceRange = NSRange(location: prefixLen, length: currentSuffix - prefixLen)
            let replacement = target.substring(with: NSRange(location: prefixLen, length: targetSuffix - prefixLen))

            isUpdatingProgrammatically = true
            if textView.shouldChangeText(in: replaceRange, replacementString: replacement) {
                textView.textStorage?.replaceCharacters(in: replaceRange, with: replacement)
                textView.didChangeText()
            }
            textView.setSelectedRange(result.selectionRange)
            isUpdatingProgrammatically = false
            parent.onTextChange(textView.string)
            applySyntaxHighlighting(isDark: parent.isDark)
        }

        func applySyntaxHighlighting(isDark: Bool) {
            guard let textView, !textView.hasMarkedText(), let storage = textView.textStorage else { return }
            let fullString = textView.string
            let ns = fullString as NSString
            guard ns.length > 0, ns.length <= 120_000 else { return }

            let baseColor = isDark ? NSColor.white.withAlphaComponent(0.92) : NSColor.labelColor
            let headingColor = isDark ? NSColor.systemBlue.blended(withFraction: 0.35, of: .white) ?? .systemBlue : .controlAccentColor
            let mutedColor = isDark ? NSColor.white.withAlphaComponent(0.50) : NSColor.secondaryLabelColor
            let codeColor = isDark ? NSColor(calibratedRed: 0.56, green: 0.87, blue: 0.98, alpha: 0.95) : NSColor.systemTeal
            let linkColor = isDark ? NSColor(calibratedRed: 0.44, green: 0.72, blue: 1.0, alpha: 0.95) : NSColor.linkColor
            let tagColor = isDark ? NSColor(calibratedRed: 0.99, green: 0.68, blue: 0.36, alpha: 0.95) : NSColor.systemOrange

            let fullRange = NSRange(location: 0, length: ns.length)
            storage.beginEditing()
            storage.addAttribute(.foregroundColor, value: baseColor, range: fullRange)

            let rules: [(String, NSColor, NSRegularExpression.Options)] = [
                (#"(?m)^ {0,3}#{1,6}[ \t]+.*$"#, headingColor, []),
                (#"(?m)^[ \t]*>.*$"#, mutedColor, []),
                (#"`[^`\n]+`"#, codeColor, []),
                (#"\[\[[^\]\n]+\]\]"#, linkColor, []),
                (#"\[[^\]\n]+\]\([^)\n]+\)"#, linkColor, []),
                (#"(?<!\S)#[A-Za-z_\p{L}][A-Za-z0-9_/-]*"#, tagColor, []),
                (#"(?ms)^[ \t]*(?:```|~~~)[^\n]*\n.*?(?:^[ \t]*(?:```|~~~)[ \t]*$|\z)"#, codeColor, []),
            ]
            for (pattern, color, options) in rules {
                guard let regex = try? NSRegularExpression(pattern: pattern, options: options) else { continue }
                for match in regex.matches(in: fullString, range: fullRange) {
                    storage.addAttribute(.foregroundColor, value: color, range: match.range)
                }
            }
            storage.endEditing()
        }
    }

    final class FolioTextView: NSTextView {
        weak var coordinator: Coordinator?

        override func performKeyEquivalent(with event: NSEvent) -> Bool {
            let modifiers = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
                .subtracting([.capsLock, .numericPad, .function])
            if window?.firstResponder === self, modifiers == .command, !hasMarkedText(),
               let chars = event.charactersIgnoringModifiers?.lowercased() {
                switch chars {
                case "b":
                    coordinator?.applyFormatAction(.bold)
                    return true
                case "i":
                    coordinator?.applyFormatAction(.italic)
                    return true
                case "s":
                    coordinator?.parent.onSave()
                    return true
                default:
                    break
                }
            }
            return super.performKeyEquivalent(with: event)
        }

        override func insertNewline(_ sender: Any?) {
            if !hasMarkedText(),
               let coordinator,
               let result = MarkdownVaultEditorLogic.smartEnter(in: string, selection: selectedRange()) {
                coordinator.applyEdit(result, to: self)
                return
            }
            super.insertNewline(sender)
        }
    }
}
