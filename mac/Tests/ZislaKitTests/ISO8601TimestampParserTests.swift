import Foundation
import Testing

@testable import ZislaKit

struct ISO8601TimestampParserTests {
    @Test
    func parsesFractionalAndWholeSecondTimestamps() throws {
        let fractional = try #require(ISO8601TimestampParser.parse("2033-05-18T03:33:20.125Z"))
        let whole = try #require(ISO8601TimestampParser.parse("2033-05-18T03:33:20Z"))

        #expect(fractional == Date(timeIntervalSince1970: 2_000_000_000.125))
        #expect(whole == Date(timeIntervalSince1970: 2_000_000_000))
    }

    @Test
    func returnsNilForInvalidTimestamp() {
        #expect(ISO8601TimestampParser.parse("not a timestamp") == nil)
        #expect(ISO8601TimestampParser.parse(["timestamp": 1]) == nil)
    }

    @Test
    func parsesEpochSecondsAndMillisecondsAtTheExistingBoundary() throws {
        let seconds = try #require(ISO8601TimestampParser.parse(NSNumber(value: 1_000_000_000_000)))
        let milliseconds = try #require(ISO8601TimestampParser.parse(NSNumber(value: 1_000_000_000_001)))

        #expect(seconds == Date(timeIntervalSince1970: 1_000_000_000_000))
        #expect(milliseconds == Date(timeIntervalSince1970: 1_000_000_000.001))
    }
}
