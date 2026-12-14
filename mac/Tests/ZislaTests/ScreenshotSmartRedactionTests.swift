import AppKit
import Testing
import Vision

@testable import Zisla

@MainActor
struct ScreenshotSmartRedactionTests {
    @Test
    func detectsSelectedSensitivePatternsAndRejectsInvalidCardNumbers() {
        let text = "Email user@example.com\nCard 4111 1111 1111 1111\nIP 192.168.4.22\nWeb https://example.org/docs\nKey ghp_abcdefghijklmnopqrstuvwxyz12\nPhone +1 (415) 555-2671\nInvalid 4111 1111 1111 1112"
        let matches = ScreenshotSmartRedaction.matches(in: text, categories: Set(ScreenshotRedactionCategory.allCases))
        let source = text as NSString

        #expect(matches.map(\.category) == [.email, .paymentCard, .ipAddress, .webAddress, .accessKey, .phone])
        #expect(matches.map { source.substring(with: $0.range) } == [
            "user@example.com", "4111 1111 1111 1111", "192.168.4.22", "https://example.org/docs", "ghp_abcdefghijklmnopqrstuvwxyz12", "+1 (415) 555-2671",
        ])
        #expect(matches.allSatisfy { $0.range.length > 0 })

        let splitTokens = "Contact user@example. com Key: sk-abcdef ghij klmnopqrstuvwxyz123456"
        let splitMatches = ScreenshotSmartRedaction.matches(in: splitTokens, categories: [.email, .accessKey])
        let splitSource = splitTokens as NSString
        #expect(splitMatches.map(\.category) == [.email, .accessKey])
        #expect(splitMatches.map { splitSource.substring(with: $0.range) } == [
            "user@example. com", "sk-abcdef ghij klmnopqrstuvwxyz123456",
        ])
        let mixedCaseTail = "sk-abcdefghijklmnopqrstuvwxyz Wxyz\nPublic note"
        let tailMatch = ScreenshotSmartRedaction.matches(in: mixedCaseTail, categories: [.accessKey])
        #expect(tailMatch.count == 1)
        #expect((mixedCaseTail as NSString).substring(with: tailMatch[0].range) == "sk-abcdefghijklmnopqrstuvwxyz Wxyz")
    }

    @Test
    func categorySelectionNeverReturnsAnUnselectedSensitivePattern() {
        let matches = ScreenshotSmartRedaction.matches(
            in: "Email user@example.com and https://example.org/docs",
            categories: [.webAddress]
        )

        #expect(matches.map(\.category) == [.webAddress])
        #expect(ScreenshotSmartRedaction.matches(in: "", categories: Set(ScreenshotRedactionCategory.allCases)).isEmpty)
        #expect(ScreenshotSmartRedaction.matches(in: "user@example.com", categories: []).isEmpty)
        #expect(ScreenshotSmartRedaction.matches(in: "12...34\n1234567890123456", categories: [.phone]).isEmpty)
    }

    @Test
    func localFastRecognitionReturnsOnlyTheSensitiveTextBounds() async throws {
        let (image, emailRect, keyRect) = try fixture()
        let request = VNRecognizeTextRequest()
        let regions = try await ScreenshotSmartRedaction.detect(
            image, imageSize: CGSize(width: image.width, height: image.height),
            categories: [.email, .accessKey], operation: ScreenshotRecognitionOperation(request: request)
        )

        #expect(request.recognitionLevel == .fast)
        #expect(!request.usesLanguageCorrection)
        #expect(regions.count == 2)
        #expect(regions.allSatisfy { CGRect(origin: .zero, size: CGSize(width: image.width, height: image.height)).contains($0) })
        #expect(regions.contains { $0.intersects(emailRect) })
        #expect(regions.contains { $0.intersects(keyRect) })
    }

    @Test
    func cancelledRecognitionReturnsNoRegions() async throws {
        let (image, _, _) = try fixture()
        let operation = ScreenshotRecognitionOperation()
        operation.cancel()

        await #expect(throws: CancellationError.self) {
            try await ScreenshotSmartRedaction.detect(
                image, imageSize: CGSize(width: image.width, height: image.height),
                categories: [.email], operation: operation
            )
        }
    }

    @Test
    func maximumInputDimensionBoundsRecognitionMemory() throws {
        #expect(ScreenshotSmartRedaction.maximumImageDimension == 1600)
        let (image, _, _) = try fixture()
        let thumbnail = ScreenshotSmartRedaction.thumbnail(of: image)
        #expect(thumbnail?.width == 1600 && thumbnail?.height == 400)
        let small = try #require(image.cropping(to: CGRect(x: 0, y: 0, width: 800, height: 300)))
        #expect(ScreenshotSmartRedaction.thumbnail(of: small) === small)
        let narrow = try #require(image.cropping(to: CGRect(x: 0, y: 0, width: image.width, height: 1)))
        #expect(ScreenshotSmartRedaction.thumbnail(of: narrow)?.height == 1)
    }

    private func fixture() throws -> (CGImage, CGRect, CGRect) {
        let width = 2400
        let height = 600
        let bounds = CGRect(x: 0, y: 0, width: width, height: height)
        let context = try #require(CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
        NSColor.white.setFill()
        bounds.fill()
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedSystemFont(ofSize: 52, weight: .regular), .foregroundColor: NSColor.black,
        ]
        let email = "Contact user@example.com"
        let key = "Key: sk-abcdefghijklmnopqrstuvwxyz123456"
        email.draw(at: CGPoint(x: 100, y: 400), withAttributes: attributes)
        key.draw(at: CGPoint(x: 100, y: 250), withAttributes: attributes)
        let emailWidth = (email as NSString).size(withAttributes: attributes).width
        let keyWidth = (key as NSString).size(withAttributes: attributes).width
        return (
            try #require(context.makeImage()),
            CGRect(x: 100, y: CGFloat(height) - 400 - 65, width: emailWidth, height: 65),
            CGRect(x: 100, y: CGFloat(height) - 250 - 65, width: keyWidth, height: 65)
        )
    }
}
