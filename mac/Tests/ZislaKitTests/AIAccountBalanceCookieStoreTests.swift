import Foundation
import Testing
@testable import ZislaCore
@testable import ZislaKit

struct AIAccountBalanceCookieStoreTests {
    @Test func geminiAppWebsiteFollowsItsSourceSelectionAndFiltersUnrelatedGoogleCookies() throws {
        #expect(AIAccountBalanceWebsite.selected(for: [.gemini], qoderRegions: [], geminiSources: [.cli]).isEmpty)
        #expect(AIAccountBalanceWebsite.selected(for: [.gemini], qoderRegions: [], geminiSources: [.app]) == [.geminiApp])
        #expect(AIAccountBalanceWebsite.selected(for: [], qoderRegions: [], geminiSources: [.app]).isEmpty)
        let secrets = BalanceMemorySecrets()
        let store = AIAccountBalanceCookieStore(secrets: secrets)
        try store.setCookie("SID=session; SAPISID=api; __Secure-1PSID=secure; unrelated=private", for: .geminiApp)
        #expect(try store.cookie(for: .geminiApp) == "SID=session; SAPISID=api; __Secure-1PSID=secure")
        let before = secrets.values
        for invalid in ["SAPISID=api", "other=private", "SID=valid; bad key=private", "SID=valid\r\nHost: evil.test"] {
            #expect(throws: AIAccountBalanceError.invalidCredentials) { try store.setCookie(invalid, for: .geminiApp) }
        }
        #expect(secrets.values == before)
        #expect(AIAccountBalanceWebsite.geminiApp.dashboard.absoluteString == "https://gemini.google.com/usage")
    }

    @Test(arguments: [Set<AIAccountBalanceQoderRegion>(), [.global], [.china], [.global, .china]])
    func selectedWebsitesFollowEachProviderAndOnlyQoderUsesRegionSelection(regions: Set<AIAccountBalanceQoderRegion>) {
        #expect(AIAccountBalanceWebsite.selected(for: [], qoderRegions: regions).isEmpty)
        #expect(AIAccountBalanceWebsite.selected(for: [.claude], qoderRegions: regions).isEmpty)
        let qoder = AIAccountBalanceWebsite.selected(for: [.coder], qoderRegions: regions)
        let expected: [AIAccountBalanceWebsite] = [.qoder, .qoderChina].filter {
            regions.contains($0 == .qoder ? .global : .china)
        }
        #expect(qoder == expected)
        #expect(AIAccountBalanceWebsite.selected(for: [.trae], qoderRegions: regions) == [.trae])
        #expect(AIAccountBalanceWebsite.selected(for: [.delta], qoderRegions: regions) == [.zed])
        #expect(AIAccountBalanceWebsite.selected(for: [.zed, .delta], qoderRegions: regions) == [.zed])
        #expect(AIAccountBalanceWebsite.zed.title == "Zed / Delta")
        #expect(AIAccountBalanceWebsite.selected(for: [.zed], qoderRegions: regions) == [.zed])
        #expect(AIAccountBalanceWebsite.selected(for: [.coder, .trae, .zed], qoderRegions: regions) == expected + [.trae, .zed])
    }

