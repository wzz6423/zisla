import Foundation
import ImageIO
import UniformTypeIdentifiers
import ZislaCore
import ZislaKit

struct OrbitSkill: Identifiable, Codable, Equatable, Sendable {
    var id: String { name }
    var name: String
    var instructions: String
    var updatedAt: Date

    init(name: String, instructions: String, updatedAt: Date = Date()) {
        self.name = name
        self.instructions = instructions
        self.updatedAt = updatedAt
    }
}

struct OrbitBot: Codable, Equatable, Sendable {
    enum Avatar: String, Codable, CaseIterable, Sendable {
        case star, clover, cloud, cat, flower, drop
    }

    struct Routine: Codable, Equatable, Sendable {
        let input: String
        var next: Date
        let daily: Bool
        var schedule: AgentChatAutomation.Schedule?

        init(input: String, next: Date, daily: Bool, schedule: AgentChatAutomation.Schedule? = nil) {
            self.input = input
            self.next = next
            self.daily = daily
            self.schedule = schedule
        }

        init(
            input: String,
            schedule: AgentChatAutomation.Schedule,
            now: Date = Date(),
            calendar: Calendar = .current
        ) {
            self.input = input
            self.schedule = schedule
            switch schedule {
            case let .once(date):
                next = date
                daily = false
            case .daily:
                next = Self.nextDate(for: schedule, after: now, calendar: calendar) ?? now.addingTimeInterval(3600)
                daily = true
            case .intervalMinutes, .weekly:
                next = Self.nextDate(for: schedule, after: now, calendar: calendar) ?? now.addingTimeInterval(3600)
                daily = false
            }
        }

        func effectiveSchedule(calendar: Calendar = .current) -> AgentChatAutomation.Schedule {
            if let schedule {
                return schedule
            }
            if daily {
                let components = calendar.dateComponents([.hour, .minute], from: next)
                return .daily(hour: components.hour ?? 9, minute: components.minute ?? 0)
            }
            return .once(next)
        }

        func nextDate(after now: Date, calendar: Calendar = .current) -> Date? {
            Self.nextDate(for: effectiveSchedule(calendar: calendar), after: now, calendar: calendar)
        }

        static func nextDate(
            for schedule: AgentChatAutomation.Schedule,
            after now: Date,
            calendar: Calendar = .current
        ) -> Date? {
            AgentChatAutomation(name: "", prompt: "", schedule: schedule).nextDate(after: now, calendar: calendar)
        }

        func scheduleSummary(locale: Locale, calendar: Calendar = .current) -> String {
            AgentChatAutomation(name: "", prompt: "", schedule: effectiveSchedule(calendar: calendar))
                .scheduleSummary(locale: locale, calendar: calendar)
        }
    }

    var avatar = Avatar.star
    var instructions = ""
    var routine: Routine?
    var memory: String?
    var avatarData: Data?
    var group: String?
    var isHidden = false
    var skillNames: [String] = []
    var memoryEntries: [OrbitMemoryEntry] = []
    var autoMemoryEnabled = true
    var usesSharedMemory = true
    var isPrivateMode = false

    init(
        avatar: Avatar = .star,
        instructions: String = "",
        routine: Routine? = nil,
        memory: String? = nil,
        avatarData: Data? = nil,
        group: String? = nil,
        isHidden: Bool = false,
        skillNames: [String] = [],
        memoryEntries: [OrbitMemoryEntry] = [],
        autoMemoryEnabled: Bool = true,
        usesSharedMemory: Bool = true,
        isPrivateMode: Bool = false
    ) {
        self.avatar = avatar
        self.instructions = instructions
        self.routine = routine
        self.memory = memory
        self.avatarData = avatarData
        self.group = group
        self.isHidden = isHidden
        self.skillNames = skillNames
        self.memoryEntries = memoryEntries
        self.autoMemoryEnabled = autoMemoryEnabled
        self.usesSharedMemory = usesSharedMemory
        self.isPrivateMode = isPrivateMode
    }

    private enum CodingKeys: String, CodingKey {
        case avatar, instructions, routine, memory, avatarData, group, isHidden, skillNames
        case memoryEntries, autoMemoryEnabled, usesSharedMemory, isPrivateMode
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        avatar = try container.decode(Avatar.self, forKey: .avatar)
        instructions = try container.decode(String.self, forKey: .instructions)
        routine = try container.decodeIfPresent(Routine.self, forKey: .routine)
        memory = try container.decodeIfPresent(String.self, forKey: .memory)
        avatarData = try container.decodeIfPresent(Data.self, forKey: .avatarData)
        group = try container.decodeIfPresent(String.self, forKey: .group)
        isHidden = try container.decodeIfPresent(Bool.self, forKey: .isHidden) ?? false
        skillNames = try container.decodeIfPresent([String].self, forKey: .skillNames) ?? []
        memoryEntries = try container.decodeIfPresent([OrbitMemoryEntry].self, forKey: .memoryEntries) ?? []
        autoMemoryEnabled = try container.decodeIfPresent(Bool.self, forKey: .autoMemoryEnabled) ?? true
        usesSharedMemory = try container.decodeIfPresent(Bool.self, forKey: .usesSharedMemory) ?? true
        isPrivateMode = try container.decodeIfPresent(Bool.self, forKey: .isPrivateMode) ?? false
    }

