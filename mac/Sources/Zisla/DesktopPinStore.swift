import Foundation
import ZislaKit

enum DesktopPinSource: Codable, Equatable {
    case shelf(UUID)
    case clipboard(UUID, ClipboardHistoryContent)
    case quickNote(String)
    case agenda(CalendarItemReference)

    func refersToSameItem(as other: Self) -> Bool {
        switch (self, other) {
        case (.clipboard(let id, _), .clipboard(let otherID, _)):
            id == otherID
        case (.agenda(let reference), .agenda(let otherReference)):
            reference.refersToSameItem(as: otherReference)
        default:
            self == other
        }
    }
}

struct DesktopPin: Codable, Equatable, Identifiable {
    let id: UUID
    var source: DesktopPinSource
    var isAlwaysOnTop: Bool

    init(id: UUID, source: DesktopPinSource) {
        self.id = id
        self.source = source
        isAlwaysOnTop = false
    }

    private enum CodingKeys: String, CodingKey {
        case id, source, isAlwaysOnTop
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        source = try container.decode(DesktopPinSource.self, forKey: .source)
        isAlwaysOnTop = try container.decodeIfPresent(Bool.self, forKey: .isAlwaysOnTop) ?? false
    }
}

@MainActor
final class DesktopPinStore {
    private let directory: URL
    private(set) var pins: [DesktopPin] = []
    private var isLoaded = false

    init(directory: URL = AppPaths.applicationSupport.appendingPathComponent("desktop-pins", isDirectory: true)) {
        self.directory = directory
    }

    func load() throws {
        guard !isLoaded else { return }
        let files: [URL]
        do {
            files = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
        } catch let error as NSError where error.domain == NSCocoaErrorDomain && error.code == CocoaError.fileReadNoSuchFile.rawValue {
            isLoaded = true
            return
        }
        var loaded: [DesktopPin] = []
        var readError: (any Error)?
        for file in files where file.pathExtension == "json" {
            guard let id = UUID(uuidString: file.deletingPathExtension().lastPathComponent) else { continue }
            do {
                let pin = try JSONDecoder().decode(DesktopPin.self, from: Data(contentsOf: file))
                guard pin.id == id else { throw CocoaError(.fileReadCorruptFile) }
                loaded.append(pin)
            } catch {
                readError = error
            }
        }
        pins = loaded.sorted { $0.id.uuidString < $1.id.uuidString }
        isLoaded = true
        if let readError { throw readError }
    }

    @discardableResult
    func pin(_ source: DesktopPinSource) throws -> DesktopPin {
        try load()
        if let existing = pins.first(where: { $0.source.refersToSameItem(as: source) }) { return existing }
        let pin = DesktopPin(id: UUID(), source: source)
        try write(pin)
        pins.append(pin)
        return pin
    }

    func update(_ pin: DesktopPin) throws {
        guard let index = pins.firstIndex(where: { $0.id == pin.id }) else { throw CocoaError(.fileNoSuchFile) }
        try write(pin)
        pins[index] = pin
    }

    func saveClipboardEdit(_ text: String, for pin: DesktopPin, history: ClipboardHistoryStore) throws {
        guard case .clipboard(let sourceID, .text(let previousText)) = pin.source, text != previousText else { return }
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw FileShelfTextEditError.empty }
        var edited = pin
        edited.source = .clipboard(sourceID, .text(text))
        try update(edited)
        history.recordEditedText(text)
    }

    func remove(_ id: UUID) throws {
        try FileManager.default.removeItem(at: url(for: id))
        pins.removeAll { $0.id == id }
    }

    private func write(_ pin: DesktopPin) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        try JSONEncoder().encode(pin).write(to: url(for: pin.id), options: .atomic)
    }

    private func url(for id: UUID) -> URL {
        directory.appendingPathComponent(id.uuidString).appendingPathExtension("json")
    }
}
