import Combine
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
    @Published public var selectedNoteID: String?
    @Published public private(set) var loadedDocument: MarkdownVaultDocument?
    @Published public var draftText = ""
    @Published public var searchQuery = ""
    @Published public private(set) var isDirty = false
    @Published public private(set) var isSaving = false
    @Published public private(set) var isScanning = false
    @Published public private(set) var hasConflict = false
    @Published public private(set) var errorMessage: String?

    public let service: MarkdownVaultService
    private let defaults: UserDefaults
    private let configKey: String
    private let resolveVaultURL: VaultResolver
    private let saveDebounceDuration: Duration
    private var searchBodies: [String: String] = [:]
    private var activeScopedAccess: [UUID: (url: URL, stop: (() -> Void)?)] = [:]
    private var pendingSaveTask: Task<Void, Never>?

    public var filteredNotes: [MarkdownVaultNoteSummary] {
        service.search(query: searchQuery, notes: notes, searchBodies: searchBodies)
    }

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
        resolveVaultURL: VaultResolver? = nil
    ) {
        self.defaults = defaults
        self.configKey = configKey
        self.service = service
        self.saveDebounceDuration = saveDebounceDuration
        self.resolveVaultURL = resolveVaultURL ?? Self.defaultResolveVaultURL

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

    public static func defaultResolveVaultURL(_ entry: MarkdownVaultEntry) -> (url: URL, stopAccessing: (() -> Void)?)? {
        if let bookmarkData = entry.bookmarkData {
            var isStale = false
            guard let resolved = try? URL(
                resolvingBookmarkData: bookmarkData,
                options: [.withSecurityScope],
                relativeTo: nil,
                bookmarkDataIsStale: &isStale
            ) else {
                return nil
            }
            guard resolved.startAccessingSecurityScopedResource() else {
                return nil
            }
            return (resolved, { resolved.stopAccessingSecurityScopedResource() })
        }
        let fallback = URL(fileURLWithPath: entry.path, isDirectory: true)
        return (fallback, nil)
    }

    // MARK: - Vault Management

    @discardableResult
    public func addVault(
        url: URL,
        bookmarkData: Data? = nil,
        displayName: String? = nil
    ) throws -> MarkdownVaultEntry {
        let canonical = try service.validateVaultRoot(url)
        let canonicalPath = canonical.path(percentEncoded: false)
        if let existing = vaults.first(where: { $0.path == canonicalPath }) {
            return existing
        }
        let name = displayName?.trimmingCharacters(in: .whitespacesAndNewlines)
        let entry = MarkdownVaultEntry(
            displayName: (name?.isEmpty == false) ? name! : canonical.lastPathComponent,
            path: canonicalPath,
            bookmarkData: bookmarkData,
            isObsidianVault: service.detectObsidianVault(at: canonical)
        )
        vaults.append(entry)
        persistConfiguration()
        refreshAll()
        return entry
    }

    public func removeVault(id: UUID) {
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
        persistConfiguration()
        if selectedNoteID == nil, let first = notes.first {
            selectNote(id: first.id)
        }
    }

    // MARK: - Scanning & Selection

    public func refreshAll() {
        isScanning = true
        defer { isScanning = false }
        errorMessage = nil

        var scannedNotes: [MarkdownVaultNoteSummary] = []
        var updatedBodies: [String: String] = [:]
        var updatedVaults = vaults

        for index in updatedVaults.indices {
            let entry = updatedVaults[index]
            guard let rootURL = acquireRootURL(for: entry) else {
                errorMessage = MarkdownVaultError.invalidVaultRoot.localizationKey
                continue
            }
            updatedVaults[index].isObsidianVault = service.detectObsidianVault(at: rootURL)
            do {
                let items = try service.scanVault(updatedVaults[index], rootURL: rootURL)
                for item in items {
                    scannedNotes.append(item.summary)
                    updatedBodies[item.summary.id] = item.searchBody
                }
            } catch {
                errorMessage = (error as? MarkdownVaultError)?.localizationKey ?? error.localizedDescription
            }
        }

        scannedNotes.sort { lhs, rhs in
            if lhs.modifiedAt != rhs.modifiedAt { return lhs.modifiedAt > rhs.modifiedAt }
            return lhs.relativePath.localizedStandardCompare(rhs.relativePath) == .orderedAscending
        }

        if updatedVaults != vaults {
            vaults = updatedVaults
            persistConfiguration()
        }
        notes = scannedNotes
        searchBodies = updatedBodies

        if let currentID = selectedNoteID, notes.contains(where: { $0.id == currentID }) {
            return
        }
        if let first = notes.first {
            selectNote(id: first.id)
        } else {
            selectedNoteID = nil
            loadedDocument = nil
            draftText = ""
            isDirty = false
            hasConflict = false
        }
    }

    public func selectNote(id: String) {
        if id != selectedNoteID, isDirty, !hasConflict {
            flushPendingSave()
        }
        cancelPendingSave()
        guard let summary = notes.first(where: { $0.id == id }),
              let entry = vaults.first(where: { $0.id == summary.vaultID }),
              let rootURL = acquireRootURL(for: entry)
        else {
            errorMessage = MarkdownVaultError.noteNotFound.localizationKey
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
            errorMessage = (error as? MarkdownVaultError)?.localizationKey ?? error.localizedDescription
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
            errorMessage = MarkdownVaultError.conflict(current: document.version).localizationKey
            return false
        } catch {
            errorMessage = (error as? MarkdownVaultError)?.localizationKey ?? error.localizedDescription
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
    }

    // MARK: - Create & Wikilinks

    @discardableResult
    public func createNote(title: String, in vaultID: UUID? = nil) -> MarkdownVaultDocument? {
        guard let entry = vaultID.flatMap({ id in vaults.first(where: { $0.id == id }) }) ?? vaults.first,
              let rootURL = acquireRootURL(for: entry)
        else {
            errorMessage = MarkdownVaultError.invalidVaultRoot.localizationKey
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
            selectedNoteID = created.summary.id
            loadedDocument = created
            draftText = created.content
            isDirty = false
            hasConflict = false
            errorMessage = nil
            return created
        } catch {
            errorMessage = (error as? MarkdownVaultError)?.localizationKey ?? error.localizedDescription
            return nil
        }
    }

    @discardableResult
    public func openWikilink(_ target: String) -> Bool {
        let needle = target.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !needle.isEmpty else { return false }
        let currentVaultID = loadedDocument?.summary.vaultID

        func matches(_ note: MarkdownVaultNoteSummary) -> Bool {
            let pathWithoutExt = note.relativePath.lowercased().hasSuffix(".md")
                ? String(note.relativePath.lowercased().dropLast(3))
                : note.relativePath.lowercased()
            return pathWithoutExt == needle
                || note.fileStem.lowercased() == needle
                || note.title.lowercased() == needle
        }

        if let match = notes.first(where: { $0.vaultID == currentVaultID && matches($0) })
            ?? notes.first(where: matches) {
            selectNote(id: match.id)
            return true
        }
        errorMessage = MarkdownVaultError.noteNotFound.localizationKey
        return false
    }

    // MARK: - Lifecycle

    public func deactivate() {
        _ = flushPendingSave()
        cancelPendingSave()
        releaseAllAccess()
        notes = []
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
