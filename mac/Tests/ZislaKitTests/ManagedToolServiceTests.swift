import Combine
import Foundation
import os
import Testing
import XCTest
import ZislaCore

@testable import ZislaKit

@MainActor
@Suite(.serialized)
struct ManagedToolServiceTests {
    @Test
    func recommendedCatalogContainsOpenScreen() {
        #expect(ManagedTool(rawValue: "openScreen") == .openScreen)
    }

    @Test
    func quietMDIsAFirstClassDesktopRecommendation() throws {
        let tool = try #require(ManagedTool(rawValue: "quietMD"))
        #expect(tool.displayName == "Quiet.md")
        #expect(tool.recommendationGroup == .desktopApplication)
        #expect(tool.installationSource == .githubRelease(repository: "s1dashu/quiet-md"))
        #expect(tool.executableName == "quiet_md")
        #expect(tool.usesNativeApplicationVersion)
        #expect(ManagedToolService.externalPaths(for: tool) == [
            "/Applications/quiet.md.app/Contents/MacOS/quiet_md"
        ])
        let tools = ManagedTool.allCases
        let index = try #require(tools.firstIndex(of: tool))
        #expect(tools[index - 1] == .markdownPreview)
    }

    @Test
    func quietMDMatchesOnlyTheAvailableMacOSArchive() throws {
        #if arch(arm64)
            #expect(ManagedTool.quietMD.matchesAsset(name: "quiet-md-0.1.7-macos-arm64.zip"))
            let release = try ManagedToolService.parseRelease(
                releaseJSON(tag: "v0.1.7", assets: [
                    "quiet-md-0.1.7-windows-x64-setup.exe",
                    "quiet-md-0.1.7-macos-arm64.zip.sha256",
                    "quiet-md-0.1.7-macos-arm64.zip",
                ]), tool: .quietMD
            )
            #expect(release.version == "0.1.7")
            #expect(release.assetURL.lastPathComponent == "quiet-md-0.1.7-macos-arm64.zip")
        #else
            #expect(!ManagedTool.quietMD.matchesAsset(name: "quiet-md-0.1.7-macos-arm64.zip"))
        #endif
        for name in ["", "quiet-md-0.1.7-windows-x64-setup.exe", "quiet-md-0.1.7-macos-x64.zip",
                     "quiet-md-0.1.7-macos-arm64.zip.sha256", "other-macos-arm64.zip"] {
            #expect(!ManagedTool.quietMD.matchesAsset(name: name))
        }
    }

    @Test(arguments: ["{}", #"{"tag_name":"v0.1.7","assets":[]}"#,
                      #"{"tag_name":"v0.1.7","assets":[{"name":"quiet-md-0.1.7-macos-arm64.zip","browser_download_url":"https://evil.example/quiet.zip"}]}"#])
    func quietMDRejectsUnavailableOrUntrustedReleases(payload: String) {
        #expect(throws: ManagedToolError.self) {
            try ManagedToolService.parseRelease(Data(payload.utf8), tool: .quietMD)
        }
    }

    private func releaseJSON(tag: String, assets: [String]) -> Data {
        let assetObjects = assets.map { name in
            """
            {"name":"\(name)","browser_download_url":"https://github.com/o/r/releases/download/\(tag)/\(name)"}
            """
        }.joined(separator: ",")
        return Data("""
        {"tag_name":"\(tag)","assets":[\(assetObjects)]}
        """.utf8)
    }

    @Test
    func ytDLPMatchesOnlyTheMacOSBinaryAsset() {
        #expect(ManagedTool.ytDLP.matchesAsset(name: "yt-dlp_macos"))
        #expect(ManagedTool.ytDLP.matchesAsset(name: "yt-dlp_linux") == false)
        // A same-named variant with a suffix must not match, otherwise the zip or checksum file would get installed.
        #expect(ManagedTool.ytDLP.matchesAsset(name: "yt-dlp_macos.zip") == false)
        #expect(ManagedTool.ytDLP.matchesAsset(name: "SHA2-256SUMS") == false)
    }

    @Test
    func ffmpegUsesHomebrewAndItsSingleDashVersionFlag() {
        #expect(ManagedTool.ffmpeg.installationSource == .homebrewFormula(name: "ffmpeg"))
        #expect(ManagedTool.ffmpeg.versionArguments == ["-version"])
        #expect(ManagedTool.ffmpeg.normalizedInstalledVersion(from: "ffmpeg version 8.0.1 Copyright") == "8.0.1")
        #expect(ManagedTool.ffmpeg.recommendationGroup == .utility)
    }

    @Test
    func ffmpegRecognizesBundledHelpersBeforeHomebrew() throws {
        let root = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".zisla-audio-helper-test-\(UUID())")
        let bundle = root.appendingPathComponent("Zisla.app")
        let executable = bundle.appendingPathComponent("Contents/Helpers/ffmpeg")
        let suite = "FFmpegResolverTests.\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer {
            try? FileManager.default.removeItem(at: root)
            defaults.removePersistentDomain(forName: suite)
        }
        try FileManager.default.createDirectory(at: executable.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("#!/bin/sh\nexit 0\n".utf8).write(to: executable)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: executable.path)
        let service = ManagedToolService(toolsDirectory: root.appendingPathComponent("tools"), bundleURL: bundle, defaults: defaults)
        let resolved = try #require(service.resolvedExecutable(for: .ffmpeg))
        #expect(resolved.url == executable)
        #expect(resolved.location == .bundled)
    }

    @Test
    func ffmpegInstallationUsesFormulaAndUpdatesManagedState() async throws {
        let suite = "FFmpegInstallTests.\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        var installed = false
        var commands: [[String]] = []
        let executable = URL(fileURLWithPath: "/fixture/ffmpeg")
        let service = ManagedToolService(defaults: defaults, executableResolver: {
            $0 == .ffmpeg && installed ? (executable, .homebrew) : nil
        }, homebrewRunner: { arguments, _ in
            commands.append(arguments)
            switch arguments.first {
            case "info": return #"{"formulae":[{"name":"ffmpeg","versions":{"stable":"8.0.1"}}]}"#
            case "install": installed = true; return ""
            case "list": return "ffmpeg 8.0.1"
            default: Issue.record("Unexpected Homebrew operation: \(arguments)"); return ""
            }
        })
        await service.install(.ffmpeg)
        #expect(service.states[.ffmpeg]?.location == .homebrew)
        #expect(service.states[.ffmpeg]?.installedVersion == "8.0.1")
        #expect(service.states[.ffmpeg]?.errorMessage == nil)
        #expect(commands.contains(["install", "--formula", "ffmpeg"]))
    }

    @Test
    func libreOfficeUsesTheHomebrewCaskAndExpectedExecutablePaths() {
        #expect(ManagedTool.libreOffice.installationSource == .homebrewCask(name: "libreoffice"))
        #expect(ManagedTool.libreOffice.executableName == "soffice")
        #expect(ManagedToolService.externalPaths(for: .libreOffice).contains(
            "/Applications/LibreOffice.app/Contents/MacOS/soffice"
        ))
    }

    @Test
    func imageToolsUseTheLibvipsHomebrewFormula() {
        #expect(ManagedTool.libvips.installationSource == .homebrewFormula(name: "vips"))
        #expect(ManagedTool.libvips.executableName == "vips")
        #expect(ManagedTool.libvips.recommendationGroup == .utility)
        #expect(ManagedToolService.externalPaths(for: .libvips).contains("/opt/homebrew/bin/vips"))
        #expect(ManagedTool.libvips.normalizedInstalledVersion(from: "vips-8.18.7") == "8.18.7")
        #expect(ManagedTool.libavif.installationSource == .homebrewFormula(name: "libavif"))
        #expect(ManagedTool.libavif.executableName == "avifenc")
        #expect(ManagedTool.libavif.recommendationGroup == .utility)
    }

    @Test
    func fzfUsesTheHomebrewFormulaAndExpectedExecutablePaths() {
        #expect(ManagedTool.fzf.installationSource == .homebrewFormula(name: "fzf"))
        #expect(ManagedTool.fzf.executableName == "fzf")
        #expect(ManagedToolService.externalPaths(for: .fzf).contains("/opt/homebrew/bin/fzf"))
    }

    @Test
    func ripgrepUsesTheHomebrewFormulaAndExpectedExecutablePaths() {
        #expect(ManagedTool.ripgrep.installationSource == .homebrewFormula(name: "ripgrep"))
        #expect(ManagedTool.ripgrep.executableName == "rg")
        #expect(ManagedToolService.externalPaths(for: .ripgrep).contains("/opt/homebrew/bin/rg"))
    }

    @Test
    func kakuUsesTheHomebrewCaskAndExpectedExecutablePaths() {
        #expect(ManagedTool.kaku.installationSource == .homebrewCask(name: "tw93/tap/kakuku"))
        #expect(ManagedTool.kaku.requiredHomebrewTap == "tw93/tap")
        #expect(ManagedTool.kaku.executableName == "kaku")
        #expect(ManagedToolService.externalPaths(for: .kaku).contains(
            "/Applications/Kaku.app/Contents/MacOS/kaku"
        ))
    }

    @Test
    func kekaUsesTheHomebrewCaskAndExpectedExecutablePaths() {
        #expect(ManagedTool.keka.installationSource == .homebrewCask(name: "keka"))
        #expect(ManagedTool.keka.executableName == "keka")
        #expect(ManagedTool.keka.usesNativeApplicationVersion)
        #expect(ManagedToolService.externalPaths(for: .keka).contains(
            "/Applications/Keka.app/Contents/MacOS/Keka"
        ))
    }

    @Test
    func openScreenUsesItsMaintainedHomebrewCaskAndApplicationBundle() {
        #expect(ManagedTool.openScreen.displayName == "OpenScreen")
        #expect(ManagedTool.openScreen.installationSource == .homebrewCask(name: "getopenscreen/openscreen/openscreen"))
        #expect(ManagedTool.openScreen.requiredHomebrewTap == "getopenscreen/openscreen")
        #expect(ManagedTool.openScreen.executableName == "Openscreen")
        #expect(ManagedTool.openScreen.usesNativeApplicationVersion)
        #expect(ManagedTool.openScreen.recommendationGroup == .desktopApplication)
        #expect(ManagedToolService.externalPaths(for: .openScreen) == [
            "/Applications/Openscreen.app/Contents/MacOS/Openscreen"
        ])
    }

    @Test
    func openScreenInstallationUsesItsTapAndFullyQualifiedCask() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("zisla-openscreen-install-\(UUID().uuidString)", isDirectory: true)
        let executable = root.appendingPathComponent("Openscreen.app/Contents/MacOS/Openscreen")
        let infoURL = root.appendingPathComponent("Openscreen.app/Contents/Info.plist")
        let suiteName = "ManagedToolServiceTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer {
            try? FileManager.default.removeItem(at: root)
            defaults.removePersistentDomain(forName: suiteName)
        }
        try FileManager.default.createDirectory(at: executable.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data().write(to: executable)
        let info = [
            "CFBundleIdentifier": "com.etiennelescot.openscreen",
            "CFBundleExecutable": "Openscreen",
            "CFBundlePackageType": "APPL",
            "CFBundleShortVersionString": "1.12.2",
        ]
        try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
            .write(to: infoURL)

        var installed = false
        var commands: [[String]] = []
        let service = ManagedToolService(
            toolsDirectory: root.appendingPathComponent("Tools"),
            bundleURL: root,
            defaults: defaults,
            executableResolver: { tool in
                tool == .openScreen && installed ? (executable, .homebrew) : nil
            },
            homebrewRunner: { arguments, _ in
                commands.append(arguments)
                switch arguments.first {
                case "tap": return ""
                case "info":
                    return #"{"casks":[{"token":"openscreen","full_token":"getopenscreen/openscreen/openscreen","version":"1.12.2"}]}"#
                case "install":
                    installed = true
                    return ""
                default:
                    Issue.record("Unexpected Homebrew command: \(arguments)")
                    return ""
                }
            }
        )

        await service.install(.openScreen)

        #expect(commands == [
            ["tap", "getopenscreen/openscreen"],
            ["info", "--cask", "--json=v2", "getopenscreen/openscreen/openscreen"],
            ["install", "--cask", "getopenscreen/openscreen/openscreen"],
        ])
        #expect(service.states[.openScreen]?.installedVersion == "1.12.2")
        #expect(service.states[.openScreen]?.latestVersion == "1.12.2")
        #expect(service.states[.openScreen]?.location == .homebrew)
        #expect(service.states[.openScreen]?.errorMessage == nil)
    }

    @Test
    func openScreenTapFailureDoesNotAttemptInstall() async throws {
        let suiteName = "ManagedToolServiceTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        var commands: [[String]] = []
        let service = ManagedToolService(
            defaults: defaults,
            homebrewRunner: { arguments, _ in
                commands.append(arguments)
                throw ManagedToolError.homebrewFailed("tap unavailable")
            }
        )

        await service.install(.openScreen)

        #expect(commands == [["tap", "getopenscreen/openscreen"]])
        #expect(service.states[.openScreen]?.location == nil)
        #expect(service.states[.openScreen]?.phase == .idle)
        #expect(service.states[.openScreen]?.errorMessage != nil)
    }

    @Test
    func zshellUsesTheHomebrewCaskAndExpectedExecutablePath() {
        #expect(ManagedTool.zshell.installationSource == .homebrewCask(name: "wzz6423/tap/zshell"))
        #expect(ManagedTool.zshell.requiredHomebrewTap == "wzz6423/tap")
        #expect(ManagedTool.zshell.executableName == "zshell")
        #expect(ManagedTool.zshell.usesNativeApplicationVersion)
        #expect(ManagedToolService.externalPaths(for: .zshell).contains(
            "/Applications/zshell.app/Contents/MacOS/zshell"
        ))
    }

    @Test
    func dockDoorUsesTheHomebrewCaskAndExpectedExecutablePath() {
        #expect(ManagedTool.dockDoor.installationSource == .homebrewCask(name: "dockdoor"))
        #expect(ManagedTool.dockDoor.executableName == "DockDoor")
        #expect(ManagedTool.dockDoor.usesNativeApplicationVersion)
        #expect(ManagedTool.dockDoor.recommendationGroup == .desktopApplication)
        #expect(ManagedToolService.externalPaths(for: .dockDoor).contains(
            "/Applications/DockDoor.app/Contents/MacOS/DockDoor"
        ))
    }

    @Test(arguments: [true, false], [ManagedTool.dockDoor, .quietMD])
    func desktopApplicationReadsAppVersionWithoutLaunchingExecutable(hasVersion: Bool, tool: ManagedTool) async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("zisla-dockdoor-version-\(UUID().uuidString)", isDirectory: true)
        let contents = root.appendingPathComponent("\(tool.displayName).app/Contents", isDirectory: true)
        let executable = contents.appendingPathComponent("MacOS/\(tool.executableName)")
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(
            at: executable.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        var info = [
            "CFBundleIdentifier": "zisla.tests.dockdoor.\(UUID().uuidString)",
            "CFBundleExecutable": tool.executableName,
            "CFBundlePackageType": "APPL",
        ]
        if hasVersion { info["CFBundleShortVersionString"] = "1.18.3" }
        try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
            .write(to: contents.appendingPathComponent("Info.plist"))
        try Data("#!/bin/sh\ntouch \"$0.started\"\necho 99.0.0\n".utf8).write(to: executable)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: executable.path)

        let version = await ManagedToolService.readVersion(of: tool, at: executable)

        #expect(version == (hasVersion ? "1.18.3" : nil))
        #expect(!FileManager.default.fileExists(atPath: executable.path + ".started"))
    }

    @Test
    func desktopApplicationPurposesHaveTranslationsInEveryLanguage() throws {
        for key in [ManagedTool.zshell.purpose, ManagedTool.dockDoor.purpose, ManagedTool.openScreen.purpose, ManagedTool.quietMD.purpose] {
            for language in AppLanguage.allCases {
                let tableURL = Self.localizationURL
                    .appendingPathComponent("\(language.rawValue).lproj", isDirectory: true)
                    .appendingPathComponent("Localizable.strings")
                let table = try #require(
                    NSDictionary(contentsOf: tableURL) as? [String: String],
                    "无法解析 \(language.rawValue) 的 Localizable.strings"
                )
                let expected = try #require(table[key], "\(language.rawValue) 缺少「\(key)」")

                #expect(!expected.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                if language != .simplifiedChinese {
                    #expect(expected != key, "\(language.rawValue) 未翻译「\(key)」")
                }
                #expect(AppLocalization.string(key, language: language) == expected)
            }
        }
    }

    @Test
    func recommendedCatalogIncludesEveryVerifiedHomebrewTool() {
        let expected: [(ManagedTool, ManagedToolInstallationSource, String)] = [
            (.delta, .homebrewFormula(name: "git-delta"), "delta"),
            (.githubCLI, .homebrewFormula(name: "gh"), "gh"),
            (.curl, .homebrewFormula(name: "curl"), "curl"),
            (.wget, .homebrewFormula(name: "wget"), "wget"),
            (.rclone, .homebrewFormula(name: "rclone"), "rclone"),
            (.posting, .homebrewFormula(name: "posting"), "posting"),
            (.poppler, .homebrewFormula(name: "poppler"), "pdftotext"),
            (.libvips, .homebrewFormula(name: "vips"), "vips"),
            (.libavif, .homebrewFormula(name: "libavif"), "avifenc"),
            (.wireshark, .homebrewFormula(name: "wireshark"), "tshark"),
            (.mysql, .homebrewFormula(name: "mysql"), "mysql"),
            (.cmake, .homebrewFormula(name: "cmake"), "cmake"),
            (.gnuMake, .homebrewFormula(name: "make"), "gmake"),
            (.ninja, .homebrewFormula(name: "ninja"), "ninja"),
            (.gcc, .homebrewFormula(name: "gcc"), "gcc-16"),
            (.go, .homebrewFormula(name: "go"), "go"),
            (.rust, .homebrewFormula(name: "rust"), "rustc"),
            (.nodeJS, .homebrewFormula(name: "node"), "node"),
            (.deno, .homebrewFormula(name: "deno"), "deno"),
            (.python, .homebrewFormula(name: "python"), "python3"),
            (.ruby, .homebrewFormula(name: "ruby"), "ruby"),
            (.openJDK17, .homebrewFormula(name: "openjdk@17"), "java"),
            (.maven, .homebrewFormula(name: "maven"), "mvn"),
            (.groovy, .homebrewFormula(name: "groovy"), "groovy"),
            (.cocoaPods, .homebrewFormula(name: "cocoapods"), "pod"),
            (.pyenv, .homebrewFormula(name: "pyenv"), "pyenv"),
            (.pipx, .homebrewFormula(name: "pipx"), "pipx"),
            (.uv, .homebrewFormula(name: "uv"), "uv"),
            (.pnpm, .homebrewFormula(name: "pnpm"), "pnpm"),
            (.tectonic, .homebrewFormula(name: "tectonic"), "tectonic"),
            (.packer, .homebrewFormula(name: "hashicorp/tap/packer"), "packer"),
            (.ytt, .homebrewFormula(name: "ytt"), "ytt"),
            (.dockDoor, .homebrewCask(name: "dockdoor"), "DockDoor"),
            (.openScreen, .homebrewCask(name: "getopenscreen/openscreen/openscreen"), "Openscreen"),
            (.ccSwitch, .homebrewCask(name: "cc-switch"), "cc-switch"),
            (.magpie, .githubRelease(repository: "yetone/magpie-releases"), "magpie"),
        ]

        #expect(ManagedTool.allCases.count == 53)
        #expect(ManagedTool(rawValue: "kero") == nil)
        for (tool, source, executableName) in expected {
            #expect(tool.installationSource == source)
            #expect(tool.executableName == executableName)
        }
        #expect(ManagedTool.packer.requiredHomebrewTap == "hashicorp/tap")
    }

    @Test
    func everyManagedToolAppearsInARecommendationGroup() {
        func count(_ group: ManagedToolRecommendationGroup) -> Int {
            ManagedTool.allCases.filter { $0.recommendationGroup == group }.count
        }

        #expect(count(.terminalEfficiency) == 11)
        #expect(count(.networkAndData) == 7)
        #expect(count(.developmentToolchain) == 21)
        #expect(count(.utility) == 6)
        #expect(count(.desktopApplication) == 8)
    }

    @Test
    func kegOnlyAndVersionedFormulaeUseDiscoverableExecutablePaths() {
        #expect(ManagedToolService.externalPaths(for: .curl).contains(
            "/opt/homebrew/opt/curl/bin/curl"
        ))
        #expect(ManagedToolService.externalPaths(for: .openJDK17).contains(
            "/opt/homebrew/opt/openjdk@17/bin/java"
        ))
        #expect(ManagedToolService.externalPaths(for: .gcc).contains(
            "/opt/homebrew/bin/gcc-16"
        ))
    }

    private static var localizationURL: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Resources/Localization", isDirectory: true)
    }

    @Test
    func parsesTheStableVersionFromHomebrewCaskMetadata() throws {
        let data = Data("""
        {"casks":[{"token":"libreoffice","version":"26.2.5.2"}]}
        """.utf8)

        let version = try ManagedToolService.parseHomebrewCaskInfo(
            data,
            caskName: "libreoffice",
            tool: .libreOffice
        )

        #expect(version == "26.2.5")
        #expect(ManagedTool.libreOffice.normalizedInstalledVersion(from: "LibreOffice 26.2.5.2") == "26.2.5")
    }

    @Test
    func parsesTheStableVersionFromHomebrewFormulaMetadata() throws {
        let data = Data("""
        {"formulae":[{"name":"fzf","versions":{"stable":"0.55.0"}}]}
        """.utf8)

        let version = try ManagedToolService.parseHomebrewFormulaInfo(
            data,
            formulaName: "fzf",
            tool: .fzf
        )

        #expect(version == "0.55.0")
    }

    @Test
    func parseHomebrewFormulaInfoHandlesMultipleFormulae() throws {
        let data = Data("""
        {"formulae":[{"name":"other","versions":{"stable":"1.0.0"}},{"name":"jq","versions":{"stable":"1.7.1"}}]}
        """.utf8)

        let version = try ManagedToolService.parseHomebrewFormulaInfo(
            data,
            formulaName: "jq",
            tool: .jq
        )

        #expect(version == "1.7.1")
    }

    @Test
    func parsesFormulaAliasesAndHomebrewRevisions() throws {
        let pythonData = Data("""
        {"formulae":[{"name":"python@3.14","aliases":["python","python3"],"versions":{"stable":"3.14.7"},"revision":0}]}
        """.utf8)
        let postingData = Data("""
        {"formulae":[{"name":"posting","versions":{"stable":"2.10.0"},"revision":2}]}
        """.utf8)

        #expect(try ManagedToolService.parseHomebrewFormulaInfo(
            pythonData,
            formulaName: "python",
            tool: .python
        ) == "3.14.7")
        #expect(try ManagedToolService.parseHomebrewFormulaInfo(
            postingData,
            formulaName: "posting",
            tool: .posting
        ) == "2.10.0_2")
    }

    @Test
    func parsesTappedCaskMetadataByFullToken() throws {
        let data = Data("""
        {"casks":[{"token":"kakuku","full_token":"tw93/tap/kakuku","version":"0.1.47"}]}
        """.utf8)

        #expect(try ManagedToolService.parseHomebrewCaskInfo(
            data,
            caskName: "tw93/tap/kakuku",
            tool: .kaku
        ) == "0.1.47")
    }

    @Test
    func parsesInstalledHomebrewFormulaVersions() {
        #expect(ManagedToolService.parseHomebrewInstalledVersion(
            "posting 2.10.0_2\n",
            tool: .posting
        ) == "2.10.0_2")
        #expect(ManagedToolService.parseHomebrewInstalledVersion(
            "python@3.14 3.14.6\n",
            tool: .python
        ) == "3.14.6")
        #expect(ManagedToolService.parseHomebrewInstalledVersion("", tool: .fzf) == nil)
    }

    @Test
    func parseHomebrewFormulaInfoFailsWhenFormulaNotFound() {
        let data = Data("""
        {"formulae":[{"name":"other","versions":{"stable":"1.0.0"}}]}
        """.utf8)

        #expect(throws: ManagedToolError.homebrewFailed("无法读取 fzf 的版本信息")) {
            try ManagedToolService.parseHomebrewFormulaInfo(data, formulaName: "fzf", tool: .fzf)
        }
    }

    @Test
    func parseReleaseStripsLeadingVAndPicksTheMatchingAsset() throws {
        let data = releaseJSON(tag: "v7.0.0", assets: [
            "yt-dlp_macos.zip",
            "yt-dlp_macos",
        ])
        let release = try ManagedToolService.parseRelease(data, tool: .ytDLP)
        #expect(release.version == "7.0.0")
        #expect(release.assetURL.lastPathComponent == "yt-dlp_macos")
    }

    @Test
    func parseReleaseFailsWhenNoAssetMatches() {
        let data = releaseJSON(tag: "v7.0.0", assets: ["yt-dlp_linux"])
        #expect(throws: ManagedToolError.assetNotFound(tool: "yt-dlp")) {
            try ManagedToolService.parseRelease(data, tool: .ytDLP)
        }
    }

    @Test
    func parseReleaseRejectsMalformedResponses() {
        #expect(throws: ManagedToolError.self) {
            try ManagedToolService.parseRelease(Data("not json".utf8), tool: .ytDLP)
        }
        #expect(throws: ManagedToolError.self) {
            try ManagedToolService.parseRelease(Data(#"{"assets":[]}"#.utf8), tool: .ytDLP)
        }
    }

    @Test
    func downloadHostsAreRestrictedToGitHub() throws {
        // Without checksum verification, provenance rests on TLS plus the host allowlist alone, so this constraint must hold.
        try ManagedToolService.validate(
            #require(URL(string: "https://github.com/o/r/releases/download/v1/tool"))
        )
        try ManagedToolService.validate(
            #require(URL(string: "https://objects.githubusercontent.com/x"))
        )

        for rejected in [
            "http://github.com/o/r/releases/download/v1/tool",
            "https://evil.example.com/tool",
            "https://github.com.evil.example.com/tool",
            "file:///tmp/tool",
        ] {
            let url = try #require(URL(string: rejected))
            #expect(throws: ManagedToolError.self) {
                try ManagedToolService.validate(url)
            }
        }
    }

    @Test
    func parseReleaseRejectsAnAssetOnAnUntrustedHost() {
        let data = Data("""
        {"tag_name":"v1.0.0","assets":[{"name":"yt-dlp_macos","browser_download_url":"https://evil.example.com/yt-dlp_macos"}]}
        """.utf8)
        #expect(throws: ManagedToolError.untrustedHost("evil.example.com")) {
            try ManagedToolService.parseRelease(data, tool: .ytDLP)
        }
    }

    @Test
    func versionNormalizationKeepsOnlyTheFirstLine() {
        #expect(ManagedToolService.normalizeVersion("7.0.0\n") == "7.0.0")
        #expect(ManagedToolService.normalizeVersion("v7.0.0") == "7.0.0")
        #expect(ManagedToolService.normalizeVersion("2026.06.09\nextra") == "2026.06.09")
        #expect(ManagedToolService.normalizeVersion("   ") == nil)
        #expect(ManagedToolService.normalizeVersion("") == nil)
    }

    @Test
    func executableVersionNormalizationExtractsTheSemanticVersion() {
        #expect(ManagedTool.fzf.normalizedInstalledVersion(from: "0.74.2 (Homebrew)") == "0.74.2")
        #expect(ManagedTool.lazygit.normalizedInstalledVersion(
            from: "commit=, build date=, build source=homebrew, version=0.64.1, os=darwin"
        ) == "0.64.1")
        #expect(ManagedTool.yazi.normalizedInstalledVersion(
            from: "Yazi 26.1.22 (Homebrew 2026-01-22)"
        ) == "26.1.22")
        #expect(ManagedTool.starship.normalizedInstalledVersion(from: "starship 1.26.0") == "1.26.0")
        #expect(ManagedTool.tldr.normalizedInstalledVersion(from: "tldr 3.4.0") == "3.4.0")
        #expect(ManagedTool.tree.normalizedInstalledVersion(from: "tree v2.3.2 (c) 1996") == "2.3.2")
        #expect(ManagedTool.delta.normalizedInstalledVersion(from: "delta 0.19.2") == "0.19.2")
        #expect(ManagedTool.fzf.installDetail.contains("Homebrew"))
    }

    @Test
    func processRunnerDrainsLargeStandardErrorWithoutBlocking() async {
        let result = await ManagedToolService.runProcess(
            URL(fileURLWithPath: "/bin/sh"),
            arguments: ["-c", "i=0; while [ $i -lt 2048 ]; do printf xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx >&2; i=$((i + 1)); done; printf ready"]
        )

        switch result {
        case .success(let output):
            #expect(output == "ready")
        case .failure:
            #expect(Bool(false))
        }
    }

    @Test(arguments: [false, true])
    func homebrewFailureKeepsTheActualErrorFromEitherOutputStream(errorOnStandardError: Bool) async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("brew-error-\(UUID())")
        let suite = "brew-error-\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer {
            try? FileManager.default.removeItem(at: directory)
            defaults.removePersistentDomain(forName: suite)
        }
        let warning = """
        Warning: The following taps are not trusted:
          carvel-dev/carvel
        Homebrew is currently ignoring formulae, casks and commands from these taps.
        """
        let failure = """
        ==> Downloading bottle manifests
        \u{001B}[31mError: Failed to download resource "pipx"\u{001B}[0m
        Download failed: https://example.com/pipx
        curl: (35) TLS connect error
        ==> Fetching downloads for: pipx
        Error: Failed to download resource "pipx"
        curl: (35) TLS connect error
        """
        let executable = try Self.homebrewFixture(
            directory: directory,
            standardOutput: errorOnStandardError ? warning : failure,
            standardError: errorOnStandardError ? failure : warning
        )
        let service = ManagedToolService(defaults: defaults, homebrewExecutable: executable, executableResolver: { _ in nil })

        await service.install(.pipx)

        #expect(service.states[.pipx]?.errorMessage == AppLocalization.text(
            "Homebrew 执行失败：%@", "Error: Failed to download resource \"pipx\"\ncurl: (35) TLS connect error"
        ))
        #expect(service.states[.pipx]?.phase == .idle)
        #expect(service.states[.pipx]?.isInstalled == false)
        #expect(service.states[.uv]?.errorMessage == nil)
    }

    @Test(arguments: [
        (diagnostics: "", standardOutput: false, expected: ""),
        (diagnostics: "Permission denied", standardOutput: false, expected: "Permission denied"),
        (diagnostics: "Warning: A required tap is not trusted\n  example/tools", standardOutput: false,
         expected: "Warning: A required tap is not trusted\nexample/tools"),
        (diagnostics: "Connection refused", standardOutput: true, expected: "Connection refused"),
        (diagnostics: "\r\n  Permission denied\r\n\r\n", standardOutput: false, expected: "Permission denied"),
        (diagnostics: "  Permission denied\n\nPermission denied\n Retry later\nExtra diagnostics", standardOutput: false,
         expected: "Permission denied\nRetry later"),
    ])
    func homebrewFailureFallsBackToDiagnosticsOrExitStatus(sample: (diagnostics: String, standardOutput: Bool, expected: String)) async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("brew-fallback-\(UUID())")
        let suite = "brew-fallback-\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer {
            try? FileManager.default.removeItem(at: directory)
            defaults.removePersistentDomain(forName: suite)
        }
        let executable = try Self.homebrewFixture(
            directory: directory,
            standardOutput: sample.standardOutput ? sample.diagnostics : "",
            standardError: sample.standardOutput ? "" : sample.diagnostics
        )
        let service = ManagedToolService(defaults: defaults, homebrewExecutable: executable, executableResolver: { _ in nil })
        await service.checkLatest(.uv)
        let reason = sample.expected.isEmpty
            ? AppLocalization.text("%@ 退出码 %ld", "brew", 1)
            : sample.expected
        #expect(service.states[.uv]?.errorMessage == AppLocalization.text("Homebrew 执行失败：%@", reason))
        #expect(service.states[.uv]?.phase == .idle)
    }

    @Test
    func homebrewFailureKeepsDiagnosticsBeyondTheCapturePrefix() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("brew-long-error-\(UUID())")
        let suite = "brew-long-error-\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer {
            try? FileManager.default.removeItem(at: directory)
            defaults.removePersistentDomain(forName: suite)
        }
        let executable = try Self.homebrewFixture(
            directory: directory, standardOutput: "",
            standardError: String(repeating: "==> Downloading bottle manifests\n", count: 4096)
                + "Error: Failed to download resource \"uv\"\ncurl: (35) TLS connect error\n"
        )
        let service = ManagedToolService(defaults: defaults, homebrewExecutable: executable, executableResolver: { _ in nil })
        await service.install(.uv)
        #expect(service.states[.uv]?.errorMessage == AppLocalization.text(
            "Homebrew 执行失败：%@", "Error: Failed to download resource \"uv\"\ncurl: (35) TLS connect error"
        ))
    }

    @Test
    func homebrewLaunchFailureUsesTheHomebrewErrorCategory() async throws {
        let suite = "brew-launch-error-\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let executable = FileManager.default.temporaryDirectory.appendingPathComponent("missing-brew-\(UUID())")
        let service = ManagedToolService(defaults: defaults, homebrewExecutable: executable, executableResolver: { _ in nil })
        await service.checkLatest(.uv)
        let message = try #require(service.states[.uv]?.errorMessage)
        #expect(message.hasPrefix(AppLocalization.text("Homebrew 执行失败：%@", "")))
        #expect(!message.contains(AppLocalization.text("安装后无法执行：%@", "")))
        #expect(service.states[.uv]?.phase == .idle)
    }

    @Test
    func homebrewMetadataSuccessIgnoresWarningsAndClearsThePreviousFailure() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("brew-recovery-\(UUID())")
        let suite = "brew-recovery-\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer {
            try? FileManager.default.removeItem(at: directory)
            defaults.removePersistentDomain(forName: suite)
        }
        let executable = try Self.homebrewFixture(directory: directory, standardOutput: "", standardError: "Error: Connection refused")
        let service = ManagedToolService(defaults: defaults, homebrewExecutable: executable, executableResolver: { _ in nil })
        await service.checkLatest(.uv)
        let failure = try #require(service.states[.uv]?.errorMessage)
        await service.checkLatest(.uv, quietly: true)
        #expect(service.states[.uv]?.errorMessage == failure)

        _ = try Self.homebrewFixture(
            directory: directory, standardOutput: #"{"formulae":[{"name":"uv","versions":{"stable":"0.9.5"}}]}"#,
            standardError: "Warning: The following taps are not trusted:\n  example/tools", status: 0
        )
        #expect(await service.checkLatest(.uv) == "0.9.5")
        #expect(service.states[.uv]?.errorMessage == nil)
        #expect(service.states[.uv]?.latestVersion == "0.9.5")
        #expect(service.states[.uv]?.phase == .idle)
    }

    @Test(arguments: AppLanguage.allCases)
    func homebrewFailureLabelsAreTranslatedForEveryLanguage(language: AppLanguage) throws {
        let resources = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Resources/Localization/\(language.rawValue).lproj/Localizable.strings")
        let table = try #require(NSDictionary(contentsOf: resources) as? [String: String])
        for key in ["Homebrew 执行失败：%@", "%@ 退出码 %ld"] {
            let translated = try #require(table[key], "Missing Homebrew error translation for \(language.rawValue)")
            #expect(!translated.isEmpty)
            #expect(AppLocalization.string(key, language: language) == translated)
            if language != .simplifiedChinese { #expect(translated != key) }
        }
        #expect(AppLocalization.format("Homebrew 执行失败：%@", locale: language.locale, ["TLS failure"])
            .contains("TLS failure"))
        let exitStatus = AppLocalization.format("%@ 退出码 %ld", locale: language.locale, ["brew", 17])
        #expect(exitStatus.contains("brew") && exitStatus.contains("17"))
    }

    #if DEBUG
        @Test
        func debugRecommendedToolErrorsAppearImmediatelyAndBlockLiveHomebrew() async throws {
            let suite = "brew-debug-error-\(UUID())"
            let defaults = try #require(UserDefaults(suiteName: suite))
            defer { defaults.removePersistentDomain(forName: suite) }
            let service = ManagedToolService(
                defaults: defaults, executableResolver: { _ in nil },
                homebrewRunner: { _, _ in
                    Issue.record("Simulated tool failures must not execute live Homebrew commands")
                    return ""
                },
                environment: ["ZISLA_DEBUG_RECOMMENDED_TOOL_ERRORS": "1"]
            )
            for tool in [ManagedTool.pipx, .uv] {
                let expected = AppLocalization.text(
                    "Homebrew 执行失败：%@",
                    "Error: Failed to download resource \"\(tool.displayName)\"\ncurl: (35) TLS connect error"
                )
                #expect(service.states[tool]?.errorMessage == expected)
                await service.checkLatest(tool, quietly: true)
                #expect(service.states[tool]?.errorMessage == expected)
                await service.install(tool)
                #expect(service.states[tool]?.errorMessage == expected)
                #expect(service.states[tool]?.phase == .idle)
                #expect(service.states[tool]?.isInstalled == false)
            }
            #expect(service.states[.fzf]?.errorMessage == nil)
            #expect(defaults.data(forKey: "managed-tool-state-cache-v1") == nil)
        }

        @Test(arguments: [[:], ["ZISLA_DEBUG_RECOMMENDED_TOOL_ERRORS": ""], ["ZISLA_DEBUG_RECOMMENDED_TOOL_ERRORS": "0"]])
        func disabledDebugRecommendedToolErrorsUseNormalHomebrew(environment: [String: String]) async throws {
            let suite = "brew-debug-disabled-\(UUID())"
            let defaults = try #require(UserDefaults(suiteName: suite))
            defer { defaults.removePersistentDomain(forName: suite) }
            let service = ManagedToolService(
                defaults: defaults, executableResolver: { _ in nil },
                homebrewRunner: { _, _ in #"{"formulae":[{"name":"uv","versions":{"stable":"0.9.5"}}]}"# },
                environment: environment
            )
            #expect(service.states[.uv]?.errorMessage == nil)
            #expect(await service.checkLatest(.uv) == "0.9.5")
            #expect(service.states[.uv]?.errorMessage == nil)
        }
    #endif

    private static func homebrewFixture(directory: URL, standardOutput: String, standardError: String, status: Int = 1) throws -> URL {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try Data(standardOutput.utf8).write(to: directory.appendingPathComponent("stdout"))
        try Data(standardError.utf8).write(to: directory.appendingPathComponent("stderr"))
        let executable = directory.appendingPathComponent("brew")
        try Data("""
        #!/bin/sh
        fixture_directory="$(/usr/bin/dirname "$0")"
        /bin/cat "$fixture_directory/stderr" >&2
        /bin/cat "$fixture_directory/stdout"
        exit \(status)

        """.utf8).write(to: executable)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: executable.path)
        return executable
    }

    @Test
    func updateIsOnlyReportedWhenBothVersionsAreKnown() {
        var state = ManagedToolState()
        #expect(state.hasUpdate == false)

        state.installedVersion = "7.0.0"
        #expect(state.hasUpdate == false, "只知已装版本时不该谎报有更新")

        state.latestVersion = "7.0.0"
        #expect(state.hasUpdate == false)

        state.latestVersion = "7.1.0"
        #expect(state.hasUpdate)

        state.installedVersion = "7.2.0"
        state.latestVersion = "7.1.0"
        #expect(state.hasUpdate == false)

        state.installedVersion = "7.10.0"
        state.latestVersion = "7.2.0"
        #expect(state.hasUpdate == false)

        state.installedVersion = "7.2.0"
        state.latestVersion = "7.10.0"
        #expect(state.hasUpdate)
    }

    @Test
    func setNetworkProxyDeduplicatesAndInvalidatesOnlyOwnedSessions() async throws {
        let queue = OperationQueue()
        queue.maxConcurrentOperationCount = 1
        let injectedSpy = SessionInvalidationSpy()
        let injectedConfiguration = URLSessionConfiguration.ephemeral
        injectedConfiguration.protocolClasses = [StaticOKURLProtocol.self]
        let injectedSession = URLSession(configuration: injectedConfiguration, delegate: injectedSpy, delegateQueue: queue)
        defer { injectedSession.invalidateAndCancel() }

        var createdSpies: [SessionInvalidationSpy] = []
        var createdSessions: [URLSession] = []
        defer {
            for session in createdSessions { session.invalidateAndCancel() }
        }

        do {
            let service = ManagedToolService(
                toolsDirectory: FileManager.default.temporaryDirectory
                    .appendingPathComponent("zisla-managed-tool-proxy-\(UUID().uuidString)", isDirectory: true),
                session: injectedSession
            )
            service.sessionFactory = { configuration in
                let spy = SessionInvalidationSpy()
                let session = URLSession(configuration: configuration, delegate: spy, delegateQueue: queue)
                createdSpies.append(spy)
                createdSessions.append(session)
                return session
            }

            service.setNetworkProxy(url: "", enabled: false)
            #expect(createdSessions.isEmpty)
            #expect(injectedSpy.invalidationCount == 0)

            service.setNetworkProxy(url: "http://127.0.0.1:7890", enabled: true)
            #expect(createdSessions.count == 1)
            #expect(createdSpies[0].invalidationCount == 0)

            service.setNetworkProxy(url: "http://127.0.0.1:7890", enabled: true)
            #expect(createdSessions.count == 1)
            #expect(createdSpies[0].invalidationCount == 0)

            service.setNetworkProxy(url: "http://127.0.0.1:8080", enabled: true)
            #expect(createdSessions.count == 2)
            #expect(await XCTWaiter.fulfillment(of: [createdSpies[0].invalidated], timeout: 3) == .completed)
            #expect(createdSpies[1].invalidationCount == 0)
            #expect(injectedSpy.invalidationCount == 0)
        }

        #expect(createdSpies.count == 2)
        #expect(await XCTWaiter.fulfillment(of: [createdSpies[1].invalidated], timeout: 3) == .completed)
        #expect(injectedSpy.invalidationCount == 0)

        let url = try #require(URL(string: "https://example.invalid/alive"))
        let (_, response) = try await injectedSession.data(from: url)
        #expect((response as? HTTPURLResponse)?.statusCode == 200)

        do {
            _ = ManagedToolService(
                toolsDirectory: FileManager.default.temporaryDirectory
                    .appendingPathComponent("zisla-managed-tool-injected-\(UUID().uuidString)", isDirectory: true),
                session: injectedSession
            )
        }
        #expect(injectedSpy.invalidationCount == 0)
        let (_, afterDeinitResponse) = try await injectedSession.data(from: url)
        #expect((afterDeinitResponse as? HTTPURLResponse)?.statusCode == 200)
    }

    @Test
    func defaultSharedSessionIsNotInvalidatedWhenServiceDeallocates() async throws {
        var createdSpies: [SessionInvalidationSpy] = []
        let queue = OperationQueue()
        queue.maxConcurrentOperationCount = 1
        do {
            let service = ManagedToolService(
                toolsDirectory: FileManager.default.temporaryDirectory
                    .appendingPathComponent("zisla-managed-tool-shared-\(UUID().uuidString)", isDirectory: true)
            )
            service.sessionFactory = { configuration in
                let spy = SessionInvalidationSpy()
                createdSpies.append(spy)
                return URLSession(configuration: configuration, delegate: spy, delegateQueue: queue)
            }
            service.setNetworkProxy(url: "", enabled: false)
            #expect(createdSpies.isEmpty)
        }
        #expect(createdSpies.isEmpty)
    }

    @Test
    func checkLatestSurfacesLoaderFailuresAsMessages() async {
        let service = ManagedToolService(
            toolsDirectory: FileManager.default.temporaryDirectory
                .appendingPathComponent(UUID().uuidString, isDirectory: true),
            releaseLoader: { _ in throw ManagedToolError.releaseUnavailable("HTTP 503") }
        )
        let version = await service.checkLatest(.ytDLP)
        #expect(version == nil)
        #expect(service.states[.ytDLP]?.errorMessage == "获取版本信息失败：HTTP 503")
        #expect(service.states[.ytDLP]?.phase == .idle)
    }

    @Test
    func checkLatestRecordsTheLatestVersion() async {
        let payload = releaseJSON(tag: "2026.06.09", assets: ["yt-dlp_macos"])
        let service = ManagedToolService(
            toolsDirectory: FileManager.default.temporaryDirectory
                .appendingPathComponent(UUID().uuidString, isDirectory: true),
            releaseLoader: { _ in payload }
        )
        let version = await service.checkLatest(.ytDLP)
        #expect(version == "2026.06.09")
        #expect(service.states[.ytDLP]?.latestVersion == "2026.06.09")
        #expect(service.states[.ytDLP]?.errorMessage == nil)
    }

    @Test
    func failedDownloadedToolValidationKeepsExistingManagedExecutable() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("zisla-managed-tool-update-\(UUID().uuidString)", isDirectory: true)
        let tools = root.appendingPathComponent("Tools", isDirectory: true)
        let executable = tools.appendingPathComponent("yt-dlp", isDirectory: false)
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: tools, withIntermediateDirectories: true)
        let previousContents = Data("#!/bin/sh\necho 2026.06.08\n".utf8)
        try previousContents.write(to: executable)
        try FileManager.default.setAttributes(
            [.posixPermissions: 0o755],
            ofItemAtPath: executable.path
        )

        ManagedToolDownloadURLProtocol.responseData = Data("not an executable".utf8)
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [ManagedToolDownloadURLProtocol.self]
        let service = ManagedToolService(
            toolsDirectory: tools,
            bundleURL: root,
            session: URLSession(configuration: configuration),
            releaseLoader: { [payload = releaseJSON(tag: "2026.06.09", assets: ["yt-dlp_macos"])] _ in
                payload
            }
        )

        await service.install(.ytDLP)

        #expect(try Data(contentsOf: executable) == previousContents)
        #expect(service.states[.ytDLP]?.errorMessage != nil)
    }

    @Test(arguments: ["available", "missing", "broken"])
    func downloadedYTDLPValidatesImpersonationBeforeReplacingExistingBinary(provider: String) async throws {
        let root = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".zisla-ytdlp-validation-\(UUID().uuidString)", isDirectory: true)
        let tools = root.appendingPathComponent("Tools", isDirectory: true)
        let executable = tools.appendingPathComponent("yt-dlp")
        let suite = "ManagedToolServiceTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: tools, withIntermediateDirectories: true)
        let previous = Data("#!/bin/sh\necho 2026.06.08\n".utf8)
        try previous.write(to: executable)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: executable.path)

        let candidate = Data("""
        #!/bin/sh
        if [ "$1" = --version ]; then
          echo 2026.06.09
          exit 0
        fi
        [ "$*" = '--ignore-config --no-plugin-dirs --impersonate= --list-impersonate-targets' ] || exit 64
        case '\(provider)' in
          available) echo 'Chrome-136 Macos-15 curl_cffi' ;;
          missing)
            echo 'Impersonate target "" is not available. You may be missing dependencies required to support this target.' >&2
            exit 1
            ;;
          broken) echo 'curl_cffi load failed' >&2; exit 127 ;;
        esac
        """.utf8)
        ManagedToolDownloadURLProtocol.responseData = candidate
        let receivedProgress = DispatchSemaphore(value: 0)
        ManagedToolDownloadURLProtocol.receivedProgress = receivedProgress
        defer { ManagedToolDownloadURLProtocol.receivedProgress = nil }
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [ManagedToolDownloadURLProtocol.self]
        let service = ManagedToolService(
            toolsDirectory: tools, bundleURL: root,
            session: URLSession(configuration: configuration), defaults: defaults,
            releaseLoader: { [payload = releaseJSON(tag: "2026.06.09", assets: ["yt-dlp_macos"])] _ in payload }
        )
        await service.refreshInstalledVersions()

        var fractions: [Double] = []
        let subscription = service.$states.sink { states in
            if case .downloading(let fraction) = states[.ytDLP]?.phase, fraction > 0 && fraction < 1 {
                fractions.append(fraction)
                receivedProgress.signal()
            }
        }
        await service.install(.ytDLP)
        subscription.cancel()
        #expect(fractions.contains(Double(candidate.count / 2) / Double(candidate.count)))

        if provider == "available" {
            #expect(try Data(contentsOf: executable) == candidate)
            #expect(service.states[.ytDLP]?.installedVersion == "2026.06.09")
            #expect(service.states[.ytDLP]?.errorMessage == nil)
        } else {
            #expect(try Data(contentsOf: executable) == previous)
            #expect(service.states[.ytDLP]?.installedVersion == "2026.06.08")
            #expect(service.states[.ytDLP]?.errorMessage?.contains(
                provider == "missing" ? "Impersonate target" : "curl_cffi load failed"
            ) == true)
        }
        #expect(service.states[.ytDLP]?.location == .managed)
        #expect(service.states[.ytDLP]?.phase == .idle)
        #expect(try FileManager.default.contentsOfDirectory(atPath: tools.path) == ["yt-dlp"])
    }

    @Test
    func rejectsDownloadRedirectedToAnUntrustedHost() async {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("zisla-managed-tool-redirect-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [UntrustedRedirectDownloadURLProtocol.self]
        let service = ManagedToolService(
            toolsDirectory: root.appendingPathComponent("Tools", isDirectory: true),
            bundleURL: root,
            session: URLSession(configuration: configuration),
            releaseLoader: { [payload = releaseJSON(tag: "2026.06.09", assets: ["yt-dlp_macos"])] _ in
                payload
            }
        )

        await service.install(.ytDLP)

        #expect(service.states[.ytDLP]?.errorMessage == "下载地址不可信：evil.example.com")
    }

    @Test
    func rejectsIntermediateUntrustedRedirectHopWithoutContactingIt() async {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("zisla-managed-tool-hop-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        MultiHopRedirectURLProtocol.reset()
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [MultiHopRedirectURLProtocol.self]
        let service = ManagedToolService(
            toolsDirectory: root.appendingPathComponent("Tools", isDirectory: true),
            bundleURL: root,
            session: URLSession(configuration: configuration),
            releaseLoader: { [payload = releaseJSON(tag: "2026.06.09", assets: ["yt-dlp_macos"])] _ in
                payload
            }
        )

        await service.install(.ytDLP)

        #expect(MultiHopRedirectURLProtocol.evilHopHits == 0)
        #expect(service.states[.ytDLP]?.errorMessage == ManagedToolError.untrustedHost("evil.example.com").message)
    }

    @Test
    func allowsTrustedRedirectChainToGitHubObjects() async throws {
        let root = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".zisla-trusted-redirect-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        TrustedRedirectURLProtocol.reset()
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [TrustedRedirectURLProtocol.self]
        let service = ManagedToolService(
            toolsDirectory: root.appendingPathComponent("Tools", isDirectory: true),
            bundleURL: root,
            session: URLSession(configuration: configuration),
            releaseLoader: { [payload = releaseJSON(tag: "2026.06.09", assets: ["yt-dlp_macos"])] _ in
                payload
            }
        )

        await service.install(.ytDLP)

        #expect(TrustedRedirectURLProtocol.requests.count == 2)
        #expect(service.states[.ytDLP]?.installedVersion == "2026.06.09")
        #expect(service.states[.ytDLP]?.errorMessage == nil)
    }

    @Test
    func cancelsDownloadEarlyWhenExpectedContentLengthExceedsLimit() async {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("zisla-managed-tool-oversized-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        OversizedExpectedLengthURLProtocol.reset()
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [OversizedExpectedLengthURLProtocol.self]
        let service = ManagedToolService(
            toolsDirectory: root.appendingPathComponent("Tools", isDirectory: true),
            bundleURL: root,
            session: URLSession(configuration: configuration),
            releaseLoader: { [payload = releaseJSON(tag: "2026.06.09", assets: ["yt-dlp_macos"])] _ in
                payload
            }
        )

        await service.install(.ytDLP)

        #expect(OversizedExpectedLengthURLProtocol.waitForStop())
        #expect(service.states[.ytDLP]?.errorMessage == ManagedToolError.downloadFailed(
            AppLocalization.text("下载文件超过大小限制")
        ).message)
    }

    @Test
    func cancelsStreamingDownloadEarlyWhenReceivedBytesExceedLimit() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("zisla-managed-tool-stream-oversized-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        OversizedStreamingURLProtocol.reset()
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [OversizedStreamingURLProtocol.self]
        let service = ManagedToolService(
            toolsDirectory: root.appendingPathComponent("Tools", isDirectory: true),
            bundleURL: root,
            session: URLSession(configuration: configuration),
            releaseLoader: { _ in Data() }
        )
        let url = try #require(URL(string: "https://github.com/o/r/releases/download/v2026.06.09/yt-dlp_macos"))

        await #expect(throws: ManagedToolError.downloadFailed(AppLocalization.text("下载文件超过大小限制"))) {
            try await service.download(url, for: .ytDLP, maximumBytes: 64)
        }
        #expect(OversizedStreamingURLProtocol.waitForStop())
    }

    @Test(arguments: ["http500", "untrustedFinalURL", "oversized", "moveFailure"])
    func failedDownloadRemovesCFNetworkTemporaryFile(scenario: String) async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("zisla-managed-tool-temp-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let tempDir = FileManager.default.temporaryDirectory
        let marker = Data("zisla-temp-cleanup-\(scenario)-\(UUID().uuidString)".utf8)
        DownloadTempCleanupURLProtocol.scenario = scenario
        DownloadTempCleanupURLProtocol.payload = marker
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [DownloadTempCleanupURLProtocol.self]
        let assetURL = scenario == "moveFailure"
            ? "https://github.com/"
            : "https://github.com/o/r/releases/download/v2026.06.09/yt-dlp_macos"
        let release = Data("""
        {"tag_name":"v2026.06.09","assets":[{"name":"yt-dlp_macos","browser_download_url":"\(assetURL)"}]}
        """.utf8)
        let service = ManagedToolService(
            toolsDirectory: root.appendingPathComponent("Tools", isDirectory: true),
            bundleURL: root,
            session: URLSession(configuration: configuration),
            releaseLoader: { _ in release }
        )

        await service.install(.ytDLP)

        let leaked = ((try? FileManager.default.contentsOfDirectory(atPath: tempDir.path)) ?? [])
            .filter { $0.hasPrefix("CFNetworkDownload_") }
            .filter { (try? Data(contentsOf: tempDir.appendingPathComponent($0))) == marker }
        defer {
            for name in leaked {
                try? FileManager.default.removeItem(at: tempDir.appendingPathComponent(name))
            }
        }
        #expect(service.states[.ytDLP]?.errorMessage != nil)
        #expect(leaked.isEmpty, "Leaked CFNetwork temp files for \(scenario): \(leaked)")
    }

    @Test
    func restoresCachedInstallAndLatestVersionsBeforeRefreshingAgain() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        let tools = root.appendingPathComponent("Tools", isDirectory: true)
        let executable = tools.appendingPathComponent("yt-dlp", isDirectory: false)
        let suiteName = "ManagedToolServiceTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer {
            try? FileManager.default.removeItem(at: root)
            defaults.removePersistentDomain(forName: suiteName)
        }

        try FileManager.default.createDirectory(at: tools, withIntermediateDirectories: true)
        try Data("#!/bin/sh\necho 2026.07.04\n".utf8).write(to: executable)
        try FileManager.default.setAttributes(
            [.posixPermissions: 0o755],
            ofItemAtPath: executable.path
        )

        let payload = releaseJSON(tag: "2026.07.05", assets: ["yt-dlp_macos"])
        let initial = ManagedToolService(
            toolsDirectory: tools,
            bundleURL: root,
            defaults: defaults,
            releaseLoader: { _ in payload },
            executableResolver: { tool in tool == .ytDLP ? (executable, .managed) : nil }
        )
        await initial.refreshInstalledVersions()
        let latest = await initial.checkLatest(.ytDLP, quietly: true)
        #expect(latest == "2026.07.05")

        let restored = ManagedToolService(
            toolsDirectory: tools,
            bundleURL: root,
            defaults: defaults,
            releaseLoader: { _ in throw ManagedToolError.releaseUnavailable("不应请求网络") },
            executableResolver: { tool in tool == .ytDLP ? (executable, .managed) : nil }
        )
        #expect(restored.states[.ytDLP]?.installedVersion == "2026.07.04")
        #expect(restored.states[.ytDLP]?.location == .managed)
        let restoredLatest = await restored.checkLatest(.ytDLP, quietly: true)
        #expect(restoredLatest == "2026.07.05")
    }

    @Test
    func unresolvedToolReportsNotInstalled() async {
        let empty = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        let service = ManagedToolService(
            toolsDirectory: empty,
            bundleURL: empty,
            releaseLoader: { _ in Data() }
        )
        // This directory holds no executables, and yt-dlp is not necessarily installed system-wide, so only the directory resolution part is asserted here.
        #expect(service.resolvedExecutable(for: .ytDLP)?.location != .managed)
    }

    @Test
    func managedExecutableTakesPrecedenceOverBundled() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        let tools = root.appendingPathComponent("Tools", isDirectory: true)
        let helpers = root.appendingPathComponent("Contents/Helpers", isDirectory: true)
        try FileManager.default.createDirectory(at: tools, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: helpers, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        for directory in [tools, helpers] {
            let executable = directory.appendingPathComponent("yt-dlp")
            try Data("#!/bin/sh\necho 1.0.0\n".utf8).write(to: executable)
            try FileManager.default.setAttributes(
                [.posixPermissions: 0o755],
                ofItemAtPath: executable.path
            )
        }

        let service = ManagedToolService(
            toolsDirectory: tools,
            bundleURL: root,
            releaseLoader: { _ in Data() }
        )
        let resolved = try #require(service.resolvedExecutable(for: .ytDLP))
        #expect(resolved.location == .managed)
        #expect(resolved.url.path.hasPrefix(tools.resolvingSymlinksInPath().path))
    }

    @Test
    func ccSwitchAndMagpieAreRecommendedDesktopApplicationsWithLocalizedPurposes() throws {
        #expect(ManagedTool.ccSwitch.displayName == "CC Switch")
        #expect(ManagedTool.ccSwitch.installationSource == .homebrewCask(name: "cc-switch"))
        #expect(ManagedTool.ccSwitch.executableName == "cc-switch")
        #expect(ManagedTool.ccSwitch.recommendationGroup == .desktopApplication)
        #expect(ManagedTool.ccSwitch.usesNativeApplicationVersion)
        #expect(ManagedToolService.externalPaths(for: .ccSwitch) == ["/Applications/CC Switch.app/Contents/MacOS/cc-switch"])

        #expect(ManagedTool.magpie.displayName == "Magpie")
        #expect(ManagedTool.magpie.installationSource == .githubRelease(repository: "yetone/magpie-releases"))
        #expect(ManagedTool.magpie.executableName == "magpie")
        #expect(ManagedTool.magpie.applicationBundleName == "magpie.app")
        #expect(ManagedTool.magpie.applicationBundleIdentifier == "com.yetone.magpie")
        #expect(ManagedTool.magpie.recommendationGroup == .desktopApplication)
        #expect(ManagedTool.magpie.usesNativeApplicationVersion)
        #expect(ManagedToolService.externalPaths(for: .magpie) == ["/Applications/magpie.app/Contents/MacOS/magpie"])
        #if arch(arm64)
            #expect(ManagedTool.magpie.matchesAsset(name: "magpie-darwin-arm64.zip"))
            #expect(!ManagedTool.magpie.matchesAsset(name: "magpie-darwin-amd64.zip"))
        #else
            #expect(ManagedTool.magpie.matchesAsset(name: "magpie-darwin-amd64.zip"))
            #expect(!ManagedTool.magpie.matchesAsset(name: "magpie-darwin-arm64.zip"))
        #endif
        #expect(!ManagedTool.magpie.matchesAsset(name: "magpie-darwin-arm64.zip.sha256"))

        let packageRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let localizationDir = packageRoot.appendingPathComponent("Resources/Localization", isDirectory: true)
        let lprojs = try FileManager.default.contentsOfDirectory(at: localizationDir, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "lproj" }
        #expect(lprojs.count == 17)
        for lproj in lprojs {
            let table = try #require(NSDictionary(contentsOf: lproj.appendingPathComponent("Localizable.strings")) as? [String: String])
            for key in ["AI 编码工具配置与代理切换", "AI 账号聚合与本地路由网关"] {
                let value = try #require(table[key], "\(lproj.lastPathComponent) missing \(key)")
                #expect(!value.isEmpty)
            }
        }
    }
}

