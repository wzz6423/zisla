// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "Glider",
    defaultLocalization: "en",
    platforms: [.macOS("27.0")],
    targets: [
        .target(name: "SkyfallLiteRT"),
        .target(name: "SkyfallCore", dependencies: ["SkyfallLiteRT"]),
        .target(name: "SkyfallL10n", resources: [.process("Resources")]),
        .target(
            name: "SkyfallOnboarding", dependencies: ["SkyfallCore", "SkyfallL10n"],
            sources: ["DownloadManager.swift", "DownloadFooter.swift", "ModelsLock.swift"]
        ),
        .executableTarget(name: "GliderInference", dependencies: ["SkyfallCore", "SkyfallOnboarding"]),
    ]
)
