import CoreGraphics
import Foundation
import Vision

enum ScreenshotRedactionCategory: String, Codable, CaseIterable, Identifiable, Sendable {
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

struct ScreenshotRedactionRegion: Sendable {
    let category: ScreenshotRedactionCategory
    let rect: CGRect
}

enum ScreenshotSmartRedaction {
    static let maximumImageDimension = 1600
    static let defaultBlurStrength: CGFloat = 6
    private static let patterns: [(ScreenshotRedactionCategory, NSRegularExpression)] = [
        (.accessKey, #"(?i)(?:\b(?:sk-[ \t]*(?:[A-Z0-9_-][ \t]*){15,127}[A-Z0-9_-]|gh[pousr]_[ \t]*(?:[A-Z0-9][ \t]*){19,127}[A-Z0-9]|github_pat_[ \t]*(?:[A-Z0-9_][ \t]*){19,127}[A-Z0-9_]|AKIA(?:[ \t]*[A-Z0-9]){16}|xox[baprs]-[ \t]*(?:[A-Z0-9-][ \t]*){9,127}[A-Z0-9-]|eyJ(?:[A-Z0-9_-][ \t]*){19,127}[A-Z0-9_-])\b|(?:api[ \t_-]*key|access[ \t_-]*token|secret|password|密钥|密码)[ \t]*[:=：-][ \t]*(?:api[ \t_-]*key[ \t]*[=:-][ \t]*)?[^\s,;]+)"#),
        (.email, #"(?i)\b[A-Z0-9!#$%&'*+/=?^_`{|}~-]+(?:[ \t]*\.[ \t]*[A-Z0-9!#$%&'*+/=?^_`{|}~-]+)*[ \t]*@[ \t]*[A-Z0-9](?:[A-Z0-9-]{0,61}[A-Z0-9])?(?:[ \t]*\.[ \t]*[A-Z0-9](?:[A-Z0-9-]{0,61}[A-Z0-9])?)+\b"#),
        (.webAddress, #"(?i)\b(?:https?:[ \t]*//[ \t]*|www\.[ \t]*)[A-Z0-9-]+(?:[ \t]*\.[ \t]*[A-Z0-9-]+)*(?::\d{1,5})?(?:/[^\s<>\"']*)?"#),
        (.ipAddress, #"(?<![\d.])(?:25[0-5]|2[0-4]\d|1?\d?\d)(?:\.(?:25[0-5]|2[0-4]\d|1?\d?\d)){3}(?![\d.])"#),
        (.paymentCard, #"(?<!\d)(?:\d[ -]?){11,18}\d(?!\d)"#),
        (.phone, #"(?<!\w)(?:\+[ \t]*[1Il]|\+?\d|\(\d)[\d\h.()_\p{Pd}−]{5,}\d(?!\w)"#),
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
    ) async throws -> [ScreenshotRedactionRegion] {
        try await Task.detached(priority: .utility) {
            try operation.checkCancellation()
            guard !categories.isEmpty,
                  imageSize.width.isFinite, imageSize.height.isFinite,
                  imageSize.width > 0, imageSize.height > 0,
                  let thumbnail = thumbnail(of: image) else {
                throw CocoaError(.fileReadUnknown)
            }
            var imageRects: [ScreenshotRedactionRegion] = []
            _ = try operation.recognize(thumbnail, recognitionLevel: .fast, usesLanguageCorrection: false) { pixels, request in
                try VNImageRequestHandler(cgImage: pixels, options: [:]).perform([request])
                imageRects = (request.results ?? []).flatMap { observation -> [ScreenshotRedactionRegion] in
                    guard let candidate = observation.topCandidates(1).first else { return [] }
                    return matches(in: candidate.string, categories: categories).compactMap { match in
                        guard let range = Range(match.range, in: candidate.string),
                              let box = try? candidate.boundingBox(for: range) else { return nil }
                        return ScreenshotRedactionRegion(category: match.category, rect: box.boundingBox)
                    }
                }
                return []
            }
            try operation.checkCancellation()
            let bounds = CGRect(origin: .zero, size: imageSize)
            return imageRects.compactMap { imageRect in
                guard let rect = ScreenshotDetectedRegionGeometry.imageRect(from: imageRect.rect, imageSize: imageSize) else {
                    return nil
                }
                let padded = rect.insetBy(dx: -max(2, rect.height * 0.3), dy: -max(2, rect.height * 0.15))
                    .intersection(bounds)
                guard padded.width >= 2, padded.height >= 2 else { return nil }
                return ScreenshotRedactionRegion(category: imageRect.category, rect: padded)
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
