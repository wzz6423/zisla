import CoreFoundation
import CryptoKit
import Darwin
import Foundation
import Security
import SQLite3
import ZislaCore

enum AIAccountBalanceGoogleUltraAgent: String, CaseIterable, Sendable {
    case opencode, pi, hermes, openclaw, fx
}

struct AIAccountBalanceCredential: Sendable {
    let token: String
    var accountID: String?
    var accountName: String?
    var region: String?
    var isWebsiteCookie = false
    var headers: [String: String] = [:]

    /// Separates provider, region, and account episodes without exposing a raw credential in row IDs.
    func identity(provider: AIProvider) -> String {
        DesktopAIStorage.identity([provider.rawValue, region ?? "", accountID ?? token])
    }
}

enum AIAccountBalanceError: Error, Equatable {
    case credentialsUnavailable, credentialsExpired, invalidCredentials, invalidResponse
    case httpStatus(Int), unsupportedLogin, queryUnsupported, noQuota
}

// Native read-only adaptation of CodexBar 7447bc77 and token-monitor 5915414 (MIT).
struct AIAccountBalanceCredentials: Sendable {
    let home: URL
    var environment: [String: String] = ProcessInfo.processInfo.environment
    var username: String = NSUserName()
    var fileRead: @Sendable (URL) throws -> Data? = Self.readRegularFile
    var cursorCookie: @Sendable (Date, Bool) throws -> String?
    var workBuddyAtRestKey: @Sendable (AIProvider) -> Data?
    var providerPassword: @Sendable (String, String, Bool) -> String?
    var keychainRead: @Sendable (String, Bool) throws -> AISubscriptionCredentials.KeychainCredential? = {
        try AISubscriptionCredentials.readKeychainCredentialWithoutPrompt(service: $0, internetPassword: $1)
    }
    var fxKeychainData: @Sendable (Bool) throws -> Data? = { allowPrompt in
        if allowPrompt {
            guard AISubscriptionCredentials.keychainGenericPasswordExistsWithoutPrompt(service: "FX_GOOGLE_SESSION_V1") else {
                return nil
            }
            return AISubscriptionCredentials.readKeychainWithPrompt(service: "FX_GOOGLE_SESSION_V1")
        }
        return try AISubscriptionCredentials.readKeychainCredentialWithoutPrompt(
            service: "FX_GOOGLE_SESSION_V1",
            internetPassword: false
        )?.data
    }
    var websiteCookie: @Sendable (AIAccountBalanceWebsite) throws -> String? = { try AIAccountBalanceCookieStore().cookie(for: $0) }

    init(home: URL = FileManager.default.homeDirectoryForCurrentUser,
         environment: [String: String] = ProcessInfo.processInfo.environment) {
        self.home = home
        self.environment = environment
        let subscription = AISubscriptionCredentials(home: home, environment: environment)
        cursorCookie = { try subscription.cursorCookie(now: $0, allowPrompt: $1) }
        workBuddyAtRestKey = { WorkBuddyCredentialProtection.derivedKey(home: home, preferredProvider: $0) }
        providerPassword = { service, account, allowPrompt in
            let password: Data?
            if allowPrompt {
                guard AISubscriptionCredentials.keychainGenericPasswordExistsWithoutPrompt(service: service, account: account) else { return nil }
                password = AISubscriptionCredentials.readKeychainWithPrompt(service: service, account: account)
            } else {
                password = AISubscriptionCredentials.readKeychainWithoutPrompt(service: service, account: account)
            }
            return password.flatMap { String(data: $0, encoding: .utf8) }
        }
    }

