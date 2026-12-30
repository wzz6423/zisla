import Foundation
import Testing
import ZislaCore
@testable import ZislaKit
@testable import Zisla

@Suite(.serialized)
@MainActor
struct AgentChatSessionStreamingStopTests {
    private static let sampleModel = AgentChatModel(
        reference: .local(UUID()),
        name: "qwen-stop-test",
        endpoint: "http://127.0.0.1:11434/v1",
        accountID: nil,
        protocolKind: .openAICompatible
    )

    @MainActor
    private final class Gate {
        private var waiters: [CheckedContinuation<Void, Never>] = []
        private var isOpen = false

        func open() {
            guard !isOpen else { return }
            isOpen = true
            let pending = waiters
            waiters.removeAll()
            for waiter in pending {
                waiter.resume()
            }
        }

        func wait() async {
            if isOpen { return }
            await withCheckedContinuation { waiters.append($0) }
        }
    }

    @MainActor
    private final class ResponseGate {
        private var continuation: CheckedContinuation<AIChatResponse, Never>?
        private var pending: AIChatResponse?

        func resume(returning response: AIChatResponse) {
            if let continuation {
                self.continuation = nil
                continuation.resume(returning: response)
            } else {
                pending = response
            }
        }

        func wait() async -> AIChatResponse {
            if let pending {
                self.pending = nil
                return pending
            }
            return await withCheckedContinuation { continuation = $0 }
        }
    }

    private func waitUntil(
        timeout: Duration = .seconds(2),
        _ condition: @MainActor () -> Bool
    ) async -> Bool {
        let deadline = ContinuousClock.now + timeout
        while ContinuousClock.now < deadline {
            if condition() { return true }
            try? await Task.sleep(for: .milliseconds(10))
        }
        return condition()
    }

    @Test
    func stopDuringBufferedReasoningFlushDoesNotCrashOrMutateState() async {
        let session = AgentChatSession(model: Self.sampleModel)
        session.draft = "First question"

        let started = Gate()
        let finishStream = ResponseGate()
        var emitReasoning: (@Sendable (String) -> Void)?
        var emitContent: (@Sendable (String) -> Void)?

        session.send(
            locale: AppLanguage.english.locale,
            complete: { _, _, _, _ in
                Issue.record("Expected streamComplete")
                return AIChatResponse(content: "")
            },
            createNote: { _ in false },
            streamComplete: { _, _, _, _, onReasoning, onContent in
                emitReasoning = onReasoning
                emitContent = onContent
                onReasoning("buffered before stop")
                onContent("partial before stop")
                started.open()
                return await finishStream.wait()
            }
        )

        let firstRun = session.run
        await started.wait()

        // Stop before the 40 ms flush task ticks so the turn is removed while deltas are buffered.
        session.stop()
        #expect(session.turns.isEmpty)
        #expect(session.streamingReasoning.isEmpty)
        #expect(session.streamingAnswer.isEmpty)
        #expect(session.draft == "First question")
        #expect(session.run == nil)
        #expect(session.canSend)

        // Emit more deltas after stop and allow multiple 40 ms flush intervals to pass.
        emitReasoning?("buffered after stop")
        emitContent?("partial after stop")
        try? await Task.sleep(for: .milliseconds(150))

        #expect(session.turns.isEmpty)
        #expect(session.streamingReasoning.isEmpty)
        #expect(session.streamingAnswer.isEmpty)

        finishStream.resume(returning: AIChatResponse(content: "late final", reasoning: "late reasoning"))
        await firstRun?.value

        #expect(session.turns.isEmpty)
        #expect(session.streamingReasoning.isEmpty)
        #expect(session.streamingAnswer.isEmpty)
        #expect(session.draft == "First question")
        #expect(session.run == nil)
        #expect(session.canSend)
    }

