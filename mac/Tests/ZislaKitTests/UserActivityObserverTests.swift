import Testing
@testable import ZislaKit

@MainActor
struct UserActivityObserverTests {
    @Test
    func subscribersShareOneMonitorAndTheLastCancellationRejectsOldEvents() throws {
        var handlers: [() -> Void] = []
        var stops = 0
        let observer = UserActivityObserver { callback in
            handlers.append(callback)
            return { stops += 1 }
        }
        var first = 0
        var second = 0
        let cancelFirst = observer.observe { first += 1 }
        let cancelSecond = observer.observe { second += 1 }
        #expect(handlers.count == 1)
        handlers[0]()
        #expect(first == 1 && second == 1)
        cancelFirst()
        handlers[0]()
        #expect(first == 1 && second == 2)
        #expect(stops == 0)
        cancelSecond()
        #expect(stops == 1)
        let cancelRestarted = observer.observe { first += 1 }
        #expect(handlers.count == 2)
        handlers[0]()
        #expect(first == 1)
        handlers[1]()
        #expect(first == 2)
        cancelRestarted()
        #expect(stops == 2)
    }

    @Test
    func deinitializationRemovesMonitoringWithoutAnEvent() {
        var stops = 0
        var observer: UserActivityObserver? = UserActivityObserver { _ in { stops += 1 } }
        let cancel = observer?.observe {}
        weak var retained = observer
        observer = nil
        #expect(retained == nil)
        #expect(stops == 1)
        cancel?()
        #expect(stops == 1)
    }
}