    /// Reads only the selected provider's established login source, without refreshing or writing credentials.
    /// Explicit website or inline credentials remain authoritative; errors must not select another account.
    /// Conflicting Copilot logins and unsupported hosts or encrypted sessions fail before any quota request.
    func load(for provider: AIProvider, at now: Date, qoderRegion: AIAccountBalanceQoderRegion = .global,
              allowKeychainPrompt: Bool = false) throws -> AIAccountBalanceCredential? {
        switch provider {
        case .copilot:
            if let token = envToken(["COPILOT_GITHUB_TOKEN", "COPILOT_API_TOKEN", "GITHUB_COPILOT_TOKEN"]) {
                return try Self.credential(token: token)
            }
            if let login = try copilotCLILogin() {
                guard let token = login.token ?? providerPassword("copilot-cli", login.key, allowKeychainPrompt) else {
                    throw AIAccountBalanceError.credentialsUnavailable
                }
                return try Self.credential(token: token, accountID: login.name)
            }
            let config = environment["XDG_CONFIG_HOME"].flatMap { $0.hasPrefix("/") ? URL(fileURLWithPath: $0) : nil }
                ?? home.appendingPathComponent(".config")
            let base = config.appendingPathComponent("github-copilot")
            if let apps = try json(base.appendingPathComponent("apps.json")) {
                let knownIDs = ["Iv1.b507a08c87ecfe98", "Ov23liV9UpD7Rnfnskm3"]
                let entries = knownIDs.compactMap { apps["github.com:" + $0] }
                let values = try entries.map { raw -> AIAccountBalanceCredential in
                    guard let auth = raw as? [String: Any], let token = auth["access_token"] as? String ?? auth["oauth_token"] as? String else {
                        throw AIAccountBalanceError.credentialsUnavailable
                    }
                    return try Self.credential(token: token, accountID: auth["login"] as? String ?? auth["user"] as? String)
                }
                if let first = values.first {
                    guard values.allSatisfy({ $0.accountID != nil && $0.accountID == first.accountID }) || values.count == 1 else {
                        throw AIAccountBalanceError.credentialsUnavailable
                    }
                    return first
                }
            }
            guard let hosts = try json(base.appendingPathComponent("hosts.json")),
                  let auth = hosts["github.com"] as? [String: Any], let token = auth["oauth_token"] as? String ?? auth["access_token"] as? String else { return nil }
            return try Self.credential(token: token, accountID: auth["user"] as? String ?? auth["login"] as? String)
        case .coder:
            if let cookie = try websiteCookie(qoderRegion == .china ? .qoderChina : .qoder) {
                var credential = try Self.credential(token: cookie, region: qoderRegion == .china ? "cn" : "global")
                credential.isWebsiteCookie = true
                return credential
            }
            return try qoderLocalCredential(region: qoderRegion, at: now, allowPrompt: allowKeychainPrompt)
        case .trae:
            guard let cookie = try websiteCookie(.trae) else { return nil }
            var credential = try Self.credential(token: cookie, region: "cn")
            credential.isWebsiteCookie = true
            return credential
        case .codex, .gpt:
            guard let root = try json(directory("CODEX_HOME", fallback: ".codex").appendingPathComponent("auth.json")) else { return nil }
            guard let tokens = root["tokens"] as? [String: Any], let token = tokens["access_token"] as? String else {
                if root["OPENAI_API_KEY"] != nil { throw AIAccountBalanceError.unsupportedLogin }
                throw AIAccountBalanceError.invalidCredentials
            }
            let claims = try Self.claims(token, at: now)
            let idClaims = (tokens["id_token"] as? String).flatMap { try? Self.claims($0, at: now, checkExpiration: false) }
            let accountID = tokens["account_id"] as? String ?? [idClaims, claims].compactMap { payload in
                let auth = payload?["https://api.openai.com/auth"] as? [String: Any]
                return auth?["chatgpt_account_id"] as? String ?? payload?["chatgpt_account_id"] as? String
            }.first
            return try Self.credential(token: token, accountID: accountID,
                                       name: idClaims?["email"] as? String ?? claims["email"] as? String)
        case .claude:
            if let token = envToken(["CLAUDE_CODE_OAUTH_TOKEN"]) {
                let claims = try? Self.claims(token, at: now, checkExpiration: false)
                return try Self.credential(token: token, accountID: claims?["sub"] as? String)
            }
            let path = directory("CLAUDE_CONFIG_DIR", fallback: ".claude").appendingPathComponent(".credentials.json")
            let file = try fileRead(path)
            let data = try file ?? keychainRead("Claude Code-credentials", false)?.data
            guard let data else { return nil }
            let root = try Self.object(data)
            let oauth = root["claudeAiOauth"] as? [String: Any] ?? root["oauth"] as? [String: Any] ?? root
            guard let token = oauth["accessToken"] as? String ?? oauth["access_token"] as? String else {
                throw AIAccountBalanceError.invalidCredentials
            }
            if let rawExpiry = oauth["expiresAt"] ?? oauth["expires_at"], !(rawExpiry is NSNull) {
                guard let expiration = Self.expirationSeconds(rawExpiry), expiration > now.timeIntervalSince1970 + 60 else {
                    throw AIAccountBalanceError.credentialsExpired
                }
            }
            let claims = try? Self.claims(token, at: now, checkExpiration: false)
            return try Self.credential(token: token, accountID: claims?["sub"] as? String)
        case .gemini:
            if envToken(["GEMINI_API_KEY"]) != nil || environment["GOOGLE_GENAI_USE_VERTEXAI"]?.lowercased() == "true" {
                throw AIAccountBalanceError.queryUnsupported
            }
            guard let root = try geminiOAuthDocument() else { return nil }
            guard let token = root["access_token"] as? String else { throw AIAccountBalanceError.invalidCredentials }
            if let rawExpiry = root["expiry_date"], !(rawExpiry is NSNull) {
                guard let expiration = Self.expirationSeconds(rawExpiry), expiration > now.timeIntervalSince1970 + 60 else {
                    throw AIAccountBalanceError.credentialsExpired
                }
            }
            let claims = (root["id_token"] as? String).flatMap { try? Self.claims($0, at: now, checkExpiration: false) }
            return try Self.credential(token: token, accountID: claims?["sub"] as? String, name: claims?["email"] as? String)
        case .grok:
            if let token = envToken(["GROK_BEARER_TOKEN"]) {
                return try grokCredential(token: token, accountID: nil, email: nil, at: now)
            }
            guard let root = try json(directory("GROK_HOME", fallback: ".grok").appendingPathComponent("auth.json")) else { return nil }
            let entries = root.sorted { $0.key < $1.key }.compactMap { key, value -> (String, [String: Any])? in
                guard let value = value as? [String: Any], value["key"] != nil else { return nil }
                return (key, value)
            }
            guard let entry = (entries.first { $0.0.hasPrefix("https://auth.x.ai::") }
                ?? entries.first { $0.0 == "https://accounts.x.ai/sign-in" || $0.0.contains("/sign-in") }
                ?? entries.first)?.1 else { return nil }
            guard let rawToken = entry["key"] as? String, !rawToken.trimmingCharacters(in: .whitespaces).isEmpty else {
                throw AIAccountBalanceError.invalidCredentials
            }
            return try grokCredential(
                token: rawToken.trimmingCharacters(in: .whitespaces),
                accountID: entry["user_id"] as? String,
                email: entry["email"] as? String,
                at: now
            )
        case .kimi:
            guard environment["KIMI_CODE_BASE_URL"] == nil, environment["KIMI_CODE_OAUTH_HOST"] == nil,
                  environment["KIMI_OAUTH_HOST"] == nil else { throw AIAccountBalanceError.unsupportedLogin }
            let base = directory("KIMI_CODE_HOME", fallback: ".kimi-code")
            if let token = envToken(["KIMI_CODE_API_KEY"]) {
                var credential = try Self.credential(token: token, region: "cn")
                try attachKimiHeaders(&credential, base: base)
                return credential
            }
            let primaryPath = base.appendingPathComponent("credentials/kimi-code.json")
            let fallbackPath = environment["KIMI_CODE_HOME"] == nil
                ? home.appendingPathComponent(".kimi/credentials/kimi-code.json")
                : nil
            let document = try json(primaryPath) ?? fallbackPath.flatMap { try json($0) }
            guard let root = document else { return nil }
            guard let token = root["access_token"] as? String else { throw AIAccountBalanceError.invalidCredentials }
            if let rawExpiry = root["expires_at"], !(rawExpiry is NSNull) {
                guard let expiration = Self.expirationSeconds(rawExpiry), expiration > now.timeIntervalSince1970 + 60 else {
                    throw AIAccountBalanceError.credentialsExpired
                }
            }
            let claims = try? Self.claims(token, at: now, checkExpiration: false)
            var credential = try Self.credential(token: token, accountID: claims?["sub"] as? String, region: "cn")
            try attachKimiHeaders(&credential, base: base)
            return credential
        case .cursor, .grokBot:
            guard let cookie = try cursorCookie(now, allowKeychainPrompt) else { return nil }
            return try Self.credential(token: cookie,
                                       accountID: cookie.components(separatedBy: "%3A%3A")[0].replacingOccurrences(of: "WorkosCursorSessionToken=", with: ""))
        case .workbuddy, .workbuddyAI:
            let realm = provider == .workbuddyAI ? "ai" : "cn"
            let filename = provider == .workbuddyAI ? "workbuddy-desktop-ai.info" : "workbuddy-desktop.info"
            let path = home.appendingPathComponent("Library/Application Support/CodeBuddyExtension/Data/Public/auth/" + filename)
            if try fileRead(URL(fileURLWithPath: path.path + ".logged-out")) != nil { return nil }
            guard let root = try json(path) else { return nil }
            guard let auth = root["auth"] as? [String: Any], let account = root["account"] as? [String: Any] else {
                throw AIAccountBalanceError.invalidCredentials
            }
            guard let storedToken = auth["accessToken"], let uid = account["uid"] as? String else {
                throw AIAccountBalanceError.invalidCredentials
            }
            let token: String
            if let plainToken = storedToken as? String {
                token = plainToken
            } else if WorkBuddyCredentialProtection.isEncryptedField(storedToken),
                      let key = workBuddyAtRestKey(provider) {
                token = try WorkBuddyCredentialProtection.decryptField(storedToken, key: key)
            } else {
                throw AIAccountBalanceError.credentialsUnavailable
            }
            if let rawExpiry = auth["expiresAt"], !(rawExpiry is NSNull) {
                guard let expiration = Self.expirationSeconds(rawExpiry), expiration > now.timeIntervalSince1970 + 30 else {
                    throw AIAccountBalanceError.credentialsExpired
                }
            }
            let domain = auth["domain"] as? String ?? ""
            let isInternational = domain == "workbuddy.ai" || domain.hasSuffix(".workbuddy.ai") || domain.hasSuffix("codebuddy.ai")
            guard domain.isEmpty || (realm == "ai" ? domain == "www.workbuddy.ai" || domain == "workbuddy.ai" : !isInternational) else {
                throw AIAccountBalanceError.invalidCredentials
            }
            let enterprise = account["enterpriseId"] as? String ?? ""
            var credential = try Self.credential(token: token, accountID: uid + ":" + enterprise,
                                                 name: account["name"] as? String, region: realm)
            credential.headers["X-User-Id"] = try Self.header(uid)
            if !enterprise.isEmpty {
                credential.headers["X-Enterprise-Id"] = try Self.header(enterprise)
                credential.headers["X-Tenant-Id"] = try Self.header(enterprise)
            }
            if !domain.isEmpty { credential.headers["X-Domain"] = try Self.header(domain) }
            if let department = (account["departmentFullName"] as? String ?? account["departmentInfo"] as? String)?
                .trimmingCharacters(in: .whitespacesAndNewlines),
               let safeDepartment = try? Self.header(department) {
                credential.headers["X-Department-Info"] = safeDepartment
            }
            return credential
        case .opencode:
            let dataRoot = environment["XDG_DATA_HOME"].flatMap { $0.hasPrefix("/") ? URL(fileURLWithPath: $0) : nil }
                ?? home.appendingPathComponent(".local/share")
            let root: [String: Any]
            if let content = environment["OPENCODE_AUTH_CONTENT"] {
                root = try Self.object(Data(content.utf8))
            } else {
                guard let document = try json(dataRoot.appendingPathComponent("opencode/auth.json")) else { return nil }
                root = document
            }
            guard let go = root["opencode-go"] as? [String: Any] else {
                if root["opencode"] != nil { throw AIAccountBalanceError.unsupportedLogin }
                return nil
            }
            guard go["type"] as? String == "api", let key = go["key"] as? String else {
                throw AIAccountBalanceError.invalidCredentials
            }
            return try Self.credential(token: key)
        case .zcode:
            return try zcodeCredential()
        case .zed, .delta:
            if let cookie = try websiteCookie(.zed) {
                var credential = try Self.credential(token: cookie)
                credential.isWebsiteCookie = true
                return credential
            }
            guard provider == .zed else { return nil }
            let settings = try fileRead(home.appendingPathComponent(".config/zed/settings.json")
                .resolvingSymlinksInPath()).map(Self.zedSettings)
            if let server = settings?["server_url"] as? String, server != "https://zed.dev" {
                throw AIAccountBalanceError.unsupportedLogin
            }
            if let service = settings?["credentials_url"] as? String, service != "https://zed.dev" {
                throw AIAccountBalanceError.unsupportedLogin
            }
            guard let item = try keychainRead("https://zed.dev", true) ?? keychainRead("https://zed.dev", false) else { return nil }
            guard let userID = item.account, let token = String(data: item.data, encoding: .utf8) else {
                throw AIAccountBalanceError.invalidCredentials
            }
            return try Self.credential(token: token, accountID: userID)
        default: return nil
        }
    }

