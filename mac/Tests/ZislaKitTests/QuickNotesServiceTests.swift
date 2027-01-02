import Combine
import Foundation
import Testing

@testable import ZislaCore
@testable import ZislaKit

@Suite(.serialized)
@MainActor
struct QuickNotesServiceTests {
    @Test
    func previewReadsByIDWithoutSwitchingSelectionAndHidesLockedContent() async throws {
        let suiteName = "Zisla.QuickNotesServiceTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        var text = "before external edit"
        var readIDs: [String] = []
        let service = QuickNotesService(welcomeDismissalDefaults: defaults, operations: .init(
            listNotes: { .success([]) },
            readNote: { id in
                readIDs.append(id)
                return .success(.init(plainText: text, bodyHTML: text))
            },
            writeNote: { _, _ in .success(()) },
            createNote: { _, _ in .success("created") },
            deleteNote: { _ in .success(()) }
        ))
        let other = NotesAppBridge.NoteSummary(id: "other", title: "Selected", modifiedAt: .distantPast)
        service.applyFetchedNotes([other, .init(id: "pin", title: "Pinned", modifiedAt: .distantPast)])
        service.select(id: other.id)
        #expect(await service.previewText(for: "pin") == "before external edit")
        #expect(service.selectedID == other.id)
        text = "after external edit"
        service.applyFetchedNotes([other, .init(id: "pin", title: "Pinned", modifiedAt: .now)])
        #expect(await service.previewText(for: "pin") == "after external edit")
        service.applyFetchedNotes([other, .init(id: "pin", title: "Locked", modifiedAt: .now, isPasswordProtected: true)])
        #expect(await service.previewText(for: "pin") == nil)
        #expect(await service.previewText(for: "deleted") == nil)
        #expect(readIDs == ["pin", "pin"])
    }

    @Test
    func consecutiveNativeTextSavesUseTheLastSuccessfulTextWithoutWritingHTML() async throws {
        let suiteName = "Zisla.QuickNotesServiceTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        var savedText = "\u{FFFC}"
        var originals: [String] = []
        var htmlWrites = 0
        let service = QuickNotesService(welcomeDismissalDefaults: defaults,
                                        operations: .init(listNotes: { .success([]) }, readNote: { _ in .success(.init(plainText: savedText,
                                                                                                                       bodyHTML: "<img src='drawing'>", requiresNativeTextEditing: true)) },
                                        writeNote: { _, _ in htmlWrites += 1; return .success(()) },
                                        createNote: { _, _ in .success("created") }, deleteNote: { _ in .success(()) },
                                        writeNativeText: { _, edit in
                                            originals.append(edit.originalPlainText)
                                            #expect(edit.originalPlainText == savedText)
                                            savedText = edit.updatedPlainText
                                            return .success(())
                                        }), saveDelay: .zero)
        service.applyFetchedNotes([.init(id: "note", title: "手写", modifiedAt: .now)])
        service.select(id: "note")
        let content = try #require(await service.loadNote())
        #expect(content.requiresNativeTextEditing)
        for suffix in ["备注", "备注更新", ""] {
            service.scheduleSave(id: "note", nativeText: .init(originalPlainText: "\u{FFFC}", imageSources: ["drawing"], prefix: "标题\n", suffix: suffix))
            for _ in 0..<100 {
                if !service.isSaving, savedText == "标题\n\u{FFFC}" + suffix { break }
                try await Task.sleep(for: .milliseconds(5))
            }
            #expect(savedText == "标题\n\u{FFFC}" + suffix)
        }
        #expect(originals == ["\u{FFFC}", "标题\n\u{FFFC}备注", "标题\n\u{FFFC}备注更新"])
        #expect(htmlWrites == 0)
        savedText = "\u{FFFC}"
        service.applyFetchedNotes([.init(id: "note", title: "外部还原", modifiedAt: .now)])
        #expect(await service.previewText(for: "note") == "\u{FFFC}")
        #expect(await service.loadNote()?.plainText == "\u{FFFC}")
        service.scheduleSave(id: "note", nativeText: .init(originalPlainText: "\u{FFFC}", imageSources: ["drawing"], prefix: "重新编辑", suffix: ""))
        for _ in 0..<100 {
            if !service.isSaving, savedText == "重新编辑\u{FFFC}" { break }
            try await Task.sleep(for: .milliseconds(5))
        }
        #expect(originals.last == "\u{FFFC}", "Reopening an externally restored note must reset the saved-text baseline")
    }

    @Test
    func failedNativeSaveKeepsTheOriginalRevisionForRetry() async throws {
        let suiteName = "Zisla.QuickNotesServiceTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        var originals: [String] = []
        var shouldFail = true
        let service = QuickNotesService(welcomeDismissalDefaults: defaults,
                                        operations: .init(listNotes: { .success([]) }, readNote: { _ in .success(.init(plainText: "\u{FFFC}", bodyHTML: "<img src='drawing'>", requiresNativeTextEditing: true)) },
                                                          writeNote: { _, _ in Issue.record("Native save must not write HTML"); return .success(()) },
                                                          createNote: { _, _ in .success("created") }, deleteNote: { _ in .success(()) },
                                                          writeNativeText: { _, edit in
                                                              originals.append(edit.originalPlainText)
                                                              return shouldFail ? .failure(.failed("injected permission failure")) : .success(())
                                                          }), saveDelay: .zero)
        service.applyFetchedNotes([.init(id: "note", title: "手写", modifiedAt: .now)])
        service.select(id: "note")
        _ = await service.loadNote()
        let edit = NotesNativeTextEdit(originalPlainText: "\u{FFFC}", imageSources: ["drawing"], prefix: "标题", suffix: "")
        service.scheduleSave(id: "note", nativeText: edit)
        for _ in 0..<100 {
            if service.errorMessage != nil { break }
            try await Task.sleep(for: .milliseconds(5))
        }
        #expect(service.errorMessage == "injected permission failure")
        shouldFail = false
        service.scheduleSave(id: "note", nativeText: edit)
        for _ in 0..<100 {
            if originals.count == 2, !service.isSaving { break }
            try await Task.sleep(for: .milliseconds(5))
        }
        #expect(originals == ["\u{FFFC}", "\u{FFFC}"])
        #expect(service.errorMessage == nil, "A successful retry must dismiss the previous save error")
    }

    @Test
    func displaysBuiltInWelcomeWithoutAddingItToNotes() throws {
        let suiteName = "Zisla.QuickNotesServiceTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let service = QuickNotesService(welcomeDismissalDefaults: defaults)
        let regular = NotesAppBridge.NoteSummary(
            id: "regular",
            title: "普通备忘录",
            modifiedAt: .now
        )
        let legacyWelcome = NotesAppBridge.NoteSummary(
            id: "legacy-welcome",
            title: QuickNotesService.welcomeNoteTitle,
            modifiedAt: .distantPast
        )

        service.applyFetchedNotes([legacyWelcome, regular])

        let welcome = try #require(service.welcomeNote)
        #expect(service.notes == [regular])
        #expect(service.regularNotes == [regular])
        #expect(service.selectedNote == welcome)
        #expect(service.isBuiltInWelcomeNote(id: welcome.id))
    }

    @Test
    func loadsWelcomeNoteTextFromBundledResource() {
        let chinese = QuickNotesService.welcomeNoteText(language: .simplifiedChinese)
        #expect(chinese.contains("从现在开始，你可以在记事本中写记事了。"))
        #expect(chinese.contains("愿你能愉快而轻松地使用这个小工具~"))
    }

    /// A missing `welcome-note-<language>.md` silently falls back to the Simplified Chinese source,
    /// so matching that text is how an untranslated language shows up.
    @Test
    func loadsTranslatedWelcomeNoteForEveryLanguage() {
        let chinese = QuickNotesService.welcomeNoteText(language: .simplifiedChinese)
        for language in AppLanguage.allCases where language != .simplifiedChinese {
            let text = QuickNotesService.welcomeNoteText(language: language)
            #expect(!text.isEmpty, "\(language.rawValue) welcome note is empty")
            #expect(text != chinese, "\(language.rawValue) welcome note is untranslated")
        }
    }

