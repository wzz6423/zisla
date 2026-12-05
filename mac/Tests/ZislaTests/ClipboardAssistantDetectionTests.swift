import Foundation
import Testing
import ZislaCore
import ZislaKit

@testable import Zisla

@MainActor
struct ClipboardAssistantDetectionTests {
    enum RequestChange: CaseIterable {
        case cancelled
        case settingsChanged
        case clipboardChanged
    }

    @Test(arguments: RequestChange.allCases, [false, true])
    func staleLookupCannotPresentEitherAFallbackOrAMatch(change: RequestChange, findsMatch: Bool) async {
        let gate = LookupGate()
        let context = RequestContext()
        let settings = context.settings
        let changeCount = context.changeCount
        let initial = ClipboardAssistantDetection(kind: .text, title: "old query")
        var presented: [ClipboardAssistantDetection] = []
        let task = Task {
            await AppModel.presentClipboardAssistantDetection(
                initial,
                content: .text("old query"),
                enabledKinds: [.text, .savedContentMatch],
                lookup: { await gate.lookup($0) },
                isCurrent: { context.settings == settings && context.changeCount == changeCount },
                present: {
                    presented.append($0)
                    return .presented
                }
            )
        }
        await gate.waitUntilStarted()
        #expect(presented.isEmpty)

        switch change {
        case .cancelled: task.cancel()
        case .settingsChanged: context.settings.clipboardAssistantEnabled = false
        case .clipboardChanged: context.changeCount += 1
        }
        gate.finish(with: findsMatch ? Self.match : nil)

        #expect(await task.value == .ignored)
        #expect(presented.isEmpty, "A stale lookup must not display its original text or a saved-content match")
    }

    @Test(arguments: [false, true], [false, true])
    func currentLookupPreservesMatchesFallbacksAndUnavailableResults(hasInitialDetection: Bool, findsMatch: Bool) async {
        let gate = LookupGate()
        let initial = hasInitialDetection ? ClipboardAssistantDetection(kind: .text, title: "query") : nil
        var presented: [ClipboardAssistantDetection] = []
        let task = Task {
            await AppModel.presentClipboardAssistantDetection(
                initial,
                content: .text("  query  \n"),
                enabledKinds: [.text, .savedContentMatch],
                lookup: { await gate.lookup($0) },
                isCurrent: { true },
                present: {
                    presented.append($0)
                    return .presented
                }
            )
        }
        await gate.waitUntilStarted()
        #expect(presented.isEmpty)
        #expect(gate.query == "  query  \n")
        gate.finish(with: findsMatch ? Self.match : nil)

        let outcome = await task.value
        if findsMatch {
            #expect(outcome == .presented)
            #expect(presented.count == 1)
            #expect(presented.first?.kind == .savedContentMatch)
            #expect(presented.first?.fullContent == Self.match.content)
            #expect(presented.first?.actions == [.copyText(Self.match.content), .search("query"), .translate("query")])
        } else if let initial {
            #expect(outcome == .presented)
            #expect(presented == [initial])
        } else {
            #expect(outcome == .unavailable)
            #expect(presented.isEmpty)
        }
    }

    @Test
    func disabledSavedContentLookupStillUsesThePresenterOutcome() async {
        let initial = ClipboardAssistantDetection(kind: .text, title: "query")
        var presented: [ClipboardAssistantDetection] = []
        let outcome = await AppModel.presentClipboardAssistantDetection(
            initial,
            content: .text("query"),
            enabledKinds: [.text],
            lookup: { _ in
                Issue.record("Disabled saved-content matching must not query stored content")
                return nil
            },
            isCurrent: { true },
            present: {
                presented.append($0)
                return .unavailable
            }
        )

        #expect(outcome == .unavailable)
        #expect(presented == [initial])
    }

    private static let match = ClipboardAssistantSavedContentMatch(
        source: .clipboardHistory,
        content: "Saved query content"
    )

    @MainActor
    private final class RequestContext {
        var settings = FeatureSettings.default
        var changeCount = 1
    }

    @MainActor
    private final class LookupGate {
        private(set) var query: String?
        private var continuation: CheckedContinuation<ClipboardAssistantSavedContentMatch?, Never>?
        private var started: CheckedContinuation<Void, Never>?

        func lookup(_ query: String) async -> ClipboardAssistantSavedContentMatch? {
            self.query = query
            started?.resume()
            started = nil
            return await withCheckedContinuation { continuation = $0 }
        }

        func waitUntilStarted() async {
            if query != nil { return }
            await withCheckedContinuation { started = $0 }
        }

        func finish(with match: ClipboardAssistantSavedContentMatch?) {
            continuation?.resume(returning: match)
            continuation = nil
        }
    }
}
