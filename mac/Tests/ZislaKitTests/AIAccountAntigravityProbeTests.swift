import Darwin
import Foundation
import Testing
@testable import ZislaCore
@testable import ZislaKit

struct AIAccountAntigravityProbeTests {
    @Test func processParserClassifiesAppCLIIDEAndGeminiAppInPriorityOrder() throws {
        let token = "ea1dbb2a-65a8-4766-a155-8e70f032f4ac"
        let stdout = [
            "111 /bin/bash --login",
            "700 /opt/imagytool/bin/run --serve",
            "701 /usr/local/bin/legacy-agent start",
            "703 /tools/watcher --exec \"/Users/example/.antigravity/agy\"",
            "70003 /Applications/Antigravity IDE.app/Contents/Resources/bin/language_server --csrf_token ide-tok --app_data_dir antigravity-ide",
            "70001 /Users/example/.antigravity/bin/agy language-server --stdio",
            "70002 /Applications/Gemini.app/Contents/Resources/bin/language_server_macos_arm --csrf_token gem-tok --app_data_dir antigravity",
            "70000 /Applications/Antigravity.app/Contents/Resources/bin/language_server --standalone --csrf_token \(token) --app_data_dir antigravity --extension_server_port 12345 --extension_server_csrf_token ext-tok --hub-port 44444",
        ].joined(separator: "\n")

        let entries = try AIAccountAntigravityProbe.parseProcessList(stdout)
        #expect(entries.map(\.kind) == [.app, .app, .cli, .ide])
        #expect(entries.map(\.pid) == [70_000, 70_002, 70_001, 70_003])
        #expect(entries[0].csrfToken == token)
        #expect(entries[0].extensionPort == 12_345)
        #expect(entries[0].extensionCsrfToken == "ext-tok")
        #expect(entries[0].hubPort == 44_444)
        #expect(entries[2].csrfToken.isEmpty)
    }

