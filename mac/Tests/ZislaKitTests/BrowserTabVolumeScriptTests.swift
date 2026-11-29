import Foundation
import JavaScriptCore
import Testing

@testable import ZislaKit

struct BrowserTabVolumeScriptTests {
    @Test
    func commandsChangeOnlyTheMatchingDocumentAndKeepThePlayersOwnVolume() throws {
        let session = UUID()
        let first = try page(title: "Same title", volume: 0.5)
        let second = try page(title: "Same title", volume: 0.75)
        let a = try #require(try apply(session, to: first))
        let b = try #require(try apply(session, to: second))
        #expect(a.id != b.id)

        // A tab index can now point to another document after a reorder.
        _ = try apply(session, to: second, id: a.id, volume: 0.2)
        #expect(second.evaluateScript("player.volume").toDouble() == 0.75)

        let adjustedA = try apply(session, to: first, id: a.id, volume: 0.2)
        let adjustedB = try apply(session, to: second, id: b.id, volume: 0.8)
        #expect(adjustedA?.volume == 0.2)
        #expect(adjustedB?.volume == 0.8)
        #expect(first.evaluateScript("player.volume").toDouble() == 0.1)
        #expect(abs(second.evaluateScript("player.volume").toDouble() - 0.6) < 0.0001)

        _ = try apply(session, to: first, release: true)
        #expect(first.evaluateScript("player.volume").toDouble() == 0.5)
        #expect(abs(second.evaluateScript("player.volume").toDouble() - 0.6) < 0.0001)
    }

    @Test
    func zeroGainStaysControllableAndPausedPlaybackKeepsItsPreference() throws {
        let session = UUID()
        let context = try page(title: "Player", volume: 0.5)
        let initial = try #require(try apply(session, to: context))

        let muted = try apply(session, to: context, id: initial.id, volume: 0)
        #expect(muted?.title == "Player")
        #expect(context.evaluateScript("player.volume").toDouble() == 0)
        context.evaluateScript("player.paused = true")
        let paused = try apply(session, to: context)
        #expect(paused?.id == initial.id)
        #expect(paused?.title == nil)
        #expect(context.evaluateScript("player.volume").toDouble() == 0.5)
        context.evaluateScript("player.paused = false")
        #expect(try apply(session, to: context)?.volume == 0)
        #expect(context.evaluateScript("player.volume").toDouble() == 0)

        context.evaluateScript("expiry()")
        #expect(context.evaluateScript("player.volume").toDouble() == 0.5)
    }

    @Test
    func skipsSilentMediaAndDoesNotUndoAChangeMadeByThePage() throws {
        let session = UUID()
        let context = try page(title: "Video", volume: 1)
        context.evaluateScript("player.localName = 'video'; player.paused = true")
        #expect(try apply(session, to: context) == nil)
        context.evaluateScript("player.paused = false")
        #expect(try apply(session, to: context) == nil)
        context.evaluateScript("player.audioTracks = [{}]; player.muted = true")
        #expect(try apply(session, to: context) == nil)
        context.evaluateScript("player.muted = false")
        let initial = try #require(try apply(session, to: context))
        _ = try apply(session, to: context, id: initial.id, volume: 0.2)
        context.evaluateScript("player.volume = 0.4")
        _ = try apply(session, to: context, release: true)
        #expect(context.evaluateScript("player.volume").toDouble() == 0.4)
    }

    private func page(title: String, volume: Double) throws -> JSContext {
        let context = try #require(JSContext())
        context.evaluateScript("""
        var window = globalThis;
        var expiry;
        var setTimeout = callback => { expiry = callback; };
        var clearTimeout = () => { expiry = undefined; };
        var player = { localName: 'audio', paused: false, ended: false, muted: false, readyState: 4, volume: \(volume) };
        var document = {
            title: '\(title)',
            querySelectorAll: selector => selector === 'audio,video' ? [player] : [],
        };
        """)
        return context
    }

    private func apply(
        _ session: UUID, to context: JSContext, id: UUID? = nil, volume: Double? = nil, release: Bool = false
    ) throws -> BrowserTabVolumeReading? {
        let source = try BrowserTabVolumeJavaScript.source(session: session, id: id, volume: volume, release: release)
        let output = try #require(context.evaluateScript(source).toString())
        try #require(context.exception == nil)
        return try JSONDecoder().decode(BrowserTabVolumeReading?.self, from: Data(output.utf8))
    }
}
