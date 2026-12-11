import AppKit
import SwiftUI
import Testing
import UniformTypeIdentifiers
import ZislaKit
@testable import Zisla

@MainActor
@Suite(.serialized)
struct ImageWatermarkControlsTests {
    @Test
    func switchingAndRebuildingControlsPreservesBothContentDrafts() async throws {
        let fixture = Fixture()
        defer { fixture.close() }
        await fixture.layout()
        let image = URL(fileURLWithPath: "/watermark.tiff")
        fixture.model.draft.imageURL = image
        fixture.model.draft.type = .image
        await fixture.layout()
        #expect(fixture.model.options.content == .image(image))

        fixture.model.mounted = false
        await fixture.layout()
        fixture.model.mounted = true
        await fixture.layout()
        fixture.model.draft.type = .text
        await fixture.layout()
        #expect(fixture.model.options.content == .text("Retained confidential text"))

        fixture.model.mounted = false
        await fixture.layout()
        fixture.model.mounted = true
        await fixture.layout()
        fixture.model.draft.type = .image
        await fixture.layout()
        #expect(fixture.model.options.content == .image(image))
        #expect(fixture.model.draft.text == "Retained confidential text")
    }

    @Test
    func selectingImageWithoutAFileKeepsProcessingInvalid() async {
        let fixture = Fixture()
        defer { fixture.close() }
        await fixture.layout()
        fixture.model.draft.type = .image
        await fixture.layout()
        #expect(fixture.model.options.content == .text(""))
        #expect(!fixture.model.options.isValid)
        fixture.model.draft.type = .text
        await fixture.layout()
        #expect(fixture.model.options.content == .text("Retained confidential text"))
        #expect(fixture.model.options.isValid)
    }

    @Test
    func pdfImageSelectionRetainsSystemImageFormatsWhileImageToolsKeepTheirSupportedList() {
        let options = Binding.constant(ImageWatermarkOptions(content: .text("Zisla")))
        let imageControls = ImageWatermarkControls(options: options)
        let pdfControls = ImageWatermarkControls(options: options, imageContentTypes: [.image])
        #expect(pdfControls.imageContentTypes == [.image])
        #expect([UTType.tiff, .gif, .bmp].allSatisfy { type in pdfControls.imageContentTypes.contains { type.conforms(to: $0) } })
        let expected = ImageProcessingService.supportedExtensions.sorted().compactMap { UTType(filenameExtension: $0) }
        #expect(imageControls.imageContentTypes == expected)
        #expect(!imageControls.imageContentTypes.contains(.tiff))
    }

    @Test
    func draftsInitializeFromTheCurrentWatermarkContent() {
        let text = ImageWatermarkControls.Draft(content: .text("Existing text"))
        #expect(text.type == .text && text.text == "Existing text" && text.imageURL == nil)
        let url = URL(fileURLWithPath: "/existing.png")
        let image = ImageWatermarkControls.Draft(content: .image(url))
        #expect(image.type == .image && image.text.isEmpty && image.imageURL == url)
    }

    private final class Model: ObservableObject {
        @Published var options = ImageWatermarkOptions(content: .text("Retained confidential text"))
        @Published var mounted = true
        let draft = ImageWatermarkControls.Draft(content: .text("Retained confidential text"))
    }

    private struct Host: View {
        @ObservedObject var model: Model

        var body: some View {
            if model.mounted {
                ImageWatermarkControls(options: $model.options, draft: model.draft, imageContentTypes: [.image])
            } else {
                Color.clear
            }
        }
    }

    @MainActor
    private final class Fixture {
        let model = Model()
        let window: NSPanel
        let host: NSHostingView<Host>

        init() {
            window = NSPanel(contentRect: CGRect(x: -100_000, y: -100_000, width: 700, height: 700),
                             styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            host = NSHostingView(rootView: Host(model: model))
            host.sizingOptions = []
            window.contentView = host
        }

        func layout() async {
            for _ in 0..<12 {
                host.layoutSubtreeIfNeeded()
                await withCheckedContinuation { continuation in DispatchQueue.main.async { continuation.resume() } }
            }
        }

        func close() {
            window.contentView = nil
            window.close()
        }
    }
}
