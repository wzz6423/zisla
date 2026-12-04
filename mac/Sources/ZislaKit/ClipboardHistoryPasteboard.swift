import AppKit

public enum ClipboardHistoryPasteboard {
    static let sourceAppType = NSPasteboard.PasteboardType("org.nspasteboard.source")
    static let sourceAppMarkerType = NSPasteboard.PasteboardType("dev.wzz.zisla.clipboard-source-app")

    public static func readContent(from pasteboard: NSPasteboard = .general) -> ClipboardHistoryContent? {
        guard Set(pasteboard.types ?? []).isDisjoint(with: ignoredTypes) else { return nil }
        if let fileURL = FileShelfPasteboard.readFileURLs(from: pasteboard).first,
           let content = try? ClipboardHistoryContent.file(at: fileURL) {
            return content
        }
        if let pngData = pasteboard.data(forType: .png), !pngData.isEmpty {
            return .image(pngData)
        }
        if let tiffData = pasteboard.data(forType: .tiff),
           let pngData = pngData(fromTIFF: tiffData) {
            return .image(pngData)
        }
        if let value = pasteboard.string(forType: .string) {
            let content = ClipboardHistoryContent.text(value)
            return content.isStorable ? content : nil
        }
        return nil
    }

    static func readSourceApp(from pasteboard: NSPasteboard) -> ClipboardSourceApp? {
        guard let fields = pasteboard.propertyList(forType: sourceAppMarkerType) as? [String: String],
              let bundleIdentifier = fields["bundleIdentifier"], !bundleIdentifier.isEmpty,
              let name = fields["name"], !name.isEmpty else { return nil }
        return ClipboardSourceApp(bundleIdentifier: bundleIdentifier, name: name)
    }

    @discardableResult
    public static func write(
        _ item: ClipboardHistoryItem,
        to pasteboard: NSPasteboard = .general
    ) -> Bool {
        guard write(item.content, to: pasteboard) else { return false }
        // An empty marker distinguishes historical unknown sources from a new copy in the foreground app.
        let fields = item.sourceApp.map { ["bundleIdentifier": $0.bundleIdentifier, "name": $0.name] } ?? [:]
        return pasteboard.setPropertyList(fields, forType: sourceAppMarkerType)
    }

    @discardableResult
    public static func write(
        _ content: ClipboardHistoryContent,
        to pasteboard: NSPasteboard = .general,
        onlyIfChangeCount expectedChangeCount: Int? = nil
    ) -> Bool {
        write(content, to: pasteboard, expectedChangeCount: expectedChangeCount, temporary: false)?.succeeded == true
    }

    struct WriteResult {
        let changeCount: Int
        let succeeded: Bool
    }

    struct Snapshot {
        let changeCount: Int
        let items: [NSPasteboardItem]

        func restore(to pasteboard: NSPasteboard, replacing expectedChangeCount: Int) -> WriteResult? {
            guard pasteboard.changeCount == expectedChangeCount else { return nil }
            let version = pasteboard.prepareForNewContents(with: .currentHostOnly)
            let restored = pasteboard.changeCount == version && (items.isEmpty || pasteboard.writeObjects(items))
            return WriteResult(changeCount: version, succeeded: restored)
        }
    }

    static func snapshot(for pasteboard: NSPasteboard) -> Snapshot? {
        let changeCount = pasteboard.changeCount
        guard let sourceItems = pasteboard.pasteboardItems,
              sourceItems.allSatisfy({ !$0.types.isEmpty && Set($0.types).isDisjoint(with: ignoredTypes) }) else { return nil }
        var items: [NSPasteboardItem] = []
        for item in sourceItems {
            // AppKit binds original items to their owner; copy all representations before taking ownership.
            let copy = NSPasteboardItem()
            for type in item.types {
                guard let data = item.data(forType: type), copy.setData(data, forType: type) else { return nil }
            }
            items.append(copy)
        }
        guard pasteboard.changeCount == changeCount else { return nil }
        return Snapshot(changeCount: changeCount, items: items)
    }

    static func stage(
        _ content: ClipboardHistoryContent,
        to pasteboard: NSPasteboard,
        replacing changeCount: Int
    ) -> WriteResult? {
        write(content, to: pasteboard, expectedChangeCount: changeCount, temporary: true)
    }

    private static func write(
        _ content: ClipboardHistoryContent,
        to pasteboard: NSPasteboard,
        expectedChangeCount: Int?,
        temporary: Bool
    ) -> WriteResult? {
        func commit(_ populate: () -> Bool) -> WriteResult? {
            if let expectedChangeCount, pasteboard.changeCount != expectedChangeCount { return nil }
            let changeCount = temporary ? pasteboard.prepareForNewContents(with: .currentHostOnly) : pasteboard.clearContents()
            let succeeded = pasteboard.changeCount == changeCount && populate()
                && (!temporary || (pasteboard.changeCount == changeCount && pasteboard.setData(Data(), forType: transientType)))
            return WriteResult(changeCount: changeCount, succeeded: succeeded)
        }

        switch content {
        case .text(let value):
            return commit { pasteboard.setString(value, forType: .string) }
        case .image(let data):
            return commit { pasteboard.setData(data, forType: .png) }
        case .file(let reference):
            var stale = false
            let resolved = try? URL(
                resolvingBookmarkData: reference.bookmark,
                options: [.withSecurityScope, .withoutUI],
                relativeTo: nil,
                bookmarkDataIsStale: &stale
            )
            let url = (resolved ?? reference.url).standardizedFileURL
            guard url.isFileURL, FileManager.default.fileExists(atPath: url.path) else { return nil }
            let accessing = url.startAccessingSecurityScopedResource()
            defer { if accessing { url.stopAccessingSecurityScopedResource() } }
            return commit { pasteboard.writeObjects([url as NSURL]) }
        }
    }

    private static func pngData(fromTIFF data: Data) -> Data? {
        guard let image = NSBitmapImageRep(data: data) else { return nil }
        return image.representation(using: .png, properties: [:])
    }

    private static let transientType = NSPasteboard.PasteboardType("org.nspasteboard.TransientType")
    private static let ignoredTypes: Set<NSPasteboard.PasteboardType> = [
        transientType,
        NSPasteboard.PasteboardType("org.nspasteboard.ConcealedType"),
        NSPasteboard.PasteboardType("org.nspasteboard.AutoGeneratedType"),
    ]
}
