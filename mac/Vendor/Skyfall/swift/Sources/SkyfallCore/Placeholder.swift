/// The error type every fallible step throws — the Rust reference uses
/// `anyhow`, whose `Display` shows only the outermost context.
public struct SkyfallError: Error, CustomStringConvertible {
    public var description: String

    public init(_ message: String) {
        self.description = message
    }
}
