// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "Glider",
    defaultLocalization: "en",
    platforms: [.macOS("27.0")],
    targets: [
        .target(name: "GliderLiteRT"),
        .target(name: "GliderCore", dependencies: ["GliderLiteRT"]),
        .target(
            name: "CGliderLlama",
            path: "Sources/CGliderLlama",
            publicHeadersPath: "include",
            cSettings: [.headerSearchPath("include")]
        ),
        .target(name: "GliderL10n", resources: [.process("Resources")]),
        .target(
            name: "GliderOnboarding", dependencies: ["GliderCore", "GliderL10n"],
            sources: ["DownloadManager.swift", "DownloadFooter.swift", "ModelsLock.swift"]
        ),
        .executableTarget(
            name: "GliderInference",
            dependencies: ["GliderCore", "GliderOnboarding", "CGliderLlama"],
            linkerSettings: [
                .linkedLibrary("llama"),
                .linkedLibrary("mtmd"),
                .linkedLibrary("ggml"),
                .linkedLibrary("ggml-base"),
                .linkedLibrary("ggml-cpu"),
                .linkedLibrary("ggml-metal"),
                .linkedLibrary("ggml-blas"),
                .linkedLibrary("ggml-rpc"),
                .unsafeFlags(["-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks"]),
            ]
        ),
    ]
)