private final class SessionInvalidationSpy: NSObject, URLSessionDelegate, @unchecked Sendable {
    let invalidated = XCTestExpectation(description: "URLSession invalidated")
    private let count = OSAllocatedUnfairLock(initialState: 0)

    var invalidationCount: Int {
        count.withLock { $0 }
    }

    func urlSession(_ session: URLSession, didBecomeInvalidWithError error: Error?) {
        count.withLock { $0 += 1 }
        invalidated.fulfill()
    }
}

private final class StaticOKURLProtocol: URLProtocol, @unchecked Sendable {
    nonisolated override class func canInit(with request: URLRequest) -> Bool { true }
    nonisolated override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    nonisolated override func startLoading() {
        let response = HTTPURLResponse(
            url: request.url!, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: nil
        )!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocolDidFinishLoading(self)
    }

    nonisolated override func stopLoading() {}
}

private final class ManagedToolDownloadURLProtocol: URLProtocol, @unchecked Sendable {
    nonisolated(unsafe) static var responseData = Data()
    nonisolated(unsafe) static var receivedProgress: DispatchSemaphore?

    nonisolated override class func canInit(with request: URLRequest) -> Bool { true }
    nonisolated override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let response = HTTPURLResponse(
            url: request.url!,
            statusCode: 200,
            httpVersion: nil,
            headerFields: ["Content-Type": "application/octet-stream", "Content-Length": String(Self.responseData.count)]
        )!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        let middle = Self.responseData.count / 2
        client?.urlProtocol(self, didLoad: Self.responseData.prefix(middle))
        _ = Self.receivedProgress?.wait(timeout: .now() + 2)
        client?.urlProtocol(self, didLoad: Self.responseData.dropFirst(middle))
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

private final class UntrustedRedirectDownloadURLProtocol: URLProtocol, @unchecked Sendable {
    nonisolated override class func canInit(with request: URLRequest) -> Bool { true }
    nonisolated override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let response = HTTPURLResponse(
            url: URL(string: "https://evil.example.com/yt-dlp_macos")!,
            statusCode: 200,
            httpVersion: nil,
            headerFields: ["Content-Type": "application/octet-stream"]
        )!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data("untrusted executable".utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

private final class MultiHopRedirectURLProtocol: URLProtocol, @unchecked Sendable {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var _evilHopHits = 0
    static var evilHopHits: Int { lock.withLock { _evilHopHits } }

    static func reset() {
        lock.withLock { _evilHopHits = 0 }
    }

    nonisolated override class func canInit(with request: URLRequest) -> Bool { true }
    nonisolated override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let url = request.url!
        if url.host == "github.com" {
            let hop = URL(string: "http://evil.example.com/hop")!
            let response = HTTPURLResponse(url: url, statusCode: 302, httpVersion: nil, headerFields: ["Location": hop.absoluteString])!
            client?.urlProtocol(self, wasRedirectedTo: URLRequest(url: hop), redirectResponse: response)
        } else if url.host == "evil.example.com" {
            Self.lock.withLock { Self._evilHopHits += 1 }
            let finalURL = URL(string: "https://objects.githubusercontent.com/yt-dlp_macos")!
            let response = HTTPURLResponse(url: url, statusCode: 302, httpVersion: nil, headerFields: ["Location": finalURL.absoluteString])!
            client?.urlProtocol(self, wasRedirectedTo: URLRequest(url: finalURL), redirectResponse: response)
        } else {
            let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: Data("ok".utf8))
            client?.urlProtocolDidFinishLoading(self)
        }
    }

