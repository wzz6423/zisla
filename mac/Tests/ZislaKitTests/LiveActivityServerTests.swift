import Darwin
import Foundation
import os
import Testing
import ZislaCore
@testable import ZislaKit

struct LiveActivityServerTests {
    private func makeShortTempDir() throws -> URL {
        // macOS AF_UNIX sun_path is capped at 104 bytes.
        let path = "/tmp/zl-\(UUID().uuidString.prefix(8))"
        let url = URL(fileURLWithPath: path, isDirectory: true)
        try FileManager.default.createDirectory(
            at: url,
            withIntermediateDirectories: true,
            attributes: [.posixPermissions: NSNumber(value: 0o700)]
        )
        return url
    }

    @Test(.timeLimit(.minutes(1))) @MainActor
    func unixSocketEnforcesPermissionsRejectsSymlinksAndHandlesCRUDAndShutdown() async throws {
        let dir = try makeShortTempDir()
        defer { try? FileManager.default.removeItem(at: dir) }

        var observed: [[LiveActivityRecord]] = []
        let server = LiveActivityServer(
            directoryURL: dir,
            defaultHTTPPort: 0,
            rateLimitRequests: 20,
            rateLimitWindowSeconds: 10,
            onActivitiesChanged: { observed.append($0) }
        )
        #expect(!server.httpEnabled)
        #expect(server.start())
        #expect(server.isSocketRunning)
        #expect(!server.isHTTPRunning)

        let files = FileManager.default
        let socketAttrs = try files.attributesOfItem(atPath: server.socketURL.path)
        #expect((socketAttrs[.posixPermissions] as? NSNumber)?.intValue == 0o600)
        // Token file creation is deferred until HTTP API is enabled or explicitly rotated.
        #expect(!files.fileExists(atPath: server.tokenURL.path))
        #expect(server.bearerToken.isEmpty)

        let payload = LiveActivityPayload(
            id: "build-1",
            source: "ci",
            title: "CI Build",
            subtitle: "macOS",
            value: "42%",
            symbol: "hammer.fill",
            progress: 0.42,
            tone: .info,
            ttlSeconds: 300,
            priority: 5,
            showInCollapsed: true,
            actionURL: "https://github.com/example/repo"
        )
        guard case let .response(pushResp) = LiveActivitySocketClient.send(
            LiveActivityRequest(command: .push, payload: payload),
            socketURL: server.socketURL
        ) else {
            Issue.record("Expected push response")
            return
        }
        #expect(pushResp.ok)
        #expect(pushResp.activity?.id == "build-1")

        let updated = LiveActivityPayload(
            id: "build-1", source: "ci", title: "CI Build", value: "100%", progress: 1.0, tone: .success
        )
        guard case let .response(updateResp) = LiveActivitySocketClient.send(
            LiveActivityRequest(command: .update, payload: updated),
            socketURL: server.socketURL
        ) else {
            Issue.record("Expected update response")
            return
        }
        #expect(updateResp.ok)
        #expect(updateResp.activity?.payload.value == "100%")

        guard case let .response(listResp) = LiveActivitySocketClient.send(
            LiveActivityRequest(command: .list),
            socketURL: server.socketURL
        ) else {
            Issue.record("Expected list response")
            return
        }
        #expect(listResp.ok)
        #expect(listResp.activities?.map(\.id) == ["build-1"])

        // Reject oversized raw payload on the socket.
        let oversized = Data(repeating: 0x61, count: LiveActivityPayload.maximumPayloadBytes + 16) + Data([0x0A])
        let rawResp = sendRawUnix(oversized, socketURL: server.socketURL)
        #expect(rawResp.contains(#""ok":false"#))

        // Rate limit rejects bursts exceeding the configured window.
        let limitedDir = try makeShortTempDir()
        defer { try? FileManager.default.removeItem(at: limitedDir) }
        let limitedServer = LiveActivityServer(
            directoryURL: limitedDir,
            defaultHTTPPort: 0,
            rateLimitRequests: 2,
            rateLimitWindowSeconds: 10
        )
        defer { limitedServer.stop() }
        #expect(limitedServer.start())
        _ = LiveActivitySocketClient.send(LiveActivityRequest(command: .list), socketURL: limitedServer.socketURL)
        _ = LiveActivitySocketClient.send(LiveActivityRequest(command: .list), socketURL: limitedServer.socketURL)
        guard case let .response(limitedResp) = LiveActivitySocketClient.send(
            LiveActivityRequest(command: .list),
            socketURL: limitedServer.socketURL
        ) else {
            Issue.record("Expected rate limit response")
            return
        }
        #expect(!limitedResp.ok)
        #expect(limitedResp.error == "rate limit exceeded")

        // Live socket cannot be stolen by a second server instance.
        let rival = LiveActivityServer(directoryURL: dir, defaultHTTPPort: 0)
        #expect(!rival.start())

        guard case let .response(removeResp) = LiveActivitySocketClient.send(
            LiveActivityRequest(command: .remove, id: "build-1"),
            socketURL: server.socketURL
        ) else {
            Issue.record("Expected remove response")
            return
        }
        #expect(removeResp.ok)

        // Allow async main-actor change callbacks to land.
        for _ in 0..<5 {
            await Task.yield()
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(!observed.isEmpty)

        server.stop()
        #expect(!server.isSocketRunning)
        #expect(!files.fileExists(atPath: server.socketURL.path))

        // When stopped, socket client reports unavailable for CLI SQLite fallback.
        #expect(LiveActivitySocketClient.send(LiveActivityRequest(command: .list), socketURL: server.socketURL) == .unavailable)

        // Symlink at socket path must be rejected without touching its target.
        let target = dir.appendingPathComponent("victim")
        try Data("keep".utf8).write(to: target)
        try files.createSymbolicLink(at: server.socketURL, withDestinationURL: target)
        let symlinkServer = LiveActivityServer(directoryURL: dir, defaultHTTPPort: 0)
        #expect(!symlinkServer.start())
        #expect(try Data(contentsOf: target) == Data("keep".utf8))
    }

    @Test(.timeLimit(.minutes(1))) @MainActor
    func loopbackHTTPRequiresAuthRejectsNonLoopbackHostAndSupportsTokenRotation() async throws {
        let dir = try makeShortTempDir()
        defer { try? FileManager.default.removeItem(at: dir) }

        #expect(LiveActivityServer.isLoopbackHost("127.0.0.1"))
        #expect(!LiveActivityServer.isLoopbackHost("0.0.0.0"))
        #expect(!LiveActivityServer.isLoopbackHost("::"))
        #expect(!LiveActivityServer.isLoopbackHost("example.com"))
        #expect(LiveActivityServer.constantTimeEquals("secret-token", "secret-token"))
        #expect(!LiveActivityServer.constantTimeEquals("secret-token", "secret-tokeN"))
        #expect(!LiveActivityServer.constantTimeEquals("short", "longer-token"))

        let nonLoopback = LiveActivityServer(directoryURL: dir, httpHost: "0.0.0.0", defaultHTTPPort: 0)
        #expect(throws: LiveActivityServerError.nonLoopbackHostRejected) {
            try nonLoopback.setHTTPEnabled(true)
        }

        let server = LiveActivityServer(directoryURL: dir, defaultHTTPPort: 0)
        defer { server.stop() }
        #expect(server.start())
        try server.setHTTPEnabled(true)
        let tokenAttrs = try FileManager.default.attributesOfItem(atPath: server.tokenURL.path)
        #expect((tokenAttrs[.posixPermissions] as? NSNumber)?.intValue == 0o600)
        #expect(server.bearerToken.count == 64)
        let port = try #require(server.boundHTTPPort)
        let initialToken = server.bearerToken

        // Missing or wrong bearer token -> 401 without echoing token.
        let unauth = sendRawHTTP(
            "GET /v1/live-activities HTTP/1.1\r\nHost: 127.0.0.1:\(port)\r\n\r\n",
            port: port
        )
        #expect(unauth.hasPrefix("HTTP/1.1 401"))

        let wrongToken = sendRawHTTP(
            "GET /v1/live-activities HTTP/1.1\r\nHost: 127.0.0.1:\(port)\r\nAuthorization: Bearer wrong-secret-xyz\r\n\r\n",
            port: port
        )
        #expect(wrongToken.hasPrefix("HTTP/1.1 401"))
        #expect(!wrongToken.contains("wrong-secret-xyz"))

        // Unexpected Host header (DNS rebinding guard) -> 403.
        let badHost = sendRawHTTP(
            "GET /v1/live-activities HTTP/1.1\r\nHost: evil.example\r\nAuthorization: Bearer \(initialToken)\r\n\r\n",
            port: port
        )
        #expect(badHost.hasPrefix("HTTP/1.1 403"))

        // Oversized Content-Length -> 413.
        let tooLarge = sendRawHTTP(
            "POST /v1/live-activities HTTP/1.1\r\nHost: 127.0.0.1:\(port)\r\nAuthorization: Bearer \(initialToken)\r\nContent-Length: 16385\r\n\r\n",
            port: port
        )
        #expect(tooLarge.hasPrefix("HTTP/1.1 413"))

        // Chunked transfer encoding rejected -> 413.
        let chunked = sendRawHTTP(
            "POST /v1/live-activities HTTP/1.1\r\nHost: 127.0.0.1:\(port)\r\nAuthorization: Bearer \(initialToken)\r\nTransfer-Encoding: chunked\r\n\r\n0\r\n\r\n",
            port: port
        )
        #expect(chunked.hasPrefix("HTTP/1.1 413"))

        // Authorized POST -> GET -> PUT -> DELETE round-trip.
        let body = #"{"schemaVersion":1,"id":"http-1","source":"curl","title":"Deploy","value":"50%","progress":0.5,"tone":"info"}"#
        let post = sendRawHTTP(
            "POST /v1/live-activities HTTP/1.1\r\nHost: 127.0.0.1:\(port)\r\nAuthorization: Bearer \(initialToken)\r\nContent-Length: \(body.utf8.count)\r\n\r\n\(body)",
            port: port
        )
        #expect(post.hasPrefix("HTTP/1.1 200"))

        let get = sendRawHTTP(
            "GET /v1/live-activities HTTP/1.1\r\nHost: 127.0.0.1:\(port)\r\nAuthorization: Bearer \(initialToken)\r\n\r\n",
            port: port
        )
        #expect(get.hasPrefix("HTTP/1.1 200"))
        #expect(get.contains(#""id":"http-1""#))

        let updateBody = #"{"schemaVersion":1,"id":"http-1","source":"curl","title":"Deploy","value":"100%","progress":1,"tone":"success"}"#
        let put = sendRawHTTP(
            "PUT /v1/live-activities/http-1 HTTP/1.1\r\nHost: 127.0.0.1:\(port)\r\nAuthorization: Bearer \(initialToken)\r\nContent-Length: \(updateBody.utf8.count)\r\n\r\n\(updateBody)",
            port: port
        )
        #expect(put.hasPrefix("HTTP/1.1 200"))

        let mismatchPut = sendRawHTTP(
            "PUT /v1/live-activities/other-id HTTP/1.1\r\nHost: 127.0.0.1:\(port)\r\nAuthorization: Bearer \(initialToken)\r\nContent-Length: \(updateBody.utf8.count)\r\n\r\n\(updateBody)",
            port: port
        )
        #expect(mismatchPut.hasPrefix("HTTP/1.1 400"))

        // Token rotation immediately invalidates old token.
        let rotated = try server.rotateToken()
        #expect(rotated != initialToken)
        let oldAfterRotate = sendRawHTTP(
            "GET /v1/live-activities HTTP/1.1\r\nHost: 127.0.0.1:\(port)\r\nAuthorization: Bearer \(initialToken)\r\n\r\n",
            port: port
        )
        #expect(oldAfterRotate.hasPrefix("HTTP/1.1 401"))

        let deleteResp = sendRawHTTP(
            "DELETE /v1/live-activities/http-1 HTTP/1.1\r\nHost: 127.0.0.1:\(port)\r\nAuthorization: Bearer \(rotated)\r\n\r\n",
            port: port
        )
        #expect(deleteResp.hasPrefix("HTTP/1.1 200"))

        // Disable HTTP persists off state.
        try server.setHTTPEnabled(false)
        #expect(!server.isHTTPRunning)
        #expect(!server.httpEnabled)
    }

