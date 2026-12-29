import Foundation
import Testing
@testable import ZislaCore
@testable import ZislaKit

@Suite(.serialized)
struct AIAccountBalanceServiceTests {
    private let now = Date(timeIntervalSince1970: 1_910_000_000)

    @Test func encryptedSignInStatusSurvivesUnavailableQuotaKeyAndCursorPromptIsOneShot() async throws {
        BalanceURLProtocol.configure(["/api/usage-summary": [
            .json(#"{"individualUsage":{"plan":{"used":900,"limit":1000}}}"#),
        ]])
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [BalanceURLProtocol.self]
        let service = AIAccountBalanceService(credentials: { _, _, _ in throw AIAccountBalanceError.credentialsUnavailable },
                                              promptedCredentials: { provider, _, _ in
                                                  #expect(provider == .cursor)
                                                  return .init(token: "fixture-cookie", accountID: "fixture-user", isWebsiteCookie: true)
                                              },
                                              signedInWithoutQuota: { provider, time, _ in provider == AIProvider.cursor && time == self.now },
                                              configuration: configuration,
                                              now: { self.now })

        let status = await service.credentialStatuses(for: [.cursor])
        #expect(status.first?.status == .signedIn)
        #expect(try await service.accountBalances(for: [.cursor]).first?.status == .credentialsUnavailable)
        #expect(BalanceURLProtocol.requests.isEmpty)

        let result = try await service.accountBalances(for: [.grokBot], qoderRegions: [], geminiSources: [], authorizing: (.grokBot, nil))
        #expect(result.first?.status == .available)
        #expect(BalanceURLProtocol.requests.contains { $0.url?.path == "/api/usage-summary" })
        let countAfterAuthorization = BalanceURLProtocol.requests.count
        #expect(try await service.accountBalances(for: [.cursor]).first?.status == .credentialsUnavailable)
        #expect(BalanceURLProtocol.requests.count == countAfterAuthorization)
    }

    @Test(arguments: AIAccountBalanceQoderRegion.allCases)
    func qoderAuthorizationOnlyAffectsTheRequestedRegionOnce(region: AIAccountBalanceQoderRegion) async throws {
        BalanceURLProtocol.configure(["/sash/api/v2/me/usage": [
            .json(#"{"qoderUsage":{"userQuota":{"total":100,"used":9}}}"#),
        ]])
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [BalanceURLProtocol.self]
        let service = AIAccountBalanceService(credentials: { _, _, _ in throw AIAccountBalanceError.credentialsUnavailable },
                                              promptedCredentials: { provider, _, selected in
                                                  #expect(provider == .coder && selected == region)
                                                  return .init(token: "fixture", region: selected == .china ? "cn" : "global")
                                              }, configuration: configuration)
        let rows = try await service.accountBalances(for: [.coder, .copilot], qoderRegions: [.global, .china],
                                                     geminiSources: [], authorizing: (.coder, region))
        #expect(rows.first { $0.qoderRegion == region }?.windows.first?.remainingPercent == 91)
        #expect(rows.filter { $0.status == .credentialsUnavailable }.count == 2)
        #expect(try await service.accountBalances(for: [.coder], qoderRegions: [region]).first?.status == .credentialsUnavailable)
        #expect(BalanceURLProtocol.requests.count == 1)
        let request = try #require(BalanceURLProtocol.requests.first)
        #expect(request.url?.host == (region == .china ? "openapi.qoder.com.cn" : "openapi.qoder.sh"))
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer fixture")
        #expect(request.value(forHTTPHeaderField: "Cookie") == nil)
    }

    @Test func copilotAuthorizationCannotLeakIntoALaterRefresh() async throws {
        BalanceURLProtocol.configure(["/copilot_internal/user": [.json(#"{"quota_snapshots":{"chat":{"percent_remaining":17}}}"#)]])
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [BalanceURLProtocol.self]
        let service = AIAccountBalanceService(credentials: { _, _, _ in throw AIAccountBalanceError.credentialsUnavailable },
                                              promptedCredentials: { provider, _, _ in
                                                  #expect(provider == .copilot)
                                                  return .init(token: "fixture-copilot")
                                              }, signedInWithoutQuota: { provider, _, _ in provider == .copilot },
                                              configuration: configuration)
        #expect(await service.credentialStatuses(for: [.copilot]).first?.status == .signedIn)
        _ = try await service.accountBalances(for: [.claude], qoderRegions: [], geminiSources: [], authorizing: (.copilot, nil))
        #expect(try await service.accountBalances(for: [.copilot]).first?.status == .credentialsUnavailable)
        #expect(BalanceURLProtocol.requests.isEmpty)
        let rows = try await service.accountBalances(for: [.copilot], qoderRegions: [], geminiSources: [], authorizing: (.copilot, nil))
        #expect(rows.first?.windows.first?.remainingPercent == 17)
        #expect(try await service.accountBalances(for: [.copilot]).first?.status == .credentialsUnavailable)
        #expect(BalanceURLProtocol.requests.count == 1)
        let request = try #require(BalanceURLProtocol.requests.first)
        #expect(request.url?.absoluteString == "https://api.github.com/copilot_internal/user")
        #expect(request.value(forHTTPHeaderField: "Authorization") == "token fixture-copilot")
        #expect(!String(describing: rows).contains("fixture-copilot"))
    }

    @Test func externalBillingDoesNotRequestNewCredentialsOrPublishZeroQuota() async throws {
        BalanceURLProtocol.configure(["/sash/api/v2/me/usage": [.json(#"{"result":{"displayMode":"enterprise"}}"#)]])
        let service = makeService(credentials: { provider, _, _ in
            if provider == .gemini { throw AIAccountBalanceError.queryUnsupported }
            return .init(token: "fixture", region: "global")
        })
        let result = try await service.accountBalances(for: [.coder, .gemini], qoderRegions: [.global], geminiSources: [.cli])
        #expect(result.count == 2 && result.allSatisfy { $0.status == .queryUnsupported && $0.severity == nil })
        #expect(BalanceURLProtocol.requests.count == 1)
    }

    @Test func corruptCredentialsAreNotMaskedByStoredLoginMetadata() async {
        let service = AIAccountBalanceService(credentials: { _, _, _ in throw AIAccountBalanceError.invalidCredentials },
                                              signedInWithoutQuota: { _, _, _ in true })
        let rows = await service.credentialStatuses(for: [.coder, .copilot])
        #expect(rows.count == 3 && rows.allSatisfy { $0.status == .credentialsUnavailable })
    }

    @Test func everyProviderKeepsItsOwnQuotaSupportWithLocalSignIn() async {
        BalanceURLProtocol.configure([:])
        let service = makeService(muse: { Data("{}".utf8) }, antigravity: {
            .init(windows: [.init(id: "quota", kind: .weekly, remainingPercent: 80)],
                  accountID: nil, accountName: nil, sourceDetail: .cli)
        }, geminiAppCookie: { "SID=fixture" })
        let rows = await service.credentialStatuses(for: Set(AIProvider.allCases))
        #expect(Set(rows.flatMap(\.providers)) == Set(AIProvider.allCases))
        #expect(Set(rows.map(\.id)).count == rows.count)
        for row in rows {
            for provider in row.providers {
                let expected: AIAccountBalanceStatus = switch provider {
                case .harness, .pi, .orca: .connectedAccount
                case .qwen, .doubao: .queryUnsupported
                case .gemini where row.quotaGroup == "amp": .queryUnsupported
                case .gemini where AIAccountBalanceGeminiSource(rawValue: row.quotaGroup ?? "")?.isThirdPartyUltraAgent == true: .notSignedIn
                default: .available
                }
                #expect(row.status == expected, "\(provider) login must not enable an unsupported quota")
            }
        }
        #expect(BalanceURLProtocol.requests.isEmpty)
    }

    @Test func everyProviderReportsAnIsolatedStateWithoutCredentials() async throws {
        BalanceURLProtocol.configure([:])
        let service = makeService(credentials: { _, _, _ in nil })
        for provider in AIProvider.allCases {
            let credentials = await service.credentialStatuses(for: [provider])
            let results = try await service.accountBalances(for: [provider], qoderRegions: [.china, .global])
            #expect(Set(credentials.map(\.id)).count == credentials.count, "\(provider) has colliding login sources")
            #expect(!results.isEmpty && results.allSatisfy { $0.providers == [provider] && $0.windows.isEmpty && $0.severity == nil })
            for row in results {
                let expected: AIAccountBalanceStatus = switch provider {
                case .harness, .pi, .orca: .connectedAccount
                case .qwen, .doubao: .queryUnsupported
                case .coder, .trae, .delta: .additionalCredentialsRequired
                case .gemini where row.quotaGroup == "app": .additionalCredentialsRequired
                case .gemini where row.quotaGroup == "amp": .queryUnsupported
                default: .notSignedIn
                }
                #expect(row.status == expected, "\(provider) must distinguish login, billing and unsupported quotas")
            }
        }
        #expect(BalanceURLProtocol.requests.isEmpty)
    }

    @Test(arguments: [AIProvider.codex, .gpt])
    func openAIQuotaUsesNativeClientHeadersAndPreservesSelectedAccount(provider: AIProvider) async throws {
        BalanceURLProtocol.configure(["/backend-api/wham/usage": [
            .json(#"{"rate_limit":{"primary_window":{"used_percent":80,"limit_window_seconds":18000}}}"#),
        ]])
        let row = try #require(try await makeService().accountBalances(for: [provider]).first)
        #expect(row.status == .available && row.windows.first?.remainingPercent == 20)
        let request = try #require(BalanceURLProtocol.requests.first)
        #expect(request.url?.absoluteString == "https://chatgpt.com/backend-api/wham/usage")
        #expect(request.value(forHTTPHeaderField: "User-Agent") == "codex-cli")
        #expect(request.value(forHTTPHeaderField: "ChatGPT-Account-Id") == "fixture-account")
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer fixture-secret")
        #expect(request.value(forHTTPHeaderField: "Cookie") == nil)
    }

    @Test func configuredProxyRecoversOpenAIQuotaWithoutRoutingOtherProviders() async throws {
        let usage = BalanceURLProtocol.Response.json(#"{"rate_limit":{"primary_window":{"used_percent":80,"limit_window_seconds":18000}}}"#)
        BalanceURLProtocol.configure([
            "/backend-api/wham/usage": [.init(error: .timedOut), usage, usage],
            "/api/oauth/usage": [.json(#"{"five_hour":{"utilization":30}}"#)],
        ])
        let service = AIAccountBalanceService(credentials: { _, _, _ in .init(token: "fixture-secret", accountID: "fixture-account") },
                                              makeSession: { configuration in
                                                  let proxy = configuration.connectionProxyDictionary?["HTTPSProxy"] as? String
                                                  configuration.protocolClasses = [BalanceURLProtocol.self]
                                                  configuration.httpAdditionalHeaders = ["X-Fixture-Route": proxy ?? "direct"]
                                                  return URLSession(configuration: configuration)
                                              })
        let proxy = "http://proxy.example.test:7897"
        #expect(try await service.accountBalances(for: [.gpt]).first?.status == .unavailable)
        #expect(service.setOpenAIQuotaProxy(url: proxy, enabled: true))
        #expect(!service.setOpenAIQuotaProxy(url: proxy, enabled: true))
        let rows = try await service.accountBalances(for: [.gpt, .claude])
        #expect(rows.first { $0.providers == [.gpt] }?.windows.first?.remainingPercent == 20)
        #expect(rows.first { $0.providers == [.claude] }?.status == .available)
        #expect(service.setOpenAIQuotaProxy(url: proxy, enabled: false))
        #expect(try await service.accountBalances(for: [.codex]).first?.status == .available)

        let requests = BalanceURLProtocol.requests
        #expect(requests.filter { $0.url?.host == "chatgpt.com" }.map { $0.value(forHTTPHeaderField: "X-Fixture-Route") }
            == ["direct", "proxy.example.test", "direct"])
        #expect(requests.first { $0.url?.host == "api.anthropic.com" }?.value(forHTTPHeaderField: "X-Fixture-Route") == "direct")
    }

    @Test func credentialPreflightSeparatesRegionsAndSourcesWithoutSendingQuotaRequests() async {
        BalanceURLProtocol.configure([:])
        let service = makeService(credentials: { provider, _, region in
            if provider == .coder { return region == .china ? .init(token: "fixture-cn") : nil }
            if provider == .zed { throw AIAccountBalanceError.credentialsUnavailable }
            if provider == .delta { return nil }
            return .init(token: "fixture-native")
        })
        let rows = await service.credentialStatuses(for: [.coder, .gemini, .zed, .delta])
        #expect(rows.first { $0.qoderRegion == .china }?.status == .available)
        #expect(rows.first { $0.qoderRegion == .global }?.status == .additionalCredentialsRequired)
        #expect(rows.first { $0.providers.contains(.gemini) && $0.quotaGroup == "cli" }?.status == .available)
        #expect(rows.first { $0.providers.contains(.gemini) && $0.quotaGroup == "app" }?.status != .available)
        #expect(rows.first { $0.providers.contains(.zed) }?.status == .credentialsUnavailable)
        #expect(rows.first { $0.providers.contains(.delta) }?.status == .additionalCredentialsRequired)
        #expect(BalanceURLProtocol.requests.isEmpty)
    }

    @Test(arguments: [Set<AIProvider>([.delta]), [.zed, .delta]])
    func deltaUsesTheSharedHostedBudgetOnceAndKeepsPredictionsWithZed(providers: Set<AIProvider>) async throws {
        BalanceURLProtocol.configure([
            "/frontend/billing/usage": [.json(#"{"current_usage":{"token_spend":{"limit_in_cents":2000,"spend_in_cents":1800},"edit_predictions":{"limit":100,"used":100}}}"#)],
            "/frontend/billing/subscriptions/current": [.json(#"{"subscription":{"period":{"end_at":2000000000}}}"#)],
        ])
        let service = makeService(credentials: { provider, _, _ in
            #expect(providers.contains(provider))
            return .init(token: "zed.session=fixture", isWebsiteCookie: true)
        })
        let ready = await service.credentialStatuses(for: providers)
        #expect(ready.first { $0.providers.contains(.delta) }?.status == .available)
        #expect(BalanceURLProtocol.requests.isEmpty)
        let rows = try await service.accountBalances(for: providers)
        let delta = AIAccountBalanceCatalog.displayedBalances(rows, monitoredProviders: providers, displayedProviders: [.delta])
        let reading = try #require(delta.first)
        #expect(delta.count == 1 && reading.providers == [.delta] && reading.updatedAt == now)
        #expect(reading.status == .available && reading.severity == .critical)
        #expect(reading.windows == [.init(id: "token_spend", kind: .budget, remainingPercent: 10, remaining: 2,
                                          limit: 20, unit: .usd, resetsAt: Date(timeIntervalSince1970: 2_000_000_000))])
        let windows = rows.flatMap(\.windows)
        let budgets = windows.filter { $0.kind == .budget }
        #expect(budgets.count == 1)
        let zed = AIAccountBalanceCatalog.displayedBalances(rows, monitoredProviders: providers, displayedProviders: [.zed])
        #expect(zed.flatMap(\.windows).map(\.kind) == (providers.contains(.zed) ? [.budget, .predictions] : []))
        #expect(Set(rows.map(\.id)).count == rows.count)
        #expect(!String(describing: rows).contains("zed.session=fixture"))
        #expect(BalanceURLProtocol.requests.map(\.url?.path) == ["/frontend/billing/usage", "/frontend/billing/subscriptions/current"])
        #expect(BalanceURLProtocol.requests.allSatisfy {
            $0.url?.host == "cloud.zed.dev" && $0.value(forHTTPHeaderField: "Cookie") == "zed.session=fixture"
        })
    }

    @Test func deltaRequiresWebsiteBillingAndNeverInfersACapFromPredictions() async throws {
        BalanceURLProtocol.configure([:])
        let missing = try await makeService(credentials: { _, _, _ in nil }).accountBalances(for: [.delta])
        #expect(missing.first?.status == .additionalCredentialsRequired && missing.first?.detailKey == "需要网站登录凭据，桌面登录暂不能用于额度查询")
        #expect(BalanceURLProtocol.requests.isEmpty)
        BalanceURLProtocol.configure(["/frontend/billing/usage": [
            .init(status: 401),
            .json(#"{"current_usage":{"edit_predictions":{"limit":null},"token_spend":{"limit_in_cents":0}}}"#),
            .json(#"{"current_usage":{"token_spend":{"limit_in_cents":500,"spend_in_cents":-1}}}"#),
            .json(#"{"current_usage":{"token_spend":{"limit_in_cents":500},"token_spend_in_cents":500}}"#),
        ]])
        let service = makeService(credentials: { _, _, _ in .init(token: "zed.session=fixture", isWebsiteCookie: true) })
        for status in [AIAccountBalanceStatus.credentialsExpired, .unavailable, .invalidResponse] {
            let row = try #require(try await service.accountBalances(for: [.delta]).first)
            #expect(row.status == status && row.windows.isEmpty && row.severity == nil)
        }
        let recovered = try #require(try await service.accountBalances(for: [.delta]).first)
        #expect(recovered.severity == .exhausted && recovered.windows.first?.resetsAt == nil)
    }

    @Test func sharingZedBillingKeepsTheBudgetIdentityAndPropagatesFailures() async throws {
        let budget = BalanceURLProtocol.Response.json(#"{"current_usage":{"token_spend":{"limit_in_cents":100,"spend_in_cents":50}}}"#)
        BalanceURLProtocol.configure(["/frontend/billing/usage": [budget, budget, .init(status: 429),
                                                                  .json(#"{"current_usage":{"edit_predictions":{"limit":null}}}"#),
                                                                  .json(#"{"plan":{"usage":{"edit_predictions":{"limit":"unlimited","used":1}}}}"#)]])
        let service = makeService(credentials: { _, _, _ in .init(token: "zed.session=fixture", isWebsiteCookie: true) })
        let delta = try #require(try await service.accountBalances(for: [.delta]).first)
        let shared = try await service.accountBalances(for: [.zed, .delta])
        #expect(shared.count == 1 && shared.first?.providers == [.zed, .delta])
        #expect(shared.first?.noticeID == delta.noticeID, "Enabling Zed must not rearm the same budget alert")
        let limited = try await service.accountBalances(for: [.zed, .delta])
        #expect(limited.first { $0.providers.contains(.delta) }?.status == .rateLimited)
        let predictions = try await service.accountBalances(for: [.zed, .delta])
        #expect(predictions.first { $0.providers == [.zed] }?.windows.first?.unlimited == true)
        let unavailable = try #require(predictions.first { $0.providers == [.delta] })
        #expect(unavailable.status == .unavailable && unavailable.severity == nil)
        #expect(unavailable.detailKey == nil && unavailable.updatedAt == nil)
        #expect(try await service.accountBalances(for: [.delta]).first?.status == .invalidResponse)
    }

    @Test func zedPredictionOnlyBillingKeepsTheSameAlertWhenDeltaIsToggled() async throws {
        let usage = BalanceURLProtocol.Response.json(#"{"current_usage":{"edit_predictions":{"limit":100,"used":100}}}"#)
        BalanceURLProtocol.configure(["/frontend/billing/usage": [usage, usage]])
        let service = makeService(credentials: { _, _, _ in .init(token: "zed.session=fixture", isWebsiteCookie: true) })
        let zed = try #require(try await service.accountBalances(for: [.zed]).first)
        let shared = try await service.accountBalances(for: [.zed, .delta])
        #expect(zed.severity == .exhausted && zed.windows.map(\.kind) == [.predictions])
        #expect(shared.first { $0.providers == [.zed] }?.noticeID == zed.noticeID)
        #expect(shared.first { $0.providers == [.delta] }?.noticeID != zed.noticeID)
    }

    @MainActor @Test(arguments: [false, true])
    func togglingDeltaKeepsPredictionAlertsDismissedAndAllowsBudgetEscalation(startShared: Bool) async throws {
        let warning = BalanceURLProtocol.Response.json(#"{"current_usage":{"token_spend":{"limit_in_cents":100,"spend_in_cents":80},"edit_predictions":{"limit":5,"used":5}}}"#)
        let critical = BalanceURLProtocol.Response.json(#"{"current_usage":{"token_spend":{"limit_in_cents":100,"spend_in_cents":90},"edit_predictions":{"limit":5,"used":5}}}"#)
        BalanceURLProtocol.configure(["/frontend/billing/usage": [warning, warning, critical, critical]])
        let service = makeService(credentials: { _, _, _ in .init(token: "zed.session=fixture", isWebsiteCookie: true) })
        let queue = SideNoticeQueue(), notices = AIAccountBalanceNoticeController(queue: queue)
        defer { queue.removeAll() }
        for (index, shared) in [startShared, !startShared, !startShared, startShared].enumerated() {
            let providers: Set<AIProvider> = shared ? [.zed, .delta] : [.zed]
            let rows = try await service.accountBalances(for: providers)
            if !shared { #expect(rows.count == 1 && rows.first?.windows.count == 2) }
            if index == 0 {
                notices.update(balances: rows, settings: FeatureSettings(aiAccountBalanceMonitoredProviders: []), language: .english)
                #expect(queue.left.isEmpty, "Disabled providers must not publish pending balance readings")
            }
            notices.update(balances: rows, settings: FeatureSettings(aiAccountBalanceMonitoredProviders: providers), language: .english)
            switch index {
            case 0:
                #expect(Set(queue.left.compactMap { $0.metadata?["quotaSeverity"] }) == [String(AIAccountQuotaSeverity.warning.rawValue), String(AIAccountQuotaSeverity.exhausted.rawValue)])
            case 2:
                #expect(queue.left.count == 1 && queue.left.first?.metadata?["quotaSeverity"] == String(AIAccountQuotaSeverity.critical.rawValue))
            default:
                #expect(queue.left.isEmpty, "Changing Delta must not repeat a dismissed quota notice")
            }
            queue.removeAll()
        }
    }

    @Test func invalidZedPredictionsDoNotHideAValidDeltaBudget() async throws {
        let malformed = BalanceURLProtocol.Response.json(#"{"current_usage":{"token_spend":{"limit_in_cents":100,"spend_in_cents":90},"edit_predictions":{"limit":"invalid"}}}"#)
        BalanceURLProtocol.configure(["/frontend/billing/usage": [
            malformed, malformed, .json(#"{"current_usage":{"edit_predictions":{"limit":"invalid"}}}"#),
        ]])
        let service = makeService(credentials: { _, _, _ in .init(token: "zed.session=fixture", isWebsiteCookie: true) })
        let rows = try await service.accountBalances(for: [.zed, .delta])
        let delta = try #require(rows.first { $0.providers.contains(.delta) })
        #expect(delta.status == .available && delta.severity == .critical && delta.updatedAt == now)
        #expect(delta.windows.map(\.kind) == [.budget] && delta.windows.first?.remainingPercent == 10)
        #expect(rows.flatMap(\.windows).count == 1)
        #expect(BalanceURLProtocol.requests.filter { $0.url?.path == "/frontend/billing/usage" }.count == 1)
        #expect(try await service.accountBalances(for: [.zed]).first?.status == .invalidResponse)
        #expect(try await service.accountBalances(for: [.zed, .delta]).first?.status == .invalidResponse)
    }

    @Test func nativeZedLoginCannotEnableDeltaOrProvideItsQuota() async throws {
        BalanceURLProtocol.configure(["/client/users/me": [.json(#"{"plan":{"usage":{"edit_predictions":{"limit":"unlimited","used":1}}}}"#)]])
        let service = makeService(credentials: { provider, _, _ in
            provider == .zed ? .init(token: "fixture", accountID: "zed-account") : nil
        })
        let ready = await service.credentialStatuses(for: [.zed, .delta])
        #expect(ready.first { $0.providers == [.zed] }?.status == .available)
        #expect(ready.first { $0.providers == [.delta] }?.status == .additionalCredentialsRequired)
        let rows = try await service.accountBalances(for: [.zed, .delta])
        #expect(rows.first { $0.providers == [.zed] }?.windows.first?.kind == .predictions)
        #expect(rows.first { $0.providers == [.delta] }?.status == .additionalCredentialsRequired)
        #expect(BalanceURLProtocol.requests.count == 1)
    }

    @Test(arguments: ["SID=fixture", "unrelated=fixture", "SID=fixture\r\nHeader: injected"])
    func geminiAppCredentialPreflightValidatesTheSelectedCookie(cookie: String) async {
        BalanceURLProtocol.configure([:])
        let service = makeService(credentials: { _, _, _ in nil }, geminiAppCookie: { cookie })
        let rows = await service.credentialStatuses(for: [.gemini])
        #expect(rows.first { $0.quotaGroup == "app" }?.status == (cookie == "SID=fixture" ? .available : .credentialsUnavailable))
        #expect(rows.first { $0.quotaGroup == "cli" }?.status == .notSignedIn)
        #expect(BalanceURLProtocol.requests.isEmpty)
    }

    @Test(arguments: [AIProvider?.none, .codex, .gpt])
    func sharedAliasesUseInstalledBrandWithoutChangingQuotaOrExplicitSelections(installedProvider: AIProvider?) async throws {
        BalanceURLProtocol.configure(["/backend-api/wham/usage": (0..<3).map { _ in
            .json(#"{"rate_limit":{"primary_window":{"used_percent":90,"limit_window_seconds":18000}}}"#)
        }])
        let service = makeService(openAIProvider: { installedProvider })
        let shared = try #require(try await service.accountBalances(for: [.codex, .gpt]).first)
        let expected: AIProvider = installedProvider == .gpt ? .gpt : .codex
        #expect(shared.displayProvider == expected)
        #expect(Set(shared.providers) == [.codex, .gpt], "Both aliases must remain selectable on the shared account")
        #expect(shared.providerTitle(language: .english) == (expected == .gpt ? "ChatGPT" : "Codex"))
        for provider in [AIProvider.codex, .gpt] {
            let selected = try #require(try await service.accountBalances(for: [provider]).first)
            #expect(selected.providers == [provider] && selected.displayProvider == provider)
            #expect(selected.id == shared.id && selected.windows == shared.windows)
        }
        #expect(BalanceURLProtocol.requests.count == 3, "Each selection must still query the shared account only once")
    }

    @Test func installedOpenAIBrandDoesNotRelabelOtherSharedAccounts() async throws {
        BalanceURLProtocol.configure(["/api/usage-summary": [.json(#"{"individualUsage":{"plan":{"used":900,"limit":1000}}}"#)]])
        let rows = try await makeService(openAIProvider: { .gpt }).accountBalances(for: [.cursor, .grokBot])
        #expect(rows.count == 1 && rows.first?.providers == [.cursor, .grokBot])
        #expect(rows.first?.providerTitle(language: .english) == "Grok Build / Grok Bot")
        #expect(BalanceURLProtocol.requests.filter { $0.url?.path == "/api/usage-summary" }.count == 1)
    }

    #if DEBUG
        @Test(arguments: [Set<AIProvider>(), [.codex]])
        func explicitFixtureOverridesSelectionAndNeverReadsAccounts(providers: Set<AIProvider>) async throws {
            BalanceURLProtocol.configure([:])
            let environment = ["ZISLA_DEBUG_AI_ACCOUNT_BALANCE": "claude:10:70,gpt:0,cursor:20"]
            let service = makeService(credentials: { _, _, _ in
                Issue.record("An explicit fixture must never read account credentials")
                return nil
            }, debug: { AIAccountBalanceDebug.balances(environment: environment, now: now) })
            let rows = try await service.accountBalances(for: providers)
            #expect(rows.map(\.providers) == [[.claude], [.gpt], [.cursor]],
                    "The requested fixture must replace real monitor selections and preserve its explicit aliases")
            #expect(rows.map { $0.windows.map(\.remainingPercent) } == [[10, 70], [0], [20]])
            #expect(rows.allSatisfy { $0.isDebug && $0.updatedAt == now && $0.severity != nil })
            #expect(BalanceURLProtocol.requests.isEmpty)
        }

        @Test func environmentFixtureUsesTheDefaultServiceInitializer() async throws {
            let root = FileManager.default.temporaryDirectory.appendingPathComponent("zisla-balance-environment-\(UUID())")
            defer { try? FileManager.default.removeItem(at: root) }
            let service = AIAccountBalanceService(home: root,
                                                  environment: ["ZISLA_DEBUG_AI_ACCOUNT_BALANCE": "claude:10:70,gpt:0,cursor:20"], now: { now })
            let rows = try await service.accountBalances(for: [.codex])
            #expect(rows.map(\.providers) == [[.claude], [.gpt], [.cursor]])
            #expect(rows.map { $0.windows.map(\.remainingPercent) } == [[10, 70], [0], [20]])
            #expect(rows.allSatisfy { $0.isDebug })
            #expect(!FileManager.default.fileExists(atPath: root.path), "Debug fixtures must not create account files")
        }

        @Test func emptyOrRemovedFixtureRestoresTheSelectedAccountPath() async throws {
            BalanceURLProtocol.configure([:])
            for environment in [[:], ["ZISLA_DEBUG_AI_ACCOUNT_BALANCE": ""]] {
                let service = makeService(credentials: { _, _, _ in nil },
                                          debug: { AIAccountBalanceDebug.balances(environment: environment, now: now) })
                let rows = try await service.accountBalances(for: [.codex])
                #expect(rows.map(\.providers) == [[.codex]] && rows.map(\.status) == [.notSignedIn])
                #expect(rows.allSatisfy { !$0.isDebug }, "Clearing a fixture must restore the regular selected-account path")
            }
            #expect(BalanceURLProtocol.requests.isEmpty)
        }

        @Test(arguments: [" ", "claude:nan", "codex:101", "claude:10,claude:20", "cursor:20,"])
        func malformedFixtureCannotFallBackToCredentialedSources(raw: String) async throws {
            BalanceURLProtocol.configure([:])
            let service = makeService(credentials: { _, _, _ in
                Issue.record("A malformed explicit fixture must not fall back to an account")
                return nil
            }, debug: { AIAccountBalanceDebug.balances(environment: ["ZISLA_DEBUG_AI_ACCOUNT_BALANCE": raw], now: now) })
            #expect(try await service.accountBalances(for: [.claude, .codex, .cursor]).isEmpty)
            #expect(BalanceURLProtocol.requests.isEmpty)
        }

        @Test func seededFixtureAliasesKeepExactPercentagesAndRejectTruncation() throws {
            var seed: UInt64 = 0x283_2026
            let aliases: [AIProvider] = [.codex, .gpt, .cursor, .grokBot]
            for index in 0..<128 {
                seed = seed &* 6_364_136_223_846_793_005 &+ 1
                let percent = Double(seed % 101), provider = aliases[index % aliases.count]
                let raw = "\(provider.rawValue):\(percent):\(100 - percent)"
                let rows = try #require(AIAccountBalanceDebug.balances(environment: ["ZISLA_DEBUG_AI_ACCOUNT_BALANCE": raw], now: now))
                #expect(rows.map(\.providers) == [[provider]], "Seed 0x2832026 sample \(index) must preserve its selected alias")
                #expect(rows.first?.windows.map(\.remainingPercent) == [percent, 100 - percent])
                #expect(rows.allSatisfy { $0.isDebug && $0.windows.allSatisfy { $0.isValid } })
                #expect(AIAccountBalanceDebug.balances(environment: ["ZISLA_DEBUG_AI_ACCOUNT_BALANCE": raw + ","], now: now) == [],
                        "Seed 0x2832026 sample \(index) must reject an incomplete fixture without live fallback")
            }
        }
    #endif

    /// Recorded requests prove shared-account deduplication, selected alias output, and secret-free public rows.
    @Test func sharedAliasesFetchOnceAndPublishOnlySelectedNamesWithoutSecrets() async throws {
        BalanceURLProtocol.configure(["/backend-api/wham/usage": [.json(#"{"rate_limit":{"primary_window":{"used_percent":90,"limit_window_seconds":18000}}}"#)],
                                      "/api/usage-summary": [.json(#"{"individualUsage":{"plan":{"used":900,"limit":1000}}}"#)]])
        let service = makeService()
        let rows = try await service.accountBalances(for: [.gpt, .grokBot])
        #expect(rows.map(\.providers) == [[.gpt], [.grokBot]])
        #expect(rows.allSatisfy { $0.status == .available && $0.updatedAt == now })
        #expect(BalanceURLProtocol.requests.filter { $0.url?.path == "/backend-api/wham/usage" }.count == 1)
        #expect(BalanceURLProtocol.requests.filter { $0.url?.path == "/api/usage-summary" }.count == 1)
        #expect(BalanceURLProtocol.requests.first { $0.url?.host == "chatgpt.com" }?.value(forHTTPHeaderField: "ChatGPT-Account-Id") == "fixture-account")
        #expect(!String(describing: rows).contains("fixture-secret"))
        let both = try await service.accountBalances(for: [.codex, .gpt])
        #expect(both.count == 1 && both[0].providers == [.codex, .gpt])
        #expect(BalanceURLProtocol.requests.filter { $0.url?.path == "/backend-api/wham/usage" }.count == 2)
    }

    /// Forbidden-read seams prove disabled and debug paths stay isolated even when a fixture is invalid.
    @Test func disabledMissingUnsupportedAndDebugSourcesDoNoCredentialedRequests() async throws {
        BalanceURLProtocol.configure([:])
        let service = makeService(credentials: { _, _, _ in Issue.record("Disabled providers must not read credentials"); return nil })
        #expect(try await service.accountBalances(for: []).isEmpty)
        let unsupported = try await service.accountBalances(for: [.qwen, .pi, .doubao, .harness, .orca])
        #expect(unsupported.count == 5 && unsupported.allSatisfy { $0.status == .queryUnsupported || $0.status == .connectedAccount })
        #expect(AIAccountBalanceCatalog.supportsBalanceQuery(.pi) && !AIAccountBalanceCatalog.supportsBalanceQuery(.harness))
        #expect(!AIAccountBalanceCatalog.supportsBalanceQuery(.orca))
        #expect(AIAccountBalanceCatalog.supportsBalanceSelection(.pi) && AIAccountBalanceCatalog.supportsBalanceSelection(.harness))
        #expect(!AIAccountBalanceCatalog.supportsBalanceSelection(.qwen) && !AIAccountBalanceCatalog.supportsBalanceSelection(.doubao))
        #expect(AIAccountBalanceCatalog.supportsBalanceQuery(.delta) && AIAccountBalanceCatalog.supportsBalanceQuery(.cursor))
        #expect(BalanceURLProtocol.requests.isEmpty)
        #if DEBUG
            for raw in ["claude:0:70,gpt:10", "claude:nan", "codex:101", "claude:10,claude:20", "codex:10,gpt:20"] {
                let service = makeService(credentials: { _, _, _ in Issue.record("Debug fixtures must not read credentials"); return nil },
                                          debug: { AIAccountBalanceDebug.balances(environment: ["ZISLA_DEBUG_AI_ACCOUNT_BALANCE": raw], now: now) })
                let result = try await service.accountBalances(for: Set(AIProvider.allCases))
                #expect(result.allSatisfy { $0.isDebug })
                #expect(BalanceURLProtocol.requests.isEmpty)
            }
        #endif
        let missing = try await makeService(credentials: { _, _, _ in nil }).accountBalances(for: [.claude, .coder])
        #expect(missing.map(\.status) == [.notSignedIn, .additionalCredentialsRequired])
        #expect(BalanceURLProtocol.requests.isEmpty)
    }

    @Test func recoveredCredentialsCanBeQueriedWithoutChangingTheirSavedMonitoringSelection() async throws {
        BalanceURLProtocol.configure(["/backend-api/wham/usage": [
            .json(#"{"rate_limit":{"primary_window":{"used_percent":61,"limit_window_seconds":18000}}}"#),
        ]])
        let monitored: Set<AIProvider> = [.gpt, .cursor, .delta]
        let displayed: Set<AIProvider> = [.gpt, .cursor, .delta]
        let recovered = try await makeService().accountBalances(for: monitored)
        let visible = AIAccountBalanceCatalog.displayedBalances(recovered, monitoredProviders: monitored, displayedProviders: displayed)
        #expect(recovered.first { $0.providers == [.gpt] }?.windows.first?.remainingPercent == 39)
        #expect(visible.count == 1 && visible.first?.providers == [.gpt])
        #expect(monitored == [.gpt, .cursor, .delta] && displayed == [.gpt, .cursor, .delta])
    }

    @Test(arguments: [AIProvider.pi, .harness, .orca])
    func connectedBillingProvidersKeepTheirBillingStatusAfterAQuotaRequest(provider: AIProvider) async throws {
        BalanceURLProtocol.configure([:])
        let row = try #require(try await makeService().accountBalances(for: [provider]).first)
        #expect(row.status == .connectedAccount && row.detailKey == nil && row.windows.isEmpty)
        #expect(BalanceURLProtocol.requests.isEmpty)
    }

    /// One provider's HTTP failure must preserve another provider's reading without exposing body text or secrets.
    @Test(arguments: [(401, AIAccountBalanceStatus.credentialsExpired), (403, .credentialsExpired), (429, .rateLimited), (503, .unavailable)])
    func failuresStayIsolatedSanitizedAndRecover(scenario: (status: Int, expected: AIAccountBalanceStatus)) async throws {
        BalanceURLProtocol.configure(["/api/oauth/usage": [.init(status: scenario.status, data: Data("private-body".utf8))],
                                      "/backend-api/wham/usage": [.json(#"{"credits":{"has_credits":true,"balance":"10"}}"#)]])
        let service = makeService()
        let result = try await service.accountBalances(for: [.claude, .codex])
        #expect(result.first?.status == scenario.expected && result.first?.windows.isEmpty == true)
        #expect(result.last?.status == .available)
        #expect(!String(describing: result).contains("private-body") && !String(describing: result).contains("fixture-secret"))
        BalanceURLProtocol.configure(["/api/oauth/usage": [.json(#"{"five_hour":{"utilization":0}}"#)]])
        #expect(try await service.accountBalances(for: [.claude]).first?.windows.first?.remainingPercent == 100)
    }

    /// Body and declared size, unexpected URL, timeout, and redirect-like responses must all invalidate quota.
    @Test func responseSizeURLAndNetworkFailuresCannotPublishPartialQuota() async throws {
        for response in [BalanceURLProtocol.Response(data: Data(repeating: 32, count: 1_024 * 1_024 + 1)),
                         .init(data: Data("{}".utf8), contentLength: 1_024 * 1_024 + 1),
                         .init(data: Data(#"{"five_hour":{"utilization":0}}"#.utf8), url: "https://untrusted.example/"),
                         .init(error: .timedOut), .init(status: 302)] {
            BalanceURLProtocol.configure(["/api/oauth/usage": [response]])
            let result = try await makeService().accountBalances(for: [.claude])
            #expect(result.first?.severity == nil && result.first?.windows.isEmpty == true)
            #expect(BalanceURLProtocol.requests.count == 1)
        }
    }

    /// Request host/header/body assertions prove selected-region authentication and prevent an expired website from changing accounts.
    @Test func websiteRegionsAndCookieAuthenticationUseOnlyFixedHostsAndNeverFallback() async throws {
        let qoder = #"{"data":{"totalQuota":{"quotaSummary":{"limitValue":100,"usedValue":90}}}}"#
        BalanceURLProtocol.configure(["/api/v2/me/usages/big_model_credits": [.json(qoder), .json(qoder)],
                                      "/cloudide/api/v3/common/GetUserToken": [.json(#"{"Result":{"Token":"fixture-exchanged-token"}}"#)],
                                      "/trae/api/v2/pay/user_current_entitlement_list": [.json(#"{"is_credits_billing":true,"usage_summary":{"total_amount":100,"consumed_amount":90}}"#)],
                                      "/frontend/billing/usage": [.init(status: 401)]])
        let service = makeService(credentials: { provider, _, region in
            var credential = AIAccountBalanceCredential(token: "session=fixture-secret", region: region == .china ? "cn" : "global")
            credential.isWebsiteCookie = [.coder, .trae, .zed].contains(provider)
            return credential
        })
        #expect(try await service.accountBalances(for: [.coder], qoderRegions: [.china]).first?.status == .available)
        #expect(try await service.accountBalances(for: [.coder], qoderRegions: [.global]).first?.status == .available)
        #expect(BalanceURLProtocol.requests.filter { $0.url?.path == "/api/v2/me/usages/big_model_credits" }.map { $0.url?.host } == ["qoder.com.cn", "qoder.com"])
        #expect(try await service.accountBalances(for: [.trae]).first?.status == .available)
        let entitlement = try #require(BalanceURLProtocol.requests.first { $0.url?.path.hasSuffix("user_current_entitlement_list") == true })
        #expect(entitlement.value(forHTTPHeaderField: "Authorization") == "Cloud-IDE-JWT fixture-exchanged-token")
        #expect(entitlement.value(forHTTPHeaderField: "Cookie") == "session=fixture-secret")
        let body = try JSONSerialization.jsonObject(with: try #require(entitlement.httpBody)) as? [String: Bool]
        #expect(body == ["require_usage": true, "full_data": true])
        let zed = try await service.accountBalances(for: [.zed])
        #expect(zed.first?.status == .credentialsExpired)
        #expect(!BalanceURLProtocol.requests.contains { $0.url?.path == "/client/users/me" }, "An expired website session must not fall back to another account")
    }

    @Test func bothQoderRegionsQueryIndependentHostsAndKeepStableDistinctResults() async throws {
        let (events, continuation) = AsyncStream<Int>.makeStream()
        let global = #"{"data":{"totalQuota":{"quotaSummary":{"limitValue":100,"usedValue":90}}}}"#
        let china = #"{"data":{"totalQuota":{"quotaSummary":{"limitValue":100,"usedValue":30}}}}"#
        let path = "/api/v2/me/usages/big_model_credits"
        BalanceURLProtocol.configure(["https://qoder.com" + path: [.json(global)],
                                      "https://qoder.com.cn" + path: [.json(china)]], held: true, event: { continuation.yield($0) })
        defer { BalanceURLProtocol.release(); continuation.finish() }
        let service = makeService(credentials: { provider, _, region in
            #expect(provider == .coder)
            var credential = AIAccountBalanceCredential(token: "session=fixture-" + region.rawValue,
                                                        region: region == .china ? "cn" : "global")
            credential.isWebsiteCookie = true
            return credential
        })
        let task = Task {
            defer { continuation.yield(-1) }
            return try await service.accountBalances(for: [.coder], qoderRegions: [.global, .china])
        }
        var iterator = events.makeAsyncIterator()
        for _ in 0..<2 {
            guard let event = await iterator.next(), event > 0 else { break }
        }
        #expect(BalanceURLProtocol.requests.count == 2, "Both Qoder region requests must start independently")
        #expect(Set(BalanceURLProtocol.requests.compactMap { $0.url?.host }) == ["qoder.com", "qoder.com.cn"])
        for request in BalanceURLProtocol.requests {
            let region = request.url?.host == "qoder.com.cn" ? "china" : "global"
            #expect(request.value(forHTTPHeaderField: "Cookie") == "session=fixture-" + region)
        }
        BalanceURLProtocol.release()
        let rows = try await task.value
        #expect(rows.map(\.qoderRegion) == [.global, .china], "Completion order must not change the region ordering")
        #expect(rows.map { $0.windows.first?.remainingPercent } == [10, 70])
        #expect(rows.allSatisfy { $0.status == .available && $0.updatedAt == now })
        #expect(Set(rows.map(\.id)).count == 2 && Set(rows.map(\.noticeID)).count == 2)
        #expect(rows.map { $0.providerTitle(language: .english) } == ["Qoder · Global", "Qoder · China"])
        #expect(!String(describing: rows).contains("session=fixture-"))
    }

    @Test func qoderRegionFailureAndRecoveryDoNotReplaceTheOtherRegion() async throws {
        let path = "/api/v2/me/usages/big_model_credits"
        let quota = #"{"data":{"totalQuota":{"quotaSummary":{"limitValue":100,"usedValue":90}}}}"#
        BalanceURLProtocol.configure(["https://qoder.com" + path: [.init(status: 401)],
                                      "https://qoder.com.cn" + path: [.json(quota)]])
        let service = makeService(credentials: { _, _, region in
            AIAccountBalanceCredential(token: "session=fixture-secret", region: region == .china ? "cn" : "global", isWebsiteCookie: true)
        })
        let failed = try await service.accountBalances(for: [.coder], qoderRegions: [.global, .china])
        #expect(failed.map(\.qoderRegion) == [.global, .china])
        #expect(failed.map(\.status) == [.credentialsExpired, .available])
        #expect(failed[0].windows.isEmpty && failed[1].windows.first?.remainingPercent == 10)
        BalanceURLProtocol.configure(["https://qoder.com" + path: [.json(quota)],
                                      "https://qoder.com.cn" + path: [.json(quota)]])
        let recovered = try await service.accountBalances(for: [.coder], qoderRegions: [.global, .china])
        #expect(recovered.map(\.id) == failed.map(\.id))
        #expect(recovered.allSatisfy { $0.status == .available })
    }

    @Test func emptyQoderRegionsReadNoQoderCredentialsAndLeaveOtherProvidersSelected() async throws {
        BalanceURLProtocol.configure([:])
        let service = makeService(credentials: { provider, _, region in
            #expect(provider != .coder, "No Qoder region selection must prevent every Qoder credential read")
            #expect(region == .global, "Qoder region choices must not route TRAE or Zed credentials")
            return nil
        })
        #expect(try await service.accountBalances(for: [.coder], qoderRegions: []).isEmpty)
        for regions in [Set<AIAccountBalanceQoderRegion>(), [.china], [.global, .china]] {
            let rows = try await service.accountBalances(for: [.trae, .zed], qoderRegions: regions)
            #expect(Set(rows.flatMap(\.providers)) == [.trae, .zed])
            #expect(rows.allSatisfy { $0.qoderRegion == nil })
        }
        let rows = try await service.accountBalances(for: [.coder, .trae, .zed], qoderRegions: [])
        #expect(Set(rows.flatMap(\.providers)) == [.trae, .zed])
        #expect(BalanceURLProtocol.requests.isEmpty)
    }

    @Test func missingQoderCredentialsKeepSeparateRegionPlaceholders() async throws {
        BalanceURLProtocol.configure([:])
        let rows = try await makeService(credentials: { _, _, _ in nil })
            .accountBalances(for: [.coder], qoderRegions: [.global, .china])
        #expect(rows.map(\.id) == ["coder:global", "coder:china"])
        #expect(rows.map(\.qoderRegion) == [.global, .china])
        #expect(rows.allSatisfy { $0.status == .additionalCredentialsRequired && $0.windows.isEmpty })
        #expect(BalanceURLProtocol.requests.isEmpty)
    }

    /// Unified Cursor uses current dashboard/Connect endpoints; WorkBuddy's version fallback must not retry authentication failure.
    @Test func cursorUnifiedRequestsUseCurrentWindowsAndWorkBuddyFallbackRequires404() async throws {
        BalanceURLProtocol.configure([
            "/api/usage-summary": [.json(#"{"membershipType":"plus","individualUsage":{"plan":{"used":0,"limit":1000}}}"#)],
            "/api/dashboard/get-plan-info": [.json(#"{"isMerged":true,"planInfo":{"includedUsagePeriod":"INCLUDED_USAGE_PERIOD_WEEKLY","includedUsageResetsAt":"1910500000000"}}"#)],
            "/api/dashboard/get-sand-usage-status": [.json(#"{"usagePercent":90,"isUnified":true,"hasNonZeroIncludedLimit":true}"#)],
            "/aiserver.v1.DashboardService/GetCurrentPeriodUsage": [.json(#"{"planUsage":{"totalPercentUsed":80}}"#)],
            "/api/dashboard/get-user-prepaid-billing": [.json(#"{"availableCents":"1500"}"#)],
            "/billing/meter/get-user-resource": [.init(status: 404)],
            "/v2/billing/meter/get-user-resource": [.json(#"{"data":{"Accounts":[{"Status":0,"CycleCapacitySizePrecise":100,"CycleCapacityRemainPrecise":20}]}}"#)],
        ])
        let service = makeService(credentials: { provider, _, _ in
            if provider == .cursor {
                return AIAccountBalanceCredential(token: "WorkosCursorSessionToken=user_1%3A%3Aaaa.bbb.ccc", accountID: "user_1")
            }
            return AIAccountBalanceCredential(token: "fixture-secret", accountID: "fixture-account")
        })
        let rows = try await service.accountBalances(for: [.cursor, .workbuddyAI])
        #expect(rows.allSatisfy { $0.status == .available })
        let cursor = try #require(rows.first { $0.providers == [.cursor] })
        #expect(cursor.windows.map(\.id) == ["included", "prepaid"])
        #expect(cursor.windows[0].remainingPercent == 20 && cursor.windows[1].remaining == 15)
        let periodReq = try #require(BalanceURLProtocol.requests.first { $0.url?.host == "api2.cursor.sh" })
        #expect(periodReq.value(forHTTPHeaderField: "Authorization") == "Bearer aaa.bbb.ccc")
        #expect(periodReq.value(forHTTPHeaderField: "Connect-Protocol-Version") == "1")
        BalanceURLProtocol.configure(["/billing/meter/get-user-resource": [.init(status: 401)]])
        #expect(try await makeService().accountBalances(for: [.workbuddyAI]).first?.status == .credentialsExpired)
        #expect(BalanceURLProtocol.requests.count == 1)
    }

    @Test func antigravityAndGeminiSourcesRespectAccountIsolation() async throws {
        BalanceURLProtocol.configure([:])
        let snapshot = AIAccountAntigravitySnapshot(
            windows: [
                .init(id: "additional:gemini:five_hour", kind: .fiveHours, remainingPercent: 80, durationSeconds: 18_000, name: "Gemini"),
                .init(id: "additional:gemini:weekly", kind: .weekly, remainingPercent: 45, durationSeconds: 604_800, name: "Gemini"),
                .init(id: "additional:gemini-4-argon:five_hour", kind: .fiveHours, remainingPercent: 70, durationSeconds: 18_000, name: "Gemini 4 Argon"),
                .init(id: "additional:claude-gpt:five_hour", kind: .fiveHours, remainingPercent: 50, durationSeconds: 18_000, name: "Claude/GPT"),
                .init(id: "additional:claude-gpt:weekly", kind: .weekly, remainingPercent: 60, durationSeconds: 604_800, name: "Claude/GPT"),
            ],
            accountID: "dev@example.test",
            accountName: "dev@example.test",
            sourceDetail: .app
        )
        let service = makeService(credentials: { _, _, _ in nil }, antigravity: { snapshot })
        let rows = try await service.accountBalances(for: [.antigravity, .gemini])
        let ag = rows.filter { $0.providers == [.antigravity] }
        let gem = try #require(rows.first { $0.providers == [.gemini] && $0.quotaGroup == "cli" })
        #expect(ag.count == 2 && ag.allSatisfy { $0.status == .available })
        #expect(ag.map(\.quotaGroup) == ["gemini", "claudeGPT"])
        #expect(ag.map { $0.windows.count } == [3, 2])
        #expect(ag[0].fiveHourWindow?.remainingPercent == 80 && ag[1].fiveHourWindow?.remainingPercent == 50)
        #expect(Set(ag.map(\.id)).count == 2 && Set(ag.map(\.noticeID)).count == 2)
        #expect(gem.status == .notSignedIn && gem.windows.isEmpty)
        #expect(gem.quotaGroup == "cli")
        let app = try #require(rows.first { $0.providers == [.gemini] && $0.quotaGroup == "app" })
        #expect(app.status == .additionalCredentialsRequired && app.windows.isEmpty)
        #expect(app.id != gem.id && app.noticeID != gem.noticeID)
        let amp = try #require(rows.first { $0.providers == [.gemini] && $0.quotaGroup == "amp" })
        #expect(amp.status == .queryUnsupported && amp.windows.isEmpty)

        // Expired Gemini CLI credentials must fail without falling back to the local Antigravity daemon.
        let expiredCLI = makeService(credentials: { _, _, _ in throw AIAccountBalanceError.credentialsExpired }, antigravity: {
            Issue.record("Expired Gemini CLI credentials must not fall back to Antigravity probe")
            return snapshot
        })
        let expiredRow = try #require(try await expiredCLI.accountBalances(for: [.gemini]).first)
        #expect(expiredRow.status == .credentialsExpired && expiredRow.windows.isEmpty)

        // A snapshot without Gemini windows must not leak non-Gemini quota onto the Gemini row.
        let nonGeminiOnly = AIAccountAntigravitySnapshot(
            windows: [.init(id: "additional:claude-gpt:weekly", kind: .weekly, remainingPercent: 60, durationSeconds: 604_800, name: "Claude/GPT")],
            accountID: "dev@example.test",
            accountName: "dev@example.test",
            sourceDetail: .app
        )
        let missingGemini = try #require(try await makeService(credentials: { _, _, _ in nil }, antigravity: { nonGeminiOnly })
            .accountBalances(for: [.gemini]).first)
        #expect(missingGemini.status == .notSignedIn && missingGemini.windows.isEmpty)
    }

    @Test func qoderSharedCreditsZcodeStartPlanZedSubscriptionAndGeminiObjectProjectAreFetched() async throws {
        BalanceURLProtocol.configure([
            "/api/v2/me/usages/big_model_credits": [.json(#"{"data":{"totalQuota":{"quotaSummary":{"limitValue":100,"usedValue":25}}}}"#)],
            "/api/v1/me/organization-shared-usages/big_model_credits": [.json(#"{"data":{"sharedQuota":{"quotaSummary":{"limitValue":200,"usedValue":50}}}}"#)],
            "/api/v1/zcode-plan/billing/balance": [.json(#"{"code":200,"data":{"balances":[{"show_name":"Start Credits","total_units":100,"remaining_units":25,"period":"daily"}]}}"#)],
            "/frontend/billing/usage": [.json(#"{"current_usage":{"token_spend":{"limit_in_cents":2000,"spend_in_cents":500}}}"#)],
            "/frontend/billing/subscriptions/current": [.json(#"{"subscription":{"period":{"end_at":"2026-06-01T00:00:00Z"}}}"#)],
            "/v1internal:loadCodeAssist": [.json(#"{"response":{"cloudaicompanionProject":{"id":"proj-obj-9"}}}"#)],
            "/v1internal:retrieveUserQuota": [.json(#"{"buckets":[{"modelId":"gemini-2.5-pro","remainingFraction":0.7}]}"#)],
        ])
        let service = makeService(credentials: { provider, _, _ in
            switch provider {
            case .coder:
                var cred = AIAccountBalanceCredential(token: "session=qoder", region: "global")
                cred.isWebsiteCookie = true
                return cred
            case .zcode:
                return AIAccountBalanceCredential(token: "start-jwt", region: "start-plan", headers: ["X-Device-Mid": "mid-1"])
            case .zed:
                var cred = AIAccountBalanceCredential(token: "zed=cookie")
                cred.isWebsiteCookie = true
                return cred
            default:
                return AIAccountBalanceCredential(token: "fixture-secret", accountID: "fixture-account")
            }
        })
        let rows = try await service.accountBalances(for: [.coder, .zcode, .zed, .gemini])
        let qoder = try #require(rows.first { $0.providers == [.coder] })
        let zcode = try #require(rows.first { $0.providers == [.zcode] })
        let zed = try #require(rows.first { $0.providers == [.zed] })
        let gemini = try #require(rows.first { $0.providers == [.gemini] })
        #expect(qoder.windows.map(\.id) == ["credits", "team_credits"])
        #expect(zcode.windows.first?.remainingPercent == 25)
        #expect(zed.windows.first?.resetsAt != nil)
        #expect(gemini.windows.first?.remainingPercent == 70)
        let retrieveReq = try #require(BalanceURLProtocol.requests.first { $0.url?.path == "/v1internal:retrieveUserQuota" })
        let retrieveBody = try #require(retrieveReq.httpBody.flatMap { String(data: $0, encoding: .utf8) })
        #expect(retrieveBody.contains("proj-obj-9"))
        let zcodeReq = try #require(BalanceURLProtocol.requests.first { $0.url?.host == "zcode.z.ai" })
        #expect(zcodeReq.value(forHTTPHeaderField: "X-Device-Mid") == "mid-1")
    }

    @Test func geminiAppAndCLIUseIndependentSourcesAndOnlyQuotaRequestCarriesCookies() async throws {
        BalanceURLProtocol.configure(geminiAppResponses().merging([
            "/v1internal:loadCodeAssist": [.json(#"{"cloudaicompanionProject":"cli-project"}"#)],
            "/v1internal:retrieveUserQuota": [.json(#"{"buckets":[{"modelId":"gemini-pro","remainingFraction":0.7}]}"#)],
        ], uniquingKeysWith: { _, value in value }))
        let service = makeService(antigravity: {
            Issue.record("Gemini App and CLI must not query Antigravity")
            return nil
        }, geminiAppCookie: { "SID=app-fixture; unrelated=private" })
        let rows = try await service.accountBalances(for: [.gemini], qoderRegions: [.global], geminiSources: [.cli, .app])
        #expect(rows.map(\.quotaGroup) == ["cli", "app"])
        #expect(rows.allSatisfy { $0.status == .available } && Set(rows.map(\.noticeID)).count == 2)
        #expect(rows[0].windows.first?.remainingPercent == 70)
        #expect(rows[1].fiveHourWindow?.remainingPercent == 80 && abs((rows[1].weeklyWindow?.remainingPercent ?? 0) - 30) < 0.0001)
        #expect(rows[1].providerTitle(language: .english) == "Gemini App")
        let requests = BalanceURLProtocol.requests
        let quota = try #require(requests.first { $0.url?.path.hasSuffix("executeQuery") == true })
        #expect(quota.url?.host == "gemini.google.com" && quota.httpMethod == "GET")
        #expect(quota.value(forHTTPHeaderField: "Cookie") == "SID=app-fixture")
        #expect(quota.value(forHTTPHeaderField: "Authorization") == nil)
        let parameters = URLComponents(url: quota.url!, resolvingAgainstBaseURL: false)?.queryItems
        #expect(parameters?.first { $0.name == "query_signature" }?.value == "2/current+sig=")
        #expect(URLComponents(url: quota.url!, resolvingAgainstBaseURL: false)?.percentEncodedQuery?
            .contains("current%2Bsig") == true, "Form query decoding must preserve the signature's literal plus")
        #expect(parameters?.first { $0.name == "variables" }?.value == "{}")
        for request in requests where request.url?.path == "/usage" || request.url?.host == "www.gstatic.com" {
            #expect(request.value(forHTTPHeaderField: "Cookie") == nil && request.value(forHTTPHeaderField: "Authorization") == nil)
        }
        #expect(requests.filter { $0.value(forHTTPHeaderField: "Cookie") != nil }.count == 1)
    }

    @Test func unselectedGeminiSourcesNeverReadTheirCredentialsOrMakeTheirRequests() async throws {
        for sources: Set<AIAccountBalanceGeminiSource> in [[], [.cli], [.app]] {
            BalanceURLProtocol.configure(geminiAppResponses())
            let service = makeService(credentials: { _, _, _ in
                #expect(sources.contains(.cli), "App-only monitoring must not read CLI credentials")
                return nil
            }, antigravity: {
                Issue.record("No Gemini source can borrow Antigravity credentials")
                return nil
            }, geminiAppCookie: {
                #expect(sources.contains(.app), "CLI-only monitoring must not read website cookies")
                return "SID=app-fixture"
            })
            let rows = try await service.accountBalances(for: [.gemini], qoderRegions: [.global], geminiSources: sources)
            #expect(Set(rows.compactMap { $0.quotaGroup.flatMap(AIAccountBalanceGeminiSource.init(rawValue:)) }) == sources)
            #expect(rows.first { $0.quotaGroup == "cli" }?.status == (sources.contains(.cli) ? .notSignedIn : nil))
            #expect(BalanceURLProtocol.requests.count == (sources.contains(.app) ? 3 : 0))
        }
    }

    @Test(arguments: [(403, AIAccountBalanceStatus.credentialsExpired), (429, .rateLimited), (503, .unavailable)])
    func geminiAppFailuresDoNotReplaceCLIAllowanceOrExposeCookies(scenario: (Int, AIAccountBalanceStatus)) async throws {
        var responses = geminiAppResponses()
        responses["/_/BardChatUi/graphql/schemas/GEMINI_WEB_GRAPHQL/executeQuery"] = [.init(status: scenario.0, data: Data("private-body".utf8))]
        responses["/v1internal:loadCodeAssist"] = [.json(#"{"cloudaicompanionProject":"project"}"#)]
        responses["/v1internal:retrieveUserQuota"] = [.json(#"{"buckets":[{"modelId":"gemini-pro","remainingFraction":0.8}]}"#)]
        BalanceURLProtocol.configure(responses)
        let rows = try await makeService(geminiAppCookie: { "SID=private-cookie" })
            .accountBalances(for: [.gemini], qoderRegions: [.global], geminiSources: [.cli, .app])
        #expect(rows[0].status == .available && rows[0].windows.first?.remainingPercent == 80)
        #expect(rows[1].status == scenario.1 && rows[1].windows.isEmpty)
        #expect(!String(describing: rows).contains("private-cookie") && !String(describing: rows).contains("private-body"))
    }

    @Test func missingInvalidAndFailedWebsiteMetadataNeverFallBackToCLILogin() async throws {
        let path = "/bg3/boq-bard-web/islands/assets/UsagePageSurface-current.js"
        for (failurePath, failure) in [
            ("/usage", BalanceURLProtocol.Response.json("{}")),
            (path, .json("id:`2/old=`,metadata:{},name:`OtherQuery`")),
            (path, .init(url: "https://evil.test/script.js")),
            (path, .init(error: .timedOut)),
            ("/_/BardChatUi/graphql/schemas/GEMINI_WEB_GRAPHQL/executeQuery", .json(#"{"data":{"viewer":{"rpcs":{"getUsageInfo":{"pools":[]}}}}}"#)),
        ] {
            var responses = geminiAppResponses()
            responses[failurePath] = [failure]
            BalanceURLProtocol.configure(responses)
            let service = makeService(credentials: { _, _, _ in
                Issue.record("Website failure must not read CLI login")
                return nil
            }, geminiAppCookie: { "SID=app-fixture" })
            let row = try #require(try await service.accountBalances(for: [.gemini], qoderRegions: [.global], geminiSources: [.app]).first)
            #expect(row.status == (failure.error != nil || failurePath.hasSuffix("executeQuery") ? .unavailable : .invalidResponse))
            #expect(row.windows.isEmpty && row.quotaGroup == "app")
        }
        BalanceURLProtocol.configure([:])
        for cookie in [nil, "not-a-cookie"] {
            let row = try #require(try await makeService(geminiAppCookie: { cookie })
                .accountBalances(for: [.gemini], qoderRegions: [.global], geminiSources: [.app]).first)
            #expect(row.status == (cookie == nil ? .additionalCredentialsRequired : .credentialsUnavailable))
            #expect(BalanceURLProtocol.requests.isEmpty)
        }
    }

    @Test func geminiAppCancellationStopsMetadataBeforeSendingCookies() async throws {
        let requested = AsyncStream<Int>.makeStream()
        BalanceURLProtocol.configure(geminiAppResponses(), held: true, event: { requested.continuation.yield($0) })
        let service = makeService(geminiAppCookie: { "SID=app-fixture" })
        let task = Task { try await service.accountBalances(for: [.gemini], qoderRegions: [.global], geminiSources: [.app]) }
        var iterator = requested.stream.makeAsyncIterator()
        _ = await iterator.next()
        task.cancel()
        BalanceURLProtocol.release()
        await #expect(throws: CancellationError.self) { try await task.value }
        #expect(BalanceURLProtocol.requests.count == 1)
        #expect(BalanceURLProtocol.requests[0].value(forHTTPHeaderField: "Cookie") == nil)
        requested.continuation.finish()
    }

    private func geminiAppResponses() -> [String: [BalanceURLProtocol.Response]] {
        ["/usage": [.json(#"{"@messages/assets/UsagePageSurface-current.js":"https://www.gstatic.com/bg3/boq-bard-web/islands/assets/en/UsagePageSurface-messages-any.js"}"#)],
         "/bg3/boq-bard-web/islands/assets/UsagePageSurface-current.js": [.json("params:{id:`2/current+sig=`,metadata:{},name:`UsagePageQuery`}")],
         "/_/BardChatUi/graphql/schemas/GEMINI_WEB_GRAPHQL/executeQuery": [.json(#"{"data":{"viewer":{"rpcs":{"getUsageInfo":{"pools":[{"poolType":"GXU_FIVE_HOURLY","percentageUsed":0.2,"gxu":{"windowRefreshesAt":"2030-07-12T01:02:03Z"}},{"poolType":"GXU_WEEKLY","percentageUsed":0.7,"gxu":{"windowRefreshesAt":"2030-07-15T01:02:03Z"}}]}}}}}"#)]]
    }

    @Test func grokHeadersAndStatusAndOpenCodeEntitlementAreClassifiedAccurately() async throws {
        BalanceURLProtocol.configure([
            "/grok_api_v2.GrokBuildBilling/GetGrokCreditsConfig": [
                .init(status: 200, data: Data(), headers: ["grpc-status": "16", "grpc-message": "unauthenticated"]),
            ],
            "/zen/go/v1/usage": [
                .init(status: 403, data: Data(#"{"error":{"type":"EntitlementError","message":"No Go subscription"}}"#.utf8)),
            ],
        ])
        let rows = try await makeService().accountBalances(for: [.grok, .opencode])
        let grok = try #require(rows.first { $0.providers == [.grok] })
        let opencode = try #require(rows.first { $0.providers == [.opencode] })
        #expect(grok.status == .credentialsExpired)
        #expect(opencode.status == .unavailable, "OpenCode EntitlementError must not be classified as expired credentials")
        let grokReq = try #require(BalanceURLProtocol.requests.first { $0.url?.host == "grok.com" })
        #expect(grokReq.value(forHTTPHeaderField: "X-XAI-Token-Auth") == "xai-grok-cli")
        #expect(grokReq.value(forHTTPHeaderField: "User-Agent") == "Grok Build")
        #expect(grokReq.value(forHTTPHeaderField: "Referer") == "https://grok.com/?_s=usage")
        #expect(grokReq.value(forHTTPHeaderField: "x-user-agent") == "connect-es/2.1.1")
        #expect(grokReq.value(forHTTPHeaderField: "Accept") == "*/*")
        #expect(grokReq.httpBody == Data([0, 0, 0, 0, 0]))
    }

    /// Held request events expose the concurrency bound and make in-flight versus pre-start cancellation observable.
    @Test func groupedParallelRequestsAreBoundedAndCancellationPropagates() async throws {
        let (events, continuation) = AsyncStream<Int>.makeStream()
        BalanceURLProtocol.configure(["/api/oauth/usage": [.json(#"{"five_hour":{"utilization":0}}"#)],
                                      "/backend-api/wham/usage": [.json(#"{"credits":{"has_credits":true,"balance":10}}"#)],
                                      "/copilot_internal/user": [.json(#"{"quota_snapshots":{"chat":{"percent_remaining":50}}}"#)],
                                      "/coding/v1/usages": [.json(#"{"usages":{"limit_5h":{"used_ratio":0.1}}}"#)],
                                      "/zen/go/v1/usage": [.json(#"{"usage":{"rolling":{"percent":10},"weekly":{"percent":20}}}"#)]],
                                     held: true, event: { continuation.yield($0) })
        defer { BalanceURLProtocol.release(); continuation.finish() }
        let service = makeService()
        let task = Task { try await service.accountBalances(for: [.claude, .codex, .copilot, .kimi, .opencode]) }
        var iterator = events.makeAsyncIterator()
        for _ in 0..<3 { _ = await iterator.next() }
        #expect(BalanceURLProtocol.requests.count == 3)
        BalanceURLProtocol.release()
        #expect(try await task.value.count == 5)
        #expect(BalanceURLProtocol.maximumActive <= 3)
        for _ in 3..<5 { _ = await iterator.next() }
        BalanceURLProtocol.configure([:], held: true, event: { continuation.yield($0) })
        let cancelled = Task { try await service.accountBalances(for: [.claude]) }
        _ = await iterator.next()
        cancelled.cancel()
        await #expect(throws: CancellationError.self) { try await cancelled.value }
        #expect(BalanceURLProtocol.requests.count == 1)
        let preCancelled = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await service.accountBalances(for: [.claude])
        }
        await #expect(throws: CancellationError.self) { try await preCancelled.value }
        #expect(BalanceURLProtocol.requests.count == 1)
    }

    /// Injected CLI bytes distinguish no login, malformed schema, and valid quota without launching a real process.
    @Test func museFailureMissingAndSchemaUseOnlyInjectedProcessData() async throws {
        BalanceURLProtocol.configure([:])
        for data in [nil, Data("{}".utf8), Data(#"{"schemaVersion":1,"allowance":{"window":{"usedPercent":100,"windowDurationMins":300}}}"#.utf8)] {
            let result = try await makeService(muse: { data }).accountBalances(for: [.muse])
            #expect(result.first?.status == (data == nil ? .notSignedIn : data!.count == 2 ? .invalidResponse : .available))
        }
        #expect(BalanceURLProtocol.requests.isEmpty)
    }

    @Test func thirdPartyGoogleAIUltraAgentsStayIsolatedAndKeepPerAgentTitles() async throws {
        let monthlyJSON = #"{"remainingPercentage":64.5,"resetTime":"2030-01-10T00:00:00Z","modelUsages":[{"modelId":"gemini-4-neon","usedPercentage":80}]}"#
        let ompJSON = #"{"reports":[{"provider":"google-ai-ultra","fetchedAt":1700000000000,"limits":[{"id":"monthly","window":{"resetsAt":1900000000000},"amount":{"unit":"percent","usedFraction":0.25}}],"metadata":{"accountId":"sub-1","email":"u@example.test"}}]}"#
        BalanceURLProtocol.configure([
            "/zen/go/v1/usage": [.json(#"{"usage":{"rolling":{"percent":10},"weekly":{"percent":20}}}"#)],
            "/v1alpha:getUsagePerUserQuota": Array(repeating: .json(monthlyJSON), count: 5),
        ])
        let service = makeService(
            credentials: { provider, _, _ in
                if provider == .opencode { return AIAccountBalanceCredential(token: "go-key") }
                return nil
            },
            googleAIUltraCredentials: { agent, _, _ in
                AIAccountBalanceCredential(token: "tok-\(agent.rawValue)", accountID: "sub-\(agent.rawValue)", accountName: "\(agent.rawValue)@example.test")
            },
            ompGoogleAIUltraUsage: { Data(ompJSON.utf8) }
        )
        let rows = try await service.accountBalances(
            for: [.opencode, .pi, .gemini],
            qoderRegions: [],
            geminiSources: [.amp, .fx, .hermes, .omp, .openclaw]
        )
        let opencodeRows = rows.filter { $0.providers == [.opencode] }
        #expect(opencodeRows.count == 2)
        #expect(opencodeRows.map { $0.providerTitle(language: .english) } == ["OpenCode", "OpenCode · Gemini"])
        #expect(opencodeRows[1].windows.count == 1 && opencodeRows[1].windows[0].remainingPercent == 64.5)

        let piRow = try #require(rows.first { $0.providers == [.pi] })
        #expect(piRow.providerTitle(language: .english) == "Pi · Gemini")
        #expect(piRow.status == .available && piRow.windows.count == 1 && piRow.windows[0].remainingPercent == 64.5)

        let geminiRows = Dictionary(uniqueKeysWithValues: rows.filter { $0.providers == [.gemini] }.map { ($0.quotaGroup ?? "", $0) })
        #expect(geminiRows["amp"]?.status == .queryUnsupported)
        #expect(geminiRows["fx"]?.status == .available && geminiRows["fx"]?.providerTitle(language: .english) == "fx · Gemini")
        #expect(geminiRows["hermes"]?.status == .available && geminiRows["hermes"]?.providerTitle(language: .english) == "Hermes Agent · Gemini")
        #expect(geminiRows["openclaw"]?.status == .available && geminiRows["openclaw"]?.providerTitle(language: .english) == "OpenClaw · Gemini")
        #expect(geminiRows["omp"]?.status == .available && geminiRows["omp"]?.providerTitle(language: .english) == "omp · Gemini")
        #expect(geminiRows["omp"]?.windows.first?.remainingPercent == 75)
        #expect(Set(rows.map(\.noticeID)).count == rows.count)

        let nonGoOpenCode = makeService(
            credentials: { _, _, _ in throw AIAccountBalanceError.unsupportedLogin },
            googleAIUltraCredentials: { agent, _, _ in
                agent == .opencode ? AIAccountBalanceCredential(token: "ultra-only", accountID: "sub-1") : nil
            }
        )
        BalanceURLProtocol.configure(["/v1alpha:getUsagePerUserQuota": [.json(monthlyJSON)]])
        let ultraOnlyRows = try await nonGoOpenCode.accountBalances(for: [.opencode])
        #expect(ultraOnlyRows.count == 1 && ultraOnlyRows[0].providerTitle(language: .english) == "OpenCode · Gemini")
        #expect(ultraOnlyRows[0].status == .available)
        let statuses = await nonGoOpenCode.credentialStatuses(for: [.opencode, .pi, .gemini])
        #expect(statuses.first { $0.providers == [.opencode] }?.status == .available)
        #expect(statuses.first { $0.providers == [.pi] }?.status == .connectedAccount)
        #expect(statuses.first { $0.providers == [.gemini] && $0.quotaGroup == "amp" }?.status == .queryUnsupported)

        let fxPrompted = LockedFlag()
        let fxService = makeService(googleAIUltraCredentials: { agent, _, allowPrompt in
            if agent == .fx { fxPrompted.set(allowPrompt) }
            return nil
        })
        _ = try await fxService.accountBalances(for: [.gemini], qoderRegions: [], geminiSources: [.fx], authorizing: (.gemini, nil))
        #expect(fxPrompted.value)

        // Cancellation must propagate instead of converting into an unavailable row.
        let cancelled = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await nonGoOpenCode.accountBalances(for: [.opencode])
        }
        await #expect(throws: CancellationError.self) { try await cancelled.value }
    }

    private func makeService(credentials: @escaping @Sendable (AIProvider, Date, AIAccountBalanceQoderRegion) throws -> AIAccountBalanceCredential? = { _, _, _ in
        AIAccountBalanceCredential(token: "fixture-secret", accountID: "fixture-account")
    }, googleAIUltraCredentials: @escaping @Sendable (AIAccountBalanceGoogleUltraAgent, Date, Bool) throws -> AIAccountBalanceCredential? = { _, _, _ in nil },
    ompGoogleAIUltraUsage: @escaping @Sendable () async throws -> Data? = { nil },
    debug: @escaping @Sendable () -> [AIAccountBalance]? = { nil },
    muse: @escaping @Sendable () async throws -> Data? = { nil },
    antigravity: @escaping @Sendable () async throws -> AIAccountAntigravitySnapshot? = { nil },
    openAIProvider: @escaping @Sendable () -> AIProvider? = { nil },
    geminiAppCookie: @escaping @Sendable () throws -> String? = { nil }) -> AIAccountBalanceService {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [BalanceURLProtocol.self]
        return .init(credentials: credentials, googleAIUltraCredentials: googleAIUltraCredentials,
                     ompGoogleAIUltraUsage: ompGoogleAIUltraUsage, configuration: configuration, now: { now }, museUsage: muse,
                     antigravityProbe: antigravity, geminiAppCookie: geminiAppCookie, debugBalances: debug, preferredOpenAIProvider: openAIProvider)
    }
}

private final class LockedFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var stored = false
    var value: Bool { lock.withLock { stored } }
    func set(_ next: Bool) { lock.withLock { stored = next } }
}

private final class BalanceURLProtocol: URLProtocol, @unchecked Sendable {
    struct Response {
        var status = 200
        var data = Data("{}".utf8)
        var error: URLError.Code?
        var url: String?
        var contentLength: Int?
        var headers: [String: String] = [:]
        static func json(_ value: String) -> Self { .init(data: Data(value.utf8)) }
    }
    private static let lock = NSLock()
    nonisolated(unsafe) private static var responses: [String: [Response]] = [:]
    nonisolated(unsafe) private static var recorded: [URLRequest] = []
    nonisolated(unsafe) private static var pending: [BalanceURLProtocol] = []
    nonisolated(unsafe) private static var held = false
    nonisolated(unsafe) private static var event: @Sendable (Int) -> Void = { _ in }
    nonisolated(unsafe) private static var active = 0
    nonisolated(unsafe) private static var maximum = 0
    private var response = Response()
    private var finished = false
    static var requests: [URLRequest] { lock.withLock { recorded } }
    static var maximumActive: Int { lock.withLock { maximum } }
    static func configure(_ responses: [String: [Response]], held: Bool = false, event: @escaping @Sendable (Int) -> Void = { _ in }) {
        lock.withLock { Self.responses = responses; recorded = []; pending = []; Self.held = held; Self.event = event; active = 0; maximum = 0 }
    }
    static func release() {
        let items = lock.withLock { held = false; let items = pending; pending = []; return items }
        items.forEach { $0.finish() }
    }
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    /// Captures body streams before publishing request events, so tests inspect actual authentication payloads.
    /// Held responses provide a deterministic seam for concurrency and cancellation instead of timing sleeps.
    override func startLoading() {
        var recordedRequest = request
        if let stream = request.httpBodyStream {
            stream.open()
            defer { stream.close() }
            var data = Data(), bytes = [UInt8](repeating: 0, count: 1_024)
            while stream.hasBytesAvailable {
                let count = stream.read(&bytes, maxLength: bytes.count)
                guard count > 0 else { break }
                data.append(contentsOf: bytes.prefix(count))
            }
            recordedRequest.httpBody = data
        }
        let (hold, count, event) = Self.lock.withLock {
            Self.recorded.append(recordedRequest)
            Self.active += 1; Self.maximum = max(Self.maximum, Self.active)
            let responseKey = Self.responses[request.url!.absoluteString] == nil ? request.url!.path : request.url!.absoluteString
            var queue = Self.responses[responseKey] ?? []
            response = queue.isEmpty ? .init(error: .unsupportedURL) : queue.removeFirst()
            Self.responses[responseKey] = queue
            if Self.held { Self.pending.append(self) }
            return (Self.held, Self.recorded.count, Self.event)
        }
        event(count)
        if !hold { finish() }
    }
    /// Completes each mock request once so cancellation cannot corrupt active-request bounds or deliver twice.
    private func finish() {
        guard Self.lock.withLock({ if finished { return false }; finished = true; Self.active -= 1; return true }) else { return }
        if let error = response.error { client?.urlProtocol(self, didFailWithError: URLError(error)); return }
        var headers = ["Content-Type": "application/json"].merging(response.headers, uniquingKeysWith: { _, new in new })
        if let length = response.contentLength { headers["Content-Length"] = String(length) }
        let http = HTTPURLResponse(url: response.url.flatMap(URL.init(string:)) ?? request.url!, statusCode: response.status, httpVersion: nil, headerFields: headers)!
        client?.urlProtocol(self, didReceive: http, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: response.data)
        client?.urlProtocolDidFinishLoading(self)
    }
    /// Removes cancelled held requests so later fixture release cannot deliver their response.
    override func stopLoading() {
        Self.lock.withLock { if !finished { finished = true; Self.active -= 1 }; Self.pending.removeAll { $0 === self } }
    }
}