    override func stopLoading() {}
}

private final class TrustedRedirectURLProtocol: URLProtocol, @unchecked Sendable {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var _requests: [URL] = []
    static var requests: [URL] { lock.withLock { _requests } }

    static func reset() {
        lock.withLock { _requests = [] }
    }

    nonisolated override class func canInit(with request: URLRequest) -> Bool { true }
    nonisolated override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let url = request.url!
        Self.lock.withLock { Self._requests.append(url) }
        if url.host == "github.com" {
            let finalURL = URL(string: "https://objects.githubusercontent.com/yt-dlp_macos")!
            let response = HTTPURLResponse(url: url, statusCode: 302, httpVersion: nil, headerFields: ["Location": finalURL.absoluteString])!
            client?.urlProtocol(self, wasRedirectedTo: URLRequest(url: finalURL), redirectResponse: response)
        } else {
            let payload = Data("""
            #!/bin/sh
            if [ "$1" = --version ]; then
              echo 2026.06.09
            elif [ "$*" = '--ignore-config --no-plugin-dirs --impersonate= --list-impersonate-targets' ]; then
              echo 'Chrome-136 Macos-15 curl_cffi'
            else
              exit 64
            fi
            """.utf8)
            let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: ["Content-Length": String(payload.count)])!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: payload)
            client?.urlProtocolDidFinishLoading(self)
        }
    }

    override func stopLoading() {}
}

