import Foundation
import PackagePlugin

@main
struct DraggableGlassShaders: BuildToolPlugin {
    func createBuildCommands(context: PluginContext, target: Target) throws -> [Command] {
        let source = context.package.directoryURL.appendingPathComponent("Resources/DraggableGlassLens.metal")
        let library = context.pluginWorkDirectoryURL.appendingPathComponent("DraggableGlassLens.metallib")
        let compiler = ProcessInfo.processInfo.environment["ZISLA_METAL_COMPILER"]
        return [.buildCommand(
            displayName: "Compile draggable glass lens Metal shader",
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
