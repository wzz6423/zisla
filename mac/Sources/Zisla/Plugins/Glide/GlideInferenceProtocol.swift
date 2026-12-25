import Foundation
import os.lock

enum GlideNetworkConfiguration {
    private static let values = OSAllocatedUnfairLock(initialState: (url: "", enabled: false))

    static func set(proxyURL: String, enabled: Bool) {
        values.withLock { $0 = (proxyURL, enabled) }
    }

    static var current: (url: String, enabled: Bool) {
        values.withLock { $0 }
    }
}

enum GlideGemma {
    static let name = "Zisla Glider · Gemma 4 E2B · Apple Neural Engine"
    static let filename = "zisla-glider-gemma-4-E2B_coreai_4k.litertlm"
    private static let upstreamFilename = "gemma-4-E2B-skyfall_coreai_4k.litertlm"
    static let bytes: Int64 = 3_193_123_456
    static let sha256 = "205e18aeb786ebbc435af080a42545948f90e974969baae90482993c3fc57278"
    static let downloadURLs: [String] = {
        let modelscope = "https://modelscope.cn/models/wzz6423/zisla-glider/resolve/master/" + filename + "?view=false"
        let huggingFace = "https://huggingface.co/wzz6423/zisla-glider/resolve/8852a832151a7ce362f47158166c4313e94f5d89/" + upstreamFilename
        return Locale.current.region?.identifier == "CN" ? [modelscope, huggingFace] : [huggingFace, modelscope]
    }()
}

struct GlideInferenceRequest: Codable, Sendable {
    struct Element: Codable, Sendable {
        let id: Int
        let role: String
        let label: String
        let x: Int
        let y: Int
    }

    let task: String
    let app: String
    let bundleID: String
    let elements: [Element]
    let image: URL
    let done: [String]
}

struct GlideInferenceReply: Codable, Sendable {
    let step: String?
    let history: String
    var complete = false
}
