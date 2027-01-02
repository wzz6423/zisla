import Darwin
import Foundation
import Combine
import ZislaKit

struct LocalPluginManifest: Codable, Equatable, Identifiable {
    let schemaVersion: Int
    let id: String
    let version: String
    let title: String
    let message: String
    let url: URL?
    let summary: String?
    let category: PluginCategory?
    let tags: [String]?
    let capabilities: [String]?

    init(
        schemaVersion: Int,
        id: String,
        version: String,
        title: String,
        message: String,
        url: URL? = nil,
        summary: String? = nil,
        category: PluginCategory? = nil,
        tags: [String]? = nil,
        capabilities: [String]? = nil
    ) {
        self.schemaVersion = schemaVersion
        self.id = id
        self.version = version
        self.title = title
        self.message = message
        self.url = url
        self.summary = summary
        self.category = category
        self.tags = tags
        self.capabilities = capabilities
    }

    private static let filename = "plugin.json"
    private static let manifestLimit = 64 * 1024
    private static let archiveListingLimit = 256 * 1024

    static func read(from source: URL) async throws -> Self {
        guard source.isFileURL else { throw LocalPluginError.unsupportedSource }
        let access = source.startAccessingSecurityScopedResource()
        defer { if access { source.stopAccessingSecurityScopedResource() } }

        let type = try source.resourceValues(forKeys: [.isDirectoryKey, .isRegularFileKey, .isSymbolicLinkKey])
        let data: Data
        if type.isSymbolicLink != true, type.isDirectory == true {
            data = try readManifest(in: source)
        } else if type.isSymbolicLink != true, type.isRegularFile == true, source.pathExtension.lowercased() == "zip" {
            data = try await readArchive(source)
        } else {
            throw LocalPluginError.unsupportedSource
        }

        guard let manifest = try? JSONDecoder().decode(Self.self, from: data),
              manifest.schemaVersion == 1,
              manifest.id.utf8.count <= 128,
              manifest.id.wholeMatch(of: /[a-z0-9]+(?:-[a-z0-9]+)*(?:\.[a-z0-9]+(?:-[a-z0-9]+)*)+/) != nil,
              isValid(manifest.title, limit: 120), isValid(manifest.version, limit: 48),
              isValid(manifest.message, limit: 500),
              isValidOptionalURL(manifest.url),
              PluginMetadataValidator.isValidSummary(manifest.summary),
              PluginMetadataValidator.isValidTags(manifest.tags),
              PluginMetadataValidator.isValidCapabilities(manifest.capabilities)
        else { throw LocalPluginError.invalidManifest }
        return manifest
    }

    private static func isValid(_ value: String, limit: Int) -> Bool {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return !trimmed.isEmpty && value.count <= limit
    }

    private static func isValidOptionalURL(_ url: URL?) -> Bool {
        guard let url else { return true }
        let raw = url.absoluteString
        return url.scheme?.lowercased() == "https"
            && url.host?.isEmpty == false
            && url.user == nil
            && url.password == nil
            && raw.count <= 2048
            && !raw.contains(where: { $0.isWhitespace || $0.isNewline })
    }

    private static func readManifest(in directory: URL) throws -> Data {
        let file = directory.appendingPathComponent(filename)
        let descriptor = open(file.path, O_RDONLY | O_NOFOLLOW | O_NONBLOCK)
        guard descriptor >= 0 else { throw LocalPluginError.invalidManifest }
        let handle = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
        var info = stat()
        guard fstat(descriptor, &info) == 0, (info.st_mode & S_IFMT) == S_IFREG,
              let data = try handle.read(upToCount: manifestLimit + 1), data.count <= manifestLimit
        else { throw LocalPluginError.invalidManifest }
        return data
    }

    private static func readArchive(_ source: URL) async throws -> Data {
        let handle = try FileHandle(forReadingFrom: source)
        defer { try? handle.close() }
        guard try handle.read(upToCount: 4) == Data([0x50, 0x4B, 0x03, 0x04]) else {
            throw LocalPluginError.invalidManifest
        }

        let archiveTool = URL(fileURLWithPath: "/usr/bin/tar")
        let environment = ["LC_ALL": "en_US.UTF-8"]
        let listing = try await AIAgentProcessRunner.run(
            executableURL: archiveTool, arguments: ["-tf", source.path],
            environment: environment, timeout: 5,
            maximumOutputBytes: archiveListingLimit + 1, maximumErrorBytes: 4096
        )
        guard !listing.didTimeout, listing.status == 0, listing.standardOutput.count <= archiveListingLimit,
              let names = String(data: listing.standardOutput, encoding: .utf8)
        else { throw LocalPluginError.invalidManifest }

        let manifests = names.split(separator: "\n").filter { entry in
            let relative = entry.hasPrefix("./") ? entry.dropFirst(2) : entry
            let components = relative.split(separator: "/", omittingEmptySubsequences: false)
            guard components.last == Substring(filename), !entry.contains("\\") else { return false }
            if components.count == 1 { return true }
            return components.count == 2 && !["", ".", ".."].contains(components[0])
        }
        guard manifests.count == 1, let entry = manifests.first else { throw LocalPluginError.invalidManifest }
        // The archive tool treats entry names as glob patterns even when passed after "--".
        let pattern = entry.reduce(into: "") { result, character in
            if "[]*?".contains(character) { result.append("\\") }
            result.append(character)
        }
        let extraction = try await AIAgentProcessRunner.run(
            executableURL: archiveTool, arguments: ["-xOf", source.path, "--no-recursion", "--", pattern],
            environment: environment, timeout: 5,
            maximumOutputBytes: manifestLimit + 1, maximumErrorBytes: 4096
        )
        guard !extraction.didTimeout, extraction.status == 0, extraction.standardOutput.count <= manifestLimit else {
            throw LocalPluginError.invalidManifest
        }
        return extraction.standardOutput
    }
}

enum LocalPluginError: Error, Equatable {
    case unsupportedSource
    case invalidManifest
    case duplicate
    case storage

    var localizationKey: String {
        switch self {
        case .unsupportedSource: "请选择插件文件夹或 ZIP。"
        case .invalidManifest: "无法读取插件清单。请检查包内的 plugin.json。"
        case .duplicate: "已安装同 ID 的插件。"
        case .storage: "无法读取或保存已安装的插件。"
        }
    }
}

@MainActor
final class PluginLibrary: ObservableObject {
    @Published private(set) var installed: [LocalPluginManifest] = []
    private let registry: URL

    init(directory: URL = AppPaths.applicationSupport) {
        registry = directory.appendingPathComponent("local-plugins.json")
    }

    func reload() throws {
        do {
            let data = try Data(contentsOf: registry)
            installed = try JSONDecoder().decode([LocalPluginManifest].self, from: data)
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            installed = []
        } catch {
            throw LocalPluginError.storage
        }
    }

    func install(from source: URL) async throws {
        let manifest = try await LocalPluginManifest.read(from: source)
        try reload()
        guard !BuiltInOfficialPlugin.all.contains(where: { $0.id == manifest.id }),
              !installed.contains(where: { $0.id == manifest.id }) else { throw LocalPluginError.duplicate }
        try save(installed + [manifest])
    }

    func remove(_ plugin: LocalPluginManifest) throws {
        try reload()
        try save(installed.filter { $0.id != plugin.id })
    }

    private func save(_ plugins: [LocalPluginManifest]) throws {
        do {
            try FileManager.default.createDirectory(at: registry.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(plugins).write(to: registry, options: .atomic)
            installed = plugins
        } catch {
            throw LocalPluginError.storage
        }
    }
}