    static func readAvatar(_ url: URL) throws -> Data {
        let values = try url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey, .contentTypeKey])
        guard values.isRegularFile == true, let size = values.fileSize, size > 0, size <= 8 * 1024 * 1024,
              let type = values.contentType, type.conforms(to: .image) else {
            throw OrbitPreset.Invalid.content
        }
        let data = try Data(contentsOf: url, options: .mappedIfSafe)
        guard let source = CGImageSourceCreateWithData(data as CFData, nil), CGImageSourceGetCount(source) > 0,
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int,
              let height = properties[kCGImagePropertyPixelHeight] as? Int,
              (1...8192).contains(width), (1...8192).contains(height), width * height <= 20_000_000 else {
            throw OrbitPreset.Invalid.content
        }
        return data
    }
}

struct OrbitPreset: Identifiable, Sendable {
    enum Invalid: Error { case source, content }
    let name: String
    let avatar: OrbitBot.Avatar
    let url: URL
    let official: Bool
    var id: URL { url }
    private static let limit = 65536

    private struct Entry: Decodable {
        let name: String
        let avatar: OrbitBot.Avatar
        let source: String
    }

    static var userFolder: URL { AppPaths.applicationSupport.appendingPathComponent("Orbit/bots", isDirectory: true) }

    static func bundled() throws -> [Self] {
        #if SWIFT_PACKAGE && !SWIFT_MODULE_RESOURCE_BUNDLE_UNAVAILABLE
            let bundle = Bundle.module
        #else
            let bundle = Bundle.main
        #endif
        guard let folder = bundle.resourceURL?.appendingPathComponent("Orbit/bots") else { throw Invalid.source }
        return try load(folder: folder, official: true) + load(folder: folder, official: false)
    }

    static func load(folder: URL, official: Bool) throws -> [Self] {
        let url = folder.appendingPathComponent(official ? "official.json" : "third-party.json")
        let data = try boundedRead(url)
        let entries = try JSONDecoder().decode([Entry].self, from: data)
        var seen = Set<URL>()
        return try entries.map { entry in
            let source = try resolve(entry.source, under: folder)
            let name = entry.name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty, name.count <= 100, seen.insert(source).inserted else { throw Invalid.source }
            return OrbitPreset(name: name, avatar: entry.avatar, url: source, official: official)
        }
    }

    static func resolve(_ source: String, under folder: URL) throws -> URL {
        if let url = URL(string: source), url.scheme != nil {
            guard url.scheme == "https", url.host?.isEmpty == false, url.user == nil, url.password == nil,
                  url.pathExtension.lowercased() == "md" else { throw Invalid.source }
            return url
        }
        let root = folder.standardizedFileURL.resolvingSymlinksInPath()
        let url = root.appendingPathComponent(source).standardizedFileURL.resolvingSymlinksInPath()
        guard !source.hasPrefix("/"), url.path.hasPrefix(root.path + "/"),
              url.pathExtension.lowercased() == "md" else { throw Invalid.source }
        return url
    }

    private static func boundedRead(_ url: URL) throws -> Data {
        guard try url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true else { throw Invalid.source }
        let file = try FileHandle(forReadingFrom: url)
        defer { try? file.close() }
        guard let data = try file.read(upToCount: limit + 1), data.count <= limit else { throw Invalid.content }
        return data
    }

    static func markdown(_ data: Data) throws -> String {
        guard data.count <= limit, let text = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
              !text.isEmpty, !text.contains("\0") else { throw Invalid.content }
        return text
    }

    // Preview the exact selected document. Its metadata cannot grant permissions or install tools.
    func instructions(configuration: URLSessionConfiguration = .ephemeral) async throws -> String {
        if url.isFileURL { return try Self.markdown(Self.boundedRead(url)) }
        configuration.httpCookieStorage = nil
        configuration.urlCredentialStorage = nil
        configuration.timeoutIntervalForResource = 15
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        let (bytes, response) = try await session.bytes(from: url, delegate: RefuseRedirects())
        guard (response as? HTTPURLResponse)?.statusCode == 200,
              response.expectedContentLength <= Self.limit else { throw Invalid.content }
        var data = Data()
        for try await byte in bytes {
            guard data.count < Self.limit else { throw Invalid.content }
            data.append(byte)
        }
        return try Self.markdown(data)
    }

    private final class RefuseRedirects: NSObject, URLSessionTaskDelegate {
        func urlSession(_ session: URLSession, task: URLSessionTask,
                        willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest) async -> URLRequest? { nil }
    }
}