    @Test
    func stopRightAsStreamFinishesNormallyDoesNotCrashOrMutateState() async {
        let session = AgentChatSession(model: Self.sampleModel)
        session.draft = "Race at finish"

        let started = Gate()
        let finishStream = ResponseGate()

        session.send(
            locale: AppLanguage.english.locale,
            complete: { _, _, _, _ in
                Issue.record("Expected streamComplete")
                return AIChatResponse(content: "")
            },
            createNote: { _ in false },
            streamComplete: { _, _, _, _, onReasoning, onContent in
                onReasoning("final buffered reasoning")
                onContent("final buffered answer")
                started.open()
                return await finishStream.wait()
            }
        )

        let firstRun = session.run
        await started.wait()

        // Stop and immediately release streamComplete in the same main-actor turn so post-stream
        // flushDeltas runs before any 40 ms timer tick.
        session.stop()
        finishStream.resume(returning: AIChatResponse(
            content: "final buffered answer",
            reasoning: "final buffered reasoning"
        ))
        await firstRun?.value

        #expect(session.turns.isEmpty)
        #expect(session.streamingReasoning.isEmpty)
        #expect(session.streamingAnswer.isEmpty)
        #expect(session.draft == "Race at finish")
        #expect(session.run == nil)
        #expect(session.canSend)
    }

    @Test
    func stopFollowedByImmediateSecondSendIsolatesSecondTurn() async throws {
        let session = AgentChatSession(model: Self.sampleModel)
        session.draft = "First prompt"

        let firstStarted = Gate()
        let firstFinish = ResponseGate()
        var firstOnReasoning: (@Sendable (String) -> Void)?
        var firstOnContent: (@Sendable (String) -> Void)?

        session.send(
            locale: AppLanguage.english.locale,
            complete: { _, _, _, _ in
                Issue.record("Expected streamComplete")
                return AIChatResponse(content: "")
            },
            createNote: { _ in false },
            streamComplete: { _, _, _, _, onReasoning, onContent in
                firstOnReasoning = onReasoning
                firstOnContent = onContent
                onReasoning("stale pre-stop reasoning")
                onContent("stale pre-stop answer")
                firstStarted.open()
                return await firstFinish.wait()
            }
        )

        let firstRun = session.run
        await firstStarted.wait()

        session.stop()
        #expect(session.turns.isEmpty)
        #expect(session.canSend)

        let secondStarted = Gate()
        let secondFinish = ResponseGate()

        session.draft = "Second prompt"
        session.send(
            locale: AppLanguage.english.locale,
            complete: { _, _, _, _ in
                Issue.record("Expected streamComplete")
                return AIChatResponse(content: "")
            },
            createNote: { _ in false },
            streamComplete: { _, _, _, _, onReasoning, onContent in
                onReasoning("second reasoning")
                onContent("second answer")
                secondStarted.open()
                return await secondFinish.wait()
            }
        )

        let secondRun = session.run
        session.draft = "Follow up"
        await secondStarted.wait()
        let secondTurnID = try #require(session.turns.first?.id)

        let secondFlushed = await waitUntil {
            session.streamingReasoning == "second reasoning" && session.streamingAnswer == "second answer"
        }
        #expect(secondFlushed)

        // Push late deltas from the cancelled first stream and wait across multiple flush ticks.
        firstOnReasoning?("stale late reasoning")
        firstOnContent?("stale late answer")
        try? await Task.sleep(for: .milliseconds(150))

        firstFinish.resume(returning: AIChatResponse(
            content: "stale final answer",
            reasoning: "stale final reasoning"
        ))
        await firstRun?.value

        #expect(session.turns.count == 1)
        #expect(session.turns[0].id == secondTurnID)
        #expect(session.turns[0].question == "Second prompt")
        #expect(session.turns[0].answer == nil)
        #expect(session.turns[0].failure == nil)
        #expect(session.turns[0].finishedAt == nil)
        #expect(session.turns[0].activities.count == 1)
        #expect(session.turns[0].activities[0].text == "second reasoning")
        #expect(session.streamingReasoning == "second reasoning")
        #expect(session.streamingAnswer == "second answer")
        #expect(session.run != nil)
        #expect(!session.canSend)

        secondFinish.resume(returning: AIChatResponse(
            content: "second final answer",
            reasoning: "second reasoning"
        ))
        await secondRun?.value

        #expect(session.turns.count == 1)
        #expect(session.turns[0].id == secondTurnID)
        #expect(session.turns[0].answer == "second final answer")
        #expect(session.turns[0].failure == nil)
        #expect(session.turns[0].finishedAt != nil)
        #expect(session.turns[0].activities.count == 1)
        #expect(session.turns[0].activities[0].text == "second reasoning")
        #expect(session.turns[0].activities[0].finishedAt != nil)
        #expect(session.streamingReasoning.isEmpty)
        #expect(session.streamingAnswer.isEmpty)
        #expect(session.run == nil)
        #expect(session.canSend)
    }

