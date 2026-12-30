import Foundation
import ZislaCore

public struct AppleShortcut: Identifiable, Hashable, Sendable {
    public let id: UUID
    public let name: String

    public init(id: UUID, name: String) {
        self.id = id
        self.name = name
    }
}

public struct AppleShortcutService: Sendable {
    static let maximumErrorBytes = 4096
    static let maximumErrorMessageLength = 200

    enum Failure: LocalizedError, Equatable {
        case list(detail: String? = nil)
        case run(detail: String? = nil)

        var errorDescription: String? {
            let base = switch self {
            case .list: AppLocalization.text("无法读取 Apple 快捷指令")
            case .run: AppLocalization.text("无法运行 Apple 快捷指令")
            }
            guard let detail else { return base }
            return "\(base): \(detail)"
        }

        private var detail: String? {
            switch self {
            case let .list(detail), let .run(detail): detail
            }
        }
    }

    typealias Runner = @Sendable ([String], TimeInterval, Int) async throws -> AIAgentProcessOutput
    private let runner: Runner

    public init() {
        self.init { arguments, timeout, outputLimit in
            try await AIAgentProcessRunner.run(
                executableURL: URL(fileURLWithPath: "/usr/bin/shortcuts"),
                arguments: arguments,
                standardInput: Data(),
                timeout: timeout,
                maximumOutputBytes: outputLimit,
                maximumErrorBytes: Self.maximumErrorBytes
            )
        }
    }

    init(runner: @escaping Runner) {
        self.runner = runner
    }

    public func list() async throws -> [AppleShortcut] {
        let data = try await execute(
            ["list", "--show-identifiers"],
            timeout: 5,
            outputLimit: 1_048_576,
            makeFailure: { .list(detail: $0) }
        )
        var seen: Set<UUID> = []
        return String(decoding: data, as: UTF8.self).split(whereSeparator: \.isNewline).compactMap { line in
            guard line.last == ")",
                  let delimiter = line.range(of: " (", options: .backwards),
                  let id = UUID(uuidString: String(line[delimiter.upperBound..<line.index(before: line.endIndex)]))
            else { return nil }
            let name = String(line[..<delimiter.lowerBound])
            guard !name.trimmingCharacters(in: .whitespaces).isEmpty, seen.insert(id).inserted else { return nil }
            return AppleShortcut(id: id, name: name)
        }
    }

    public func run(_ shortcut: AppleShortcut) async throws {
        _ = try await execute(
            ["run", shortcut.id.uuidString],
            timeout: 300,
            outputLimit: 0,
            makeFailure: { .run(detail: $0) }
        )
    }

    private func execute(
        _ arguments: [String],
        timeout: TimeInterval,
        outputLimit: Int,
        makeFailure: (String?) -> Failure
    ) async throws -> Data {
        let output: AIAgentProcessOutput
        do {
            output = try await runner(arguments, timeout, outputLimit)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw makeFailure(nil)
        }
        guard !output.didTimeout else { throw makeFailure(nil) }
        guard output.status == 0 else {
            throw makeFailure(Self.sanitizedErrorDetail(from: output.standardError))
        }
        return output.standardOutput
    }

    static func sanitizedErrorDetail(from rawError: String) -> String? {
        // Strip non-whitespace control characters before collapsing whitespace so stderr stays single-line and safe in UI banners.
        let cleanedScalars = rawError.unicodeScalars.filter { scalar in
            (scalar.value >= 0x20 && scalar.value != 0x7F)
                || scalar == "\n" || scalar == "\r" || scalar == "\t"
        }
        let collapsed = String(String.UnicodeScalarView(cleanedScalars))
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        guard !collapsed.isEmpty else { return nil }
        guard collapsed.count > maximumErrorMessageLength else { return collapsed }
        return String(collapsed.prefix(maximumErrorMessageLength)) + "…"
    }
}
