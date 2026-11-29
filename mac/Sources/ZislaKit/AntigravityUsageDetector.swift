import Darwin
import Foundation
import SQLite3
import ZislaCore

/// Reads generation counters from Antigravity's local SQLite conversations.
final class AntigravityUsageDetector: AIUsageDetecting {
    private let directories: [URL]
    private static let maximumBlobBytes = 16 * 1_024 * 1_024

    init(home: URL = FileManager.default.homeDirectoryForCurrentUser) {
        directories = ["antigravity", "antigravity-ide", "antigravity-cli"].map {
            home.appendingPathComponent(".gemini/\($0)/conversations", isDirectory: true)
        }
    }

    func usageSamples() throws -> [AIUsageSample] {
        directories.flatMap { directory in
            let entries = try? FileManager.default.contentsOfDirectory(
                at: directory, includingPropertiesForKeys: [.isRegularFileKey],
                options: [.skipsHiddenFiles]
            )
            return (entries ?? []).flatMap { url -> [AIUsageSample] in
                guard url.pathExtension == "db",
                      let id = UUID(uuidString: url.deletingPathExtension().lastPathComponent),
                      (try? url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true
                else { return [] }
                return Self.samples(at: url, conversationID: id.uuidString)
            }
        }
    }

    private static func samples(at url: URL, conversationID: String) -> [AIUsageSample] {
        if let samples = readSamples(path: url.path, conversationID: conversationID) { return samples }

        // SQLite on macOS may reject a checkpointed WAL database whose sidecars are gone.
        // Immutable reads bypass locking, so accept them only while the checkpoint stays unchanged.
        guard let version = checkpointedVersion(at: url),
              let samples = readSamples(path: url.absoluteString + "?immutable=1", conversationID: conversationID),
              checkpointedVersion(at: url) == version else { return [] }
        return samples
    }

    private static func readSamples(path: String, conversationID: String) -> [AIUsageSample]? {
        var connection: OpaquePointer?
        let flags = SQLITE_OPEN_READONLY | SQLITE_OPEN_NOMUTEX | SQLITE_OPEN_NOFOLLOW | SQLITE_OPEN_URI
        let openResult = sqlite3_open_v2(path, &connection, flags, nil)
        guard openResult == SQLITE_OK, let connection else {
            sqlite3_close(connection)
            return couldNotOpenSidecars(openResult) ? nil : []
        }
        defer { sqlite3_close(connection) }

        guard let generations = prepare(connection, sql: """
        SELECT idx, data FROM gen_metadata WHERE length(data) BETWEEN 1 AND \(maximumBlobBytes)
        ORDER BY idx
        """) else { return couldNotOpenSidecars(sqlite3_errcode(connection)) ? nil : [] }
        defer { sqlite3_finalize(generations) }

        // Recent desktop rows may omit the generation timestamp. The referenced step still has its creation time.
        let steps = prepare(connection, sql: """
        SELECT metadata FROM steps WHERE idx = ? AND length(metadata) BETWEEN 1 AND \(maximumBlobBytes)
        """)
        defer { sqlite3_finalize(steps) }

        var result: [AIUsageSample] = []
        var responses: Set<String> = []
        var models: [UInt64: Set<String>] = [:]
        var hasUnidentifiedGeneration = false
        while sqlite3_step(generations) == SQLITE_ROW {
            guard let generation = decodeBlob(generations, column: 1, using: Generation.init) else { continue }
            let usage = generation.usage
            if let modelEnum = usage.modelEnum, let model = generation.model {
                models[modelEnum, default: []].insert(model)
            }
            guard let timestamp = generation.timestamp ?? stepTimestamp(steps, index: generation.firstStep) else { continue }
            let generationID: String
            if let response = usage.responseID {
                responses.insert(response)
                generationID = "response:\(response)"
            } else {
                hasUnidentifiedGeneration = true
                generationID = "row:\(sqlite3_column_int64(generations, 0))"
            }
            result.append(usage.sample(conversationID: conversationID, generationID: generationID,
                                       timestamp: timestamp, model: generation.model))
        }
        // Without response IDs, an older generation cannot be distinguished from its step copy.
        guard !hasUnidentifiedGeneration else { return result }
        return result + stepUsageSamples(connection, conversationID: conversationID, excluding: responses, models: models)
    }

    private static func stepUsageSamples(
        _ connection: OpaquePointer, conversationID: String, excluding responses: Set<String>, models: [UInt64: Set<String>]
    ) -> [AIUsageSample] {
        // Completed steps can retain usage that never made it into gen_metadata.
        // CORTEX_STEP_STATUS_DONE is 3.
        guard let steps = prepare(connection, sql: """
        SELECT metadata FROM steps WHERE status = 3 AND length(metadata) BETWEEN 1 AND \(maximumBlobBytes)
        ORDER BY idx
        """) else { return [] }
        defer { sqlite3_finalize(steps) }

        var seen = responses
        var result: [AIUsageSample] = []
        while sqlite3_step(steps) == SQLITE_ROW {
            let record: (RecordedUsage, Date)? = decodeBlob(steps, column: 0) { bytes in
                guard let metadata = AntigravityProtoMessage(bytes, keeping: [1, 9]),
                      let usage = metadata.message(9, keeping: RecordedUsage.fields).flatMap(RecordedUsage.init),
                      let timestamp = metadata.timestamp(1) else { return nil }
                return (usage, timestamp)
            }
            guard let (usage, timestamp) = record, let response = usage.responseID,
                  seen.insert(response).inserted else { continue }
            let names = usage.modelEnum.flatMap { models[$0] }
            let model = names?.count == 1 ? names?.first : nil
            result.append(usage.sample(conversationID: conversationID, generationID: "response:\(response)",
                                       timestamp: timestamp, model: model))
        }
        return result
    }

    private static func couldNotOpenSidecars(_ status: Int32) -> Bool {
        status == SQLITE_CANTOPEN || status == SQLITE_READONLY
    }

    private struct FileVersion: Equatable {
        let info: stat

        static func == (lhs: Self, rhs: Self) -> Bool {
            lhs.info.st_dev == rhs.info.st_dev && lhs.info.st_ino == rhs.info.st_ino
                && lhs.info.st_size == rhs.info.st_size
                && lhs.info.st_mtimespec.tv_sec == rhs.info.st_mtimespec.tv_sec
                && lhs.info.st_mtimespec.tv_nsec == rhs.info.st_mtimespec.tv_nsec
                && lhs.info.st_ctimespec.tv_sec == rhs.info.st_ctimespec.tv_sec
                && lhs.info.st_ctimespec.tv_nsec == rhs.info.st_ctimespec.tv_nsec
        }
    }

    private static func checkpointedVersion(at url: URL) -> FileVersion? {
        var info = stat()
        if lstat(url.path + "-wal", &info) == 0 {
            guard info.st_size == 0 else { return nil }
        } else if errno != ENOENT {
            return nil
        }
        guard lstat(url.path + "-journal", &info) != 0, errno == ENOENT,
              lstat(url.path, &info) == 0, info.st_mode & S_IFMT == S_IFREG else { return nil }
        return FileVersion(info: info)
    }

    private static func prepare(_ connection: OpaquePointer, sql: String) -> OpaquePointer? {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v3(connection, sql, -1, UInt32(SQLITE_PREPARE_NO_VTAB), &statement, nil) == SQLITE_OK else {
            sqlite3_finalize(statement)
            return nil
        }
        return statement
    }

    private static func stepTimestamp(_ statement: OpaquePointer?, index: Int64?) -> Date? {
        guard let statement, let index else { return nil }
        sqlite3_reset(statement)
        guard sqlite3_bind_int64(statement, 1, index) == SQLITE_OK,
              sqlite3_step(statement) == SQLITE_ROW else { return nil }
        defer { sqlite3_reset(statement) }
        return decodeBlob(statement, column: 0) {
            AntigravityProtoMessage($0, keeping: [1])?.timestamp(1)
        }
    }

    private static func decodeBlob<T>(
        _ statement: OpaquePointer, column: Int32, using decode: (UnsafeRawBufferPointer) -> T?
    ) -> T? {
        guard sqlite3_column_type(statement, column) == SQLITE_BLOB,
              let bytes = sqlite3_column_blob(statement, column) else { return nil }
        return decode(UnsafeRawBufferPointer(start: bytes, count: Int(sqlite3_column_bytes(statement, column))))
    }

    private struct Generation {
        let usage: RecordedUsage
        let model: String?
        let timestamp: Date?
        let firstStep: Int64?

        init?(_ bytes: UnsafeRawBufferPointer) {
            // CortexStepGeneratorMetadata.chat_model -> ChatModelMetadata.usage -> ModelUsageStats.
            guard let generation = AntigravityProtoMessage(bytes, keeping: [1, 2]),
                  let chat = generation.message(1, keeping: [4, 9, 19, 21]),
                  let usage = chat.message(4, keeping: RecordedUsage.fields).flatMap(RecordedUsage.init) else { return nil }
            self.usage = usage
            model = chat.string(19) ?? chat.string(21)
            timestamp = chat.message(9, keeping: [4])?.timestamp(4)
            firstStep = generation.firstPackedInteger(2).flatMap(Int64.init(exactly:))
        }
    }

    private struct RecordedUsage {
        static let fields: Set<UInt64> = [1, 2, 3, 4, 5, 9, 10, 11]

        let inputTokens: Int
        let outputTokens: Int
        let modelEnum: UInt64?
        let responseID: String?

        init?(_ usage: AntigravityProtoMessage) {
            // ModelUsageStats.input_tokens excludes both cache counters.
            inputTokens = AIUsageTokenMath.adding(
                AIUsageTokenMath.adding(usage.tokenCount(2), usage.tokenCount(4)), usage.tokenCount(5)
            )
            // The stored output total already includes reasoning. Some rows only store its components.
            outputTokens = usage.integer(3).map { Int(clamping: $0) }
                ?? AIUsageTokenMath.adding(usage.tokenCount(9), usage.tokenCount(10))
            guard inputTokens > 0 || outputTokens > 0 else { return nil }
            modelEnum = usage.integer(1)
            responseID = usage.string(11)
        }

        func sample(conversationID: String, generationID: String, timestamp: Date, model: String?) -> AIUsageSample {
            AIUsageSample(
                sourceID: "antigravity-generation-" + DesktopAIStorage.identity([conversationID, generationID]),
                provider: .antigravity,
                timestamp: timestamp,
                inputTokens: inputTokens,
                outputTokens: outputTokens,
                model: model
            )
        }
    }
}

private struct AntigravityProtoMessage {
    private enum Value {
        case integer(UInt64)
        case bytes(UnsafeRawBufferPointer)
    }