    @Test func missingServerReturnsEmptyWhileTokenlessAppOrHubThrowsCredentialsUnavailable() throws {
        #expect(try AIAccountAntigravityProbe.parseProcessList("111 /bin/bash --login\n").isEmpty)
        #expect(throws: AIAccountBalanceError.credentialsUnavailable) {
            try AIAccountAntigravityProbe.parseProcessList(
                "53602 /Applications/Antigravity.app/Contents/Resources/bin/language_server --app_data_dir antigravity"
            )
        }
        #expect(throws: AIAccountBalanceError.credentialsUnavailable) {
            try AIAccountAntigravityProbe.parseProcessList(
                "9001 /Users/example/.antigravity/bin/agy --hub --hub-port=55555 --app_data_dir=antigravity"
            )
        }
    }

    @Test func officialAgyHubUsesTheDesktopHubDescriptorForItsAuthenticatedRPC() throws {
        let csrf = "ea1dbb2a-65a8-4766-a155-8e70f032f4ac"
        let hub = AIAccountAntigravityProbe.DesktopHubDescriptor(pid: 9001, httpPort: 52336, csrfToken: csrf, modifiedAt: 1)
        let command = "/Applications/Gemini.app/Contents/Helpers/agy --hub --hub-port=52336 --use_host_auth --host_bridge_url=http://127.0.0.1:61938 --read_host_bridge_token_from_stdin --app_data_dir=antigravity"
        let processes = try AIAccountAntigravityProbe.parseProcessList(
            "9001 \(command)", desktopHubs: [9001: hub]
        )
        try #require(processes.count == 1)
        #expect(processes[0].kind == .app && processes[0].desktopRPCPort == 52336)
        #expect(processes[0].csrfToken == csrf)
        #expect(AIAccountAntigravityProbe.endpointCandidates(for: processes[0], listeningPorts: [52336]) == [
            .init(scheme: "http", port: 52336, csrfToken: csrf, desktopPID: 9001),
        ])
    }

    @Test(arguments: ["", "9001 /fixture/agy --hub --hub-port=55555 --app_data_dir=antigravity",
                      "9002 /fixture/agy language-server --stdio"])
    func standaloneAgyUsageKeepsBothQuotaPoolsAndSkipsMissingReset(processes: String) async throws {
        let probe = AIAccountAntigravityProbe(agyExecutable: URL(fileURLWithPath: "/fixture/agy"), runCommand: { path, args, _ in
            if path == "/bin/ps" { return (0, processes, "") }
            if path == "/usr/sbin/lsof" { return (1, "", "") }
            #expect(path == "/fixture/agy" && args == ["usage", "--json"])
            return (0, """
            {"status":"SUCCESS","response":"summary","command":{"data":{"groups":[
            {"name":"Gemini Models","buckets":[{"id":"gemini-5h","remaining_fraction":0.5,"reset_time":"2032-01-01T00:00:00Z"}]},
            {"name":"Claude and GPT models","buckets":[{"name":"Weekly limit","remaining_fraction":0.25,"reset_time":"1970-01-01T00:00:00Z"}]}
            ]}}}
            """, "")
        })
        let snapshot = try #require(try await probe.probe())
        #expect(snapshot.windows.map(\.name) == ["Gemini", "Claude/GPT"])
        #expect(snapshot.windows.map(\.remainingPercent) == [50, 25])
        #expect(snapshot.windows.first?.resetsAt != nil && snapshot.windows.last?.resetsAt == nil)
    }

    @Test func standaloneAgyNeverStartsLoginOrUsesInvalidOutput() async throws {
        for (exit, output, failure) in [(1, "not logged in", AIAccountBalanceError.credentialsExpired),
                                        (1, "command failed", .noQuota), (0, "{}", .invalidResponse)] {
            let probe = AIAccountAntigravityProbe(agyExecutable: URL(fileURLWithPath: "/fixture/agy"), runCommand: { path, args, _ in
                if path == "/bin/ps" { return (0, "", "") }
                #expect(args == ["usage", "--json"])
                return (Int32(exit), output, "")
            })
            await #expect(throws: failure) { try await probe.probe() }
        }
    }

    @Test func desktopHubDiscoveryValidatesDescriptorsAndRequiresExactLoopbackListener() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("zisla-ag-hub-\(UUID())")
        let daemon = root.appendingPathComponent(".gemini/antigravity/daemon", isDirectory: true)
        try FileManager.default.createDirectory(at: daemon, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let csrf = "ea1dbb2a-65a8-4766-a155-8e70f032f4ac"
        try Data(#"{"pid":123,"httpPort":4242,"csrfToken":"\#(csrf)"}"#.utf8)
            .write(to: daemon.appendingPathComponent("hub_4242.json"))
        // Mismatched port must be rejected.
        try Data(#"{"pid":456,"httpPort":4244,"csrfToken":"\#(csrf)"}"#.utf8)
            .write(to: daemon.appendingPathComponent("hub_4243.json"))
        // Short non-hex token must be rejected.
        try Data(#"{"pid":789,"httpPort":4245,"csrfToken":"short"}"#.utf8)
            .write(to: daemon.appendingPathComponent("hub_4245.json"))
        // Oversized descriptor must be rejected.
        let oversize = #"{"pid":999,"httpPort":4246,"csrfToken":"\#(csrf)","pad":"\#(String(repeating: "a", count: 4_100))"}"#
        try Data(oversize.utf8).write(to: daemon.appendingPathComponent("hub_4246.json"))
        // Symlink descriptor must be rejected.
        let outside = root.appendingPathComponent("outside.json")
        try Data(#"{"pid":888,"httpPort":4247,"csrfToken":"\#(csrf)"}"#.utf8).write(to: outside)
        try FileManager.default.createSymbolicLink(at: daemon.appendingPathComponent("hub_4247.json"), withDestinationURL: outside)

        let hubs = AIAccountAntigravityProbe.defaultReadDesktopHubs(home: root)
        #expect(Array(hubs.keys) == [123])
        #expect(hubs[123]?.httpPort == 4_242 && hubs[123]?.csrfToken == csrf)

        let cmd = "/Applications/Antigravity.app/Contents/Resources/bin/language_server --app_data_dir antigravity --read_host_bridge_token_from_stdin"
        let processes = try AIAccountAntigravityProbe.parseProcessList("123 \(cmd)\n456 \(cmd)\n789 \(cmd)\n888 \(cmd)", desktopHubs: hubs)
        #expect(processes.map(\.pid) == [123])
        #expect(AIAccountAntigravityProbe.endpointCandidates(for: processes[0], listeningPorts: [4_242, 9_000]) == [
            .init(scheme: "http", port: 4_242, csrfToken: csrf, desktopPID: 123),
        ])
        #expect(AIAccountAntigravityProbe.endpointCandidates(for: processes[0], listeningPorts: [9_000]).isEmpty)

        let lsof = [
            "server 123 user 3u IPv6 TCP [::1]:4242 (LISTEN)",
            "server 123 user 4u IPv4 TCP 192.0.2.1:4242 (LISTEN)",
            "server 123 user 5u IPv4 TCP 127.0.0.1:4321 (LISTEN)",
            "server 123 user 6u IPv4 TCP 127.0.0.1:4300->127.0.0.1:4242 (ESTABLISHED)",
        ].joined(separator: "\n")
        #expect(AIAccountAntigravityProbe.parseListeningPorts(lsof, ipv4LoopbackOnly: true) == [4_321])
        #expect(AIAccountAntigravityProbe.parseListeningPorts(lsof, ipv4LoopbackOnly: false) == [4_242, 4_321])
    }

    @Test func verifiedLoopbackSocketSendsZeroBytesWhenPeerIsUnownedAndSucceedsAfterOwnershipCheck() async throws {
        // Unowned peer must never receive any bytes or the CSRF token.
        let unownedServer = try LoopbackStubServer(response: Data("HTTP/1.1 200 OK\r\nContent-Length: 2\r\n\r\n{}".utf8))
        defer { unownedServer.close() }
        await #expect(throws: AIAccountBalanceError.noQuota) {
            try await AIAccountAntigravityProbe.callVerifiedLoopbackHTTP(
                port: unownedServer.port,
                pid: 999_999,
                csrfToken: "fixture-secret-csrf-token",
                method: "RetrieveUserQuotaSummary",
                payload: Data("{}".utf8),
                timeout: 3,
                verifySocketOwner: { _, _, _ in false }
            )
        }
        let leaked = await unownedServer.receivedData()
        #expect(leaked.isEmpty, "Unowned loopback socket must receive zero bytes")

        // Owned peer receives request only after verification and handles chunked transfer encoding.
        let body = #"{"verified":true}"#
        let chunked = "HTTP/1.1 200 OK\r\nTransfer-Encoding: chunked\r\nContent-Type: application/json\r\n\r\n\(String(body.utf8.count, radix: 16))\r\n\(body)\r\n0\r\n\r\n"
        let ownedServer = try LoopbackStubServer(response: Data(chunked.utf8))
        defer { ownedServer.close() }
        let response = try await AIAccountAntigravityProbe.callVerifiedLoopbackHTTP(
            port: ownedServer.port,
            pid: Int(getpid()),
            csrfToken: "fixture-verified-token",
            method: "RetrieveUserQuotaSummary",
            payload: Data(#"{"forceRefresh":true}"#.utf8),
            timeout: 3,
            verifySocketOwner: { port, _, localPort in
                #expect(port == ownedServer.port && localPort > 0)
                return true
            }
        )
        #expect(response.statusCode == 200)
        #expect(String(data: response.body, encoding: .utf8) == body)
        let received = String(data: await ownedServer.receivedData(), encoding: .utf8) ?? ""
        #expect(received.contains("POST /exa.language_server_pb.LanguageServerService/RetrieveUserQuotaSummary HTTP/1.1"))
        #expect(received.contains("x-codeium-csrf-token: fixture-verified-token"))
        #expect(received.contains("Connect-Protocol-Version: 1"))
    }

    @Test func probePrefersGroupedSummaryEnrichesIdentityAndFallsBackAcrossProcessKinds() async throws {
        let token = "ea1dbb2a-65a8-4766-a155-8e70f032f4ac"
        let psOut = [
            "30 /Applications/Antigravity IDE.app/Contents/Resources/bin/language_server --csrf_token ide-tok --app_data_dir antigravity-ide",
            "20 /Users/example/.antigravity/bin/agy language-server --stdio",
            "10 /Applications/Antigravity.app/Contents/Resources/bin/language_server --csrf_token \(token) --app_data_dir antigravity",
        ].joined(separator: "\n")
        let calls = LockedCalls()
        let probe = AIAccountAntigravityProbe(
            home: URL(fileURLWithPath: "/fixture"),
            runCommand: { path, args, _ in
                if path == "/bin/ps" { return (0, psOut, "") }
                if path == "/usr/sbin/lsof", let pid = args.last {
                    return (0, "ls \(pid) user 6u IPv4 0x0 0t0 TCP 127.0.0.1:\(pid)00 (LISTEN)\n", "")
                }
                return (1, "", "")
            },
            readDesktopHubs: { _ in [:] },
            rpcCall: { candidate, method, _, _ in
                calls.append("\(candidate.port):\(candidate.scheme):\(method)")
                if candidate.port == 1_000, method == "RetrieveUserQuotaSummary" {
                    // Disabled bucket only -> unusable, must fall back to CLI.
                    return .init(statusCode: 200, body: Data(#"{"groups":[{"displayName":"Gemini Models","buckets":[{"window":"weekly","remainingFraction":0.5,"disabled":true}]}]}"#.utf8))
                }
                if candidate.port == 2_000, method == "RetrieveUserQuotaSummary" {
                    return .init(statusCode: 200, body: Data(#"{"groups":[{"displayName":"Gemini Models","buckets":[{"window":"5h","remainingFraction":0.8},{"window":"weekly","remainingFraction":0.7}]}]}"#.utf8))
                }
                if candidate.port == 2_000, method == "GetUserStatus" {
                    return .init(statusCode: 200, body: Data(#"{"userStatus":{"email":"CLI@Example.test","userTier":{"name":"Google AI Pro"}}}"#.utf8))
                }
                return .init(statusCode: 200, body: Data("{}".utf8))
            }
        )

        let snapshot = try #require(try await probe.probe())
        #expect(snapshot.sourceDetail == .cli)
        #expect(snapshot.accountID == "cli@example.test")
        #expect(snapshot.accountName == "cli@example.test")
        #expect(snapshot.windows.map(\.remainingPercent) == [80, 70])
        #expect(calls.values.allSatisfy { !$0.hasPrefix("3000:") }, "Must stop once CLI succeeds without probing IDE")
    }

    @Test func probeClassifiesCSRFErrorBodyAsCredentialsExpiredAndIsolatesExtensionTokenFailure() async throws {
        let psOut = "10 /Applications/Antigravity.app/Contents/Resources/bin/language_server --csrf_token primary-tok --app_data_dir antigravity --extension_server_port 9999 --extension_server_csrf_token alt-tok"
        let probe = AIAccountAntigravityProbe(
            home: URL(fileURLWithPath: "/fixture"),
            runCommand: { path, _, _ in
                if path == "/bin/ps" { return (0, psOut, "") }
                return (0, "ls 10 user 6u IPv4 0x0 0t0 TCP 127.0.0.1:5000 (LISTEN)\n", "")
            },
            readDesktopHubs: { _ in [:] },
            rpcCall: { candidate, method, _, _ in
                if method == "RetrieveUserQuotaSummary", candidate.port == 5_000 {
                    return .init(statusCode: 400, body: Data(#"{"code":"invalid_argument","message":"missing CSRF token"}"#.utf8))
                }
                return .init(statusCode: 500, body: Data("{}".utf8))
            }
        )
        await #expect(throws: AIAccountBalanceError.credentialsExpired) {
            try await probe.probe()
        }

        // Only alternate extension token returns 401 while primary port is down -> must not surface as expired login.
        let extensionOnly = AIAccountAntigravityProbe(
            home: URL(fileURLWithPath: "/fixture"),
            runCommand: { path, _, _ in
                if path == "/bin/ps" { return (0, psOut, "") }
                return (0, "", "")
            },
            readDesktopHubs: { _ in [:] },
            rpcCall: { _, method, _, _ in
                if method == "RetrieveUserQuotaSummary" {
                    return .init(statusCode: 401, body: Data("nope".utf8))
                }
                return .init(statusCode: 500, body: Data("{}".utf8))
            }
        )
        await #expect(throws: AIAccountBalanceError.noQuota) {
            try await extensionOnly.probe()
        }
    }

    @Test func fallbackAgyFailurePreservesDesktopCredentialsExpired() async throws {
        let psOut = "10 /Applications/Antigravity.app/Contents/Resources/bin/language_server --csrf_token primary-tok --app_data_dir antigravity"
        for (exit, stdout, stderr) in [(Int32(1), "", "command failed"), (Int32(0), "{}", "")] {
            let calls = LockedCalls()
            let probe = AIAccountAntigravityProbe(
                home: URL(fileURLWithPath: "/fixture"),
                agyExecutable: URL(fileURLWithPath: "/fixture/agy"),
                runCommand: { path, args, _ in
                    calls.append(path)
                    if path == "/bin/ps" { return (0, psOut, "") }
                    if path == "/usr/sbin/lsof" {
                        return (0, "ls 10 user 6u IPv4 0x0 0t0 TCP 127.0.0.1:5000 (LISTEN)\n", "")
                    }
                    #expect(path == "/fixture/agy" && args == ["usage", "--json"])
                    return (exit, stdout, stderr)
                },
                readDesktopHubs: { _ in [:] },
                rpcCall: { _, method, _, _ in
                    if method == "RetrieveUserQuotaSummary" {
                        return .init(statusCode: 401, body: Data("unauthorized".utf8))
                    }
                    return .init(statusCode: 500, body: Data("{}".utf8))
                }
            )
            await #expect(throws: AIAccountBalanceError.credentialsExpired) {
                try await probe.probe()
            }
            #expect(calls.values.contains("/fixture/agy"))
        }
    }

    @Test func fallbackUnauthenticatedAgyPreservesDesktopHTTPStatusAndReturnsCLISnapshotOnSuccess() async throws {
        let psOut = "10 /Applications/Antigravity.app/Contents/Resources/bin/language_server --csrf_token primary-tok --app_data_dir antigravity"
        for statusCode in [500, 429] {
            let probe = AIAccountAntigravityProbe(
                home: URL(fileURLWithPath: "/fixture"),
                agyExecutable: URL(fileURLWithPath: "/fixture/agy"),
                runCommand: { path, args, _ in
                    if path == "/bin/ps" { return (0, psOut, "") }
                    if path == "/usr/sbin/lsof" {
                        return (0, "ls 10 user 6u IPv4 0x0 0t0 TCP 127.0.0.1:5000 (LISTEN)\n", "")
                    }
                    #expect(path == "/fixture/agy" && args == ["usage", "--json"])
                    return (1, "", "not logged in")
                },
                readDesktopHubs: { _ in [:] },
                rpcCall: { _, method, _, _ in
                    if method == "RetrieveUserQuotaSummary" {
                        return .init(statusCode: statusCode, body: Data("{}".utf8))
                    }
                    return .init(statusCode: 500, body: Data("{}".utf8))
                }
            )
            await #expect(throws: AIAccountBalanceError.httpStatus(statusCode)) {
                try await probe.probe()
            }
        }

        let validJSON = """
        {"status":"SUCCESS","command":{"data":{"groups":[
        {"name":"Gemini Models","buckets":[{"id":"gemini-5h","remaining_fraction":0.6}]}
        ]}}}
        """
        let fallbackSuccess = AIAccountAntigravityProbe(
            home: URL(fileURLWithPath: "/fixture"),
            agyExecutable: URL(fileURLWithPath: "/fixture/agy"),
            runCommand: { path, args, _ in
                if path == "/bin/ps" { return (0, psOut, "") }
                if path == "/usr/sbin/lsof" {
                    return (0, "ls 10 user 6u IPv4 0x0 0t0 TCP 127.0.0.1:5000 (LISTEN)\n", "")
                }
                #expect(path == "/fixture/agy" && args == ["usage", "--json"])
                return (0, validJSON, "")
            },
            readDesktopHubs: { _ in [:] },
            rpcCall: { _, _, _, _ in .init(statusCode: 500, body: Data("{}".utf8)) }
        )
        let snapshot = try #require(try await fallbackSuccess.probe())
        #expect(snapshot.sourceDetail == .cli)
        #expect(snapshot.windows.map(\.remainingPercent) == [60])
    }

    @Test func fallbackAgyFailurePreservesTokenlessDesktopCredentialsUnavailable() async throws {
        let psOut = "53602 /Applications/Antigravity.app/Contents/Resources/bin/language_server --app_data_dir antigravity"
        for failureOutput in ["command failed", "not logged in"] {
            let calls = LockedCalls()
            let probe = AIAccountAntigravityProbe(
                home: URL(fileURLWithPath: "/fixture"),
                agyExecutable: URL(fileURLWithPath: "/fixture/agy"),
                runCommand: { path, args, _ in
                    calls.append(path)
                    if path == "/bin/ps" { return (0, psOut, "") }
                    #expect(path == "/fixture/agy" && args == ["usage", "--json"])
                    return (1, "", failureOutput)
                },
                readDesktopHubs: { _ in [:] }
            )
            await #expect(throws: AIAccountBalanceError.credentialsUnavailable) {
                try await probe.probe()
            }
            #expect(calls.values.contains("/fixture/agy"))
        }

        let validJSON = """
        {"status":"SUCCESS","command":{"data":{"groups":[
        {"name":"Gemini Models","buckets":[{"id":"gemini-5h","remaining_fraction":0.4}]}
        ]}}}
        """
        let fallbackSuccess = AIAccountAntigravityProbe(
            home: URL(fileURLWithPath: "/fixture"),
            agyExecutable: URL(fileURLWithPath: "/fixture/agy"),
            runCommand: { path, _, _ in
                if path == "/bin/ps" { return (0, psOut, "") }
                return (0, validJSON, "")
            },
            readDesktopHubs: { _ in [:] }
        )
        let snapshot = try #require(try await fallbackSuccess.probe())
        #expect(snapshot.sourceDetail == .cli)
        #expect(snapshot.windows.map(\.remainingPercent) == [40])
    }

    @Test func fallbackAgyCancellationPropagatesAfterDesktopFailure() async throws {
        let tokenlessPS = "53602 /Applications/Antigravity.app/Contents/Resources/bin/language_server --app_data_dir antigravity"
        let tokenlessProbe = AIAccountAntigravityProbe(
            home: URL(fileURLWithPath: "/fixture"),
            agyExecutable: URL(fileURLWithPath: "/fixture/agy"),
            runCommand: { path, _, _ in
                if path == "/bin/ps" { return (0, tokenlessPS, "") }
                throw CancellationError()
            },
            readDesktopHubs: { _ in [:] }
        )
        await #expect(throws: CancellationError.self) {
            try await tokenlessProbe.probe()
        }

        let rpcPS = "10 /Applications/Antigravity.app/Contents/Resources/bin/language_server --csrf_token primary-tok --app_data_dir antigravity"
        let rpcProbe = AIAccountAntigravityProbe(
            home: URL(fileURLWithPath: "/fixture"),
            agyExecutable: URL(fileURLWithPath: "/fixture/agy"),
            runCommand: { path, _, _ in
                if path == "/bin/ps" { return (0, rpcPS, "") }
                if path == "/usr/sbin/lsof" {
                    return (0, "ls 10 user 6u IPv4 0x0 0t0 TCP 127.0.0.1:5000 (LISTEN)\n", "")
                }
                throw CancellationError()
            },
            readDesktopHubs: { _ in [:] },
            rpcCall: { _, _, _, _ in .init(statusCode: 500, body: Data("{}".utf8)) }
        )
        await #expect(throws: CancellationError.self) {
            try await rpcProbe.probe()
        }
    }

    @Test func multiCandidateDesktopErrorPrefersSpecificFailureOverLaterNoQuota() async throws {
        let psOut = [
            "10 /Applications/Antigravity.app/Contents/Resources/bin/language_server --csrf_token primary-tok --app_data_dir antigravity",
            "20 /Applications/Antigravity IDE.app/Contents/Resources/bin/language_server --csrf_token ide-tok --app_data_dir antigravity-ide",
        ].joined(separator: "\n")

        let rateLimited = AIAccountAntigravityProbe(
            home: URL(fileURLWithPath: "/fixture"),
            runCommand: { path, args, _ in
                if path == "/bin/ps" { return (0, psOut, "") }
                if path == "/usr/sbin/lsof", args.last == "10" {
                    return (0, "ls 10 user 6u IPv4 0x0 0t0 TCP 127.0.0.1:5000 (LISTEN)\n", "")
                }
                return (0, "", "")
            },
            readDesktopHubs: { _ in [:] },
            rpcCall: { _, method, _, _ in
                if method == "RetrieveUserQuotaSummary" {
                    return .init(statusCode: 429, body: Data("{}".utf8))
                }
                throw AIAccountBalanceError.noQuota
            }
        )
        await #expect(throws: AIAccountBalanceError.httpStatus(429)) {
            try await rateLimited.probe()
        }

        let invalidResponse = AIAccountAntigravityProbe(
            home: URL(fileURLWithPath: "/fixture"),
            runCommand: { path, args, _ in
                if path == "/bin/ps" { return (0, psOut, "") }
                if path == "/usr/sbin/lsof", args.last == "10" {
                    return (0, "ls 10 user 6u IPv4 0x0 0t0 TCP 127.0.0.1:5000 (LISTEN)\n", "")
                }
                return (0, "", "")
            },
            readDesktopHubs: { _ in [:] },
            rpcCall: { _, method, _, _ in
                if method == "RetrieveUserQuotaSummary" {
                    return .init(statusCode: 200, body: Data("{}".utf8))
                }
                throw AIAccountBalanceError.noQuota
            }
        )
        await #expect(throws: AIAccountBalanceError.invalidResponse) {
            try await invalidResponse.probe()
        }
    }

    @Test func defaultRunCommandResolvesEnvShebangWrapperForAgy() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("zisla-ag-env-\(UUID())")
        let customBin = root.appendingPathComponent("custom-bin", isDirectory: true)
        let localBin = root.appendingPathComponent(".local/bin", isDirectory: true)
        let scriptDir = root.appendingPathComponent("scripts", isDirectory: true)
        try FileManager.default.createDirectory(at: customBin, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: localBin, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: scriptDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let customInterpreter = customBin.appendingPathComponent("zisla-env-interp")
        try Data("""
        #!/bin/sh
        printf '%s\n' '{"status":"SUCCESS","command":{"data":{"groups":[{"name":"Gemini Models","buckets":[{"id":"gemini-5h","remaining_fraction":0.75}]}]}}}'
        """.utf8).write(to: customInterpreter)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: customInterpreter.path)

        let agyCustom = scriptDir.appendingPathComponent("agy")
        try Data("""
        #!/usr/bin/env zisla-env-interp
        # wrapper payload handled by zisla-env-interp
        """.utf8).write(to: agyCustom)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: agyCustom.path)

        let customDefaultProbe = AIAccountAntigravityProbe(
            home: root,
            environment: ["PATH": customBin.path],
            agyExecutable: agyCustom
        )
        let customProbe = AIAccountAntigravityProbe(
            home: root,
            environment: ["PATH": customBin.path],
            agyExecutable: agyCustom,
            runCommand: { path, args, timeout in
                if path == "/bin/ps" { return (0, "", "") }
                return try await customDefaultProbe.runCommand(path, args, timeout)
            }
        )
        let customSnapshot = try #require(try await customProbe.probe())
        #expect(customSnapshot.sourceDetail == .cli)
        #expect(customSnapshot.windows.map(\.remainingPercent) == [75])

        // Also verify standard user bin directories (e.g. ~/.local/bin) work even with an empty caller environment.
        let homeInterpreter = localBin.appendingPathComponent("zisla-home-interp")
        try Data("""
        #!/bin/sh
        printf '%s\n' '{"status":"SUCCESS","command":{"data":{"groups":[{"name":"Gemini Models","buckets":[{"id":"gemini-5h","remaining_fraction":0.35}]}]}}}'
        """.utf8).write(to: homeInterpreter)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: homeInterpreter.path)

        let agyHome = scriptDir.appendingPathComponent("agy-home")
        try Data("""
        #!/usr/bin/env zisla-home-interp
        # wrapper payload handled by zisla-home-interp
        """.utf8).write(to: agyHome)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: agyHome.path)

        let homeDefaultProbe = AIAccountAntigravityProbe(home: root, environment: [:], agyExecutable: agyHome)
        let homeProbe = AIAccountAntigravityProbe(
            home: root,
            environment: [:],
            agyExecutable: agyHome,
            runCommand: { path, args, timeout in
                if path == "/bin/ps" { return (0, "", "") }
                return try await homeDefaultProbe.runCommand(path, args, timeout)
            }
        )
        let homeSnapshot = try #require(try await homeProbe.probe())
        #expect(homeSnapshot.sourceDetail == .cli)
        #expect(homeSnapshot.windows.map(\.remainingPercent) == [35])
    }

    @Test func fallbackAgyErrorSurfacesWhenNoSpecificLocalRPCErrorOccurred() async throws {
        let psOut = "9002 /fixture/agy language-server --stdio"
        for (exit, stdout, stderr, expected) in [
            (Int32(1), "", "not logged in", AIAccountBalanceError.credentialsExpired),
            (Int32(0), "{}", "", AIAccountBalanceError.invalidResponse),
        ] {
            let calls = LockedCalls()
            let probe = AIAccountAntigravityProbe(
                home: URL(fileURLWithPath: "/fixture"),
                agyExecutable: URL(fileURLWithPath: "/fixture/agy"),
                runCommand: { path, args, _ in
                    calls.append(path)
                    if path == "/bin/ps" { return (0, psOut, "") }
                    if path == "/usr/sbin/lsof" { return (1, "", "") }
                    #expect(path == "/fixture/agy" && args == ["usage", "--json"])
                    return (exit, stdout, stderr)
                },
                readDesktopHubs: { _ in [:] }
            )
            await #expect(throws: expected) {
                try await probe.probe()
            }
            #expect(calls.values.contains("/fixture/agy"))
        }
    }

    @Test func cancellationDuringFetchIdentityThrowsCancellationError() async throws {
        let psOut = "10 /Applications/Antigravity.app/Contents/Resources/bin/language_server --csrf_token primary-tok --app_data_dir antigravity"
        let (enteredIdentity, enteredIdentityContinuation) = AsyncStream<Void>.makeStream()
        let probe = AIAccountAntigravityProbe(
            home: URL(fileURLWithPath: "/fixture"),
            runCommand: { path, _, _ in
                if path == "/bin/ps" { return (0, psOut, "") }
                if path == "/usr/sbin/lsof" {
                    return (0, "ls 10 user 6u IPv4 0x0 0t0 TCP 127.0.0.1:5000 (LISTEN)\n", "")
                }
                return (1, "", "")
            },
            readDesktopHubs: { _ in [:] },
            rpcCall: { _, method, _, _ in
                if method == "RetrieveUserQuotaSummary" {
                    return .init(
                        statusCode: 200,
                        body: Data(#"{"groups":[{"displayName":"Gemini Models","buckets":[{"window":"5h","remainingFraction":0.8}]}]}"#.utf8)
                    )
                }
                if method == "GetUserStatus" {
                    enteredIdentityContinuation.yield()
                    enteredIdentityContinuation.finish()
                    try await Task.sleep(nanoseconds: 10_000_000_000)
                }
                return .init(statusCode: 200, body: Data("{}".utf8))
            }
        )

        let task = Task {
            defer { enteredIdentityContinuation.finish() }
            return try await probe.probe()
        }
        var iterator = enteredIdentity.makeAsyncIterator()
        #expect(await iterator.next() != nil)
        task.cancel()
        await #expect(throws: CancellationError.self) {
            _ = try await task.value
        }
    }

    @Test func commandEnvironmentLocksSystemToolsAndExpandsAgyPath() {
        let home = URL(fileURLWithPath: "/tmp/zisla-home", isDirectory: true)
        let customBin = "/tmp/zisla-custom-bin"
        let agy = URL(fileURLWithPath: "/tmp/zisla-scripts/agy")
        let probe = AIAccountAntigravityProbe(
            home: home,
            environment: [
                "PATH": "\(customBin):/usr/bin:\(customBin)",
                "HOME": "/should/be/overridden",
                "OPENAI_API_KEY": "secret",
                "COPILOT_GITHUB_TOKEN": "secret",
            ],
            agyExecutable: agy
        )

        #expect(probe.commandEnvironment(for: "/bin/ps") == ["PATH": "/usr/sbin:/usr/bin:/bin"])
        #expect(probe.commandEnvironment(for: "/usr/sbin/lsof") == ["PATH": "/usr/sbin:/usr/bin:/bin"])

        let agyEnv = probe.commandEnvironment(for: agy.path)
        #expect(Set(agyEnv.keys) == ["HOME", "PATH"])
        #expect(agyEnv["HOME"] == home.path)
        #expect(agyEnv["OPENAI_API_KEY"] == nil)
        #expect(agyEnv["COPILOT_GITHUB_TOKEN"] == nil)
        let pathEntries = (agyEnv["PATH"] ?? "").split(separator: ":").map(String.init)
        #expect(pathEntries.contains(customBin))
        #expect(pathEntries.contains(home.appendingPathComponent(".local/bin").path))
        #expect(pathEntries.contains("/opt/homebrew/bin"))
        #expect(pathEntries.contains("/usr/sbin"))
        #expect(pathEntries.contains("/usr/bin"))
        #expect(pathEntries.contains("/bin"))
        #expect(pathEntries.count == Set(pathEntries).count)
    }

    @Test func nativeAntigravityAppOutranksLowerPIDGeminiAppHubAndFallsBackWhenAbsent() async throws {
        let csrf = "ea1dbb2a-65a8-4766-a155-8e70f032f4ac"
        let hub = AIAccountAntigravityProbe.DesktopHubDescriptor(pid: 75_523, httpPort: 62_420, csrfToken: csrf, modifiedAt: 1)
        let geminiHubCmd = "/Applications/Gemini.app/Contents/Helpers/agy --hub --hub-port=62420 --use_host_auth --host_bridge_url=http://127.0.0.1:50714 --read_host_bridge_token_from_stdin --app_data_dir=antigravity"
        let geminiLSCmd = "/Applications/Gemini.app/Contents/Resources/bin/language_server --csrf_token gem-tok --app_data_dir antigravity"
        let nativeCmd = "/Applications/Antigravity.app/Contents/Resources/bin/language_server --csrf_token native-tok --app_data_dir antigravity"
        let psOut = [
            "75523 \(geminiHubCmd)",
            "76000 \(geminiLSCmd)",
            "98978 \(nativeCmd)",
        ].joined(separator: "\n")

        let parsed = try AIAccountAntigravityProbe.parseProcessList(psOut, desktopHubs: [75_523: hub])
        #expect(parsed.map(\.pid) == [98_978, 75_523, 76_000])
        #expect(parsed.map(\.isGeminiApp) == [false, true, true])

        let preferredProbe = AIAccountAntigravityProbe(
            home: URL(fileURLWithPath: "/fixture"),
            runCommand: { path, args, _ in
                if path == "/bin/ps" { return (0, psOut, "") }
                if path == "/usr/sbin/lsof", args.last == "98978" {
                    return (0, "ls 98978 user 6u IPv4 0x0 0t0 TCP 127.0.0.1:57873 (LISTEN)\n", "")
                }
                if path == "/usr/sbin/lsof", args.last == "75523" {
                    return (0, "agy 75523 user 6u IPv4 0x0 0t0 TCP 127.0.0.1:62420 (LISTEN)\n", "")
                }
                return (1, "", "")
            },
            readDesktopHubs: { _ in [75_523: hub] },
            rpcCall: { candidate, method, _, _ in
                if method == "RetrieveUserQuotaSummary" {
                    let fraction = candidate.port == 57_873 ? 0.8 : 0.0
                    return .init(statusCode: 200, body: Data(#"{"groups":[{"displayName":"Gemini Models","buckets":[{"window":"weekly","remainingFraction":\#(fraction)}]}]}"#.utf8))
                }
                return .init(statusCode: 200, body: Data("{}".utf8))
            }
        )
        let preferred = try #require(try await preferredProbe.probe())
        #expect(preferred.windows.first?.remainingPercent == 80)

        let fallbackProbe = AIAccountAntigravityProbe(
            home: URL(fileURLWithPath: "/fixture"),
            runCommand: { path, args, _ in
                if path == "/bin/ps" { return (0, "75523 \(geminiHubCmd)", "") }
                if path == "/usr/sbin/lsof", args.last == "75523" {
                    return (0, "agy 75523 user 6u IPv4 0x0 0t0 TCP 127.0.0.1:62420 (LISTEN)\n", "")
                }
                return (1, "", "")
            },
            readDesktopHubs: { _ in [75_523: hub] },
            rpcCall: { candidate, method, _, _ in
                #expect(candidate.port == 62_420 && candidate.desktopPID == 75_523)
                if method == "RetrieveUserQuotaSummary" {
                    return .init(statusCode: 200, body: Data(#"{"groups":[{"displayName":"Gemini Models","buckets":[{"window":"weekly","remainingFraction":0.35}]}]}"#.utf8))
                }
                return .init(statusCode: 200, body: Data("{}".utf8))
            }
        )
        let fallback = try #require(try await fallbackProbe.probe())
        #expect(fallback.windows.first?.remainingPercent == 35)
    }
}

private final class LockedCalls: @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [String] = []
    var values: [String] { lock.withLock { storage } }
    func append(_ value: String) { lock.withLock { storage.append(value) } }
}

private final class LoopbackStubServer: @unchecked Sendable {
    let port: Int
    private let listenFD: Int32
    private let lock = NSLock()
    private var received = Data()
    private let group = DispatchGroup()

    init(response: Data) throws {
        let fd = socket(AF_INET, SOCK_STREAM, 0)
        guard fd >= 0 else { throw AIAccountBalanceError.noQuota }
        var reuse: Int32 = 1
        _ = setsockopt(fd, SOL_SOCKET, SO_REUSEADDR, &reuse, socklen_t(MemoryLayout<Int32>.size))
        var address = sockaddr_in()
        address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        address.sin_family = sa_family_t(AF_INET)
        address.sin_port = 0
        address.sin_addr = in_addr(s_addr: inet_addr("127.0.0.1"))
        let bound = withUnsafePointer(to: &address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                Darwin.bind(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        guard bound == 0, Darwin.listen(fd, 4) == 0 else {
            Darwin.close(fd)
            throw AIAccountBalanceError.noQuota
        }
        var actual = sockaddr_in()
        var length = socklen_t(MemoryLayout<sockaddr_in>.size)
        _ = withUnsafeMutablePointer(to: &actual) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                getsockname(fd, $0, &length)
            }
        }
        listenFD = fd
        port = Int(UInt16(bigEndian: actual.sin_port))
        group.enter()
        DispatchQueue.global(qos: .utility).async { [weak self] in
            defer { self?.group.leave() }
            let client = Darwin.accept(fd, nil, nil)
            guard client >= 0 else { return }
            defer { Darwin.close(client) }
            var tv = timeval(tv_sec: 1, tv_usec: 0)
            _ = setsockopt(client, SOL_SOCKET, SO_RCVTIMEO, &tv, socklen_t(MemoryLayout<timeval>.size))
            var buffer = [UInt8](repeating: 0, count: 4_096)
            var collected = Data()
            while true {
                let count = Darwin.recv(client, &buffer, buffer.count, 0)
                if count <= 0 { break }
                collected.append(contentsOf: buffer.prefix(count))
                if collected.range(of: Data("\r\n\r\n".utf8)) != nil { break }
            }
            self?.lock.withLock { self?.received = collected }
            if !collected.isEmpty {
                _ = response.withUnsafeBytes { raw in
                    guard let base = raw.baseAddress else { return 0 }
                    return Darwin.send(client, base, raw.count, 0)
                }
            }
        }
    }

    func receivedData() async -> Data {
        await withCheckedContinuation { continuation in
            group.notify(queue: .global(qos: .utility)) {
                continuation.resume(returning: self.lock.withLock { self.received })
            }
        }
    }

    func close() {
        Darwin.close(listenFD)
    }
}