    @Test(.timeLimit(.minutes(1))) @MainActor
    func httpHandlesExpect100ContinuePromptlyForLargePayloadsAndRejectsUnauthorizedBeforeContinue() async throws {
        let dir = try makeShortTempDir()
        defer { try? FileManager.default.removeItem(at: dir) }

        let server = LiveActivityServer(directoryURL: dir, defaultHTTPPort: 0)
        defer { server.stop() }
        #expect(server.start())
        try server.setHTTPEnabled(true)
        let port = try #require(server.boundHTTPPort)
        let token = server.bearerToken

        let padding = String(repeating: " ", count: 1_200)
        let body = #"{"schemaVersion":1,"id":"large-1","source":"curl","title":"Large","subtitle":"padded payload","value":"99%"}"# + padding
        #expect(body.utf8.count > 1_024)

        let fd = try connectLoopback(port: port)
        defer { close(fd) }
        let head = "POST /v1/live-activities HTTP/1.1\r\nHost: 127.0.0.1:\(port)\r\nAuthorization: Bearer \(token)\r\nContent-Type: application/json\r\nContent-Length: \(body.utf8.count)\r\nExpect: 100-continue\r\n\r\n"
        try writeAll(Data(head.utf8), to: fd)

        // Wait for `100 Continue` before sending the body so a missing handler stalls until timeout.
        var buffer = [UInt8](repeating: 0, count: 1024)
        let start = Date()
        let interimCount = Darwin.read(fd, &buffer, buffer.count)
        let elapsed = Date().timeIntervalSince(start)
        let interim = interimCount > 0 ? String(decoding: buffer[0..<interimCount], as: UTF8.self) : ""
        #expect(interim == "HTTP/1.1 100 Continue\r\n\r\n")
        #expect(elapsed < 0.5)

        try writeAll(Data(body.utf8), to: fd)
        let finalResponse = readToEOF(from: fd)
        #expect(finalResponse.hasPrefix("HTTP/1.1 200"))
        #expect(finalResponse.contains(#""id":"large-1""#))

        // Unauthorized requests with Expect: 100-continue must fail immediately with 401 and no 100 interim.
        let unauth = sendRawHTTP(
            "POST /v1/live-activities HTTP/1.1\r\nHost: 127.0.0.1:\(port)\r\nAuthorization: Bearer wrong\r\nContent-Length: \(body.utf8.count)\r\nExpect: 100-continue\r\n\r\n",
            port: port
        )
        #expect(unauth.hasPrefix("HTTP/1.1 401"))
        #expect(!unauth.contains("100 Continue"))
    }