    private var fields: [UInt64: Value] = [:]

    /// Leaves unselected fields, including prompts and replies, encoded in the SQLite buffer.
    init?(_ bytes: UnsafeRawBufferPointer, keeping numbers: Set<UInt64>) {
        var reader = Reader(bytes: bytes)
        while reader.offset < bytes.count {
            guard let tag = reader.varint(), tag >> 3 > 0 else { return nil }
            let number = tag >> 3
            let value: Value
            switch tag & 7 {
            case 0:
                guard let integer = reader.varint() else { return nil }
                value = .integer(integer)
            case 2:
                guard let length = reader.varint(), let data = reader.take(length) else { return nil }
                value = .bytes(data)
            case 1:
                guard reader.take(8) != nil else { return nil }
                continue
            case 5:
                guard reader.take(4) != nil else { return nil }
                continue
            default:
                return nil
            }
            if numbers.contains(number), fields[number] == nil { fields[number] = value }
        }
    }

    func integer(_ field: UInt64) -> UInt64? {
        if case let .integer(number)? = fields[field] { return number }
        return nil
    }

    func tokenCount(_ field: UInt64) -> Int {
        Int(clamping: integer(field) ?? 0)
    }

    func firstPackedInteger(_ field: UInt64) -> UInt64? {
        guard case let .bytes(data)? = fields[field] else { return nil }
        var reader = Reader(bytes: data)
        return reader.varint()
    }