private final class OversizedExpectedLengthURLProtocol: URLProtocol, @unchecked Sendable {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var _stopSignal = DispatchSemaphore(value: 0)
    nonisolated(unsafe) private static var _wasStopped = false
    private let stateLock = NSLock()
    private var finished = false
    private let stopped = DispatchSemaphore(value: 0)

    static func reset() {
        lock.withLock {
            _stopSignal = DispatchSemaphore(value: 0)
            _wasStopped = false
        }
    }

    static func waitForStop() -> Bool {
        let signal = lock.withLock { _stopSignal }
        _ = signal.wait(timeout: .now() + 1)
        return lock.withLock { _wasStopped }
    }

    nonisolated override class func canInit(with request: URLRequest) -> Bool { true }
    nonisolated override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let response = HTTPURLResponse(
            url: request.url!,
            statusCode: 200,
            httpVersion: nil,
            headerFields: ["Content-Length": String(512 * 1024 * 1024 + 1)]
        )!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        // Send >512 bytes to flush CFNetwork's URLProtocol buffer so task KVO fires before EOF.
        client?.urlProtocol(self, didLoad: Data(repeating: 0x41, count: 1024))
        // Wait off the URLProtocol queue so stopLoading() can run immediately on cancellation.
        let stopped = self.stopped
        let client = self.client
        DispatchQueue.global().async {
            if stopped.wait(timeout: .now() + 2) == .timedOut {
                let shouldFinish = self.stateLock.withLock {
                    guard !self.finished else { return false }
                    self.finished = true
                    return true
                }
                if shouldFinish { client?.urlProtocolDidFinishLoading(self) }
            }
        }
    }

    override func stopLoading() {
        let stoppedEarly = stateLock.withLock {
            guard !finished else { return false }
            finished = true
            return true
        }
        if stoppedEarly {
            let signal = Self.lock.withLock {
                Self._wasStopped = true
                return Self._stopSignal
            }
            signal.signal()
        }
        stopped.signal()
    }
}