    @Test
    func loadsAndDismissesBuiltInWelcomeLocally() async throws {
        let suiteName = "Zisla.QuickNotesServiceTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let service = QuickNotesService(welcomeDismissalDefaults: defaults)
        let regular = NotesAppBridge.NoteSummary(id: "regular", title: "普通备忘录", modifiedAt: .now)
        service.applyFetchedNotes([regular])
        let welcome = try #require(service.welcomeNote)

        service.select(id: welcome.id)
        let content = try #require(await service.loadNote())
        #expect(content.plainText == QuickNotesService.welcomeNoteText)

        await service.delete(id: welcome.id)

        #expect(service.welcomeNote == nil)
        #expect(service.notes == [regular])
        #expect(service.selectedID == regular.id)

        let reloaded = QuickNotesService(welcomeDismissalDefaults: defaults)
        #expect(reloaded.welcomeNote == nil)
    }

    @Test
    func dropsSelectionWhenSelectedNoteMissingFromRefresh() {
        let suiteName = "Zisla.QuickNotesServiceTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let service = QuickNotesService(welcomeDismissalDefaults: defaults)
        let kept = NotesAppBridge.NoteSummary(id: "keep", title: "保留", modifiedAt: .now)
        let removed = NotesAppBridge.NoteSummary(id: "gone", title: "已删", modifiedAt: .distantPast)

        service.applyFetchedNotes([removed, kept])
        service.select(id: removed.id)
        #expect(service.selectedID == removed.id)

        service.applyFetchedNotes([kept])
        #expect(service.selectedID == kept.id)
        #expect(service.notes.map(\.id) == [kept.id])
    }

    @Test
    func clearsSelectionWhenAllNotesRemoved() {
        let suiteName = "Zisla.QuickNotesServiceTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let service = QuickNotesService(welcomeDismissalDefaults: defaults)
        service.applyFetchedNotes([
            NotesAppBridge.NoteSummary(id: "only", title: "唯一", modifiedAt: .now)
        ])
        service.select(id: "only")

        service.applyFetchedNotes([])
        #expect(service.notes.isEmpty)
        #expect(service.selectedID == service.welcomeNote?.id)
    }

    @Test
    func keepsRegularNotesUnselectedOnInitialRefreshWithoutWelcome() async throws {
        let suiteName = "Zisla.QuickNotesServiceTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let service = QuickNotesService(welcomeDismissalDefaults: defaults)
        if let welcome = service.welcomeNote {
            await service.delete(id: welcome.id)
        }
        let regular = NotesAppBridge.NoteSummary(id: "regular", title: "普通备忘录", modifiedAt: .now)

        service.applyFetchedNotes([regular])

        #expect(service.notes == [regular])
        #expect(service.selectedID == nil)
        #expect(service.selectedNote == nil)
    }

    @Test(arguments: [false, true])
    func adjacentSelectionFollowsDisplayedOrderAndWrapsAtBothEnds(welcomeDismissed: Bool) async throws {
        let suiteName = "Zisla.QuickNotesServiceTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let service = QuickNotesService(welcomeDismissalDefaults: defaults)
        if welcomeDismissed {
            await service.delete(id: try #require(service.welcomeNote).id)
        }
        let first = NotesAppBridge.NoteSummary(id: "first", title: "First", modifiedAt: Date(timeIntervalSince1970: 3))
        let middle = NotesAppBridge.NoteSummary(id: "middle", title: "Middle", modifiedAt: Date(timeIntervalSince1970: 2))
        let last = NotesAppBridge.NoteSummary(id: "last", title: "Last", modifiedAt: Date(timeIntervalSince1970: 1), isPasswordProtected: true)
        service.applyFetchedNotes([last, first, middle])
        service.select(id: middle.id)

        service.selectAdjacent(in: .previous)
        #expect(service.selectedID == first.id)
        if let welcomeNote = service.welcomeNote {
            service.selectAdjacent(in: .previous)
            #expect(service.selectedID == welcomeNote.id)
        }
        let topID = service.welcomeNote?.id ?? first.id
        #expect(service.selectedID == topID)
        service.selectAdjacent(in: .previous)
        #expect(service.selectedID == last.id, "Moving above the first displayed item must wrap to the last")

        service.select(id: middle.id)
        service.selectAdjacent(in: .next)
        #expect(service.selectedID == last.id, "Locked notes remain selectable")
        service.selectAdjacent(in: .next)
        #expect(service.selectedID == topID, "Moving below the last displayed item must wrap to the first")
        service.selectAdjacent(in: .previous)
        #expect(service.selectedID == last.id)
        #expect(service.notes == [first, middle, last], "Navigation must not reorder or edit notes")
    }

    @Test
    func adjacentSelectionPreservesMissingSelectionsAndSingleItemBoundaries() async throws {
        let suiteName = "Zisla.QuickNotesServiceTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let service = QuickNotesService(welcomeDismissalDefaults: defaults)
        service.applyFetchedNotes([])
        let welcomeID = try #require(service.welcomeNote).id
        for direction in [QuickNotesService.SelectionDirection.previous, .next] {
            service.selectAdjacent(in: direction)
            #expect(service.selectedID == welcomeID)
        }
        await service.delete(id: welcomeID)
        for selection: String? in [nil, "missing"] {
            service.selectedID = selection
            service.selectAdjacent(in: .previous)
            service.selectAdjacent(in: .next)
            #expect(service.selectedID == selection)
        }

        service.selectedID = nil
        let only = NotesAppBridge.NoteSummary(id: "only", title: "Only", modifiedAt: .distantPast)
        service.applyFetchedNotes([only])
        for selection: String? in [nil, "missing", only.id] {
            service.selectedID = selection
            service.selectAdjacent(in: .previous)
            service.selectAdjacent(in: .next)
            #expect(service.selectedID == selection)
        }
        #expect(service.notes == [only])
        let second = NotesAppBridge.NoteSummary(id: "second", title: "Second", modifiedAt: Date(timeIntervalSince1970: 1))
        service.applyFetchedNotes([only, second])
        for selection: String? in [nil, "missing"] {
            service.selectedID = selection
            service.selectAdjacent(in: .previous)
            service.selectAdjacent(in: .next)
            #expect(service.selectedID == selection, "Navigation needs an existing selection even when neighbors are available")
        }
    }

    @Test
    func adjacentSelectionWrapsAwayFromANoteWhoseBodyFailedToLoad() async throws {
        let suiteName = "Zisla.QuickNotesServiceTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let service = QuickNotesService(welcomeDismissalDefaults: defaults, operations: .init(
            listNotes: { .success([]) },
            readNote: { id in
                id == "first" ? .failure(.failed("injected read failure")) : .success(.init(plainText: id, bodyHTML: "<div>\(id)</div>"))
            },
            writeNote: { _, _ in Issue.record("Navigation must not write note content"); return .success(()) },
            createNote: { _, _ in .success("created") },
            deleteNote: { _ in .success(()) }
        ))
        let first = NotesAppBridge.NoteSummary(id: "first", title: "First", modifiedAt: Date(timeIntervalSince1970: 2))
        let second = NotesAppBridge.NoteSummary(id: "second", title: "Second", modifiedAt: Date(timeIntervalSince1970: 1))
        await service.delete(id: try #require(service.welcomeNote).id)
        service.applyFetchedNotes([second, first])
        service.select(id: first.id)
        #expect(await service.loadNote() == nil)
        #expect(service.errorMessage == "injected read failure")

        service.selectAdjacent(in: .previous)
        #expect(service.selectedID == second.id)
        #expect(await service.loadNote()?.plainText == second.id)
        #expect(!service.isLoadingNote)
        #expect(service.notes == [first, second])
    }

    @Test
    func refreshListsSummariesWithoutReadingRegularNoteBodies() async throws {
        let loads = ControlledImmediateNoteLoads()
        let regular = NotesAppBridge.NoteSummary(id: "regular", title: "普通备忘录", modifiedAt: .now)
        let suiteName = "Zisla.QuickNotesServiceTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let service = QuickNotesService(
            welcomeDismissalDefaults: defaults,
            operations: QuickNotesService.Operations(
                listNotes: { .success([regular]) },
                readNote: { id in await loads.readNote(id: id) },
                writeNote: { _, _ in .success(()) },
                createNote: { _, _ in .success("created") },
                deleteNote: { _ in .success(()) }
            )
        )
        if let welcome = service.welcomeNote {
            await service.delete(id: welcome.id)
        }

