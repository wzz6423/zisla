import AppKit
import CoreGraphics
import ImageIO
import SwiftUI
import Testing
import UniformTypeIdentifiers
@testable import Zisla

@Suite(.serialized)
@MainActor
struct AgentChatStreamingPerfTests {
    private static func makePNG(width: Int, height: Int, color: CGColor = CGColor(red: 0.2, green: 0.5, blue: 0.9, alpha: 1)) throws -> Data {
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let context = try #require(CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        context.setFillColor(color)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        let image = try #require(context.makeImage())
        let data = NSMutableData()
        let destination = try #require(CGImageDestinationCreateWithData(
            data as CFMutableData,
            UTType.png.identifier as CFString,
            1,
            nil
        ))
        CGImageDestinationAddImage(destination, image, nil)
        #expect(CGImageDestinationFinalize(destination))
        return data as Data
    }

    @Test
    func streamingMarkdownPrefixesDoNotEvictCompletedTurns() {
        AgentChatMarkdown.clearRenderCache()
        let completed = "# Completed Turn\n\nThis turn should stay cached across streaming ticks."
        let first = AgentChatMarkdown.attributedString(from: completed, colorScheme: .dark)
        let second = AgentChatMarkdown.attributedString(from: completed, colorScheme: .dark)
        #expect(first === second)
        #expect(AgentChatMarkdown.cacheHits == 1)

        // Exceed the 128-entry NSCache limit with throwaway streaming prefixes.
        for tick in 1...140 {
            let prefix = "Streaming chunk \(tick) " + String(repeating: "a", count: tick)
            _ = AgentChatMarkdown.attributedString(from: prefix, colorScheme: .dark, cacheResult: false)
        }

        let afterStreaming = AgentChatMarkdown.attributedString(from: completed, colorScheme: .dark)
        #expect(afterStreaming === first)
        #expect(AgentChatMarkdown.cacheHits == 2)
    }

    @Test
    func streamingMarkdownStillReadsExistingCacheEntries() {
        AgentChatMarkdown.clearRenderCache()
        let source = "Already cached text"
        let cached = AgentChatMarkdown.attributedString(from: source, colorScheme: .light)
        let hit = AgentChatMarkdown.attributedString(from: source, colorScheme: .light, cacheResult: false)
        #expect(hit === cached)
        #expect(AgentChatMarkdown.cacheHits == 1)
    }

    @Test
    func orbitAvatarCachesPixelSizeByContentAndRejectsInvalidData() throws {
        OrbitAvatar.clearPixelSizeCache()
        let firstImage = try Self.makePNG(width: 24, height: 16)
        let secondImage = try Self.makePNG(width: 32, height: 18)

        #expect(OrbitAvatar.pixelSize(of: firstImage) == CGSize(width: 24, height: 16))
        #expect(OrbitAvatar.pixelSizeDecodeCount == 1)

        #expect(OrbitAvatar.pixelSize(of: Data(firstImage)) == CGSize(width: 24, height: 16))
        #expect(OrbitAvatar.pixelSizeDecodeCount == 1)

        #expect(OrbitAvatar.pixelSize(of: secondImage) == CGSize(width: 32, height: 18))
        #expect(OrbitAvatar.pixelSizeDecodeCount == 2)

        #expect(OrbitAvatar.pixelSize(of: Data([0x00, 0x01, 0x02, 0x03])) == nil)
        #expect(OrbitAvatar.pixelSizeDecodeCount == 3)
    }

    @Test
    func plainTextSelectableBubbleSkipsRepeatedStyleLayoutAndUpdates() {
        let initial = AgentChatSelectableText(text: AttributedString("Hello"), selectedText: .constant(""))
        let view = NSTextView(frame: .zero)
        let coordinator = initial.makeCoordinator()

        initial.updateView(view, colorScheme: .dark, coordinator: coordinator)
        let firstSize = initial.measure(proposedWidth: 260, colorScheme: .dark, coordinator: coordinator)
        #expect(coordinator.plainStyleCount == 1)
        #expect(coordinator.measureCount == 1)
        #expect(coordinator.textUpdateCount == 1)

        let repeated = AgentChatSelectableText(text: AttributedString("Hello"), selectedText: .constant(""))
        repeated.updateView(view, colorScheme: .dark, coordinator: coordinator)
        let secondSize = repeated.measure(proposedWidth: 260, colorScheme: .dark, coordinator: coordinator)
        #expect(secondSize == firstSize)
        #expect(coordinator.plainStyleCount == 1)
        #expect(coordinator.measureCount == 1)
        #expect(coordinator.textUpdateCount == 1)

        // Changing width invalidates only layout measurement, not styling or textStorage updates.
        _ = repeated.measure(proposedWidth: 180, colorScheme: .dark, coordinator: coordinator)
        #expect(coordinator.plainStyleCount == 1)
        #expect(coordinator.measureCount == 2)
        #expect(coordinator.textUpdateCount == 1)

        // Changing text content invalidates style, layout, and textStorage.
        let changedText = AgentChatSelectableText(text: AttributedString("Hello again"), selectedText: .constant(""))
        changedText.updateView(view, colorScheme: .dark, coordinator: coordinator)
        _ = changedText.measure(proposedWidth: 180, colorScheme: .dark, coordinator: coordinator)
        #expect(coordinator.plainStyleCount == 2)
        #expect(coordinator.measureCount == 3)
        #expect(coordinator.textUpdateCount == 2)

        // Changing only attributes on identical characters still invalidates the cache.
        var linked = AttributedString("Hello again")
        linked.link = URL(string: "https://example.com")
        let changedAttributes = AgentChatSelectableText(text: linked, selectedText: .constant(""))
        changedAttributes.updateView(view, colorScheme: .dark, coordinator: coordinator)
        _ = changedAttributes.measure(proposedWidth: 180, colorScheme: .dark, coordinator: coordinator)
        #expect(coordinator.plainStyleCount == 3)
        #expect(coordinator.measureCount == 4)
        #expect(coordinator.textUpdateCount == 3)

        // Changing colorScheme invalidates style, layout, and textStorage for unstyled runs.
        let changedScheme = AgentChatSelectableText(text: AttributedString("Hello again"), selectedText: .constant(""))
        changedScheme.updateView(view, colorScheme: .light, coordinator: coordinator)
        _ = changedScheme.measure(proposedWidth: 180, colorScheme: .light, coordinator: coordinator)
        #expect(coordinator.plainStyleCount == 4)
        #expect(coordinator.measureCount == 5)
        #expect(coordinator.textUpdateCount == 4)
    }

    @Test
    func plainTextMeasureBeforeUpdateDoesNotPoisonCachedState() {
        let initial = AgentChatSelectableText(text: AttributedString("First"), selectedText: .constant(""))
        let view = NSTextView(frame: .zero)
        let coordinator = initial.makeCoordinator()

        initial.updateView(view, colorScheme: .dark, coordinator: coordinator)
        let firstSize = initial.measure(proposedWidth: 240, colorScheme: .dark, coordinator: coordinator)

        let next = AgentChatSelectableText(text: AttributedString("First\nSecond line"), selectedText: .constant(""))
        let nextSizeBeforeUpdate = next.measure(proposedWidth: 240, colorScheme: .dark, coordinator: coordinator)
        #expect(nextSizeBeforeUpdate.height > firstSize.height)

        // The previous text's cached measurement must still match `initial` until `updateView` runs.
        let repeatedInitial = initial.measure(proposedWidth: 240, colorScheme: .dark, coordinator: coordinator)
        #expect(repeatedInitial == firstSize)

        next.updateView(view, colorScheme: .dark, coordinator: coordinator)
        let nextSizeAfterUpdate = next.measure(proposedWidth: 240, colorScheme: .dark, coordinator: coordinator)
        #expect(nextSizeAfterUpdate == nextSizeBeforeUpdate)
        let measureCountAfterFirstNextLayout = coordinator.measureCount
        #expect(next.measure(proposedWidth: 240, colorScheme: .dark, coordinator: coordinator) == nextSizeBeforeUpdate)
        #expect(coordinator.measureCount == measureCountAfterFirstNextLayout)
    }

    @Test
    func streamingAgentChatAnswerDoesNotEvictCompletedTurns() {
        AgentChatMarkdown.clearRenderCache()
        let completed = "# Saved Turn\n\nKeep me warm."
        let first = AgentChatMarkdown.attributedString(from: completed, colorScheme: .dark)
        #expect(AgentChatMarkdown.cacheHits == 0)

        for tick in 1...140 {
            let view = AgentChatAnswer(
                answer: "Streaming answer \(tick) " + String(repeating: "x", count: tick),
                isStreaming: true
            )
            let host = NSHostingView(rootView: view.environment(\.colorScheme, .dark))
            host.frame = NSRect(x: 0, y: 0, width: 320, height: 120)
            host.layoutSubtreeIfNeeded()
        }

        let after = AgentChatMarkdown.attributedString(from: completed, colorScheme: .dark)
        #expect(after === first)
        #expect(AgentChatMarkdown.cacheHits == 1)
    }
}