    /// Reads an existing third-party agent's Google AI Ultra OAuth access token without refreshing or modifying its store.
    /// SQLite stores are verified as regular non-symlink files before opening read-only.
    func loadGoogleAIUltra(for agent: AIAccountBalanceGoogleUltraAgent, at now: Date,
                           allowKeychainPrompt: Bool = false) throws -> AIAccountBalanceCredential? {
        switch agent {
        case .opencode:
            return try openCodeGoogleAIUltraCredential(at: now)
        case .pi:
            let dir = directory("PI_CODING_AGENT_DIR", fallback: ".pi/agent")
            guard let root = try json(dir.appendingPathComponent("auth.json")),
                  let raw = root["google-ai-ultra"] else { return nil }
            guard let entry = raw as? [String: Any], entry["type"] as? String == "oauth" else {
                throw AIAccountBalanceError.invalidCredentials
            }
            let accountID = (entry["accountId"] as? String) ?? (entry["sub"] as? String)
            return try googleUltraOAuthCredential(
                entry: entry,
                tokenKey: "access",
                expiryKey: "expires",
                accountID: accountID,
                email: entry["email"] as? String,
                at: now
            )
        case .hermes:
            return try hermesGoogleAIUltraCredential(at: now)
        case .openclaw:
            return try openClawGoogleAIUltraCredential(at: now)
        case .fx:
            return try fxGoogleAIUltraCredential(at: now, allowKeychainPrompt: allowKeychainPrompt)
        }
    }