        await service.refresh()

        #expect(service.notes == [regular])
        #expect(service.selectedID == nil)
        #expect(await loads.callCount == 0)
    }

    @Test
    func savesSeparateNotesWithoutCancellingTheirDebounce() async throws {
        let writes = ControlledNoteWrites()
        let service = makeService(writes: writes, saveDelay: .milliseconds(1))
        var events: [QuickNotesService.SaveEvent] = []
        service.onNoteSaved = { events.append($0) }

        service.scheduleSave(id: "first", html: "first body")
        service.scheduleSave(id: "second", html: "second body")

        let bothWritesStarted = await writes.waitForCallCount(2)
        let calls = await writes.calls
        #expect(bothWritesStarted)
        #expect(Set(calls.map(\.id)) == ["first", "second"])
        #expect(events.isEmpty)
        await writes.resolveAll()
        await waitForSavingToFinish(service)
        #expect(events == [.updated, .updated])
    }

    @Test(arguments: [false, true])
    func preservesPendingSaveWhenLoadingAnotherNote(wrapping: Bool) async throws {
        let writes = ControlledNoteWrites()
        let service = makeService(writes: writes, saveDelay: .milliseconds(1))
        let first = NotesAppBridge.NoteSummary(id: "first", title: "第一条", modifiedAt: Date(timeIntervalSince1970: 2))
        let second = NotesAppBridge.NoteSummary(id: "second", title: "第二条", modifiedAt: Date(timeIntervalSince1970: 1))
        await service.delete(id: try #require(service.welcomeNote).id)
        service.applyFetchedNotes([first, second])
        service.select(id: first.id)

        service.scheduleSave(id: first.id, html: "first body")
        service.selectAdjacent(in: wrapping ? .previous : .next)
        #expect(service.selectedID == second.id)
        _ = await service.loadNote()

        let firstWriteStarted = await writes.waitForCallCount(1)
        let calls = await writes.calls
        #expect(firstWriteStarted)
        #expect(calls == [.init(id: first.id, html: "first body")])
        await writes.resolveAll()
    }

    @Test
    func skipsSupersededPendingWriteAfterAnOlderWriteFinishes() async throws {
        let writes = ControlledNoteWrites()
        let service = makeService(writes: writes, saveDelay: .milliseconds(20))
        var events: [QuickNotesService.SaveEvent] = []
        service.onNoteSaved = { events.append($0) }

        service.scheduleSave(id: "note", html: "old")
        let firstWriteStarted = await writes.waitForCallCount(1)
        #expect(firstWriteStarted)

        service.scheduleSave(id: "note", html: "superseded")
        try await Task.sleep(for: .milliseconds(40))
        service.scheduleSave(id: "note", html: "latest")
        await writes.resolveNext()

        try await Task.sleep(for: .milliseconds(5))
        let callCountAfterFirstWrite = await writes.callCount
        let latestWriteStarted = await writes.waitForCallCount(2)
        let calls = await writes.calls
        #expect(callCountAfterFirstWrite == 1)
        #expect(latestWriteStarted)
        #expect(calls[1].html == "latest")
        #expect(events.isEmpty, "A superseded successful write must not report the current edit as saved")
        await writes.resolveAll()
        await waitForSavingToFinish(service)
        #expect(events == [.updated])
    }

    @Test
    func deletingNoteInvalidatesDebouncedWrite() async throws {
        let writes = ControlledNoteWrites()
        let deletes = ControlledNoteDeletes()
        let service = makeService(
            writes: writes,
            deletes: deletes,
            saveDelay: .milliseconds(20)
        )
        var events: [QuickNotesService.SaveEvent] = []
        service.onNoteSaved = { events.append($0) }

        service.scheduleSave(id: "note", html: "stale")
        await service.delete(id: "note")
        try await Task.sleep(for: .milliseconds(40))

        #expect(await writes.callCount == 0)
        #expect(await deletes.calls == ["note"])
        #expect(events.isEmpty)
    }

    @Test
    func deletingNoteWaitsForAnInFlightWrite() async throws {
        let writes = ControlledNoteWrites()
        let deletes = ControlledNoteDeletes()
        let service = makeService(
            writes: writes,
            deletes: deletes,
            saveDelay: .milliseconds(1)
        )
        var events: [QuickNotesService.SaveEvent] = []
        service.onNoteSaved = { events.append($0) }

        service.scheduleSave(id: "note", html: "stale")
        #expect(await writes.waitForCallCount(1))

        let deletion = Task { await service.delete(id: "note") }
        try await Task.sleep(for: .milliseconds(10))
        #expect(await deletes.callCount == 0)

        await writes.resolveNext()
        #expect(await deletes.waitForCallCount(1))
        await deletes.resolveAll()
        await deletion.value
        #expect(await deletes.calls == ["note"])
        #expect(events.isEmpty, "A write finishing during deletion must not emit a saved event")
    }

    @Test
    func loadingWelcomeAfterRegularNoteClearsThePreviousLoadingState() async throws {
        let writes = ControlledNoteWrites()
        let loads = ControlledNoteLoads()
        let service = makeService(writes: writes, loads: loads, saveDelay: .milliseconds(1))
        let regular = NotesAppBridge.NoteSummary(id: "regular", title: "普通备忘录", modifiedAt: .now)
        service.applyFetchedNotes([regular])
        service.select(id: regular.id)

        let regularLoad = Task { await service.loadNote() }
        let regularLoadStarted = await loads.waitForCallCount(1)
        #expect(regularLoadStarted)
        #expect(service.isLoadingNote)

        let welcome = try #require(service.welcomeNote)
        service.select(id: welcome.id)
        _ = await service.loadNote()
        #expect(!service.isLoadingNote)

        await loads.resolveAll()
        let staleContent = await regularLoad.value
        #expect(staleContent == nil)
        #expect(!service.isLoadingNote)
    }

    @Test
    func simultaneousLoadsForTheSameSelectedNoteBothReceiveContent() async throws {
        let writes = ControlledNoteWrites()
        let loads = ControlledNoteLoads()
        let service = makeService(writes: writes, loads: loads, saveDelay: .milliseconds(1))
        let regular = NotesAppBridge.NoteSummary(id: "regular", title: "普通备忘录", modifiedAt: .now)
        service.applyFetchedNotes([regular])
        service.select(id: regular.id)

        let firstLoad = Task { await service.loadNote() }
        let firstLoadStarted = await loads.waitForCallCount(1)
        #expect(firstLoadStarted)
        let secondLoad = Task { await service.loadNote() }
        try await Task.sleep(for: .milliseconds(5))
        #expect(await loads.callCount == 1)

        await loads.resolveAll()
        let firstContent = await firstLoad.value
        let secondContent = await secondLoad.value
        #expect(firstContent != nil)
        #expect(secondContent != nil)
        #expect(!service.isLoadingNote)
    }

    @Test
    func switchingAwayAndBackInvalidatesTheEarlierLoadForTheSameNote() async throws {
        let writes = ControlledNoteWrites()
        let loads = ControlledNoteLoads()
        let service = makeService(writes: writes, loads: loads, saveDelay: .milliseconds(1))
        let first = NotesAppBridge.NoteSummary(id: "first", title: "第一条", modifiedAt: Date(timeIntervalSince1970: 2))
        let second = NotesAppBridge.NoteSummary(id: "second", title: "第二条", modifiedAt: Date(timeIntervalSince1970: 1))
        service.applyFetchedNotes([first, second])
        service.select(id: first.id)

        let earlierLoad = Task { await service.loadNote() }
        #expect(await loads.waitForCallCount(1))

        service.selectAdjacent(in: .next)
        #expect(service.selectedID == second.id)
        service.selectAdjacent(in: .previous)
        #expect(service.selectedID == first.id)
        let currentLoad = Task { await service.loadNote() }
        #expect(await loads.waitForCallCount(1))

        await loads.resolveAll()
        #expect(await earlierLoad.value == nil)
        #expect(await currentLoad.value != nil)
        #expect(!service.isLoadingNote)
    }

    @Test
    func refreshesConcurrentlyWithOneListQuery() async throws {
        let lists = ControlledNoteLists()
        let service = QuickNotesService(
            welcomeDismissalDefaults: UserDefaults(suiteName: "Zisla.QuickNotesServiceTests.\(UUID().uuidString)")!,
            operations: QuickNotesService.Operations(
                listNotes: { await lists.listNotes() },
                readNote: { _ in .success(NotesAppBridge.NoteContent(plainText: "", bodyHTML: "")) },
                writeNote: { _, _ in .success(()) },
                createNote: { _, _ in .success("created") },
                deleteNote: { _ in .success(()) }
            )
        )

        let firstRefresh = Task { await service.refresh() }
        #expect(await lists.waitForCallCount(1))
        let secondRefresh = Task { await service.refresh() }
        await lists.resolveNext(with: [])
        await firstRefresh.value
        await secondRefresh.value

        #expect(await lists.callCount == 1)
        #expect(!service.isLoadingList)
    }

    @Test(arguments: [false, true], [false, true])
    func newerVisibleRefreshSupersedesAnEarlierLookup(automatic: Bool, lookupFinishesFirst: Bool) async throws {
        let lists = ControlledNoteLists()
        let suiteName = "Zisla.QuickNotesServiceTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        var lookupListReturned: CheckedContinuation<Void, Never>?
        let service = makeListService(lists: lists, defaults: defaults, onListResult: {
            lookupListReturned?.resume()
            lookupListReturned = nil
        })
        let stale = NotesAppBridge.NoteSummary(id: "stale", title: "Project old", modifiedAt: .distantPast)
        let current = NotesAppBridge.NoteSummary(id: "current", title: "Project current", modifiedAt: .now)
        var lookupFinished = false
        let lookup = Task {
            let match = await service.findMatchingSavedContent(for: "Project")
            lookupFinished = true
            return match
        }
        #expect(await lists.waitForCallCount(1))
        let refresh = Task {
            if automatic {
                await service.refreshIfNeeded()
            } else {
                await service.refresh()
            }
        }
        #expect(await lists.waitForCallCount(2))
        #expect(service.isLoadingList)
        if lookupFinishesFirst {
            await withCheckedContinuation { returned in
                lookupListReturned = returned
                Task { await lists.resolveNext(with: [stale]) }
            }
            #expect(!lookupFinished, "The lookup must wait for the replacement list before searching")
            #expect(service.notes.isEmpty, "The obsolete lookup must not publish its list")
        }
        await lists.resolveLast(with: .success([current]))
        await refresh.value
        service.select(id: current.id)
        _ = await service.loadNote()
        service.errorMessage = "existing editor error"

        if !lookupFinishesFirst {
            await lists.resolveNext(with: [stale])
        }
        let match = await lookup.value

        #expect(service.notes == [current])
        #expect(service.selectedID == current.id)
        #expect(service.cachedContent(for: current.id)?.plainText == "Body current")
        #expect(match?.content == "Body current")
        #expect(service.errorMessage == "existing editor error")
        #expect(!service.isLoadingList)
    }

    @Test(arguments: [false, true], [false, true])
    func supersededLookupPreservesReplacementFailureAndCancellation(refreshFails: Bool, cancelLookup: Bool) async throws {
        let lists = ControlledNoteLists()
        let suiteName = "Zisla.QuickNotesServiceTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        var lookupListReturned: CheckedContinuation<Void, Never>?
        let service = makeListService(lists: lists, defaults: defaults, onListResult: {
            lookupListReturned?.resume()
            lookupListReturned = nil
        })
        let current = NotesAppBridge.NoteSummary(id: "current", title: "Project", modifiedAt: .now)
        var lookupFinished = false
        let lookup = Task {
            let match = await service.findMatchingSavedContent(for: "Project")
            lookupFinished = true
            return match
        }
        #expect(await lists.waitForCallCount(1))
        let refresh = Task { await service.refresh() }
        #expect(await lists.waitForCallCount(2))
        refresh.cancel()
        if cancelLookup { lookup.cancel() }
        await withCheckedContinuation { returned in
            lookupListReturned = returned
            Task { await lists.resolveNext(with: [.init(id: "stale", title: "Project", modifiedAt: .distantPast)]) }
        }
        #expect(lookupFinished == cancelLookup, "Only a cancelled lookup may finish before the replacement")
        #expect(service.notes.isEmpty)
        #expect(service.isLoadingList)
        await lists.resolveLast(with: refreshFails ? .failure(.failed("refresh failed")) : .success([current]))
        await refresh.value
        let match = await lookup.value

        #expect(service.notes == (refreshFails ? [] : [current]))
        #expect(cancelLookup || refreshFails ? match == nil : match?.content == "Body current")
        #expect(service.errorMessage == (refreshFails ? "refresh failed" : nil))
        #expect(!service.isLoadingList)
        #expect(await lists.callCount == 2)
    }

    @Test(arguments: [false, true])
    func newerLookupSupersedesAnEarlierLookup(latestFails: Bool) async throws {
        let lists = ControlledNoteLists()
        let suiteName = "Zisla.QuickNotesServiceTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let service = makeListService(lists: lists, defaults: defaults)
        let original = NotesAppBridge.NoteSummary(id: "original", title: "Original", modifiedAt: .distantPast)
        let current = NotesAppBridge.NoteSummary(id: "current", title: "Current", modifiedAt: .now)
        service.applyFetchedNotes([original])
        service.errorMessage = "existing editor error"
        let selection = service.selectedID
        let earlier = Task { await service.refreshForLookup() }
        #expect(await lists.waitForCallCount(1))
        let latest = Task { await service.refreshForLookup() }
        #expect(await lists.waitForCallCount(2))
        #expect(!service.isLoadingList)
        await lists.resolveLast(with: latestFails ? .failure(.failed("lookup failed")) : .success([current]))
        await latest.value
        await lists.resolveNext(with: [])
        await earlier.value

        #expect(service.notes == (latestFails ? [original] : [current]))
        #expect(service.selectedID == selection)
        #expect(service.errorMessage == "existing editor error")
        #expect(!service.isLoadingList)
    }

    @Test
    func cancelledLookupDoesNotPublishItsList() async throws {
        let lists = ControlledNoteLists()
        let suiteName = "Zisla.QuickNotesServiceTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let service = makeListService(lists: lists, defaults: defaults)
        service.errorMessage = "existing editor error"
        let lookup = Task { await service.findMatchingSavedContent(for: "Project") }
        #expect(await lists.waitForCallCount(1))
        lookup.cancel()
        await lists.resolveNext(with: [.init(id: "cancelled", title: "Project", modifiedAt: .now)])

        #expect(await lookup.value == nil)
        #expect(service.notes.isEmpty)
        #expect(service.selectedID == nil)
        #expect(service.errorMessage == "existing editor error")
        #expect(!service.isLoadingList)
    }

    @Test(arguments: [false, true], [false, true])
    func lookupSharesAnInFlightVisibleRefresh(cancelLookup: Bool, refreshFails: Bool) async throws {
        let lists = ControlledNoteLists()
        let suiteName = "Zisla.QuickNotesServiceTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let service = makeListService(lists: lists, defaults: defaults)
        let current = NotesAppBridge.NoteSummary(id: "current", title: "Project", modifiedAt: .now)
        let refresh = Task { await service.refresh() }
        #expect(await lists.waitForCallCount(1))
        var lookupFinished = false
        var lookupTask: Task<ClipboardAssistantSavedContentMatch?, Never>?
        // MainActor cannot resume this test until the lookup suspends on the shared refresh.
        await withCheckedContinuation { started in
            lookupTask = Task {
                started.resume()
                let match = await service.findMatchingSavedContent(for: "Project")
                lookupFinished = true
                return match
            }
        }
        let lookup = try #require(lookupTask)
        #expect(!lookupFinished, "The lookup must join the pending refresh before the list resolves")
        if cancelLookup { lookup.cancel() }
        #expect(service.isLoadingList)
        await lists.resolveLast(with: refreshFails ? .failure(.failed("refresh failed")) : .success([current]))
        await refresh.value
        let match = await lookup.value

        #expect(await lists.callCount == 1)
        #expect(service.notes == (refreshFails ? [] : [current]))
        #expect(cancelLookup || refreshFails ? match == nil : match?.content == "Body current")
        #expect(!service.isLoadingList)
        #expect(service.errorMessage == (refreshFails ? "refresh failed" : nil))
    }

    @Test(arguments: [false, true])
    func noteMutationInvalidatesAnInFlightLookup(creating: Bool) async throws {
        let lists = ControlledNoteLists()
        let suiteName = "Zisla.QuickNotesServiceTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let service = makeListService(lists: lists, defaults: defaults)
        let original = NotesAppBridge.NoteSummary(id: "original", title: "Original", modifiedAt: .distantPast)
        let created = NotesAppBridge.NoteSummary(id: "created", title: "Created", modifiedAt: .now)
        let lookup = Task { await service.findMatchingSavedContent(for: "Project") }
        #expect(await lists.waitForCallCount(1))
        service.applyFetchedNotes([original])
        service.select(id: original.id)
        let mutation = Task {
            if creating {
                #expect(await service.create(html: "<div>Created</div>", title: created.title))
            } else {
                await service.delete(id: original.id)
            }
        }
        #expect(await lists.waitForCallCount(2))
        let expected = creating ? [created, original] : []
        await lists.resolveLast(with: .success(expected))
        await mutation.value
        await lists.resolveNext(with: [original])
        _ = await lookup.value

        #expect(service.notes == expected)
        #expect(service.selectedID == (creating ? created.id : service.welcomeNote?.id))
        #expect(!service.isLoadingList)
    }

    @Test
    func savingNoteInvalidatesAnInFlightLookup() async throws {
        let lists = ControlledNoteLists()
        let suiteName = "Zisla.QuickNotesServiceTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let service = makeListService(lists: lists, defaults: defaults)
        let original = NotesAppBridge.NoteSummary(id: "original", title: "Project", modifiedAt: .distantPast)
        let lookup = Task { await service.findMatchingSavedContent(for: "Project") }
        #expect(await lists.waitForCallCount(1))
        service.applyFetchedNotes([original])
        service.select(id: original.id)
        await withCheckedContinuation { saved in
            service.onNoteSaved = { _ in saved.resume() }
            service.scheduleSave(id: original.id, html: "<div>Saved</div>")
        }
        let savedNotes = service.notes
        #expect(savedNotes.first?.modifiedAt != original.modifiedAt)
        await lists.resolveNext(with: [original])
        #expect(await lookup.value?.content == "Body original")

        #expect(service.notes == savedNotes)
        #expect(service.selectedID == original.id)
        #expect(!service.isLoadingList)
    }

    @Test
    func refreshesAgainAfterDeletingDuringAnInFlightRefresh() async throws {
        let lists = ControlledNoteLists()
        let service = QuickNotesService(
            welcomeDismissalDefaults: UserDefaults(suiteName: "Zisla.QuickNotesServiceTests.\(UUID().uuidString)")!,
            operations: QuickNotesService.Operations(
                listNotes: { await lists.listNotes() },
                readNote: { _ in .success(NotesAppBridge.NoteContent(plainText: "", bodyHTML: "")) },
                writeNote: { _, _ in .success(()) },
                createNote: { _, _ in .success("created") },
                deleteNote: { _ in .success(()) }
            )
        )
        let note = NotesAppBridge.NoteSummary(id: "note", title: "随记", modifiedAt: .now)
        service.applyFetchedNotes([note])
        service.select(id: note.id)

        let firstRefresh = Task { await service.refresh() }
        #expect(await lists.waitForCallCount(1))
        let deletion = Task { await service.delete(id: note.id) }
        await lists.resolveNext(with: [note])
        #expect(await lists.waitForCallCount(2))
        await lists.resolveNext(with: [])
        await firstRefresh.value
        await deletion.value

        #expect(service.notes.isEmpty)
        #expect(service.selectedID == service.welcomeNote?.id)
    }

    @Test
    func invalidatesCachedContentWhenPasswordProtectionChanges() async throws {
        let loads = ControlledImmediateNoteLoads()
        let service = QuickNotesService(
            welcomeDismissalDefaults: UserDefaults(suiteName: "Zisla.QuickNotesServiceTests.\(UUID().uuidString)")!,
            operations: QuickNotesService.Operations(
                listNotes: { .success([]) },
                readNote: { id in await loads.readNote(id: id) },
                writeNote: { _, _ in .success(()) },
                createNote: { _, _ in .success("created") },
                deleteNote: { _ in .success(()) }
            )
        )
        let modifiedAt = Date(timeIntervalSinceReferenceDate: 1)
        let unlocked = NotesAppBridge.NoteSummary(id: "note", title: "随记", modifiedAt: modifiedAt)
        service.applyFetchedNotes([unlocked])
        service.select(id: unlocked.id)

        _ = await service.loadNote()
        #expect(await loads.callCount == 1)

        let locked = NotesAppBridge.NoteSummary(
            id: unlocked.id,
            title: unlocked.title,
            modifiedAt: modifiedAt,
            isPasswordProtected: true
        )
        service.applyFetchedNotes([locked])
        let content = await service.loadNote()

        #expect(content == nil)
        #expect(await loads.callCount == 2)
    }

    @Test
    func doesNotReuseAnInFlightLoadAfterItsSummaryChanges() async throws {
        let writes = ControlledNoteWrites()
        let loads = ControlledNoteLoads()
        let service = makeService(writes: writes, loads: loads, saveDelay: .milliseconds(1))
        let old = NotesAppBridge.NoteSummary(
            id: "note",
            title: "随记",
            modifiedAt: Date(timeIntervalSinceReferenceDate: 1)
        )
        let updated = NotesAppBridge.NoteSummary(
            id: old.id,
            title: old.title,
            modifiedAt: Date(timeIntervalSinceReferenceDate: 2)
        )
        service.applyFetchedNotes([old])
        service.select(id: old.id)

        let oldLoad = Task { await service.loadNote() }
        #expect(await loads.waitForCallCount(1))

        service.applyFetchedNotes([updated])
        let currentLoad = Task { await service.loadNote() }
        #expect(await loads.waitForCallCount(2))

        await loads.resolveNext(with: .init(plainText: "旧内容", bodyHTML: "<div>旧内容</div>"))
        #expect(await oldLoad.value == nil)
        await loads.resolveNext(with: .init(plainText: "新内容", bodyHTML: "<div>新内容</div>"))
        #expect(await currentLoad.value?.plainText == "新内容")

        _ = await service.loadNote()
        #expect(await loads.callCount == 2)
    }

    @Test
    func reusesCachedContentUntilItsSummaryChanges() async throws {
        let loads = ControlledImmediateNoteLoads()
        let service = QuickNotesService(
            welcomeDismissalDefaults: UserDefaults(suiteName: "Zisla.QuickNotesServiceTests.\(UUID().uuidString)")!,
            operations: QuickNotesService.Operations(
                listNotes: { .success([]) },
                readNote: { id in await loads.readNote(id: id) },
                writeNote: { _, _ in .success(()) },
                createNote: { _, _ in .success("created") },
                deleteNote: { _ in .success(()) }
            )
        )
        let first = NotesAppBridge.NoteSummary(id: "note", title: "随记", modifiedAt: .distantPast)
        service.applyFetchedNotes([first])
        service.select(id: first.id)

        _ = await service.loadNote()
        _ = await service.loadNote()
        #expect(await loads.callCount == 1)

        service.applyFetchedNotes([
            NotesAppBridge.NoteSummary(id: first.id, title: first.title, modifiedAt: .now)
        ])
        _ = await service.loadNote()
        #expect(await loads.callCount == 2)
    }

    @Test
    func returnsBodyBeforeAsynchronouslyHydratingAttachments() async throws {
        let hydrator = ControlledNoteAttachments()
        let note = NotesAppBridge.NoteSummary(id: "note", title: "随记", modifiedAt: .now)
        let service = QuickNotesService(
            welcomeDismissalDefaults: UserDefaults(suiteName: "Zisla.QuickNotesServiceTests.\(UUID().uuidString)")!,
            operations: QuickNotesService.Operations(
                listNotes: { .success([]) },
                readNote: { _ in .success(.init(plainText: "正文\u{FFFC}", bodyHTML: "<div>正文</div><img src='drawing'>", requiresNativeTextEditing: true)) },
                readAttachments: { id in await hydrator.readAttachments(noteID: id) },
                writeNote: { _, _ in .success(()) },
                createNote: { _, _ in .success("created") },
                deleteNote: { _ in .success(()) }
            )
        )
        service.applyFetchedNotes([note])
        service.select(id: note.id)

        let initial = try #require(await service.loadNote())
        #expect(initial.attachments.isEmpty)
        #expect(initial.requiresNativeTextEditing)
        #expect(await hydrator.waitForCallCount(1))

        let attachment = NotesAppBridge.NoteAttachment(id: "image", name: "image.png", contentIdentifier: "cid", url: "")
        await hydrator.resolveNext(with: [attachment])
        #expect(await waitForCachedAttachments(service, id: note.id, expected: [attachment]))
        #expect(service.cachedContent(for: note.id)?.requiresNativeTextEditing == true)
        #expect(await service.loadNote()?.requiresNativeTextEditing == true)
    }

    @Test
    func cancelsAnOutdatedAttachmentHydrationAfterSelectionChanges() async throws {
        let hydrator = ControlledNoteAttachments()
        let first = NotesAppBridge.NoteSummary(id: "first", title: "第一条", modifiedAt: .now)
        let second = NotesAppBridge.NoteSummary(id: "second", title: "第二条", modifiedAt: .distantPast)
        let service = QuickNotesService(
            welcomeDismissalDefaults: UserDefaults(suiteName: "Zisla.QuickNotesServiceTests.\(UUID().uuidString)")!,
            operations: QuickNotesService.Operations(
                listNotes: { .success([]) },
                readNote: { id in .success(.init(plainText: id, bodyHTML: "<div>\(id)</div>")) },
                readAttachments: { id in await hydrator.readAttachments(noteID: id) },
                writeNote: { _, _ in .success(()) },
                createNote: { _, _ in .success("created") },
                deleteNote: { _ in .success(()) }
            )
        )
        service.applyFetchedNotes([first, second])
        service.select(id: first.id)
        _ = await service.loadNote()
        #expect(await hydrator.waitForCallCount(1))

        service.select(id: second.id)
        _ = await service.loadNote()
        #expect(await hydrator.waitForCallCount(2))
        #expect(await hydrator.waitForCancellation(of: first.id))
        await hydrator.resolveAll()
    }

    @Test
    func createsAndSelectsTheStableNotesIDBeforeTheListConverges() async throws {
        let createdID = "created-note"
        let existing = NotesAppBridge.NoteSummary(id: "existing", title: "新随记", modifiedAt: .now)
        let service = QuickNotesService(
            welcomeDismissalDefaults: UserDefaults(suiteName: "Zisla.QuickNotesServiceTests.\(UUID().uuidString)")!,
            operations: QuickNotesService.Operations(
                listNotes: { .success([existing]) },
                readNote: { id in .success(NotesAppBridge.NoteContent(plainText: id, bodyHTML: "<div>\(id)</div>")) },
                writeNote: { _, _ in .success(()) },
                createNote: { _, _ in .success(createdID) },
                deleteNote: { _ in .success(()) }
            )
        )
        service.applyFetchedNotes([existing])
        service.select(id: existing.id)
        var events: [QuickNotesService.SaveEvent] = []
        service.onNoteSaved = { events.append($0) }

        #expect(await service.create(html: "<div><br></div>", title: existing.title))
        #expect(service.selectedID == createdID)
        #expect(service.notes.first?.id == createdID)
        #expect(await service.loadNote()?.plainText == createdID)
        #expect(events == [.created])
    }

    @Test
    func leavesTheCurrentSelectionWhenCreationFails() async throws {
        let existing = NotesAppBridge.NoteSummary(id: "existing", title: "旧随记", modifiedAt: .now)
        let service = QuickNotesService(
            welcomeDismissalDefaults: UserDefaults(suiteName: "Zisla.QuickNotesServiceTests.\(UUID().uuidString)")!,
            operations: QuickNotesService.Operations(
                listNotes: { .success([existing]) },
                readNote: { _ in .success(NotesAppBridge.NoteContent(plainText: "", bodyHTML: "")) },
                writeNote: { _, _ in .success(()) },
                createNote: { _, _ in .failure(.failed("创建失败")) },
                deleteNote: { _ in .success(()) }
            )
        )
        service.applyFetchedNotes([existing])
        service.select(id: existing.id)
        var events: [QuickNotesService.SaveEvent] = []
        service.onNoteSaved = { events.append($0) }

        #expect(!(await service.create(html: "<div><br></div>")))
        #expect(service.selectedID == existing.id)
        #expect(service.notes.map(\.id) == [existing.id])
        #expect(events.isEmpty)
    }

    @Test(arguments: ["", "<div><br></div>"])
    func creationReportsPersistedSuccessBeforeAFailedListRefresh(html: String) async throws {
        let suiteName = "Zisla.QuickNotesServiceTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        var events: [QuickNotesService.SaveEvent] = []
        let service = QuickNotesService(
            welcomeDismissalDefaults: defaults,
            operations: QuickNotesService.Operations(
                listNotes: {
                    #expect(events == [.created], "The persisted note must be reported before refreshing its list")
                    return .failure(.failed("list refresh failed"))
                },
                readNote: { _ in .success(.init(plainText: "", bodyHTML: html)) },
                writeNote: { _, _ in .success(()) },
                createNote: { _, _ in .success("persisted-note") },
                deleteNote: { _ in .success(()) }
            )
        )
        service.onNoteSaved = { events.append($0) }

        #expect(await service.create(html: html))
        #expect(events == [.created])
        #expect(service.selectedID == "persisted-note")
        #expect(service.errorMessage == "list refresh failed")
    }

    @Test(arguments: ["", "<div><br></div>", "<div><b>format change</b></div>"])
    func successfulActualWritesReportEmptyAndRepeatedContent(html: String) async {
        let writes = ControlledNoteWrites()
        let service = makeService(writes: writes, saveDelay: .zero)
        var events: [QuickNotesService.SaveEvent] = []
        service.onNoteSaved = { events.append($0) }

        #expect(events.isEmpty)
        for count in 1...2 {
            service.scheduleSave(id: "note", html: html)
            #expect(await writes.waitForCallCount(count))
            #expect(events.count == count - 1, "Scheduling alone must not report success")
            await writes.resolveNext()
            await waitForSavingToFinish(service)
            #expect(events.count == count && events.last == .updated)
        }
    }

    @Test
    func failedLatestSaveDoesNotReportSuccessAndCanBeRetried() async {
        let writes = ControlledNoteWrites()
        let service = makeService(writes: writes, saveDelay: .zero)
        var events: [QuickNotesService.SaveEvent] = []
        service.onNoteSaved = { events.append($0) }

        service.scheduleSave(id: "note", html: "retry this edit")
        #expect(await writes.waitForCallCount(1))
        await writes.resolveNext(with: .failure(.failed("write failed")))
        await waitForSavingToFinish(service)
        #expect(events.isEmpty && service.errorMessage == "write failed")

        service.scheduleSave(id: "note", html: "retry this edit")
        #expect(await writes.waitForCallCount(2))
        await writes.resolveNext()
        await waitForSavingToFinish(service)
        #expect(events == [.updated])
    }

    @Test
    func cancellationSuppressesAnInFlightSuccessfulWrite() async {
        let writes = ControlledNoteWrites()
        let service = makeService(writes: writes, saveDelay: .zero)
        var events: [QuickNotesService.SaveEvent] = []
        service.onNoteSaved = { events.append($0) }

        service.scheduleSave(id: "note", html: "cancelled edit")
        #expect(await writes.waitForCallCount(1))
        service.cancelPendingSave()
        await writes.resolveNext()
        await waitForSavingToFinish(service)
        #expect(events.isEmpty)
    }

    @Test
    func cancelledSuccessfulWriteInvalidatesCachedContentWithoutEmittingSavedEvent() async throws {
        let suiteName = "Zisla.QuickNotesServiceTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let writes = ControlledNoteWrites()
        var remoteText = "v0"
        var remoteHTML = "<div>v0</div>"
        let service = QuickNotesService(
            welcomeDismissalDefaults: defaults,
            operations: .init(
                listNotes: { .success([]) },
                readNote: { _ in .success(.init(plainText: remoteText, bodyHTML: remoteHTML)) },
                writeNote: { id, html in await writes.write(id: id, html: html) },
                createNote: { _, _ in .success("created") },
                deleteNote: { _ in .success(()) }
            ),
            saveDelay: .zero
        )
        var events: [QuickNotesService.SaveEvent] = []
        service.onNoteSaved = { events.append($0) }
        let note = NotesAppBridge.NoteSummary(
            id: "note",
            title: "Note",
            modifiedAt: Date(timeIntervalSinceReferenceDate: 1)
        )
        service.applyFetchedNotes([note])
        service.select(id: note.id)
        #expect(await service.loadNote()?.plainText == "v0")
        #expect(service.cachedContent(for: note.id)?.plainText == "v0")

        service.scheduleSave(id: note.id, html: "<div>v1</div>")
        #expect(await writes.waitForCallCount(1))
        service.cancelPendingSave()
        remoteText = "v1"
        remoteHTML = "<div>v1</div>"
        await writes.resolveNext(with: .success(()))
        await waitForSavingToFinish(service)

        #expect(events.isEmpty)
        #expect(service.cachedContent(for: note.id) == nil)
        #expect(await service.loadNote()?.plainText == "v1")
    }

    @Test
    func supersededSuccessfulWriteInvalidatesCacheEvenWhenLaterWriteFails() async throws {
        let suiteName = "Zisla.QuickNotesServiceTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let writes = ControlledNoteWrites()
        var remoteText = "v0"
        var remoteHTML = "<div>v0</div>"
        let service = QuickNotesService(
            welcomeDismissalDefaults: defaults,
            operations: .init(
                listNotes: { .success([]) },
                readNote: { _ in .success(.init(plainText: remoteText, bodyHTML: remoteHTML)) },
                writeNote: { id, html in await writes.write(id: id, html: html) },
                createNote: { _, _ in .success("created") },
                deleteNote: { _ in .success(()) }
            ),
            saveDelay: .zero
        )
        var events: [QuickNotesService.SaveEvent] = []
        service.onNoteSaved = { events.append($0) }
        let note = NotesAppBridge.NoteSummary(
            id: "note",
            title: "Note",
            modifiedAt: Date(timeIntervalSinceReferenceDate: 1)
        )
        service.applyFetchedNotes([note])
        service.select(id: note.id)
        #expect(await service.loadNote()?.plainText == "v0")

        service.scheduleSave(id: note.id, html: "<div>v1</div>")
        #expect(await writes.waitForCallCount(1))
        service.scheduleSave(id: note.id, html: "<div>v2</div>")
        remoteText = "v1"
        remoteHTML = "<div>v1</div>"
        await writes.resolveNext(with: .success(()))
        #expect(await writes.waitForCallCount(2))
        #expect(events.isEmpty)
        #expect(service.cachedContent(for: note.id) == nil)

        await writes.resolveNext(with: .failure(.failed("v2 failed")))
        await waitForSavingToFinish(service)

        #expect(events.isEmpty)
        #expect(service.errorMessage == "v2 failed")
        #expect(service.cachedContent(for: note.id) == nil)
        #expect(await service.loadNote()?.plainText == "v1")
    }

    @Test
    func createFinishingWhileEditIsInFlightKeepsIsSavingTrue() async throws {
        let suiteName = "Zisla.QuickNotesServiceTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let writes = ControlledNoteWrites()
        let existing = NotesAppBridge.NoteSummary(id: "existing", title: "Existing", modifiedAt: .now)
        let service = QuickNotesService(
            welcomeDismissalDefaults: defaults,
            operations: .init(
                listNotes: { .success([existing]) },
                readNote: { id in .success(.init(plainText: id, bodyHTML: "<div>\(id)</div>")) },
                writeNote: { id, html in await writes.write(id: id, html: html) },
                createNote: { _, _ in .success("created") },
                deleteNote: { _ in .success(()) }
            ),
            saveDelay: .zero
        )
        service.applyFetchedNotes([existing])
        service.scheduleSave(id: existing.id, html: "<div>edited</div>")
        #expect(await writes.waitForCallCount(1))
        #expect(service.isSaving)

        #expect(await service.create(html: "<div>new</div>", title: "New"))
        #expect(service.isSaving)

        await writes.resolveNext(with: .success(()))
        await waitForSavingToFinish(service)
        #expect(!service.isSaving)
    }

    @Test
    func editFinishingWhileCreateIsInFlightKeepsIsSavingTrue() async throws {
        let suiteName = "Zisla.QuickNotesServiceTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let writes = ControlledNoteWrites()
        let creates = ControlledNoteCreates()
        let existing = NotesAppBridge.NoteSummary(id: "existing", title: "Existing", modifiedAt: .now)
        let service = QuickNotesService(
            welcomeDismissalDefaults: defaults,
            operations: .init(
                listNotes: { .success([existing]) },
                readNote: { id in .success(.init(plainText: id, bodyHTML: "<div>\(id)</div>")) },
                writeNote: { id, html in await writes.write(id: id, html: html) },
                createNote: { title, html in await creates.create(title: title, html: html) },
                deleteNote: { _ in .success(()) }
            ),
            saveDelay: .zero
        )
        var events: [QuickNotesService.SaveEvent] = []
        service.onNoteSaved = { events.append($0) }
        service.applyFetchedNotes([existing])
        service.scheduleSave(id: existing.id, html: "<div>edited</div>")
        #expect(await writes.waitForCallCount(1))

        let createTask = Task { await service.create(html: "<div>new</div>", title: "New") }
        #expect(await creates.waitForCallCount(1))
        #expect(service.isSaving)

        await writes.resolveNext(with: .success(()))
        for _ in 0..<100 {
            if events.contains(.updated) { break }
            try await Task.sleep(for: .milliseconds(5))
        }
        #expect(events == [.updated])
        #expect(service.isSaving)

        await creates.resolveNext(with: .success("created"))
        #expect(await createTask.value)
        #expect(!service.isSaving)
    }

    @Test
    func overlappingCreatesKeepIsSavingTrueUntilLastCompletes() async throws {
        let suiteName = "Zisla.QuickNotesServiceTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let creates = ControlledNoteCreates()
        let service = QuickNotesService(
            welcomeDismissalDefaults: defaults,
            operations: .init(
                listNotes: { .success([]) },
                readNote: { id in .success(.init(plainText: id, bodyHTML: "<div>\(id)</div>")) },
                writeNote: { _, _ in .success(()) },
                createNote: { title, html in await creates.create(title: title, html: html) },
                deleteNote: { _ in .success(()) }
            ),
            saveDelay: .zero
        )

        let firstCreate = Task { await service.create(html: "<div>one</div>", title: "One") }
        #expect(await creates.waitForCallCount(1))
        let secondCreate = Task { await service.create(html: "<div>two</div>", title: "Two") }
        #expect(await creates.waitForCallCount(2))
        #expect(service.isSaving)

        await creates.resolveNext(with: .success("one"))
        #expect(await firstCreate.value)
        #expect(service.isSaving)

        await creates.resolveNext(with: .success("two"))
        #expect(await secondCreate.value)
        #expect(!service.isSaving)
    }

    @Test
    func debouncedEditsReportOnlyTheFinalPersistedBody() async {
        let writes = ControlledNoteWrites()
        let service = makeService(writes: writes, saveDelay: .milliseconds(1))
        var events: [QuickNotesService.SaveEvent] = []
        service.onNoteSaved = { events.append($0) }

        service.scheduleSave(id: "note", html: "first edit")
        service.scheduleSave(id: "note", html: "second edit")
        service.scheduleSave(id: "note", html: "final edit")
        #expect(await writes.waitForCallCount(1))
        #expect(await writes.calls == [.init(id: "note", html: "final edit")])
        #expect(events.isEmpty)
        await writes.resolveNext()
        await waitForSavingToFinish(service)
        #expect(events == [.updated])
    }

    private func makeService(
        writes: ControlledNoteWrites,
        loads: ControlledNoteLoads? = nil,
        deletes: ControlledNoteDeletes? = nil,
        saveDelay: Duration
    ) -> QuickNotesService {
        QuickNotesService(
            welcomeDismissalDefaults: UserDefaults(suiteName: "Zisla.QuickNotesServiceTests.\(UUID().uuidString)")!,
            operations: QuickNotesService.Operations(
                listNotes: { .success([]) },
                readNote: { id in
                    if let loads {
                        return await loads.readNote(id: id)
                    }
                    return .success(NotesAppBridge.NoteContent(plainText: "", bodyHTML: ""))
                },
                writeNote: { id, html in await writes.write(id: id, html: html) },
                createNote: { _, _ in .success("created") },
                deleteNote: { id in
                    if let deletes {
                        return await deletes.delete(id: id)
                    }
                    return .success(())
                }
            ),
            saveDelay: saveDelay
        )
    }

    private func makeListService(
        lists: ControlledNoteLists,
        defaults: UserDefaults,
        onListResult: (() -> Void)? = nil
    ) -> QuickNotesService {
        QuickNotesService(
            welcomeDismissalDefaults: defaults,
            operations: .init(
                listNotes: {
                    let result = await lists.listNotes()
                    onListResult?()
                    return result
                },
                readNote: { id in .success(.init(plainText: "Body \(id)", bodyHTML: "<div>Body \(id)</div>")) },
                writeNote: { _, _ in .success(()) },
                createNote: { _, _ in .success("created") },
                deleteNote: { _ in .success(()) }
            ),
            saveDelay: .zero
        )
    }

    private func waitForCachedAttachments(
        _ service: QuickNotesService,
        id: String,
        expected: [NotesAppBridge.NoteAttachment]
    ) async -> Bool {
        for _ in 0..<100 {
            if service.cachedContent(for: id)?.attachments == expected { return true }
            try? await Task.sleep(for: .milliseconds(5))
        }
        return false
    }

    private func waitForSavingToFinish(_ service: QuickNotesService) async {
        for await saving in service.$isSaving.values {
            if !saving { return }
        }
    }
}

