// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "Glider",
    defaultLocalization: "en",
    platforms: [.macOS("27.0")],
    targets: [
        .target(name: "GliderLiteRT"),
        .target(name: "GliderCore", dependencies: ["GliderLiteRT"]),
        .target(name: "GliderL10n", resources: [.process("Resources")]),
        .target(
            name: "GliderOnboarding", dependencies: ["GliderCore", "GliderL10n"],
            sources: ["DownloadManager.swift", "DownloadFooter.swift", "ModelsLock.swift"]
        ),
        .executableTarget(name: "GliderInference", dependencies: ["GliderCore", "GliderOnboarding"]),
    ]
)
