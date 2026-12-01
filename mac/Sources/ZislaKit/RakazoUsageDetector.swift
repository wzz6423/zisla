import Foundation
import Security
import ZislaCore

/// Reads token metadata from Rakazo's running native PostgreSQL container.
final class RakazoUsageDetector: AIUsageDetecting {
    typealias Command = (URL, [String], Data?) throws -> AIAgentProcessOutput

    private struct SystemStatus: Decodable {
        struct Paths: Decodable { let appRoot: String }
        let status: String
        let paths: Paths
    }

    private struct Row: Decodable {
        let id: String
        let timestamp: Double
        let input: Int
        let output: Int
        let model: String
    }

    private let stack: URL
    private let fileManager: FileManager
    private let trustedRuntime: (URL) -> Bool
    private let command: Command
    private let uptime: () -> TimeInterval
    private static let pageSize = 512
    private static let maximumPages = 256
    private static let maximumScanDuration: TimeInterval = 30
    private static let maximumOutputBytes = 1_024 * 1_024

    init(
        home: URL = FileManager.default.homeDirectoryForCurrentUser,
        fileManager: FileManager = .default,
        trustedRuntime: @escaping (URL) -> Bool = RakazoUsageDetector.isTrustedRuntime,
        uptime: @escaping () -> TimeInterval = { ProcessInfo.processInfo.systemUptime },
        command: Command? = nil
    ) {
        stack = home.appendingPathComponent("Library/Application Support/Rakazo/stack", isDirectory: true)
        self.fileManager = fileManager
        self.trustedRuntime = trustedRuntime
        self.uptime = uptime
        self.command = command ?? { executable, arguments, input in
            try AIAgentProcessRunner.runSynchronously(
                executableURL: executable, arguments: arguments, standardInput: input,
                environment: ["HOME": home.path, "PATH": "/usr/bin:/bin:/usr/sbin:/sbin"],
                workingDirectoryURL: home, timeout: 10,
                maximumOutputBytes: Self.maximumOutputBytes, maximumErrorBytes: 4_096
            )
        }
    }

    func usageSamples() throws -> [AIUsageSample] {
        let versions = try? fileManager.contentsOfDirectory(
            at: stack.appendingPathComponent("runtime", isDirectory: true),
            includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]
        )
        let runtime = (versions ?? []).filter { $0.lastPathComponent.hasPrefix("container-") }
            .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedDescending }
            .map { $0.appendingPathComponent("bin/container") }
            .first { fileManager.isExecutableFile(atPath: $0.path) && trustedRuntime($0) }
        guard let runtime else { return [] }

        let status = try command(runtime, ["system", "status", "--format", "json"], nil)
        guard !status.didTimeout else { throw CocoaError(.fileReadUnknown) }
        guard status.status == 0 else { return [] }
        let system = try JSONDecoder().decode(SystemStatus.self, from: status.standardOutput)
        guard system.status == "running",
              URL(fileURLWithPath: system.paths.appRoot).standardizedFileURL.path ==
              stack.appendingPathComponent("vm", isDirectory: true).standardizedFileURL.path else { return [] }
        let containers = try command(runtime, ["list", "--quiet"], nil)
        guard containers.status == 0, !containers.didTimeout else { throw CocoaError(.fileReadUnknown) }
        guard String(decoding: containers.standardOutput, as: UTF8.self)
            .split(whereSeparator: \.isNewline).contains("rakazo-postgres") else { return [] }

        let source = AIUsageLogIdentity.digest(Data(stack.path.utf8))
        var cursor = ""
        var samples: [AIUsageSample] = []
        let startedAt = uptime()
        var pages = 0
        while true {
            guard pages < Self.maximumPages, uptime() - startedAt < Self.maximumScanDuration else {
                throw CocoaError(.fileReadTooLarge)
            }
            // Socket authentication needs no credentials. Read-only transactions and -X bypass user psql startup files.
            let output = try command(runtime, [
                "exec", "--interactive", "rakazo-postgres", "psql", "-X", "-qAt",
                "-v", "ON_ERROR_STOP=1", "-U", "rakazo", "-d", "rakazo",
            ], Data(Self.query(after: cursor).utf8))
            guard output.status == 0, !output.didTimeout else { throw CocoaError(.fileReadUnknown) }
            guard output.standardOutput.count < Self.maximumOutputBytes else { throw CocoaError(.fileReadTooLarge) }
            let rows = try output.standardOutput.split(separator: 10).map {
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

    private static func isTrustedRuntime(_ url: URL) -> Bool {
        var code: SecStaticCode?
        var requirement: SecRequirement?
        let rule = "anchor apple generic and identifier \"com.apple.container.cli\" "
            + "and certificate leaf[subject.OU] = \"UPBK2H6LZM\""
        let flags = SecCSFlags(rawValue: kSecCSStrictValidate | kSecCSCheckAllArchitectures)
        return SecStaticCodeCreateWithPath(url as CFURL, [], &code) == errSecSuccess
            && SecRequirementCreateWithString(rule as CFString, [], &requirement) == errSecSuccess
            && code.map { SecStaticCodeCheckValidity($0, flags, requirement) == errSecSuccess } == true
    }
}
