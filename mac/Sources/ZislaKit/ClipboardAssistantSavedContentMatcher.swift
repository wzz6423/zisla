import Foundation
import ZislaCore

/// Matches copied text against saved entries in Quick Notes and Clipboard History while honoring
/// user-configured source priority and excluding exact self-matches.
public enum ClipboardAssistantSavedContentMatcher {
    public struct QuickNoteCandidate: Equatable, Sendable {
        public let title: String
        public let content: String

        public init(title: String, content: String) {
            self.title = title
            self.content = content
        }
    }

    public static func normalizedQuery(from rawText: String) -> String? {
        let trimmed = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    /// Returns true when `content` (or an optional note `title`) contains the non-empty query
    /// case-insensitively and `content` is not simply the copied query itself.
    public static func matches(
        content: String,
        title: String? = nil,
        query rawQuery: String
    ) -> Bool {
        guard let query = normalizedQuery(from: rawQuery) else { return false }
        let trimmedContent = content.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedContent.isEmpty else { return false }
        guard trimmedContent.localizedCaseInsensitiveCompare(query) != .orderedSame else {
            return false
        }
        if trimmedContent.localizedCaseInsensitiveContains(query) {
            return true
        }
        if let title {
            let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmedTitle.isEmpty, trimmedTitle.localizedCaseInsensitiveContains(query) {
                return true
            }
        }
        return false
    }

    /// Searches sources strictly in `priority.orderedSources` order and stops on the first match.
    public static func findMatch(
        for rawQuery: String,
        priority: ClipboardAssistantSavedContentPriority,
        searchQuickNotes: @Sendable (String) async -> ClipboardAssistantSavedContentMatch?,
        searchClipboardHistory: @Sendable (String) async -> ClipboardAssistantSavedContentMatch?
    ) async -> ClipboardAssistantSavedContentMatch? {
        guard let query = normalizedQuery(from: rawQuery) else { return nil }
        for source in priority.orderedSources {
            guard !Task.isCancelled else { return nil }
            switch source {
            case .quickNotes:
                if let match = await searchQuickNotes(query) {
                    return match
                }
            case .clipboardHistory:
                if let match = await searchClipboardHistory(query) {
                    return match
                }
            }
        }
        return nil
    }

    /// Pure synchronous matcher over in-memory Quick Notes and Clipboard History snapshots.
    public static func firstMatch(
        for rawQuery: String,
        priority: ClipboardAssistantSavedContentPriority,
        quickNotes: [QuickNoteCandidate],
        clipboardHistory: [String]
    ) -> ClipboardAssistantSavedContentMatch? {
        guard let query = normalizedQuery(from: rawQuery) else { return nil }
        for source in priority.orderedSources {
            switch source {
            case .quickNotes:
                if let match = firstQuickNoteMatch(for: query, in: quickNotes) {
                    return match
                }
            case .clipboardHistory:
                if let text = clipboardHistory.first(where: { matches(content: $0, query: query) }) {
                    return ClipboardAssistantSavedContentMatch(
                        source: .clipboardHistory,
                        content: text,
                        label: nil
                    )
                }
            }
        }
        return nil
    }

    private static func firstQuickNoteMatch(
        for query: String,
        in notes: [QuickNoteCandidate]
    ) -> ClipboardAssistantSavedContentMatch? {
        // Prefer notes whose title matches the query over incidental body mentions.
        if let titleHit = notes.first(where: {
            let trimmedTitle = $0.title.trimmingCharacters(in: .whitespacesAndNewlines)
            return !trimmedTitle.isEmpty
                && trimmedTitle.localizedCaseInsensitiveContains(query)
                && matches(content: $0.content, title: $0.title, query: query)
        }) {
            let trimmedTitle = titleHit.title.trimmingCharacters(in: .whitespacesAndNewlines)
            return ClipboardAssistantSavedContentMatch(
                source: .quickNotes,
                content: titleHit.content,
                label: trimmedTitle.isEmpty ? nil : trimmedTitle
            )
        }
        if let bodyHit = notes.first(where: { matches(content: $0.content, title: $0.title, query: query) }) {
            let trimmedTitle = bodyHit.title.trimmingCharacters(in: .whitespacesAndNewlines)
            return ClipboardAssistantSavedContentMatch(
                source: .quickNotes,
                content: bodyHit.content,
                label: trimmedTitle.isEmpty ? nil : trimmedTitle
            )
        }
        return nil
    }
}
