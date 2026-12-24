import Foundation

enum GlideGemma {
    static let name = "Gemma 4 E2B · Apple Neural Engine"
    static let filename = "gemma-4-E2B-skyfall_coreai_4k.litertlm"
    static let bytes: Int64 = 3_193_123_456
    static let sha256 = "205e18aeb786ebbc435af080a42545948f90e974969baae90482993c3fc57278"
    static let url = "https://huggingface.co/wzz6423/zisla-glider/resolve/8852a832151a7ce362f47158166c4313e94f5d89/" + filename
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
