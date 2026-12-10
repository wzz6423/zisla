import CoreGraphics
import Foundation
import Vision

enum ScreenshotRegionDetection {
    static func detect(
        _ image: CGImage,
        imageSize: CGSize,
        operation: ScreenshotRecognitionOperation
    ) async throws -> [ScreenshotDetectedRegion] {
        try await Task.detached(priority: .userInitiated) {
            try operation.checkCancellation()
            guard imageSize.width.isFinite, imageSize.height.isFinite,
                  imageSize.width > 0, imageSize.height > 0 else { return [] }
            let rectangleRequest = VNDetectRectanglesRequest()
            rectangleRequest.maximumObservations = 64
            rectangleRequest.minimumSize = 0.02
            rectangleRequest.minimumAspectRatio = 0.05
            rectangleRequest.quadratureTolerance = 10
            let detector = try NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)
            var links: [ScreenshotDetectedRegion] = []
            let fragments = try operation.recognize(image) { pixels, request in
                try VNImageRequestHandler(cgImage: pixels, options: [:]).perform([request, rectangleRequest])
                links = []
                return (request.results ?? []).compactMap { observation in
                    guard let candidate = observation.topCandidates(1).first else { return nil }
                    let text = candidate.string
                    for match in detector.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
                        guard let range = Range(match.range, in: text),
                              let box = try? candidate.boundingBox(for: range),
                              let rect = ScreenshotDetectedRegionGeometry.imageRect(from: box.boundingBox, imageSize: imageSize)
                        else { continue }
                        links.append(ScreenshotDetectedRegion(rect: rect, text: String(text[range]), kind: .link))
                    }
                    return ScreenshotRecognizedFragment(text: text, boundingBox: observation.boundingBox)
                }
            }
            try operation.checkCancellation()
            let rectangles = (rectangleRequest.results ?? []).compactMap { observation -> ScreenshotDetectedRegion? in
                guard let rect = ScreenshotDetectedRegionGeometry.imageRect(from: observation.boundingBox, imageSize: imageSize),
                      rect.width >= 12, rect.height >= 12,
                      rect.width * rect.height < imageSize.width * imageSize.height * 0.95 else { return nil }
                return ScreenshotDetectedRegion(rect: rect, text: "", kind: .rectangle)
            }
            return links + ScreenshotDetectedRegionGeometry.regions(from: fragments, imageSize: imageSize) + rectangles
        }.value
    }
}
