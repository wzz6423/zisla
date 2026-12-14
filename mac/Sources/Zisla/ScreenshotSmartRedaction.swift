import CoreGraphics
import Foundation
import Vision

enum ScreenshotRedactionCategory: String, CaseIterable, Identifiable, Sendable {
    case email
    case phone
    case ipAddress
    case webAddress
    case paymentCard
    case accessKey

    var id: Self { self }

    var title: String {
        switch self {
        case .email: "电子邮箱"
        case .phone: "电话号码"
        case .ipAddress: "IP 地址"
        case .webAddress: "网址"
        case .paymentCard: "银行卡号"
        case .accessKey: "访问密钥"
        }
    }
}

struct ScreenshotSmartRedactionMatch: Equatable, Sendable {
    let category: ScreenshotRedactionCategory
    let range: NSRange
}

enum ScreenshotSmartRedaction {
    static let maximumImageDimension = 1600
    static let defaultBlurStrength: CGFloat = 6
    private static let patterns: [(ScreenshotRedactionCategory, NSRegularExpression)] = [
        (.accessKey, #"(?i)(?:\b(?:sk-[ \t]*(?:[A-Z0-9_-][ \t]*){15,127}[A-Z0-9_-]|gh[pousr]_[ \t]*(?:[A-Z0-9][ \t]*){19,127}[A-Z0-9]|github_pat_[ \t]*(?:[A-Z0-9_][ \t]*){19,127}[A-Z0-9_]|AKIA(?:[ \t]*[A-Z0-9]){16}|xox[baprs]-[ \t]*(?:[A-Z0-9-][ \t]*){9,127}[A-Z0-9-]|eyJ(?:[A-Z0-9_-][ \t]*){19,127}[A-Z0-9_-])\b|(?:api[_-]?key|access[_-]?token|secret|password|密钥|密码)[ \t]*[:=：][ \t]*[^\s,;]+)"#),
        (.email, #"(?i)\b[A-Z0-9.!#$%&'*+/=?^_`{|}~-]+\s*@\s*[A-Z0-9](?:[A-Z0-9-]{0,61}[A-Z0-9])?(?:\s*\.\s*[A-Z0-9](?:[A-Z0-9-]{0,61}[A-Z0-9])?)+\b"#),
        (.webAddress, #"(?i)\b(?:https?://|www\.)[A-Z0-9](?:[A-Z0-9.-]*[A-Z0-9])?(?::\d{1,5})?(?:/[^\s<>\"']*)?"#),
        (.ipAddress, #"(?<![\d.])(?:25[0-5]|2[0-4]\d|1?\d?\d)(?:\.(?:25[0-5]|2[0-4]\d|1?\d?\d)){3}(?![\d.])"#),
        (.paymentCard, #"(?<!\d)(?:\d[ -]?){11,18}\d(?!\d)"#),
        (.phone, #"(?<!\w)\+?\d[\d .()\-]{5,}\d(?!\w)"#),
    ].map { category, pattern in
        (category, try! NSRegularExpression(pattern: pattern))
    }

    static func matches(in text: String, categories: Set<ScreenshotRedactionCategory>) -> [ScreenshotSmartRedactionMatch] {
        let source = text as NSString
        var matches: [ScreenshotSmartRedactionMatch] = []
        for (category, expression) in patterns where categories.contains(category) {
            for match in expression.matches(in: text, range: NSRange(location: 0, length: source.length)) {
                let range = match.range
                if category == .paymentCard {
                    let digits = source.substring(with: range).filter(\.isNumber)
                    guard passesLuhn(digits) else { continue }
                }
                if category == .phone {
                    let digits = source.substring(with: range).filter(\.isNumber)
                    guard (7...15).contains(digits.count) else { continue }
                }
                guard !matches.contains(where: { NSIntersectionRange($0.range, range).length > 0 }) else {
                    continue
                }
                matches.append(ScreenshotSmartRedactionMatch(category: category, range: range))
            }
        }
        return matches.sorted { $0.range.location < $1.range.location }
    }

    static func detect(
        _ image: CGImage,
        imageSize: CGSize,
        categories: Set<ScreenshotRedactionCategory>,
        operation: ScreenshotRecognitionOperation
    ) async throws -> [CGRect] {
        try await Task.detached(priority: .utility) {
            try operation.checkCancellation()
            guard !categories.isEmpty,
                  imageSize.width.isFinite, imageSize.height.isFinite,
                  imageSize.width > 0, imageSize.height > 0,
                  let thumbnail = thumbnail(of: image) else {
                throw CocoaError(.fileReadUnknown)
            }
            var imageRects: [CGRect] = []
            _ = try operation.recognize(thumbnail, recognitionLevel: .fast, usesLanguageCorrection: false) { pixels, request in
                try VNImageRequestHandler(cgImage: pixels, options: [:]).perform([request])
                imageRects = (request.results ?? []).flatMap { observation -> [CGRect] in
                    guard let candidate = observation.topCandidates(1).first else { return [] }
                    return matches(in: candidate.string, categories: categories).compactMap { match in
                        let range = Range(match.range, in: candidate.string)!
                        guard let box = try? candidate.boundingBox(for: range) else { return nil }
                        return box.boundingBox
                    }
                }
                return (request.results ?? []).compactMap { observation in
                    observation.topCandidates(1).first.map {
                        ScreenshotRecognizedFragment(text: $0.string, boundingBox: observation.boundingBox)
                    }
                }
            }
            try operation.checkCancellation()
            let bounds = CGRect(origin: .zero, size: imageSize)
            return imageRects.compactMap { imageRect in
                guard let rect = ScreenshotDetectedRegionGeometry.imageRect(from: imageRect, imageSize: imageSize) else {
                    return nil
                }
                let padded = rect.insetBy(dx: -max(2, rect.width * 0.08), dy: -max(2, rect.height * 0.15))
                    .intersection(bounds)
                return padded.width >= 2 && padded.height >= 2 ? padded : nil
            }
        }.value
    }

    static func thumbnail(of image: CGImage) -> CGImage? {
        let scale = min(1, CGFloat(maximumImageDimension) / CGFloat(max(image.width, image.height)))
        let width = max(1, Int((CGFloat(image.width) * scale).rounded()))
        let height = max(1, Int((CGFloat(image.height) * scale).rounded()))
        guard width != image.width || height != image.height else { return image }
        let bitmap = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                               space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        bitmap?.interpolationQuality = .medium
        bitmap?.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        return bitmap?.makeImage()
    }

    private static func passesLuhn(_ digits: String) -> Bool {
        var sum = 0
        for (index, character) in digits.reversed().enumerated() {
            let digit = character.wholeNumberValue!
            let value = index.isMultiple(of: 2) ? digit : digit * 2
            sum += value > 9 ? value - 9 : value
        }
        return sum.isMultiple(of: 10)
    }
}