private actor ControlledNoteAttachments {
    private struct Pending {
        let id: String
        let continuation: CheckedContinuation<Result<[NotesAppBridge.NoteAttachment], NotesAppError>, Never>
    }

    private var pending: [Pending] = []
    private(set) var callCount = 0
    private(set) var cancelledIDs: Set<String> = []

    func readAttachments(noteID: String) async -> Result<[NotesAppBridge.NoteAttachment], NotesAppError> {
        callCount += 1
        return await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                pending.append(Pending(id: noteID, continuation: continuation))
            }
        } onCancel: {
            Task { await self.cancel(noteID: noteID) }
        }
    }

    func waitForCallCount(_ count: Int) async -> Bool {
        for _ in 0..<100 {
            if callCount >= count { return true }
            try? await Task.sleep(for: .milliseconds(5))
        }
        return false
    }

    func waitForCancellation(of id: String) async -> Bool {
        for _ in 0..<100 {
            if cancelledIDs.contains(id) { return true }
            try? await Task.sleep(for: .milliseconds(5))
        }
        return false
    }

    func resolveNext(with attachments: [NotesAppBridge.NoteAttachment]) {
        guard !pending.isEmpty else { return }
        pending.removeFirst().continuation.resume(returning: .success(attachments))
    }

    func resolveAll() {
        let unresolved = pending
        pending.removeAll()
        for value in unresolved {
            value.continuation.resume(returning: .success([]))
        }
    }

    private func cancel(noteID: String) {
        cancelledIDs.insert(noteID)
        guard let index = pending.firstIndex(where: { $0.id == noteID }) else { return }
        pending.remove(at: index).continuation.resume(returning: .success([]))
    }
}

