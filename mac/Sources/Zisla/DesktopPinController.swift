import AppKit
import Combine
import CoreGraphics
import ZislaCore
import ZislaKit

enum DesktopPinFocus: Equatable {
    case application
    case desktop
    case pin(UUID)

    var isOnDesktop: Bool { self != .application }

    func emphasizes(_ id: UUID) -> Bool {
        self == .desktop || self == .pin(id)
    }

    func followingActivation(of bundleIdentifier: String?) -> Self {
        // Finder activation can follow the mouse event that just revealed the desktop.
        if self == .desktop, bundleIdentifier == "com.apple.finder" || bundleIdentifier == "com.apple.WindowManager" {
            return self
        }
        return .application
    }

    static func outsideClick(windowNumber: Int, level: Int?) -> Self {
        if windowNumber == 0 { return .desktop }
        if let level, level <= Int(CGWindowLevelForKey(.desktopIconWindow)) + 1 { return .desktop }
        return .application
    }
}

@MainActor
final class DesktopPinController {
    struct EnabledSources: Equatable {
        let shelf: Bool
        let clipboard: Bool
        let quickNotes: Bool
        let agenda: Bool

        init(_ settings: FeatureSettings) {
            shelf = settings.desktopPinsEnabled && (settings.fileShelfEnabled || settings.contextNotesEnabled)
            clipboard = settings.desktopPinsEnabled && settings.clipboardHistoryEnabled
            quickNotes = settings.desktopPinsEnabled && settings.quickNotesEnabled
            agenda = settings.desktopPinsEnabled && settings.calendarEnabled
        }

        func contains(_ source: DesktopPinSource) -> Bool {
            switch source {
            case .shelf: shelf
            case .clipboard: clipboard
            case .quickNote: quickNotes
            case .agenda: agenda
            }
        }
    }

    private unowned let model: AppModel
    private let store = DesktopPinStore()
    private let imageCache = ClipboardImagePreviewCache(maximumPixelSize: 1536)
    private var enabledSources: EnabledSources?
    private var windows: [UUID: DesktopPinWindow] = [:]
    private var observations = Set<AnyCancellable>()
    private var focusMonitors: [Any] = []
    private var focus: DesktopPinFocus = .application {
        didSet {
            guard oldValue != focus else { return }
            windows.values.forEach { $0.setFocus(focus) }
        }
    }
    private var isScreenLocked = false

