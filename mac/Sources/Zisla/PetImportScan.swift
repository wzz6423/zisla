import SwiftUI

struct PetImportScan: Sendable {
    private let frames: [CGImage]
    private let aspect: CGFloat

    init(image: CGImage, reduceMotion: Bool) async {
        aspect = CGFloat(image.width) / CGFloat(image.height)
        let passes: [(cells: Int, levels: Int, color: Bool)] = reduceMotion
            ? [] : [(64, 1, false), (128, 3, false), (192, 7, true)]
        frames = passes.compactMap { Self.dither(image, cells: $0.cells, levels: $0.levels, color: $0.color) } + [image]
    }

    @MainActor
    func image(at progress: CGFloat) -> some View {
        Canvas { context, size in
            let bounds = CGRect(origin: .zero, size: size)
            let last = frames.count - 1
            let phase = min(1, max(0, (progress - 0.1) / 0.9)) * CGFloat(last)
            let index = Int(phase)
            let split = size.height * (phase - CGFloat(index))
            func draw(_ frame: Int, from top: CGFloat, to bottom: CGFloat) {
                var layer = context
                layer.clip(to: Path(CGRect(x: 0, y: top, width: size.width, height: bottom - top)))
                layer.draw(Image(decorative: frames[frame], scale: 1)
                    .interpolation(frame == last ? .high : .none), in: bounds)
            }
            // Disjoint slices keep transparent pixels from exposing the previous pass.
            draw(index, from: split, to: size.height)
            if split > 0 {
                draw(index + 1, from: 0, to: split)
                context.blendMode = .sourceAtop
                context.fill(Path(CGRect(x: 0, y: split, width: size.width, height: 0.7)), with: .color(.white.opacity(0.65)))
            }
        }
        .aspectRatio(aspect, contentMode: .fit)
    }

    private static func dither(_ image: CGImage, cells: Int, levels: Int, color: Bool) -> CGImage? {
        let scale = Double(cells) / Double(max(image.width, image.height))
        let width = max(1, Int((Double(image.width) * scale).rounded()))
        let height = max(1, Int((Double(image.height) * scale).rounded()))
        guard let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
        ), let pixels = context.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))

        // Ordered dithering preserves the silhouette at each resolution without per-frame filtering.
        let bayer = [0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5]
        for y in 0..<height {
            for x in 0..<width {
                let pixel = pixels.advanced(by: (y * width + x) * 4)
                let alpha = Int(pixel[3])
                guard alpha > 0 else { continue }
                let luma = (54 * Int(pixel[0]) + 183 * Int(pixel[1]) + 19 * Int(pixel[2])) / 256
                let threshold = bayer[(y % 4) * 4 + x % 4]
                for channel in 0..<3 {
                    let value = color ? Int(pixel[channel]) : luma
                    let step = (value * levels * 16 / alpha + threshold) / 16
                    pixel[channel] = UInt8(step * alpha / levels)
                }
            }
        }
        return context.makeImage()
    }
}
