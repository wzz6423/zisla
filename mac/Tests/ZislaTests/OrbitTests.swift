import AppKit
import Foundation
import ImageIO
import SQLite3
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
        let url = dir.appendingPathComponent("bots.sqlite")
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
        #expect(orbit.configure(original, name: "Scout", bot: OrbitBot(avatar: .star, instructions: "check sources", memory: "Use short replies")))
        orbit.newChat(model: original.model)
        #expect(orbit.selected === original)
        #expect(orbit.sessions.count == 1)
        #expect(orbit.recipient(for: "@Scout hello") === original)
        #expect(orbit.recipient(for: "@Scouttoo hello") == nil)
        orbit.flushPendingChanges()
        let restarted = AgentChatPlugin(defaults: defaults, storageURL: url, isOrbit: true)
        let restored = try #require(restarted.recipient(for: "@Scout hello"))
        #expect(restored.bot?.avatar == .star)
        #expect(restored.bot?.memory == "Use short replies")
        restored.draft = "hello"
        restored.send(locale: .current, complete: { _, prompt, messages, tools in
            #expect(prompt.contains("check sources"))
            #expect(prompt.contains("Long-term memory:\nUse short replies"))
            #expect(messages.last?.content == "hello" && tools != nil)
            return AIChatResponse(content: "hello back")
        }, createNote: { _ in false })
        await restored.run?.value
        #expect(restored.turns.last?.answer == "hello back")
        // Orbit has no archive; archive/unarchive are no-ops and bots stay active until deleted.
        restarted.archive(restored)
        #expect(restarted.archived.isEmpty)
        #expect(restarted.recipient(for: "@Scout hello") === restored)
        restarted.remove(restored)
        #expect(restarted.recipient(for: "@Scout hello") == nil)
    }

    @Test
    func scheduledWorkSkipsBusyAndDisabledAssistantsAndNeverBursts() throws {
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
        #expect(orbit.archived.isEmpty && orbit.sessions.contains { $0 === chat })
        orbit.configure(chat, name: "Writer", bot: OrbitBot(routine: .init(input: "once", next: now, daily: false)))
        orbit.runDue(at: later)
        #expect(sent == ["summary", "once"] && chat.bot?.routine == nil)
        orbit.stopAll()
    }

    @Test
    func botsIgnoreProjectFoldersAndRetainModelPermissionsAndToolHistory() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("orbit-full-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let storage = dir.appendingPathComponent("bots.sqlite")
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
        #expect(orbit.configure(chat, name: "Pilot", bot: OrbitBot(avatar: .drop, instructions: "be concise")))
        orbit.move(chat, to: folder)
        #expect(orbit.projects.isEmpty)
        #expect(chat.project == nil)
        chat.effort = .medium
        chat.contextLimit = 8_192
        chat.permissionMode = .fullAccess
        orbit.flushPendingChanges()

        let reloaded = AgentChatPlugin(defaults: defaults, storageURL: storage, isOrbit: true)
        let restored = try #require(reloaded.recipient(for: "@Pilot go"))
        #expect(restored.project == nil)
        let savedModel = try #require(chat.model)
        #expect(restored.model?.matches(savedModel) == true)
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

        reloaded.fork(restored, through: try #require(restored.turns.first?.id))
        #expect(reloaded.sessions.count == 1 && reloaded.selected === restored)
        reloaded.flushPendingChanges()
        let saved = AgentChatPlugin(defaults: defaults, storageURL: storage, isOrbit: true)
        #expect(saved.selected.turns.last?.results.first?.output == "Opened QQ Music")
        reloaded.removeProject(folder.standardizedFileURL)
        #expect(reloaded.projects.isEmpty && restored.project == nil)
        reloaded.archive(restored)
        #expect(reloaded.archived.isEmpty && reloaded.sessions.contains { $0 === restored })
        reloaded.unarchive(restored)
        #expect(reloaded.archived.isEmpty && reloaded.selected === restored)
        reloaded.remove(restored)
        #expect(reloaded.sessions.isEmpty && reloaded.selected !== restored)
    }

    @Test
    func customAvatarAcceptsImagesAndAnimatedGIFsAndRejectsInvalidFiles() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("orbit-avatar-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

        func makeImage(color: NSColor) throws -> CGImage {
            let context = try #require(CGContext(
                data: nil, width: 2, height: 2, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ))
            context.setFillColor(color.cgColor)
            context.fill(CGRect(x: 0, y: 0, width: 2, height: 2))
            return try #require(context.makeImage())
        }

        let pngOutput = NSMutableData()
        let pngDest = try #require(CGImageDestinationCreateWithData(pngOutput, UTType.png.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(pngDest, try makeImage(color: .systemPink), nil)
        #expect(CGImageDestinationFinalize(pngDest))
        let pngFile = directory.appendingPathComponent("avatar.png")
        try (pngOutput as Data).write(to: pngFile)
        #expect(try OrbitBot.readAvatar(pngFile) == pngOutput as Data)

        let gifOutput = NSMutableData()
        let gifDest = try #require(CGImageDestinationCreateWithData(gifOutput, UTType.gif.identifier as CFString, 2, nil))
        let frameProps = [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: 0.1]] as CFDictionary
        CGImageDestinationAddImage(gifDest, try makeImage(color: .systemBlue), frameProps)
        CGImageDestinationAddImage(gifDest, try makeImage(color: .systemGreen), frameProps)
        #expect(CGImageDestinationFinalize(gifDest))
        let gifFile = directory.appendingPathComponent("avatar.gif")
        try (gifOutput as Data).write(to: gifFile)
        let loadedGIF = try OrbitBot.readAvatar(gifFile)
        #expect(loadedGIF == gifOutput as Data)
        let gifSource = try #require(CGImageSourceCreateWithData(loadedGIF as CFData, nil))
        #expect(CGImageSourceGetCount(gifSource) == 2)

        let invalid = directory.appendingPathComponent("invalid.png")
        try Data([1, 2, 3]).write(to: invalid)
        #expect(throws: OrbitPreset.Invalid.self) { try OrbitBot.readAvatar(invalid) }

        let empty = directory.appendingPathComponent("empty.gif")
        try Data().write(to: empty)
        #expect(throws: OrbitPreset.Invalid.self) { try OrbitBot.readAvatar(empty) }

        let link = directory.appendingPathComponent("link.png")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: pngFile)
        #expect(throws: OrbitPreset.Invalid.self) { try OrbitBot.readAvatar(link) }
    }

    @Test
    func orbitCreatesOnlySavedBotsAndRejectsDuplicateNamesAndPersistsAvatarAndMemory() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("orbit-bot-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let defaults = try #require(UserDefaults(suiteName: directory.lastPathComponent))
        defer { defaults.removePersistentDomain(forName: directory.lastPathComponent) }
        let dbURL = directory.appendingPathComponent("bots.sqlite")
        let plugin = AgentChatPlugin(defaults: defaults, storageURL: dbURL, isOrbit: true)
        let defaultBot = plugin.selected
        #expect(plugin.sessions.count == 1)
        #expect(defaultBot.name == IslandModuleOrder.orbit.title)
        #expect(defaultBot.bot == OrbitBot())

        plugin.newBot(model: nil)
        let draft = plugin.selected
        #expect(plugin.pendingBotID == draft.id)
        #expect(plugin.sessions.count == 1)
        plugin.cancelNewBot(draft)
        #expect(plugin.pendingBotID == nil && plugin.sessions.count == 1 && plugin.selected === defaultBot)

        plugin.newBot(model: nil)
        let nextDraft = plugin.selected
        #expect(!plugin.configure(nextDraft, name: " ", bot: OrbitBot()))
        #expect(!plugin.configure(nextDraft, name: "orbit", bot: OrbitBot()))
        #expect(!plugin.configure(nextDraft, name: "Line1\nLine2", bot: OrbitBot()))
        #expect(!plugin.configure(nextDraft, name: "Huge", bot: OrbitBot(memory: String(repeating: "a", count: 65_537))))

        let avatarURL = directory.appendingPathComponent("avatar.gif")
        let context = try #require(CGContext(
            data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        let image = try #require(context.makeImage())
        let dest = try #require(CGImageDestinationCreateWithURL(avatarURL as CFURL, UTType.gif.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(dest, image, nil)
        #expect(CGImageDestinationFinalize(dest))
        let avatarData = try OrbitBot.readAvatar(avatarURL)

        #expect(plugin.configure(nextDraft, name: "Nova", bot: OrbitBot(memory: "Remember this", avatarData: avatarData)))
        #expect(plugin.pendingBotID == nil)
        let duplicate = AgentChatSession()
        #expect(!plugin.configure(duplicate, name: "nova", bot: OrbitBot()))
        plugin.flushPendingChanges()

        let reopened = AgentChatPlugin(defaults: defaults, storageURL: dbURL, isOrbit: true)
        #expect(reopened.sessions.count == 2)
        #expect(reopened.selected.name == "Nova")
        #expect(reopened.selected.bot?.memory == "Remember this")
        #expect(reopened.selected.bot?.avatarData == avatarData)
        #expect(reopened.sessions.contains { $0.name == IslandModuleOrder.orbit.title })
    }

    @Test
    func orbitBotUpdatesPersistentMemoryViaToolWhileLumaRejectsMemoryTool() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("orbit-mem-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let defaults = try #require(UserDefaults(suiteName: dir.lastPathComponent))
        defer { defaults.removePersistentDomain(forName: dir.lastPathComponent) }
        let dbURL = dir.appendingPathComponent("bots.sqlite")
        let orbit = AgentChatPlugin(defaults: defaults, storageURL: dbURL, isOrbit: true)
        let model = AgentChatModel(reference: .local(UUID()), name: "local", endpoint: "http://127.0.0.1:11434/v1",
                                   accountID: nil, protocolKind: .openAICompatible)
        let botSession = orbit.selected
        botSession.model = model
        #expect(orbit.configure(botSession, name: "Buddy", bot: OrbitBot(instructions: "Be helpful")))

        botSession.draft = "Remember that I prefer concise replies."
        botSession.send(locale: AppLanguage.english.locale, complete: { _, _, _, tools in
            #expect(tools?.allowsMemory == true)
            #expect(tools?.enabledNames.contains(.updateMemory) == true)
            if tools?.rounds.isEmpty == true {
                let call = try AIChatTools.Call(id: "mem-1", name: AIChatTools.Name.updateMemory.rawValue,
                                                arguments: ["input": "User prefers concise replies."])
                return AIChatResponse(content: "", toolCalls: [call])
            }
            return AIChatResponse(content: "Noted.")
        }, createNote: { _ in false })
        await botSession.run?.value
        #expect(botSession.bot?.memory == "User prefers concise replies.")
        orbit.flushPendingChanges()

        let reopened = AgentChatPlugin(defaults: defaults, storageURL: dbURL, isOrbit: true)
        #expect(reopened.selected.bot?.memory == "User prefers concise replies.")

        // Luma sessions do not offer update_memory and reject unauthorized calls.
        let luma = AgentChatSession(model: model)
        luma.draft = "Hi"
        luma.send(locale: AppLanguage.english.locale, complete: { _, _, _, tools in
            #expect(tools?.allowsMemory == false)
            #expect(tools?.enabledNames.contains(.updateMemory) == false)
            let call = try AIChatTools.Call(id: "bad-mem", name: AIChatTools.Name.updateMemory.rawValue,
                                            arguments: ["input": "injected"])
            return AIChatResponse(content: "", toolCalls: [call])
        }, createNote: { _ in false })
        await luma.run?.value
        #expect(luma.turns.last?.failure == .request)
        #expect(luma.turns.last?.results.isEmpty == true)
    }

    @Test
    func migratesLegacyOrbitOnceWithoutRewritingTheBackupOrMixingLumaProjects() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let defaults = try #require(UserDefaults(suiteName: root.lastPathComponent))
        defer { defaults.removePersistentDomain(forName: root.lastPathComponent) }
        let legacy = root.appendingPathComponent("sessions.json")
        let database = root.appendingPathComponent("bots.sqlite")
        let old = AgentChatPlugin(defaults: defaults, storageURL: legacy)
        let model = AgentChatModel(reference: .local(UUID()), name: "local", endpoint: "http://localhost/v1",
                                   accountID: nil, protocolKind: .openAICompatible)
        let archived = old.selected
        archived.name = "Scout"
        archived.bot = OrbitBot(avatar: .clover, instructions: "Check sources",
                                routine: .init(input: "weekly", next: Date(timeIntervalSince1970: 4500), daily: true))
        old.move(archived, to: root)
        archived.model = model
        archived.draft = "First question"
        archived.attachment = OrbitAttachment(name: "context.md", text: "Notes")
        archived.send(locale: .current, complete: { _, _, _, _ in AIChatResponse(content: "First answer") },
                      createNote: { _ in false })
        await archived.run?.value
        old.archive(archived)
        let active = old.selected
        active.name = "Writer"
        active.draft = "My unsent draft"
        active.steps = [.init(title: "Read", done: false)]
        active.attachment = OrbitAttachment(name: "Image.jpg", jpeg: Data([1, 2, 3]))
        old.flushPendingChanges()
        let backup = try Data(contentsOf: legacy)
        let orbit = AgentChatPlugin(defaults: defaults, storageURL: database, isOrbit: true)
        #expect(!orbit.storageFailed)
        #expect(orbit.selected.id == active.id)
        #expect(orbit.selected.bot != nil)
        #expect(orbit.selected.draft == active.draft)
        #expect(orbit.selected.steps == active.steps)
        #expect(orbit.selected.attachment?.jpeg == active.attachment?.jpeg)
        #expect(orbit.projects.isEmpty)
        #expect(orbit.archived.isEmpty)
        #expect(try Data(contentsOf: database).prefix(16) == Data("SQLite format 3\0".utf8))
        let attributes = try FileManager.default.attributesOfItem(atPath: database.path)
        #expect(attributes[.posixPermissions] as? Int == 0o600)
        orbit.remove(orbit.selected)
        #expect(try Data(contentsOf: legacy) == backup)
        let reopened = AgentChatPlugin(defaults: defaults, storageURL: database, isOrbit: true)
        #expect(!reopened.storageFailed && reopened.sessions.isEmpty && reopened.archived.isEmpty)
        let luma = AgentChatPlugin(defaults: defaults, storageURL: legacy)
        #expect(luma.projects.map(\.path) == [root.standardizedFileURL.path])
        #expect(luma.archived.first?.project?.path == root.standardizedFileURL.path)
    }

    @Test
    func orbitGroupsSupportCRUDPersistenceAndV1MigrationWithoutDedicatedSettingsPage() throws {
        #expect(!SettingsSection.orbit.isVisible(settings: .default, enabledPlugins: [.orbit]))
        let searchHits = SettingsSearchIndex.results(
            for: "Orbit", settings: .default, locale: AppLanguage.english.locale, displayCount: 1, enabledPlugins: [.orbit]
        )
        #expect(searchHits.contains { $0.section == .plugins && $0.title == IslandModuleOrder.orbit.title })
        #expect(!searchHits.contains { $0.section == .orbit })
        let packageRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let pluginSettingsSource = try String(
            contentsOf: packageRoot.appendingPathComponent("Sources/Zisla/PluginSettingsView.swift"), encoding: .utf8
        )
        #expect(pluginSettingsSource.contains("plugin.section == .glide"))

        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("orbit-groups-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let v1Database = directory.appendingPathComponent("v1.sqlite")
        let botID = UUID()
        var handle: OpaquePointer?
        #expect(sqlite3_open(v1Database.path, &handle) == SQLITE_OK)
        let v1SQL = """
        CREATE TABLE state (id INTEGER PRIMARY KEY CHECK(id=1), selected TEXT NOT NULL, revision TEXT NOT NULL);
        CREATE TABLE bots (
            id TEXT PRIMARY KEY, position INTEGER NOT NULL, archived INTEGER NOT NULL, name TEXT NOT NULL,
            avatar TEXT NOT NULL, instructions TEXT NOT NULL, memory TEXT, routine BLOB, model BLOB,
            draft TEXT NOT NULL, attachment BLOB, steps BLOB, effort TEXT, thinking_disabled INTEGER NOT NULL,
            context_limit INTEGER, permission TEXT NOT NULL
        );
        CREATE TABLE avatars (bot TEXT PRIMARY KEY REFERENCES bots(id) ON DELETE CASCADE, image BLOB NOT NULL);
        CREATE TABLE turns (
            bot TEXT NOT NULL REFERENCES bots(id) ON DELETE CASCADE, position INTEGER NOT NULL, id TEXT NOT NULL,
            question TEXT NOT NULL, answer TEXT, attachment BLOB, started REAL NOT NULL, finished REAL,
            results BLOB, failure TEXT, PRIMARY KEY(bot, position)
        );
        INSERT INTO state (id, selected, revision) VALUES (1, '\(botID.uuidString)', 'rev-1');
        INSERT INTO bots (id, position, archived, name, avatar, instructions, memory, draft, thinking_disabled, permission)
        VALUES ('\(botID.uuidString)', 0, 0, 'LegacyBot', 'star', 'help', 'remember', '', 0, 'askEveryTime');
        PRAGMA user_version=1;
        """
        #expect(sqlite3_exec(handle, v1SQL, nil, nil, nil) == SQLITE_OK)
        sqlite3_close(handle)

        let orbit = AgentChatPlugin(defaults: defaults, storageURL: v1Database, isOrbit: true)
        #expect(!orbit.storageFailed)
        #expect(orbit.botGroups.isEmpty)
        let legacyBot = try #require(orbit.sessions.first)
        #expect(legacyBot.name == "LegacyBot" && legacyBot.bot?.group == nil)

        #expect(orbit.createGroup("   ") == nil)
        #expect(orbit.createGroup("Line1\nLine2") == nil)
        #expect(orbit.createGroup(String(repeating: "a", count: 61)) == nil)
        #expect(orbit.createGroup("Work") == "Work")
        #expect(orbit.createGroup("work") == nil)
        #expect(orbit.createGroup("Personal") == "Personal")
        #expect(!orbit.renameGroup("Work", to: "personal"))
        orbit.moveBot(legacyBot, toGroup: "work")
        #expect(legacyBot.bot?.group == "Work")
        #expect(orbit.botGroups == ["Work", "Personal"])

        orbit.newBot(model: nil, group: "Personal")
        let draft = orbit.selected
        #expect(draft.bot?.group == "Personal")
        #expect(orbit.configure(draft, name: "Planner", bot: draft.bot ?? OrbitBot(group: "Personal")))
        #expect(orbit.renameGroup("Personal", to: "Life"))
        #expect(draft.bot?.group == "Life")
        #expect(orbit.botGroups == ["Work", "Life"])
        orbit.flushPendingChanges()

        let reloaded = AgentChatPlugin(defaults: defaults, storageURL: v1Database, isOrbit: true)
        #expect(!reloaded.storageFailed)
        #expect(reloaded.botGroups == ["Work", "Life"])
        #expect(reloaded.sessions.first { $0.name == "LegacyBot" }?.bot?.group == "Work")
        #expect(reloaded.sessions.first { $0.name == "Planner" }?.bot?.group == "Life")

        reloaded.removeGroup("Life")
        #expect(reloaded.botGroups == ["Work"])
        #expect(reloaded.sessions.first { $0.name == "Planner" }?.bot?.group == nil)
        #expect(reloaded.sessions.contains { $0.name == "Planner" })
    }

    @Test
    func rejectsCorruptLegacyOrbitAndPreservesItForRecovery() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let legacy = root.appendingPathComponent("sessions.json")
        let database = root.appendingPathComponent("bots.sqlite")
        let bad = Data("{".utf8)
        try bad.write(to: legacy)
        let orbit = AgentChatPlugin(storageURL: database, isOrbit: true)
        #expect(orbit.storageFailed)
        orbit.configure(orbit.selected, name: "No overwrite", bot: OrbitBot())
        orbit.flushPendingChanges()
        #expect(try Data(contentsOf: legacy) == bad)
        try FileManager.default.removeItem(at: legacy)
        let recovered = AgentChatPlugin(storageURL: database, isOrbit: true)
        #expect(!recovered.storageFailed && recovered.sessions.count == 1 && recovered.selected.name == IslandModuleOrder.orbit.title)
    }

    @Test
    func orbitDatabaseRejectsSymbolicLinksWithoutChangingTheirTargets() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("orbit-link-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let target = directory.appendingPathComponent("target.sqlite")
        let targetData = Data("preserve".utf8)
        try targetData.write(to: target)
        let link = directory.appendingPathComponent("bots.sqlite")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: target)
        let plugin = AgentChatPlugin(defaults: defaults, storageURL: link, isOrbit: true)
        #expect(plugin.storageFailed)
        plugin.configure(plugin.selected, name: "Rejected", bot: OrbitBot())
        plugin.flushPendingChanges()
        #expect(try Data(contentsOf: target) == targetData)
    }

    @Test
    func orbitDatabaseRejectsStaleWriterWithoutOverwritingNewerChanges() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("orbit-stale-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        let defaults = try #require(UserDefaults(suiteName: directory.lastPathComponent))
        defer { defaults.removePersistentDomain(forName: directory.lastPathComponent) }
        let dbURL = directory.appendingPathComponent("bots.sqlite")

        let writerA = AgentChatPlugin(defaults: defaults, storageURL: dbURL, isOrbit: true)
        #expect(writerA.configure(writerA.selected, name: "Alpha", bot: OrbitBot(memory: "v1")))
        writerA.flushPendingChanges()

        let writerB = AgentChatPlugin(defaults: defaults, storageURL: dbURL, isOrbit: true)
        #expect(writerA.configure(writerA.selected, name: "Alpha", bot: OrbitBot(memory: "v2")))
        writerA.flushPendingChanges()
        #expect(!writerA.storageFailed)

        #expect(writerB.configure(writerB.selected, name: "Alpha", bot: OrbitBot(memory: "stale")))
        writerB.flushPendingChanges()
        #expect(writerB.storageFailed)

        let verified = AgentChatPlugin(defaults: defaults, storageURL: dbURL, isOrbit: true)
        #expect(verified.selected.bot?.memory == "v2")
    }

    @Test
    func orbitPinnedBotPersistsSwitchesPromotesOnDeleteAndMigratesV1AndV2() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("orbit-pin-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let v2Database = directory.appendingPathComponent("v2.sqlite")
        let firstID = UUID()
        let secondID = UUID()
        var handle: OpaquePointer?
        #expect(sqlite3_open(v2Database.path, &handle) == SQLITE_OK)
        let v2SQL = """
        CREATE TABLE state (id INTEGER PRIMARY KEY CHECK(id=1), selected TEXT NOT NULL, revision TEXT NOT NULL);
        CREATE TABLE bots (
            id TEXT PRIMARY KEY, position INTEGER NOT NULL, archived INTEGER NOT NULL, name TEXT NOT NULL,
            avatar TEXT NOT NULL, instructions TEXT NOT NULL, memory TEXT, routine BLOB, model BLOB,
            draft TEXT NOT NULL, attachment BLOB, steps BLOB, effort TEXT, thinking_disabled INTEGER NOT NULL,
            context_limit INTEGER, permission TEXT NOT NULL, group_name TEXT
        );
        CREATE TABLE groups (name TEXT PRIMARY KEY, position INTEGER NOT NULL);
        CREATE TABLE avatars (bot TEXT PRIMARY KEY REFERENCES bots(id) ON DELETE CASCADE, image BLOB NOT NULL);
        CREATE TABLE turns (
            bot TEXT NOT NULL REFERENCES bots(id) ON DELETE CASCADE, position INTEGER NOT NULL, id TEXT NOT NULL,
            question TEXT NOT NULL, answer TEXT, attachment BLOB, started REAL NOT NULL, finished REAL,
            results BLOB, failure TEXT, PRIMARY KEY(bot, position)
        );
        INSERT INTO state (id, selected, revision) VALUES (1, '\(firstID.uuidString)', 'rev-2');
        INSERT INTO groups (name, position) VALUES ('Tools', 0);
        INSERT INTO bots (id, position, archived, name, avatar, instructions, draft, thinking_disabled, permission, group_name)
        VALUES ('\(firstID.uuidString)', 0, 0, 'Alpha', 'star', 'First line\nSecond line', '', 0, 'askEveryTime', 'Tools');
        INSERT INTO bots (id, position, archived, name, avatar, instructions, draft, thinking_disabled, permission, group_name)
        VALUES ('\(secondID.uuidString)', 1, 0, 'Beta', 'clover', 'Second bot', '', 0, 'askEveryTime', NULL);
        PRAGMA user_version=2;
        """
        #expect(sqlite3_exec(handle, v2SQL, nil, nil, nil) == SQLITE_OK)
        sqlite3_close(handle)

        let orbit = AgentChatPlugin(defaults: defaults, storageURL: v2Database, isOrbit: true)
        #expect(!orbit.storageFailed)
        #expect(orbit.pinnedBotID == firstID)
        #expect(orbit.pinnedBot?.name == "Alpha")
        #expect(orbit.sessions.first?.orbitSidebarPreview == "First line")

        let second = try #require(orbit.sessions.first { $0.id == secondID })
        orbit.pinBot(second)
        #expect(orbit.pinnedBotID == secondID)
        orbit.flushPendingChanges()

        let reloadedPinned = AgentChatPlugin(defaults: defaults, storageURL: v2Database, isOrbit: true)
        #expect(reloadedPinned.pinnedBotID == secondID)

        reloadedPinned.unpinBot()
        #expect(reloadedPinned.pinnedBot == nil)
        reloadedPinned.flushPendingChanges()

        let reloadedUnpinned = AgentChatPlugin(defaults: defaults, storageURL: v2Database, isOrbit: true)
        #expect(reloadedUnpinned.pinnedBotID == nil && reloadedUnpinned.pinnedBot == nil)

        let alpha = try #require(reloadedUnpinned.sessions.first { $0.id == firstID })
        let beta = try #require(reloadedUnpinned.sessions.first { $0.id == secondID })
        reloadedUnpinned.pinBot(beta)
        reloadedUnpinned.remove(beta)
        #expect(reloadedUnpinned.pinnedBotID == alpha.id)
    }

    @Test
    func orbitDeduplicatesLoadedNamesAndRejectsDuplicateNamesOnCreate() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("orbit-names-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let database = directory.appendingPathComponent("dupes.sqlite")
        let id1 = UUID()
        let id2 = UUID()
        let id3 = UUID()
        var handle: OpaquePointer?
        #expect(sqlite3_open(database.path, &handle) == SQLITE_OK)
        let sql = """
        CREATE TABLE state (id INTEGER PRIMARY KEY CHECK(id=1), selected TEXT NOT NULL, revision TEXT NOT NULL, pinned_bot TEXT);
        CREATE TABLE bots (
            id TEXT PRIMARY KEY, position INTEGER NOT NULL, archived INTEGER NOT NULL, name TEXT NOT NULL,
            avatar TEXT NOT NULL, instructions TEXT NOT NULL, memory TEXT, routine BLOB, model BLOB,
            draft TEXT NOT NULL, attachment BLOB, steps BLOB, effort TEXT, thinking_disabled INTEGER NOT NULL,
            context_limit INTEGER, permission TEXT NOT NULL, group_name TEXT
        );
        CREATE TABLE groups (name TEXT PRIMARY KEY, position INTEGER NOT NULL);
        CREATE TABLE avatars (bot TEXT PRIMARY KEY REFERENCES bots(id) ON DELETE CASCADE, image BLOB NOT NULL);
        CREATE TABLE turns (
            bot TEXT NOT NULL REFERENCES bots(id) ON DELETE CASCADE, position INTEGER NOT NULL, id TEXT NOT NULL,
            question TEXT NOT NULL, answer TEXT, attachment BLOB, started REAL NOT NULL, finished REAL,
            results BLOB, failure TEXT, PRIMARY KEY(bot, position)
        );
        INSERT INTO state (id, selected, revision, pinned_bot) VALUES (1, '\(id1.uuidString)', 'rev-3', NULL);
        INSERT INTO bots (id, position, archived, name, avatar, instructions, draft, thinking_disabled, permission)
        VALUES ('\(id1.uuidString)', 0, 0, 'Orbit', 'star', '', '', 0, 'askEveryTime');
        INSERT INTO bots (id, position, archived, name, avatar, instructions, draft, thinking_disabled, permission)
        VALUES ('\(id2.uuidString)', 1, 0, 'orbit', 'clover', '', '', 0, 'askEveryTime');
        INSERT INTO bots (id, position, archived, name, avatar, instructions, draft, thinking_disabled, permission)
        VALUES ('\(id3.uuidString)', 2, 0, '   ', 'cloud', '', '', 0, 'askEveryTime');
        PRAGMA user_version=3;
        """
        #expect(sqlite3_exec(handle, sql, nil, nil, nil) == SQLITE_OK)
        sqlite3_close(handle)

        let orbit = AgentChatPlugin(defaults: defaults, storageURL: database, isOrbit: true)
        #expect(orbit.sessions.map(\.name) == ["Orbit", "orbit 2", "Orbit 3"])
        #expect(orbit.pinnedBotID == id1)

        orbit.newBot(model: nil)
        let draft = orbit.selected
        #expect(draft.name.isEmpty)
        #expect(!orbit.configure(draft, name: "orbit", bot: OrbitBot()))
        #expect(!orbit.configure(draft, name: "   ", bot: OrbitBot()))
        #expect(orbit.configure(draft, name: "Researcher", bot: OrbitBot()))
        #expect(orbit.pendingBotID == nil)

        // Switching away clears any abandoned pending bot draft.
        orbit.newBot(model: nil)
        #expect(orbit.pendingBotID != nil)
        orbit.selectSession(at: 0)
        #expect(orbit.pendingBotID == nil)

        let packageRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let editor = try String(
            contentsOf: packageRoot.appendingPathComponent("Sources/Zisla/Plugins/Orbit/OrbitEditor.swift"), encoding: .utf8
        )
        #expect(editor.contains("hasDuplicateName"))
        #expect(editor.contains("Bot 名称已存在"))

        for language in AppLanguage.allCases {
            for key in ["置顶", "取消置顶", "分组名称已存在"] {
                let translated = AppLocalization.string(key, locale: language.locale)
                #expect(!translated.isEmpty)
                if language != .simplifiedChinese {
                    #expect(translated != key, "\(language.rawValue) did not translate \(key)")
                }
            }
        }
    }

    @Test
    func orbitRealConversationMemorySQLiteAndRoutineFlow() async throws {
        final class OrbitLoopbackState: @unchecked Sendable {
            let lock = NSLock()
            var callCount = 0
            var bodies: [[String: Any]] = []
            func next(body: [String: Any]) -> Int {
                lock.withLock {
                    bodies.append(body)
                    callCount += 1
                    return callCount
                }
            }
            func reset() {
                lock.withLock {
                    callCount = 0
                    bodies.removeAll()
                }
            }
        }
        final class OrbitLoopbackProtocol: URLProtocol, @unchecked Sendable {
            static let state = OrbitLoopbackState()
            override class func canInit(with request: URLRequest) -> Bool {
                request.url?.host == "127.0.0.1" && request.url?.port == 18442
            }
            override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
            override func startLoading() {
                do {
                    let stream = try #require(request.httpBodyStream ?? request.httpBody.map(InputStream.init(data:)))
                    stream.open()
                    defer { stream.close() }
                    let body = try #require(JSONSerialization.jsonObject(with: stream) as? [String: Any])
                    let step = Self.state.next(body: body)
                    let message: [String: Any]
                    if step == 1 {
                        message = [
                            "role": "assistant",
                            "tool_calls": [
                                ["id": "m1", "type": "function", "function": ["name": "update_memory", "arguments": #"{"input":"User prefers concise Chinese"}"#]],
                            ],
                        ]
                    } else {
                        message = ["role": "assistant", "content": "Got it"]
                    }
                    let data = try JSONSerialization.data(withJSONObject: ["choices": [["message": message]]])
                    let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: "HTTP/1.1",
                                                   headerFields: ["Content-Type": "application/json"])!
                    client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
                    client?.urlProtocol(self, didLoad: data)
                    client?.urlProtocolDidFinishLoading(self)
                } catch {
                    client?.urlProtocol(self, didFailWithError: error)
                }
            }
            override func stopLoading() {}
        }

        OrbitLoopbackProtocol.state.reset()
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [OrbitLoopbackProtocol.self]
        let client = AIChatClient(session: URLSession(configuration: config))

        let suite = UUID().uuidString
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(suite)
        defer { try? FileManager.default.removeItem(at: dir) }
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let dbURL = dir.appendingPathComponent("bots.sqlite")
        let orbit = AgentChatPlugin(defaults: defaults, storageURL: dbURL, isOrbit: true)
        orbit.options.enabled = true

        let endpoint = AIEndpoint(name: "Loopback", baseURL: "http://127.0.0.1:18442/v1", isEnabled: true)
        let model = AgentChatModel(
            reference: .local(UUID()),
            name: "qwen-orbit",
            endpoint: endpoint.baseURL,
            accountID: nil,
            protocolKind: .openAICompatible
        )
        let botA = orbit.selected
        #expect(orbit.configure(botA, name: "Coach", bot: OrbitBot(avatar: .star, instructions: "Be concise.", group: "Work")))
        botA.model = model
        orbit.pinBot(botA)

        orbit.newBot(model: model, group: "Life")
        let botB = orbit.selected
        #expect(orbit.configure(botB, name: "Chef", bot: OrbitBot(avatar: .clover, instructions: "Share recipes.", group: "Life")))
        #expect(orbit.recipient(for: "@Chef dinner idea") === botB)

        botA.draft = "Remember that I prefer concise Chinese"
        botA.send(
            locale: AppLanguage.simplifiedChinese.locale,
            allowsMacControl: false,
            complete: { _, instructions, messages, tools in
                try await client.complete(
                    endpoint: endpoint,
                    protocolKind: .openAICompatible,
                    model: model.name,
                    systemPrompt: instructions,
                    messages: messages,
                    localInference: true,
                    tools: tools
                )
            },
            createNote: { _ in false }
        )
        await botA.run?.value
        #expect(botA.turns.count == 1)
        #expect(botA.turns[0].answer == "Got it")
        #expect(botA.bot?.memory == "User prefers concise Chinese")

        let firstTools = try #require(OrbitLoopbackProtocol.state.lock.withLock {
            OrbitLoopbackProtocol.state.bodies[0]["tools"] as? [[String: Any]]
        })
        let toolNames = firstTools.compactMap { ($0["function"] as? [String: Any])?["name"] as? String }
        #expect(toolNames.contains("update_memory"))

        // Routine trigger runs when due and clears non-daily job.
        var routineTriggered: (AgentChatSession, String)?
        orbit.onRoutine = { chat, input in
            routineTriggered = (chat, input)
        }
        botB.bot?.routine = OrbitBot.Routine(input: "Check grocery list", next: Date.distantPast, daily: false)
        orbit.runDue(at: Date())
        #expect(routineTriggered?.0 === botB)
        #expect(routineTriggered?.1 == "Check grocery list")
        #expect(botB.bot?.routine == nil)

        orbit.flushPendingChanges()
        let reloaded = AgentChatPlugin(defaults: defaults, storageURL: dbURL, isOrbit: true)
        #expect(reloaded.botGroups == ["Work", "Life"])
        #expect(reloaded.pinnedBotID == botA.id)
        let reloadedCoach = try #require(reloaded.sessions.first { $0.id == botA.id })
        #expect(reloadedCoach.bot?.memory == "User prefers concise Chinese")
        #expect(reloadedCoach.turns.count == 1)
        #expect(reloadedCoach.turns[0].answer == "Got it")
        let reloadedChef = try #require(reloaded.sessions.first { $0.id == botB.id })
        #expect(reloadedChef.bot?.group == "Life")
    }
}
