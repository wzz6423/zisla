import AppKit
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
import ZislaCore
@testable import ZislaKit
@testable import Zisla

@MainActor
struct OrbitTests {
    @Test
    func presetsUseLocalMarkdownOrExplicitHTTPSAndSeparateTheSources() async throws {
        let presets = try OrbitPreset.bundled()
        let official = presets.filter(\.official)
        let community = presets.filter { !$0.official }
        #expect(official.count >= 3 && community.count >= 2)
        for preset in official {
            #expect(preset.url.isFileURL)
            let text = try await preset.instructions()
            #expect(!text.isEmpty)
        }
        for preset in community {
            #expect(preset.url.scheme == "https")
        }
        let root = URL(fileURLWithPath: "/tmp/bots")
        for path in ["../secret.md", "/etc/hosts", "file:///etc/hosts", "http://example.org/a.md",
                     "https://u:p@example.org/a.md", "bad.js", "https://example.org/t.exe"] {
            #expect(throws: OrbitPreset.Invalid.self) {
                try OrbitPreset.resolve(path, under: root)
            }
        }
        #expect(try OrbitPreset.resolve("roles/math.md", under: root).lastPathComponent == "math.md")
        #expect(throws: OrbitPreset.Invalid.self) { try OrbitPreset.markdown(Data(repeating: 65, count: 65537)) }
        #expect(throws: OrbitPreset.Invalid.self) { try OrbitPreset.markdown(Data("  ".utf8)) }

        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("orbit-symlink-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let botsDir = dir.appendingPathComponent("bots", isDirectory: true)
        try FileManager.default.createDirectory(at: botsDir, withIntermediateDirectories: true)
        let outside = dir.appendingPathComponent("outside.md")
        try Data("# Secret".utf8).write(to: outside)
        let link = botsDir.appendingPathComponent("escape.md")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: outside)
        #expect(throws: OrbitPreset.Invalid.self) {
            try OrbitPreset.resolve("escape.md", under: botsDir)
        }
    }

    @Test
    func remotePresetRejectsRedirectsErrorsAndOversizedResponses() async throws {
        let oversizedLength = URL(string: "https://orbit-test.invalid/header-big.md")!
        let oversizedStream = URL(string: "https://orbit-test.invalid/stream-big.md")!
        let redirected = URL(string: "https://orbit-test.invalid/redirect.md")!
        let notFound = URL(string: "https://orbit-test.invalid/missing.md")!
        let valid = URL(string: "https://orbit-test.invalid/valid.md")!

        final class StubProtocol: URLProtocol, @unchecked Sendable {
            override class func canInit(with request: URLRequest) -> Bool {
                request.url?.host == "orbit-test.invalid"
            }

            override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

            override func startLoading() {
                guard let url = request.url else { return }
                let status: Int
                var headers: [String: String] = [:]
                var body = Data()
                switch url.lastPathComponent {
                case "header-big.md":
                    status = 200
                    headers["Content-Length"] = "65537"
                    body = Data("ok".utf8)
                case "stream-big.md":
                    status = 200
                    body = Data(repeating: 65, count: 65537)
                case "redirect.md":
                    status = 302
                    headers["Location"] = "https://orbit-test.invalid/valid.md"
                case "missing.md":
                    status = 404
                default:
                    status = 200
                    body = Data("  # Remote Helper\nUse short replies.  ".utf8)
                }
                let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: "HTTP/1.1", headerFields: headers)!
                client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
                if !body.isEmpty { client?.urlProtocol(self, didLoad: body) }
                client?.urlProtocolDidFinishLoading(self)
            }

            override func stopLoading() {}
        }

        func config() -> URLSessionConfiguration {
            let configuration = URLSessionConfiguration.ephemeral
            configuration.protocolClasses = [StubProtocol.self]
            return configuration
        }

        for url in [oversizedLength, oversizedStream, redirected, notFound] {
            let preset = OrbitPreset(name: "Test", avatar: .drop, url: url, official: false)
            await #expect(throws: OrbitPreset.Invalid.self) {
                try await preset.instructions(configuration: config())
            }
        }
        let ok = OrbitPreset(name: "Valid", avatar: .drop, url: valid, official: false)
        #expect(try await ok.instructions(configuration: config()) == "# Remote Helper\nUse short replies.")
    }

    @Test
    func attachmentsValidateTextContentAndBounds() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("orbit-attach-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

        let good = dir.appendingPathComponent("note.md")
        try Data("Meeting notes".utf8).write(to: good)
        let read = try await OrbitAttachment.read(good)
        #expect(read.name == "note.md" && read.text == "Meeting notes" && read.jpeg == nil)

        let empty = dir.appendingPathComponent("empty.txt")
        try Data().write(to: empty)
        await #expect(throws: OrbitPreset.Invalid.self) { try await OrbitAttachment.read(empty) }

        let oversized = dir.appendingPathComponent("big.txt")
        try Data(repeating: 65, count: 65537).write(to: oversized)
        await #expect(throws: OrbitPreset.Invalid.self) { try await OrbitAttachment.read(oversized) }

        let binary = dir.appendingPathComponent("nul.txt")
        try Data([65, 0, 66]).write(to: binary)
        await #expect(throws: OrbitPreset.Invalid.self) { try await OrbitAttachment.read(binary) }
    }

    @Test
    func pastedTIFFAndPNGImagesDecodeWithoutTemporaryFiles() throws {
        let context = try #require(CGContext(
            data: nil, width: 2, height: 2, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        context.setFillColor(NSColor.systemBlue.cgColor)
        context.fill(CGRect(x: 0, y: 0, width: 2, height: 2))
        let image = try #require(context.makeImage())

        func encoded(_ type: UTType) throws -> Data {
            let data = NSMutableData()
            let destination = try #require(CGImageDestinationCreateWithData(data, type.identifier as CFString, 1, nil))
            CGImageDestinationAddImage(destination, image, nil)
            #expect(CGImageDestinationFinalize(destination))
            return data as Data
        }

        for type in [UTType.tiff, .png, .jpeg] {
            let attachment = try OrbitAttachment.readImage(
                encoded(type), name: "Pasted.\(type.preferredFilenameExtension ?? "image")",
                contentTypeIdentifier: type.identifier
            )
            #expect(attachment.text == nil)
            let jpeg = try #require(attachment.jpeg)
            let source = try #require(CGImageSourceCreateWithData(jpeg as CFData, nil))
            #expect(CGImageSourceGetType(source) as String? == UTType.jpeg.identifier)
            #expect(CGImageSourceCreateImageAtIndex(source, 0, nil)?.width == 2)
        }
    }

    @Test
    func pastedImageRejectsInvalidOrOversizedData() {
        #expect(throws: OrbitPreset.Invalid.self) {
            try OrbitAttachment.readImage(Data([0, 1, 2]), name: "bad.tiff", contentTypeIdentifier: UTType.tiff.identifier)
        }
        #expect(throws: OrbitPreset.Invalid.self) {
            try OrbitAttachment.readImage(
                Data(repeating: 0, count: 8 * 1024 * 1024 + 1),
                name: "large.png", contentTypeIdentifier: UTType.png.identifier
            )
        }
        #expect(throws: OrbitPreset.Invalid.self) {
            try OrbitAttachment.readImage(Data([1]), name: "note.txt", contentTypeIdentifier: UTType.plainText.identifier)
        }
    }

    @Test
    func islandProfilesAreScopedAndReopenWithTheirInstructions() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let defaults = try #require(UserDefaults(suiteName: dir.lastPathComponent))
        defer { defaults.removePersistentDomain(forName: dir.lastPathComponent) }
        let url = dir.appendingPathComponent("sessions.json")
        let orbit = AgentChatPlugin(defaults: defaults, storageURL: url, isOrbit: true)
        orbit.options.enabled = true
        let luma = AgentChatPlugin(defaults: defaults)
        #expect(!luma.options.enabled && luma.identifier != orbit.identifier)
        #expect(!IslandModule.enabledOrder(.default, enabledPlugins: [.agentChat]).contains(.orbit))
        #expect(IslandModule.enabledOrder(.default, enabledPlugins: [.orbit]).last == .orbit)
        #expect(IslandModule.orbit.allowsIslandKeyboardFocus)
        #expect(AIMascotIdentity(provider: .harness, taskID: orbit.identifier).displayName == "Orbit")
        let original = orbit.selected
        original.model = AgentChatModel(reference: .local(UUID()), name: "test", endpoint: "http://localhost",
                                        accountID: nil, protocolKind: .openAICompatible)
        orbit.configure(original, name: "Scout", bot: OrbitBot(avatar: .star, instructions: "check sources"))
        orbit.newChat(model: original.model)
        #expect(orbit.selected.bot == nil)
        #expect(orbit.recipient(for: "@Scout hello") === original)
        #expect(orbit.recipient(for: "@Scouttoo hello") == nil)
        orbit.flushPendingChanges()
        let restarted = AgentChatPlugin(defaults: defaults, storageURL: url, isOrbit: true)
        let restored = try #require(restarted.recipient(for: "@Scout hello"))
        #expect(restored.bot?.avatar == .star)
        restored.draft = "hello"
        restored.send(locale: .current, complete: { _, prompt, messages, tools in
            #expect(prompt.contains("check sources"))
            #expect(messages.last?.content == "hello" && tools != nil)
            return AIChatResponse(content: "hello back")
        }, createNote: { _ in false })
        await restored.run?.value
        #expect(restored.turns.last?.answer == "hello back")
        restarted.archive(restored)
        #expect(restarted.recipient(for: "@Scout hello") == nil)
    }

    @Test
    func scheduledWorkSkipsBusyArchivedAndDisabledAssistantsAndNeverBursts() throws {
        let id = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: id))
        defer { defaults.removePersistentDomain(forName: id) }
        let orbit = AgentChatPlugin(defaults: defaults, isOrbit: true)
        let now = Date().addingTimeInterval(3600)
        let chat = orbit.selected
        var sent: [String] = []
        orbit.onRoutine = { _, input in sent.append(input) }
        let routine = OrbitBot.Routine(input: "summary", next: now, daily: true)
        orbit.configure(chat, name: "Writer", bot: OrbitBot(routine: routine))
        orbit.runDue(at: now)
        #expect(sent.isEmpty)
        orbit.options.enabled = true
        chat.draft = "unsent"
        orbit.runDue(at: now)
        #expect(sent.isEmpty && chat.draft == "unsent")
        chat.draft = ""
        let later = now.addingTimeInterval(4 * 86400)
        orbit.runDue(at: later)
        orbit.runDue(at: later)
        #expect(sent == ["summary"])
        #expect(try #require(chat.bot?.routine?.next) > later)
        orbit.archive(chat)
        orbit.runDue(at: later.addingTimeInterval(2 * 86400))
        #expect(sent.count == 1)
        orbit.unarchive(chat)
        orbit.configure(chat, name: "Writer", bot: OrbitBot(routine: .init(input: "once", next: now, daily: false)))
        orbit.runDue(at: later)
        #expect(sent == ["summary", "once"] && chat.bot?.routine == nil)
        orbit.stopAll()
    }

    @Test
    func foldersArchivePersistenceAndGliderHandoffWorkAcrossAllPermissionModes() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("orbit-full-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let storage = dir.appendingPathComponent("sessions.json")
        let orbit = AgentChatPlugin(defaults: defaults, storageURL: storage, isOrbit: true)
        orbit.options.enabled = true

        let chat = orbit.selected
        let folder = dir.appendingPathComponent("workspace", isDirectory: true)
        chat.model = AgentChatModel(
            reference: .local(UUID()),
            name: "qwen",
            endpoint: "http://127.0.0.1:1234/v1",
            accountID: nil,
            protocolKind: .openAICompatible,
            contextWindow: 16_384
        )
        orbit.configure(chat, name: "Pilot", bot: OrbitBot(avatar: .drop, instructions: "be concise"))
        orbit.move(chat, to: folder)
        #expect(orbit.projects == [folder.standardizedFileURL])
        chat.effort = .medium
        chat.contextLimit = 8_192
        chat.permissionMode = .fullAccess
        orbit.flushPendingChanges()

        let reloaded = AgentChatPlugin(defaults: defaults, storageURL: storage, isOrbit: true)
        let restored = try #require(reloaded.recipient(for: "@Pilot go"))
        #expect(restored.project == folder.standardizedFileURL)
        #expect(restored.effort == .medium)
        #expect(restored.contextLimit == 8_192)
        #expect(restored.permissionMode == .fullAccess)
        #expect(restored.effectiveContextLimit == 8_192)

        var receivedAutoApprove: Bool?
        restored.draft = "open QQ Music"
        restored.send(
            locale: AppLanguage.english.locale,
            allowsMacControl: true,
            complete: { _, instructions, _, tools in
                #expect(instructions.contains("operate_mac"))
                #expect(tools?.allowsMacControl == true)
                if tools?.rounds.isEmpty == true {
                    let call = try AIChatTools.Call(id: "g1", name: AIChatTools.Name.operateMac.rawValue, arguments: ["input": "open QQ Music"])
                    return AIChatResponse(content: "", toolCalls: [call])
                }
                return AIChatResponse(content: "Done")
            },
            createNote: { _ in false },
            operateMac: { _, auto in
                receivedAutoApprove = auto
                return (true, "Opened QQ Music")
            }
        )
        await restored.run?.value
        #expect(receivedAutoApprove == true)
        #expect(restored.turns.last?.answer == "Done")
        #expect(restored.turns.last?.results.first?.name == .operateMac)

        reloaded.removeProject(folder.standardizedFileURL)
        #expect(reloaded.projects.isEmpty && restored.project == nil)
        reloaded.archive(restored)
        #expect(reloaded.archived.count == 1)
        reloaded.unarchive(restored)
        #expect(reloaded.archived.isEmpty && reloaded.selected === restored)
        reloaded.remove(restored)
        #expect(reloaded.sessions.count == 1 && reloaded.selected !== restored)
    }
}
