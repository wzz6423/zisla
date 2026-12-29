import CryptoKit
import Foundation
// ---------------------------------------------------------------------------
// Round 10 phase 3: the vision cache. A screenshot whose hash matches the
// cached one needs no new grounding work while the screen region is
// unchanged: the ground point (and the vision answer) are reused instead of
// paying capture + prefill + generate again.
// ---------------------------------------------------------------------------
public final class VisionCache: @unchecked Sendable {
    private let lock = NSLock()
    private var groundKey: String?
    private var groundPoint: GroundPoint?
    private var answerKey: String?
    private var answerValue: AnswerResult?

    public init() {}

    /// The cache key of one screenshot and target: the SHA-256 of the image
    /// bytes (a live frame hashes its downscaled JPEG) plus the target.
    public static func key(imagePath: URL, target: String) throws -> String {
        let digest = SHA256.hash(data: try Data(contentsOf: imagePath))
        let hash = digest.map { String(format: "%02x", $0) }.joined()
        return "\(hash)|\(target)"
    }

    /// The ground point cached for `key`, nil on a miss.
    public func ground(_ key: String) -> GroundPoint? {
        lock.lock(); defer { lock.unlock() }
        return groundKey == key ? groundPoint : nil
    }

    /// Cache the ground point of `key`.
    public func storeGround(_ key: String, _ point: GroundPoint) {
        lock.lock(); defer { lock.unlock() }
        groundKey = key
        groundPoint = point
    }

    /// The vision answer cached for `key`, nil on a miss.
    public func answer(_ key: String) -> AnswerResult? {
        lock.lock(); defer { lock.unlock() }
        return answerKey == key ? answerValue : nil
    }

    /// Cache the vision answer of `key`.
    public func storeAnswer(_ key: String, _ value: AnswerResult) {
        lock.lock(); defer { lock.unlock() }
        answerKey = key
        answerValue = value
    }
}