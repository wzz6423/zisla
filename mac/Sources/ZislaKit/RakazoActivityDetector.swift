import AppKit
import Darwin
import Foundation
import ZislaCore

final class RakazoActivityDetector: AIActivityDetecting {
    private struct Row: Decodable {
        let id: String
        let name: String
        let model: String?
        let startedAt: Date?
        let updatedAt: Date
    }

    private let isWorkerRunning: () -> Bool
    private let readOnline: (String) throws -> Data?

    init(
        isWorkerRunning: @escaping () -> Bool = RakazoActivityDetector.isNativeWorkerRunning,
        readOnline: @escaping (String) throws -> Data? = RakazoNativeDatabase().readOnline
    ) {
        self.isWorkerRunning = isWorkerRunning
        self.readOnline = readOnline
    }

    func activeTasks() throws -> [AIProgressTask] {
        // A standalone database can still have unexpired leases from an exited worker.
        guard isWorkerRunning(), let data = try readOnline(Self.query) else { return [] }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        return try data.split(separator: 10).map { line in
            let row = try decoder.decode(Row.self, from: Data(line))
            return AIProgressTask(
                id: "rakazo-bot-\(row.id)", provider: .pi, title: "Rakazo · \(row.name)", detail: row.model,
                progress: nil, status: .running, updatedAt: row.updatedAt, startedAt: row.startedAt
            )
        }
    }

    private static func isNativeWorkerRunning() -> Bool {
        let stack = RakazoNativeDatabase.stackDirectory(home: FileManager.default.homeDirectoryForCurrentUser)
        let pidFile = stack.appendingPathComponent("run/worker.pid")
        guard let pid = readWorkerPID(at: pidFile) else { return false }
        var path = [CChar](repeating: 0, count: Int(MAXPATHLEN) * 4)
        guard proc_pidpath(pid, &path, UInt32(path.count)) > 0 else { return false }
        let end = path.firstIndex(of: 0) ?? path.endIndex
        let executablePath = String(decoding: path[..<end].map { UInt8(bitPattern: $0) }, as: UTF8.self)
        return NSRunningApplication.runningApplications(withBundleIdentifier: "dev.rakazo.desktop").contains { app in
            app.processIdentifier != pid && app.executableURL?.resolvingSymlinksInPath().path == executablePath
        }
    }

    static func readWorkerPID(at url: URL) -> Int32? {
        let descriptor = open(url.path, O_RDONLY | O_CLOEXEC | O_NOFOLLOW | O_NONBLOCK)
        guard descriptor >= 0 else { return nil }
        let file = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
        guard let bytes = try? file.read(upToCount: 32), bytes.count < 32,
              let text = String(data: bytes, encoding: .utf8),
              let pid = Int32(text.trimmingCharacters(in: .whitespacesAndNewlines)), pid > 1
        else { return nil }
        return pid
    }

    private static let query = """
    BEGIN READ ONLY;
    SET LOCAL statement_timeout = '3s';
    SET LOCAL lock_timeout = '500ms';
    SELECT json_build_object(
        'id', bot_id, 'name', name, 'model', model,
        'startedAt', EXTRACT(EPOCH FROM started_at AT TIME ZONE 'UTC'),
        'updatedAt', EXTRACT(EPOCH FROM updated_at AT TIME ZONE 'UTC')
    )::text
    FROM (
        SELECT DISTINCT ON (r."botId")
            r."botId" AS bot_id, LEFT(b.name, 256) AS name,
            LEFT(COALESCE(r."modelId", b."modelId"), 256) AS model,
            r."startedAt" AS started_at, r."updatedAt" AS updated_at
        FROM runs AS r JOIN bots AS b ON b.id = r."botId"
        WHERE r.status = 'running'
            AND r."leaseOwner" IS NOT NULL
            AND r."leaseExpiresAt" > (CURRENT_TIMESTAMP AT TIME ZONE 'UTC')
            AND b."archivedAt" IS NULL
        ORDER BY r."botId", COALESCE(r."startedAt", r."createdAt") DESC, r.id DESC
    ) AS running_bots
    ORDER BY updated_at DESC, bot_id
    LIMIT 128;
    COMMIT;
    """
}
