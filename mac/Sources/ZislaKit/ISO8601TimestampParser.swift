import Foundation

enum ISO8601TimestampParser {
    private static let fractionalSeconds = Date.ISO8601FormatStyle(includingFractionalSeconds: true)
    private static let wholeSeconds = Date.ISO8601FormatStyle()

    static func parse(_ value: String) -> Date? {
        if let date = try? fractionalSeconds.parse(value) {
            return date
        }
        return try? wholeSeconds.parse(value)
    }

    static func parse(_ value: Any?) -> Date? {
        if let string = value as? String {
            return parse(string)
        }
        guard let number = value as? NSNumber else { return nil }
        let timestamp = number.doubleValue
        return Date(timeIntervalSince1970: timestamp > 1_000_000_000_000 ? timestamp / 1_000 : timestamp)
    }
}
