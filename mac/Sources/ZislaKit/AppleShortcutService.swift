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
    enum Failure: LocalizedError {
        case list
        case run

        var errorDescription: String? {
            switch self {
            case .list: AppLocalization.text("无法读取 Apple 快捷指令")
            case .run: AppLocalization.text("无法运行 Apple 快捷指令")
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
                maximumErrorBytes: 0
            )
        }
    }

    init(runner: @escaping Runner) {
        self.runner = runner
    }

    public func list() async throws -> [AppleShortcut] {
        let data = try await execute(["list", "--show-identifiers"], timeout: 5, outputLimit: 1_048_576, failure: .list)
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
        _ = try await execute(["run", shortcut.id.uuidString], timeout: 300, outputLimit: 0, failure: .run)
    }

    private func execute(
        _ arguments: [String], timeout: TimeInterval, outputLimit: Int, failure: Failure
    ) async throws -> Data {
        let output: AIAgentProcessOutput
        do {
            output = try await runner(arguments, timeout, outputLimit)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw failure
        }
        guard !output.didTimeout, output.status == 0 else { throw failure }
        return output.standardOutput
    }
}
