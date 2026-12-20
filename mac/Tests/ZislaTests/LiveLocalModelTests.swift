import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
import ZislaCore
@testable import ZislaKit
@testable import Zisla

@MainActor
@Suite(.serialized)
struct LiveLocalModelTests {
    private static let enabled = ProcessInfo.processInfo.environment["ZISLA_LIVE_LOCAL_MODEL_TEST"] == "1"
    private static let baseURL = "http://127.0.0.1:1234"
    private static let modelName = "qwen/qwen3.5-9b"

    @Test
    func liveLMStudioDiscoveryDetectChatStreamToolsAndGliderStep() async throws {
        guard Self.enabled else { return }

        let discovery = AIModelDiscoveryService()
        let endpoint = AIEndpoint(name: "LM Studio", baseURL: Self.baseURL, kind: .openAICompatible)
        let catalog = try await discovery.localCatalog(for: endpoint)
        let discovered = try #require(catalog.models.first { $0.name == Self.modelName })
        #expect((discovered.contextWindow ?? 0) >= 8_192)

        let detector = AIAgentProtocolDetector()
        let detections = await detector.detectProtocols(
            baseURL: Self.baseURL,
            apiKey: "",
            probeModel: Self.modelName,
            candidateModels: [Self.modelName]
        )
        let compatible = try #require(detections.first { $0.protocolKind == .openAICompatible })
        let responses = try #require(detections.first { $0.protocolKind == .openAIResponses })
        #expect(compatible.supported, "Expected OpenAI-compatible probe to succeed: \(compatible.detail ?? "")")
        #expect(responses.supported, "Expected OpenAI Responses probe to succeed: \(responses.detail ?? "")")

        let client = AIChatClient()
        for kind in [AgentChannelProtocol.openAICompatible, .openAIResponses] {
            let reply = try await client.complete(
                endpoint: endpoint,
                protocolKind: kind,
                model: Self.modelName,
                systemPrompt: "Reply with exactly OK.",
                messages: [.init(role: .user, content: "ping")],
                localInference: true,
                localThinkingEnabled: false
            )
            #expect(!reply.content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

            final class ChunkBox: @unchecked Sendable {
                private let lock = NSLock()
                var items: [String] = []
                func append(_ value: String) { lock.withLock { items.append(value) } }
                func count() -> Int { lock.withLock { items.count } }
            }
            let box = ChunkBox()
            let streamed = try await client.stream(
                endpoint: endpoint,
                protocolKind: kind,
                model: Self.modelName,
                systemPrompt: "Reply with exactly OK.",
                messages: [.init(role: .user, content: "ping")],
                localInference: true,
                localThinkingEnabled: false
            ) { delta in box.append(delta) }
            #expect(box.count() > 0)
            #expect(!streamed.content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

            let toolReply = try await client.complete(
                endpoint: endpoint,
                protocolKind: kind,
                model: Self.modelName,
                systemPrompt: "You must call the current_time tool with input Asia/Tokyo.",
                messages: [.init(role: .user, content: "What time is it in Tokyo?")],
                localInference: true,
                localThinkingEnabled: false,
                tools: AIChatTools(allowsMacControl: true)
            )
            #expect(toolReply.toolCalls.contains { $0.name == .currentTime }, "Expected \(kind.rawValue) tool call, got: \(toolReply)")
        }

        // Verify multi-turn AgentChatSession tool loop against live model with mocked operateMac.
        let chatModel = AgentChatModel(
            reference: .local(UUID()),
            name: Self.modelName,
            endpoint: Self.baseURL,
            accountID: nil,
            protocolKind: .openAICompatible,
            contextWindow: discovered.contextWindow
        )
        let session = AgentChatSession(model: chatModel)
        session.permissionMode = .autoApprove
        session.thinkingDisabled = true
        session.draft = "Call current_time for Asia/Tokyo and tell me the result briefly."
        session.send(
            locale: AppLanguage.english.locale,
            allowsMacControl: true,
            complete: { _, instructions, messages, tools in
                try await client.complete(
                    endpoint: endpoint,
                    protocolKind: .openAICompatible,
                    model: Self.modelName,
                    systemPrompt: instructions,
                    messages: messages,
                    localInference: true,
                    localThinkingEnabled: false,
                    tools: tools
                )
            },
            createNote: { _ in false },
            operateMac: { instruction, _ in (true, "mocked: \(instruction)") }
        )
        await session.run?.value
        #expect(session.turns.last?.failure == nil)
        #expect(session.turns.last?.answer?.isEmpty == false)

        // Verify Glider step JSON format output with a real encoded 64x64 JPEG.
        let width = 64
        let height = 64
        let colorSpace = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        let context = try #require(CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: colorSpace, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        context.setFillColor(red: 1, green: 1, blue: 1, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        let cgImage = try #require(context.makeImage())
        let jpegData = NSMutableData()
        let destination = try #require(CGImageDestinationCreateWithData(jpegData, UTType.jpeg.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, cgImage, nil)
        try #require(CGImageDestinationFinalize(destination))
        let stepReply = try await client.complete(
            endpoint: endpoint,
            protocolKind: .openAICompatible,
            model: Self.modelName,
            systemPrompt: GlideStep.prompt,
            messages: [.init(role: .user, content: "Nothing needs to be clicked. Finish immediately with done.", jpeg: jpegData as Data)],
            localInference: true,
            localThinkingEnabled: false
        )
        let firstLine = stepReply.content.split(whereSeparator: \.isNewline).first.map(String.init) ?? stepReply.content
        let parsed = try GlideStep.parse(firstLine)
        #expect(!parsed.message.isEmpty)

        // Verify live local model invokes operate_mac tool cleanly when asked to operate macOS.
        let macSession = AgentChatSession(model: chatModel)
        macSession.permissionMode = .autoApprove
        macSession.thinkingDisabled = true
        var invokedMacInstruction: String?
        macSession.draft = "Please call operate_mac to open Notes right now, then briefly confirm."
        macSession.send(
            locale: AppLanguage.english.locale,
            allowsMacControl: true,
            complete: { _, instructions, messages, tools in
                try await client.complete(
                    endpoint: endpoint,
                    protocolKind: .openAICompatible,
                    model: Self.modelName,
                    systemPrompt: instructions,
                    messages: messages,
                    localInference: true,
                    localThinkingEnabled: false,
                    tools: tools
                )
            },
            createNote: { _ in false },
            operateMac: { instruction, autoApprove in
                invokedMacInstruction = instruction
                #expect(!autoApprove)
                return (true, "Opened Notes")
            }
        )
        await macSession.run?.value
        #expect(macSession.turns.last?.failure == nil)
        #expect(invokedMacInstruction != nil, "Expected live model to invoke operate_mac")
        #expect(macSession.turns.last?.answer?.isEmpty == false)

        // Verify Glider step JSON output with an injected custom app skill.
        let skill = GlideSkill(name: "Notes Tips", appMatchers: ["Notes"], instructions: "When nothing needs clicking, finish immediately with done.")
        let skilledPrompt = GlideRuntime.systemPrompt(
            instructions: "Respond tersely.",
            skills: [skill],
            frontAppName: "Notes",
            frontBundleID: "com.apple.Notes",
            userInstruction: "Finish immediately."
        )
        let skilledReply = try await client.complete(
            endpoint: endpoint,
            protocolKind: .openAICompatible,
            model: Self.modelName,
            systemPrompt: skilledPrompt,
            messages: [.init(role: .user, content: "Nothing needs to be clicked. Finish immediately with done.", jpeg: jpegData as Data)],
            localInference: true,
            localThinkingEnabled: false
        )
        let skilledLine = skilledReply.content.split(whereSeparator: \.isNewline).first.map(String.init) ?? skilledReply.content
        let skilledStep = try GlideStep.parse(skilledLine)
        #expect(!skilledStep.message.isEmpty)

        // Verify Luma automation trigger executes end-to-end against live local model.
        let suite = "LiveAuto-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let luma = AgentChatPlugin(defaults: defaults)
        luma.options.enabled = true
        luma.onAutomation = { automation, chat in
            chat.model = chatModel
            chat.permissionMode = automation.permissionMode
            chat.thinkingDisabled = true
            chat.draft = automation.prompt
            chat.send(
                locale: AppLanguage.english.locale,
                complete: { _, instructions, messages, tools in
                    try await client.complete(
                        endpoint: endpoint,
                        protocolKind: .openAICompatible,
                        model: Self.modelName,
                        systemPrompt: instructions,
                        messages: messages,
                        localInference: true,
                        localThinkingEnabled: false,
                        tools: tools
                    )
                },
                createNote: { _ in false }
            )
        }
        let automation = AgentChatAutomation(
            name: "Live Ping",
            prompt: "Reply with exactly OK.",
            schedule: .intervalMinutes(60),
            permissionMode: .autoApprove
        )
        luma.upsertAutomation(automation)
        let autoChat = try #require(luma.triggerAutomationNow(id: automation.id, defaultModel: chatModel))
        await autoChat.run?.value
        #expect(autoChat.turns.last?.failure == nil)
        #expect(autoChat.turns.last?.answer?.isEmpty == false)
    }
}