private actor ControlledNoteLists {
    private var continuations: [CheckedContinuation<Result<[NotesAppBridge.NoteSummary], NotesAppError>, Never>] = []
    private(set) var callCount = 0

    func listNotes() async -> Result<[NotesAppBridge.NoteSummary], NotesAppError> {
        callCount += 1
        return await withCheckedContinuation { continuation in
            continuations.append(continuation)
        }
    }

    func waitForCallCount(_ count: Int) async -> Bool {
        for _ in 0..<100 {
            if callCount >= count { return true }
            try? await Task.sleep(for: .milliseconds(5))
        }
        return false
    }

    func resolveNext(with notes: [NotesAppBridge.NoteSummary]) {
        guard !continuations.isEmpty else { return }
        continuations.removeFirst().resume(returning: .success(notes))
    }

    func resolveLast(with result: Result<[NotesAppBridge.NoteSummary], NotesAppError>) {
        guard !continuations.isEmpty else { return }
        continuations.removeLast().resume(returning: result)
    }
}

private actor ControlledImmediateNoteLoads {
    private(set) var callCount = 0

    func readNote(id: String) -> Result<NotesAppBridge.NoteContent, NotesAppError> {
        callCount += 1
        return .success(NotesAppBridge.NoteContent(plainText: id, bodyHTML: "<div>\(id)</div>"))
    }
}

