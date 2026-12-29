import AppKit
import Foundation
import ImageIO
import SQLite3
import SwiftUI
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
    func attachmentsReadAnyPathIncludingSymlinksAndExtensionlessFiles() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("orbit-unrestricted-\(UUID().uuidString)")
        let nested = dir.appendingPathComponent(".hidden/sub")
        try FileManager.default.createDirectory(at: nested, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let extensionlessText = nested.appendingPathComponent("README")
        try Data("Hello from hidden path".utf8).write(to: extensionlessText)
        let readText = try await OrbitAttachment.read(extensionlessText)
        #expect(readText.name == "README" && readText.text == "Hello from hidden path")

        let symlinkText = dir.appendingPathComponent("linked-note")
        try FileManager.default.createSymbolicLink(at: symlinkText, withDestinationURL: extensionlessText)
        let readSymlink = try await OrbitAttachment.read(symlinkText)
        #expect(readSymlink.name == "linked-note" && readSymlink.text == "Hello from hidden path")

        let context = try #require(CGContext(
            data: nil, width: 2, height: 2, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        context.setFillColor(NSColor.systemGreen.cgColor)
        context.fill(CGRect(x: 0, y: 0, width: 2, height: 2))
        let image = try #require(context.makeImage())
        let pngData = NSMutableData()
        let destination = try #require(CGImageDestinationCreateWithData(pngData, UTType.png.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, image, nil)
        #expect(CGImageDestinationFinalize(destination))
        let extensionlessImage = nested.appendingPathComponent("rawimage")
        try (pngData as Data).write(to: extensionlessImage)
        let readImage = try await OrbitAttachment.read(extensionlessImage)
        #expect(readImage.name == "rawimage" && readImage.jpeg != nil && readImage.text == nil)
    }

    @Test
    func pasteboardExtractionHandlesFilesImagesAndPassesPlainTextThrough() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("orbit-paste-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let file = dir.appendingPathComponent("sample.txt")
        try Data("hello".utf8).write(to: file)
        let symlink = dir.appendingPathComponent("link.txt")
        try FileManager.default.createSymbolicLink(at: symlink, withDestinationURL: file)

        let pasteboard = NSPasteboard(name: .init("zisla-orbit-paste-\(UUID().uuidString)"))
        defer { pasteboard.releaseGlobally() }

        pasteboard.clearContents()
        pasteboard.setString("just plain text", forType: .string)
        #expect(OrbitAttachment.pasteSource(from: pasteboard) == nil)

        pasteboard.clearContents()
        pasteboard.writeObjects([symlink as NSURL])
        if case let .file(url) = OrbitAttachment.pasteSource(from: pasteboard) {
            #expect(url.standardizedFileURL.path == symlink.standardizedFileURL.path)
        } else {
            Issue.record("Expected .file paste source for symlinked file URL")
        }

        let pngBytes = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])
        pasteboard.clearContents()
        pasteboard.setData(pngBytes, forType: .png)
        if case let .image(data, name, id) = OrbitAttachment.pasteSource(from: pasteboard) {
            #expect(data == pngBytes && name == "Pasted Image.png" && id == NSPasteboard.PasteboardType.png.rawValue)
        } else {
            Issue.record("Expected .image paste source for PNG data")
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
    func orbitGroupsSupportCRUDPersistenceAndV1MigrationWithDedicatedSettingsPage() throws {
        #expect(SettingsSection.orbit.isVisible(settings: .default, enabledPlugins: [.orbit]))
        #expect(!SettingsSection.orbit.isVisible(settings: .default, enabledPlugins: []))
        let searchHits = SettingsSearchIndex.results(
            for: "Orbit", settings: .default, locale: AppLanguage.english.locale, displayCount: 1, enabledPlugins: [.orbit]
        )
        #expect(searchHits.contains { $0.section == .orbit && $0.title == IslandModuleOrder.orbit.title })
        let packageRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let pluginSettingsSource = try String(
            contentsOf: packageRoot.appendingPathComponent("Sources/Zisla/PluginSettingsView.swift"), encoding: .utf8
        )
        #expect(pluginSettingsSource.contains("plugin.section == .orbit"))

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

    @Test
    func orbitSettingsShortcutsDefaultPersistAndClearCleanly() async throws {
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let orbit = AgentChatPlugin(defaults: defaults, isOrbit: true)
        #expect(orbit.appshotHotkey == AgentChatPlugin.Options.orbitDefaultAppshotHotkey)

        let customAppshot = VoiceInputHotkeyPreset(keyCode: 11, carbonModifiers: 0x1000 | 0x0200, keyDisplayName: "B")
        let legacyJSON = try JSONSerialization.data(withJSONObject: [
            "enabled": true,
            "orbitOpenHotkeySetting": ["automatic": [:]],
            "orbitNewBotHotkey": ["keyCode": 11, "carbonModifiers": 4608, "keyDisplayName": "B"],
            "appshotHotkeySetting": [
                "custom": [
                    "_0": ["keyCode": customAppshot.keyCode, "carbonModifiers": customAppshot.carbonModifiers, "keyDisplayName": "B"],
                ],
            ],
        ])
        let decodedLegacy = try JSONDecoder().decode(AgentChatPlugin.Options.self, from: legacyJSON)
        #expect(decodedLegacy.enabled)
        #expect(decodedLegacy.appshotHotkey(isOrbit: true) == customAppshot)

        orbit.appshotHotkey = nil
        let decodedCleared = try JSONDecoder().decode(
            AgentChatPlugin.Options.self,
            from: JSONEncoder().encode(orbit.options)
        )
        #expect(decodedCleared.appshotHotkey(isOrbit: true) == nil)

        let releaseAccessibility = EnhancedAccessibilityTestScope.acquire()
        defer { releaseAccessibility() }
        let host = NSHostingView(
            rootView: OrbitSettingsView(plugin: orbit).shortcutCard
                .environment(\.locale, AppLanguage.simplifiedChinese.locale)
                .frame(width: 658)
        )
        let panel = NSPanel(
            contentRect: CGRect(x: -100_000, y: 0, width: 658, height: 220),
            styleMask: .borderless, backing: .buffered, defer: false
        )
        panel.isReleasedWhenClosed = false
        panel.contentView = host
        defer { panel.contentView = nil; panel.close() }
        for _ in 0..<4 {
            host.layoutSubtreeIfNeeded()
            await Task.yield()
        }
        #expect(host.fittingSize.height > 40)
        let strings = Self.collectAccessibilityStrings(from: host)
        #expect(strings.contains { $0.contains("应用快照") })
        #expect(!strings.contains { $0.contains("打开 Orbit") })
        #expect(!strings.contains { $0.contains("新建 Bot") })
    }

    private static func collectAccessibilityStrings(from root: AnyObject) -> [String] {
        var visited = Set<ObjectIdentifier>()
        var strings: [String] = []
        var stack: [AnyObject] = [root]
        func readString(_ object: NSObject, _ key: String) -> String? {
            guard object.responds(to: NSSelectorFromString(key)),
                  let value = object.value(forKey: key) as? String, !value.isEmpty else { return nil }
            return value
        }
        while let current = stack.popLast() {
            let id = ObjectIdentifier(current)
            guard visited.insert(id).inserted else { continue }
            if let object = current as? NSObject {
                for key in ["accessibilityLabel", "accessibilityTitle", "accessibilityValue"] {
                    if let text = readString(object, key) { strings.append(text) }
                }
                if object.responds(to: NSSelectorFromString("accessibilityChildren")),
                   let children = object.value(forKey: "accessibilityChildren") as? [AnyObject] {
                    for child in children {
                        stack.append(child)
                    }
                }
            }
            if let view = current as? NSView {
                for subview in view.subviews {
                    stack.append(subview)
                }
            }
        }
        return strings
    }

    @Test
    func orbitWorkingStateAnimatesAvatarOnlyWithoutSpinnerRing() throws {
        let packageRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let sidebar = try String(
            contentsOf: packageRoot.appendingPathComponent("Sources/Zisla/Plugins/AgentChat/AgentChatSidebar.swift"),
            encoding: .utf8
        )
        let pinnedStart = try #require(sidebar.range(of: "private func pinnedBotCard"))
        let pinnedEnd = try #require(sidebar[pinnedStart.upperBound...].range(of: "private func botMoveToGroupMenu"))
        let pinnedBody = String(sidebar[pinnedStart.lowerBound..<pinnedEnd.lowerBound])
        #expect(pinnedBody.contains("OrbitAvatar(kind: chat.bot?.avatar ?? .star, data: chat.bot?.avatarData, working: chat.run != nil)"))
        #expect(!pinnedBody.contains("AgentChatRunningIndicator()"))

        let view = try String(
            contentsOf: packageRoot.appendingPathComponent("Sources/Zisla/Plugins/AgentChat/AgentChatView.swift"),
            encoding: .utf8
        )
        let rowStart = try #require(view.range(of: "struct AgentChatRow: View"))
        let rowEnd = try #require(view[rowStart.upperBound...].range(of: "struct AgentChatRunningIndicator"))
        let rowBody = String(view[rowStart.lowerBound..<rowEnd.lowerBound])
        #expect(rowBody.contains("if !isOrbit && chat.run != nil"))
        #expect(rowBody.contains("AgentChatRunningIndicator()"))
    }

    @Test
    func orbitBotsSupportCreateUpdateSkillsDuplicateHideAndRejectInLuma() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("orbit-grok-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let defaults = try #require(UserDefaults(suiteName: dir.lastPathComponent))
        defer { defaults.removePersistentDomain(forName: dir.lastPathComponent) }
        let dbURL = dir.appendingPathComponent("bots.sqlite")
        let orbit = AgentChatPlugin(defaults: defaults, storageURL: dbURL, isOrbit: true)
        let model = AgentChatModel(
            reference: .local(UUID()), name: "local", endpoint: "http://127.0.0.1:11434/v1",
            accountID: nil, protocolKind: .openAICompatible
        )
        let main = orbit.selected
        main.model = model

        // Plain-text create_bot works for small local models.
        let plainCreate = await orbit.executeBotTool(
            .createBot, input: "test", caller: main, defaultModelFallback: model
        )
        #expect(!plainCreate.failed)
        let createdPlain = try #require(orbit.sessions.first { $0.name == "test" })
        #expect(createdPlain.model == model)

        // Duplicate name is rejected.
        let dupCreate = await orbit.executeBotTool(
            .createBot, input: #"{"name":"TEST"}"#, caller: main, defaultModelFallback: model
        )
        #expect(dupCreate.failed)

        // JSON create_bot sets avatar, group, instructions, memory, and skills.
        let savedSkill = await orbit.executeBotTool(
            .manageSkills,
            input: #"{"action":"save","name":"triage","instructions":"Sort issues by severity."}"#,
            caller: main
        )
        #expect(!savedSkill.failed)
        let jsonCreate = await orbit.executeBotTool(
            .createBot,
            input: #"{"name":"Scout","avatar":"cat","group":"Ops","instructions":"Monitor logs","skills":["triage"]}"#,
            caller: main,
            defaultModelFallback: model
        )
        #expect(!jsonCreate.failed)
        let scout = try #require(orbit.sessions.first { $0.name == "Scout" })
        #expect(scout.bot?.avatar == .cat && scout.bot?.group == "Ops" && scout.bot?.skillNames == ["triage"])

        // list_bots & update_bot.
        let listed = await orbit.executeBotTool(.listBots, input: "Ops", caller: main)
        #expect(listed.output.contains("Scout") && !listed.output.contains("test"))
        let updated = await orbit.executeBotTool(
            .updateBot, input: #"{"name":"Scout","memory":"Prefer UTC","hidden":true}"#, caller: main
        )
        #expect(!updated.failed)
        #expect(scout.bot?.memory == "Prefer UTC" && scout.bot?.isHidden == true)

        // Self-delegation and recursion limit are guarded.
        let selfMsg = await orbit.executeBotTool(
            .messageBot, input: #"{"bot":"Scout","message":"loop"}"#, caller: scout
        )
        #expect(selfMsg.failed)
        let deepMsg = await orbit.executeBotTool(
            .messageBot, input: #"{"bot":"test","message":"hi"}"#, caller: scout, delegationDepth: 2
        )
        #expect(deepMsg.failed && deepMsg.output == "Delegation depth limit reached")

        // Duplicate copies configuration without conversation history; hide adjusts pinned fallback.
        let cloned = try #require(orbit.duplicateBot(scout))
        #expect(cloned.name != scout.name && cloned.bot?.instructions == "Monitor logs" && cloned.turns.isEmpty)
        orbit.pinBot(main)
        orbit.setBotHidden(main, hidden: true)
        #expect(main.bot?.isHidden == true && orbit.pinnedBotID != main.id)
        orbit.setBotHidden(main, hidden: false)
        #expect(main.bot?.isHidden == false)

        // Persistence round-trip through SQLite v4.
        orbit.flushPendingChanges()
        let reloaded = AgentChatPlugin(defaults: defaults, storageURL: dbURL, isOrbit: true)
        #expect(!reloaded.storageFailed)
        #expect(reloaded.botSkills.map(\.name) == ["triage"])
        let reloadedScout = try #require(reloaded.sessions.first { $0.name == "Scout" })
        #expect(reloadedScout.bot?.isHidden == true && reloadedScout.bot?.skillNames == ["triage"])

        // Attached skill text is injected into prompt instructions.
        var capturedPrompt = ""
        reloadedScout.model = model
        reloadedScout.draft = "Check"
        reloadedScout.send(
            locale: AppLanguage.english.locale,
            allowsBotManagement: true,
            activeSkills: reloaded.skills(for: reloadedScout),
            complete: { _, instructions, _, tools in
                capturedPrompt = instructions
                #expect(tools?.allowsBotManagement == true)
                return AIChatResponse(content: "ok")
            },
            createNote: { _ in false }
        )
        await reloadedScout.run?.value
        #expect(capturedPrompt.contains("Sort issues by severity."))

        // Luma strictly rejects bot management tools.
        let luma = AgentChatSession(model: model)
        luma.draft = "Hi"
        luma.send(locale: AppLanguage.english.locale, complete: { _, _, _, tools in
            #expect(tools?.allowsBotManagement == false)
            let call = try AIChatTools.Call(id: "bad-bot", name: AIChatTools.Name.createBot.rawValue,
                                            arguments: ["input": "rogue"])
            return AIChatResponse(content: "", toolCalls: [call])
        }, createNote: { _ in false })
        await luma.run?.value
        #expect(luma.turns.last?.failure == .request)

        #expect(AgentChatPane.trailingMentionQuery(in: "ask @Sc") == "Sc")
        #expect(AgentChatPane.trailingMentionQuery(in: "@") == "")
        #expect(AgentChatPane.trailingMentionQuery(in: "email@example.com") == nil)
        #expect(AgentChatPane.trailingMentionQuery(in: "@Scout done") == nil)
    }

    @Test
    func orbitMemorySystemSupportsLayeredScopesSearchDedupForgetPrivateModeAndV4Migration() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("orbit-memory-v4-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let dbURL = dir.appendingPathComponent("bots.sqlite")
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        // Seed a SQLite v4 database to verify migration to v5 preserves existing bots.
        var rawDB: OpaquePointer?
        try #require(sqlite3_open(dbURL.path, &rawDB) == SQLITE_OK)
        defer { sqlite3_close(rawDB) }
        let botID = UUID()
        let v4SQL = """
        CREATE TABLE state (id INTEGER PRIMARY KEY CHECK(id=1), selected TEXT NOT NULL, revision TEXT NOT NULL, pinned_bot TEXT);
        CREATE TABLE bots (
            id TEXT PRIMARY KEY, position INTEGER NOT NULL, archived INTEGER NOT NULL, name TEXT NOT NULL,
            avatar TEXT NOT NULL, instructions TEXT NOT NULL, memory TEXT, routine BLOB, model BLOB,
            draft TEXT NOT NULL, attachment BLOB, steps BLOB, effort TEXT, thinking_disabled INTEGER NOT NULL,
            context_limit INTEGER, permission TEXT NOT NULL, group_name TEXT, hidden INTEGER NOT NULL DEFAULT 0,
            skills BLOB
        );
        CREATE TABLE groups (name TEXT PRIMARY KEY, position INTEGER NOT NULL);
        CREATE TABLE skills (name TEXT PRIMARY KEY, instructions TEXT NOT NULL, updated REAL NOT NULL);
        CREATE TABLE avatars (bot TEXT PRIMARY KEY REFERENCES bots(id) ON DELETE CASCADE, image BLOB NOT NULL);
        CREATE TABLE turns (
            bot TEXT NOT NULL REFERENCES bots(id) ON DELETE CASCADE, position INTEGER NOT NULL, id TEXT NOT NULL,
            question TEXT NOT NULL, answer TEXT, attachment BLOB, started REAL NOT NULL, finished REAL,
            results BLOB, failure TEXT, PRIMARY KEY(bot, position)
        );
        INSERT INTO state VALUES (1, '\(botID.uuidString)', 'rev-v4', '\(botID.uuidString)');
        INSERT INTO bots VALUES ('\(botID.uuidString)', 0, 0, 'Atlas', 'star', 'Be helpful', 'Core v4 note', NULL, NULL, '', NULL, NULL, NULL, 0, NULL, 'askEveryTime', NULL, 0, NULL);
        PRAGMA user_version=4;
        """
        try #require(sqlite3_exec(rawDB, v4SQL, nil, nil, nil) == SQLITE_OK)

        let orbit = AgentChatPlugin(defaults: defaults, storageURL: dbURL, isOrbit: true)
        #expect(!orbit.storageFailed)
        let atlas = try #require(orbit.sessions.first { $0.name == "Atlas" })
        #expect(atlas.bot?.memory == "Core v4 note")
        #expect(atlas.bot?.autoMemoryEnabled == true && atlas.bot?.usesSharedMemory == true && atlas.bot?.isPrivateMode == false)

        // Daily retention pruning drops entries older than 30 days.
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        var dailyPool: [OrbitMemoryEntry] = []
        _ = OrbitMemory.upsert("Old daily log item", scope: .daily, category: .taskLog, into: &dailyPool,
                               now: now.addingTimeInterval(-31 * 86_400))
        _ = OrbitMemory.upsert("Fresh daily log item", scope: .daily, category: .taskLog, into: &dailyPool, now: now)
        #expect(dailyPool.count == 1 && dailyPool[0].content == "Fresh daily log item")

        // Layered memory CRUD + deduplication via manage_memory tool.
        let savedBot = await orbit.executeBotTool(
            .manageMemory,
            input: #"{"action":"remember","scope":"bot","category":"preference","content":"始终使用简洁中文回答用户问题","tags":["style"]}"#,
            caller: atlas
        )
        #expect(!savedBot.failed)
        let savedShared = await orbit.executeBotTool(
            .manageMemory,
            input: #"{"action":"remember","scope":"shared","category":"fact","content":"User timezone is Asia/Shanghai","tags":["tz"]}"#,
            caller: atlas
        )
        #expect(!savedShared.failed)
        let savedDaily = await orbit.executeBotTool(
            .manageMemory,
            input: #"{"action":"remember","scope":"daily","category":"taskLog","content":"Completed release checklist review"}"#,
            caller: atlas
        )
        #expect(!savedDaily.failed)
        #expect(orbit.sharedMemories.count == 1)
        #expect(atlas.bot?.memoryEntries.count == 2)

        // Near-duplicate entry updates in place instead of creating a duplicate.
        let beforeCount = atlas.bot?.memoryEntries.count ?? 0
        _ = orbit.rememberMemory("始终使用简洁中文回答用户问题", scope: .bot, category: .preference, for: atlas)
        #expect(atlas.bot?.memoryEntries.count == beforeCount)

        // CJK + English recall ranking populates prompt context and turn citations.
        let searchHits = await orbit.executeBotTool(
            .manageMemory,
            input: #"{"action":"search","query":"简洁中文 timezone"}"#,
            caller: atlas
        )
        #expect(searchHits.output.contains("简洁中文") && searchHits.output.contains("Asia/Shanghai"))

        let model = AgentChatModel(
            reference: .channel(UUID(), modelName: "test-model"),
            name: "test-model", endpoint: "https://example.test", accountID: UUID(), protocolKind: .openAICompatible
        )
        var capturedPrompt = ""
        atlas.model = model
        atlas.draft = "检查一下我的 timezone 和简洁中文风格"
        atlas.send(
            locale: AppLanguage.simplifiedChinese.locale,
            allowsBotManagement: true,
            sharedMemories: orbit.sharedMemories,
            complete: { _, instructions, _, tools in
                capturedPrompt = instructions
                #expect(tools?.enabledNames.contains(.manageMemory) == true)
                return AIChatResponse(content: "已收到")
            },
            createNote: { _ in false }
        )
        await atlas.run?.value
        #expect(capturedPrompt.contains("Core v4 note"))
        #expect(capturedPrompt.contains("始终使用简洁中文回答用户问题"))
        #expect(capturedPrompt.contains("User timezone is Asia/Shanghai"))
        #expect(capturedPrompt.contains("Completed release checklist review"))
        #expect(atlas.turns.last?.recalledMemories.count == 3)

        // Update + forget round-trip.
        let botEntry = try #require(atlas.bot?.memoryEntries.first { $0.scope == .bot })
        let updated = await orbit.executeBotTool(
            .manageMemory,
            input: #"{"action":"update","id":"\#(botEntry.shortID)","content":"Prefer concise Chinese bullet points"}"#,
            caller: atlas
        )
        #expect(!updated.failed)
        #expect(atlas.bot?.memoryEntries.first { $0.id == botEntry.id }?.content == "Prefer concise Chinese bullet points")

        // Persistence round-trip through normalized relational SQLite v5.
        orbit.flushPendingChanges()
        var verifyDB: OpaquePointer?
        try #require(sqlite3_open_v2(dbURL.path, &verifyDB, SQLITE_OPEN_READONLY, nil) == SQLITE_OK)
        defer { sqlite3_close(verifyDB) }
        func scalarInt(_ sql: String) throws -> Int {
            var stmt: OpaquePointer?
            try #require(sqlite3_prepare_v2(verifyDB, sql, -1, &stmt, nil) == SQLITE_OK)
            defer { sqlite3_finalize(stmt) }
            try #require(sqlite3_step(stmt) == SQLITE_ROW)
            return Int(sqlite3_column_int64(stmt, 0))
        }
        #expect(try scalarInt("PRAGMA user_version") == 6)
        #expect(try scalarInt("SELECT COUNT(*) FROM memories WHERE bot IS NOT NULL") == 2)
        #expect(try scalarInt("SELECT COUNT(*) FROM memories WHERE bot IS NULL AND scope='shared'") == 1)
        #expect(try scalarInt("SELECT COUNT(*) FROM turn_recalled_memories") == 3)
        #expect(try scalarInt("SELECT COUNT(*) FROM sqlite_master WHERE type='table' AND name='bot_skills'") == 1)
        #expect(try scalarInt("SELECT COUNT(*) FROM sqlite_master WHERE type='table' AND name='skills'") == 1)

        let reloaded = AgentChatPlugin(defaults: defaults, storageURL: dbURL, isOrbit: true)
        #expect(!reloaded.storageFailed)
        #expect(reloaded.sharedMemories.count == 1)
        let reloadedAtlas = try #require(reloaded.sessions.first { $0.name == "Atlas" })
        #expect(reloadedAtlas.bot?.memoryEntries.count == 2)
        #expect(reloadedAtlas.turns.last?.recalledMemories.count == 3)

        // Private Mode blocks writes, hides shared/daily memories, and rejects unauthorized memory tool calls.
        reloaded.setPrivateMode(true, for: reloadedAtlas)
        #expect(reloaded.rememberMemory("secret", scope: .bot, for: reloadedAtlas) == nil)
        let blockedWrite = await reloaded.executeBotTool(
            .manageMemory,
            input: #"{"action":"remember","scope":"shared","content":"leak"}"#,
            caller: reloadedAtlas
        )
        #expect(blockedWrite.failed)
        #expect(reloaded.sharedMemories.count == 1)

        var privatePrompt = ""
        reloadedAtlas.model = model
        reloadedAtlas.draft = "private question"
        reloadedAtlas.send(
            locale: AppLanguage.english.locale,
            allowsBotManagement: true,
            sharedMemories: reloaded.sharedMemories,
            complete: { _, instructions, _, tools in
                privatePrompt = instructions
                #expect(tools?.allowsMemory == false)
                let bad = try AIChatTools.Call(
                    id: "priv-mem",
                    name: AIChatTools.Name.manageMemory.rawValue,
                    arguments: ["input": #"{"action":"remember","content":"leak"}"#]
                )
                return AIChatResponse(content: "", toolCalls: [bad])
            },
            createNote: { _ in false }
        )
        await reloadedAtlas.run?.value
        #expect(!privatePrompt.contains("Asia/Shanghai"))
        #expect(!privatePrompt.contains("Completed release checklist review"))
        #expect(reloadedAtlas.turns.last?.recalledMemories.isEmpty == true)
        #expect(reloadedAtlas.turns.last?.failure == .request)

        // One-click forget removes the targeted shared memory entry.
        let sharedID = try #require(reloaded.sharedMemories.first?.id)
        #expect(reloaded.forgetMemory(id: sharedID, scope: .shared, for: reloadedAtlas))
        #expect(reloaded.sharedMemories.isEmpty)

        // Luma strictly rejects manage_memory.
        let luma = AgentChatSession(model: model)
        luma.draft = "Hi"
        luma.send(locale: AppLanguage.english.locale, complete: { _, _, _, tools in
            #expect(tools?.allowsMemory == false)
            let call = try AIChatTools.Call(
                id: "luma-mem",
                name: AIChatTools.Name.manageMemory.rawValue,
                arguments: ["input": #"{"action":"remember","content":"no"}"#]
            )
            return AIChatResponse(content: "", toolCalls: [call])
        }, createNote: { _ in false })
        await luma.run?.value
        #expect(luma.turns.last?.failure == .request)
    }

    @Test
    func orbitDatabaseMigratesIntermediateV5AndLumaV5ToV6Losslessly() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("orbit-v5-v6-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        // Seed an intermediate Orbit v5 database storing memories, skills, and citations in legacy BLOB columns/tables.
        let orbitDBURL = dir.appendingPathComponent("bots.sqlite")
        var rawDB: OpaquePointer?
        try #require(sqlite3_open(orbitDBURL.path, &rawDB) == SQLITE_OK)
        let botID = UUID()
        let turnID = UUID()
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let botMemory = OrbitMemoryEntry(
            scope: .bot, category: .preference, content: "Legacy v5 bot memory", tags: ["pref"],
            source: .user, createdAt: now, updatedAt: now
        )
        let dailyMemory = OrbitMemoryEntry(
            scope: .daily, category: .taskLog, content: "Legacy v5 daily log", tags: [],
            source: .auto, createdAt: now, updatedAt: now, dayKey: "2026-12-28"
        )
        let sharedMemory = OrbitMemoryEntry(
            scope: .shared, category: .fact, content: "Legacy v5 shared memory", tags: ["shared"],
            source: .user, createdAt: now, updatedAt: now
        )
        let cited = OrbitRecalledMemory(id: botMemory.id, scope: .bot, content: botMemory.content)
        let encoder = PropertyListEncoder()
        let skillsBlob = try encoder.encode(["summarize"])
        let memoriesBlob = try encoder.encode([botMemory, dailyMemory])
        let sharedBlob = try encoder.encode(sharedMemory)
        let recalledBlob = try encoder.encode([cited])

        let intermediateSQL = """
        CREATE TABLE state (id INTEGER PRIMARY KEY CHECK(id=1), selected TEXT NOT NULL, revision TEXT NOT NULL, pinned_bot TEXT);
        CREATE TABLE bots (
            id TEXT PRIMARY KEY, position INTEGER NOT NULL, archived INTEGER NOT NULL, name TEXT NOT NULL,
            avatar TEXT NOT NULL, instructions TEXT NOT NULL, memory TEXT, routine BLOB, model BLOB,
            draft TEXT NOT NULL, attachment BLOB, steps BLOB, effort TEXT, thinking_disabled INTEGER NOT NULL,
            context_limit INTEGER, permission TEXT NOT NULL, group_name TEXT, hidden INTEGER NOT NULL DEFAULT 0,
            skills BLOB, memory_entries BLOB, auto_memory INTEGER NOT NULL DEFAULT 1,
            uses_shared_memory INTEGER NOT NULL DEFAULT 1, private_mode INTEGER NOT NULL DEFAULT 0
        );
        CREATE TABLE groups (name TEXT PRIMARY KEY, position INTEGER NOT NULL);
        CREATE TABLE skills (name TEXT PRIMARY KEY, instructions TEXT NOT NULL, updated REAL NOT NULL);
        CREATE TABLE shared_memories (id TEXT PRIMARY KEY, entry BLOB NOT NULL);
        CREATE TABLE avatars (bot TEXT PRIMARY KEY REFERENCES bots(id) ON DELETE CASCADE, image BLOB NOT NULL);
        CREATE TABLE turns (
            bot TEXT NOT NULL REFERENCES bots(id) ON DELETE CASCADE, position INTEGER NOT NULL, id TEXT NOT NULL,
            question TEXT NOT NULL, answer TEXT, attachment BLOB, started REAL NOT NULL, finished REAL,
            results BLOB, failure TEXT, recalled_memories BLOB, PRIMARY KEY(bot, position)
        );
        INSERT INTO state VALUES (1, '\(botID.uuidString)', 'rev-v5-blob', '\(botID.uuidString)');
        INSERT INTO skills VALUES ('summarize', 'Keep replies brief', \(now.timeIntervalSinceReferenceDate));
        PRAGMA user_version=5;
        """
        try #require(sqlite3_exec(rawDB, intermediateSQL, nil, nil, nil) == SQLITE_OK)

        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        func bindBlob(_ stmt: OpaquePointer?, _ index: Int32, _ data: Data) {
            data.withUnsafeBytes {
                _ = sqlite3_bind_blob(stmt, index, $0.baseAddress, Int32(data.count), transient)
            }
        }
        var insertBot: OpaquePointer?
        try #require(sqlite3_prepare_v2(
            rawDB,
            "INSERT INTO bots VALUES (?, 0, 0, 'LegacyBot', 'star', 'Help', 'Core note', NULL, NULL, '', NULL, NULL, NULL, 0, NULL, 'askEveryTime', NULL, 0, ?, ?, 1, 1, 0)",
            -1, &insertBot, nil
        ) == SQLITE_OK)
        sqlite3_bind_text(insertBot, 1, botID.uuidString, Int32(botID.uuidString.utf8.count), transient)
        bindBlob(insertBot, 2, skillsBlob)
        bindBlob(insertBot, 3, memoriesBlob)
        try #require(sqlite3_step(insertBot) == SQLITE_DONE)
        sqlite3_finalize(insertBot)

        var insertShared: OpaquePointer?
        try #require(sqlite3_prepare_v2(rawDB, "INSERT INTO shared_memories VALUES (?, ?)", -1, &insertShared, nil) == SQLITE_OK)
        sqlite3_bind_text(insertShared, 1, sharedMemory.id.uuidString, Int32(sharedMemory.id.uuidString.utf8.count), transient)
        bindBlob(insertShared, 2, sharedBlob)
        try #require(sqlite3_step(insertShared) == SQLITE_DONE)
        sqlite3_finalize(insertShared)

        var insertTurn: OpaquePointer?
        try #require(sqlite3_prepare_v2(
            rawDB,
            "INSERT INTO turns VALUES (?, 0, ?, 'Hello', 'World', NULL, ?, ?, NULL, NULL, ?)",
            -1, &insertTurn, nil
        ) == SQLITE_OK)
        sqlite3_bind_text(insertTurn, 1, botID.uuidString, Int32(botID.uuidString.utf8.count), transient)
        sqlite3_bind_text(insertTurn, 2, turnID.uuidString, Int32(turnID.uuidString.utf8.count), transient)
        sqlite3_bind_double(insertTurn, 3, now.timeIntervalSinceReferenceDate)
        sqlite3_bind_double(insertTurn, 4, now.timeIntervalSinceReferenceDate)
        bindBlob(insertTurn, 5, recalledBlob)
        try #require(sqlite3_step(insertTurn) == SQLITE_DONE)
        sqlite3_finalize(insertTurn)
        sqlite3_close(rawDB)

        let orbit = AgentChatPlugin(defaults: defaults, storageURL: orbitDBURL, isOrbit: true)
        #expect(!orbit.storageFailed)
        let migratedBot = try #require(orbit.sessions.first { $0.id == botID })
        #expect(migratedBot.name == "LegacyBot")
        #expect(migratedBot.bot?.skillNames == ["summarize"])
        #expect(migratedBot.bot?.memoryEntries.contains { $0.content == "Legacy v5 bot memory" && $0.scope == .bot } == true)
        #expect(migratedBot.bot?.memoryEntries.contains { $0.content == "Legacy v5 daily log" && $0.scope == .daily } == true)
        #expect(orbit.sharedMemories.contains { $0.content == "Legacy v5 shared memory" && $0.scope == .shared })
        #expect(migratedBot.turns.first?.recalledMemories == [cited])

        // Confirm subsequent saves succeed against v6 and legacy table is removed.
        #expect(orbit.configure(migratedBot, name: "LegacyBot", bot: migratedBot.bot ?? OrbitBot()))
        orbit.flushPendingChanges()
        #expect(!orbit.storageFailed)

        var checkDB: OpaquePointer?
        try #require(sqlite3_open_v2(orbitDBURL.path, &checkDB, SQLITE_OPEN_READONLY, nil) == SQLITE_OK)
        defer { sqlite3_close(checkDB) }
        func scalarInt(_ db: OpaquePointer?, _ sql: String) throws -> Int {
            var stmt: OpaquePointer?
            try #require(sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK)
            defer { sqlite3_finalize(stmt) }
            try #require(sqlite3_step(stmt) == SQLITE_ROW)
            return Int(sqlite3_column_int64(stmt, 0))
        }
        #expect(try scalarInt(checkDB, "PRAGMA user_version") == 6)
        #expect(try scalarInt(checkDB, "SELECT COUNT(*) FROM sqlite_master WHERE type='table' AND name='shared_memories'") == 0)
        #expect(try scalarInt(checkDB, "SELECT COUNT(*) FROM bot_skills") == 1)
        #expect(try scalarInt(checkDB, "SELECT COUNT(*) FROM memories WHERE bot IS NOT NULL") == 2)
        #expect(try scalarInt(checkDB, "SELECT COUNT(*) FROM memories WHERE bot IS NULL AND scope='shared'") == 1)
        #expect(try scalarInt(checkDB, "SELECT COUNT(*) FROM turn_recalled_memories") == 1)

        // Verify normalized Luma v5 database also upgrades cleanly to v6 preserving projects and automations.
        let lumaDBURL = dir.appendingPathComponent("sessions.sqlite")
        var lumaRaw: OpaquePointer?
        try #require(sqlite3_open(lumaDBURL.path, &lumaRaw) == SQLITE_OK)
        let sessionID = UUID()
        let autoID = UUID()
        let lumaV5SQL = """
        CREATE TABLE state (id INTEGER PRIMARY KEY CHECK(id=1), selected TEXT NOT NULL, revision TEXT NOT NULL, pinned_bot TEXT);
        CREATE TABLE bots (
            id TEXT PRIMARY KEY, position INTEGER NOT NULL, archived INTEGER NOT NULL, name TEXT NOT NULL,
            avatar TEXT NOT NULL, instructions TEXT NOT NULL, memory TEXT, routine BLOB, model BLOB,
            draft TEXT NOT NULL, attachment BLOB, steps BLOB, effort TEXT, thinking_disabled INTEGER NOT NULL,
            context_limit INTEGER, permission TEXT NOT NULL, group_name TEXT, hidden INTEGER NOT NULL DEFAULT 0,
            auto_memory INTEGER NOT NULL DEFAULT 1, uses_shared_memory INTEGER NOT NULL DEFAULT 1,
            private_mode INTEGER NOT NULL DEFAULT 0, project_url TEXT
        );
        CREATE TABLE groups (name TEXT PRIMARY KEY, position INTEGER NOT NULL);
        CREATE TABLE skills (name TEXT PRIMARY KEY, instructions TEXT NOT NULL, updated REAL NOT NULL);
        CREATE TABLE bot_skills (bot TEXT NOT NULL, position INTEGER NOT NULL, skill_name TEXT NOT NULL, PRIMARY KEY(bot, position));
        CREATE TABLE memories (id TEXT PRIMARY KEY, bot TEXT, scope TEXT NOT NULL, category TEXT NOT NULL, content TEXT NOT NULL, tags TEXT NOT NULL, source TEXT NOT NULL, created REAL NOT NULL, updated REAL NOT NULL, last_recalled REAL, day_key TEXT);
        CREATE TABLE turn_recalled_memories (bot TEXT NOT NULL, turn_id TEXT NOT NULL, position INTEGER NOT NULL, memory_id TEXT NOT NULL, scope TEXT NOT NULL, content TEXT NOT NULL, PRIMARY KEY(bot, turn_id, position));
        CREATE TABLE projects (position INTEGER PRIMARY KEY, path TEXT NOT NULL);
        CREATE TABLE automations (id TEXT PRIMARY KEY, position INTEGER NOT NULL, name TEXT NOT NULL, prompt TEXT NOT NULL, schedule_kind TEXT NOT NULL, schedule_data TEXT NOT NULL, enabled INTEGER NOT NULL, model BLOB, permission TEXT NOT NULL, session_id TEXT, next_run REAL, last_run REAL);
        CREATE TABLE avatars (bot TEXT PRIMARY KEY REFERENCES bots(id) ON DELETE CASCADE, image BLOB NOT NULL);
        CREATE TABLE turns (bot TEXT NOT NULL REFERENCES bots(id) ON DELETE CASCADE, position INTEGER NOT NULL, id TEXT NOT NULL, question TEXT NOT NULL, answer TEXT, attachment BLOB, started REAL NOT NULL, finished REAL, results BLOB, failure TEXT, PRIMARY KEY(bot, position));
        INSERT INTO state VALUES (1, '\(sessionID.uuidString)', 'rev-luma-v5', NULL);
        INSERT INTO bots VALUES ('\(sessionID.uuidString)', 0, 0, 'LumaChat', 'star', '', NULL, NULL, NULL, '', NULL, NULL, NULL, 0, NULL, 'askEveryTime', NULL, 0, 1, 1, 0, '/tmp/demo');
        INSERT INTO projects VALUES (0, '/tmp/demo');
        INSERT INTO automations VALUES ('\(autoID.uuidString)', 0, 'Digest', 'Summarize', 'daily', '9:0', 1, NULL, 'askEveryTime', NULL, NULL, NULL);
        PRAGMA user_version=5;
        """
        try #require(sqlite3_exec(lumaRaw, lumaV5SQL, nil, nil, nil) == SQLITE_OK)
        sqlite3_close(lumaRaw)

        let lumaSuite = UUID().uuidString
        let lumaDefaults = try #require(UserDefaults(suiteName: lumaSuite))
        defer { lumaDefaults.removePersistentDomain(forName: lumaSuite) }
        let luma = AgentChatPlugin(defaults: lumaDefaults, storageURL: lumaDBURL, isOrbit: false)
        #expect(!luma.storageFailed)
        #expect(luma.sessions.first?.name == "LumaChat")
        #expect(luma.projects.map(\.path) == ["/tmp/demo"])
        #expect(luma.automations.first?.name == "Digest")
        var lumaCheck: OpaquePointer?
        try #require(sqlite3_open_v2(lumaDBURL.path, &lumaCheck, SQLITE_OPEN_READONLY, nil) == SQLITE_OK)
        defer { sqlite3_close(lumaCheck) }
        #expect(try scalarInt(lumaCheck, "PRAGMA user_version") == 6)
    }

    @Test
    func orbitRoutineSupportsOnceIntervalDailyWeeklyAndTriggerNow() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("orbit-routines-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let dbURL = dir.appendingPathComponent("bots.sqlite")
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(secondsFromGMT: 0))
        let base = try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: 28, hour: 8, minute: 0)))
        let timeOfDay = try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: 28, hour: 9, minute: 30)))

        // Build all 4 structured schedule types via OrbitEditor.buildRoutine.
        let once = try #require(OrbitEditor.buildRoutine(
            enabled: true, input: "One-time ping", kind: .once, onceDate: base.addingTimeInterval(600),
            intervalMinutes: 15, timeOfDay: timeOfDay, weekdays: [2], now: base, calendar: calendar
        ))
        let interval = try #require(OrbitEditor.buildRoutine(
            enabled: true, input: "Check build", kind: .interval, onceDate: base,
            intervalMinutes: 15, timeOfDay: timeOfDay, weekdays: [2], now: base, calendar: calendar
        ))
        let daily = try #require(OrbitEditor.buildRoutine(
            enabled: true, input: "Morning brief", kind: .daily, onceDate: base,
            intervalMinutes: 15, timeOfDay: timeOfDay, weekdays: [2], now: base, calendar: calendar
        ))
        let weekly = try #require(OrbitEditor.buildRoutine(
            enabled: true, input: "Weekly review", kind: .weekly, onceDate: base,
            intervalMinutes: 15, timeOfDay: timeOfDay, weekdays: [2, 6], now: base, calendar: calendar
        ))
        #expect(OrbitEditor.buildRoutine(
            enabled: false, input: "Disabled", kind: .daily, onceDate: base,
            intervalMinutes: 15, timeOfDay: timeOfDay, weekdays: [2], now: base, calendar: calendar
        ) == nil)
        #expect(once.effectiveSchedule(calendar: calendar) == .once(base.addingTimeInterval(600)))
        #expect(interval.effectiveSchedule(calendar: calendar) == .intervalMinutes(15))
        #expect(daily.effectiveSchedule(calendar: calendar) == .daily(hour: 9, minute: 30))
        #expect(weekly.effectiveSchedule(calendar: calendar) == .weekly(weekdays: [2, 6], hour: 9, minute: 30))
        #expect(interval.next == base.addingTimeInterval(900))
        #expect(calendar.component(.hour, from: daily.next) == 9)
        #expect(calendar.component(.minute, from: daily.next) == 30)

        // Legacy PropertyList without 'schedule' field decodes cleanly via effectiveSchedule().
        let legacyPlist = try PropertyListSerialization.data(
            fromPropertyList: ["input": "Legacy daily", "next": timeOfDay, "daily": true],
            format: .binary, options: 0
        )
        let decodedLegacy = try PropertyListDecoder().decode(OrbitBot.Routine.self, from: legacyPlist)
        #expect(decodedLegacy.schedule == nil)
        #expect(decodedLegacy.effectiveSchedule(calendar: calendar) == .daily(hour: 9, minute: 30))

        // Verify interval and weekly routines advance cleanly in runDue and persist across SQLite v6 reload.
        let orbit = AgentChatPlugin(defaults: defaults, storageURL: dbURL, isOrbit: true)
        orbit.options.enabled = true
        var fired: [String] = []
        orbit.onRoutine = { _, input in fired.append(input) }

        let bot = orbit.selected
        orbit.configure(bot, name: "Scheduler", bot: OrbitBot(routine: interval))
        let due = interval.next
        orbit.runDue(at: due)
        orbit.runDue(at: due)
        #expect(fired == ["Check build"])
        #expect(try #require(bot.bot?.routine?.next) > due)

        orbit.configure(bot, name: "Scheduler", bot: OrbitBot(routine: weekly))
        orbit.flushPendingChanges()
        let reloaded = AgentChatPlugin(defaults: defaults, storageURL: dbURL, isOrbit: true)
        reloaded.options.enabled = true
        let reloadedBot = try #require(reloaded.sessions.first { $0.name == "Scheduler" })
        #expect(reloadedBot.bot?.routine?.effectiveSchedule(calendar: calendar) == .weekly(weekdays: [2, 6], hour: 9, minute: 30))

        var manual: [String] = []
        reloaded.onRoutine = { _, input in manual.append(input) }
        reloadedBot.draft = "unsent draft"
        #expect(!reloaded.triggerRoutineNow(for: reloadedBot, input: "Run now"))
        reloadedBot.draft = ""
        #expect(!reloaded.triggerRoutineNow(for: reloadedBot, input: "   "))
        #expect(reloaded.triggerRoutineNow(for: reloadedBot, input: "Run now"))
        #expect(manual == ["Run now"])
        reloaded.options.enabled = false
        #expect(!reloaded.triggerRoutineNow(for: reloadedBot, input: "Blocked"))
        reloaded.stopAll()
    }

    @Test
    func orbitEditorSeparatesStreamlinedCreateFromTabbedEditAndRoutineControls() async throws {
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let orbit = AgentChatPlugin(defaults: defaults, isOrbit: true)
        let releaseAccessibility = EnhancedAccessibilityTestScope.acquire()
        defer { releaseAccessibility() }

        func renderStrings(for chat: AgentChatSession) async -> [String] {
            let host = NSHostingView(
                rootView: OrbitEditor(chat: chat, plugin: orbit, dismiss: {})
                    .environment(\.locale, AppLanguage.simplifiedChinese.locale)
                    .frame(width: 560, height: 520)
            )
            let panel = NSPanel(
                contentRect: CGRect(x: -100_000, y: 0, width: 560, height: 520),
                styleMask: .borderless, backing: .buffered, defer: false
            )
            panel.isReleasedWhenClosed = false
            panel.contentView = host
            defer { panel.contentView = nil; panel.close() }
            for _ in 0..<4 {
                host.layoutSubtreeIfNeeded()
                await Task.yield()
            }
            return Self.collectAccessibilityStrings(from: host)
        }

        // Create New Bot screen stays minimal without memory/skills/routine clutter.
        orbit.newBot(model: nil)
        let createStrings = await renderStrings(for: orbit.selected)
        #expect(createStrings.contains { $0.contains("新建 Bot") })
        #expect(createStrings.contains { $0 == "创建" })
        #expect(createStrings.contains { $0.contains("名称") })
        #expect(!createStrings.contains { $0.contains("启用定时任务") })
        #expect(!createStrings.contains { $0.contains("长期记忆") })
        #expect(!createStrings.contains { $0.contains("共享技能") })

        // Edit Existing Bot screen exposes the 3 structured tabs and Save action.
        orbit.selectSession(at: 0)
        let editStrings = await renderStrings(for: orbit.selected)
        #expect(editStrings.contains { $0 == "基本信息" })
        #expect(editStrings.contains { $0 == "记忆与技能" })
        #expect(editStrings.contains { $0 == "定时任务" })
        #expect(editStrings.contains { $0 == "保存" })
    }
}