    private func openCodeGoogleAIUltraCredential(at now: Date) throws -> AIAccountBalanceCredential? {
        let entry: [String: Any]?
        var fallbackID: String?
        if let content = environment["OPENCODE_AUTH_CONTENT"] {
            let root = try Self.object(Data(content.utf8))
            guard let raw = root["google-ai-plan"] else { return nil }
            guard let object = raw as? [String: Any] else { throw AIAccountBalanceError.invalidCredentials }
            entry = object
        } else {
            let dataRoot = environment["XDG_DATA_HOME"].flatMap { $0.hasPrefix("/") ? URL(fileURLWithPath: $0) : nil }
                ?? home.appendingPathComponent(".local/share")
            let opencodeDir = dataRoot.appendingPathComponent("opencode")
            let dbOverride = environment["OPENCODE_DB"]?.trimmingCharacters(in: .whitespacesAndNewlines)
            var foundTable = false
            var dbRow: (id: String, value: [String: Any])?
            if dbOverride != ":memory:" {
                let dbURL: URL?
                if let dbOverride, !dbOverride.isEmpty {
                    if dbOverride.hasPrefix("/") {
                        dbURL = URL(fileURLWithPath: dbOverride)
                    } else if !dbOverride.split(separator: "/").contains("..") {
                        dbURL = opencodeDir.appendingPathComponent(dbOverride)
                    } else {
                        throw AIAccountBalanceError.credentialsUnavailable
                    }
                } else {
                    dbURL = opencodeDir.appendingPathComponent("opencode.db")
                }
                if let dbURL, let queryResult = try querySQLiteSingleRow(
                    at: dbURL,
                    tableCheck: "credential",
                    sql: """
                    SELECT id, value FROM credential
                    WHERE integration_id = 'google-ai-plan' AND (active = 1 OR active IS NULL)
                    ORDER BY active DESC, time_created DESC, id DESC
                    LIMIT 1
                    """
                ) {
                    foundTable = queryResult.hasTable
                    if let row = queryResult.row, let valueText = row["value"] as? String {
                        let parsed = try Self.object(Data(valueText.utf8))
                        dbRow = (row["id"] as? String ?? "google-ai-plan", parsed)
                    }
                }
            }
            if foundTable {
                guard let dbRow else { return nil }
                fallbackID = dbRow.id
                entry = dbRow.value
            } else {
                guard let document = try json(opencodeDir.appendingPathComponent("auth.json")),
                      let raw = document["google-ai-plan"] else { return nil }
                guard let object = raw as? [String: Any] else { throw AIAccountBalanceError.invalidCredentials }
                entry = object
            }
        }
        guard let entry, entry["type"] as? String == "oauth" else {
            throw AIAccountBalanceError.invalidCredentials
        }
        let metadata = entry["metadata"] as? [String: Any]
        if metadata?["rejected"] as? Bool == true {
            throw AIAccountBalanceError.credentialsExpired
        }
        return try googleUltraOAuthCredential(
            entry: entry,
            tokenKey: "access",
            expiryKey: "expires",
            allowZeroExpiry: true,
            accountID: (metadata?["sub"] as? String) ?? fallbackID,
            email: metadata?["email"] as? String,
            at: now
        )
    }

