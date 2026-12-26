import AppKit
import Foundation
import SwiftUI
import Testing
import ZislaCore
import ZislaKit
@testable import Zisla

@MainActor
struct LocalModelDiscoveryStateTests {
    @Test(arguments: AIEndpointKind.allCases)
    func enabledConfigurationLoadsModelsWithoutAManualFetch(kind: AIEndpointKind) async throws {
        let endpoint = AIEndpoint(name: kind.defaultEndpointName, baseURL: kind.defaultBaseURL, kind: kind)
        let state = LocalModelDiscoveryState { requested, key, action in
            #expect(requested == endpoint)
            #expect(key == "test-key")
            #expect(action == .discover)
            return AILocalModelCatalog(models: [AIDiscoveredModel(name: "installed-model")])
        }
        let task = try #require(state.refresh(endpoint: endpoint, apiKey: "test-key", isEnabled: true, delay: .zero))
        #expect(state.isLoading)
        await task.value
        #expect(state.catalog?.models.map(\.name) == ["installed-model"])
        #expect(!state.isLoading)
        #expect(state.error == nil)
    }

    @Test
    func disablingDuringDebouncePreventsDiscovery() async throws {
        let state = LocalModelDiscoveryState { _, _, _ in
            Issue.record("A disabled configuration must not contact a model service")
            return AILocalModelCatalog(models: [])
        }
        let pending = try #require(state.refresh(endpoint: endpoint, apiKey: nil, isEnabled: true, delay: .seconds(60)))
        let disabled = state.refresh(endpoint: endpoint, apiKey: nil, isEnabled: false)
        #expect(disabled == nil)
        await disabled?.value
        await pending.value
        #expect(state.catalog == nil)
        #expect(state.error == nil)
        #expect(!state.isLoading)
    }

    @Test(arguments: [false, true])
    func oldRequestsCannotReplaceNewEndpointResults(fails: Bool) async throws {
        let gate = DiscoveryGate()
        let state = LocalModelDiscoveryState { endpoint, key, _ in
            if key == "old-key" { return try await gate.load() }
            #expect(endpoint.kind == .ollama)
            #expect(key == "new-key")
            return AILocalModelCatalog(models: [AIDiscoveredModel(name: "new-model")])
        }
        let old = try #require(state.refresh(endpoint: endpoint, apiKey: "old-key", isEnabled: true, delay: .zero))
        await gate.waitUntilStarted()
        let updated = AIEndpoint(name: "Ollama", baseURL: AIEndpointKind.ollama.defaultBaseURL, kind: .ollama)
        let current = try #require(state.refresh(endpoint: updated, apiKey: "new-key", isEnabled: true, delay: .zero))
        await current.value
        gate.finish(fails: fails)
        await old.value
        #expect(state.catalog?.models.map(\.name) == ["new-model"])
        #expect(state.error == nil)
        #expect(!state.isLoading)
    }

    @Test
    func leavingTheViewCancelsPendingResults() async throws {
        let gate = DiscoveryGate()
        let state = LocalModelDiscoveryState { _, _, _ in try await gate.load() }
        let pending = try #require(state.refresh(endpoint: endpoint, apiKey: nil, isEnabled: true, delay: .zero))
        await gate.waitUntilStarted()
        state.cancel()
        gate.finish(fails: false)
        await pending.value
        #expect(state.catalog == nil)
        #expect(state.error == nil)
        #expect(!state.isLoading)
    }

    @Test
    func failureClearsModelsAndCanRecover() async throws {
        let state = LocalModelDiscoveryState { _, key, _ in
            if key == "invalid" { throw URLError(.userAuthenticationRequired) }
            return AILocalModelCatalog(models: [], serverState: .stopped)
        }
        await state.refresh(endpoint: endpoint, apiKey: nil, isEnabled: true, delay: .zero)?.value
        #expect(state.catalog?.serverState == .stopped)
        await state.refresh(endpoint: endpoint, apiKey: "invalid", isEnabled: true, delay: .zero)?.value
        #expect(state.error != nil)
        #expect(state.catalog == nil)
        #expect(!state.isLoading)
        await state.refresh(endpoint: endpoint, apiKey: "valid", isEnabled: true, delay: .zero)?.value
        #expect(state.error == nil)
        #expect(state.catalog?.models.isEmpty == true)
        #expect(state.catalog?.serverState == .stopped)
    }

