import CryptoKit
import Darwin
import Foundation
import LocalAuthentication
import Security
import SQLite3
import Testing
@testable import ZislaCore
@testable import ZislaKit

struct AIAccountBalanceCredentialsTests {
    let now = Date(timeIntervalSince1970: 1_910_000_000)

    @Test func emptyGrokLoginStoreRepresentsAnAbsentSession() throws {
        var source = makeSource()
        source.fileRead = { $0.path == "/fixture/.grok/auth.json" ? Data("{}".utf8) : nil }
        #expect(try source.load(for: .grok, at: now) == nil)
        source.fileRead = { _ in Data(#"{"https://auth.x.ai::fixture":{"key":false}}"#.utf8) }
        #expect(throws: AIAccountBalanceError.invalidCredentials) { try source.load(for: .grok, at: now) }
    }

    @Test(arguments: [AIProvider.codex, .gpt], ["explicit", "id-nested", "id-flat", "access-nested", "access-flat", "absent"])
    func openAIAccountIdentitySurvivesMissingStoredAccountID(provider: AIProvider, location: String) throws {
        var access: [String: Any] = ["exp": 2_000_000_000]
        var identity: [String: Any] = ["email": "fixture@example.test"]
        if location == "explicit" || location == "access-nested" {
            access["https://api.openai.com/auth"] = ["chatgpt_account_id": "access-account"]
        } else if location == "access-flat" { access["chatgpt_account_id"] = "access-account" }
        if location == "explicit" || location == "id-nested" {
            identity["https://api.openai.com/auth"] = ["chatgpt_account_id": "identity-account"]
        } else if location == "id-flat" { identity["chatgpt_account_id"] = "identity-account" }
        let accessToken = jwt(access)
        var tokens = ["access_token": accessToken, "id_token": jwt(identity)]
        if location == "explicit" { tokens["account_id"] = "stored-account" }
        let data = try JSONSerialization.data(withJSONObject: ["tokens": tokens])
        var source = makeSource()
        source.fileRead = { $0.path == "/fixture/.codex/auth.json" ? data : nil }
        let credential = try #require(try source.load(for: provider, at: now))
        let expected: String? = location == "explicit" ? "stored-account"
            : location.hasPrefix("id-") ? "identity-account" : location.hasPrefix("access-") ? "access-account" : nil
        #expect(credential.accountID == expected)
        #expect(credential.token == accessToken && credential.accountName == "fixture@example.test")
    }

    @Test(arguments: ["injected\r\nHost: example.test", String(repeating: "x", count: 33_000)])
    func openAIAccountClaimsCannotInjectOrOverflowRequestHeaders(accountID: String) throws {
        let token = jwt(["exp": 2_000_000_000, "https://api.openai.com/auth": ["chatgpt_account_id": accountID]])
        let data = try JSONSerialization.data(withJSONObject: ["tokens": ["access_token": token]])
        var source = makeSource()
        source.fileRead = { $0.path == "/fixture/.codex/auth.json" ? data : nil }
        #expect(throws: AIAccountBalanceError.invalidCredentials) { try source.load(for: .gpt, at: now) }
    }

    /// Injected official login files prove provider selection and expiry-clock use without touching real accounts.
    @Test func confirmedCLIAuthPathsUseReadOnlyCredentialsAndClock() throws {
        let token = jwt(["exp": 2_000_000_000, "sub": "fixture-user", "email": "fixture@example.test"])
        let fixtures: [(AIProvider, String, [String: Any])] = [
            (.codex, ".codex/auth.json", ["tokens": ["access_token": token, "account_id": "fixture-account"]]),
            (.claude, ".claude/.credentials.json", ["claudeAiOauth": ["accessToken": token, "expiresAt": 2_000_000_000_000]]),
            (.gemini, ".gemini/oauth_creds.json", ["access_token": token, "expiry_date": 2_000_000_000_000]),
            (.grok, ".grok/auth.json", ["https://auth.x.ai::fixture": ["key": token]]),
            (.kimi, ".kimi-code/credentials/kimi-code.json", ["access_token": token, "expires_at": 2_000_000_000]),
            (.opencode, ".local/share/opencode/auth.json", ["opencode-go": ["type": "api", "key": "fixture-key"]]),
        ]
        for (provider, path, object) in fixtures {
            let data = try JSONSerialization.data(withJSONObject: object)
            var source = makeSource()
            source.fileRead = { $0.path == "/fixture/" + path ? data : nil }
            let value = try #require(try source.load(for: provider, at: now))
            #expect(!value.token.isEmpty)
            #expect(!value.identity(provider: provider).contains("fixture-key"))
            #expect(!value.identity(provider: provider).contains(token))
        }
        var source = makeSource()
        source.cursorCookie = { time, _ in
            #expect(time == now)
            return "WorkosCursorSessionToken=fixture%3A%3Afixture-jwt"
        }
        #expect(try source.load(for: .cursor, at: now)?.accountID == "fixture")
    }

    /// Expiry, API-key login, header injection, and custom-host failures must stop before credentialed network work.
    @Test func expiredUnsupportedAndHeaderInjectionFailWithoutRefreshOrWriting() throws {
        for payload in [["exp": 1_910_000_030], ["exp": true], [:]] as [[String: Any]] {
            #expect(throws: AIAccountBalanceError.credentialsExpired) { try AIAccountBalanceCredentials.claims(jwt(payload), at: now) }
        }
        for value in ["secret\r\nHost: injected", "", "密钥", String(repeating: "x", count: 33_000)] {
            #expect(throws: AIAccountBalanceError.invalidCredentials) { try AIAccountBalanceCredentials.header(value) }
        }
        var source = makeSource()
        source.fileRead = { _ in Data(#"{"OPENAI_API_KEY":"fixture"}"#.utf8) }
        #expect(throws: AIAccountBalanceError.unsupportedLogin) { try source.load(for: .codex, at: now) }
        source.environment = ["KIMI_CODE_BASE_URL": "https://untrusted.example"]
        source.fileRead = { _ in Issue.record("Unknown Kimi host must not read credentials"); return nil }
        #expect(throws: AIAccountBalanceError.unsupportedLogin) { try source.load(for: .kimi, at: now) }
    }

    @Test(arguments: [["GEMINI_API_KEY": "fixture"], ["GOOGLE_GENAI_USE_VERTEXAI": "true"]])
    func geminiAPIBillingCannotReusePersonalOAuth(environment: [String: String]) throws {
        var source = makeSource()
        source.environment = environment
        source.fileRead = { _ in Issue.record("Independent API billing must not read consumer OAuth"); return nil }
        #expect(throws: AIAccountBalanceError.queryUnsupported) { try source.load(for: .gemini, at: now) }
    }

    @Test func copilotCLIUsesOnlyTheSelectedGitHubLoginAndNeverPromptsInBackground() throws {
        var source = makeSource()
        source.environment = ["COPILOT_HOME": "/fixture/cli"]
        let state = Data("""
        // Copilot CLI state uses JSON with comments.
        {"lastLoggedInUser":{"host":"https://github.com","login":"selected"},
         "loggedInUsers":[{"host":"https://github.com","login":"other"},{"host":"https://github.com","login":"selected"}]}
        """.utf8)
        source.fileRead = { $0.path == "/fixture/cli/config.json" ? state : nil }
        source.providerPassword = { service, account, allowPrompt in
            #expect(service == "copilot-cli" && account == "https://github.com:selected")
            return allowPrompt ? "fixture-cli" : nil
        }
        #expect(throws: AIAccountBalanceError.credentialsUnavailable) { try source.load(for: .copilot, at: now) }
        #expect(try source.hasSignedInSession(for: .copilot, at: now))
        let cli = try #require(try source.load(for: .copilot, at: now, allowKeychainPrompt: true))
        #expect(cli.accountID == "selected" && cli.token == "fixture-cli")
        source.providerPassword = { _, _, _ in Issue.record("Explicit credentials must not prompt"); return nil }
        source.fileRead = { _ in
            Data(#"{"loggedInUsers":[{"host":"https://github.com","login":"one"}],"copilotTokens":{"https://github.com:one":"fixture-file"}}"#.utf8)
        }
        #expect(try source.load(for: .copilot, at: now)?.token == "fixture-file")
        source.environment = ["COPILOT_GITHUB_TOKEN": "fixture-env"]
        #expect(try source.load(for: .copilot, at: now)?.token == "fixture-env")
    }

    @Test(arguments: [
        #"{"lastLoggedInUser":{"host":"https://github.com.example.org","login":"other"}}"#,
        #"{"loggedInUsers":[{"host":"https://github.com","login":"a"},{"host":"https://github.com","login":"b"}]}"#,
        #"{"lastLoggedInUser":{"host":"https://github.com","login":"a:b"}}"#,
        #"{"lastLoggedInUser":{"host":"https://github.com","login":"old"},"loggedInUsers":[]}"#,
        "{",
    ])
    func copilotCLIRejectsUntrustedAmbiguousOrStaleAccounts(config: String) throws {
        var source = makeSource()
        source.fileRead = { $0.lastPathComponent == "config.json" ? Data(config.utf8) : nil }
        source.providerPassword = { _, _, _ in Issue.record("Unexpected Keychain read"); return nil }
        #expect(throws: AIAccountBalanceError.self) { try source.load(for: .copilot, at: now) }
        #expect((try? source.hasSignedInSession(for: .copilot, at: now)) != true)
    }

    @Test func copilotCLISignedOutAllowsLegacyLogin() throws {
        var source = makeSource()
        source.fileRead = {
            switch $0.lastPathComponent {
            case "config.json": Data(#"{"loggedInUsers":[]}"#.utf8)
            case "hosts.json": Data(#"{"github.com":{"oauth_token":"fixture-old"}}"#.utf8)
            default: nil
            }
        }
        #expect(try source.load(for: .copilot, at: now)?.token == "fixture-old")
    }

    /// Multiple official app entries may share one login but must not silently select between different accounts.
    @Test func copilotOfficialAppSourceHasStablePrecedenceAndConflictingLoginsFail() throws {
        let apps = try JSONSerialization.data(withJSONObject: [
            "github.com:Ov23liV9UpD7Rnfnskm3": ["access_token": "fixture-second", "login": "same-user"],
            "github.com:Iv1.b507a08c87ecfe98": ["oauth_token": "fixture-first", "login": "same-user"],
            "enterprise.example:Iv1.b507a08c87ecfe98": ["access_token": "must-not-use", "login": "private-user"],
        ])
        var source = makeSource()
        source.environment = ["XDG_CONFIG_HOME": "/fixture/xdg"]
        source.fileRead = { url in
            if url.path == "/fixture/.copilot/config.json" { return nil }
            #expect(url.path == "/fixture/xdg/github-copilot/apps.json")
            return apps
        }
        #expect(try source.load(for: .copilot, at: now)?.token == "fixture-first")
        let conflict = try JSONSerialization.data(withJSONObject: [
            "github.com:Ov23liV9UpD7Rnfnskm3": ["access_token": "fixture-second", "login": "other-user"],
            "github.com:Iv1.b507a08c87ecfe98": ["oauth_token": "fixture-first", "login": "same-user"],
        ])
        source.fileRead = { _ in conflict }
        #expect(throws: AIAccountBalanceError.credentialsUnavailable) { try source.load(for: .copilot, at: now) }
        let legacy = Data(#"{"github.com":{"oauth_token":"fixture-legacy","user":"legacy-user"},"enterprise.example":{"oauth_token":"must-not-use"}}"#.utf8)
        source.fileRead = { $0.lastPathComponent == "hosts.json" ? legacy : nil }
        #expect(try source.load(for: .copilot, at: now)?.accountID == "legacy-user")
    }

    @Test(arguments: AIAccountBalanceQoderRegion.allCases)
    func qoderLocalSessionUsesOnlyTheRequestedRegionalKey(region: AIAccountBalanceQoderRegion) throws {
        let encrypted = try #require(Data(base64Encoded: "djEwTwNdffEl3OgsyjvuChRcmmGUl1neDrOzOXkoA/Ed0Y9dw6DGhETo1J3JjAV1OU9p8Knj9kbW2XiLvurKCNJ6k/XV+bp0cYzV/d0ROALtNDXiEW3n3AJQbDgDmXyVPBJHTc7Mhf3YKAiiFbaF/+PLdQ=="))
        var source = makeSource()
        source.fileRead = { path in
            let bundle = region == .china ? "com.qodercn.app.stable" : "com.qoder.app.stable"
            #expect(path.path == "/fixture/Library/Application Support/\(bundle)/auth.v1.dat")
            return encrypted
        }
        source.providerPassword = { service, account, prompted in
            let prefix = region == .china ? "Qoder CN App" : "Qoder App"
            #expect(service == prefix + " Safe Storage" && account == prefix + " Key")
            return prompted ? "fixture-password" : nil
        }
        #expect(throws: AIAccountBalanceError.credentialsUnavailable) { try source.load(for: .coder, at: now, qoderRegion: region) }
        #expect(try source.hasSignedInSession(for: .coder, at: now, qoderRegion: region))
        let credential = try #require(try source.load(for: .coder, at: now, qoderRegion: region, allowKeychainPrompt: true))
        #expect(credential.token == "fixture-qoder" && credential.accountID == "fixture-user")
        #expect(credential.region == (region == .china ? "cn" : "global") && !credential.isWebsiteCookie)
        #expect(throws: AIAccountBalanceError.credentialsExpired) {
            try source.load(for: .coder, at: Date(timeIntervalSince1970: 2_000_000_000), qoderRegion: region, allowKeychainPrompt: true)
        }
        source.fileRead = { _ in encrypted.dropLast() }
        #expect(try !source.hasSignedInSession(for: .coder, at: now, qoderRegion: region))
        #expect(throws: AIAccountBalanceError.credentialsUnavailable) { try source.load(for: .coder, at: now, qoderRegion: region) }
    }

    /// A website or region decision is authoritative, including failure, so native fallback cannot select another account.
    @Test func qoderReadsOnlySelectedRegionAndZedWebsiteFailureDoesNotReadNativeLogin() throws {
        var source = makeSource()
        source.websiteCookie = { website in
            #expect(website == .qoderChina, "The unselected region must not access saved credentials")
            return "session=fixture-cn"
        }
        let credential = try #require(try source.load(for: .coder, at: now, qoderRegion: .china))
        #expect(credential.region == "cn" && credential.isWebsiteCookie)
        source.websiteCookie = { website in #expect(website == .qoder); return nil }
        #expect(try source.load(for: .coder, at: now, qoderRegion: .global) == nil)
        source.websiteCookie = { _ in throw AIAccountBalanceError.invalidCredentials }
        source.keychainRead = { _, _ in Issue.record("Website credential failures must not read Keychain"); return nil }
        source.fileRead = { _ in Issue.record("Website credential failures must not read native files"); return nil }
        #expect(throws: AIAccountBalanceError.invalidCredentials) { try source.load(for: .zed, at: now) }
    }

    @Test(arguments: AIAccountBalanceQoderRegion.allCases, [AIProvider.trae, .zed, .delta])
    func qoderRegionChoiceDoesNotChangeOtherWebsiteCredentials(region: AIAccountBalanceQoderRegion, provider: AIProvider) throws {
        var source = makeSource()
        source.websiteCookie = { website in
            #expect(website == (provider == .trae ? .trae : .zed),
                    "The Qoder region must not select another provider's website session")
            return "session=fixture-independent"
        }
        source.fileRead = { _ in Issue.record("Selected website login must not read native credentials"); return nil }
        source.keychainRead = { _, _ in Issue.record("Selected website login must not read native Keychain"); return nil }
        let credential = try #require(try source.load(for: provider, at: now, qoderRegion: region))
        #expect(credential.isWebsiteCookie)
        #expect(credential.region == (provider == .trae ? "cn" : nil))
    }

    @Test func deltaWithoutWebsiteCredentialsSkipsNativeZedLogin() throws {
        var source = makeSource()
        source.fileRead = { _ in Issue.record("Delta has no native edit predictions"); return nil }
        source.keychainRead = { _, _ in Issue.record("Delta must not fall back to Zed native login"); return nil }
        #expect(try source.load(for: .delta, at: now) == nil)
    }

    /// Commented settings remain readable while host overrides and invalid inline auth cannot escape their source boundary.
    @Test func zedJSONCSettingsKeepTrustedHostAndInlineOpenCodeAuthNeverFallsBack() throws {
        var source = makeSource()
        let settings = Data("""
        {
          // The editor stores commented settings.
          "server_url": "https://zed.dev", /* trusted */
          "credentials_url": "https://zed.dev",
        }
        """.utf8)
        source.fileRead = { $0.path.hasSuffix(".config/zed/settings.json") ? settings : nil }
        source.keychainRead = { service, _ in
            #expect(service == "https://zed.dev")
            return .init(account: "fixture-zed", data: Data("fixture-token".utf8))
        }
        #expect(try source.load(for: .zed, at: now)?.accountID == "fixture-zed")
        let custom = Data("""
        {"server_url":"https://untrusted.example" /* never forward */,}
        """.utf8)
        source.fileRead = { _ in custom }
        source.keychainRead = { _, _ in Issue.record("Custom server must not access native credentials"); return nil }
        #expect(throws: AIAccountBalanceError.unsupportedLogin) { try source.load(for: .zed, at: now) }
        source.environment = ["OPENCODE_AUTH_CONTENT": #"{"opencode-go":{"type":"api","key":"fixture-inline"}}"#]
        source.fileRead = { _ in Issue.record("Inline auth must not read the file account"); return nil }
        #expect(try source.load(for: .opencode, at: now)?.token == "fixture-inline")
        source.environment = ["OPENCODE_AUTH_CONTENT": "invalid"]
        #expect(throws: AIAccountBalanceError.invalidResponse) { try source.load(for: .opencode, at: now) }
    }

    @Test func thirdPartyGoogleAIUltraLoadersHandleSQLiteJSONKeychainAndSecurityGuards() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("zisla-ultra-creds-\(UUID())")
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let future = Int(now.timeIntervalSince1970) + 3_600
        let futureMs = future * 1_000
        let expired = Int(now.timeIntervalSince1970) - 3_600

        // OpenCode v2 SQLite takes precedence over stale auth.json, including when empty.
        let opencodeDir = root.appendingPathComponent(".local/share/opencode")
        try FileManager.default.createDirectory(at: opencodeDir, withIntermediateDirectories: true)
        try Data(#"{"google-ai-plan":{"type":"oauth","access":"legacy-tok","expires":\#(futureMs)}}"#.utf8)
            .write(to: opencodeDir.appendingPathComponent("auth.json"))
        let opencodeDB = opencodeDir.appendingPathComponent("opencode.db")
        try createSQLiteDB(at: opencodeDB, statements: [
            "CREATE TABLE credential (id TEXT PRIMARY KEY, integration_id TEXT, value TEXT, active INTEGER, time_created INTEGER)",
        ])
        var source = AIAccountBalanceCredentials(home: root, environment: [:])
        #expect(try source.loadGoogleAIUltra(for: .opencode, at: now) == nil)
        try createSQLiteDB(at: opencodeDB, statements: [
            "INSERT INTO credential VALUES ('c1', 'google-ai-plan', '{\"type\":\"oauth\",\"access\":\"null-active\",\"expires\":0,\"metadata\":{\"sub\":\"s1\",\"email\":\"a@example.test\"}}', NULL, 10)",
            "INSERT INTO credential VALUES ('c2', 'google-ai-plan', '{\"type\":\"oauth\",\"access\":\"active-tok\",\"expires\":\(futureMs),\"metadata\":{\"sub\":\"s2\",\"email\":\"b@example.test\"}}', 1, 5)",
        ], reset: false)
        let oc = try #require(try source.loadGoogleAIUltra(for: .opencode, at: now))
        #expect(oc.token == "active-tok" && oc.accountID == "s2" && oc.accountName == "b@example.test")

        // Rejected OpenCode metadata fails as credentialsExpired.
        try createSQLiteDB(at: opencodeDB, statements: [
            "DELETE FROM credential",
            "INSERT INTO credential VALUES ('c3', 'google-ai-plan', '{\"type\":\"oauth\",\"access\":\"dead\",\"expires\":0,\"metadata\":{\"rejected\":true}}', 1, 20)",
        ], reset: false)
        #expect(throws: AIAccountBalanceError.credentialsExpired) {
            try source.loadGoogleAIUltra(for: .opencode, at: now)
        }

        // Non-rejected OpenCode row with expires == 0 remains valid.
        try createSQLiteDB(at: opencodeDB, statements: [
            "DELETE FROM credential",
            "INSERT INTO credential VALUES ('c4', 'google-ai-plan', '{\"type\":\"oauth\",\"access\":\"zero-exp-tok\",\"expires\":0,\"metadata\":{\"sub\":\"s4\"}}', 1, 25)",
        ], reset: false)
        let ocZero = try #require(try source.loadGoogleAIUltra(for: .opencode, at: now))
        #expect(ocZero.token == "zero-exp-tok" && ocZero.accountID == "s4")

        // OPENCODE_DB=":memory:" skips disk DB and reads auth.json; traversal fails closed.
        source.environment = ["OPENCODE_DB": ":memory:"]
        #expect(try source.loadGoogleAIUltra(for: .opencode, at: now)?.token == "legacy-tok")
        source.environment = ["OPENCODE_DB": "../escape.db"]
        #expect(throws: AIAccountBalanceError.credentialsUnavailable) {
            try source.loadGoogleAIUltra(for: .opencode, at: now)
        }

        // Symlinked SQLite DB and non-regular FIFO are rejected before opening SQLite.
        let symlinkDB = opencodeDir.appendingPathComponent("link.db")
        try FileManager.default.createSymbolicLink(at: symlinkDB, withDestinationURL: opencodeDB)
        source.environment = ["OPENCODE_DB": symlinkDB.path]
        #expect(throws: AIAccountBalanceError.credentialsUnavailable) {
            try source.loadGoogleAIUltra(for: .opencode, at: now)
        }
        let pipeDB = opencodeDir.appendingPathComponent("pipe.db")
        try #require(Darwin.mkfifo(pipeDB.path, 0o600) == 0)
        source.environment = ["OPENCODE_DB": pipeDB.path]
        #expect(throws: AIAccountBalanceError.credentialsUnavailable) {
            try source.loadGoogleAIUltra(for: .opencode, at: now)
        }
        source.environment = [:]

        // Pi auth.json loader (valid and expired).
        let piDir = root.appendingPathComponent(".pi/agent")
        try FileManager.default.createDirectory(at: piDir, withIntermediateDirectories: true)
        try Data(#"{"google-ai-ultra":{"type":"oauth","access":"pi-tok","expires":\#(futureMs),"accountId":"pi-sub","email":"pi@example.test"}}"#.utf8)
            .write(to: piDir.appendingPathComponent("auth.json"))
        let piCred = try #require(try source.loadGoogleAIUltra(for: .pi, at: now))
        #expect(piCred.token == "pi-tok" && piCred.accountID == "pi-sub" && piCred.accountName == "pi@example.test")
        try Data(#"{"google-ai-ultra":{"type":"oauth","access":"pi-tok","expires":\#(expired * 1_000)}}"#.utf8)
            .write(to: piDir.appendingPathComponent("auth.json"))
        #expect(throws: AIAccountBalanceError.credentialsExpired) {
            try source.loadGoogleAIUltra(for: .pi, at: now)
        }

        // Hermes credentials inheritance from root profile.
        let hermesRoot = root.appendingPathComponent(".hermes/credentials")
        let hermesProfile = root.appendingPathComponent(".hermes/profiles/work")
        try FileManager.default.createDirectory(at: hermesRoot, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: hermesProfile, withIntermediateDirectories: true)
        try Data(#"{"active_sub":"h1","accounts":{"h1":{"sub":"h1","email":"h@example.test","access_token":"hermes-tok","expires_at":\#(future)}}}"#.utf8)
            .write(to: hermesRoot.appendingPathComponent("google_accounts.json"))
        source.environment = ["HERMES_HOME": hermesProfile.path]
        let hermesCred = try #require(try source.loadGoogleAIUltra(for: .hermes, at: now))
        #expect(hermesCred.token == "hermes-tok" && hermesCred.accountID == "h1")
        source.environment = [:]

        // OpenClaw store precedence: state/openclaw.sqlite -> openclaw-agent.sqlite -> auth-profiles.json.
        let clawAgent = root.appendingPathComponent(".openclaw/agents/main/agent")
        let clawState = root.appendingPathComponent(".openclaw/state")
        try FileManager.default.createDirectory(at: clawAgent, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: clawState, withIntermediateDirectories: true)
        try Data(#"{"profiles":{"google:file":{"type":"oauth","provider":"google","access":"claw-file","expires":\#(futureMs)}}}"#.utf8)
            .write(to: clawAgent.appendingPathComponent("auth-profiles.json"))
        #expect(try source.loadGoogleAIUltra(for: .openclaw, at: now)?.token == "claw-file")
        try createSQLiteDB(at: clawAgent.appendingPathComponent("openclaw-agent.sqlite"), statements: [
            "CREATE TABLE auth_profile_store (store_key TEXT PRIMARY KEY, store_json TEXT)",
            "INSERT INTO auth_profile_store VALUES ('primary', '{\"profiles\":{\"google:a\":{\"type\":\"oauth\",\"provider\":\"google\",\"access\":\"older\",\"expires\":\(futureMs)},\"google:b\":{\"type\":\"oauth\",\"provider\":\"google\",\"access\":\"preferred\",\"expires\":\(futureMs - 10_000)}},\"lastGood\":{\"google\":\"google:b\"}}')",
        ])
        #expect(try source.loadGoogleAIUltra(for: .openclaw, at: now)?.token == "preferred")
        try createSQLiteDB(at: clawState.appendingPathComponent("openclaw.sqlite"), statements: [
            "CREATE TABLE config_machine_state (state_key TEXT PRIMARY KEY, value_json TEXT)",
            "INSERT INTO config_machine_state VALUES ('authProfiles.store', '{\"profiles\":{\"google:shared\":{\"type\":\"oauth\",\"provider\":\"google\",\"access\":\"shared-tok\",\"expires\":\(futureMs),\"accountId\":\"oc-sub\",\"email\":\"oc@example.test\"}}}')",
        ])
        let clawShared = try #require(try source.loadGoogleAIUltra(for: .openclaw, at: now))
        #expect(clawShared.token == "shared-tok" && clawShared.accountID == "oc-sub")

        // fx google-auth.json, FX_HOME rejection for root/home, and Keychain fallback.
        let fxJSON = Data(#"{"active_account_sub":"fx1","accounts":{"fx1":{"subject":"fx1","email":"fx@example.test","access_token":"fx-tok","access_token_expires_at_s":\#(future)}}}"#.utf8)
        source.fxKeychainData = { allowPrompt in
            #expect(allowPrompt)
            return fxJSON
        }
        #expect(try source.loadGoogleAIUltra(for: .fx, at: now, allowKeychainPrompt: true)?.token == "fx-tok")
        source.fxKeychainData = { _ in throw AISubscriptionCredentials.KeychainReadError.unavailable }
        #expect(throws: AIAccountBalanceError.credentialsUnavailable) {
            try source.loadGoogleAIUltra(for: .fx, at: now, allowKeychainPrompt: false)
        }
        source.environment = ["FX_HOME": root.path]
        #expect(try source.loadGoogleAIUltra(for: .fx, at: now) == nil)
        source.environment = ["FX_HOME": "/"]
        #expect(try source.loadGoogleAIUltra(for: .fx, at: now) == nil)
    }

    private func createSQLiteDB(at url: URL, statements: [String], reset: Bool = true) throws {
        if reset { try? FileManager.default.removeItem(at: url) }
        var db: OpaquePointer?
        try #require(sqlite3_open(url.path, &db) == SQLITE_OK && db != nil)
        defer { sqlite3_close(db) }
        for sql in statements {
            try #require(sqlite3_exec(db, sql, nil, nil, nil) == SQLITE_OK)
        }
    }

    /// Dotfile links may configure Zed, but malformed targets must fail before the fake native credential read.
    @Test(arguments: ["regular", "directory", "oversize", "invalid", "custom-server", "custom-credentials"])
    func zedLinkedSettingsRetainNativeLoginAndFailClosedForUnsafeTargets(kind: String) throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("zisla-zed-settings-\(UUID())")
        let home = root.appendingPathComponent("home"), dotfiles = root.appendingPathComponent("dotfiles")
        let settings = home.appendingPathComponent(".config/zed/settings.json")
        try FileManager.default.createDirectory(at: settings.deletingLastPathComponent(), withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: dotfiles, withIntermediateDirectories: true)
        let target = dotfiles.appendingPathComponent("settings.json")
        let data: Data?
        let expectedError: AIAccountBalanceError?
        switch kind {
        case "directory": (data, expectedError) = (nil, .credentialsUnavailable)
        case "oversize": (data, expectedError) = (Data(repeating: 0x20, count: 1_024 * 1_024 + 1), .credentialsUnavailable)
        case "invalid": (data, expectedError) = (Data("{invalid".utf8), .invalidResponse)
        case "custom-server":
            (data, expectedError) = (Data(#"{"server_url":"https://untrusted.example"}"#.utf8), .unsupportedLogin)
        case "custom-credentials":
            (data, expectedError) = (Data(#"{"credentials_url":"https://untrusted.example"}"#.utf8), .unsupportedLogin)
        default:
            (data, expectedError) = (Data(#"{"server_url":"https://zed.dev","credentials_url":"https://zed.dev",}"#.utf8), nil)
        }
        if let data { try data.write(to: target) }
        else { try FileManager.default.createDirectory(at: target, withIntermediateDirectories: true) }
        try FileManager.default.createSymbolicLink(at: settings, withDestinationURL: target)
        var source = AIAccountBalanceCredentials(home: home, environment: [:])
        source.cursorCookie = { _, _ in nil }
        source.websiteCookie = { _ in nil }
        source.keychainRead = { service, internetPassword in
            guard kind == "regular" else { Issue.record("Unsafe Zed settings must not read native credentials"); return nil }
            #expect(service == "https://zed.dev" && internetPassword)
            return .init(account: "fixture-zed", data: Data("fixture-zed-token".utf8))
        }
        if let expectedError {
            #expect(throws: expectedError) { try source.load(for: .zed, at: now) }
        } else {
            let credential = try #require(try source.load(for: .zed, at: now))
            #expect(credential.accountID == "fixture-zed" && credential.token == "fixture-zed-token")
            #expect(!credential.isWebsiteCookie)
        }
        #expect(try FileManager.default.destinationOfSymbolicLink(atPath: settings.path) == target.path)
        if let data { #expect(try Data(contentsOf: target) == data, "Reading linked settings must not change dotfiles") }
    }

    /// Modern selections, `setting.json`, and encrypted stores supersede legacy hints and plaintext mirrors.
    @Test func zcodeSelectionUsesAuthoritativeRegistryAndDecryptsCredentialsStore() throws {
        let config = try JSONSerialization.data(withJSONObject: [
            "provider": [
                "builtin:zai-coding-plan": ["options": ["apiKey": "fixture-mirror-key"]],
                "builtin:bigmodel-coding-plan": ["options": ["apiKey": "fixture-bigmodel-mirror"]],
                "builtin:zai-start-plan": ["options": ["apiKey": "fixture-start-mirror"]],
            ],
        ])
        let settings = try JSONSerialization.data(withJSONObject: [
            "providerFamilyDomain": "zai",
            "providerFamilyConnectionSelections": ["zai": ["kind": "individual-coding-plan"]],
            "modelProviderFamilySelectedKeys": ["zai": "preset:builtin:zai"],
        ])
        var source = makeSource()
        source.username = "fixtureuser"
        source.fileRead = { url in
            switch url.lastPathComponent { case "config.json": config; case "setting.json": settings; default: nil }
        }
        #expect(try source.load(for: .zcode, at: now)?.token == "fixture-mirror-key")

        // Unreadable credentials.json must fail closed and never fall back to plaintext mirror.
        source.fileRead = { url in
            switch url.lastPathComponent { case "config.json": config; case "setting.json": settings;
            case "credentials.json": Data(#"{"profile":"enc:v1:fixture"}"#.utf8); default: nil }
        }
        #expect(throws: AIAccountBalanceError.credentialsUnavailable) { try source.load(for: .zcode, at: now) }

        // Valid AES-256-GCM encrypted credentials.json decrypts the active account's coding-plan key.
        let secret = "zcode-credential-fallback:darwin:/fixture:fixtureuser"
        let zaiProfile = try encryptZcode(#"{"user_id":"user/42"}"#, secret: secret)
        let zaiKey = try encryptZcode("fixture-live-zai-key", secret: secret)
        let storeData = try JSONSerialization.data(withJSONObject: [
            "oauth:zai:user_info": zaiProfile,
            "account-provider:coding-plan:account:zai-individual-coding-plan:account:user%2F42:api-key": zaiKey,
        ])
        source.fileRead = { url in
            switch url.lastPathComponent {
            case "config.json": config
            case "setting.json": settings
            case "credentials.json": storeData
            default: nil
            }
        }
        let liveCoding = try #require(try source.load(for: .zcode, at: now))
        #expect(liveCoding.token == "fixture-live-zai-key" && liveCoding.region == "zai")

        // providerFamilyDomain selects bigmodel over zai and ZCODE_DATA_BASE_DIR redirects root only for absolute paths.
        let bigmodelSettings = try JSONSerialization.data(withJSONObject: [
            "providerFamilyDomain": "bigmodel",
            "providerFamilyConnectionSelections": ["bigmodel": ["kind": "team-coding-plan"]],
        ])
        source.environment = ["ZCODE_DATA_BASE_DIR": "/custom/zcode-base"]
        source.fileRead = { url in
            #expect(url.path.hasPrefix("/custom/zcode-base/.zcode/v2/"))
            return switch url.lastPathComponent {
            case "config.json": config
            case "setting.json": bigmodelSettings
            default: nil
            }
        }
        let bigmodel = try #require(try source.load(for: .zcode, at: now))
        #expect(bigmodel.token == "fixture-bigmodel-mirror" && bigmodel.region == "bigmodel")

        // Start plan decrypts zcodejwttoken and attaches X-Device-Mid from telemetry-state.json.
        let startSettings = try JSONSerialization.data(withJSONObject: [
            "providerFamilyDomain": "zai",
            "providerFamilyConnectionSelections": ["zai": ["kind": "start-plan"]],
        ])
        let jwtEncrypted = try encryptZcode("fixture-start-jwt", secret: "explicit-secret")
        let startStore = try JSONSerialization.data(withJSONObject: ["zcodejwttoken": jwtEncrypted])
        let telemetry = Data(#"{"deviceMid":"mid-1234"}"#.utf8)
        source.environment = ["ZCODE_CREDENTIAL_SECRET": "explicit-secret"]
        source.fileRead = { url in
            switch url.lastPathComponent {
            case "config.json": config
            case "setting.json": startSettings
            case "credentials.json": startStore
            case "telemetry-state.json": telemetry
            default: nil
            }
        }
        let startPlan = try #require(try source.load(for: .zcode, at: now))
        #expect(startPlan.token == "fixture-start-jwt" && startPlan.region == "start-plan")
        #expect(startPlan.headers["X-Device-Mid"] == "mid-1234")

        let unknown = try JSONSerialization.data(withJSONObject: [
            "providerFamilyDomain": "zai",
            "providerFamilyConnectionSelections": ["zai": ["kind": "unknown"]],
            "modelProviderFamilySelectedKeys": ["zai": "coding-plan:builtin:zai-coding-plan"],
        ])
        source.environment = [:]
        source.fileRead = { $0.lastPathComponent == "config.json" ? config : ($0.lastPathComponent == "setting.json" ? unknown : nil) }
        #expect(throws: AIAccountBalanceError.unsupportedLogin) { try source.load(for: .zcode, at: now) }
    }

    @Test func zcodeInactiveFamilyFallsBackOnlyWhenDomainIsOmitted() throws {
        let config = try JSONSerialization.data(withJSONObject: [
            "provider": [
                "builtin:zai-coding-plan": ["enabled": false, "systemDisabledReason": "oauth_provider_inactive",
                                            "options": ["apiKey": "inactive-zai-key"]],
                "builtin:bigmodel-coding-plan": ["enabled": true,
                                                 "options": ["apiKey": "active-bigmodel-key"]],
            ],
        ])
        let omittedDomain = try JSONSerialization.data(withJSONObject: [
            "providerFamilyConnectionSelections": [
                "zai": ["kind": "individual-coding-plan"],
                "bigmodel": ["kind": "individual-coding-plan"],
            ],
        ])
        var source = makeSource()
        source.fileRead = { url in
            switch url.lastPathComponent {
            case "config.json": config
            case "setting.json": omittedDomain
            default: nil
            }
        }
        let fallback = try #require(try source.load(for: .zcode, at: now))
        #expect(fallback.token == "active-bigmodel-key" && fallback.region == "bigmodel")

        let explicitZai = try JSONSerialization.data(withJSONObject: [
            "providerFamilyDomain": "zai",
            "providerFamilyConnectionSelections": ["zai": ["kind": "individual-coding-plan"]],
        ])
        source.fileRead = { url in
            switch url.lastPathComponent {
            case "config.json": config
            case "setting.json": explicitZai
            default: nil
            }
        }
        #expect(try source.load(for: .zcode, at: now) == nil)
    }

    /// Provider env overrides, fallback paths, opaque Grok tokens, and flexible expiry units must load cleanly.
    @Test func providerCredentialFallbacksAndFlexibleExpiriesWorkAcrossProviders() throws {
        // Copilot falls through to hosts.json when apps.json has no matching github.com entry.
        var source = makeSource()
        let enterpriseOnlyApps = Data(#"{"enterprise.example:Iv1.b507a08c87ecfe98":{"access_token":"must-not-use"}}"#.utf8)
        let hosts = Data(#"{"github.com":{"oauth_token":"fixture-hosts-token","user":"hosts-user"}}"#.utf8)
        source.fileRead = { url in
            switch url.lastPathComponent {
            case "apps.json": enterpriseOnlyApps
            case "hosts.json": hosts
            default: nil
            }
        }
        #expect(try source.load(for: .copilot, at: now)?.token == "fixture-hosts-token")

        // Claude supports CLAUDE_CODE_OAUTH_TOKEN, oauth wrapper, and Unix-seconds expiresAt.
        source = makeSource()
        source.environment = ["CLAUDE_CODE_OAUTH_TOKEN": "fixture-claude-env"]
        #expect(try source.load(for: .claude, at: now)?.token == "fixture-claude-env")
        source = makeSource()
        let claudeSeconds = Data(#"{"oauth":{"accessToken":"fixture-claude-sec","expiresAt":2000000000}}"#.utf8)
        source.fileRead = { $0.lastPathComponent == ".credentials.json" ? claudeSeconds : nil }
        #expect(try source.load(for: .claude, at: now)?.token == "fixture-claude-sec")

        // Gemini honors GEMINI_CLI_HOME and allows absent expiry_date.
        source = makeSource()
        source.environment = ["GEMINI_CLI_HOME": "/custom/gemini"]
        let geminiData = Data(#"{"access_token":"fixture-gemini-token"}"#.utf8)
        source.fileRead = { $0.path == "/custom/gemini/.gemini/oauth_creds.json" ? geminiData : nil }
        #expect(try source.load(for: .gemini, at: now)?.token == "fixture-gemini-token")

        // Grok accepts opaque tokens and sign-in scope fallback.
        source = makeSource()
        let grokData = Data(#"{"https://accounts.x.ai/custom/sign-in":{"key":"opaque-grok-token","email":"user@example.test"}}"#.utf8)
        source.fileRead = { $0.lastPathComponent == "auth.json" ? grokData : nil }
        let grok = try #require(try source.load(for: .grok, at: now))
        #expect(grok.token == "opaque-grok-token" && grok.accountName == "user@example.test")

        // Kimi supports KIMI_CODE_API_KEY and millisecond expires_at.
        source = makeSource()
        source.environment = ["KIMI_CODE_API_KEY": "fixture-kimi-env"]
        #expect(try source.load(for: .kimi, at: now)?.token == "fixture-kimi-env")
        source = makeSource()
        let kimiMs = Data(#"{"access_token":"fixture-kimi-ms","expires_at":2000000000000}"#.utf8)
        source.fileRead = { $0.path == "/fixture/.kimi/credentials/kimi-code.json" ? kimiMs : nil }
        #expect(try source.load(for: .kimi, at: now)?.token == "fixture-kimi-ms")
    }

    /// Realm-specific tenant headers, inaccessible encryption, and a logout marker must yield distinct login outcomes.
    @Test func workbuddyRealmsEncryptedSessionsAndLogoutAreDistinct() throws {
        let path = "/fixture/Library/Application Support/CodeBuddyExtension/Data/Public/auth/workbuddy-desktop-ai.info"
        let data = try JSONSerialization.data(withJSONObject: ["auth": ["accessToken": "fixture", "expiresAt": 2_000_000_000_000,
                                                                        "domain": "www.workbuddy.ai"], "account": ["uid": "fixture-user", "enterpriseId": "fixture-team"]])
        var source = makeSource()
        source.fileRead = { $0.path == path ? data : nil }
        let credential = try #require(try source.load(for: .workbuddyAI, at: now))
        #expect(credential.region == "ai" && credential.headers["X-Tenant-Id"] == "fixture-team")
        let encrypted = Data(#"{"auth":{"accessToken":{"$wbEncrypted":1,"envelope":"e30="}},"account":{"uid":"fixture"}}"#.utf8)
        source.fileRead = { $0.path == path ? encrypted : nil }
        #expect(throws: AIAccountBalanceError.credentialsUnavailable) { try source.load(for: .workbuddyAI, at: now) }
        source.fileRead = { $0.path == path + ".logged-out" ? Data() : data }
        #expect(try source.load(for: .workbuddyAI, at: now) == nil)
    }

    @Test func workbuddyEncryptedSessionUsesTheInstalledAppKeyAndKeepsLoginStateSeparateFromQuotaAccess() throws {
        let secret = Data(repeating: 0x42, count: 32).base64EncodedString()
        let key = Data(SHA256.hash(data: Data(secret.utf8)))
        let path = "/fixture/Library/Application Support/CodeBuddyExtension/Data/Public/auth/workbuddy-desktop.info"
        let file = try JSONSerialization.data(withJSONObject: [
            "auth": ["accessToken": encryptWorkBuddyField("fixture-access-token", key: key),
                     "refreshToken": encryptWorkBuddyField("fixture-refresh-token", key: key),
                     "expiresAt": 2_000_000_000_000, "refreshExpiresAt": 2_000_000_000_000,
                     "domain": "copilot.tencent.com"],
            "account": ["uid": "fixture-user", "uin": "fixture-uin"],
        ])
        var source = makeSource()
        source.fileRead = { $0.path == path ? file : nil }
        source.workBuddyAtRestKey = { $0 == .workbuddy ? key : nil }

        let credential = try #require(try source.load(for: .workbuddy, at: now))
        #expect(credential.token == "fixture-access-token")
        #expect(credential.headers["X-User-Id"] == "fixture-user")
        #expect(try source.hasSignedInSession(for: .workbuddy, at: now))

        source.workBuddyAtRestKey = { _ in nil }
        #expect(throws: AIAccountBalanceError.credentialsUnavailable) { try source.load(for: .workbuddy, at: now) }
        #expect(try source.hasSignedInSession(for: .workbuddy, at: now))

        source.fileRead = { $0.path == path + ".logged-out" ? Data() : file }
        #expect(try !source.hasSignedInSession(for: .workbuddy, at: now))
        #expect(try source.load(for: .workbuddy, at: now) == nil)
    }

    /// Temporary-file probes cover unchanged contents, nonblocking FIFO rejection, and size bounds without user credential access.
    @Test func credentialFilesRejectLinksNonRegularAndOversizeAndCloseDescriptors() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("zisla-balance-files-\(UUID())")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let file = root.appendingPathComponent("auth.json")
        let original = Data(#"{"fixture":true}"#.utf8)
        try original.write(to: file)
        for _ in 0..<50 { #expect(try AIAccountBalanceCredentials.readRegularFile(file) == original) }
        #expect(try Data(contentsOf: file) == original)
        #expect(try AIAccountBalanceCredentials.readRegularFile(root.appendingPathComponent("absent")) == nil)
        let symlink = root.appendingPathComponent("link")
        try FileManager.default.createSymbolicLink(at: symlink, withDestinationURL: file)
        #expect(throws: AIAccountBalanceError.credentialsUnavailable) { try AIAccountBalanceCredentials.readRegularFile(symlink) }
        #expect(throws: AIAccountBalanceError.credentialsUnavailable) { try AIAccountBalanceCredentials.readRegularFile(root) }
        let fifo = root.appendingPathComponent("fifo")
        #expect(mkfifo(fifo.path, 0o600) == 0)
        #expect(throws: AIAccountBalanceError.credentialsUnavailable) { try AIAccountBalanceCredentials.readRegularFile(fifo) }
        try Data(repeating: 1, count: 1_024 * 1_024 + 1).write(to: file)
        #expect(throws: AIAccountBalanceError.credentialsUnavailable) { try AIAccountBalanceCredentials.readRegularFile(file) }
    }

    /// An injected Keychain query proves no-UI preflight and matching account/payload reads without querying the real Keychain.
    @Test func keychainAccountAndPayloadReadKeepNoUIPreflightAndFailureClassification() throws {
        var calls = 0
        let result = try AISubscriptionCredentials.readKeychainCredentialWithoutPrompt(service: "https://zed.dev", internetPassword: true,
                                                                                       copyMatching: { query in
                                                                                           calls += 1
                                                                                           let values = query as NSDictionary
                                                                                           #expect(values[kSecClass] as? String == kSecClassInternetPassword as String)
                                                                                           #expect(values[kSecAttrServer] as? String == "https://zed.dev")
                                                                                           #expect((values[kSecUseAuthenticationContext] as? LAContext)?.interactionNotAllowed == true)
                                                                                           #expect(values[kSecUseAuthenticationUI] as? String == "u_AuthUIF")
                                                                                           if calls == 1 {
                                                                                               #expect(values[kSecReturnData] == nil)
                                                                                               return (errSecSuccess, [kSecValueRef as String: "fixture-reference", kSecAttrAccount as String: "42"] as CFDictionary)
                                                                                           }
                                                                                           #expect(values[kSecMatchItemList] as? [String] == ["fixture-reference"])
                                                                                           return (errSecSuccess, Data("fixture-secret".utf8) as CFData)
                                                                                       }, allowsRead: { _ in true })
        #expect(result?.account == "42" && result?.data == Data("fixture-secret".utf8) && calls == 2)
        #expect(try AISubscriptionCredentials.readKeychainCredentialWithoutPrompt(service: "fixture",
                                                                                  copyMatching: { _ in (errSecItemNotFound, nil) }) == nil)
        #expect(throws: AISubscriptionCredentials.KeychainReadError.self) {
            try AISubscriptionCredentials.readKeychainCredentialWithoutPrompt(service: "fixture",
                                                                              copyMatching: { _ in (errSecInteractionNotAllowed, nil) })
        }
    }

    private func makeSource() -> AIAccountBalanceCredentials {
        var source = AIAccountBalanceCredentials(home: URL(fileURLWithPath: "/fixture"), environment: [:])
        source.fileRead = { _ in nil }
        source.cursorCookie = { _, _ in nil }
        source.providerPassword = { _, _, _ in nil }
        source.workBuddyAtRestKey = { _ in nil }
        source.keychainRead = { _, _ in nil }
        source.websiteCookie = { _ in nil }
        return source
    }

    private func encryptWorkBuddyField(_ value: String, key: Data) throws -> [String: Any] {
        let keyID = Data(SHA256.hash(data: key)).map { String(format: "%02x", $0) }.joined().prefix(16)
        var aad = Data("WB-AAD\0".utf8)
        aad.append(1)
        aad.append(workBuddyLengthPrefixed("WBEV1"))
        aad.append(workBuddyLengthPrefixed("sym-v1"))
        var suite = UInt32(1).bigEndian
        withUnsafeBytes(of: &suite) { aad.append(contentsOf: $0) }
        aad.append(workBuddyLengthPrefixed(String(keyID)))
        aad.append(contentsOf: [2, 0, 0])
        let box = try AES.GCM.seal(Data(value.utf8), using: SymmetricKey(data: key), authenticating: aad)
        let envelope = try JSONSerialization.data(withJSONObject: [
            "suite": 1, "keyId": String(keyID), "nonce": box.nonce.withUnsafeBytes { Data($0) }.base64EncodedString(),
            "authTag": box.tag.base64EncodedString(), "ciphertext": box.ciphertext.base64EncodedString(),
        ])
        return ["$wbEncrypted": 1, "envelope": envelope.base64EncodedString()]
    }

    private func workBuddyLengthPrefixed(_ value: String) -> Data {
        let bytes = Data(value.utf8)
        var length = UInt32(bytes.count).bigEndian
        var result = Data()
        withUnsafeBytes(of: &length) { result.append(contentsOf: $0) }
        result.append(bytes)
        return result
    }

    private func encryptZcode(_ plain: String, secret: String) throws -> String {
        let key = SymmetricKey(data: SHA256.hash(data: Data(secret.utf8)))
        let nonce = try AES.GCM.Nonce(data: Data(repeating: 7, count: 12))
        let sealed = try AES.GCM.seal(Data(plain.utf8), using: key, nonce: nonce)
        func b64url(_ data: Data) -> String {
            data.base64EncodedString()
                .replacingOccurrences(of: "+", with: "-")
                .replacingOccurrences(of: "/", with: "_")
                .replacingOccurrences(of: "=", with: "")
        }
        return "enc:v1:\(b64url(Data(nonce))).\(b64url(sealed.tag)).\(b64url(sealed.ciphertext))"
    }

    private func jwt(_ payload: [String: Any]) -> String {
        let encoded = try! JSONSerialization.data(withJSONObject: payload).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
        return "e30.\(encoded).fixture"
    }
}