    private func hermesGoogleAIUltraCredential(at now: Date) throws -> AIAccountBalanceCredential? {
        let hermesHome = directory("HERMES_HOME", fallback: ".hermes")
        var document = try json(hermesHome.appendingPathComponent("credentials/google_accounts.json"))
        let parentDir = hermesHome.deletingLastPathComponent()
        if (document == nil || ((document?["accounts"] as? [String: Any])?.isEmpty ?? true)),
           parentDir.lastPathComponent == "profiles" {
            let rootHome = parentDir.deletingLastPathComponent()
            document = try json(rootHome.appendingPathComponent("credentials/google_accounts.json"))
        }
        guard let root = document,
              let activeSub = (root["active_sub"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
              !activeSub.isEmpty,
              let accounts = root["accounts"] as? [String: Any],
              !accounts.isEmpty else { return nil }
        guard let entry = accounts[activeSub] as? [String: Any] else {
            throw AIAccountBalanceError.invalidCredentials
        }
        return try googleUltraOAuthCredential(
            entry: entry,
            tokenKey: "access_token",
            expiryKey: "expires_at",
            accountID: (entry["sub"] as? String) ?? activeSub,
            email: entry["email"] as? String,
            at: now
        )
    }

    private func openClawGoogleAIUltraCredential(at now: Date) throws -> AIAccountBalanceCredential? {
        let stateDir = directory("OPENCLAW_STATE_DIR", fallback: ".openclaw")
        let resolvedAgentDir = environment["OPENCLAW_AGENT_DIR"].flatMap { $0.hasPrefix("/") ? URL(fileURLWithPath: $0) : nil }
            ?? stateDir.appendingPathComponent("agents/main/agent")

        var storeObject: [String: Any]?
        if let shared = try querySQLiteSingleRow(
            at: stateDir.appendingPathComponent("state/openclaw.sqlite"),
            tableCheck: "config_machine_state",
            sql: "SELECT value_json FROM config_machine_state WHERE state_key = 'authProfiles.store' LIMIT 1"
        ), shared.hasTable, let text = shared.row?["value_json"] as? String {
            storeObject = try Self.object(Data(text.utf8))
        }
        if storeObject == nil,
           let local = try querySQLiteSingleRow(
               at: resolvedAgentDir.appendingPathComponent("openclaw-agent.sqlite"),
               tableCheck: "auth_profile_store",
               sql: "SELECT store_json FROM auth_profile_store WHERE store_key = 'primary' LIMIT 1"
           ), local.hasTable, let text = local.row?["store_json"] as? String {
            storeObject = try Self.object(Data(text.utf8))
        }
        if storeObject == nil {
            storeObject = try json(resolvedAgentDir.appendingPathComponent("auth-profiles.json"))
        }
        guard let storeObject,
              let profiles = storeObject["profiles"] as? [String: Any] else { return nil }
        let googleProfiles = profiles.compactMap { id, raw -> (id: String, profile: [String: Any])? in
            guard let profile = raw as? [String: Any],
                  profile["type"] as? String == "oauth",
                  (profile["provider"] as? String)?.lowercased() == "google" else { return nil }
            return (id, profile)
        }
        guard !googleProfiles.isEmpty else { return nil }
        let lastGoodID = (storeObject["lastGood"] as? [String: Any])?["google"] as? String
        let selected = lastGoodID.flatMap { preferred in googleProfiles.first { $0.id == preferred } }
            ?? googleProfiles.sorted { lhs, rhs in
                let leftExpiry = Self.expirationSeconds(lhs.profile["expires"]) ?? -.infinity
                let rightExpiry = Self.expirationSeconds(rhs.profile["expires"]) ?? -.infinity
                return leftExpiry != rightExpiry ? leftExpiry > rightExpiry : lhs.id < rhs.id
            }.first!
        return try googleUltraOAuthCredential(
            entry: selected.profile,
            tokenKey: "access",
            expiryKey: "expires",
            accountID: (selected.profile["accountId"] as? String) ?? selected.id,
            email: selected.profile["email"] as? String,
            at: now
        )
    }

    private func fxGoogleAIUltraCredential(at now: Date, allowKeychainPrompt: Bool) throws -> AIAccountBalanceCredential? {
        let fxDir: URL
        if let override = environment["FX_HOME"]?.trimmingCharacters(in: .whitespacesAndNewlines), !override.isEmpty {
            let trimmed = override.hasSuffix("/") ? String(override.dropLast(override.reversed().prefix(while: { $0 == "/" }).count)) : override
            let homeTrimmed = home.path.hasSuffix("/") ? String(home.path.dropLast(home.path.reversed().prefix(while: { $0 == "/" }).count)) : home.path
            guard override.hasPrefix("/"), !trimmed.isEmpty, trimmed != homeTrimmed else {
                return nil
            }
            fxDir = URL(fileURLWithPath: trimmed)
        } else {
            fxDir = home.appendingPathComponent(".fx")
        }
        let data: Data?
        if let fileData = try fileRead(fxDir.appendingPathComponent("google-auth.json")) {
            data = fileData
        } else {
            do {
                data = try fxKeychainData(allowKeychainPrompt)
            } catch {
                throw AIAccountBalanceError.credentialsUnavailable
            }
        }
        guard let data else { return nil }
        let root = try Self.object(data)
        guard let activeSub = (root["active_account_sub"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
              !activeSub.isEmpty,
              let accounts = root["accounts"] as? [String: Any],
              !accounts.isEmpty else { return nil }
        guard let entry = accounts[activeSub] as? [String: Any] else {
            throw AIAccountBalanceError.invalidCredentials
        }
        return try googleUltraOAuthCredential(
            entry: entry,
            tokenKey: "access_token",
            expiryKey: "access_token_expires_at_s",
            accountID: (entry["subject"] as? String) ?? activeSub,
            email: entry["email"] as? String,
            at: now
        )
    }

    private func googleUltraOAuthCredential(
        entry: [String: Any],
        tokenKey: String,
        expiryKey: String,
        allowZeroExpiry: Bool = false,
        accountID: String?,
        email: String?,
        at now: Date
    ) throws -> AIAccountBalanceCredential {
        guard let token = (entry[tokenKey] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
              !token.isEmpty else {
            throw AIAccountBalanceError.invalidCredentials
        }
        if let rawExpiry = entry[expiryKey], !(rawExpiry is NSNull) {
            if allowZeroExpiry, Self.number(rawExpiry) == 0 {
                return try Self.credential(token: token, accountID: accountID, name: email)
            }
            guard let expiration = Self.expirationSeconds(rawExpiry), expiration > now.timeIntervalSince1970 + 60 else {
                throw AIAccountBalanceError.credentialsExpired
            }
        }
        return try Self.credential(token: token, accountID: accountID, name: email)
    }

    /// Reads at most one row from a verified regular non-symlink SQLite database without creating or modifying it.
    private func querySQLiteSingleRow(
        at url: URL,
        tableCheck: String,
        sql: String
    ) throws -> (hasTable: Bool, row: [String: Any]?)? {
        var info = stat()
        guard lstat(url.path, &info) == 0 else {
            if errno == ENOENT { return nil }
            throw AIAccountBalanceError.credentialsUnavailable
        }
        guard (info.st_mode & S_IFMT) == S_IFREG else {
            throw AIAccountBalanceError.credentialsUnavailable
        }
        // Resolve ancestor symlinks (such as /var -> /private/var on macOS) without dereferencing the leaf file.
        let parentPath = url.deletingLastPathComponent().path
        var resolvedParent = [CChar](repeating: 0, count: Int(PATH_MAX))
        guard realpath(parentPath, &resolvedParent) != nil else {
            throw AIAccountBalanceError.credentialsUnavailable
        }
        let resolvedParentString = String(
            decoding: resolvedParent.prefix(while: { $0 != 0 }).map(UInt8.init(bitPattern:)),
            as: UTF8.self
        )
        let openPath = resolvedParentString + "/" + url.lastPathComponent
        var database: OpaquePointer?
        let flags = SQLITE_OPEN_READONLY | SQLITE_OPEN_NOMUTEX | SQLITE_OPEN_NOFOLLOW
        guard sqlite3_open_v2(openPath, &database, flags, nil) == SQLITE_OK, let database else {
            sqlite3_close(database)
            throw AIAccountBalanceError.credentialsUnavailable
        }
        defer { sqlite3_close(database) }
        sqlite3_busy_timeout(database, 500)

        var checkStatement: OpaquePointer?
        let checkSQL = "SELECT 1 FROM sqlite_master WHERE type = 'table' AND name = ? LIMIT 1"
        guard sqlite3_prepare_v3(database, checkSQL, -1, UInt32(SQLITE_PREPARE_NO_VTAB), &checkStatement, nil) == SQLITE_OK,
              let checkStatement else {
            sqlite3_finalize(checkStatement)
            throw AIAccountBalanceError.credentialsUnavailable
        }
        defer { sqlite3_finalize(checkStatement) }
        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        guard sqlite3_bind_text(checkStatement, 1, tableCheck, -1, transient) == SQLITE_OK else {
            throw AIAccountBalanceError.credentialsUnavailable
        }
        let checkResult = sqlite3_step(checkStatement)
        guard checkResult == SQLITE_ROW || checkResult == SQLITE_DONE else {
            throw AIAccountBalanceError.credentialsUnavailable
        }
        if checkResult == SQLITE_DONE { return (false, nil) }

        var statement: OpaquePointer?
        guard sqlite3_prepare_v3(database, sql, -1, UInt32(SQLITE_PREPARE_NO_VTAB), &statement, nil) == SQLITE_OK,
              let statement else {
            sqlite3_finalize(statement)
            throw AIAccountBalanceError.credentialsUnavailable
        }
        defer { sqlite3_finalize(statement) }
        let result = sqlite3_step(statement)
        if result == SQLITE_DONE { return (true, nil) }
        guard result == SQLITE_ROW else { throw AIAccountBalanceError.credentialsUnavailable }
        var row: [String: Any] = [:]
        for index in 0..<sqlite3_column_count(statement) {
            let key = String(cString: sqlite3_column_name(statement, index))
            if sqlite3_column_type(statement, index) == SQLITE_TEXT,
               let text = sqlite3_column_text(statement, index) {
                let bytes = Int(sqlite3_column_bytes(statement, index))
                guard bytes <= 1_024 * 1_024 else { throw AIAccountBalanceError.invalidResponse }
                row[key] = String(cString: text)
            }
        }
        return (true, row)
    }

    /// Identifies a saved login when the provider's token is encrypted or its Keychain ACL blocks Zisla.
    /// This reports authentication state only. It never claims that a quota request can use the credential.
    func hasSignedInSession(for provider: AIProvider, at now: Date,
                            qoderRegion: AIAccountBalanceQoderRegion = .global) throws -> Bool {
        switch provider {
        case .copilot:
            return try copilotCLILogin() != nil
        case .coder:
            guard let data = try fileRead(qoderAuthFile(region: qoderRegion)) else { return false }
            return Self.isQoderEnvelope(data)
        case .workbuddy, .workbuddyAI:
            let filename = provider == .workbuddyAI ? "workbuddy-desktop-ai.info" : "workbuddy-desktop.info"
            let path = home.appendingPathComponent("Library/Application Support/CodeBuddyExtension/Data/Public/auth/" + filename)
            if try fileRead(URL(fileURLWithPath: path.path + ".logged-out")) != nil { return false }
            guard let root = try json(path),
                  let auth = root["auth"] as? [String: Any],
                  let account = root["account"] as? [String: Any],
                  let uid = (account["uid"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !uid.isEmpty,
                  let accessToken = auth["accessToken"], Self.hasStoredCredential(accessToken) else { return false }
            let domain = auth["domain"] as? String ?? ""
            let isInternational = domain == "workbuddy.ai" || domain.hasSuffix(".workbuddy.ai") || domain.hasSuffix("codebuddy.ai")
            guard domain.isEmpty || (provider == .workbuddyAI
                ? domain == "www.workbuddy.ai" || domain == "workbuddy.ai"
                : !isInternational) else { return false }
            let accessExpiry = Self.expirationSeconds(auth["expiresAt"])
            let refreshExpiry = Self.expirationSeconds(auth["refreshExpiresAt"])
            let accessExpired = accessExpiry.map { $0 <= now.timeIntervalSince1970 + 30 } ?? false
            let refreshExpired = refreshExpiry.map { $0 <= now.timeIntervalSince1970 + 30 } ?? false
            return !(accessExpired && (refreshExpiry == nil || refreshExpired))
        case .cursor, .grokBot:
            let database = CursorSessionActivityDetector.defaultUserDirectory(home: home)
                .appendingPathComponent("globalStorage/state.vscdb")
            let rows = DesktopAIStorage.rows(at: database, sql: """
            SELECT key, value FROM ItemTable
            WHERE key IN ('cursorAuth/accessToken', 'cursorAuth/refreshToken', 'cursorAuth/cachedEmail')
            """)
            let values = Dictionary(uniqueKeysWithValues: rows.compactMap { row -> (String, String)? in
                guard let key = row["key"] as? String, let value = row["value"] as? String else { return nil }
                return (key, value)
            })
            guard let access = values["cursorAuth/accessToken"],
                  let email = values["cursorAuth/cachedEmail"], !email.isEmpty else { return false }
            if access.hasPrefix("cursor-safe-storage:v1:") { return true }
            return (try? AISubscriptionCredentials.cursorCookie(token: access, now: now)) != nil
        default:
            return false
        }
    }

    private static func hasStoredCredential(_ value: Any) -> Bool {
        if let token = value as? String { return !token.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        return WorkBuddyCredentialProtection.isEncryptedField(value)
    }

    private func copilotCLILogin() throws -> (name: String, key: String, token: String?)? {
        struct User: Decodable, Equatable {
            let host: String
            let login: String
        }
        struct State: Decodable {
            let lastLoggedInUser: User?
            let loggedInUsers: [User]?
            let copilotTokens: [String: String]?
        }
        let path = directory("COPILOT_HOME", fallback: ".copilot").appendingPathComponent("config.json")
        guard let data = try fileRead(path) else { return nil }
        let decoder = JSONDecoder()
        decoder.allowsJSON5 = true
        guard let state = try? decoder.decode(State.self, from: data) else { throw AIAccountBalanceError.invalidCredentials }
        let users = state.loggedInUsers ?? []
        if users.isEmpty && state.lastLoggedInUser == nil { return nil }
        guard let user = state.lastLoggedInUser ?? (users.count == 1 ? users.first : nil),
              state.loggedInUsers?.contains(user) != false else { throw AIAccountBalanceError.credentialsUnavailable }
        guard ["https://github.com", "https://github.com/", "github.com"].contains(user.host.lowercased()) else {
            throw AIAccountBalanceError.unsupportedLogin
        }
        guard user.login.range(of: #"^[A-Za-z0-9_-]{1,100}\z"#, options: .regularExpression) != nil else {
            throw AIAccountBalanceError.invalidCredentials
        }
        let key = "https://github.com:" + user.login
        return (user.login, key, state.copilotTokens?[key])
    }

    private func qoderAuthFile(region: AIAccountBalanceQoderRegion) -> URL {
        let directory = region == .china ? "com.qodercn.app.stable" : "com.qoder.app.stable"
        return home.appendingPathComponent("Library/Application Support/\(directory)/auth.v1.dat")
    }

    private static func isQoderEnvelope(_ data: Data) -> Bool {
        data.starts(with: "v10".utf8) && data.count > 3 && (data.count - 3).isMultiple(of: 16)
    }

    private func qoderLocalCredential(region: AIAccountBalanceQoderRegion, at now: Date, allowPrompt: Bool) throws -> AIAccountBalanceCredential? {
        guard let data = try fileRead(qoderAuthFile(region: region)) else { return nil }
        let prefix = region == .china ? "Qoder CN App" : "Qoder App"
        guard Self.isQoderEnvelope(data),
              let password = providerPassword(prefix + " Safe Storage", prefix + " Key", allowPrompt) else {
            throw AIAccountBalanceError.credentialsUnavailable
        }
        guard let decoded = AISubscriptionCredentials.decryptChromiumData(data, password: password) else {
            throw AIAccountBalanceError.invalidCredentials
        }
        let root = try Self.object(decoded)
        guard let token = root["token"] as? String else { throw AIAccountBalanceError.invalidCredentials }
        if let raw = root["expiresAt"] {
            guard let expiry = Self.expirationSeconds(raw), expiry > now.timeIntervalSince1970 + 30 else {
                throw AIAccountBalanceError.credentialsExpired
            }
        }
        let user = root["user"] as? [String: Any]
        return try Self.credential(token: token, accountID: user?["id"] as? String, name: user?["email"] as? String,
                                   region: region == .china ? "cn" : "global")
    }

    private func geminiOAuthDocument() throws -> [String: Any]? {
        if let override = environment["GEMINI_CLI_HOME"], override.hasPrefix("/") {
            let root = URL(fileURLWithPath: override)
            if let nested = try json(root.appendingPathComponent(".gemini/oauth_creds.json")) {
                return nested
            }
            return try json(root.appendingPathComponent("oauth_creds.json"))
        }
        return try json(home.appendingPathComponent(".gemini/oauth_creds.json"))
    }

    private func grokCredential(token: String, accountID: String?, email: String?, at now: Date) throws -> AIAccountBalanceCredential {
        let resolvedID: String?
        if token.split(separator: ".", omittingEmptySubsequences: false).count == 3 {
            let claims = try Self.claims(token, at: now)
            resolvedID = accountID ?? claims["sub"] as? String
        } else {
            resolvedID = accountID
        }
        return try Self.credential(token: token, accountID: resolvedID, name: email)
    }

    private func attachKimiHeaders(_ credential: inout AIAccountBalanceCredential, base: URL) throws {
        credential.headers = ["X-Msh-Platform": "kimi_code_cli", "X-Msh-Version": "1.0.0"]
        if let data = try fileRead(base.appendingPathComponent("device_id")),
           let value = String(data: data, encoding: .utf8) {
            credential.headers["X-Msh-Device-Id"] = try Self.header(value.trimmingCharacters(in: .whitespacesAndNewlines))
        }
    }

    /// Reads ZCode's `setting.json`, `config.json`, and in-memory AES-256-GCM `credentials.json`.
    /// A present credential store supersedes plaintext mirrors; undecryptable or missing entries fail closed.
    private func zcodeCredential() throws -> AIAccountBalanceCredential? {
        let baseRoot = environment["ZCODE_DATA_BASE_DIR"].flatMap { $0.hasPrefix("/") ? URL(fileURLWithPath: $0) : nil } ?? home
        let base = baseRoot.appendingPathComponent(".zcode/v2")
        guard let config = try json(base.appendingPathComponent("config.json")),
              let providers = config["provider"] as? [String: Any],
              let settings = try json(base.appendingPathComponent("setting.json")) else { return nil }
        let families: [String]
        if let rawDomain = settings["providerFamilyDomain"] as? String {
            let domain = rawDomain.trimmingCharacters(in: .whitespacesAndNewlines)
            guard domain == "zai" || domain == "bigmodel" else { return nil }
            families = [domain]
        } else {
            families = ["zai", "bigmodel"]
        }
        var sawInactive = false
        for family in families {
            let selection = settings["providerFamilyConnectionSelections"] as? [String: [String: Any]]
            let kind = (selection?[family]?["kind"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
            let providerID: String?
            if let kind, !kind.isEmpty {
                switch kind {
                case "start-plan":
                    providerID = "builtin:\(family)-start-plan"
                case "individual-coding-plan", "team-coding-plan":
                    providerID = "builtin:\(family)-coding-plan"
                default:
                    continue
                }
            } else {
                let selected = (settings["modelProviderFamilySelectedKeys"] as? [String: String])?[family]?
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                if let selected, let prefix = ["coding-plan:", "preset:"].first(where: { selected.hasPrefix($0) }) {
                    providerID = String(selected.dropFirst(prefix.count)).trimmingCharacters(in: .whitespacesAndNewlines)
                } else {
                    providerID = nil
                }
            }
            let isStartPlan = providerID == "builtin:\(family)-start-plan"
            let isCodingPlan = providerID == "builtin:\(family)-coding-plan"
            guard let providerID, isStartPlan || isCodingPlan,
                  let provider = providers[providerID] as? [String: Any] else { continue }
            if provider["enabled"] as? Bool == false {
                let reason = (provider["systemDisabledReason"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                if reason.isEmpty || reason == "oauth_provider_inactive" {
                    sawInactive = true
                    continue
                }
            }
            let store = try json(base.appendingPathComponent("credentials.json"))
            let secret = zcodeCredentialSecret()
            if isStartPlan {
                let token: String
                if let store {
                    guard let encrypted = store["zcodejwttoken"] as? String,
                          let decrypted = Self.decryptZcodeCredential(encrypted, secret: secret) else {
                        throw AIAccountBalanceError.credentialsUnavailable
                    }
                    token = decrypted
                } else if let mirror = (provider["options"] as? [String: Any])?["apiKey"] as? String, !mirror.isEmpty {
                    token = mirror
                } else {
                    throw AIAccountBalanceError.invalidCredentials
                }
                var credential = try Self.credential(token: token, region: "start-plan")
                if let telemetry = try? json(base.appendingPathComponent("telemetry-state.json")),
                   let deviceMid = (telemetry["deviceMid"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
                   let safeMid = try? Self.header(deviceMid) {
                    credential.headers["X-Device-Mid"] = safeMid
                }
                return credential
            }
            let token: String
            if let store {
                guard let selectionKind = kind, !selectionKind.isEmpty,
                      let identity = Self.zcodeStoredProfileIdentity(store: store, family: family, secret: secret) else {
                    throw AIAccountBalanceError.credentialsUnavailable
                }
                let keyName = "account-provider:coding-plan:account:\(family)-\(selectionKind):account:\(Self.encodeURIComponent(identity)):api-key"
                guard let encrypted = store[keyName] as? String,
                      let decrypted = Self.decryptZcodeCredential(encrypted, secret: secret) else {
                    throw AIAccountBalanceError.credentialsUnavailable
                }
                token = decrypted
            } else {
                guard let mirror = (provider["options"] as? [String: Any])?["apiKey"] as? String else {
                    throw AIAccountBalanceError.invalidCredentials
                }
                token = mirror
            }
            return try Self.credential(token: token, region: family)
        }
        if sawInactive { return nil }
        throw AIAccountBalanceError.unsupportedLogin
    }

    private func zcodeCredentialSecret() -> String {
        if let explicit = environment["ZCODE_CREDENTIAL_SECRET"]?.trimmingCharacters(in: .whitespacesAndNewlines), !explicit.isEmpty {
            return explicit
        }
        let user = username.isEmpty ? "unknown" : username
        return "zcode-credential-fallback:darwin:\(home.path):\(user)"
    }

    /// Reproduces ZCode's `enc:v1:<iv>.<tag>.<cipher>` AES-256-GCM decryption in memory without touching Keychain.
    static func decryptZcodeCredential(_ value: String, secret: String) -> String? {
        let prefix = "enc:v1:"
        guard value.hasPrefix(prefix) else { return nil }
        let parts = value.dropFirst(prefix.count).split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 3,
              let iv = decodeBase64URL(String(parts[0])), iv.count == 12,
              let tag = decodeBase64URL(String(parts[1])), tag.count == 16,
              let cipher = decodeBase64URL(String(parts[2])) else { return nil }
        let digest = SHA256.hash(data: Data(secret.utf8))
        let key = SymmetricKey(data: digest)
        guard let nonce = try? AES.GCM.Nonce(data: iv),
              let sealed = try? AES.GCM.SealedBox(nonce: nonce, ciphertext: cipher, tag: tag),
              let plainData = try? AES.GCM.open(sealed, using: key),
              let plain = String(data: plainData, encoding: .utf8), !plain.isEmpty else { return nil }
        return plain
    }

    private static func zcodeStoredProfileIdentity(store: [String: Any], family: String, secret: String) -> String? {
        guard let encrypted = store["oauth:\(family):user_info"] as? String,
              let profileText = decryptZcodeCredential(encrypted, secret: secret),
              let profile = try? object(Data(profileText.utf8)) else { return nil }
        let normalizedProfile = profile["id"] is String && profile["username"] is String && profile["displayName"] is String
        let rawIdentity = normalizedProfile ? (profile["id"] as? String) : (family == "zai" ? profile["user_id"] as? String : nil)
        let identity = rawIdentity?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return identity.isEmpty ? nil : identity
    }

    private static func encodeURIComponent(_ value: String) -> String {
        let allowed = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_.!~*'()")
        return value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value
    }

    private static func decodeBase64URL(_ value: String) -> Data? {
        guard !value.isEmpty else { return nil }
        var base64 = value.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        base64 += String(repeating: "=", count: (4 - base64.count % 4) % 4)
        return Data(base64Encoded: base64)
    }

    private func envToken(_ keys: [String]) -> String? {
        for key in keys {
            guard let raw = environment[key]?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else { continue }
            return raw
        }
        return nil
    }

    /// Accepts only absolute home overrides so relative environment values cannot redirect credential reads.
    private func directory(_ key: String, fallback: String) -> URL {
        if let path = environment[key], path.hasPrefix("/") { return URL(fileURLWithPath: path) }
        return home.appendingPathComponent(fallback)
    }

    private func json(_ path: URL) throws -> [String: Any]? {
        try fileRead(path).map(Self.object)
    }

    /// Normalizes Unix seconds, Unix milliseconds (> 20e9), or ISO-8601 expiry timestamps to Unix seconds.
    static func expirationSeconds(_ value: Any?) -> Double? {
        if let numeric = number(value) {
            return numeric > 20_000_000_000 ? numeric / 1_000 : numeric
        }
        if let text = value as? String {
            let fractional = ISO8601DateFormatter()
            fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            if let date = fractional.date(from: text) ?? ISO8601DateFormatter().date(from: text) {
                return date.timeIntervalSince1970
            }
        }
        return nil
    }

    /// Bounds credential headers to printable ASCII, rejecting control bytes before URLSession receives them.
    static func header(_ value: String) throws -> String {
        guard !value.isEmpty, value.utf8.count <= 32 * 1_024,
              value.unicodeScalars.allSatisfy({ (0x20...0x7e).contains($0.value) }) else {
            throw AIAccountBalanceError.invalidCredentials
        }
        return value
    }

    /// Validates authentication fields independently from the optional, bounded display name.
    private static func credential(token: String, accountID: String? = nil,
                                   name: String? = nil, region: String? = nil) throws -> AIAccountBalanceCredential {
        let token = try header(token)
        let accountID = try accountID.map(header)
        let name = name.map { String(String(String.UnicodeScalarView($0.unicodeScalars.filter {
            !CharacterSet.controlCharacters.contains($0) && !CharacterSet.newlines.contains($0)
        })).prefix(160)) }
        return .init(token: token, accountID: accountID, accountName: name, region: region)
    }

    /// Decodes local JWT metadata and optionally checks expiry with a safety margin; this does not verify signatures.
    /// Claims can identify an account but cannot establish authentication or authorize another host.
    static func claims(_ token: String, at now: Date, checkExpiration: Bool = true) throws -> [String: Any] {
        let token = try header(token)
        let parts = token.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 3 else { throw AIAccountBalanceError.invalidCredentials }
        var payload = String(parts[1]).replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        payload += String(repeating: "=", count: (4 - payload.count % 4) % 4)
        guard let data = Data(base64Encoded: payload) else { throw AIAccountBalanceError.invalidCredentials }
        let claims = try object(data)
        if checkExpiration {
            guard let expiry = number(claims["exp"]), expiry > now.timeIntervalSince1970 + 60 else {
                throw AIAccountBalanceError.credentialsExpired
            }
        }
        return claims
    }

    /// Requires a bounded JSON object so malformed or oversized input cannot become a missing quota.
    static func object(_ data: Data) throws -> [String: Any] {
        guard data.count <= 1_024 * 1_024, let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw AIAccountBalanceError.invalidResponse
        }
        return root
    }

    /// Reads the two host overrides from Zed's JSONC settings without interpreting unrelated configuration.
    private static func zedSettings(_ data: Data) throws -> [String: Any] {
        guard data.count <= 1_024 * 1_024 else { throw AIAccountBalanceError.invalidResponse }
        struct Settings: Decodable {
            var server_url: String?
            var credentials_url: String?
        }
        let decoder = JSONDecoder()
        decoder.allowsJSON5 = true
        guard let settings = try? decoder.decode(Settings.self, from: data) else { throw AIAccountBalanceError.invalidResponse }
        return ["server_url": settings.server_url, "credentials_url": settings.credentials_url].compactMapValues { $0 }
    }

    /// Rejects booleans and nonfinite values even though Foundation bridges JSON booleans as NSNumber.
    static func number(_ value: Any?) -> Double? {
        if let value = value as? NSNumber, CFGetTypeID(value) != CFBooleanGetTypeID() {
            return value.doubleValue.isFinite ? value.doubleValue : nil
        }
        if let value = value as? String, !value.isEmpty, let number = Double(value), number.isFinite { return number }
        return nil
    }

    /// Refuses final symlinks and nonregular files, using nonblocking open so a FIFO cannot stall polling.
    /// The 1 MiB limit is enforced again while reading to cover file growth, and every descriptor is closed.
    static func readRegularFile(_ url: URL) throws -> Data? {
        let descriptor = open(url.path, O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC)
        guard descriptor >= 0 else {
            if errno == ENOENT { return nil }
            throw AIAccountBalanceError.credentialsUnavailable
        }
        defer { close(descriptor) }
        var info = stat()
        guard fstat(descriptor, &info) == 0, (info.st_mode & S_IFMT) == S_IFREG,
              info.st_size >= 0, info.st_size <= 1_024 * 1_024 else {
            throw AIAccountBalanceError.credentialsUnavailable
        }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 16 * 1_024)
        while true {
            let count = read(descriptor, &buffer, buffer.count)
            guard count >= 0 else { throw AIAccountBalanceError.credentialsUnavailable }
            if count == 0 { return data }
            guard data.count + count <= 1_024 * 1_024 else { throw AIAccountBalanceError.credentialsUnavailable }
            data.append(contentsOf: buffer.prefix(count))
        }
    }
}
