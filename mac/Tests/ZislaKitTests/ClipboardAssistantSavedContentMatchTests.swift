import Foundation
import Testing
import ZislaCore

@testable import ZislaKit

struct ClipboardAssistantSavedContentMatchTests {
    @Test
    func matcherTrimsQueryRejectsBlankInputAndExcludesExactSelfMatches() {
        #expect(ClipboardAssistantSavedContentMatcher.normalizedQuery(from: "") == nil)
        #expect(ClipboardAssistantSavedContentMatcher.normalizedQuery(from: "   \n\t  ") == nil)
        #expect(ClipboardAssistantSavedContentMatcher.normalizedQuery(from: "  token  \n") == "token")

        #expect(!ClipboardAssistantSavedContentMatcher.matches(content: "token", query: "token"))
        #expect(!ClipboardAssistantSavedContentMatcher.matches(content: "  TOKEN  \n", query: "token"))
        #expect(!ClipboardAssistantSavedContentMatcher.matches(content: "   ", query: "token"))
        #expect(ClipboardAssistantSavedContentMatcher.matches(content: "API Token: abc-123", query: "token"))
        #expect(ClipboardAssistantSavedContentMatcher.matches(content: "上海市浦东新区张江高科技园区", query: "张江"))
    }

    @Test
    func matcherMatchesViaQuickNoteTitleEvenWhenBodyDoesNotRepeatKeyword() {
        #expect(ClipboardAssistantSavedContentMatcher.matches(
            content: "https://internal.example.com/dashboard",
            title: "Production Portal",
            query: "portal"
        ))
        #expect(!ClipboardAssistantSavedContentMatcher.matches(
            content: "portal",
            title: "Portal",
            query: "portal"
        ))
    }

    @Test
    func matcherHonorsPriorityAndShortCircuitsSecondarySource() async {
        actor VisitRecorder {
            var sources: [ClipboardAssistantSavedContentSource] = []
            func record(_ source: ClipboardAssistantSavedContentSource) { sources.append(source) }
            func reset() { sources.removeAll() }
        }

        let recorder = VisitRecorder()
        let noteMatch = ClipboardAssistantSavedContentMatch(
            source: .quickNotes,
            content: "Note server: 10.0.0.8",
            label: "Server"
        )
        let clipboardMatch = ClipboardAssistantSavedContentMatch(
            source: .clipboardHistory,
            content: "Clipboard server: 10.0.0.9"
        )

        let notesFirst = await ClipboardAssistantSavedContentMatcher.findMatch(
            for: "server",
            priority: .quickNotesFirst,
            searchQuickNotes: { _ in
                await recorder.record(.quickNotes)
                return noteMatch
            },
            searchClipboardHistory: { _ in
                await recorder.record(.clipboardHistory)
                return clipboardMatch
            }
        )
        #expect(notesFirst == noteMatch)
        #expect(await recorder.sources == [.quickNotes])

        await recorder.reset()
        let clipboardFirst = await ClipboardAssistantSavedContentMatcher.findMatch(
            for: "server",
            priority: .clipboardHistoryFirst,
            searchQuickNotes: { _ in
                await recorder.record(.quickNotes)
                return noteMatch
            },
            searchClipboardHistory: { _ in
                await recorder.record(.clipboardHistory)
                return clipboardMatch
            }
        )
        #expect(clipboardFirst == clipboardMatch)
        #expect(await recorder.sources == [.clipboardHistory])
    }

    @Test
    func matcherFallsBackToSecondarySourceWhenPrimaryMisses() async {
        let fallback = ClipboardAssistantSavedContentMatch(
            source: .clipboardHistory,
            content: "Invoice #2026-0912"
        )
        let resolved = await ClipboardAssistantSavedContentMatcher.findMatch(
            for: "invoice",
            priority: .quickNotesFirst,
            searchQuickNotes: { _ in nil },
            searchClipboardHistory: { _ in fallback }
        )
        #expect(resolved == fallback)
    }

    @Test
    func synchronousFirstMatchSwitchesWithPriorityAndExcludesSelfMatches() {
        let notes = [ClipboardAssistantSavedContentMatcher.QuickNoteCandidate(
            title: "Office",
            content: "Office Wi-Fi: Zisla-5G"
        )]
        let history = ["wi-fi", "Guest Wi-Fi: Zisla-Guest"]

        let notesFirst = ClipboardAssistantSavedContentMatcher.firstMatch(
            for: "Wi-Fi",
            priority: .quickNotesFirst,
            quickNotes: notes,
            clipboardHistory: history
        )
        #expect(notesFirst == ClipboardAssistantSavedContentMatch(
            source: .quickNotes,
            content: "Office Wi-Fi: Zisla-5G",
            label: "Office"
        ))

        let clipboardFirst = ClipboardAssistantSavedContentMatcher.firstMatch(
            for: "Wi-Fi",
            priority: .clipboardHistoryFirst,
            quickNotes: notes,
            clipboardHistory: history
        )
        #expect(clipboardFirst == ClipboardAssistantSavedContentMatch(
            source: .clipboardHistory,
            content: "Guest Wi-Fi: Zisla-Guest"
        ))
    }

    @Test
    @MainActor
    func clipboardHistoryStoreLookupFlushesPendingItemsPrefersPinnedAndSkipsSelfMatch() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("zisla-saved-content-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let store = ClipboardHistoryStore(
            storageURL: directory.appendingPathComponent("clipboard-history.sqlite"),
            persistenceDelay: .seconds(60)
        )
        await store.waitUntilLoaded()
        defer { store.flushPendingChanges() }

        #expect(store.record(.image(Data([1, 2, 3]))))
        #expect(store.record(.text("Pinned release checklist: tag v1.2")))
        let pinnedID = try #require(store.items.first?.id)
        store.setPinned(id: pinnedID, isPinned: true)
        #expect(store.record(.text("Recent release notes draft")))
        // Simulate the current user copy already being recorded right before Quick Actions runs.
        #expect(store.record(.text("release")))

        let pinnedMatch = await store.findMatchingSavedContent(for: "RELEASE")
        #expect(pinnedMatch == ClipboardAssistantSavedContentMatch(
            source: .clipboardHistory,
            content: "Pinned release checklist: tag v1.2"
        ))

        let unpinnedMatch = await store.findMatchingSavedContent(for: "draft")
        #expect(unpinnedMatch == ClipboardAssistantSavedContentMatch(
            source: .clipboardHistory,
            content: "Recent release notes draft"
        ))

        // Only self-matching item exists for "onlyself".
        #expect(store.record(.text("onlyself")))
        #expect(await store.findMatchingSavedContent(for: "onlyself") == nil)
        #expect(await store.findMatchingSavedContent(for: "   ") == nil)
    }

    @Test
    @MainActor
    func quickNotesServiceLookupPrefersTitleMatchCachesReadsAndRespectsSilentAccessGate() async throws {
        let suiteName = "Zisla.SavedContentQuickNotesTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        var readIDs: [String] = []
        var silentAccessAllowed = true
        var bodies: [String: String] = [
            "recent": "General scratchpad mentioning staging cluster",
            "titled": "ssh deploy@staging.internal",
            "locked": "Secret staging credentials",
            "exact": "staging",
        ]
        let now = Date()
        let summaries: [NotesAppBridge.NoteSummary] = [
            .init(id: "exact", title: "Exact", modifiedAt: now.addingTimeInterval(10)),
            .init(id: "locked", title: "Locked Staging", modifiedAt: now.addingTimeInterval(9), isPasswordProtected: true),
            .init(id: "recent", title: "Scratchpad", modifiedAt: now.addingTimeInterval(5)),
            .init(id: "titled", title: "Staging Cluster", modifiedAt: now),
        ]

        let service = QuickNotesService(
            welcomeDismissalDefaults: defaults,
            operations: .init(
                listNotes: { .success(summaries) },
                readNote: { id in
                    readIDs.append(id)
                    let text = bodies[id] ?? ""
                    return .success(.init(plainText: text, bodyHTML: text))
                },
                writeNote: { _, _ in .success(()) },
                createNote: { _, _ in .success("created") },
                deleteNote: { _ in .success(()) }
            ),
            canSilentlyAccessNotes: { silentAccessAllowed }
        )

        // When silent Notes access is denied, lookup must not touch Notes.app.
        silentAccessAllowed = false
        #expect(await service.findMatchingSavedContent(for: "staging") == nil)
        #expect(readIDs.isEmpty)

        // Once allowed, lookup refreshes silently, skips locked/self notes, and prefers title match.
        silentAccessAllowed = true
        let first = await service.findMatchingSavedContent(for: "staging")
        #expect(first == ClipboardAssistantSavedContentMatch(
            source: .quickNotes,
            content: "ssh deploy@staging.internal",
            label: "Staging Cluster"
        ))
        #expect(readIDs == ["titled"])

        // Second lookup reuses cached plain text without re-reading via AppleScript.
        let second = await service.findMatchingSavedContent(for: "staging")
        #expect(second == first)
        #expect(readIDs == ["titled"])

        // Body-only match works when title does not match.
        let bodyMatch = await service.findMatchingSavedContent(for: "scratchpad")
        #expect(bodyMatch == ClipboardAssistantSavedContentMatch(
            source: .quickNotes,
            content: "General scratchpad mentioning staging cluster",
            label: "Scratchpad"
        ))

        // External modification invalidates the plain-text cache for that note.
        bodies["titled"] = "ssh deploy@staging-v2.internal"
        service.applyFetchedNotes([
            .init(id: "titled", title: "Staging Cluster", modifiedAt: now.addingTimeInterval(60)),
        ])
        let updated = await service.findMatchingSavedContent(for: "staging")
        #expect(updated?.content == "ssh deploy@staging-v2.internal")
    }

    @Test
    @MainActor
    func quickNotesServiceLookupExcludesBuiltInWelcomeNote() async throws {
        let suiteName = "Zisla.SavedContentWelcomeTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let service = QuickNotesService(
            welcomeDismissalDefaults: defaults,
            operations: .init(
                listNotes: { .success([]) },
                readNote: { _ in .success(.init(plainText: "", bodyHTML: "")) },
                writeNote: { _, _ in .success(()) },
                createNote: { _, _ in .success("created") },
                deleteNote: { _ in .success(()) }
            ),
            canSilentlyAccessNotes: { true }
        )
        service.applyFetchedNotes([])
        #expect(await service.findMatchingSavedContent(for: "随记") == nil)
    }

    @Test
    func detectorPrefersSavedContentOverPlainAndForeignTextWithoutBreakingHighSpecificityKinds() {
        let match = ClipboardAssistantSavedContentMatch(
            source: .quickNotes,
            content: "Company tax ID: 91310000MA1FL0000X",
            label: "Billing"
        )
        let allKinds = Set(ClipboardAssistantKind.allCases)

        // Plain text and non-system-language text both yield to savedContentMatch.
        let plain = ClipboardAssistantDetector.detect(
            text: "tax ID",
            enabledKinds: allKinds,
            locale: Locale(identifier: "zh_CN"),
            savedContentMatch: match
        )
        #expect(plain?.kind == .savedContentMatch)
        #expect(plain?.title == match.content)
        #expect(plain?.fullContent == match.content)
        #expect(plain?.detail == .savedContentMatch(source: .quickNotes, label: "Billing"))
        #expect(plain?.actions == [.copyText(match.content), .search("tax ID"), .translate("tax ID")])

        // Disabling savedContentMatch falls back to generic text / foreign text.
        var withoutSavedMatch = allKinds
        withoutSavedMatch.remove(.savedContentMatch)
        let fallback = ClipboardAssistantDetector.detect(
            text: "tax ID",
            enabledKinds: withoutSavedMatch,
            locale: Locale(identifier: "zh_CN"),
            savedContentMatch: match
        )
        #expect(fallback?.kind == .nonSystemLanguageText || fallback?.kind == .text)

        // High-specificity detections keep precedence over savedContentMatch.
        let urlDetection = ClipboardAssistantDetector.detect(
            text: "https://example.com/tax",
            enabledKinds: allKinds,
            savedContentMatch: match
        )
        #expect(urlDetection?.kind == .url)

        let colorDetection = ClipboardAssistantDetector.detect(
            text: "#FF5500",
            enabledKinds: allKinds,
            savedContentMatch: match
        )
        #expect(colorDetection?.kind == .color)

        let mathDetection = ClipboardAssistantDetector.detect(
            text: "24 * 7",
            enabledKinds: allKinds,
            savedContentMatch: match
        )
        #expect(mathDetection?.kind == .math)

        let ipDetection = ClipboardAssistantDetector.detect(
            text: "8.8.8.8",
            enabledKinds: allKinds,
            savedContentMatch: match
        )
        #expect(ipDetection?.kind == .ipAddress)

        let emailDetection = ClipboardAssistantDetector.detect(
            text: "billing@example.com",
            enabledKinds: allKinds,
            savedContentMatch: match
        )
        #expect(emailDetection?.kind == .email)
    }
}
