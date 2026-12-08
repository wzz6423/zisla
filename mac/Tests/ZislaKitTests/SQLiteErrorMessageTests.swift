import SQLite3
import Testing

@testable import ZislaKit

struct SQLiteErrorMessageTests {
    @Test
    func usesFallbackWhenDatabaseIsUnavailable() {
        #expect(SQLiteErrorMessage.string(for: nil, fallback: "database unavailable") == "database unavailable")
    }

    @Test
    func returnsTheSQLiteErrorForARealQueryFailure() throws {
        var handle: OpaquePointer?
        #expect(sqlite3_open(":memory:", &handle) == SQLITE_OK)
        let database = try #require(handle)
        defer { sqlite3_close(database) }

        #expect(sqlite3_exec(database, "SELECT * FROM missing_table", nil, nil, nil) == SQLITE_ERROR)
        let expected = String(cString: sqlite3_errmsg(database))
        #expect(SQLiteErrorMessage.string(for: database, fallback: "query failed") == expected)
    }
}
