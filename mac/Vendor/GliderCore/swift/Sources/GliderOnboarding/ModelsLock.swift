import Foundation
import GliderCore
import GliderL10n

// ---------------------------------------------------------------------------
// models.lock — the committed download manifest: every artifact Glider
// can fetch, with its URL, SHA-256, byte count,
// destination and license. The bundle carries a copy (Contents/Resources);
// development falls back to <repo>/config/models.lock.
//
// Format: section headers (`[model]`, `[voice]`, optional `[tts]`) followed by `key: value`
// lines. Unknown keys are ignored; every listed key must be present.
// ---------------------------------------------------------------------------

public struct ModelArtifact: Equatable, Identifiable, Sendable {
    public var id: String
    /// "model", "voice" or "tts" — the section it came from.
    public var group: String
    /// Display name (the Hugging Face repo name).
    public var name: String
    /// Destination relative to the model root.
    public var dest: String
    /// tar-bz2 archive to extract into `dest`, when the artifact ships as
    /// an archive rather than a single file.
    public var archive: String?
    public var url: String
    public var sha256: String
    public var bytes: Int64
    public var license: String
    public var licenseURL: String
    /// True when the file is Hugging Face-gated and needs the user's token.
    public var gated: Bool
    /// Of the language model (`ModelRelease.version`).
    public var version = InstalledModel.firstVersion

    public init(
        id: String, group: String, name: String, dest: String,
        archive: String? = nil, url: String, sha256: String, bytes: Int64,
        license: String, licenseURL: String, gated: Bool
    ) {
        self.id = id
        self.group = group
        self.name = name
        self.dest = dest
        self.archive = archive
        self.url = url
        self.sha256 = sha256
        self.bytes = bytes
        self.license = license
        self.licenseURL = licenseURL
        self.gated = gated
    }

    /// Human-readable size ("8.4 GB").
    public var sizeLabel: String { sizeLabel() }

    public func sizeLabel(l10n: L10n = .english) -> String {
        DownloadFooter.sizeLabel(bytes, l10n: l10n)
    }
}

public struct ModelsLock: Equatable, Sendable {
    public var artifacts: [ModelArtifact]

    public var model: [ModelArtifact] { artifacts.filter { $0.group == "model" } }
    public var voice: [ModelArtifact] { artifacts.filter { $0.group == "voice" } }
    public var tts: [ModelArtifact] { artifacts.filter { $0.group == "tts" } }
    public var qwen3ASR: [ModelArtifact] { artifacts.filter { $0.group == "qwen3asr" } }

    public var peelListen: [ModelArtifact] { artifacts.filter { $0.group == "peellisten" } }

    public var qwen3ASRStack: [ModelArtifact] { stack(qwen3ASR) }
    public var peelListenStack: [ModelArtifact] { stack(peelListen) }

    /// A speech model plus the shared sherpa-onnx runtime and Silero VAD from `[voice]`.
    private func stack(_ model: [ModelArtifact]) -> [ModelArtifact] {
        guard !model.isEmpty else { return [] }
        return voice.filter { $0.id == "sherpa-onnx-runtime" || $0.id == "silero-vad-v5" } + model
    }

    /// The lock with the language model that is installed: a model update has
    /// another size and address than the one this app came with.
    func describing(_ installed: InstalledModel?) -> ModelsLock {
        guard let installed else { return self }
        var lock = self
        for index in lock.artifacts.indices where lock.artifacts[index].dest == LITERT_MODEL_FILENAME {
            lock.artifacts[index].version = installed.version
            lock.artifacts[index].url = installed.url
            lock.artifacts[index].sha256 = installed.sha256
            lock.artifacts[index].bytes = installed.bytes
        }
        return lock
    }

    // MARK: Parsing

    public enum LockError: Error, Equatable {
        case missingKey(String)
    }