    func message(_ field: UInt64, keeping numbers: Set<UInt64>) -> Self? {
        guard case let .bytes(data)? = fields[field] else { return nil }
        return Self(data, keeping: numbers)
    }

    func string(_ field: UInt64) -> String? {
        guard case let .bytes(data)? = fields[field], (1...1_024).contains(data.count),
              let text = String(bytes: data, encoding: .utf8) else { return nil }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    func timestamp(_ field: UInt64) -> Date? {
        guard let time = message(field, keeping: [1, 2]),
              let seconds = time.integer(1), (1...253_402_300_799).contains(seconds) else { return nil }
        let nanos = time.integer(2) ?? 0
        guard nanos < 1_000_000_000 else { return nil }
        return Date(timeIntervalSince1970: Double(seconds) + Double(nanos) / 1_000_000_000)
    }

    private struct Reader {
        let bytes: UnsafeRawBufferPointer
        var offset = 0

        mutating func varint() -> UInt64? {
            var value: UInt64 = 0
            for shift in stride(from: 0, through: 63, by: 7) {
                guard offset < bytes.count else { return nil }
                let byte = bytes[offset]
                offset += 1
                guard shift < 63 || byte <= 1 else { return nil }
                value |= UInt64(byte & 0x7f) << shift
                if byte < 0x80 { return value }
            }
            return nil
        }

        mutating func take(_ length: UInt64) -> UnsafeRawBufferPointer? {
            guard length <= UInt64(bytes.count - offset) else { return nil }
            let start = offset
            offset += Int(length)
            return UnsafeRawBufferPointer(rebasing: bytes[start..<offset])
        }
    }
}
