import Foundation
import os
import ZislaCore

/// Tool management for the download page: locating, checking for updates, and installing managed components.
@MainActor
public final class ManagedToolService: ObservableObject {
    @Published public private(set) var states: [ManagedTool: ManagedToolState] = [:]

    private let toolsDirectory: URL
    private let applicationsDirectory: URL
    private let bundleURL: URL
    private var session: URLSession
    private var ownsSession = false
    var sessionFactory: (URLSessionConfiguration) -> URLSession = { URLSession(configuration: $0) }
    private var releaseLoader: (String) async throws -> Data
    private let usesDefaultReleaseLoader: Bool
    private var networkProxyURL = ""
    private var networkProxyEnabled = false
    private let defaults: UserDefaults
    private let homebrewExecutable: URL?
    private var refreshedInstalledVersions = Set<ManagedTool>()
    private var latestVersionCheckedAt: [ManagedTool: Date] = [:]
    private let executableResolver: ((ManagedTool) -> (url: URL, location: ManagedToolState.Location)?)?
    private let homebrewRunner: (([String], [String: String]) async throws -> String)?
    private let automaticUpdateSleep: @Sendable (Duration) async throws -> Void
    private var automaticUpdateTask: Task<Void, Never>?
    private var automaticUpdateTools: [ManagedTool] = []
    private var automaticUpdatePassInProgress = false
    #if DEBUG
        private var debugHomebrewErrors: [String: String] = [:]
    #endif

    private static let dependencyTools: Set<ManagedTool> = [.ytDLP, .ffmpeg, .libreOffice, .libvips, .libavif]
    private static let cacheKey = "managed-tool-state-cache-v1"
    private static let latestVersionCacheLifetime: TimeInterval = 5 * 60
    private static let maximumDownloadBytes = 512 * 1024 * 1024
    private static let maximumZipInfoOutputBytes = 16 * 1024 * 1024

    public init(
        toolsDirectory: URL = AppPaths.managedTools,
        applicationsDirectory: URL = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Applications", isDirectory: true),
        bundleURL: URL = Bundle.main.bundleURL,
        session: URLSession = .shared,
        defaults: UserDefaults = .standard,
        releaseLoader: ((String) async throws -> Data)? = nil,
        homebrewExecutable: URL? = nil,
        executableResolver: ((ManagedTool) -> (url: URL, location: ManagedToolState.Location)?)? = nil,
        homebrewRunner: (([String], [String: String]) async throws -> String)? = nil,
        automaticUpdateSleep: @escaping @Sendable (Duration) async throws -> Void = {
            try await Task.sleep(for: $0)
        },
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) {
        self.toolsDirectory = toolsDirectory
        self.applicationsDirectory = applicationsDirectory
        self.bundleURL = bundleURL
        self.session = session
        self.usesDefaultReleaseLoader = releaseLoader == nil
        self.defaults = defaults
        self.homebrewExecutable = homebrewExecutable ?? Self.defaultHomebrewExecutable()
        self.releaseLoader = releaseLoader ?? Self.makeReleaseLoader(session: session)
        self.executableResolver = executableResolver
        self.homebrewRunner = homebrewRunner
        self.automaticUpdateSleep = automaticUpdateSleep
        for tool in ManagedTool.allCases { states[tool] = ManagedToolState() }
        restoreCachedStates()
        #if DEBUG
            if environment["ZISLA_DEBUG_RECOMMENDED_TOOL_ERRORS"] == "1" {
                for tool in [ManagedTool.pipx, .uv] {
                    let diagnostic = """
                    Warning: The following taps are not trusted:
                      carvel-dev/carvel
                    Homebrew is currently ignoring formulae, casks and commands from these taps.
                    ==> Downloading bottle manifests
                    \u{001B}[31mError: Failed to download resource "\(tool.displayName)"\u{001B}[0m
                    Download failed: https://example.com/\(tool.executableName)
                    curl: (35) TLS connect error
                    ==> Fetching downloads for: \(tool.executableName)
                    Error: Failed to download resource "\(tool.displayName)"
                    curl: (35) TLS connect error
                    """
                    let output = AIAgentProcessOutput(status: 1, standardOutput: Data(), standardError: diagnostic, didTimeout: false)
                    let summary = Self.homebrewFailureSummary(output, executable: URL(fileURLWithPath: "/usr/bin/brew"))
                    debugHomebrewErrors[tool.executableName] = summary
                    states[tool]?.errorMessage = ManagedToolError.homebrewFailed(summary).message
                }
            }
        #endif
    }

    isolated deinit {
        automaticUpdateTask?.cancel()
        if ownsSession && session !== URLSession.shared {
            session.finishTasksAndInvalidate()
        }
    }

    public func setAutomaticUpdatesEnabled(recommendedTools: Bool, dependencyTools: Bool) {
        let tools = ManagedTool.allCases.filter {
            Self.dependencyTools.contains($0) ? dependencyTools : recommendedTools
        }
        guard automaticUpdateTools != tools else { return }
        automaticUpdateTools = tools
        let previousTask = automaticUpdateTask
        previousTask?.cancel()
        guard !tools.isEmpty else { return }
        automaticUpdateTask = Task { [weak self, automaticUpdateSleep] in
            // Wait for any in-flight package transaction before beginning the newly enabled scope.
            await previousTask?.value
            while !Task.isCancelled {
                await self?.updateInstalledTools(tools)
                do {
                    try Task.checkCancellation()
                    try await automaticUpdateSleep(.seconds(24 * 60 * 60))
                } catch {
                    return
                }
            }
        }
    }