private final class OversizedStreamingURLProtocol: URLProtocol, @unchecked Sendable {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var _stopSignal = DispatchSemaphore(value: 0)
    nonisolated(unsafe) private static var _wasStopped = false
    private let stateLock = NSLock()
    private var finished = false
    private let stopped = DispatchSemaphore(value: 0)

    static func reset() {
        lock.withLock {
            _stopSignal = DispatchSemaphore(value: 0)
            _wasStopped = false
        }
    }

    static func waitForStop() -> Bool {
        let signal = lock.withLock { _stopSignal }
        _ = signal.wait(timeout: .now() + 1)
        return lock.withLock { _wasStopped }
    }

    nonisolated override class func canInit(with request: URLRequest) -> Bool { true }
    nonisolated override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        // Omit Content-Length to exercise streaming received-byte cancellation.
        let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        // Send >512 bytes to flush CFNetwork's URLProtocol buffer so task KVO fires before EOF.
        client?.urlProtocol(self, didLoad: Data(repeating: 0x42, count: 1024))
        let stopped = self.stopped
        let client = self.client
        DispatchQueue.global().async {
            if stopped.wait(timeout: .now() + 2) == .timedOut {
                let shouldFinish = self.stateLock.withLock {
                    guard !self.finished else { return false }
                    self.finished = true
                    return true
                }
                if shouldFinish { client?.urlProtocolDidFinishLoading(self) }
            }
        }
    }

    override func stopLoading() {
        let stoppedEarly = stateLock.withLock {
            guard !finished else { return false }
            finished = true
            return true
        }
        if stoppedEarly {
            let signal = Self.lock.withLock {
                Self._wasStopped = true
                return Self._stopSignal
            }
            signal.signal()
        }
        stopped.signal()
    }
}

private final class DownloadTempCleanupURLProtocol: URLProtocol, @unchecked Sendable {
    nonisolated(unsafe) static var scenario = ""
    nonisolated(unsafe) static var payload = Data("payload".utf8)

    nonisolated override class func canInit(with request: URLRequest) -> Bool { true }
    nonisolated override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let statusCode = Self.scenario == "http500" ? 500 : 200
        let url = Self.scenario == "untrustedFinalURL"
            ? URL(string: "https://evil.example.com/yt-dlp_macos")!
            : request.url!
        let headers: [String: String] = Self.scenario == "oversized"
            ? ["Content-Length": String(512 * 1024 * 1024 + 1)]
            : [:]
        let response = HTTPURLResponse(url: url, statusCode: statusCode, httpVersion: nil, headerFields: headers)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Self.payload)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}
