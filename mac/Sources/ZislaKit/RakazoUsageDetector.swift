import Foundation
import ZislaCore

/// Reads historical token metadata from Rakazo's native PostgreSQL data.
final class RakazoUsageDetector: AIUsageDetecting {
    private struct Row: Decodable {
        let id: String
        let timestamp: Double
        let input: Int
        let output: Int
        let model: String
    }

    private let database: RakazoNativeDatabase
    private let uptime: () -> TimeInterval
    private static let pageSize = 512
    private static let maximumPages = 256
    private static let maximumScanDuration: TimeInterval = 30

    init(
        home: URL = FileManager.default.homeDirectoryForCurrentUser,
        fileManager: FileManager = .default,
        trustedRuntime: @escaping (URL) -> Bool = RakazoNativeDatabase.isTrustedRuntime,
        uptime: @escaping () -> TimeInterval = { ProcessInfo.processInfo.systemUptime },
        desktopIsRunning: @escaping () -> Bool = RakazoNativeDatabase.isDesktopRunning,
        command: RakazoNativeDatabase.Command? = nil
    ) {
        self.uptime = uptime
        database = RakazoNativeDatabase(home: home, fileManager: fileManager, trustedRuntime: trustedRuntime,
                                        desktopIsRunning: desktopIsRunning, command: command)
    }

    func usageSamples() throws -> [AIUsageSample] {
        try database.withUsageReader(readUsage) ?? []
    }

    private func readUsage(_ execute: (String) throws -> Data) throws -> [AIUsageSample] {
        let source = AIUsageLogIdentity.digest(Data(database.stack.path.utf8))
        var cursor = ""
        var samples: [AIUsageSample] = []
        let startedAt = uptime()
        var pages = 0
        while true {
            guard pages < Self.maximumPages, uptime() - startedAt < Self.maximumScanDuration else {
                throw CocoaError(.fileReadTooLarge)
            }
            let output = try execute(Self.query(after: cursor))
            let rows = try output.split(separator: 10).map {
                try JSONDecoder().decode(Row.self, from: Data($0))
            }
            pages += 1
            for row in rows {
                guard row.id > cursor, row.timestamp.isFinite, row.timestamp > 0,
                      row.input >= 0, row.output >= 0 else { throw CocoaError(.fileReadCorruptFile) }
                cursor = row.id
                if row.input > 0 || row.output > 0 {
                    samples.append(AIUsageSample(
                        sourceID: "rakazo-usage-\(source):\(row.id)", provider: .pi,
                        timestamp: Date(timeIntervalSince1970: row.timestamp),
                        inputTokens: row.input, outputTokens: row.output, model: row.model
                    ))
                }
            }
            if rows.count < Self.pageSize { return samples }
        }
    }

    private static func query(after cursor: String) -> String {
        let cursor = cursor.replacingOccurrences(of: "'", with: "''")
        return """
        BEGIN READ ONLY;
        SET LOCAL statement_timeout = '3s';
        SET LOCAL lock_timeout = '500ms';
        SET LOCAL standard_conforming_strings = on;
        SELECT json_build_object(
            'id', "id", 'timestamp', EXTRACT(EPOCH FROM "createdAt" AT TIME ZONE 'UTC'),
            'input', COALESCE("inputTokens", 0)::bigint + COALESCE("cacheReadTokens", 0)::bigint
                + COALESCE("cacheWriteTokens", 0)::bigint,
            'output', COALESCE("outputTokens", 0), 'model', "model"
        )::text
        FROM usage_records
        WHERE "id" COLLATE "C" > '\(cursor)'
            AND ("usageSource" IS NULL OR "usageSource" NOT IN
                ('pending', 'dispatch-pending', 'not-started', 'not-sent', 'unavailable', 'provider-rejected'))
            AND (COALESCE("inputTokens", 0)::bigint + COALESCE("cacheReadTokens", 0)::bigint
                + COALESCE("cacheWriteTokens", 0)::bigint > 0 OR "outputTokens" > 0)
        ORDER BY "id" COLLATE "C" LIMIT \(pageSize);
        COMMIT;
        """
    }
}