private actor ControlledNoteWrites {
    struct Call: Sendable, Equatable {
        let id: String
        let html: String
    }

    private var continuations: [CheckedContinuation<Result<Void, NotesAppError>, Never>] = []
    private(set) var calls: [Call] = []

    var callCount: Int { calls.count }

    func write(id: String, html: String) async -> Result<Void, NotesAppError> {
        calls.append(Call(id: id, html: html))
        return await withCheckedContinuation { continuation in
            continuations.append(continuation)
        }
    }

    func waitForCallCount(_ count: Int) async -> Bool {
        for _ in 0..<100 {
            if calls.count >= count { return true }
            try? await Task.sleep(for: .milliseconds(5))
        }
        return false
    }

    func resolveNext(with result: Result<Void, NotesAppError> = .success(())) {
        guard !continuations.isEmpty else { return }
        continuations.removeFirst().resume(returning: result)
    }

    func resolveAll() {
        let pending = continuations
        continuations.removeAll()
        for continuation in pending {
            continuation.resume(returning: .success(()))
        }
    }
}

private actor ControlledNoteCreates {
    private var continuations: [CheckedContinuation<Result<String, NotesAppError>, Never>] = []
    private(set) var callCount = 0

    func create(title _: String, html _: String) async -> Result<String, NotesAppError> {
        callCount += 1
        return await withCheckedContinuation { continuation in
            continuations.append(continuation)
        }
    }

    func waitForCallCount(_ count: Int) async -> Bool {
        for _ in 0..<100 {
            if callCount >= count { return true }
            try? await Task.sleep(for: .milliseconds(5))
        }
        return false
    }

    func resolveNext(with result: Result<String, NotesAppError>) {
        guard !continuations.isEmpty else { return }
        continuations.removeFirst().resume(returning: result)
    }
}

