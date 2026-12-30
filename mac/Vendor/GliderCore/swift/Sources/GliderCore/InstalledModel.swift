import Foundation

/// What is known of the language model on this Mac: a note next to the file.
/// Models offered later have the name and often the size of the one before, so
/// the file itself does not tell. Without a note it is the first one.
public struct InstalledModel: Codable, Equatable, Sendable {
    public static let firstVersion = "1.0"
    /// The one that was installed before there were notes.
    public static let first = InstalledModel(
        version: firstVersion,
        url: "https://huggingface.co/KamilPyc/gemma-4-E2B-skyfall-coreai/resolve/"
            + "3b011f7cc4efee7ea2b7d17cc629ec04f8060104/gemma-4-E2B-glider_coreai_4k.litertlm",
        sha256: "205e18aeb786ebbc435af080a42545948f90e974969baae90482993c3fc57278", bytes: 3_193_123_456
    )
    static let noteName = "installed-model.json"

    /// As in "1.1", the tag of the model on Hugging Face.
    public var version: String
    public var url: String
    public var sha256: String
    public var bytes: Int64
    /// Each model weighs a yes differently. nil: `SECOND_OPINION_THRESHOLD`.
    public var secondOpinionThreshold: Double?

    public init(version: String, url: String, sha256: String, bytes: Int64, secondOpinionThreshold: Double? = nil) {
        self.version = version
        self.url = url
        self.sha256 = sha256
        self.bytes = bytes
        self.secondOpinionThreshold = secondOpinionThreshold
    }

    /// 1.10 comes after 1.9.
    public static func isNewer(_ version: String, than other: String) -> Bool {
        version.compare(other, options: .numeric) == .orderedDescending
    }

    public static func note(in modelsRoot: URL) -> URL { modelsRoot.appendingPathComponent(noteName) }

    public static func load(from modelsRoot: URL) -> InstalledModel? {
        (try? Data(contentsOf: note(in: modelsRoot))).flatMap { try? JSONDecoder().decode(Self.self, from: $0) }
    }

    /// The note, or the first model when its file is there without one.
    public static func onDisk(in modelsRoot: URL) -> InstalledModel? {
        let file = modelsRoot.appendingPathComponent(LITERT_MODEL_FILENAME).resolvingSymlinksInPath()
        // The file can be deleted in the Finder and leave its note: that one
        // would be downloaded again, and then the newer one after it.
        guard let size = (try? FileManager.default.attributesOfItem(atPath: file.path))?[.size] as? Int64
        else { return nil }
        if let noted = load(from: modelsRoot) { return noted }
        return size == first.bytes ? first : nil
    }

    public func save(in modelsRoot: URL) throws {
        try JSONEncoder().encode(self).write(to: Self.note(in: modelsRoot), options: .atomic)
    }
}
