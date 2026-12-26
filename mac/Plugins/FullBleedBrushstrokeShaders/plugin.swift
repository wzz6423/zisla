import Foundation
import PackagePlugin

@main
struct FullBleedBrushstrokeShaders: BuildToolPlugin {
    func createBuildCommands(context: PluginContext, target: Target) throws -> [Command] {
        let source = context.package.directoryURL.appendingPathComponent("Resources/FullBleedBrushstroke.metal")
        let library = context.pluginWorkDirectoryURL.appendingPathComponent("FullBleedBrushstroke.metallib")
        let compiler = ProcessInfo.processInfo.environment["ZISLA_METAL_COMPILER"]
        return [.buildCommand(
            displayName: "Compile full-bleed brushstroke Metal shader",
            executable: URL(fileURLWithPath: compiler ?? "/usr/bin/xcrun"),
            arguments: (compiler == nil ? ["--sdk", "macosx", "metal"] : []) + [
                "-mmacosx-version-min=14.0",
                source.path,
                "-o",
                library.path,
            ],
            inputFiles: [source],
            outputFiles: [library]
        )]
    }
}