    @Test
    func stopDuringSecondRoundAfterToolResultDoesNotAppendLateReasoning() async throws {
        let session = AgentChatSession(model: Self.sampleModel)
        session.draft = "Check UTC then continue"

        let roundTwoStarted = Gate()
        let roundTwoFinish = ResponseGate()
        var round = 0
        var roundTwoReasoning: (@Sendable (String) -> Void)?

        session.send(
            locale: AppLanguage.english.locale,
            complete: { _, _, _, _ in
                Issue.record("Expected streamComplete")
                return AIChatResponse(content: "")
            },
            createNote: { _ in false },
            streamComplete: { _, _, _, _, onReasoning, _ in
                round += 1
                if round == 1 {
                    let call = try AIChatTools.Call(
                        id: "time-stop-1",
                        name: AIChatTools.Name.currentTime.rawValue,
                        arguments: ["input": "UTC"]
                    )
                    return AIChatResponse(content: "", toolCalls: [call])
                }
                roundTwoReasoning = onReasoning
                onReasoning("round two buffered reasoning")
                roundTwoStarted.open()
                return await roundTwoFinish.wait()
            }
        )

        let firstRun = session.run
        await roundTwoStarted.wait()

        session.stop()
        let stoppedTurn = try #require(session.turns.last)
        let stoppedAt = try #require(stoppedTurn.finishedAt)
        let activityCountAtStop = stoppedTurn.activities.count
        #expect(stoppedTurn.failure == .stopped)
        #expect(stoppedTurn.results.count == 1)

        roundTwoReasoning?("round two late reasoning")
        try? await Task.sleep(for: .milliseconds(150))
        roundTwoFinish.resume(returning: AIChatResponse(
            content: "should not appear",
            reasoning: "round two final reasoning"
        ))
        await firstRun?.value

        #expect(session.turns.count == 1)
        #expect(session.turns[0].failure == .stopped)
        #expect(session.turns[0].finishedAt == stoppedAt)
        #expect(session.turns[0].answer == nil)
        #expect(session.turns[0].activities.count == activityCountAtStop)
        #expect(!session.turns[0].activities.contains { $0.text.contains("round two") })
        #expect(session.streamingReasoning.isEmpty)
        #expect(session.streamingAnswer.isEmpty)
        #expect(session.run == nil)
    }

    @Test
    func normalStreamingFlushesReasoningAndFinalAnswer() async throws {
        let session = AgentChatSession(model: Self.sampleModel)
        session.draft = "Normal prompt"

        let finishStream = ResponseGate()
        let liveFlushed = Gate()
        var emitReasoning: (@Sendable (String) -> Void)?
        var emitContent: (@Sendable (String) -> Void)?

        session.send(
            locale: AppLanguage.english.locale,
            complete: { _, _, _, _ in
                Issue.record("Expected streamComplete")
                return AIChatResponse(content: "")
            },
            createNote: { _ in false },
            streamComplete: { _, _, _, _, onReasoning, onContent in
                emitReasoning = onReasoning
                emitContent = onContent
                onReasoning("step 1 ")
                onContent("hel")
                liveFlushed.open()
                return await finishStream.wait()
            }
        )

        let activeRun = session.run
        await liveFlushed.wait()

        let flushedMidStream = await waitUntil {
            session.streamingReasoning == "step 1 " && session.streamingAnswer == "hel"
        }
        #expect(flushedMidStream)

        emitReasoning?("step 2")
        emitContent?("lo")
        finishStream.resume(returning: AIChatResponse(
            content: "hello",
            reasoning: "step 1 step 2"
        ))
        await activeRun?.value

        #expect(session.turns.count == 1)
        let turn = try #require(session.turns.first)
        #expect(turn.answer == "hello")
        #expect(turn.failure == nil)
        #expect(turn.finishedAt != nil)
        #expect(turn.activities.count == 1)
        #expect(turn.activities[0].kind == .reasoning)
        #expect(turn.activities[0].text == "step 1 step 2")
        #expect(turn.activities[0].finishedAt != nil)
        #expect(session.streamingReasoning.isEmpty)
        #expect(session.streamingAnswer.isEmpty)
        #expect(session.run == nil)
        session.draft = "Next prompt"
        #expect(session.canSend)
    }
}
