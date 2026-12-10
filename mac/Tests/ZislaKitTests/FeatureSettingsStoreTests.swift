import Foundation
import Testing

@testable import ZislaCore
@testable import ZislaKit

struct FeatureSettingsStoreTests {
    @Test @MainActor
    func islandControlStyleSurvivesReloadAndResetWithoutChangingOtherSettings() throws {
        let suite = "Zisla.IslandControlStyle.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(Data(#"{"mediaEnabled":false}"#.utf8), forKey: "feature-settings-v1")
        let store = FeatureSettingsStore(defaults: defaults)
        #expect(store.settings.islandControlStyle == .flat)
        for style in IslandControlStyle.allCases {
            store.settings.islandControlStyle = style
            store.flushPendingChanges()
            let reopened = FeatureSettingsStore(defaults: defaults)
            #expect(reopened.settings.islandControlStyle == style)
            #expect(!reopened.settings.mediaEnabled)
        }
        store.reset()
        store.flushPendingChanges()
        #expect(FeatureSettingsStore(defaults: defaults).settings.islandControlStyle == .flat)
    }

    @Test @MainActor
    func commandPaletteDefaultsAndExplicitChoicesSurviveReloadAndReset() throws {
        let suite = "Zisla.CommandPalette.Defaults.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        for data in [nil, Data(#"{"mediaEnabled":false}"#.utf8), Data(#"{"commandPaletteEnabled":"invalid"}"#.utf8)] {
            defaults.set(data, forKey: "feature-settings-v1")
            let store = FeatureSettingsStore(defaults: defaults)
            #expect(store.settings.commandPaletteEnabled)
            #expect(store.settings.commandPaletteHotkey == FeatureSettings.default.commandPaletteHotkey)
            store.settings.commandPaletteEnabled = false
            store.settings.commandPaletteAppleShortcutsEnabled = true
            store.settings.commandPaletteHotkey = .init(keyCode: 40, carbonModifiers: 0x0100, keyDisplayName: "K")
            store.flushPendingChanges()
            let restored = FeatureSettingsStore(defaults: defaults)
            #expect(restored.settings == store.settings)
            #expect(!restored.settings.commandPaletteEnabled)
            restored.reset()
            restored.flushPendingChanges()
            let reset = FeatureSettingsStore(defaults: defaults)
            #expect(reset.settings.commandPaletteEnabled)
            #expect(!reset.settings.commandPaletteAppleShortcutsEnabled)
            #expect(reset.settings.commandPaletteHotkey == FeatureSettings.default.commandPaletteHotkey)
        }
    }

    @Test @MainActor
    func displayModesPositionsAndMaterialsSurviveRelaunchAndResetIndependently() throws {
        let suite = "Zisla.DisplayModes.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = FeatureSettingsStore(defaults: defaults)
        store.settings.islandDisplaySettings = [
            "built-in": IslandDisplaySettings(mode: .hidden, notchBackground: .black),
            "external": IslandDisplaySettings(mode: .pill, placement: IslandPlacement(mode: .custom, edge: .left, offset: 0.3),
                                              notchBackground: .liquidGlass),
        ]
        store.settings.mediaEnabled = false
        store.flushPendingChanges()
        let restored = FeatureSettingsStore(defaults: defaults)
        #expect(restored.settings == store.settings)
        restored.settings.islandDisplaySettings["external"]?.placement = IslandPlacement()
        #expect(restored.settings.islandDisplaySettings["external"]?.notchBackground == .liquidGlass)
        restored.settings.islandDisplaySettings["external"]?.notchBackground = .frosted
        restored.flushPendingChanges()
        let reopened = FeatureSettingsStore(defaults: defaults)
        #expect(reopened.settings.islandDisplaySettings["external"]?.placement(for: .custom)?.offset == 0.3)
        #expect(reopened.settings.islandDisplaySettings["built-in"]?.mode == .hidden)
        #expect(reopened.settings.islandDisplaySettings["built-in"]?.notchBackground == .black)
        #expect(reopened.settings.islandDisplaySettings["external"]?.notchBackground == .frosted)
        #expect(reopened.settings.islandNotchBackground == .black)
        #expect(!reopened.settings.mediaEnabled)
        reopened.reset()
        reopened.flushPendingChanges()
        #expect(FeatureSettingsStore(defaults: defaults).settings.islandDisplaySettings.isEmpty)
    }
    @Test @MainActor
    func moduleOrderPersistsAndRestoringDefaultPreservesOtherChoices() throws {
        let suiteName = "Zisla.ModuleOrder.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let store = FeatureSettingsStore(defaults: defaults, persistenceDelay: .seconds(60))
        #expect(store.settings.moduleOrder == IslandModuleOrder.defaultOrder)
        let customOrder = Array(IslandModuleOrder.defaultOrder.reversed())
        store.settings.moduleOrder = customOrder
        store.settings.mediaEnabled = false
        store.settings.clipboardHistoryEnabled = false
        store.flushPendingChanges()

        let restored = FeatureSettingsStore(defaults: defaults, persistenceDelay: .seconds(60))
        #expect(restored.settings == store.settings)
        #expect(restored.settings.moduleOrder == customOrder)
        restored.settings.clipboardHistoryEnabled = true
        restored.flushPendingChanges()
        #expect(FeatureSettingsStore(defaults: defaults).settings.moduleOrder == customOrder)

        var expected = restored.settings
        expected.moduleOrder = IslandModuleOrder.defaultOrder
        restored.settings.moduleOrder = IslandModuleOrder.defaultOrder
        restored.flushPendingChanges()
        #expect(FeatureSettingsStore(defaults: defaults).settings == expected)
    }

    @Test(arguments: [false, true], [false, true]) @MainActor
    func combinedMonitorChoiceSurvivesLegacyLoadingRelaunchAndReset(systemEnabled: Bool, batteryEnabled: Bool) throws {
        let suiteName = "Zisla.CombinedMonitor.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        defaults.set(try JSONSerialization.data(withJSONObject: [
            "systemMonitorEnabled": systemEnabled,
            "batteryMonitorEnabled": batteryEnabled,
            "mediaEnabled": false,
        ]), forKey: "feature-settings-v1")

        let store = FeatureSettingsStore(defaults: defaults)
        #expect(store.settings.systemMonitorEnabled == systemEnabled)
        #expect(!store.settings.mediaEnabled)
        store.settings.systemMonitorEnabled.toggle()
        store.flushPendingChanges()
        let restored = FeatureSettingsStore(defaults: defaults)
        #expect(restored.settings.systemMonitorEnabled == !systemEnabled)
        #expect(!restored.settings.mediaEnabled)
        let data = try #require(defaults.data(forKey: "feature-settings-v1"))
        let object = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(object["batteryMonitorEnabled"] == nil)
        restored.reset()
        restored.flushPendingChanges()
        #expect(FeatureSettingsStore(defaults: defaults).settings.systemMonitorEnabled)
    }

    @Test @MainActor
    func automaticSystemCleanupChoicesPersistAndResetWithoutChangingVoiceCleanup() throws {
        let suite = "Zisla.SystemCleanupSettings.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = FeatureSettingsStore(defaults: defaults)
        store.settings.systemCleanupPolicy = .thirtyDays
        store.settings.systemCleanupScope = .all
        store.settings.voiceRecordingCleanupPolicy = .sevenDays
        store.settings.systemMonitorEnabled = false
        store.flushPendingChanges()
        let restored = FeatureSettingsStore(defaults: defaults)
        #expect(restored.settings == store.settings)
        #expect(restored.settings.systemCleanupPolicy == .thirtyDays)
        #expect(restored.settings.systemCleanupScope == .all)
        #expect(restored.settings.voiceRecordingCleanupPolicy == .sevenDays)
        restored.reset()
        restored.flushPendingChanges()
        let reset = FeatureSettingsStore(defaults: defaults)
        #expect(reset.settings.systemCleanupPolicy == .never)
        #expect(reset.settings.systemCleanupScope == .trustedOnly)
    }

    @Test @MainActor
    func scheduledTrashChoiceLoadsDisabledThenPersistsAndResetsIndependently() throws {
        let suite = "Zisla.TrashCleanupSettings.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(Data(#"{"systemCleanupPolicy":"sevenDays","clipboardHistoryCleanupPolicy":"fifteenDays","voiceRecordingCleanupPolicy":"thirtyDays"}"#.utf8),
                     forKey: "feature-settings-v1")
        let store = FeatureSettingsStore(defaults: defaults)
        #expect(store.settings.trashCleanupPolicy == .never)
        #expect(store.settings.systemCleanupPolicy == .sevenDays)
        #expect(store.settings.clipboardHistoryCleanupPolicy == .fifteenDays)
        #expect(store.settings.voiceRecordingCleanupPolicy == .thirtyDays)
        store.settings.trashCleanupPolicy = .thirtyDays
        store.flushPendingChanges()
        let restored = FeatureSettingsStore(defaults: defaults)
        #expect(restored.settings == store.settings)
        #expect(restored.settings.trashCleanupPolicy == .thirtyDays)
        restored.settings.trashCleanupPolicy = .never
        restored.flushPendingChanges()
        #expect(FeatureSettingsStore(defaults: defaults).settings.trashCleanupPolicy == .never)
        #expect(restored.settings.systemCleanupPolicy == .sevenDays)
        #expect(restored.settings.clipboardHistoryCleanupPolicy == .fifteenDays)
        #expect(restored.settings.voiceRecordingCleanupPolicy == .thirtyDays)
        restored.reset()
        restored.flushPendingChanges()
        #expect(FeatureSettingsStore(defaults: defaults).settings.trashCleanupPolicy == .never)
    }

    @Test @MainActor
    func automaticPowerPreferencesLoadSafelyPersistIndependentlyAndReset() throws {
        let suite = "Zisla.AutomaticPowerSettings.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(Data(#"{"systemMonitorEnabled":false,"trashCleanupPolicy":"fifteenDays"}"#.utf8),
                     forKey: "feature-settings-v1")
        let store = FeatureSettingsStore(defaults: defaults)
        #expect(!store.settings.automaticPowerModeEnabled)
        #expect(store.settings.powerAdapterDefaultMode == .automatic)
        #expect(store.settings.batteryDefaultMode == .lowPower)
        #expect(store.settings.lowBatteryPowerModeEnabled)
        store.settings.automaticPowerModeEnabled = true
        store.settings.powerAdapterDefaultMode = .highPower
        store.settings.batteryDefaultMode = .automatic
        store.settings.lowBatteryPowerModeEnabled = false
        store.flushPendingChanges()
        let restored = FeatureSettingsStore(defaults: defaults)
        #expect(restored.settings == store.settings)
        #expect(restored.settings.automaticPowerModeEnabled)
        #expect(restored.settings.powerAdapterDefaultMode == .highPower)
        #expect(restored.settings.batteryDefaultMode == .automatic)
        #expect(!restored.settings.lowBatteryPowerModeEnabled)
        #expect(!restored.settings.systemMonitorEnabled)
        #expect(restored.settings.trashCleanupPolicy == .fifteenDays)
        restored.settings.automaticPowerModeEnabled = false
        restored.flushPendingChanges()
        let disabled = FeatureSettingsStore(defaults: defaults)
        #expect(!disabled.settings.automaticPowerModeEnabled)
        #expect(disabled.settings.powerAdapterDefaultMode == .highPower)
        #expect(disabled.settings.batteryDefaultMode == .automatic)
        #expect(!disabled.settings.lowBatteryPowerModeEnabled)
        disabled.reset()
        disabled.flushPendingChanges()
        let reset = FeatureSettingsStore(defaults: defaults)
        #expect(!reset.settings.automaticPowerModeEnabled)
        #expect(reset.settings.powerAdapterDefaultMode == .automatic)
        #expect(reset.settings.batteryDefaultMode == .lowPower)
        #expect(reset.settings.lowBatteryPowerModeEnabled)
    }

    @Test(arguments: IslandEdge.allCases) @MainActor
    func rememberedCustomPlacementSurvivesStoreRecreationAndReset(edge: IslandEdge) throws {
        let suiteName = "Zisla.IslandPlacement.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let store = FeatureSettingsStore(defaults: defaults)
        #expect(store.settings.islandPlacement(for: .custom) == nil)
        let custom = IslandPlacement(mode: .custom, edge: edge, offset: 0.73, inwardDistance: 32)
        store.settings.islandLayoutStyle = .pill
        store.settings.islandPlacement = custom
        store.settings.islandPlacement = try #require(store.settings.islandPlacement(for: .camera))
        store.flushPendingChanges()

        let restored = FeatureSettingsStore(defaults: defaults)
        #expect(restored.settings.islandPlacement == IslandPlacement())
        #expect(restored.settings.islandPlacement(for: .custom) == custom)
        restored.settings.islandLayoutStyle = .notch
        restored.settings.islandLayoutStyle = .pill
        restored.settings.islandPlacement = try #require(restored.settings.islandPlacement(for: .custom))
        restored.flushPendingChanges()
        #expect(FeatureSettingsStore(defaults: defaults).settings.islandPlacement == custom)

        restored.reset()
        restored.flushPendingChanges()
        let reset = FeatureSettingsStore(defaults: defaults)
        #expect(reset.settings.islandPlacement == IslandPlacement())
        #expect(reset.settings.islandPlacement(for: .custom) == nil)
    }

    @Test @MainActor
    func moreInformationOptOutPersistsAcrossRelaunchAndResetRestoresItsDefault() throws {
        let suite = "Zisla.FloatingIslandInformation.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = FeatureSettingsStore(defaults: defaults, persistenceDelay: .seconds(60))
        #expect(store.settings.islandShowMoreInformation)
        store.settings.islandShowMoreInformation = false
        store.flushPendingChanges()
        let reloaded = FeatureSettingsStore(defaults: defaults, persistenceDelay: .seconds(60))
        #expect(!reloaded.settings.islandShowMoreInformation)
        #expect(reloaded.settings == store.settings)
        reloaded.reset()
        reloaded.flushPendingChanges()
        #expect(FeatureSettingsStore(defaults: defaults).settings.islandShowMoreInformation)
    }

    @Test @MainActor
    func customUserCareIntervalPersistsAcrossDisablingAndResetRestoresTheDefault() throws {
        let suiteName = "Zisla.UserCareInterval.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let store = FeatureSettingsStore(defaults: defaults)
        store.settings.userCareEnabled = true
        store.settings.userCareReminderInterval = 3_723
        store.flushPendingChanges()
        let restored = FeatureSettingsStore(defaults: defaults)
        #expect(restored.settings.userCareEnabled)
        #expect(restored.settings.userCareReminderInterval == 3_723)
        restored.settings.userCareEnabled = false
        restored.flushPendingChanges()
        let disabled = FeatureSettingsStore(defaults: defaults)
        #expect(disabled.settings.userCareReminderInterval == 3_723)
        disabled.reset()
        disabled.flushPendingChanges()
        #expect(FeatureSettingsStore(defaults: defaults).settings.userCareReminderInterval == 2_700)
    }

    @Test @MainActor
    func userCareOptOutPersistsAndResetRestoresTheEnabledDefault() throws {
        let suiteName = "Zisla.UserCareSettings.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        defaults.set(Data(#"{"petEnabled":false,"sideNoticesEnabled":false}"#.utf8), forKey: "feature-settings-v1")

        let store = FeatureSettingsStore(defaults: defaults)
        #expect(store.settings.userCareEnabled)
        #expect(!store.settings.petEnabled)
        #expect(!store.settings.sideNoticesEnabled)
        store.settings.userCareEnabled = false
        store.flushPendingChanges()
        let restored = FeatureSettingsStore(defaults: defaults)
        #expect(!restored.settings.userCareEnabled)
        #expect(!restored.settings.sideNoticesEnabled)
        restored.reset()
        #expect(restored.settings.userCareEnabled)
        restored.flushPendingChanges()
        #expect(FeatureSettingsStore(defaults: defaults).settings.userCareEnabled)
    }

    @Test(arguments: ["missing", "empty", "null", "invalid"]) @MainActor
    func nonInvasiveDefaultsApplyToNewLegacyAndInvalidStoresAndReset(source: String) throws {
        let suiteName = "Zisla.NonInvasiveDefaults.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        switch source {
        case "empty": defaults.set(Data("{}".utf8), forKey: "feature-settings-v1")
        case "null":
            defaults.set(Data(#"{"dailyBriefing":{"enabled":null},"windowPreviewsEnabled":null,"contextNotesEnabled":null}"#.utf8), forKey: "feature-settings-v1")
        case "invalid": defaults.set(Data("invalid".utf8), forKey: "feature-settings-v1")
        default: break
        }
        let store = FeatureSettingsStore(defaults: defaults)
        #expect(store.settings.dailyBriefing.enabled)
        #expect(store.settings.windowPreviewsEnabled)
        #expect(store.settings.contextNotesEnabled)
        #expect(store.settings.menuBarAppIconEnabled)
        #expect(store.settings.statusIconDestination == .island)
        #expect(store.settings.systemMonitorMenuBarLayout == .stacked)
        #expect(store.settings.systemMonitorMenuBarCombinedIconEnabled)
        #expect(store.settings.systemMonitorMenuBarHeadphoneOptions.replacesNetworkIcon)
        let enabled = store.settings
        store.settings.dailyBriefing.enabled = false
        store.settings.dailyBriefing.minuteOfDay = 1385
        store.settings.windowPreviewsEnabled = false
        store.settings.contextNotesEnabled = false
        store.settings.menuBarAppIconEnabled = false
        store.settings.statusIconDestination = .menuBar
        store.settings.systemMonitorMenuBarLayout = .none
        store.settings.systemMonitorMenuBarCombinedIconEnabled = false
        store.settings.systemMonitorMenuBarHeadphoneOptions.replacesNetworkIcon = false
        store.flushPendingChanges()
        let restored = FeatureSettingsStore(defaults: defaults)
        #expect(restored.settings == store.settings)
        restored.reset()
        #expect(restored.settings == enabled)
        restored.flushPendingChanges()
        #expect(FeatureSettingsStore(defaults: defaults).settings == enabled)
    }

    @Test @MainActor
    func screenshotEditorHotkeysPersistAndMigrationMarkerIsWrittenOnLoad() throws {
        let suiteName = "Zisla.ScreenshotHotkeys.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        defaults.set(Data("{}".utf8), forKey: "feature-settings-v1")
        let store = FeatureSettingsStore(defaults: defaults)
        let data = try #require(defaults.data(forKey: "feature-settings-v1"))
        let migrated = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(migrated["screenshotHotkeyVersion"] as? Int == ScreenshotHotkeyDefaults.currentVersion)
        store.settings.screenshotStashHotkey = .init(keyCode: 15, carbonModifiers: 0x0800, keyDisplayName: "R")
        store.settings.screenshotEditorLongHotkey = .init(keyCode: 17, carbonModifiers: 0x0800, keyDisplayName: "T")
        store.flushPendingChanges()
        let restored = FeatureSettingsStore(defaults: defaults)
        #expect(restored.settings == store.settings)
    }

    @Test(arguments: ["defaults", "custom", "previousWithVoiceShortcut"]) @MainActor
    func oldScreenshotLayoutMigratesAndPersistsOnFirstLoad(layout: String) throws {
        let suiteName = "Zisla.ScreenshotHotkeys.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        var old = FeatureSettings.default
        old.screenshotToolHotkeys = ScreenshotHotkeyDefaults.versionOneTools
        old.screenshotEditorLongHotkey = .init(keyCode: 29, carbonModifiers: 0x1000, keyDisplayName: "0")
        if layout == "custom" {
            old.screenshotToolHotkeys["rectangle"] = .init(keyCode: 15, carbonModifiers: 0x0800, keyDisplayName: "R")
            old.screenshotStashHotkey = .init(keyCode: 17, carbonModifiers: 0x0800, keyDisplayName: "T")
        } else if layout == "previousWithVoiceShortcut" {
            old.screenshotToolHotkeys = ScreenshotHotkeyDefaults.previousTools
            old.screenshotPinHotkey = .init(keyCode: 19, carbonModifiers: 0x1000, keyDisplayName: "2")
            old.screenshotLongHotkey = .init(keyCode: 20, carbonModifiers: 0x1000, keyDisplayName: "3")
            old.voiceInputHotkeyPreset = .init(keyCode: 21, carbonModifiers: 0x1000, keyDisplayName: "4")
        }
        var object = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(old)) as? [String: Any])
        if layout == "previousWithVoiceShortcut" {
            object.removeValue(forKey: "screenshotHotkeyVersion")
            object.removeValue(forKey: "screenshotStashHotkey")
            object.removeValue(forKey: "screenshotEditorLongHotkey")
        } else {
            object["screenshotHotkeyVersion"] = 1
        }
        defaults.set(try JSONSerialization.data(withJSONObject: object), forKey: "feature-settings-v1")

        let store = FeatureSettingsStore(defaults: defaults)
        let data = try #require(defaults.data(forKey: "feature-settings-v1"))
        let persisted = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(persisted["screenshotHotkeyVersion"] as? Int == ScreenshotHotkeyDefaults.currentVersion)
        #expect(try JSONDecoder().decode(FeatureSettings.self, from: data) == store.settings)
        if layout == "custom" {
            #expect(store.settings.screenshotStashHotkey == old.screenshotStashHotkey)
            #expect(store.settings.screenshotEditorLongHotkey == old.screenshotEditorLongHotkey)
            for (id, hotkey) in old.screenshotToolHotkeys {
                #expect(store.settings.screenshotToolHotkeys[id] == hotkey)
            }
            #expect(store.settings.screenshotToolHotkeys.count == 10)
        } else if layout == "previousWithVoiceShortcut" {
            #expect(store.settings.voiceInputHotkeyPreset == old.voiceInputHotkeyPreset)
            let editor = [store.settings.screenshotPinHotkey, store.settings.screenshotStashHotkey,
                          store.settings.screenshotEditorLongHotkey] + Array(store.settings.screenshotToolHotkeys.values)
            #expect(editor.allSatisfy { !$0.conflicts(with: old.voiceInputHotkeyPreset) })
            #expect(store.settings.screenshotToolHotkeys["ellipse"]?.keyDisplayName == "5")
            #expect(store.settings.screenshotToolHotkeys.count == 10)
        } else {
            #expect(store.settings == FeatureSettings.default)
        }
        let restored = FeatureSettingsStore(defaults: defaults)
        #expect(restored.settings == store.settings)
        #expect(defaults.data(forKey: "feature-settings-v1") == data)
    }

    @Test @MainActor
    func fileShelfShakeOptOutSurvivesParentChangesAndStoreRecreation() throws {
        let suiteName = "Zisla.FeatureSettingsStoreTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let store = FeatureSettingsStore(defaults: defaults)
        store.settings.fileShelfShakeEnabled = false
        #expect(store.settings.fileShelfEnabled)
        store.settings.fileShelfEnabled = false
        store.flushPendingChanges()
        let restored = FeatureSettingsStore(defaults: defaults)
        #expect(!restored.settings.fileShelfEnabled)
        #expect(!restored.settings.fileShelfShakeEnabled)
        restored.settings.fileShelfEnabled = true
        #expect(!restored.settings.fileShelfShakeEnabled)
        restored.flushPendingChanges()
        let restarted = FeatureSettingsStore(defaults: defaults)
        #expect(restarted.settings.fileShelfEnabled)
        #expect(!restarted.settings.fileShelfShakeEnabled)
        restarted.reset()
        #expect(restarted.settings.fileShelfEnabled)
        #expect(restarted.settings.fileShelfShakeEnabled)
        restarted.flushPendingChanges()
        #expect(FeatureSettingsStore(defaults: defaults).settings.fileShelfShakeEnabled)
    }

    @Test @MainActor
    func aiResultSweepOptOutSurvivesStoreRecreationAndResetRestoresDefault() throws {
        let suiteName = "Zisla.FeatureSettingsStoreTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let store = FeatureSettingsStore(defaults: defaults)
        store.settings.aiTaskResultSweepEnabled = false
        store.flushPendingChanges()
        let restored = FeatureSettingsStore(defaults: defaults)
        #expect(!restored.settings.aiTaskResultSweepEnabled)
        restored.reset()
        #expect(restored.settings.aiTaskResultSweepEnabled)
        restored.flushPendingChanges()
        #expect(FeatureSettingsStore(defaults: defaults).settings.aiTaskResultSweepEnabled)
    }

    @Test @MainActor
    func persistsOnlyTheLatestCoalescedSettingsSnapshot() throws {
        let suiteName = "Zisla.FeatureSettingsStoreTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = FeatureSettingsStore(
            defaults: defaults,
            persistenceDelay: .milliseconds(250)
        )
        var first = store.settings
        first.weatherEnabled = false
        store.settings = first

        var latest = first
        latest.clipboardHistoryEnabled = true
        store.settings = latest

        store.flushPendingChanges()

        let data = try #require(defaults.data(forKey: "feature-settings-v1"))
        let persisted = try JSONDecoder().decode(FeatureSettings.self, from: data)
        #expect(persisted == latest)
    }

    @Test @MainActor
    func migratesMissingUpdateChannelToTheBundleDefault() throws {
        let suiteName = "Zisla.FeatureSettingsStoreTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        defaults.set(
            Data(#"{"activityNoticeDisplayDuration":"threeSeconds"}"#.utf8),
            forKey: "feature-settings-v1"
        )

        let store = FeatureSettingsStore(defaults: defaults, defaultUpdateChannel: .preview)
        #expect(store.settings.updateChannel == .preview)

        let data = try #require(defaults.data(forKey: "feature-settings-v1"))
        let persisted = try JSONDecoder().decode(FeatureSettings.self, from: data)
        #expect(persisted.updateChannel == .preview)
    }

    @Test @MainActor
    func preservesAnExplicitlySelectedUpdateChannel() throws {
        let suiteName = "Zisla.FeatureSettingsStoreTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        var settings = FeatureSettings.default
        settings.updateChannel = .release
        defaults.set(try JSONEncoder().encode(settings), forKey: "feature-settings-v1")

        let store = FeatureSettingsStore(defaults: defaults, defaultUpdateChannel: .preview)
        #expect(store.settings.updateChannel == .release)
    }

    @Test @MainActor
    func resetRestoresTheBundledManualUpdateChannel() throws {
        let suiteName = "Zisla.FeatureSettingsStoreTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = FeatureSettingsStore(defaults: defaults, defaultUpdateChannel: .preview)
        store.settings.updateChannel = .release
        store.reset()

        #expect(store.settings.updateChannel == .preview)
    }
}
