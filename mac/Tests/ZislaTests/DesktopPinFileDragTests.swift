import AppKit
import Testing

@testable import Zisla
@testable import ZislaKit

@MainActor
struct DesktopPinFileDragTests {
    @Test
    func filePreviewOffersCopyableURLsAndChecksTheSourceAtDragTime() async throws {
        _ = NSApplication.shared
        let id = UUID()
        let suite = "DesktopPinFileDragTests.\(id)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(suite, isDirectory: true)
        let folder = directory.appendingPathComponent("Folder", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appendingPathComponent("Original.txt")
        let bytes = Data("Original data".utf8)
        try bytes.write(to: file)

        var sourceURL = file
        var resolutions = 0
        let pin = DesktopPinWindow(
            id: id, sourceTitle: "中转站", sourceSymbol: "tray.full",
            languageStore: AppLanguageStore(defaults: defaults),
            initialFrame: CGRect(origin: CGPoint(x: 100, y: 100), size: DesktopPinWindow.size),
            focus: {}, edit: {}, save: {}, toggleAlwaysOnTop: {}, unpin: {},
            resolveDragFileURL: { resolutions += 1; return sourceURL }
        )
        defer {
            pin.close()
            DesktopPinWindow.removeSavedFrame(for: id)
            defaults.removePersistentDomain(forName: suite)
        }
        pin.setFocus(.pin(id))
        pin.preview = .file(file.lastPathComponent, image: NSWorkspace.shared.icon(forFile: file.path))
        let host = try #require(pin.panel.contentView)
        for _ in 0..<3 {
            host.layoutSubtreeIfNeeded()
            await withCheckedContinuation { continuation in DispatchQueue.main.async { continuation.resume() } }
        }
        let source = try #require(dragSource(in: host))
        #expect(resolutions == 0)
        #expect(source.image == nil && !source.bounds.isEmpty)
        #expect(source.sourceOperationMask(for: .outsideApplication) == .copy)
        let center = source.convert(CGPoint(x: source.bounds.midX, y: source.bounds.midY), to: nil)
        #expect(host.hitTest(center) === source)

        let pasteboard = NSPasteboard(name: .init(suite))
        defer { pasteboard.releaseGlobally() }
        for url in [file, folder] {
            sourceURL = url
            let items = source.draggingItems()
            #expect(items.count == 1)
            pasteboard.clearContents()
            #expect(pasteboard.writeObjects(items.compactMap { $0.item as? NSPasteboardWriting }))
            #expect(FileShelfPasteboard.readFileURLs(from: pasteboard) == [url.standardizedFileURL])
            source.draggingSession(NSDraggingSession(), endedAt: .zero, operation: .copy)
        }
        sourceURL = directory.appendingPathComponent("Missing.txt")
        #expect(source.draggingItems().isEmpty)
        #expect(resolutions == 3)
        #expect(try Data(contentsOf: file) == bytes)
        #expect(pin.frame.size == DesktopPinWindow.size)
        #expect(!pin.panel.isVisible)
    }

    private func dragSource(in view: NSView) -> FileShelfDraggingView? {
        if let source = view as? FileShelfDraggingView { return source }
        return view.subviews.lazy.compactMap { dragSource(in: $0) }.first
    }
}
