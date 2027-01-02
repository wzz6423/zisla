import Combine
import Darwin
import Foundation
import ZislaCore

@MainActor
public final class MarkdownVaultStore: ObservableObject {
    public struct Configuration: Codable, Equatable, Sendable {
        public var vaults: [MarkdownVaultEntry]
        public var defaultSubfolder: String
        public var frontmatterTemplate: String

        public init(
            vaults: [MarkdownVaultEntry] = [],
            defaultSubfolder: String = "",
            frontmatterTemplate: String = MarkdownVaultService.defaultFrontmatterTemplate
        ) {
            self.vaults = vaults
            self.defaultSubfolder = defaultSubfolder
            self.frontmatterTemplate = frontmatterTemplate
        }
    }

    public typealias VaultResolver = (MarkdownVaultEntry) -> (url: URL, stopAccessing: (() -> Void)?)?
    public typealias PickedScopeAcquirer = (URL) -> (() -> Void)?
    public typealias ItemTrasher = (URL) throws -> Void

    public enum NavigationDirection {
        case previous
        case next
    }

    public static let defaultConfigKey = "dev.zisla.markdown-vault.config"

    @Published public private(set) var vaults: [MarkdownVaultEntry]
    @Published public var defaultSubfolder: String {
        didSet {
            guard defaultSubfolder != oldValue else { return }
            persistConfiguration()
        }
    }

    @Published public var frontmatterTemplate: String {
        didSet {
            guard frontmatterTemplate != oldValue else { return }
            persistConfiguration()
        }
    }

    @Published public private(set) var notes: [MarkdownVaultNoteSummary] = []
    @Published public private(set) var filteredNotes: [MarkdownVaultNoteSummary] = []
    @Published public var selectedNoteID: String?
    @Published public private(set) var loadedDocument: MarkdownVaultDocument?
    @Published public var draftText = ""
    @Published public var searchQuery = "" {
        didSet {
            guard searchQuery != oldValue else { return }
            recomputeFilteredNotes()
        }
    }
    @Published public private(set) var isDirty = false
    @Published public private(set) var isSaving = false
    @Published public private(set) var isScanning = false
    @Published public private(set) var hasConflict = false
    @Published public private(set) var errorMessage: String?
    @Published public private(set) var errorRevision: UInt64 = 0

    public let service: MarkdownVaultService
    private let defaults: UserDefaults
    private let configKey: String
    private let resolveVaultURL: VaultResolver
    private let acquirePickedScope: PickedScopeAcquirer
    private let saveDebounceDuration: Duration
    private var searchBodies: [String: String] = [:]
    private var activeScopedAccess: [UUID: (url: URL, stop: (() -> Void)?)] = [:]
    private var pendingSaveTask: Task<Void, Never>?
    private var refreshTask: Task<Void, Never>?
    private var refreshGeneration: UInt64 = 0

