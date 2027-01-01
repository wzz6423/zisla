import Foundation

/// The encoder's input tensor. Mirrors `lipflow/vsr.py` `LipReader.to_tensor`.
public enum Normalize {
    public static let size = 88
    public static let mean: Float = 0.421
    public static let std: Float = 0.165

    private static let lut: [Float] = (0..<256).map { (v: Int) -> Float in
        let normalized = Float(v) / 255 - mean
        return normalized / std
    }

    /// `count` 96x96 uint8 crops -> `count * 88 * 88` floats: the centre 88x88 crop of each,
    /// `(x / 255 - 0.421) / 0.165` in float32 (the layout of the (1, 1, T, 88, 88) input).
    public static func frames(_ crops: [UInt8], count: Int, side: Int = MouthCrops.crop) -> [Float] {
        precondition(crops.count >= count * side * side, "crops holds fewer than count frames")
        let o = (side - size) / 2
        var out = [Float](repeating: 0, count: count * size * size)
        Self.lut.withUnsafeBufferPointer { table in
            crops.withUnsafeBufferPointer { src in
                out.withUnsafeMutableBufferPointer { dst in
                    guard let lutBase = table.baseAddress,
                          let srcBase = src.baseAddress,
                          let dstBase = dst.baseAddress else { return }
                    var k = 0
                    for t in 0..<count {
                        let base = t * side * side
                        for y in 0..<size {
                            let row = srcBase + base + (y + o) * side + o
                            for x in 0..<size {
                                dstBase[k] = lutBase[Int(row[x])]
                                k += 1
                            }
                        }
                    }
                }
            }
        }
        return out
    }

    /// The encoder's padded input: `count` crops as above, then 0.0 up to `frames` frames, as
    /// `frames * 88 * 88` values written through `store(index, value)`. 0.0 in the normalised input is
    /// the encoder's own zero padding (see `EncoderBuckets`).
    public static func fill(_ crops: [UInt8], count: Int, paddedTo frames: Int, side: Int = MouthCrops.crop,
                            store: (Int, Float) -> Void) {
        precondition(frames >= count, "the padded length is shorter than the clip")
        fill(crops, count: count, side: side, store: store)
        for k in (count * size * size)..<(frames * size * size) { store(k, 0) }
    }

    /// The same, written through `store(index, value)` (e.g. straight into a Core ML buffer).
    public static func fill(_ crops: [UInt8], count: Int, side: Int = MouthCrops.crop, store: (Int, Float) -> Void) {
        precondition(crops.count >= count * side * side, "crops holds fewer than count frames")
        let o = (side - size) / 2
        Self.lut.withUnsafeBufferPointer { table in
            crops.withUnsafeBufferPointer { src in
                guard let lutBase = table.baseAddress, let srcBase = src.baseAddress else { return }
                var k = 0
                for t in 0..<count {
                    let base = t * side * side
                    for y in 0..<size {
                        let row = base + (y + o) * side + o
                        for x in 0..<size {
                            store(k, lutBase[Int(srcBase[row + x])])
                            k += 1
                        }
                    }
                }
            }
        }
    }
}
