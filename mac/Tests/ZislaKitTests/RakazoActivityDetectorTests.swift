import Darwin
import Foundation
import Testing

@testable import ZislaCore
@testable import ZislaKit

struct RakazoActivityDetectorTests {
    private let runningRows = Data("""
    {"id":"bot-a","name":"Research","model":"gpt-6.1-terra","startedAt":1764633600,"updatedAt":1764633700}
    {"id":"bot-b","name":"Build","model":null,"startedAt":1764633500,"updatedAt":1764633650}
    """.utf8)

    @Test
    func publishesRunningBotsUnderPiWithTheirRakazoSource() throws {
        let detector = RakazoActivityDetector(isWorkerRunning: { true }, readOnline: { _ in runningRows })

        let tasks = try detector.activeTasks()

        #expect(tasks.map(\.id) == ["rakazo-bot-bot-a", "rakazo-bot-bot-b"])
        let task = try #require(tasks.first)
        #expect(task.title == "Rakazo · Research")
        #expect(task.detail == "gpt-6.1-terra")
        #expect(task.provider == .pi)
        #expect(task.status == .running)
        #expect(task.startedAt == Date(timeIntervalSince1970: 1_764_633_600))
        #expect(task.updatedAt == Date(timeIntervalSince1970: 1_764_633_700))
        #expect(task.progress == nil)
        #expect(tasks.last?.detail == nil)
    }

    @Test
    func clearsRunningBotsWhenTheNativeWorkerStopsEvenIfTheDatabaseIsAvailable() throws {
        var workerRunning = true
        let detector = RakazoActivityDetector(isWorkerRunning: { workerRunning }, readOnline: { _ in
            #expect(workerRunning)
            return runningRows
        })

        #expect(try detector.activeTasks().count == 2)
        workerRunning = false
        #expect(try detector.activeTasks().isEmpty)
    }

    @Test
    func clearsFinishedBotsAndHandlesAnOfflineDatabase() throws {
        var rows: Data? = runningRows
        let detector = RakazoActivityDetector(isWorkerRunning: { true }, readOnline: { _ in rows })

        #expect(try detector.activeTasks().count == 2)
        rows = Data()
        #expect(try detector.activeTasks().isEmpty)
        rows = nil
        #expect(try detector.activeTasks().isEmpty)
    }

    @Test
    func reportsUnavailableOrTruncatedReadsAndRecoversOnTheNextSnapshot() throws {
        var rows = runningRows
        var timedOut = false
        let detector = RakazoActivityDetector(isWorkerRunning: { true }, readOnline: { _ in
            if timedOut { throw CocoaError(.fileReadUnknown) }
            return rows
        })

        #expect(try detector.activeTasks().count == 2)
        timedOut = true
        #expect(throws: CocoaError.self) { try detector.activeTasks() }
        timedOut = false
        rows.append(Data("\n{".utf8))
        #expect(throws: DecodingError.self) { try detector.activeTasks() }
        rows = runningRows
        #expect(try detector.activeTasks().count == 2)
    }

    @Test
    func rejectsUnsafeOrInvalidWorkerPIDFiles() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let pidFile = root.appendingPathComponent("worker.pid")
        let alias = root.appendingPathComponent("alias.pid")
        let pipe = root.appendingPathComponent("pipe.pid")
        #expect(RakazoActivityDetector.readWorkerPID(at: pidFile) == nil)

        for invalid in ["", "1\n", "-3\n", "3142" + String(repeating: " ", count: 28) + "extra", "42worker\n"] {
            try Data(invalid.utf8).write(to: pidFile)
            #expect(RakazoActivityDetector.readWorkerPID(at: pidFile) == nil)
        }
        try Data("3142\n".utf8).write(to: pidFile)
        #expect(RakazoActivityDetector.readWorkerPID(at: pidFile) == 3142)
        try FileManager.default.createSymbolicLink(at: alias, withDestinationURL: pidFile)
        #expect(RakazoActivityDetector.readWorkerPID(at: alias) == nil)
        try #require(mkfifo(pipe.path, S_IRUSR | S_IWUSR) == 0)
        #expect(RakazoActivityDetector.readWorkerPID(at: pipe) == nil)
    }
}