    public var subfolderValidationError: String? {
        guard !defaultSubfolder.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return nil
        }
        do {
            _ = try service.validateRelativeSubfolder(defaultSubfolder)
            return nil
        } catch {
            return (error as? MarkdownVaultError)?.localizationKey ?? MarkdownVaultError.invalidPath.localizationKey
        }
    }

    public init(
        defaults: UserDefaults = .standard,
        configKey: String = MarkdownVaultStore.defaultConfigKey,
        service: MarkdownVaultService = MarkdownVaultService(),
        saveDebounceDuration: Duration = .milliseconds(700),
        resolveVaultURL: VaultResolver? = nil,
        acquirePickedScope: PickedScopeAcquirer? = nil
    ) {
        self.defaults = defaults
        self.configKey = configKey
        self.service = service
        self.saveDebounceDuration = saveDebounceDuration
        self.resolveVaultURL = resolveVaultURL ?? Self.defaultResolveVaultURL
        self.acquirePickedScope = acquirePickedScope ?? Self.defaultAcquirePickedScope

        let decoded: Configuration = if let data = defaults.data(forKey: configKey),
                                        let loaded = try? JSONDecoder().decode(Configuration.self, from: data) {
            loaded
        } else {
            Configuration()
        }
        vaults = decoded.vaults
        defaultSubfolder = decoded.defaultSubfolder
        frontmatterTemplate = decoded.frontmatterTemplate
    }

    public static func defaultAcquirePickedScope(_ url: URL) -> (() -> Void)? {
        guard url.startAccessingSecurityScopedResource() else { return nil }
        return { url.stopAccessingSecurityScopedResource() }
    }

    public static func defaultResolveVaultURL(_ entry: MarkdownVaultEntry) -> (url: URL, stopAccessing: (() -> Void)?)? {
        if let bookmarkData = entry.bookmarkData {
            var isStale = false
            if let resolved = try? URL(
                resolvingBookmarkData: bookmarkData,
                options: [.withSecurityScope, .withoutUI],
                relativeTo: nil,
                bookmarkDataIsStale: &isStale
            ) {
                let accessed = resolved.startAccessingSecurityScopedResource()
                if isAccessibleDirectory(resolved) {
                    return (resolved, accessed ? { resolved.stopAccessingSecurityScopedResource() } : nil)
                }
                if accessed {
                    resolved.stopAccessingSecurityScopedResource()
                }
            }
            isStale = false
            if let resolved = try? URL(
                resolvingBookmarkData: bookmarkData,
                options: [.withoutUI],
                relativeTo: nil,
                bookmarkDataIsStale: &isStale
            ), isAccessibleDirectory(resolved) {
                let accessed = resolved.startAccessingSecurityScopedResource()
                return (resolved, accessed ? { resolved.stopAccessingSecurityScopedResource() } : nil)
            }
        }
        let fallback = URL(fileURLWithPath: entry.path, isDirectory: true)
        guard isAccessibleDirectory(fallback) else { return nil }
        return (fallback, nil)
    }

    private static func isAccessibleDirectory(_ url: URL) -> Bool {
        guard url.isFileURL else { return false }
        var path = url.path(percentEncoded: false)
        // POSIX lstat follows a final symlink when the path ends with '/'.
        while path.count > 1, path.hasSuffix("/") {
            path.removeLast()
        }
        guard !path.isEmpty, !path.contains("\0") else { return false }
        var info = stat()
        guard lstat(path, &info) == 0, (info.st_mode & S_IFMT) == S_IFDIR else {
            return false
        }
        return access(path, R_OK | X_OK) == 0
    }

    // MARK: - Vault Management

    @discardableResult
    public func addVault(
        url: URL,
        bookmarkData: Data? = nil,
        displayName: String? = nil
    ) throws -> MarkdownVaultEntry {
        let canonical: URL
        do {
            canonical = try service.validateVaultRoot(url)
        } catch {
            recordError((error as? MarkdownVaultError)?.localizationKey ?? error.localizedDescription)
            throw error
        }
        let canonicalPath = canonical.path(percentEncoded: false)
        let entry: MarkdownVaultEntry
        if let existingIndex = vaults.firstIndex(where: { $0.path == canonicalPath }) {
            if let bookmarkData, vaults[existingIndex].bookmarkData != bookmarkData {
                vaults[existingIndex].bookmarkData = bookmarkData
                releaseAccess(for: vaults[existingIndex].id)
                persistConfiguration()
            }
            entry = vaults[existingIndex]
        } else {
            let name = displayName?.trimmingCharacters(in: .whitespacesAndNewlines)
            entry = MarkdownVaultEntry(
                displayName: (name?.isEmpty == false) ? name! : canonical.lastPathComponent,
                path: canonicalPath,
                bookmarkData: bookmarkData,
                isObsidianVault: service.detectObsidianVault(at: canonical)
            )
            vaults.append(entry)
            persistConfiguration()
        }
        errorMessage = nil
        seedAccessForPickedVault(entry, pickedURL: url, canonicalURL: canonical)
        refreshAll()
        return entry
    }

    private func seedAccessForPickedVault(_ entry: MarkdownVaultEntry, pickedURL: URL, canonicalURL: URL) {
        guard activeScopedAccess[entry.id] == nil else { return }
        if let resolved = resolveVaultURL(entry) {
            if resolved.stopAccessing != nil {
                activeScopedAccess[entry.id] = (url: resolved.url, stop: resolved.stopAccessing)
                return
            }
            // Retain the user-picked security scope when bookmark resolution fell back without a scope token.
            let stopPicked = acquirePickedScope(pickedURL)
            activeScopedAccess[entry.id] = (url: resolved.url, stop: stopPicked)
            return
        }
        if let stopPicked = acquirePickedScope(pickedURL) {
            if Self.isAccessibleDirectory(canonicalURL) {
                activeScopedAccess[entry.id] = (url: canonicalURL, stop: stopPicked)
            } else {
                stopPicked()
            }
        }
    }

    public func removeVault(id: UUID) {
        cancelRefresh()
        if loadedDocument?.summary.vaultID == id {
            cancelPendingSave()
            loadedDocument = nil
            selectedNoteID = nil
            draftText = ""
            isDirty = false
            hasConflict = false
        }
        releaseAccess(for: id)
        vaults.removeAll { $0.id == id }
        notes.removeAll { $0.vaultID == id }
        searchBodies = searchBodies.filter { !$0.key.hasPrefix("\(id.uuidString):") }
        recomputeFilteredNotes()
        persistConfiguration()
        if selectedNoteID == nil, let first = notes.first {
            selectNote(id: first.id)
        }
    }

    // MARK: - Scanning & Selection

    private struct ResolvedVault: Sendable {
        let entry: MarkdownVaultEntry
        let rootURL: URL
    }

    private struct ScanOutcome: Sendable {
        var obsidianFlags: [(UUID, Bool)] = []
        var notes: [MarkdownVaultNoteSummary] = []
        var searchBodies: [String: String] = [:]
        var errorMessage: String?
    }

    @discardableResult
    public func refreshAll() -> Task<Void, Never> {
        refreshGeneration &+= 1
        let generation = refreshGeneration
        refreshTask?.cancel()
        isScanning = true
        errorMessage = nil

        var resolved: [ResolvedVault] = []
        var initialError: String?
        for entry in vaults {
            guard let rootURL = acquireRootURL(for: entry) else {
                initialError = MarkdownVaultError.invalidVaultRoot.localizationKey
                continue
            }
            resolved.append(ResolvedVault(entry: entry, rootURL: rootURL))
        }

        let resolvedVaults = resolved
        let errorFromAcquire = initialError
        let service = self.service
        let scanTask = Task.detached(priority: .userInitiated) {
            Self.scanResolvedVaults(resolvedVaults, service: service)
        }
        let task = Task { [weak self] in
            let outcome = await withTaskCancellationHandler {
                await scanTask.value
            } onCancel: {
                scanTask.cancel()
            }
            guard !Task.isCancelled else { return }
            guard let self, self.refreshGeneration == generation else { return }
            self.applyScanOutcome(outcome, initialError: errorFromAcquire)
        }
        refreshTask = task
        return task
    }

    nonisolated private static func scanResolvedVaults(
        _ resolvedVaults: [ResolvedVault],
        service: MarkdownVaultService
    ) -> ScanOutcome {
        var outcome = ScanOutcome()
        for item in resolvedVaults {
            if Task.isCancelled { return outcome }
            let isObsidian = service.detectObsidianVault(at: item.rootURL)
            var vaultEntry = item.entry
            vaultEntry.isObsidianVault = isObsidian
            outcome.obsidianFlags.append((vaultEntry.id, isObsidian))
            do {
                let scanned = try service.scanVault(vaultEntry, rootURL: item.rootURL)
                for note in scanned {
                    outcome.notes.append(note.summary)
                    outcome.searchBodies[note.summary.id] = note.searchBody
                }
            } catch {
                outcome.errorMessage = (error as? MarkdownVaultError)?.localizationKey ?? error.localizedDescription
            }
        }
        outcome.notes.sort { lhs, rhs in
            if lhs.modifiedAt != rhs.modifiedAt { return lhs.modifiedAt > rhs.modifiedAt }
            return lhs.relativePath.localizedStandardCompare(rhs.relativePath) == .orderedAscending
        }
        return outcome
    }

    private func applyScanOutcome(_ outcome: ScanOutcome, initialError: String?) {
        isScanning = false
        refreshTask = nil

        var updatedVaults = vaults
        var vaultsChanged = false
        for (vaultID, isObsidian) in outcome.obsidianFlags {
            if let index = updatedVaults.firstIndex(where: { $0.id == vaultID }),
               updatedVaults[index].isObsidianVault != isObsidian {
                updatedVaults[index].isObsidianVault = isObsidian
                vaultsChanged = true
            }
        }
        if vaultsChanged {
            vaults = updatedVaults
            persistConfiguration()
        }

        notes = outcome.notes
        searchBodies = outcome.searchBodies
        recomputeFilteredNotes()

        let scanError = outcome.errorMessage ?? initialError
        if let scanError {
            recordError(scanError)
        } else {
            errorMessage = nil
        }

        if let currentID = selectedNoteID, notes.contains(where: { $0.id == currentID }) {
            if !isDirty {
                selectNote(id: currentID)
                if errorMessage == nil, let scanError {
                    errorMessage = scanError
                }
            }
            return
        }
        if let first = notes.first {
            selectNote(id: first.id)
            if errorMessage == nil, let scanError {
                errorMessage = scanError
            }
        } else {
            selectedNoteID = nil
            loadedDocument = nil
            draftText = ""
            isDirty = false
            hasConflict = false
        }
    }

    private func cancelRefresh() {
        refreshGeneration &+= 1
        refreshTask?.cancel()
        refreshTask = nil
        isScanning = false
    }

    public func selectNote(id: String) {
        if id != selectedNoteID, isDirty {
            if hasConflict || !flushPendingSave() {
                return
            }
        }
        cancelPendingSave()
        guard let summary = notes.first(where: { $0.id == id }),
              let entry = vaults.first(where: { $0.id == summary.vaultID }),
              let rootURL = acquireRootURL(for: entry)
        else {
            recordError(MarkdownVaultError.noteNotFound.localizationKey)
            return
        }
        do {
            let document = try service.loadNote(
                vault: entry,
                rootURL: rootURL,
                relativePath: summary.relativePath
            )
            selectedNoteID = document.summary.id
            loadedDocument = document
            draftText = document.content
            isDirty = false
            hasConflict = false
            errorMessage = nil
        } catch {
            recordError((error as? MarkdownVaultError)?.localizationKey ?? error.localizedDescription)
        }
    }

    public func reloadSelectedNote() {
        guard let summary = loadedDocument?.summary
            ?? notes.first(where: { $0.id == selectedNoteID })
        else { return }
        cancelPendingSave()
        hasConflict = false
        isDirty = false
        selectNote(id: summary.id)
    }

    // MARK: - Editing & Conflict-Safe Atomic Save

    public func updateDraft(_ newText: String) {
        draftText = newText
        guard let loadedDocument else {
            isDirty = false
            return
        }
        isDirty = newText != loadedDocument.content
        guard isDirty, !hasConflict else {
            cancelPendingSave()
            return
        }
        scheduleDebouncedSave()
    }

    @discardableResult
    public func flushPendingSave() -> Bool {
        cancelPendingSave()
        guard isDirty, !hasConflict else { return false }
        return persistDraft(ignoreConflict: false)
    }

    @discardableResult
    public func overwriteConflict() -> Bool {
        cancelPendingSave()
        return persistDraft(ignoreConflict: true)
    }

    private func scheduleDebouncedSave() {
        cancelPendingSave()
        let delay = saveDebounceDuration
        pendingSaveTask = Task { [weak self] in
            do {
                try await Task.sleep(for: delay)
            } catch {
                return
            }
            guard !Task.isCancelled else { return }
            self?.flushPendingSave()
        }
    }

    private func cancelPendingSave() {
        pendingSaveTask?.cancel()
        pendingSaveTask = nil
    }

    private func persistDraft(ignoreConflict: Bool) -> Bool {
        guard let document = loadedDocument,
              let entry = vaults.first(where: { $0.id == document.summary.vaultID }),
              let rootURL = acquireRootURL(for: entry)
        else {
            return false
        }
        isSaving = true
        defer { isSaving = false }

        do {
            let saved = try service.saveNote(
                vault: entry,
                rootURL: rootURL,
                relativePath: document.summary.relativePath,
                content: draftText,
                expectedVersion: ignoreConflict ? nil : document.version
            )
            loadedDocument = saved
            isDirty = draftText != saved.content
            hasConflict = false
            errorMessage = nil
            updateIndexEntry(with: saved)
            return true
        } catch MarkdownVaultError.conflict {
            hasConflict = true
            recordError(MarkdownVaultError.conflict(current: document.version).localizationKey)
            return false
        } catch {
            recordError((error as? MarkdownVaultError)?.localizationKey ?? error.localizedDescription)
            return false
        }
    }

    private func updateIndexEntry(with document: MarkdownVaultDocument) {
        if let index = notes.firstIndex(where: { $0.id == document.summary.id }) {
            notes[index] = document.summary
        } else {
            notes.insert(document.summary, at: 0)
        }
        searchBodies[document.summary.id] = String(document.body.unicodeScalars.prefix(MarkdownVaultService.maxSearchBodyScalars))
        recomputeFilteredNotes()
    }

    private func recomputeFilteredNotes() {
        filteredNotes = service.search(query: searchQuery, notes: notes, searchBodies: searchBodies)
    }

    // MARK: - Create, Rename, Trash, Tasks & Wikilinks

    @discardableResult
    public func createEmptyNote(
        in vaultID: UUID? = nil,
        baseName: String = "Untitled"
    ) -> MarkdownVaultDocument? {
        if isDirty {
            if hasConflict {
                let conflictKey = loadedDocument.map { MarkdownVaultError.conflict(current: $0.version).localizationKey }
                    ?? "文件已在外部被修改，请先重新加载或确认覆盖保存。"
                recordError(conflictKey)
                return nil
            }
            if !flushPendingSave() {
                return nil
            }
        }
        cancelPendingSave()
        guard !vaults.isEmpty else {
            recordError("尚未添加笔记库")
            return nil
        }
        guard let (entry, rootURL) = resolveTargetVault(for: vaultID) else {
            recordError(MarkdownVaultError.invalidVaultRoot.localizationKey)
            return nil
        }
        do {
            let created = try service.createEmptyNote(
                vault: entry,
                rootURL: rootURL,
                subfolder: defaultSubfolder,
                baseName: baseName
            )
            updateIndexEntry(with: created)
            if !searchQuery.isEmpty, !filteredNotes.contains(where: { $0.id == created.summary.id }) {
                searchQuery = ""
            }
            selectedNoteID = created.summary.id
            loadedDocument = created
            draftText = created.content
            isDirty = false
            hasConflict = false
            errorMessage = nil
            return created
        } catch {
            recordError((error as? MarkdownVaultError)?.localizationKey ?? error.localizedDescription)
            return nil
        }
    }

    @discardableResult
    public func createNote(title: String, in vaultID: UUID? = nil) -> MarkdownVaultDocument? {
        if isDirty {
            if hasConflict {
                let conflictKey = loadedDocument.map { MarkdownVaultError.conflict(current: $0.version).localizationKey }
                    ?? "文件已在外部被修改，请先重新加载或确认覆盖保存。"
                recordError(conflictKey)
                return nil
            }
            if !flushPendingSave() {
                return nil
            }
        }
        cancelPendingSave()
        guard !vaults.isEmpty else {
            recordError("尚未添加笔记库")
            return nil
        }
        guard let (entry, rootURL) = resolveTargetVault(for: vaultID) else {
            recordError(MarkdownVaultError.invalidVaultRoot.localizationKey)
            return nil
        }
        do {
            let created = try service.createNote(
                vault: entry,
                rootURL: rootURL,
                title: title,
                subfolder: defaultSubfolder,
                frontmatterTemplate: frontmatterTemplate
            )
            updateIndexEntry(with: created)
            if !searchQuery.isEmpty, !filteredNotes.contains(where: { $0.id == created.summary.id }) {
                searchQuery = ""
            }
            selectedNoteID = created.summary.id
            loadedDocument = created
            draftText = created.content
            isDirty = false
            hasConflict = false
            errorMessage = nil
            return created
        } catch {
            recordError((error as? MarkdownVaultError)?.localizationKey ?? error.localizedDescription)
            return nil
        }
    }

    @discardableResult
    public func renameSelectedNote(to newTitle: String) -> MarkdownVaultDocument? {
        guard let current = loadedDocument else { return nil }
        return renameNote(id: current.summary.id, to: newTitle)
    }

    @discardableResult
    public func renameNote(id: String, to newTitle: String) -> MarkdownVaultDocument? {
        if id == selectedNoteID, isDirty {
            if hasConflict || !flushPendingSave() {
                return nil
            }
        }
        guard let summary = notes.first(where: { $0.id == id }),
              let entry = vaults.first(where: { $0.id == summary.vaultID }),
              let rootURL = acquireRootURL(for: entry)
        else {
            recordError(MarkdownVaultError.noteNotFound.localizationKey)
            return nil
        }
        do {
            let renamed = try service.renameNote(
                vault: entry,
                rootURL: rootURL,
                relativePath: summary.relativePath,
                newTitle: newTitle
            )
            if renamed.summary.id != id {
                notes.removeAll { $0.id == id }
                searchBodies.removeValue(forKey: id)
            }
            updateIndexEntry(with: renamed)
            if selectedNoteID == id || selectedNoteID == renamed.summary.id {
                selectedNoteID = renamed.summary.id
                loadedDocument = renamed
                draftText = renamed.content
                isDirty = false
                hasConflict = false
            }
            errorMessage = nil
            return renamed
        } catch {
            recordError((error as? MarkdownVaultError)?.localizationKey ?? error.localizedDescription)
            return nil
        }
    }

    @discardableResult
    public func deleteNote(
        id: String,
        trashItem: ItemTrasher? = nil
    ) -> Bool {
        guard let summary = notes.first(where: { $0.id == id }),
              let targetURL = fileURL(for: summary)
        else {
            recordError(MarkdownVaultError.noteNotFound.localizationKey)
            return false
        }
        let remover = trashItem ?? { url in
            try FileManager.default.trashItem(at: url, resultingItemURL: nil)
        }
        do {
            try remover(targetURL)
        } catch {
            recordError((error as? MarkdownVaultError)?.localizationKey ?? MarkdownVaultError.ioFailure(error.localizedDescription).localizationKey)
            return false
        }

        let previousFilteredIndex = filteredNotes.firstIndex(where: { $0.id == id })
        notes.removeAll { $0.id == id }
        searchBodies.removeValue(forKey: id)
        recomputeFilteredNotes()

        if selectedNoteID == id {
            cancelPendingSave()
            loadedDocument = nil
            selectedNoteID = nil
            draftText = ""
            isDirty = false
            hasConflict = false
            if !filteredNotes.isEmpty {
                let nextIndex = min(previousFilteredIndex ?? 0, filteredNotes.count - 1)
                selectNote(id: filteredNotes[nextIndex].id)
            }
        }
        errorMessage = nil
        return true
    }

    @discardableResult
    public func toggleTask(atLine lineIndex: Int) -> Bool {
        guard loadedDocument != nil,
              let updated = service.toggleTaskListItem(atLine: lineIndex, in: draftText)
        else {
            return false
        }
        updateDraft(updated)
        if !hasConflict {
            _ = flushPendingSave()
        }
        return true
    }

    public func backlinks(for target: MarkdownVaultNoteSummary) -> [MarkdownVaultNoteSummary] {
        notes.filter { candidate in
            candidate.id != target.id
                && candidate.wikilinks.contains { link in
                    noteMatchesTarget(target, needle: link.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())
                }
        }
    }

    public func fileURL(for note: MarkdownVaultNoteSummary) -> URL? {
        guard let entry = vaults.first(where: { $0.id == note.vaultID }),
              let rootURL = acquireRootURL(for: entry),
              let components = try? service.validateRelativeNotePath(note.relativePath),
              let canonicalRoot = try? service.validateVaultRoot(rootURL)
        else {
            return nil
        }
        let rootPath = canonicalRoot.path(percentEncoded: false)
        var currentFD = open(rootPath, O_RDONLY | O_DIRECTORY | O_CLOEXEC)
        guard currentFD >= 0 else { return nil }
        defer { close(currentFD) }

        for (index, part) in components.enumerated() {
            var info = stat()
            guard fstatat(currentFD, part, &info, AT_SYMLINK_NOFOLLOW) == 0 else { return nil }
            let type = info.st_mode & S_IFMT
            guard type != S_IFLNK else { return nil }
            if index < components.count - 1 {
                guard type == S_IFDIR else { return nil }
                let nextFD = openat(currentFD, part, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
                guard nextFD >= 0 else { return nil }
                close(currentFD)
                currentFD = nextFD
            } else {
                guard type == S_IFREG else { return nil }
            }
        }

        let candidatePath = (rootPath as NSString).appendingPathComponent(components.joined(separator: "/"))
        guard let resolved = realpath(candidatePath, nil) else { return nil }
        defer { free(resolved) }
        let canonicalFile = String(cString: resolved)
        let prefix = rootPath.hasSuffix("/") ? rootPath : "\(rootPath)/"
        guard canonicalFile.hasPrefix(prefix) else { return nil }
        return URL(fileURLWithPath: canonicalFile)
    }

    public func activeVaultRootURL(for vaultID: UUID) -> URL? {
        if let active = activeScopedAccess[vaultID] {
            return active.url
        }
        guard let entry = vaults.first(where: { $0.id == vaultID }) else { return nil }
        return acquireRootURL(for: entry)
    }

    public func selectAdjacent(in direction: NavigationDirection) {
        guard !filteredNotes.isEmpty else { return }
        guard let selectedNoteID, let index = filteredNotes.firstIndex(where: { $0.id == selectedNoteID }) else {
            selectNote(id: filteredNotes[0].id)
            return
        }
        let delta = (direction == .previous) ? -1 : 1
        let nextIndex = (index + delta + filteredNotes.count) % filteredNotes.count
        selectNote(id: filteredNotes[nextIndex].id)
    }

    private func noteMatchesTarget(_ note: MarkdownVaultNoteSummary, needle: String) -> Bool {
        guard !needle.isEmpty else { return false }
        let pathWithoutExt = note.relativePath.lowercased().hasSuffix(".md")
            ? String(note.relativePath.lowercased().dropLast(3))
            : note.relativePath.lowercased()
        return pathWithoutExt == needle
            || note.fileStem.lowercased() == needle
            || note.title.lowercased() == needle
    }

    @discardableResult
    public func openWikilink(_ target: String) -> Bool {
        let needle = target.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !needle.isEmpty else { return false }
        let currentVaultID = loadedDocument?.summary.vaultID

        if let match = notes.first(where: { $0.vaultID == currentVaultID && noteMatchesTarget($0, needle: needle) })
            ?? notes.first(where: { noteMatchesTarget($0, needle: needle) }) {
            selectNote(id: match.id)
            return selectedNoteID == match.id
        }
        recordError(MarkdownVaultError.noteNotFound.localizationKey)
        return false
    }

    private func recordError(_ localizationKey: String) {
        errorMessage = localizationKey
        errorRevision &+= 1
    }

    private func resolveTargetVault(for vaultID: UUID?) -> (entry: MarkdownVaultEntry, rootURL: URL)? {
        if let vaultID {
            guard let entry = vaults.first(where: { $0.id == vaultID }),
                  let rootURL = acquireRootURL(for: entry)
            else { return nil }
            return (entry, rootURL)
        }
        if let activeVaultID = loadedDocument?.summary.vaultID,
           let activeEntry = vaults.first(where: { $0.id == activeVaultID }),
           let rootURL = acquireRootURL(for: activeEntry) {
            return (activeEntry, rootURL)
        }
        for entry in vaults {
            if let rootURL = acquireRootURL(for: entry) {
                return (entry, rootURL)
            }
        }
        return nil
    }

    // MARK: - Lifecycle

    public func deactivate() {
        cancelRefresh()
        _ = flushPendingSave()
        cancelPendingSave()
        releaseAllAccess()
        notes = []
        filteredNotes = []
        searchBodies = [:]
        loadedDocument = nil
        selectedNoteID = nil
        draftText = ""
        isDirty = false
        hasConflict = false
    }

    public func hasActiveScopedAccess(for vaultID: UUID) -> Bool {
        activeScopedAccess[vaultID] != nil
    }

    private func acquireRootURL(for entry: MarkdownVaultEntry) -> URL? {
        if let active = activeScopedAccess[entry.id] {
            return active.url
        }
        guard let resolved = resolveVaultURL(entry) else { return nil }
        activeScopedAccess[entry.id] = (url: resolved.url, stop: resolved.stopAccessing)
        return resolved.url
    }

    private func releaseAccess(for vaultID: UUID) {
        if let active = activeScopedAccess.removeValue(forKey: vaultID) {
            active.stop?()
        }
    }

    private func releaseAllAccess() {
        let entries = activeScopedAccess
        activeScopedAccess.removeAll()
        for entry in entries.values {
            entry.stop?()
        }
    }

    private func persistConfiguration() {
        let configuration = Configuration(
            vaults: vaults,
            defaultSubfolder: defaultSubfolder,
            frontmatterTemplate: frontmatterTemplate
        )
        if let data = try? JSONEncoder().encode(configuration) {
            defaults.set(data, forKey: configKey)
        }
    }
}
