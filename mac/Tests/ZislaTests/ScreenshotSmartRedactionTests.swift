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
    func recognizesOCRSpacingAndPunctuationWithoutDroppingPrefixesOrSuffixes() {
        let lines: [(String, String, ScreenshotRedactionCategory)] = [
            ("Email: ", "redaction. test@example. com", .email),
            ("Phone: ", "+l (202) 555_0147", .phone),
            ("Phone: ", "+1 1202) 555_0147", .phone),
            ("Phone: ", "+1 (202) 555–0147", .phone),
            ("Website: ", "https: //example. org/debug", .webAddress),
            ("Fake ", "API key: api key-DEBUG_ONLY_1234567890", .accessKey),
            ("", "api_key=DEBUG_ONLY_1234567890", .accessKey),
        ]
        for (prefix, value, category) in lines {
            let line = prefix + value
            let matches = ScreenshotSmartRedaction.matches(in: line, categories: Set(ScreenshotRedactionCategory.allCases))
            #expect(matches.map(\.category) == [category])
            #expect(matches.map { (line as NSString).substring(with: $0.range) } == [value])
        }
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
        #expect(regions.allSatisfy { CGRect(origin: .zero, size: CGSize(width: image.width, height: image.height)).contains($0.rect) })
        #expect(regions.contains { $0.rect.intersects(emailRect) })
        #expect(regions.contains { $0.rect.intersects(keyRect) })
    }

    @Test
    func debugScreenshotCoversAllSevenValuesAndLeavesInvalidCardVisible() async throws {
        let rows: [(String, String, ScreenshotRedactionCategory)] = [
            ("Email: ", "redaction.test@example.com", .email),
            ("Phone: ", "+1 (202) 555-0147", .phone),
            ("IP: ", "192.0.2.10", .ipAddress),
            ("Website: ", "https://example.org/debug", .webAddress),
            ("Test card: ", "4111 1111 1111 1111", .paymentCard),
            ("Fake access key: ", "ghp_abcdefghijklmnopqrstuvwxyz1234", .accessKey),
            ("Fake API key: ", "api_key=DEBUG_ONLY_1234567890", .accessKey),
        ]
        let context = try #require(CGContext(data: nil, width: 958, height: 434, bitsPerComponent: 8, bytesPerRow: 0,
                                             space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
        NSColor(white: 0.95, alpha: 1).setFill()
        CGRect(x: 0, y: 0, width: 958, height: 434).fill()
        let attributes: [NSAttributedString.Key: Any] = [
            .font: try #require(NSFont(name: "Menlo", size: 24)), .foregroundColor: NSColor.black,
        ]
        for (index, row) in rows.enumerated() {
            (row.0 + row.1).draw(at: CGPoint(x: 22, y: 335 - index * 40), withAttributes: attributes)
        }
        "Invalid card: 4111 1111 1111 1112".draw(at: CGPoint(x: 22, y: 15), withAttributes: attributes)
        NSGraphicsContext.restoreGraphicsState()
        let regions = try await ScreenshotSmartRedaction.detect(
            #require(context.makeImage()), imageSize: CGSize(width: 958, height: 434),
            categories: Set(ScreenshotRedactionCategory.allCases), operation: ScreenshotRecognitionOperation()
        )
        #expect(regions.count == rows.count)
        for (index, row) in rows.enumerated() {
            let start = 22 + (row.0 as NSString).size(withAttributes: attributes).width
            let end = start + (row.1 as NSString).size(withAttributes: attributes).width
            let y = CGFloat(85 + index * 40)
            #expect(regions.contains {
                $0.category == row.2 && $0.rect.contains(CGPoint(x: start + 2, y: y))
                    && $0.rect.contains(CGPoint(x: end - 2, y: y)) && $0.rect.height < 40
            }, "Missing coverage for row \(index): \(regions)")
        }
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