private actor ControlledNoteDeletes {
    private(set) var calls: [String] = []

    var callCount: Int { calls.count }

    func delete(id: String) async -> Result<Void, NotesAppError> {
        calls.append(id)
        return .success(())
    }

    func waitForCallCount(_ count: Int) async -> Bool {
        for _ in 0..<100 {
            if calls.count >= count { return true }
            try? await Task.sleep(for: .milliseconds(5))
        }
        return false
    }

    func resolveAll() {
    }
}

private actor ControlledNoteLoads {
    private var continuations: [CheckedContinuation<Result<NotesAppBridge.NoteContent, NotesAppError>, Never>] = []
    private(set) var callCount = 0

    func readNote(id _: String) async -> Result<NotesAppBridge.NoteContent, NotesAppError> {
        callCount += 1
        return await withCheckedContinuation { continuation in
            continuations.append(continuation)
        }
    }

    func waitForCallCount(_ count: Int) async -> Bool {
        for _ in 0..<100 {
            if callCount >= count { return true }
            try? await Task.sleep(for: .milliseconds(5))
        }
        return false
    }

    func resolveNext(with content: NotesAppBridge.NoteContent) {
        guard !continuations.isEmpty else { return }
        continuations.removeFirst().resume(returning: .success(content))
    }

    func resolveAll() {
        let pending = continuations
        continuations.removeAll()
        for continuation in pending {
            continuation.resume(returning: .success(NotesAppBridge.NoteContent(plainText: "", bodyHTML: "")))
        }
    }
}