    public static func parse(_ text: String) throws -> ModelsLock {
        var artifacts: [ModelArtifact] = []
        var group = ""
        var draft: [String: String] = [:]

        func flush() throws {
            guard !draft.isEmpty else { return }
            guard let id = draft["id"], let name = draft["name"],
                  let dest = draft["dest"], let url = draft["url"],
                  let sha = draft["sha256"], let bytes = draft["bytes"],
                  let license = draft["license"], let licenseURL = draft["license_url"]
            else {
                throw LockError.missingKey("id/name/dest/url/sha256/bytes/license/license_url")
            }
            guard let size = Int64(bytes) else { throw LockError.missingKey("bytes (integer)") }
            var artifact = ModelArtifact(
                id: id, group: group, name: name, dest: dest,
                archive: draft["archive"], url: url, sha256: sha, bytes: size,
                license: license, licenseURL: licenseURL,
                gated: draft["gated"] == "true"
            )
            if let version = draft["version"] { artifact.version = version }
            artifacts.append(artifact)
            draft = [:]
        }

        for rawLine in text.split(whereSeparator: \.isNewline) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.isEmpty || line.hasPrefix("#") { continue }
            if line.hasPrefix("["), line.hasSuffix("]") {
                try flush()
                group = String(line.dropFirst().dropLast())
                continue
            }
            guard let colon = line.firstIndex(of: ":") else { continue }
            let key = String(line[line.startIndex..<colon]).trimmingCharacters(in: .whitespaces)
            let value = String(line[line.index(after: colon)...]).trimmingCharacters(in: .whitespaces)
            // A fresh `id` starts a new artifact block within the section.
            if key == "id", !draft.isEmpty { try flush() }
            draft[key] = value
        }
        try flush()
        guard !artifacts.isEmpty else { throw LockError.missingKey("at least one artifact") }
        return ModelsLock(artifacts: artifacts)
    }

    public static func load(url: URL) throws -> ModelsLock {
        try parse(String(contentsOf: url, encoding: .utf8))
    }

    /// The committed lock: `GLIDER_MODELS_LOCK` when set (the autopilot's
    /// fake lock), the bundle's copy when running from one, else
    /// `<repo>/config/models.lock`.
    public static func bundledOrRepo() throws -> ModelsLock {
        if let override = ProcessInfo.processInfo.environment["GLIDER_MODELS_LOCK"],
           !override.isEmpty {
            return try load(url: URL(fileURLWithPath: override))
        }
        if let url = Bundle.main.url(forResource: "models", withExtension: "lock") {
            return try load(url: url)
        }
        return try load(url: GliderCore.repoRoot().appendingPathComponent("config/models.lock"))
    }
}

// ---------------------------------------------------------------------------
// The Hugging Face token (Keychain) — only consulted for gated artifacts.
// Stored with the `security` CLI so the app needs no keychain entitlement.
// ---------------------------------------------------------------------------

public enum HFTokenStore {
    public static let service = "io.github.pyckamil.glider.huggingface-token"
    private static let account = "glider"

    public static func save(_ token: String, l10n: L10n = .english) throws {
        try run(["add-generic-password", "-a", account, "-s", service, "-w", token, "-U"], l10n: l10n)
    }

    public static func read() -> String? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/security")
        process.arguments = ["find-generic-password", "-a", account, "-s", service, "-w"]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = Pipe()
        guard (try? process.run()) != nil else { return nil }
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { return nil }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        let token = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines)
        return (token?.isEmpty == false) ? token : nil
    }

    public static func delete() {
        _ = try? run(["remove-generic-password", "-a", account, "-s", service])
    }

    private static func run(_ arguments: [String], l10n: L10n = .english) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/security")
        process.arguments = arguments
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            throw NSError(
                domain: "HFTokenStore", code: Int(process.terminationStatus),
                userInfo: [
                    NSLocalizedDescriptionKey: l10n.format(
                        "error.keychain", table: .onboarding, String(process.terminationStatus)
                    )
                ]
            )
        }
    }
}
