import Foundation

/// `cv2.warpAffine(src, M, dsize, flags=INTER_LINEAR, borderMode=BORDER_CONSTANT, borderValue=0)`
/// for 8-bit single-channel images, bit-exact with OpenCV 4.11 (`imgwarp.cpp` `WarpAffineInvoker`
/// + `remapBilinear`):
///
/// - `M` (source -> destination) is inverted in double precision.
/// - Each destination pixel's source position is computed in fixed point with 1/32-pixel
///   resolution: `X = (round((M1 y + M2) * 1024) + 16 + round(M0 x * 1024)) >> 5`.
/// - It is interpolated with integer bilinear weights that sum to 2^15, then rounded.
/// - Neighbours outside the source read as 0 (black border).
///
/// Only the window `[x0, x0 + width) x [y0, y0 + height)` of the destination is computed: every
/// destination pixel is independent, so this equals cropping the full warp.
public enum Warp {
    static let interBits = 5, interTabSize = 1 << 5
    static let abBits = 10, abScale = 1 << 10
    static let roundDelta = (1 << 10) / (1 << 5) / 2  // AB_SCALE / INTER_TAB_SIZE / 2 = 16

    /// OpenCV `saturate_cast<int>(double)`: round half to even, saturating.
    @inline(__always)
    static func cvRound(_ v: Double) -> Int {
        let r = v.rounded(.toNearestOrEven)
        if r >= Double(Int32.max) { return Int(Int32.max) }
        if r <= Double(Int32.min) { return Int(Int32.min) }
        return Int(r)
    }

    /// The inverse map, as `warpAffine` computes it when `WARP_INVERSE_MAP` is not set.
    static func inverse(_ a: Affine2D) -> [Double] {
        var M = a.m
        var D = M[0] * M[4] - M[1] * M[3]
        D = D != 0 ? 1.0 / D : 0
        let A11 = M[4] * D, A22 = M[0] * D
        M[0] = A11; M[1] *= -D
        M[3] *= -D; M[4] = A22
        let b1 = -M[0] * M[2] - M[1] * M[5]
        let b2 = -M[3] * M[2] - M[4] * M[5]
        M[2] = b1; M[5] = b2
        return M
    }

    public static func affineLinear(_ src: GrayFrame, _ transform: Affine2D,
                                    x0: Int, y0: Int, width: Int, height: Int) -> [UInt8] {
        guard width > 0, height > 0 else { return [] }
        var out = [UInt8](repeating: 0, count: width * height)
        out.withUnsafeMutableBufferPointer { dst in
            if let base = dst.baseAddress {
                affineLinear(src, transform, x0: x0, y0: y0, width: width, height: height, into: base)
            }
        }
        return out
    }

    public static func affineLinear(_ src: GrayFrame, _ transform: Affine2D,
                                    x0: Int, y0: Int, width: Int, height: Int,
                                    into destination: UnsafeMutablePointer<UInt8>) {
        guard width > 0, height > 0 else { return }
        let M = inverse(transform)
        let sw = src.width, sh = src.height
        let shiftAB = abBits - interBits, mask = interTabSize - 1
        var adelta = [Int](repeating: 0, count: width), bdelta = [Int](repeating: 0, count: width)
        for i in 0..<width {
            let x = Double(x0 + i)
            adelta[i] = cvRound(M[0] * x * Double(abScale))
            bdelta[i] = cvRound(M[3] * x * Double(abScale))
        }
        src.pixels.withUnsafeBufferPointer { S in
            guard let srcBase = S.baseAddress else {
                destination.initialize(repeating: 0, count: width * height)
                return
            }
            for j in 0..<height {
                let y = Double(y0 + j)
                let X0 = cvRound((M[1] * y + M[2]) * Double(abScale)) + roundDelta
                let Y0 = cvRound((M[4] * y + M[5]) * Double(abScale)) + roundDelta
                let dstRow = destination + j * width
                for i in 0..<width {
                    let X = (X0 + adelta[i]) >> shiftAB, Y = (Y0 + bdelta[i]) >> shiftAB
                    // remap's int16 source coordinates (saturate_cast<short>)
                    let sx = min(max(X >> interBits, Int(Int16.min)), Int(Int16.max))
                    let sy = min(max(Y >> interBits, Int(Int16.min)), Int(Int16.max))
                    if sx >= sw || sx + 1 < 0 || sy >= sh || sy + 1 < 0 {
                        dstRow[i] = 0
                        continue
                    }
                    let fx = X & mask, fy = Y & mask
                    let invFx = 32 - fx, invFy = 32 - fy
                    // INTER_LINEAR's 2x2 table: (32 - f) and f, scaled to sum to 2^15
                    let w0 = invFy * invFx * 32, w1 = invFy * fx * 32
                    let w2 = fy * invFx * 32, w3 = fy * fx * 32
                    let sum: Int
                    if sx >= 0 && sx + 1 < sw && sy >= 0 && sy + 1 < sh {
                        let row0 = srcBase + sy * sw + sx
                        let row1 = row0 + sw
                        sum = Int(row0[0]) * w0 + Int(row0[1]) * w1 + Int(row1[0]) * w2 + Int(row1[1]) * w3
                    } else {
                        let p00 = (sx >= 0 && sx < sw && sy >= 0 && sy < sh) ? Int(srcBase[sy * sw + sx]) : 0
                        let p10 = (sx + 1 >= 0 && sx + 1 < sw && sy >= 0 && sy < sh) ? Int(srcBase[sy * sw + sx + 1]) : 0
                        let p01 = (sx >= 0 && sx < sw && sy + 1 >= 0 && sy + 1 < sh) ? Int(srcBase[(sy + 1) * sw + sx]) : 0
                        let p11 = (sx + 1 >= 0 && sx + 1 < sw && sy + 1 >= 0 && sy + 1 < sh)
                            ? Int(srcBase[(sy + 1) * sw + sx + 1]) : 0
                        sum = p00 * w0 + p10 * w1 + p01 * w2 + p11 * w3
                    }
                    dstRow[i] = UInt8(min(max((sum + (1 << 14)) >> 15, 0), 255))
                }
            }
        }
    }
}
