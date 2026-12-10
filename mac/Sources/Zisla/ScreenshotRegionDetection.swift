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
            var recognizedText: [String: [(rect: CGRect, candidate: VNRecognizedText)]] = [:]
            let fragments = try operation.recognize(image) { pixels, request in
                try VNImageRequestHandler(cgImage: pixels, options: [:]).perform([request, rectangleRequest])
                recognizedText = [:]
                return (request.results ?? []).compactMap { observation in
                    guard let candidate = observation.topCandidates(1).first,
                          let rect = ScreenshotDetectedRegionGeometry.imageRect(from: observation.boundingBox, imageSize: imageSize)
                    else { return nil }
                    recognizedText[candidate.string, default: []].append((rect, candidate))
                    return ScreenshotRecognizedFragment(text: candidate.string, boundingBox: observation.boundingBox)
                }
            }
            try operation.checkCancellation()
            let groups = try ScreenshotDetectedRegionGeometry.textGroups(from: fragments, imageSize: imageSize).map { group in
                try group.map { line in
                    try operation.checkCancellation()
                    guard let candidate = recognizedText[line.text]?.first(where: { $0.rect == line.rect })?.candidate else { return line }
                    var glyphs: [CGRect] = []
                    for index in candidate.string.indices where !candidate.string[index].isWhitespace {
                        let next = candidate.string.index(after: index)
                        guard let box = try? candidate.boundingBox(for: index..<next),
                              let glyph = ScreenshotDetectedRegionGeometry.imageRect(from: box.boundingBox, imageSize: imageSize)
                        else { continue }
                        glyphs.append(CGRect(x: glyph.minX, y: line.rect.minY, width: glyph.width, height: line.rect.height))
                    }
                    glyphs = glyphs.sorted { $0.minX < $1.minX }.reduce(into: [CGRect]()) { result, glyph in
                        if result.last != glyph { result.append(glyph) }
                    }
                    var result = line
                    if !glyphs.isEmpty { result.textRows = [glyphs] }
                    return result
                }
            }
            let links = groups.flatMap { group in
                ScreenshotDetectedRegionGeometry.links(in: group, detector: detector) { line, range in
                    guard let candidate = recognizedText[line.text]?.first(where: { $0.rect == line.rect })?.candidate,
                          let box = try? candidate.boundingBox(for: range) else { return nil }
                    return ScreenshotDetectedRegionGeometry.imageRect(from: box.boundingBox, imageSize: imageSize)
                }
            }
            let rectangles = (rectangleRequest.results ?? []).compactMap { observation -> ScreenshotDetectedRegion? in
                guard let rect = ScreenshotDetectedRegionGeometry.imageRect(from: observation.boundingBox, imageSize: imageSize),
                      rect.width >= 12, rect.height >= 12,
                      rect.width * rect.height < imageSize.width * imageSize.height * 0.95 else { return nil }
                return ScreenshotDetectedRegion(rect: rect, text: "", kind: .rectangle)
            }
            return links + ScreenshotDetectedRegionGeometry.regions(from: groups) + rectangles
        }.value
    }
}