    init(model: AppModel) {
        self.model = model
        model.shelf.$items.dropFirst().sink { [weak self] items in
            self?.refreshShelf(items)
        }.store(in: &observations)
        model.quickNotes.$notes.dropFirst().removeDuplicates().sink { [weak self] notes in
            self?.refreshNotes(notes)
        }.store(in: &observations)
        model.calendar.$events.dropFirst().sink { [weak self] _ in
            Task { @MainActor [weak self] in self?.refreshAgenda() }
        }.store(in: &observations)
        model.calendar.$authorizationStatus.combineLatest(model.calendar.$reminderAuthorizationStatus)
            .removeDuplicates(by: ==).dropFirst().sink { [weak self] _ in
                Task { @MainActor [weak self] in self?.refreshAgenda() }
            }.store(in: &observations)
        NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didDeactivateApplicationNotification)
            .filter { ($0.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.bundleIdentifier == "com.apple.Notes" }
            .sink { [weak self] _ in
                Task { @MainActor [weak self] in await self?.refreshNoteList() }
            }.store(in: &observations)
        NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didActivateApplicationNotification)
            .receive(on: RunLoop.main)
            .sink { [weak self] notification in
                guard let self, !focusMonitors.isEmpty else { return }
                let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
                focus = focus.followingActivation(of: app?.bundleIdentifier)
            }.store(in: &observations)
        NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.activeSpaceDidChangeNotification)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.focus = .application }
            .store(in: &observations)
        NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification).sink { [weak self] _ in
            self?.windows.values.forEach { $0.fitOnScreen() }
            self?.reconcileWindows()
        }.store(in: &observations)
    }

    func configure(_ settings: FeatureSettings) {
        let sources = EnabledSources(settings)
        guard sources != enabledSources else { return }
        enabledSources = sources
        if settings.desktopPinsEnabled {
            do { try store.load() }
            catch { model.transientMessage = error.localizedDescription }
        }
        reconcileWindows()
        Task { [weak self] in await self?.refreshNoteList() }
    }

    func setScreenLocked(_ locked: Bool) {
        guard isScreenLocked != locked else { return }
        isScreenLocked = locked
        if locked {
            windows.values.forEach { $0.hide() }
            synchronizeFocusMonitoring()
        } else {
            reconcileWindows()
            Task { [weak self] in await self?.refreshNoteList() }
        }
    }

    func stop() {
        windows.values.forEach { $0.close() }
        windows.removeAll()
        synchronizeFocusMonitoring()
    }

    func pin(_ source: DesktopPinSource) {
        guard enabledSources?.contains(source) == true else { return }
        do {
            let pin = try store.pin(source)
            show(pin)
            synchronizeFocusMonitoring()
        } catch {
            model.transientMessage = error.localizedDescription
        }
    }

    private func reconcileWindows() {
        for pin in store.pins {
            if enabledSources?.contains(pin.source) == true {
                show(pin)
            } else {
                windows[pin.id]?.hide()
            }
        }
        synchronizeFocusMonitoring()
    }

    private func show(_ pin: DesktopPin) {
        guard !isScreenLocked, windows[pin.id]?.isVisible != true,
              let window = windows[pin.id] ?? makeWindow(for: pin) else { return }
        windows[pin.id] = window
        window.setFocus(focus)
        window.setAlwaysOnTop(pin.isAlwaysOnTop)
        switch pin.source {
        case .shelf(let id):
            window.preview = shelfPreview(model.shelf.items.first { $0.id == id })
        case .clipboard(_, let content):
            window.preview = clipboardPreview(content, pinID: pin.id)
        case .quickNote(let id):
            updateNote(window, summary: model.quickNotes.notes.first { $0.id == id })
        case .agenda(let reference):
            refreshAgendaPin(pin.id, window: window, reference: reference)
        }
        window.show()
    }

    private func makeWindow(for pin: DesktopPin) -> DesktopPinWindow? {
        guard let screen = WindowPlacement.screenUnderMouse() else { return nil }
        let frame = DesktopPinWindow.initialFrame(in: screen.visibleFrame, occupied: windows.values.map(\.frame))
        let (title, symbol) = switch pin.source {
        case .shelf: ("中转站", "tray.full")
        case .clipboard: ("剪贴板历史", "clipboard")
        case .quickNote: ("随记", "note.text")
        case .agenda: ("日历日程", "calendar")
        }
        let id = pin.id
        return DesktopPinWindow(
            id: id, sourceTitle: title, sourceSymbol: symbol, languageStore: model.languageStore,
            initialFrame: frame,
            focus: { [weak self] in self?.focus = .pin(id) },
            edit: { [weak self] in self?.edit(id) },
            save: { [weak self] in self?.saveText(id) },
            toggleAlwaysOnTop: { [weak self] in self?.toggleAlwaysOnTop(id) },
            unpin: { [weak self] in self?.unpin(id) },
            resolveDragFileURL: resolveDragFileURL(for: pin.source)
        )
    }

    private func toggleAlwaysOnTop(_ id: UUID) {
        guard let window = windows[id], var pin = store.pins.first(where: { $0.id == id }) else { return }
        pin.isAlwaysOnTop.toggle()
        do {
            try store.update(pin)
            window.errorMessage = nil
            window.setAlwaysOnTop(pin.isAlwaysOnTop)
        } catch {
            window.errorMessage = error.localizedDescription
        }
    }

    private func unpin(_ id: UUID) {
        do {
            try store.remove(id)
            windows.removeValue(forKey: id)?.close()
            DesktopPinWindow.removeSavedFrame(for: id)
            if focus == .pin(id) { focus = .application }
            synchronizeFocusMonitoring()
        } catch {
            windows[id]?.errorMessage = error.localizedDescription
        }
    }

    private func synchronizeFocusMonitoring() {
        guard windows.values.contains(where: \.isVisible) else {
            focusMonitors.forEach(NSEvent.removeMonitor)
            focusMonitors.removeAll()
            focus = .application
            return
        }
        guard focusMonitors.isEmpty else { return }
        let events: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown]
        if let global = NSEvent.addGlobalMonitorForEvents(matching: events, handler: { [weak self] event in
            MainActor.assumeIsolated {
                let point = event.cgEvent.map {
                    WindowPreviewLayout.quartzPoint(for: $0.location, mainScreenTop: NSScreen.screens.first?.frame.maxY ?? 0)
                } ?? NSEvent.mouseLocation
                self?.updateFocus(at: point)
            }
        }) { focusMonitors.append(global) }
        if let local = NSEvent.addLocalMonitorForEvents(matching: events, handler: { [weak self] event in
            if !(event.window is DesktopPinPanel) { self?.focus = .application }
            return event
        }) { focusMonitors.append(local) }
    }

    private func updateFocus(at point: CGPoint) {
        guard !focusMonitors.isEmpty else { return }
        let number = NSWindow.windowNumber(at: point, belowWindowWithWindowNumber: 0)
        let id = number == 0 ? nil : CGWindowID(exactly: number)
        let description = id.flatMap { id in
            CGWindowListCopyWindowInfo(.optionIncludingWindow, id) as? [[String: Any]]
        }
        focus = .outsideClick(windowNumber: number, level: description?.first?[kCGWindowLayer as String] as? Int)
    }

    private func edit(_ id: UUID) {
        guard let window = windows[id], window.preview.canEdit,
              store.pins.contains(where: { $0.id == id }) else { return }

        switch window.preview {
        case .text(let text, _):
            window.beginTextEdit(text)
        case .note(let note, _):
            (NSApp.delegate as? AppDelegate)?.openQuickNotesEditor(pinnedNoteID: note.id)
        case .agenda(let item):
            if let updated = CalendarItemEditor.presentEdit(calendar: model.calendar, item: item) {
                window.previewTask?.cancel()
                updateAgendaPin(id, with: updated)
            }
        case .loading, .unavailable, .file, .image: break
        }
    }

    private func saveText(_ id: UUID) {
        guard let window = windows[id], let text = window.draft, let original = window.originalText,
              let pin = store.pins.first(where: { $0.id == id }) else { return }
        do {
            switch pin.source {
            case .shelf(let shelfID):
                let item = try model.shelf.updateText(id: shelfID, text: text, expectedText: original)
                if item.noteLocation != nil { model.onContextNoteSaved?(item) }
                window.preview = shelfPreview(item)
            case .clipboard(_, .text):
                try store.saveClipboardEdit(text, for: pin, history: model.clipboardHistory)
                window.preview = .text(text, editable: true)
            default:
                return
            }
            window.endTextEdit()
        } catch {
            window.errorMessage = error.localizedDescription
        }
    }

    private func updateAgendaPin(_ id: UUID, with item: CalendarEventSnapshot) {
        guard let window = windows[id], let reference = CalendarItemReference(item),
              var pin = store.pins.first(where: { $0.id == id }) else { return }
        window.preview = .agenda(item)
        let source = DesktopPinSource.agenda(reference)
        guard pin.source != source else { return }
        pin.source = source
        do { try store.update(pin) }
        catch { window.errorMessage = error.localizedDescription }
    }

    private func refreshShelf(_ items: [FileShelfItem]) {
        for pin in store.pins {
            guard case .shelf(let id) = pin.source, let window = windows[pin.id], window.isVisible else { continue }
            window.preview = shelfPreview(items.first { $0.id == id })
        }
    }

    private func shelfPreview(_ item: FileShelfItem?) -> DesktopPinPreview {
        guard let item else { return .unavailable }
        if let text = item.text { return .text(text, editable: item.isManaged) }
        if item.screenshotMetadata != nil {
            let image = imageCache.image(for: item.id, data: try? model.shelf.screenshotData(id: item.id))
            return .image(item.displayName, image: image)
        }
        let url = model.shelf.beginAccessing(item)
        defer { model.shelf.endAccessing(url) }
        if let image = imageCache.image(for: item.id, fileURL: url) {
            return .image(item.displayName, image: image)
        }
        return .file(item.displayName, image: FileIconCache.shared.icon(for: url.path))
    }

    private func clipboardPreview(_ content: ClipboardHistoryContent, pinID: UUID) -> DesktopPinPreview {
        switch content {
        case .text(let text): return .text(text, editable: true)
        case .image(let data): return .image(nil, image: imageCache.image(for: pinID, data: data))
        case .file(let file):
            let url = Self.resolveFileURL(file.url, bookmark: file.bookmark)
            let accessing = url.startAccessingSecurityScopedResource()
            defer { if accessing { url.stopAccessingSecurityScopedResource() } }
            if let image = imageCache.image(for: pinID, fileURL: url) {
                return .image(file.displayName, image: image)
            }
            return .file(file.displayName, image: FileIconCache.shared.icon(for: url.path))
        }
    }

    private func resolveDragFileURL(for source: DesktopPinSource) -> (() -> URL?)? {
        switch source {
        case .shelf(let id):
            { [weak self] in
                guard let shelf = self?.model.shelf,
                      let item = shelf.items.first(where: { $0.id == id }), item.text == nil else { return nil }
                if item.screenshotMetadata != nil { return try? shelf.screenshotFileURL(id: id) }
                return Self.resolveFileURL(item.url, bookmark: item.bookmarkData)
            }
        case .clipboard(_, .file(let file)):
            { Self.resolveFileURL(file.url, bookmark: file.bookmark) }
        default: nil
        }
    }

    private static func resolveFileURL(_ fallback: URL, bookmark: Data) -> URL {
        var stale = false
        return (try? URL(resolvingBookmarkData: bookmark, options: [.withSecurityScope, .withoutUI],
                         relativeTo: nil, bookmarkDataIsStale: &stale)) ?? fallback
    }

    private func refreshNoteList() async {
        guard store.pins.contains(where: { pin in
            guard case .quickNote = pin.source else { return false }
            return windows[pin.id]?.isVisible == true
        }) else { return }
        await model.quickNotes.refresh()
        refreshNotes(model.quickNotes.errorMessage == nil ? model.quickNotes.notes : [])
    }

    private func refreshNotes(_ summaries: [NotesAppBridge.NoteSummary]) {
        for pin in store.pins {
            guard case .quickNote(let id) = pin.source, let window = windows[pin.id], window.isVisible else { continue }
            updateNote(window, summary: summaries.first { $0.id == id })
        }
    }

    private func updateNote(_ window: DesktopPinWindow, summary: NotesAppBridge.NoteSummary?) {
        if case .note(let current, let text) = window.preview, current == summary, text != nil { return }
        window.previewTask?.cancel()
        guard let summary else {
            window.preview = .unavailable
            return
        }
        window.preview = .note(summary, text: nil)
        guard !summary.isPasswordProtected else { return }
        window.previewTask = Task { [notes = model.quickNotes, weak window] in
            let text = await notes.previewText(for: summary.id)
            guard !Task.isCancelled else { return }
            window?.preview = .note(summary, text: text)
        }
    }

    private func refreshAgenda() {
        for pin in store.pins {
            guard case .agenda(let reference) = pin.source, let window = windows[pin.id], window.isVisible else { continue }
            refreshAgendaPin(pin.id, window: window, reference: reference)
        }
    }

    private func refreshAgendaPin(_ id: UUID, window: DesktopPinWindow, reference: CalendarItemReference) {
        window.previewTask?.cancel()
        window.previewTask = Task { [calendar = model.calendar, weak self, weak window] in
            let item = await calendar.item(for: reference)
            guard !Task.isCancelled, let window else { return }
            if let item { self?.updateAgendaPin(id, with: item) }
            else { window.preview = .unavailable }
        }
    }
}
