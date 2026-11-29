import ApplicationServices
import Foundation
import Testing

@testable import ZislaKit

struct BrowserTabVolumeControllerTests {
    @Test
    func movingTabAndLateResponseKeepTheLatestValueOnTheSameDocument() {
        let a = UUID()
        let b = UUID()
        var snapshot = BrowserTabVolumeSnapshot()
        snapshot.update(.init(readings: [reading(a, at: 0), reading(b, at: 1)]))
        snapshot.setVolume(0.2, for: a)
        snapshot.setVolume(0.8, for: b)
        #expect(snapshot.tabs.map(\.volume) == [0.2, 0.8])

        snapshot.setVolume(0.4, for: a)
        snapshot.update(.init(readings: [reading(b, at: 0, volume: 0.8), reading(a, at: 1, volume: 0.2)]))
        #expect(snapshot.tabs.map(\.volume) == [0.8, 0.4])
        #expect(snapshot.changes == [
            .init(window: 0, tab: 1): .init(id: a, volume: 0.4),
        ])

        snapshot.update(.init(readings: [reading(b, at: 0, volume: 0.8), reading(a, at: 1, volume: 0.4)]))
        #expect(snapshot.changes.isEmpty)
    }

    @Test
    func closedTabDoesNotTransferItsVolumeToANewTabAtTheSamePosition() {
        let closed = UUID()
        let replacement = UUID()
        var snapshot = BrowserTabVolumeSnapshot()
        snapshot.update(.init(readings: [reading(closed, at: 0)]))
        snapshot.setVolume(0, for: closed)

        snapshot.update(.init(readings: [reading(replacement, at: 0)]))
        snapshot.setVolume(0.5, for: closed)
        snapshot.setVolume(.infinity, for: replacement)
        #expect(snapshot.tabs.map(\.id) == [replacement])
        #expect(snapshot.tabs.map(\.volume) == [1])
        #expect(snapshot.changes.isEmpty)
        #expect(!snapshot.hasAttenuation)
    }

    @Test
    func aSlowTabKeepsItsPendingAdjustmentWhileOtherTabsRefresh() {
        let slow = UUID()
        let fast = UUID()
        let slowPosition = BrowserTabVolumePosition(window: 0, tab: 0)
        var snapshot = BrowserTabVolumeSnapshot()
        snapshot.update(.init(readings: [reading(slow, at: 0), reading(fast, at: 1)]))
        snapshot.setVolume(0.2, for: slow)

        snapshot.update(.init(readings: [reading(fast, at: 1)], timedOutPositions: [slowPosition]))
        #expect(snapshot.tabs.map(\.volume) == [0.2, 1])
        #expect(snapshot.changes == [slowPosition: .init(id: slow, volume: 0.2)])

        snapshot.update(.init(readings: [reading(slow, at: 0, volume: 0.2), reading(fast, at: 1)]))
        #expect(snapshot.changes.isEmpty)
        #expect(snapshot.tabs.map(\.volume) == [0.2, 1])
    }

    @Test @MainActor
    func browserEnumerationUsesTheSameAbsoluteOrdinalAsAppleScript() throws {
        let expected = try #require(NSAppleScript(source: "return a reference to every «class cwin»")?
            .executeAndReturnError(nil))
        let specifier = try BrowserTabVolumeAppleEvents.allObjectsSpecifier(of: OSType(cWindow), in: .null())
        let key = AEKeyword(keyAEKeyData)
        #expect(specifier.descriptorType == typeObjectSpecifier)
        #expect(specifier.forKeyword(key)?.descriptorType == typeAbsoluteOrdinal)
        #expect(specifier.forKeyword(key)?.data == expected.forKeyword(key)?.data)
    }

    @Test @MainActor
    func askingForAutomationIsRestrictedToExplicitConnect() async {
        let attempts = AsyncStream.makeStream(of: Bool.self)
        let changes = AsyncStream.makeStream(of: BrowserTabVolumeStatus.self)
        let controller = BrowserTabVolumeController(scan: { _, _, _, ask, _, _ in
            attempts.continuation.yield(ask)
            return .failure(.automationDenied)
        }, runningPID: { _ in 1 })
        controller.onChange = { [weak controller] in
            if let controller { changes.continuation.yield(controller.status(for: .safari)) }
        }
        #expect(controller.status(for: .safari) == .disabled)
        controller.connect(.safari)
        var calls = attempts.stream.makeAsyncIterator()
        var states = changes.stream.makeAsyncIterator()
        #expect(await calls.next() == true)
        #expect(await states.next() == .connecting)
        #expect(await states.next() == .automationDenied)
        controller.stop()
        #expect(controller.status(for: .safari) == .disabled)
        attempts.continuation.finish()
        changes.continuation.finish()
    }

    private func reading(_ id: UUID, at position: Int, volume: Double = 1) -> BrowserTabVolumeLocatedReading {
        .init(position: .init(window: 0, tab: position), tab: .init(id: id, title: "Same title", volume: volume))
    }
}