    /// Region isolation and private database permissions must survive deleting one website credential.
    @Test func storesRegionsSeparatelyInPrivateDatabaseAndClearsOnlyChosenCookie() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("zisla-balance-cookie-\(UUID())")
        defer { try? FileManager.default.removeItem(at: directory) }
        let database = directory.appendingPathComponent("secrets.sqlite")
        let secrets = DatabaseAIAgentSecretStore(storageURL: database)
        let store = AIAccountBalanceCookieStore(secrets: secrets)
        try secrets.setSecret("untouched", for: "other-account")
        try store.setCookie("Cookie: global=fixture-global", for: .qoder)
        try store.setCookie("cn=fixture-cn", for: .qoderChina)
        #expect(try store.cookie(for: .qoder) == "global=fixture-global")
        #expect(try store.cookie(for: .qoderChina) == "cn=fixture-cn")
        try store.removeCookie(for: .qoder)
        #expect(try store.cookie(for: .qoder) == nil)
        #expect(try store.cookie(for: .qoderChina) == "cn=fixture-cn")
        #expect(try secrets.secret(for: "other-account") == "untouched")
        #expect((try FileManager.default.attributesOfItem(atPath: database.path)[.posixPermissions] as? NSNumber)?.intValue == 0o600)
        #expect((try FileManager.default.attributesOfItem(atPath: directory.path)[.posixPermissions] as? NSNumber)?.intValue == 0o700)
    }

    /// Validation failures must preserve stored values, while unrelated browser cookies never enter Zed authentication.
    @Test func invalidCookiesHaveNoSideEffectsAndZedForwardsOnlyKnownSessionCookies() throws {
        let secrets = BalanceMemorySecrets()
        let store = AIAccountBalanceCookieStore(secrets: secrets)
        try store.setCookie("zed.session=fixture; unrelated=private; c15t=consent; cf_clearance=clear", for: .zed)
        #expect(try store.cookie(for: .zed) == "zed.session=fixture; c15t=consent; cf_clearance=clear")
        let before = secrets.values
        for value in ["", "secret", "session=\r\nHost: injected", "=missing", "session=", "bad key=secret", "other=secret"] {
            #expect(throws: AIAccountBalanceError.invalidCredentials) { try store.setCookie(value, for: .zed) }
        }
        #expect(secrets.values == before)
        #expect(!String(describing: AIAccountBalanceError.invalidCredentials).contains("private"))
    }

    /// Browser-style trailing separators are accepted without relaxing validation of any nonempty cookie pair.
    @Test func pastedCookiesIgnoreEmptySegmentsButRejectMalformedNonemptyParts() throws {
        let secrets = BalanceMemorySecrets()
        let store = AIAccountBalanceCookieStore(secrets: secrets)
        for website in AIAccountBalanceWebsite.allCases {
            let cookie = website == .geminiApp ? "Cookie: SID=fixture; ; c15t=consent; " : "Cookie: zed.session=fixture; ; c15t=consent; "
            try store.setCookie(cookie, for: website)
            #expect(try store.cookie(for: website) == (website == .geminiApp ? "SID=fixture" : "zed.session=fixture; c15t=consent"))
        }
        let before = secrets.values
        for value in ["; ; ", "session=fixture; broken;", "session=fixture; bad key=secret;", "session=fixture; empty=;"] {
            #expect(throws: AIAccountBalanceError.invalidCredentials) { try store.setCookie(value, for: .qoder) }
        }
        #expect(secrets.values == before)
    }

    /// Persistence failure must remain visible for save, clear, and load instead of producing false success.
    @Test func storageFailuresPropagateWithoutOverwritingOrReportingSuccess() throws {
        let store = AIAccountBalanceCookieStore(secrets: FailingBalanceSecrets())
        #expect(throws: AIAgentSecretStoreError.storageFailed("fixture")) { try store.setCookie("session=fixture", for: .trae) }
        #expect(throws: AIAgentSecretStoreError.storageFailed("fixture")) { try store.removeCookie(for: .trae) }
        #expect(throws: AIAgentSecretStoreError.storageFailed("fixture")) { try store.cookie(for: .trae) }
    }
}

private final class BalanceMemorySecrets: AIAgentSecretStoring, @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [String: String] = [:]
    var values: [String: String] { lock.withLock { storage } }
    func secret(for reference: String) throws -> String? { lock.withLock { storage[reference] } }
    func setSecret(_ secret: String, for reference: String) throws { lock.withLock { storage[reference] = secret } }
    func removeSecret(for reference: String) throws { _ = lock.withLock { storage.removeValue(forKey: reference) } }
}
private struct FailingBalanceSecrets: AIAgentSecretStoring {
    func secret(for reference: String) throws -> String? { throw AIAgentSecretStoreError.storageFailed("fixture") }
    func setSecret(_ secret: String, for reference: String) throws { throw AIAgentSecretStoreError.storageFailed("fixture") }
    func removeSecret(for reference: String) throws { throw AIAgentSecretStoreError.storageFailed("fixture") }
}