    public func setNetworkProxyURL(_ value: String) {
        setNetworkProxy(url: value, enabled: true)
    }

    public func setNetworkProxy(url: String, enabled: Bool) {
        guard (url, enabled) != (networkProxyURL, networkProxyEnabled) else { return }
        networkProxyURL = url
        networkProxyEnabled = enabled
        guard usesDefaultReleaseLoader else { return }
        if ownsSession && session !== URLSession.shared {
            session.finishTasksAndInvalidate()
        }
        session = sessionFactory(NetworkProxy.sessionConfiguration(from: url, enabled: enabled))
        ownsSession = true
        releaseLoader = Self.makeReleaseLoader(session: session)
    }

    private var processEnvironment: [String: String] {
        NetworkProxy.environment(
            from: networkProxyURL,
            enabled: networkProxyEnabled,
            base: ProcessInfo.processInfo.environment
        )
    }

    private static func makeReleaseLoader(session: URLSession) -> (String) async throws -> Data {
        { repository in
            let url = URL(string: "https://api.github.com/repos/\(repository)/releases/latest")!
            var request = URLRequest(url: url)
            request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
            request.timeoutInterval = 20
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                let code = (response as? HTTPURLResponse)?.statusCode ?? -1
                throw ManagedToolError.releaseUnavailable("HTTP \(code)")
            }
            return data
        }
    }

    // MARK: - Locating

    /// Resolution order: Zisla-downloaded > bundled > system-installed.
    /// The downloaded build wins, otherwise clicking "Update" would be pointless.
    public func resolvedExecutable(for tool: ManagedTool) -> (url: URL, location: ManagedToolState.Location)? {
        if let executableResolver { return executableResolver(tool) }
        if let bundleName = tool.applicationBundleName {
            let executable = applicationsDirectory.appendingPathComponent(bundleName)
                .appendingPathComponent("Contents/MacOS/\(tool.executableName)")
            if let trusted = trustedExecutable(executable) {
                return (trusted, .external(executable.path))
            }
        } else if !tool.usesHomebrew || tool == .ffmpeg {
            let managed = toolsDirectory.appendingPathComponent(tool.executableName, isDirectory: false)
            if let trusted = trustedExecutable(managed) {
                return (trusted, .managed)
            }
            let bundled = bundleURL
                .appendingPathComponent("Contents/Helpers", isDirectory: true)
                .appendingPathComponent(tool.executableName, isDirectory: false)
            if let trusted = trustedExecutable(bundled) {
                return (trusted, .bundled)
            }
        }
        for path in Self.externalPaths(for: tool) {
            if let trusted = trustedExecutable(URL(fileURLWithPath: path)) {
                return (trusted, tool.usesHomebrew ? .homebrew : .external(path))
            }
        }
        return nil
    }

    static func externalPaths(for tool: ManagedTool) -> [String] {
        // Paths for Cask applications.
        if tool == .libreOffice {
            return [
                "/Applications/LibreOffice.app/Contents/MacOS/soffice",
                "/Applications/OpenOffice.app/Contents/MacOS/soffice",
                "/opt/homebrew/bin/soffice",
                "/usr/local/bin/soffice",
            ]
        }
        if tool == .kaku {
            return [
                "/opt/homebrew/bin/kaku",
                "/Applications/Kaku.app/Contents/MacOS/kaku",
            ]
        }
        if tool == .zshell {
            return ["/Applications/zshell.app/Contents/MacOS/zshell"]
        }
        if tool == .dockDoor {
            return ["/Applications/DockDoor.app/Contents/MacOS/DockDoor"]
        }
        if tool == .ccSwitch {
            return ["/Applications/CC Switch.app/Contents/MacOS/cc-switch"]
        }
        if tool == .magpie {
            return ["/Applications/magpie.app/Contents/MacOS/magpie"]
        }
        if tool == .markdownPreview {
            return [
                "/opt/homebrew/bin/mdp",
                "/Applications/Markdown Preview.app/Contents/Resources/bin/markdown-preview",
            ]
        }
        if tool == .quietMD {
            return ["/Applications/quiet.md.app/Contents/MacOS/quiet_md"]
        }
        if tool == .keka {
            return [
                "/opt/homebrew/bin/keka",
                "/Applications/Keka.app/Contents/MacOS/Keka",
            ]
        }
        if tool == .openScreen {
            return ["/Applications/Openscreen.app/Contents/MacOS/Openscreen"]
        }

        // Common paths for command-line tools.
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let commonPaths = [
            "/opt/homebrew/bin/\(tool.executableName)",
            "/usr/local/bin/\(tool.executableName)",
            "\(home)/.local/bin/\(tool.executableName)",
        ]
        switch tool {
        case .curl:
            return [
                "/opt/homebrew/opt/curl/bin/curl",
                "/usr/local/opt/curl/bin/curl",
            ] + commonPaths
        case .openJDK17:
            return [
                "/opt/homebrew/opt/openjdk@17/bin/java",
                "/usr/local/opt/openjdk@17/bin/java",
            ] + commonPaths
        default:
            return commonPaths
        }
    }

    private func trustedExecutable(_ url: URL) -> URL? {
        // Shares the same trusted directory chain check as the existing yt-dlp resolution, so no file writable by others gets executed.
        YTDLPResolver.isTrustedExecutable(url) ? url.resolvingSymlinksInPath() : nil
    }

    /// Refreshes every tool's install status and version (no network access).
    public func refreshInstalledVersions() async {
        for tool in ManagedTool.allCases {
            // install() writes its own final state; stale resolution results must not overwrite it during installation.
            guard states[tool]?.isBusy != true else { continue }
            guard !refreshedInstalledVersions.contains(tool) else { continue }
            guard let resolved = resolvedExecutable(for: tool) else {
                states[tool]?.installedVersion = nil
                states[tool]?.location = nil
                refreshedInstalledVersions.insert(tool)
                persistCachedStates()
                continue
            }
            let version = await installedVersion(of: tool, at: resolved.url)
            // Version reads take about a second, during which installation may finish; discard stale resolution results and let the next refresh correct them.
            guard states[tool]?.isBusy != true,
                  resolvedExecutable(for: tool)?.url == resolved.url
            else { continue }
            states[tool]?.location = resolved.location
            states[tool]?.installedVersion = version
            refreshedInstalledVersions.insert(tool)
            persistCachedStates()
        }
    }

    private func installedVersion(of tool: ManagedTool, at executableURL: URL) async -> String? {
        guard case .homebrewFormula(let formulaName) = tool.installationSource else {
            return await Self.readVersion(of: tool, at: executableURL, environment: processEnvironment)
        }
        if let output = try? await runHomebrew(["list", "--versions", "--formula", formulaName]),
           let version = Self.parseHomebrewInstalledVersion(output, tool: tool) {
            return version
        }
        return await Self.readVersion(of: tool, at: executableURL, environment: processEnvironment)
    }

    static func readVersion(
        of tool: ManagedTool,
        at url: URL,
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) async -> String? {
        if tool.usesNativeApplicationVersion {
            return nativeApplicationVersion(at: url)
        }
        guard case .success(let output) = await runProcess(
            url,
            arguments: tool.versionArguments,
            environment: environment,
            timeout: 30
        ) else {
            return nil
        }
        return tool.normalizedInstalledVersion(from: output)
    }

    private static func nativeApplicationVersion(at executableURL: URL) -> String? {
        guard let appPath = executableURL.pathComponents.first(where: { $0.hasSuffix(".app") }) else {
            return nil
        }
        guard let appIndex = executableURL.pathComponents.firstIndex(of: appPath) else { return nil }
        let appURL = URL(fileURLWithPath: String(
            executableURL.pathComponents.prefix(appIndex + 1).joined(separator: "/")
        ))
        // Bundle caches Info.plist across replacements, so an update must read the current file.
        guard let data = try? Data(contentsOf: appURL.appendingPathComponent("Contents/Info.plist")),
              let info = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
        else { return nil }
        return info["CFBundleShortVersionString"] as? String
    }

    /// Normalize a version by trimming whitespace and stripping a leading v.
    nonisolated static func normalizeVersion(_ raw: String) -> String? {
        let trimmed = raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .components(separatedBy: .newlines)
            .first?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard let trimmed, !trimmed.isEmpty else { return nil }
        return trimmed.hasPrefix("v") ? String(trimmed.dropFirst()) : trimmed
    }

    static func parseHomebrewCaskInfo(_ data: Data, caskName: String, tool: ManagedTool) throws -> String {
        let token = caskName.split(separator: "/").last.map(String.init)
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let casks = root["casks"] as? [[String: Any]],
              let cask = casks.first(where: {
                  ($0["token"] as? String) == caskName
                      || ($0["full_token"] as? String) == caskName
                      || ($0["token"] as? String) == token
              }),
              let version = cask["version"] as? String,
              let normalized = tool.normalizedInstalledVersion(from: version)
        else {
            throw ManagedToolError.homebrewFailed(AppLocalization.text("无法读取 %@ 的版本信息", caskName))
        }
        return normalized
    }

    static func parseHomebrewFormulaInfo(_ data: Data, formulaName: String, tool: ManagedTool) throws -> String {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let formulae = root["formulae"] as? [[String: Any]],
              let formula = formulae.first(where: {
                  ($0["name"] as? String) == formulaName
                      || ($0["full_name"] as? String) == formulaName
                      || (($0["aliases"] as? [String])?.contains(formulaName) == true)
              }),
              let versions = formula["versions"] as? [String: Any],
              let version = versions["stable"] as? String,
              let normalized = tool.normalizedInstalledVersion(from: version)
        else {
            throw ManagedToolError.homebrewFailed(AppLocalization.text("无法读取 %@ 的版本信息", formulaName))
        }
        let revision = formula["revision"] as? Int ?? 0
        return revision > 0 ? "\(normalized)_\(revision)" : normalized
    }

    static func parseHomebrewInstalledVersion(_ output: String, tool: ManagedTool) -> String? {
        guard let line = output.split(whereSeparator: \.isNewline).first,
              let version = line.split(whereSeparator: \.isWhitespace).last
        else { return nil }
        return tool.normalizedInstalledVersion(from: String(version))
    }

    // MARK: - Latest version lookup

    struct Release: Sendable, Equatable {
        let version: String
        let assetURL: URL
    }

    /// The GitHub API is used only to obtain the version number and asset URL, never to download content.
    static func parseRelease(
        _ data: Data,
        tool: ManagedTool
    ) throws -> Release {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw ManagedToolError.releaseUnavailable(AppLocalization.text("响应不是合法 JSON"))
        }
        guard let tag = root["tag_name"] as? String,
              let version = normalizeVersion(tag)
        else {
            throw ManagedToolError.releaseUnavailable(AppLocalization.text("响应缺少版本号"))
        }
        let assets = root["assets"] as? [[String: Any]] ?? []
        let matched = assets.first { asset in
            guard let name = asset["name"] as? String else { return false }
            return tool.matchesAsset(name: name)
        }
        guard let matched,
              let urlString = matched["browser_download_url"] as? String,
              let url = URL(string: urlString)
        else {
            throw ManagedToolError.assetNotFound(tool: tool.displayName)
        }
        try validate(url)
        return Release(version: version, assetURL: url)
    }

    /// Without checksum verification, provenance rests entirely on GitHub's TLS, so HTTPS is required and hosts are restricted.
    nonisolated static func validate(_ url: URL) throws {
        guard url.scheme?.lowercased() == "https", let host = url.host?.lowercased() else {
            throw ManagedToolError.untrustedHost(url.host ?? AppLocalization.text("非 HTTPS 地址"))
        }
        let trusted = host == "github.com"
            || host == "objects.githubusercontent.com"
            || host.hasSuffix(".githubusercontent.com")
        guard trusted else { throw ManagedToolError.untrustedHost(host) }
    }

    /// `quietly` supports automatic background checks when entering Settings: failures (such as being offline) do not write errorMessage,
    /// preventing inline version information from being replaced by an error the user did not trigger.
    @discardableResult
    public func checkLatest(_ tool: ManagedTool, quietly: Bool = false) async -> String? {
        guard states[tool]?.isBusy != true else { return states[tool]?.latestVersion }
        if quietly,
           let latestVersion = states[tool]?.latestVersion,
           let checkedAt = latestVersionCheckedAt[tool],
           Date().timeIntervalSince(checkedAt) < Self.latestVersionCacheLifetime {
            return latestVersion
        }
        if !quietly { states[tool]?.errorMessage = nil }
        states[tool]?.phase = .checking
        defer { states[tool]?.phase = .idle }
        do {
            let latestVersion: String
            switch tool.installationSource {
            case .githubRelease(let repository):
                let data = try await releaseLoader(repository)
                latestVersion = try Self.parseRelease(data, tool: tool).version
            case .homebrewCask(let caskName):
                let output = try await runHomebrew(["info", "--cask", "--json=v2", caskName])
                latestVersion = try Self.parseHomebrewCaskInfo(
                    Data(output.utf8),
                    caskName: caskName,
                    tool: tool
                )
            case .homebrewFormula(let formulaName):
                let output = try await runHomebrew(["info", "--formula", "--json=v2", formulaName])
                latestVersion = try Self.parseHomebrewFormulaInfo(
                    Data(output.utf8),
                    formulaName: formulaName,
                    tool: tool
                )
            }
            states[tool]?.latestVersion = latestVersion
            latestVersionCheckedAt[tool] = Date()
            persistCachedStates()
            return latestVersion
        } catch let error as ManagedToolError {
            if !quietly { states[tool]?.errorMessage = error.message }
        } catch {
            if !quietly {
                states[tool]?.errorMessage = ManagedToolError
                    .releaseUnavailable(error.localizedDescription).message
            }
        }
        return nil
    }

    // MARK: - Download and install

    func updateInstalledTools(_ tools: [ManagedTool] = ManagedTool.allCases) async {
        // A disabled scheduler may still be finishing a Homebrew transaction when enabled again.
        guard !automaticUpdatePassInProgress else { return }
        automaticUpdatePassInProgress = true
        defer { automaticUpdatePassInProgress = false }
        for tool in tools {
            guard !Task.isCancelled else { return }
            guard states[tool]?.isBusy != true else { continue }
            guard let resolved = resolvedExecutable(for: tool) else {
                states[tool]?.installedVersion = nil
                states[tool]?.location = nil
                continue
            }
            states[tool]?.phase = .checking
            states[tool]?.errorMessage = nil
            states[tool]?.location = resolved.location
            defer { states[tool]?.phase = .idle }
            do {
                switch tool.installationSource {
                case .githubRelease(let repository):
                    try await installGitHubRelease(tool, repository: repository, updatingExisting: resolved.url)
                case .homebrewCask(let name):
                    try await upgradeHomebrewTool(tool, name: name, kind: "--cask")
                case .homebrewFormula(let name):
                    try await upgradeHomebrewTool(tool, name: name, kind: "--formula")
                }
            } catch is CancellationError {
                return
            } catch {
                states[tool]?.errorMessage = (error as? ManagedToolError)?.message
                    ?? ManagedToolError.downloadFailed(error.localizedDescription).message
            }
        }
        persistCachedStates()
    }

    private func upgradeHomebrewTool(_ tool: ManagedTool, name: String, kind: String) async throws {
        let installed = try await runHomebrew(["list", "--versions", kind, name])
        guard let version = Self.parseHomebrewInstalledVersion(installed, tool: tool) else { return }
        states[tool]?.installedVersion = version
        states[tool]?.location = .homebrew
        try Task.checkCancellation()
        let metadata = try await runHomebrew(["info", kind, "--json=v2", name])
        let latest = try kind == "--cask"
            ? Self.parseHomebrewCaskInfo(Data(metadata.utf8), caskName: name, tool: tool)
            : Self.parseHomebrewFormulaInfo(Data(metadata.utf8), formulaName: name, tool: tool)
        states[tool]?.latestVersion = latest
        guard version.compare(latest, options: .numeric) == .orderedAscending else { return }
        try Task.checkCancellation()
        // Executable discovery also finds unmanaged apps; only registered Homebrew packages may be upgraded.
        let current = try await runHomebrew(["list", "--versions", kind, name])
        guard let currentVersion = Self.parseHomebrewInstalledVersion(current, tool: tool) else { return }
        states[tool]?.installedVersion = currentVersion
        guard currentVersion.compare(latest, options: .numeric) == .orderedAscending else { return }
        guard resolvedExecutable(for: tool) != nil else { return }
        try Task.checkCancellation()
        states[tool]?.phase = .installing
        // Let an in-flight package transaction finish when the user disables scheduling.
        let updated = try await Task {
            _ = try await self.runHomebrew(["upgrade", kind, name])
            return try await self.runHomebrew(["list", "--versions", kind, name])
        }.value
        states[tool]?.installedVersion = Self.parseHomebrewInstalledVersion(updated, tool: tool)
        refreshedInstalledVersions.remove(tool)
    }

    /// Installs or updates a component using its declared source.
    public func install(_ tool: ManagedTool) async {
        // Rendering may lag behind state, allowing repeated taps; discard later installs to prevent two tasks from racing over files and state.
        guard states[tool]?.isBusy != true else { return }
        states[tool]?.errorMessage = nil
        states[tool]?.phase = .checking
        do {
            if let tap = tool.requiredHomebrewTap {
                _ = try await runHomebrew(["tap", tap])
            }
            switch tool.installationSource {
            case .githubRelease(let repository):
                try await installGitHubRelease(
                    tool, repository: repository,
                    updatingExisting: tool.applicationBundleName == nil ? nil : resolvedExecutable(for: tool)?.url
                )
            case .homebrewCask(let caskName):
                try await installHomebrewCask(tool, caskName: caskName)
            case .homebrewFormula(let formulaName):
                try await installHomebrewFormula(tool, formulaName: formulaName)
            }
            states[tool]?.phase = .idle
        } catch let error as ManagedToolError {
            states[tool]?.errorMessage = error.message
            states[tool]?.phase = .idle
        } catch {
            states[tool]?.errorMessage = ManagedToolError
                .downloadFailed(error.localizedDescription).message
            states[tool]?.phase = .idle
        }
    }

    private static func defaultHomebrewExecutable() -> URL? {
        let candidates = [
            URL(fileURLWithPath: "/opt/homebrew/bin/brew"),
            URL(fileURLWithPath: "/usr/local/bin/brew"),
        ]
        return candidates.first { YTDLPResolver.isTrustedExecutable($0) }
    }

    private func runHomebrew(_ arguments: [String]) async throws -> String {
        #if DEBUG
            if let name = arguments.last, let error = debugHomebrewErrors[name] {
                throw ManagedToolError.homebrewFailed(error)
            }
        #endif
        if let homebrewRunner { return try await homebrewRunner(arguments, processEnvironment) }
        guard let homebrewExecutable else { throw ManagedToolError.homebrewUnavailable }
        let output: AIAgentProcessOutput
        do {
            output = try await AIAgentProcessRunner.run(
                executableURL: homebrewExecutable,
                arguments: arguments,
                environment: processEnvironment,
                timeout: nil,
                maximumOutputBytes: 256 * 1024,
                maximumErrorBytes: 64 * 1024,
                maximumErrorTailBytes: 16 * 1024
            )
        } catch {
            throw ManagedToolError.homebrewFailed(error.localizedDescription)
        }
        guard output.status == 0 else {
            throw ManagedToolError.homebrewFailed(Self.homebrewFailureSummary(output, executable: homebrewExecutable))
        }
        return String(decoding: output.standardOutput, as: UTF8.self)
    }

    private static func homebrewFailureSummary(_ output: AIAgentProcessOutput, executable: URL) -> String {
        let lines = [output.standardError, String(decoding: output.standardOutput, as: UTF8.self)]
            .flatMap { diagnostic in
                diagnostic.replacingOccurrences(of: #"\x1B\[[0-?]*[ -/]*[@-~]"#, with: "", options: .regularExpression)
                    .components(separatedBy: .newlines)
                    .map { $0.trimmingCharacters(in: .whitespaces) }
                    .filter { !$0.isEmpty }
            }
        let errors = lines.filter { $0.hasPrefix("Error:") || $0.hasPrefix("curl: (") }
        var seen = Set<String>()
        let summary = (errors.isEmpty ? lines : errors)
            .filter { seen.insert($0).inserted }
            .prefix(2)
            .joined(separator: "\n")
        return summary.isEmpty
            ? AppLocalization.text("%@ 退出码 %ld", executable.lastPathComponent, Int(output.status))
            : summary
    }

    private func installGitHubRelease(_ tool: ManagedTool, repository: String, updatingExisting: URL? = nil) async throws {
        let data = try await releaseLoader(repository)
        let release = try Self.parseRelease(data, tool: tool)
        states[tool]?.latestVersion = release.version

        if let updatingExisting {
            guard resolvedExecutable(for: tool)?.url == updatingExisting,
                  let version = await installedVersion(of: tool, at: updatingExisting)
            else { return }
            states[tool]?.installedVersion = version
            guard version.compare(release.version, options: .numeric) == .orderedAscending else { return }
            try Task.checkCancellation()
        }

        states[tool]?.phase = .downloading(0)
        let downloaded = try await download(release.assetURL, for: tool)
        defer { try? FileManager.default.removeItem(at: downloaded.deletingLastPathComponent()) }

        states[tool]?.phase = .installing
        let (executable, version) = try await install(downloaded, as: tool, updatingExisting: updatingExisting)
        states[tool]?.installedVersion = version
        states[tool]?.location = tool.applicationBundleName == nil ? .managed : .external(executable.path)
        refreshedInstalledVersions.insert(tool)
        persistCachedStates()
    }

    private func installHomebrewCask(_ tool: ManagedTool, caskName: String) async throws {
        let metadata = try await runHomebrew(["info", "--cask", "--json=v2", caskName])
        states[tool]?.latestVersion = try Self.parseHomebrewCaskInfo(
            Data(metadata.utf8),
            caskName: caskName,
            tool: tool
        )

        states[tool]?.phase = .installing
        let action = states[tool]?.isInstalled == true ? "upgrade" : "install"
        _ = try await runHomebrew([action, "--cask", caskName])
        refreshedInstalledVersions.remove(tool)

        guard let resolved = resolvedExecutable(for: tool) else {
            throw ManagedToolError.notExecutable(tool.displayName)
        }
        guard let version = await installedVersion(of: tool, at: resolved.url) else {
            throw ManagedToolError.notExecutable(tool.displayName)
        }
        states[tool]?.installedVersion = version
        states[tool]?.location = resolved.location
        states[tool]?.latestVersion = version
        refreshedInstalledVersions.insert(tool)
        persistCachedStates()
    }

    private func installHomebrewFormula(_ tool: ManagedTool, formulaName: String) async throws {
        let metadata = try await runHomebrew(["info", "--formula", "--json=v2", formulaName])
        states[tool]?.latestVersion = try Self.parseHomebrewFormulaInfo(
            Data(metadata.utf8),
            formulaName: formulaName,
            tool: tool
        )

        states[tool]?.phase = .installing
        let action = states[tool]?.isInstalled == true ? "upgrade" : "install"
        _ = try await runHomebrew([action, "--formula", formulaName])
        refreshedInstalledVersions.remove(tool)

        guard let resolved = resolvedExecutable(for: tool) else {
            throw ManagedToolError.notExecutable(tool.displayName)
        }
        guard let version = await installedVersion(of: tool, at: resolved.url) else {
            throw ManagedToolError.notExecutable(tool.displayName)
        }
        states[tool]?.installedVersion = version
        states[tool]?.location = resolved.location
        states[tool]?.latestVersion = version
        refreshedInstalledVersions.insert(tool)
        persistCachedStates()
    }

    // MARK: - Cached state

    private func restoreCachedStates() {
        guard let data = defaults.data(forKey: Self.cacheKey),
              let cachedStates = try? JSONDecoder().decode(
                  [String: CachedToolState].self,
                  from: data
              )
        else { return }

        for tool in ManagedTool.allCases {
            guard let cached = cachedStates[tool.rawValue] else { continue }
            var state = states[tool] ?? ManagedToolState()
            state.installedVersion = cached.installedVersion
            state.location = cached.location?.stateLocation
            state.latestVersion = cached.latestVersion
            states[tool] = state
            latestVersionCheckedAt[tool] = cached.latestVersionCheckedAt
        }
    }

    private func persistCachedStates() {
        let pairs: [(String, CachedToolState)] = ManagedTool.allCases.compactMap { tool in
            let state = states[tool] ?? ManagedToolState()
            guard state.location != nil || state.latestVersion != nil else { return nil }
            return (
                tool.rawValue,
                CachedToolState(
                    installedVersion: state.installedVersion,
                    location: state.location.map(CachedToolState.Location.init),
                    latestVersion: state.latestVersion,
                    latestVersionCheckedAt: latestVersionCheckedAt[tool] ?? .distantPast
                )
            )
        }
        let cachedStates = Dictionary(uniqueKeysWithValues: pairs)
        guard let data = try? JSONEncoder().encode(cachedStates) else { return }
        defaults.set(data, forKey: Self.cacheKey)
    }

    private struct CachedToolState: Codable {
        enum Location: Codable {
            case managed
            case bundled
            case external(String)
            case homebrew

            init(_ location: ManagedToolState.Location) {
                switch location {
                case .managed: self = .managed
                case .bundled: self = .bundled
                case .external(let path): self = .external(path)
                case .homebrew: self = .homebrew
                }
            }

            var stateLocation: ManagedToolState.Location {
                switch self {
                case .managed: .managed
                case .bundled: .bundled
                case .external(let path): .external(path)
                case .homebrew: .homebrew
                }
            }
        }

        let installedVersion: String?
        let location: Location?
        let latestVersion: String?
        let latestVersionCheckedAt: Date
    }

    func download(_ url: URL, for tool: ManagedTool, maximumBytes: Int64 = Int64(maximumDownloadBytes)) async throws -> URL {
        try Self.validate(url)
        var request = URLRequest(url: url)
        request.timeoutInterval = 300
        let progress = ManagedDownloadProgress(maximumBytes: maximumBytes) { [weak self] fraction in
            guard let self, case .downloading(let previous) = states[tool]?.phase,
                  Int(fraction * 100) > Int(previous * 100) else { return }
            states[tool]?.phase = .downloading(fraction)
        }
        let temporaryURL: URL
        let response: URLResponse
        do {
            (temporaryURL, response) = try await session.download(for: request, delegate: progress)
        } catch {
            if let rejectionError = progress.rejectionError {
                throw rejectionError
            }
            throw error
        }
        defer { try? FileManager.default.removeItem(at: temporaryURL) }
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw ManagedToolError.downloadFailed(
                "HTTP \((response as? HTTPURLResponse)?.statusCode ?? -1)"
            )
        }
        guard let finalURL = http.url else {
            throw ManagedToolError.downloadFailed(AppLocalization.text("无效的 HTTP 响应"))
        }
        try Self.validate(finalURL)
        if response.expectedContentLength > maximumBytes {
            throw ManagedToolError.downloadFailed(AppLocalization.text("下载文件超过大小限制"))
        }
        let downloadedSize = try FileManager.default.attributesOfItem(atPath: temporaryURL.path)[.size] as? NSNumber
        guard downloadedSize?.int64Value ?? 0 <= maximumBytes else {
            throw ManagedToolError.downloadFailed(AppLocalization.text("下载文件超过大小限制"))
        }
        // The temporary file from download(for:) is reclaimed right after this await, so move it into a directory we own first.
        let workDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("zisla-tool-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: workDirectory, withIntermediateDirectories: true)
        let destination = workDirectory.appendingPathComponent(url.lastPathComponent)
        do {
            try FileManager.default.moveItem(at: temporaryURL, to: destination)
            return destination
        } catch {
            try? FileManager.default.removeItem(at: workDirectory)
            throw error
        }
    }

    private func install(_ executable: URL, as tool: ManagedTool, updatingExisting: URL? = nil) async throws -> (URL, String) {
        if let bundleName = tool.applicationBundleName {
            return try await installApplicationArchive(
                executable, as: tool, bundleName: bundleName, updatingExisting: updatingExisting
            )
        }
        let fileManager = FileManager.default
        try fileManager.createDirectory(at: toolsDirectory, withIntermediateDirectories: true)
        let destination = toolsDirectory.appendingPathComponent(
            tool.executableName,
            isDirectory: false
        )
        // Land on a temporary name in the same directory and then replace, so a half-finished overwrite cannot leave a broken file behind.
        let staging = toolsDirectory.appendingPathComponent(
            ".\(tool.executableName).\(UUID().uuidString)",
            isDirectory: false
        )
        if fileManager.fileExists(atPath: staging.path) {
            try fileManager.removeItem(at: staging)
        }
        defer { try? fileManager.removeItem(at: staging) }
        try fileManager.copyItem(at: executable, to: staging)
        try fileManager.setAttributes([.posixPermissions: 0o755], ofItemAtPath: staging.path)
        guard let version = await Self.readVersion(of: tool, at: staging, environment: processEnvironment) else {
            throw ManagedToolError.notExecutable(tool.displayName)
        }
        _ = try await Self.runProcess(
            staging,
            arguments: ["--ignore-config", "--no-plugin-dirs", "--impersonate=", "--list-impersonate-targets"],
            environment: processEnvironment,
            timeout: 30
        ).get()

        if let updatingExisting {
            try Task.checkCancellation()
            guard resolvedExecutable(for: tool)?.url == updatingExisting else { throw CancellationError() }
        }

        if fileManager.fileExists(atPath: destination.path) {
            _ = try fileManager.replaceItemAt(destination, withItemAt: staging)
        } else {
            try fileManager.moveItem(at: staging, to: destination)
        }
        guard let trusted = trustedExecutable(destination) else {
            throw ManagedToolError.notExecutable(destination.lastPathComponent)
        }
        return (trusted, version)
    }

    static func validateApplicationArchive(entries: String, details: String, bundleName: String) throws {
        let paths = entries.split(whereSeparator: \.isNewline)
        guard !paths.isEmpty, paths.allSatisfy({ path in
            let components = path.split(separator: "/")
            return !path.contains("\\")
                && !components.contains("..") && !components.contains(".")
                && path.hasPrefix(bundleName + "/")
        }) else {
            throw ManagedToolError.notExecutable(bundleName)
        }
        let lines = details.split(whereSeparator: \.isNewline)
        guard !lines.contains(where: { $0.hasPrefix("l") }),
              let summaryLine = lines.last,
              let match = summaryLine.prefixMatch(of: #/^\d+ files?, (\d+) bytes uncompressed, /#),
              let size = Int(match.1),
              size <= maximumDownloadBytes
        else {
            throw ManagedToolError.notExecutable(bundleName)
        }
    }

    private func installApplicationArchive(
        _ archive: URL, as tool: ManagedTool, bundleName: String, updatingExisting: URL?
    ) async throws -> (URL, String) {
        guard case .success(let entries) = await Self.runProcess(
            URL(fileURLWithPath: "/usr/bin/zipinfo"),
            arguments: ["-1", archive.path],
            timeout: 30,
            maximumOutputBytes: Self.maximumZipInfoOutputBytes
        ), case .success(let details) = await Self.runProcess(
            URL(fileURLWithPath: "/usr/bin/zipinfo"),
            arguments: ["-l", archive.path],
            timeout: 30,
            maximumOutputBytes: Self.maximumZipInfoOutputBytes
        ) else {
            throw ManagedToolError.notExecutable(tool.displayName)
        }
        try Self.validateApplicationArchive(entries: entries, details: details, bundleName: bundleName)

        let fileManager = FileManager.default
        let destination = updatingExisting?.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            ?? applicationsDirectory.appendingPathComponent(bundleName, isDirectory: true)
        try fileManager.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
        let staging = destination.deletingLastPathComponent().appendingPathComponent(".\(tool.rawValue)-\(UUID().uuidString)", isDirectory: true)
        try fileManager.createDirectory(at: staging, withIntermediateDirectories: true)
        defer { try? fileManager.removeItem(at: staging) }
        guard case .success = await Self.runProcess(
            URL(fileURLWithPath: "/usr/bin/ditto"), arguments: ["-x", "-k", archive.path, staging.path], timeout: 60
        ) else {
            throw ManagedToolError.notExecutable(tool.displayName)
        }
        let application = staging.appendingPathComponent(bundleName, isDirectory: true)
        let executable = application.appendingPathComponent("Contents/MacOS/\(tool.executableName)")
        guard let expectedIdentifier = tool.applicationBundleIdentifier,
              Bundle(url: application)?.bundleIdentifier == expectedIdentifier,
              trustedExecutable(executable) != nil,
              let version = await Self.readVersion(of: tool, at: executable),
              case .success = await Self.runProcess(
                  URL(fileURLWithPath: "/usr/bin/codesign"),
                  arguments: ["--verify", "--deep", "--strict", application.path], timeout: 30
              )
        else {
            throw ManagedToolError.notExecutable(tool.displayName)
        }
        try Task.checkCancellation()
        if let updatingExisting {
            guard resolvedExecutable(for: tool)?.url == updatingExisting else { throw CancellationError() }
        }
        if fileManager.fileExists(atPath: destination.path) {
            _ = try fileManager.replaceItemAt(destination, withItemAt: application)
        } else {
            try fileManager.moveItem(at: application, to: destination)
        }
        return (destination.appendingPathComponent("Contents/MacOS/\(tool.executableName)"), version)
    }

    static func runProcess(
        _ executable: URL,
        arguments: [String],
        environment: [String: String] = ProcessInfo.processInfo.environment,
        timeout: TimeInterval? = nil,
        maximumOutputBytes: Int = 256 * 1024
    ) async -> Result<String, ManagedToolError> {
        do {
            let output = try await AIAgentProcessRunner.run(
                executableURL: executable,
                arguments: arguments,
                environment: environment,
                timeout: timeout,
                maximumOutputBytes: maximumOutputBytes,
                maximumErrorBytes: 64 * 1024
            )
            guard output.status == 0 else {
                let message = [output.standardError, String(decoding: output.standardOutput, as: UTF8.self)]
                    .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                    .first { !$0.isEmpty }
                return .failure(.notExecutable(
                    message ?? AppLocalization.text("%@ 退出码 %ld", executable.lastPathComponent, Int(output.status))
                ))
            }
            guard !output.standardOutputTruncated else {
                return .failure(.notExecutable(
                    AppLocalization.text("%@ 输出超过大小限制", executable.lastPathComponent)
                ))
            }
            return .success(String(decoding: output.standardOutput, as: UTF8.self))
        } catch {
            return .failure(.notExecutable(error.localizedDescription))
        }
    }
}

private final class ManagedDownloadProgress: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    private let observations = OSAllocatedUnfairLock<[NSKeyValueObservation]>(uncheckedState: [])
    private let failure = OSAllocatedUnfairLock<ManagedToolError?>(uncheckedState: nil)
    private let maximumBytes: Int64
    private let report: @MainActor @Sendable (Double) -> Void

    init(maximumBytes: Int64, report: @escaping @MainActor @Sendable (Double) -> Void) {
        self.maximumBytes = maximumBytes
        self.report = report
    }

    var rejectionError: ManagedToolError? {
        failure.withLock { $0 }
    }

    func urlSession(_ session: URLSession, didCreateTask task: URLSessionTask) {
        // URLSession's progress also counts setup. Only the byte counters describe the file.
        let checkLimit: @Sendable (URLSessionTask) -> Bool = { [weak self] task in
            guard let self else { return false }
            let expected = task.countOfBytesExpectedToReceive
            let received = task.countOfBytesReceived
            guard expected > maximumBytes || received > maximumBytes else { return true }
            recordFailure(.downloadFailed(AppLocalization.text("下载文件超过大小限制")))
            task.cancel()
            return false
        }
        let expectedObservation = task.observe(\.countOfBytesExpectedToReceive) { task, _ in
            _ = checkLimit(task)
        }
        let receivedObservation = task.observe(\.countOfBytesReceived) { [report] task, _ in
            guard checkLimit(task) else { return }
            let expected = task.countOfBytesExpectedToReceive
            guard expected > 0 else { return }
            let fraction = min(1, Double(task.countOfBytesReceived) / Double(expected))
            Task { @MainActor in report(fraction) }
        }
        observations.withLock { $0 = [expectedObservation, receivedObservation] }
    }

    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping (URLRequest?) -> Void
    ) {
        guard let url = request.url else {
            recordFailure(.downloadFailed(AppLocalization.text("无效的 HTTP 响应")))
            task.cancel()
            completionHandler(nil)
            return
        }
        do {
            try ManagedToolService.validate(url)
            completionHandler(request)
        } catch {
            recordFailure((error as? ManagedToolError) ?? .downloadFailed(error.localizedDescription))
            task.cancel()
            completionHandler(nil)
        }
    }

    private func recordFailure(_ error: ManagedToolError) {
        failure.withLock { current in
            if current == nil { current = error }
        }
    }
}