    @Test(.timeLimit(.minutes(1))) @MainActor
    func setHTTPEnabledRevertsCleanlyOnBindAndConfigFailuresAndReusesPortAfterToggle() async throws {
        // 1. Bind failure keeps httpEnabled false and records lastError.
        let bindDir = try makeShortTempDir()
        defer { try? FileManager.default.removeItem(at: bindDir) }
        let (occupiedFD, occupiedPort) = try bindOccupiedLoopbackPort()
        defer { close(occupiedFD) }

        let bindServer = LiveActivityServer(directoryURL: bindDir, defaultHTTPPort: occupiedPort)
        defer { bindServer.stop() }
        #expect(throws: LiveActivityServerError.self) {
            try bindServer.setHTTPEnabled(true)
        }
        #expect(!bindServer.httpEnabled)
        #expect(!bindServer.isHTTPRunning)
        #expect(bindServer.boundHTTPPort == nil)
        #expect(bindServer.lastError != nil)
        #expect(!FileManager.default.fileExists(atPath: bindServer.configURL.path))

        // 2. Config save failure while enabling rolls back the bound HTTP listener.
        let saveFailDir = try makeShortTempDir()
        defer { try? FileManager.default.removeItem(at: saveFailDir) }
        try FileManager.default.createDirectory(at: LiveActivityPaths.configURL(in: saveFailDir), withIntermediateDirectories: true)

