import Darwin
import Foundation
import os
import Testing
@testable import ZislaKit

struct ScriptStatusPortActionTests {
    @Test(arguments: [
        "", "p123\n", "f5\n", "p123\nf4", "p0\nf4\n", "p123\nf4\np124\nf2\n",
        "p123\nf4\nwarning: incomplete result\n", "p123\nfcwd\n", "p123\nf-1\n",
    ])
    func rejectsMissingAmbiguousTruncatedOrUntrustedListenerOutput(_ output: String) {
        #expect(ScriptStatusPortAction.singlePID(in: Data(output.utf8)) == nil)
    }

    @Test
    func acceptsMultipleDescriptorsForOneProcess() {
        #expect(ScriptStatusPortAction.singlePID(in: Data("p123\nf4\nf5\n".utf8)) == 123)
    }

    @Test
    func ignoresOutputFromAnUnsuccessfulSystemQuery() {
        let output = CodexSessionActivityDetector.runProcessOutput(
            executableURL: URL(fileURLWithPath: "/usr/bin/printf"), arguments: ["p123\nf4\n"],
            timeout: 1, requireSuccessfulExit: true
        )
        #expect(output.flatMap { ScriptStatusPortAction.singlePID(in: $0) } == 123)
        #expect(CodexSessionActivityDetector.runProcessOutput(
            executableURL: URL(fileURLWithPath: "/usr/bin/false"), arguments: [],
            timeout: 1, requireSuccessfulExit: true
        ) == nil)
    }

    @Test
    func requiresConfirmationAndRechecksBeforeSendingOneSignal() throws {
        let calls = OSAllocatedUnfairLock(initialState: [pid_t]())
        let identity = process(pid: 123)
        let service = ScriptStatusPortAction(currentUID: 501, ownPID: 678, listeningPID: { $0 == 8080 ? 123 : nil },
                                             processIdentity: { _ in identity },
                                             sendTermination: { pid in calls.withLock { $0.append(pid) }; return true })
        let listener = try #require(service.listener(on: 8080))
        #expect(listener.pid == 123)
        #expect(listener.processName == "local-dev-server")
        #expect(calls.withLock { $0.isEmpty })
        #expect(service.terminate(listener))
        #expect(calls.withLock { $0 } == [123])
    }

    @Test
    func rejectsWrongUserPidRootSelfOrInvalidPort() {
        let otherUser = process(pid: 123, uid: 502)
        let changedUID = process(pid: 123, effectiveUID: 0)
        let wrongPID = process(pid: 124)
        for identity in [otherUser, changedUID, wrongPID] {
            let service = ScriptStatusPortAction(currentUID: 501, ownPID: 678, listeningPID: { _ in 123 },
                                                 processIdentity: { _ in identity }, sendTermination: { _ in
                                                     Issue.record("Unexpected termination")
                                                     return true
                                                 })
            #expect(service.listener(on: 8080) == nil)
        }
        let identity = process(pid: 123)
        for (user, selfPID, candidate, port): (uid_t, pid_t, pid_t, UInt16) in [
            (0, 678, 123, 8080), (501, 123, 123, 8080), (501, 678, 1, 8080), (501, 678, 123, 0),
        ] {
            let service = ScriptStatusPortAction(currentUID: user, ownPID: selfPID, listeningPID: { _ in candidate },
                                                 processIdentity: { _ in identity }, sendTermination: { _ in false })
            #expect(service.listener(on: port) == nil)
        }
    }

    @Test
    func deniesReassignedPortChangedProcessOrFailedTermination() throws {
        let original = process(pid: 123)
        let replacement = process(pid: 123, startedAtMicroseconds: original.startedAtMicroseconds + 1)
        let portOwner = OSAllocatedUnfairLock<pid_t?>(initialState: 123)
        let identities = OSAllocatedUnfairLock(initialState: [original])
        let calls = OSAllocatedUnfairLock(initialState: [pid_t]())
        let service = ScriptStatusPortAction(currentUID: 501, ownPID: 678, listeningPID: { _ in portOwner.withLock { $0 } },
                                             processIdentity: { _ in identities.withLock { $0.popLast() } },
                                             sendTermination: { pid in calls.withLock { $0.append(pid) }; return false })
        let listener = try #require(service.listener(on: 8080))
        for nextPID: pid_t? in [nil, 124] {
            portOwner.withLock { $0 = nextPID }
            #expect(!service.terminate(listener))
        }
        portOwner.withLock { $0 = 123 }
        identities.withLock { $0 = [replacement] }
        #expect(!service.terminate(listener))
        // The process changes between the fresh socket lookup and the identity read immediately before signalling.
        identities.withLock { $0 = [replacement, original] }
        #expect(!service.terminate(listener))
        #expect(calls.withLock { $0.isEmpty })

        identities.withLock { $0 = [original, original] }
        #expect(!service.terminate(listener))
        #expect(calls.withLock { $0 } == [123])
    }

    private func process(pid: pid_t, uid: uid_t = 501, effectiveUID: uid_t = 501, startedAtMicroseconds: UInt64 = 34)
        -> ScriptStatusPortAction.Identity {
        ScriptStatusPortAction.Identity(pid: pid, realUID: uid, effectiveUID: effectiveUID, savedUID: uid,
                                        startedAtSeconds: 1_800_000_000, startedAtMicroseconds: startedAtMicroseconds,
                                        executablePath: "/tmp/local-dev-server")
    }
}
