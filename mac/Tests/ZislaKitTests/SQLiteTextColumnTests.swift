import SQLite3
import Testing

@testable import ZislaKit

struct SQLiteTextColumnTests {
    @Test
    func readsNullUnicodeAndSQLiteTextConversions() throws {
        var handle: OpaquePointer?
        #expect(sqlite3_open(":memory:", &handle) == SQLITE_OK)
        let database = try #require(handle)
        defer { sqlite3_close(database) }

        var statement: OpaquePointer?
        #expect(sqlite3_prepare_v2(database, "SELECT NULL, '音色 🎹', 42", -1, &statement, nil) == SQLITE_OK)
        let query = try #require(statement)
        defer { sqlite3_finalize(query) }
        #expect(sqlite3_step(query) == SQLITE_ROW)

        #expect(SQLiteTextColumn.string(from: query, at: 0) == nil)
        #expect(SQLiteTextColumn.string(from: query, at: 1) == "音色 🎹")
        #expect(SQLiteTextColumn.string(from: query, at: 2) == "42")
    }
}