    @Test
    func explicitStartUsesTheCurrentEndpointAndCredential() async throws {
        let expected = endpoint
        let state = LocalModelDiscoveryState { endpoint, key, action in
            #expect(endpoint == expected)
            #expect(key == "local-test-key")
            #expect(action == .startServer)
            return AILocalModelCatalog(models: [AIDiscoveredModel(name: "ready-model")])
        }
        await state.refresh(endpoint: expected, apiKey: "local-test-key", isEnabled: true, action: .startServer, delay: .zero)?.value
        #expect(state.catalog?.serverState == .ready)
        #expect(state.error == nil)
    }

    @Test
    func localModelRowExpandsAPIKeyFieldToFillSpaceAroundShortModelNames() async throws {
        _ = NSApplication.shared
        let shortName = "gemma3"
        let mediumName = "qwen/qwen3.5-9b"
        let longName = "huggingface.co/mlx-community/Qwen2.5-Coder-32B-Instruct-8bit-super-long"
        let catalog = AILocalModelCatalog(models: [
            AIDiscoveredModel(name: shortName),
            AIDiscoveredModel(name: mediumName),
            AIDiscoveredModel(name: longName),
        ])

        func measure(selectedModel: String) async throws -> (apiKey: CGRect, modelPicker: CGRect, enableSwitch: CGRect) {
            let directory = FileManager.default.temporaryDirectory.appendingPathComponent("zisla-local-row-layout-\(UUID())")
            defer { try? FileManager.default.removeItem(at: directory) }
            let store = AIAgentStore(
                storageURL: directory.appendingPathComponent("state.json"),
                secretStore: InMemoryLocalSecretStore()
            )
            defer { store.flushPendingChanges() }
            let model = AIAgentLocalModel(
                name: "LM Studio",
                endpoint: AIEndpoint(name: "LM Studio", baseURL: "http://127.0.0.1:1234", kind: .openAICompatible),
                modelName: selectedModel
            )
            store.upsertLocalModel(model)
            let discovery = LocalModelDiscoveryState { _, _, _ in catalog }
            let host = NSHostingView(rootView:
                AIAgentModuleView.makeLocalModelRowForTesting(store: store, model: model, discovery: discovery)
                    .frame(width: 780)
            )
            let window = NSWindow(
                contentRect: CGRect(x: 20_000, y: 200, width: 780, height: 120),
                styleMask: .borderless,
                backing: .buffered,
                defer: false
            )
            window.isReleasedWhenClosed = false
            window.contentView = host
            defer {
                window.contentView = nil
                window.close()
            }
            for _ in 0..<25 {
                host.layoutSubtreeIfNeeded()
                host.displayIfNeeded()
                if discovery.catalog != nil {
                    break
                }
                try await Task.sleep(for: .milliseconds(10))
            }
            for _ in 0..<6 {
                host.layoutSubtreeIfNeeded()
                host.displayIfNeeded()
                await withCheckedContinuation { continuation in DispatchQueue.main.async { continuation.resume() } }
            }
            #expect(discovery.catalog?.models.count == 3)
            #expect(!window.isVisible)

            let views = Self.descendants(in: host)
            let secureFields = views.compactMap { $0 as? NSSecureTextField }
            let apiKeyField = try #require(secureFields.first)
            let switches = views.compactMap { $0 as? NSSwitch }
            let enableSwitch = try #require(switches.first)
            let popUps = views
                .compactMap { $0 as? NSPopUpButton }
                .sorted { $0.convert($0.bounds, to: host).minX < $1.convert($1.bounds, to: host).minX }
            #expect(popUps.count >= 2, "Row must render both the service picker and discovered model picker")
            let modelPopUp = try #require(popUps.last)
            return (
                apiKeyField.convert(apiKeyField.bounds, to: host),
                modelPopUp.convert(modelPopUp.bounds, to: host),
                enableSwitch.convert(enableSwitch.bounds, to: host)
            )
        }

        let shortFrames = try await measure(selectedModel: shortName)
        let mediumFrames = try await measure(selectedModel: mediumName)
        let longFrames = try await measure(selectedModel: longName)

        #expect(shortFrames.enableSwitch.minX > shortFrames.modelPicker.maxX,
                "Enable switch must sit on the trailing side beside the delete button rather than leading the row")
        #expect(shortFrames.enableSwitch.maxX > 700,
                "Enable switch must be positioned immediately to the left of the trailing delete button")

        #expect(shortFrames.apiKey.width > 160,
                "Short model names must let the API Key field expand well beyond its 100pt minimum")
        #expect(mediumFrames.apiKey.width > 120 && mediumFrames.apiKey.width < shortFrames.apiKey.width,
                "API Key width must adapt tightly to the selected model name's width")
        #expect(longFrames.apiKey.width >= 85,
                "Long model names must never crush the API Key field below its 100pt outer minimum (minus 7pt horizontal glass padding)")
        #expect(longFrames.modelPicker.width > shortFrames.modelPicker.width,
                "Longer model names must receive more picker width than short model names")
        #expect(shortFrames.modelPicker.minX - shortFrames.apiKey.maxX <= 26,
                "Short model names must leave no centered whitespace gap between API Key and model picker")
        #expect(mediumFrames.modelPicker.minX - mediumFrames.apiKey.maxX <= 26,
                "Medium-short model names must leave no centered whitespace gap between API Key and model picker")
    }

    @Test
    func stoppedLocalModelPlacesStartServerActionInHeaderInsteadOfRowAndTriggersStart() async throws {
        let releaseAccessibility = EnhancedAccessibilityTestScope.acquire()
        defer { releaseAccessibility() }
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("zisla-local-header-action-\(UUID())")
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = AIAgentStore(
            storageURL: directory.appendingPathComponent("state.json"),
            secretStore: InMemoryLocalSecretStore()
        )
        defer { store.flushPendingChanges() }
        let model = AIAgentLocalModel(
            name: "LM Studio",
            endpoint: AIEndpoint(name: "LM Studio", baseURL: "http://127.0.0.1:1234", kind: .openAICompatible),
            modelName: "qwen/qwen3.5-9b"
        )
        store.upsertLocalModel(model)

        let startedFlag = StartServerRecorder()
        let discovery = LocalModelDiscoveryState { _, _, action in
            switch action {
            case .discover:
                return AILocalModelCatalog(models: [AIDiscoveredModel(name: "qwen/qwen3.5-9b")], serverState: .stopped)
            case .startServer:
                await startedFlag.recordStart()
                return AILocalModelCatalog(models: [AIDiscoveredModel(name: "qwen/qwen3.5-9b")], serverState: .ready)
            }
        }
        let serverActions = LocalModelServerActionsState()
        let rowHost = NSHostingView(rootView:
            AIAgentModuleView.makeLocalModelRowForTesting(
                store: store,
                model: model,
                discovery: discovery,
                serverActions: serverActions
            )
            .frame(width: 780)
        )
        let headerHost = NSHostingView(rootView:
            AILocalModelServerHeaderActions(state: serverActions)
                .frame(width: 300, height: 32)
        )
        let window = NSWindow(
            contentRect: CGRect(x: 20_000, y: 200, width: 780, height: 180),
            styleMask: .borderless,
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        let container = NSStackView(views: [headerHost, rowHost])
        container.orientation = .vertical
        window.contentView = container
        defer {
            window.contentView = nil
            window.close()
        }

        for _ in 0..<30 {
            container.layoutSubtreeIfNeeded()
            container.displayIfNeeded()
            if !serverActions.actions.isEmpty { break }
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(serverActions.actions.map(\.kind) == [.lmStudio])
        #expect(serverActions.actions.first?.isDisabled == false)

        let startButtonTitle = AppLocalization.text("启动 LM Studio 服务")
        let rowLabels = Self.accessibilityLabels(in: rowHost)
        #expect(!rowLabels.contains(startButtonTitle),
                "Start server button must be moved out of the individual local model row")

        headerHost.layoutSubtreeIfNeeded()
        headerHost.displayIfNeeded()
        let headerElements = Self.accessibilityElements(in: headerHost)
        let startElement = try #require(headerElements.first { Self.accessibilityText(of: $0).contains(startButtonTitle) })
        let pressed = (startElement as? NSAccessibilityButton)?.accessibilityPerformPress()
            ?? (startElement.responds(to: NSSelectorFromString("accessibilityPerformPress"))
                ? (startElement.perform(NSSelectorFromString("accessibilityPerformPress")) != nil)
                : false)
        if !pressed {
            serverActions.perform(for: .lmStudio)
        }

        for _ in 0..<30 {
            container.layoutSubtreeIfNeeded()
            container.displayIfNeeded()
            if discovery.catalog?.serverState == .ready && serverActions.actions.isEmpty { break }
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(await startedFlag.startCount == 1)
        #expect(discovery.catalog?.serverState == .ready)
        #expect(serverActions.actions.isEmpty, "Header start button must disappear once the server is ready")

        // Deduplicates multiple stopped LM Studio rows into one header button and removes cleanly.
        let id1 = UUID()
        let id2 = UUID()
        serverActions.update(for: id1, action: LocalModelServerAction(modelID: id1, kind: .lmStudio, isDisabled: true)) {}
        serverActions.update(for: id2, action: LocalModelServerAction(modelID: id2, kind: .lmStudio, isDisabled: false)) {}
        #expect(serverActions.actions.count == 1)
        #expect(serverActions.actions[0].isDisabled == false)
        serverActions.remove(modelID: id2)
        #expect(serverActions.actions.count == 1)
        #expect(serverActions.actions[0].isDisabled == true)
        serverActions.remove(modelID: id1)
        #expect(serverActions.actions.isEmpty)
        #expect(!window.isVisible)
    }

    private static func descendants(in root: NSView) -> [NSView] {
        var result = [root]
        var index = 0
        while index < result.count {
            result.append(contentsOf: result[index].subviews)
            index += 1
        }
        return result
    }

    private static func accessibilityElements(in root: NSObject) -> [NSObject] {
        var result: [NSObject] = []
        func visit(_ object: NSObject) {
            result.append(object)
            if object.responds(to: NSSelectorFromString("accessibilityChildren")) {
                for child in object.value(forKey: "accessibilityChildren") as? [NSObject] ?? [] {
                    visit(child)
                }
            }
        }
        visit(root)
        return result
    }

    private static func accessibilityText(of object: NSObject) -> Set<String> {
        var values = Set<String>()
        for key in ["accessibilityTitle", "accessibilityLabel", "accessibilityValue"] {
            if object.responds(to: NSSelectorFromString(key)),
               let text = object.value(forKey: key) as? String,
               !text.isEmpty {
                values.insert(text)
            }
        }
        return values
    }

    private static func accessibilityLabels(in root: NSObject) -> Set<String> {
        accessibilityElements(in: root).reduce(into: Set<String>()) { result, element in
            result.formUnion(accessibilityText(of: element))
        }
    }

    private var endpoint: AIEndpoint {
        AIEndpoint(name: "LM Studio", baseURL: AIEndpointKind.openAICompatible.defaultBaseURL)
    }
}

@MainActor
private final class DiscoveryGate {
    private var continuation: CheckedContinuation<AILocalModelCatalog, Error>?
    private var started: CheckedContinuation<Void, Never>?

    func load() async throws -> AILocalModelCatalog {
        try await withCheckedThrowingContinuation { continuation in
            self.continuation = continuation
            started?.resume()
            started = nil
        }
    }

    func waitUntilStarted() async {
        if continuation != nil { return }
        await withCheckedContinuation { started = $0 }
    }

    func finish(fails: Bool) {
        if fails {
            continuation?.resume(throwing: URLError(.cannotConnectToHost))
        } else {
            continuation?.resume(returning: AILocalModelCatalog(models: [AIDiscoveredModel(name: "old-model")]))
        }
        continuation = nil
    }
}

private actor StartServerRecorder {
    private(set) var startCount = 0

    func recordStart() {
        startCount += 1
    }
}

private struct InMemoryLocalSecretStore: AIAgentSecretStoring {
    func secret(for reference: String) throws -> String? { nil }
    func setSecret(_ secret: String, for reference: String) throws {}
    func removeSecret(for reference: String) throws {}
}