        let saveFailServer = LiveActivityServer(directoryURL: saveFailDir, defaultHTTPPort: 0)
        defer { saveFailServer.stop() }
        #expect(throws: LiveActivityServerError.configurationFailure) {
            try saveFailServer.setHTTPEnabled(true)
        }
        #expect(!saveFailServer.httpEnabled)
        #expect(!saveFailServer.isHTTPRunning)
        #expect(saveFailServer.boundHTTPPort == nil)
        #expect(saveFailServer.lastError != nil)

        // 3. Config save failure while disabling leaves HTTP running and httpEnabled true.
        let disableDir = try makeShortTempDir()
        defer { try? FileManager.default.removeItem(at: disableDir) }
        let disableServer = LiveActivityServer(directoryURL: disableDir, defaultHTTPPort: 0)
        defer { disableServer.stop() }
        try disableServer.setHTTPEnabled(true)
        let activePort = try #require(disableServer.boundHTTPPort)
        let token = disableServer.bearerToken

        try FileManager.default.removeItem(at: disableServer.configURL)
        try FileManager.default.createDirectory(at: disableServer.configURL, withIntermediateDirectories: true)
        #expect(throws: LiveActivityServerError.configurationFailure) {
            try disableServer.setHTTPEnabled(false)
        }
        #expect(disableServer.httpEnabled)
        #expect(disableServer.isHTTPRunning)
        #expect(disableServer.boundHTTPPort == activePort)
        #expect(disableServer.lastError != nil)
        let stillAlive = sendRawHTTP(
            "GET /v1/live-activities HTTP/1.1\r\nHost: 127.0.0.1:\(activePort)\r\nAuthorization: Bearer \(token)\r\n\r\n",
            port: activePort
        )
        #expect(stillAlive.hasPrefix("HTTP/1.1 200"))

        // 4. Rapid off->on toggle on the same port succeeds without stalling.
        try FileManager.default.removeItem(at: disableServer.configURL)
        try disableServer.setHTTPEnabled(false)
        #expect(!disableServer.isHTTPRunning)
        let toggleDir = try makeShortTempDir()
        defer { try? FileManager.default.removeItem(at: toggleDir) }
        let (probeFD, freePort) = try bindOccupiedLoopbackPort()
        close(probeFD)
        let toggleServer = LiveActivityServer(directoryURL: toggleDir, defaultHTTPPort: freePort)
        defer { toggleServer.stop() }
        try toggleServer.setHTTPEnabled(true)
        #expect(toggleServer.boundHTTPPort == freePort)
        try toggleServer.setHTTPEnabled(false)
        try toggleServer.setHTTPEnabled(true)
        #expect(toggleServer.boundHTTPPort == freePort)
        let reused = sendRawHTTP(
            "GET /v1/live-activities HTTP/1.1\r\nHost: 127.0.0.1:\(freePort)\r\nAuthorization: Bearer \(toggleServer.bearerToken)\r\n\r\n",
            port: freePort
        )
        #expect(reused.hasPrefix("HTTP/1.1 200"))
    }

    @Test @MainActor
    func noticeBridgeMapsCollapsedActivitiesAndCleansUpRemovedOnes() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let queue = SideNoticeQueue(capacityPerSide: 3, expirySleeper: { _ in try await Task.sleep(for: .seconds(60)) })
        defer { queue.removeAll() }

        let visible = LiveActivityRecord(
            payload: LiveActivityPayload(
                id: "vis", source: "ci", title: "Build", subtitle: "macOS", value: "75%",
                symbol: "hammer.fill", progress: 0.75, tone: .warning, ttlSeconds: 30, showInCollapsed: true
            ),
            now: now
        )
        let hidden = LiveActivityRecord(
            payload: LiveActivityPayload(id: "hid", source: "ci", title: "Hidden", value: "10%", showInCollapsed: false),
            now: now
        )
        let expired = LiveActivityRecord(
            payload: LiveActivityPayload(id: "exp", source: "ci", title: "Old", value: "1%", ttlSeconds: 1, showInCollapsed: true),
            now: now.addingTimeInterval(-5)
        )

        LiveActivityNoticeBridge.reconcile(records: [visible, hidden, expired], into: queue, now: now)
        #expect(queue.right.count == 1)
        #expect(queue.right.first?.id == "live-activity-vis")
        #expect(queue.right.first?.kind == .warning)
        #expect(queue.right.first?.progress == 0.75)

        LiveActivityNoticeBridge.reconcile(records: [hidden], into: queue, now: now)
        #expect(queue.right.isEmpty)
    }

    @Test @MainActor
    func monitorAppliesAndExpiresLiveActivities() {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("zisla-la-mon-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let time = OSAllocatedUnfairLock(initialState: now)
        let monitor = ScriptStatusMonitor(
            repository: AIStateRepository(directoryURL: dir),
            now: { time.withLock { $0 } },
            waitForRefresh: { try await Task.sleep(for: .seconds(60)) }
        )
        let live = LiveActivityRecord(
            payload: LiveActivityPayload(id: "a1", source: "ci", title: "A1", value: "1", ttlSeconds: 10),
            now: now
        )
        let expired = LiveActivityRecord(
            payload: LiveActivityPayload(id: "a2", source: "ci", title: "A2", value: "2", ttlSeconds: 1),
            now: now.addingTimeInterval(-2)
        )
        monitor.applyLiveActivities([live, expired])
        #expect(monitor.liveActivities == [live])
        monitor.setEnabled(false)
        #expect(monitor.liveActivities.isEmpty)
    }

    private func sendRawUnix(_ data: Data, socketURL: URL) -> String {
        guard var address = LiveActivityPaths.makeUnixAddress(path: socketURL.path) else { return "" }
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { return "" }
        defer { close(fd) }
        var noSigPipe: Int32 = 1
        _ = setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &noSigPipe, socklen_t(MemoryLayout<Int32>.size))
        let ok = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                connect(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size)) == 0
            }
        }
        guard ok else { return "" }
        data.withUnsafeBytes { raw in
            if let base = raw.baseAddress { _ = Darwin.write(fd, base, raw.count) }
        }
        _ = shutdown(fd, SHUT_WR)
        var buffer = [UInt8](repeating: 0, count: 4096)
        let count = Darwin.read(fd, &buffer, buffer.count)
        return count > 0 ? String(decoding: buffer[0..<count], as: UTF8.self) : ""
    }

    private func connectLoopback(port: UInt16) throws -> Int32 {
        let fd = socket(AF_INET, SOCK_STREAM, 0)
        try #require(fd >= 0)
        var noSigPipe: Int32 = 1
        _ = setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &noSigPipe, socklen_t(MemoryLayout<Int32>.size))
        var timeout = timeval(tv_sec: 1, tv_usec: 0)
        _ = setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))
        var address = sockaddr_in()
        address.sin_family = sa_family_t(AF_INET)
        address.sin_port = port.bigEndian
        address.sin_addr.s_addr = INADDR_LOOPBACK.bigEndian
        let ok = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                connect(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) == 0
            }
        }
        guard ok else {
            close(fd)
            throw LiveActivityServerError.bindFailed(errno)
        }
        return fd
    }

    private func bindOccupiedLoopbackPort() throws -> (fd: Int32, port: UInt16) {
        let fd = socket(AF_INET, SOCK_STREAM, 0)
        try #require(fd >= 0)
        var address = sockaddr_in()
        address.sin_family = sa_family_t(AF_INET)
        address.sin_port = 0
        address.sin_addr.s_addr = INADDR_LOOPBACK.bigEndian
        let bound = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                bind(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) == 0
            }
        }
        guard bound, listen(fd, 1) == 0 else {
            let code = errno
            close(fd)
            throw LiveActivityServerError.bindFailed(code)
        }
        var actual = sockaddr_in()
        var length = socklen_t(MemoryLayout<sockaddr_in>.size)
        guard withUnsafeMutablePointer(to: &actual, {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                getsockname(fd, $0, &length) == 0
            }
        }) else {
            let code = errno
            close(fd)
            throw LiveActivityServerError.bindFailed(code)
        }
        return (fd, UInt16(bigEndian: actual.sin_port))
    }

    private func writeAll(_ data: Data, to fd: Int32) throws {
        let ok = data.withUnsafeBytes { ptr in
            guard let base = ptr.baseAddress else { return true }
            var offset = 0
            while offset < ptr.count {
                let wrote = Darwin.write(fd, base.advanced(by: offset), ptr.count - offset)
                if wrote <= 0 { return false }
                offset += wrote
            }
            return true
        }
        try #require(ok)
    }

    private func readToEOF(from fd: Int32) -> String {
        var collected = Data()
        var buffer = [UInt8](repeating: 0, count: 4096)
        while true {
            let count = Darwin.read(fd, &buffer, buffer.count)
            if count <= 0 { break }
            collected.append(contentsOf: buffer[0..<count])
        }
        return String(decoding: collected, as: UTF8.self)
    }

    @Test @MainActor
    func socketPushReconcilesIntoMonitorAndCompactNoticeAndRotateClearsError() async throws {
        let dir = try makeShortTempDir()
        defer { try? FileManager.default.removeItem(at: dir) }

        let repository = AIStateRepository(directoryURL: dir)
        let monitor = ScriptStatusMonitor(repository: repository)
        let queue = SideNoticeQueue()
        let server = LiveActivityServer(
            directoryURL: dir,
            repository: repository,
            defaultHTTPPort: 0,
            onActivitiesChanged: { records in
                monitor.applyLiveActivities(records)
                LiveActivityNoticeBridge.reconcile(records: records, into: queue)
            }
        )
        defer { server.stop() }
        #expect(server.start())
        try server.setHTTPEnabled(true)

        let payload = LiveActivityPayload(
            id: "cli-e2e",
            source: "ci",
            title: "Build",
            subtitle: "Step 1",
            value: "72%",
            progress: 0.72,
            tone: .info,
            ttlSeconds: 60,
            showInCollapsed: true
        )
        guard case let .response(pushResp) = LiveActivitySocketClient.send(
            LiveActivityRequest(command: .push, payload: payload),
            socketURL: server.socketURL
        ) else {
            Issue.record("expected push response over Unix socket")
            return
        }
        #expect(pushResp.ok)

        for _ in 0..<20 where monitor.liveActivities.map(\.id) != ["cli-e2e"] || queue.right.isEmpty {
            await Task.yield()
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(monitor.liveActivities.map(\.id) == ["cli-e2e"])
        let compact = try #require(SideNoticeLayoutEngine.transientCompactPresentation(for: queue.left + queue.right))
        #expect(compact.notice.id == LiveActivityNoticeBridge.noticeID(for: "cli-e2e"))

        // Token rotation updates bearerToken, invalidates the old token, and accepts the new token over HTTP.
        let previousToken = server.bearerToken
        let port = try #require(server.boundHTTPPort)
        let rotated = try server.rotateToken()
        #expect(rotated != previousToken)
        #expect(server.bearerToken == rotated)
        #expect(server.lastError == nil)

        let oldResp = sendRawHTTP(
            "GET /v1/live-activities HTTP/1.1\r\nHost: 127.0.0.1:\(port)\r\nAuthorization: Bearer \(previousToken)\r\n\r\n",
            port: port
        )
        #expect(oldResp.hasPrefix("HTTP/1.1 401"))
        let newResp = sendRawHTTP(
            "GET /v1/live-activities HTTP/1.1\r\nHost: 127.0.0.1:\(port)\r\nAuthorization: Bearer \(rotated)\r\n\r\n",
            port: port
        )
        #expect(newResp.hasPrefix("HTTP/1.1 200"))
        #expect(newResp.contains(#""id":"cli-e2e""#))

        // Rotating also clears a stale lastError (e.g., from a rejected non-loopback HTTP toggle).
        let rejectedDir = try makeShortTempDir()
        defer { try? FileManager.default.removeItem(at: rejectedDir) }
        let rejectedServer = LiveActivityServer(directoryURL: rejectedDir, httpHost: "0.0.0.0", defaultHTTPPort: 0)
        #expect(throws: LiveActivityServerError.nonLoopbackHostRejected) {
            try rejectedServer.setHTTPEnabled(true)
        }
        #expect(rejectedServer.lastError != nil)
        let clearedToken = try rejectedServer.rotateToken()
        #expect(rejectedServer.bearerToken == clearedToken)
        #expect(rejectedServer.lastError == nil)
    }

    private func sendRawHTTP(_ raw: String, port: UInt16) -> String {
        guard let fd = try? connectLoopback(port: port) else { return "" }
        defer { close(fd) }
        guard (try? writeAll(Data(raw.utf8), to: fd)) != nil else { return "" }
        return readToEOF(from: fd)
    }
}
