import Foundation
import Testing
import ZislaCore

struct ApplicationOpenRepairSettingsTests {
    @Test(arguments: [false, true], [false, true])
    func repairAndMonitoringRespectTheRecognitionControls(assistantEnabled: Bool, monitoringEnabled: Bool) throws {
        for kinds: Set<ClipboardAssistantKind> in [[], [.url], [.app], [.appCannotOpen], [.url, .appCannotOpen]] {
            var settings = FeatureSettings.default
            settings.clipboardAssistantEnabled = assistantEnabled
            settings.applicationOpenFailureMonitoringEnabled = monitoringEnabled
            settings.clipboardAssistantEnabledKinds = kinds
            let kindEnabled = kinds.isEmpty || kinds.contains(.appCannotOpen)
            #expect(settings.applicationOpenRepairEnabled == (assistantEnabled && kindEnabled))
            #expect(settings.applicationOpenFailureMonitoringActive == (assistantEnabled && monitoringEnabled && kindEnabled))
            let restored = try JSONDecoder().decode(FeatureSettings.self, from: JSONEncoder().encode(settings))
            #expect(restored.applicationOpenRepairEnabled == settings.applicationOpenRepairEnabled)
            #expect(restored.applicationOpenFailureMonitoringActive == settings.applicationOpenFailureMonitoringActive)
            #expect(restored.applicationOpenFailureMonitoringEnabled == monitoringEnabled)
            #expect(restored.clipboardAssistantEnabledKinds == kinds)
        }
    }

    @Test
    func systemFailureMonitoringDefaultsOnAndRoundTripsIndependently() throws {
        #expect(FeatureSettings.default.applicationOpenFailureMonitoringEnabled)
        let legacy = try JSONDecoder().decode(FeatureSettings.self, from: Data("{}".utf8))
        #expect(legacy.applicationOpenFailureMonitoringEnabled)
        #expect(legacy.applicationOpenFailureMonitoringActive)
        for enabled in [false, true] {
            var settings = FeatureSettings.default
            settings.applicationOpenFailureMonitoringEnabled = enabled
            settings.clipboardAssistantEnabled = false
            let restored = try JSONDecoder().decode(FeatureSettings.self, from: JSONEncoder().encode(settings))
            #expect(restored.applicationOpenFailureMonitoringEnabled == enabled)
            #expect(!restored.clipboardAssistantEnabled)
            #expect(restored.clipboardAssistantEnabledKinds == settings.clipboardAssistantEnabledKinds)
        }
    }

    @Test
    func repairHasOneActionAndIsEnabledByDefault() throws {
        let kind = try #require(ClipboardAssistantKind(rawValue: "appCannotOpen"))
        #expect(ClipboardAssistantKind.allCases.filter { $0 == kind }.count == 1)
        #expect(FeatureSettings.default.clipboardAssistantEnabledKinds.contains(kind))
        #expect(ClipboardAssistantActionOrder.defaults(for: kind).map(\.rawValue) == ["repairAndOpenApp"])
        #expect(FeatureSettings.default.clipboardAssistantActionOrders[kind]?.map(\.rawValue) == ["repairAndOpenApp"])
    }

    @Test
    func versionFourEnablesRepairOnceWithoutRestoringOtherOptOuts() throws {
        let kind = try #require(ClipboardAssistantKind(rawValue: "appCannotOpen"))
        let data = Data(#"{"clipboardAssistantKindSetVersion":4,"clipboardAssistantEnabledKinds":["url"],"clipboardAssistantConversionDefaultApplied":true,"clipboardAssistantAppDefaultApplied":true}"#.utf8)
        var settings = try JSONDecoder().decode(FeatureSettings.self, from: data)
        #expect(settings.clipboardAssistantEnabledKinds == [.url, kind, .savedContentMatch])
        #expect(settings.clipboardAssistantKindSetVersion == FeatureSettings.clipboardAssistantKindSetVersionCurrent)
        settings.clipboardAssistantEnabledKinds.remove(kind)
        for _ in 0..<2 {
            settings = try JSONDecoder().decode(FeatureSettings.self, from: JSONEncoder().encode(settings))
            #expect(settings.clipboardAssistantEnabledKinds == [.url, .savedContentMatch])
            #expect(settings.clipboardAssistantKindSetVersion == FeatureSettings.clipboardAssistantKindSetVersionCurrent)
        }
    }

    @Test
    func emptySelectionKeepsItsAllKindsMeaning() throws {
        let settings = try JSONDecoder().decode(FeatureSettings.self, from: Data(#"{"clipboardAssistantKindSetVersion":4,"clipboardAssistantEnabledKinds":[]}"#.utf8))
        #expect(settings.clipboardAssistantEnabledKinds.isEmpty)
        #expect(settings.clipboardAssistantKindSetVersion == FeatureSettings.clipboardAssistantKindSetVersionCurrent)
    }

    @Test
    func repairUpgradeKeepsCustomActions() throws {
        let kind = try #require(ClipboardAssistantKind(rawValue: "appCannotOpen"))
        var settings = FeatureSettings.default
        settings.clipboardAssistantKindSetVersion = 4
        settings.clipboardAssistantActionOrders[.url] = [.share, .openURL, .openDownload, .addToQuickNote]
        settings.clipboardAssistantActionOrders.removeValue(forKey: kind)
        let restored = try JSONDecoder().decode(FeatureSettings.self, from: JSONEncoder().encode(settings))
        #expect(restored.clipboardAssistantActionOrders[.url] == settings.clipboardAssistantActionOrders[.url])
        #expect(restored.clipboardAssistantActionOrders[kind]?.map(\.rawValue) == ["repairAndOpenApp"])
    }
}
