import Foundation

// ---------------------------------------------------------------------------
// keymap.json: per-app command shortcuts
//
// The grammar recognizes a command ("reload", "go back", "zoom in"); the
// keymap turns it into a key combination for the frontmost app's bundle id.
// Commands the frontmost app has no entry for decline instead of guessing.
// `scroll`, `press`, `type`, `open` and the session-control words are
// grammar-native and never need a keymap entry. The `descriptions` block
// gives each command the natural phrasing the press route scores: a request
// like "go to the previous page" is matched against the descriptions like
// element labels.
// ---------------------------------------------------------------------------

/// The keymap loaded from `keymap.json` (see `defaultURL`).
public struct Keymap: Sendable {
    /// Browser bundle ids: they all share one browser command block.
    public var browsers: Set<String>
    /// Commands per scope: `"*"` for every app, otherwise a bundle id.
    public var commands: [String: [String: KeyCombo]]
    /// The natural phrasing of every command: the press route's element list.
    public var descriptions: [String: String]
    /// Where the file was loaded from, for error messages.
    public var path: URL

    public init(
        browsers: Set<String>, commands: [String: [String: KeyCombo]],
        descriptions: [String: String], path: URL
    ) {
        self.browsers = browsers
        self.commands = commands
        self.descriptions = descriptions
        self.path = path
    }

    /// The repository root, derived from this file's location.
    private static var repoRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent() // SkyfallCore
            .deletingLastPathComponent() // Sources
            .deletingLastPathComponent() // swift
            .deletingLastPathComponent() // repo root
    }

    /// The copy inside the packaged app when there is one, else the file at
    /// the repo root (the CLI and tests run from a checkout). `#filePath` names
    /// a folder that exists only on the Mac that built the app.
    static func defaultURL(resources: URL? = Bundle.main.resourceURL) -> URL {
        if let bundled = resources?.appendingPathComponent("keymap.json"),
           FileManager.default.fileExists(atPath: bundled.path)
        {
            return bundled
        }
        return repoRoot.appendingPathComponent("keymap.json")
    }

    private struct FileStamp: Equatable {
        let mtimeSec: Int
        let mtimeNsec: Int
        let fileSize: off_t
        let inode: UInt64
    }

    private final class Cache: @unchecked Sendable {
        private let lock = NSLock()
        private var entries: [String: (stamp: FileStamp, keymap: Keymap)] = [:]

        func get(path: String, stamp: FileStamp) -> Keymap? {
            lock.lock()
            defer { lock.unlock() }
            guard let entry = entries[path], entry.stamp == stamp else { return nil }
            return entry.keymap
        }

        func set(path: String, stamp: FileStamp, keymap: Keymap) {
            lock.lock()
            entries[path] = (stamp, keymap)
            lock.unlock()
        }
    }

    private static let cache = Cache()

    private static func fileStamp(for path: URL) -> FileStamp? {
        var st = stat()
        guard stat(path.path, &st) == 0 else { return nil }
        return FileStamp(
            mtimeSec: st.st_mtimespec.tv_sec,
            mtimeNsec: st.st_mtimespec.tv_nsec,
            fileSize: st.st_size,
            inode: st.st_ino
        )
    }

    /// Load `keymap.json`; `url` overrides the default location (tests).
    /// Cached in memory keyed by path, mtime, size, and inode.
    public static func load(url: URL? = nil) throws -> Keymap {
        let path = url ?? defaultURL()
        let key = path.standardizedFileURL.path
        let stamp = fileStamp(for: path)
        if let stamp, let cached = cache.get(path: key, stamp: stamp) {
            return cached
        }
        let text = try String(contentsOf: path, encoding: .utf8)
        guard let json = JSON.parseOptional(text) else {
            throw SkyfallError("keymap.json: bad JSON in \(path.path)")
        }
        var browsers: Set<String> = []
        if let list = json.get("browsers")?.arrayValue {
            for item in list {
                if let bundle = item.stringValue { browsers.insert(bundle) }
            }
        }
        var commands: [String: [String: KeyCombo]] = [:]
        if let scopes = json.get("commands")?.objectValue {
            for (scope, entries) in scopes {
                var combos: [String: KeyCombo] = [:]
                for (name, value) in entries.objectValue ?? [] {
                    guard let machine = value.stringValue else { continue }
                    guard let combo = KeyCombo(machine: machine) else {
                        throw SkyfallError("keymap.json: \(scope).\(name) = \(machine) is not a key combination")
                    }
                    combos[name] = combo
                }
                commands[scope] = combos
            }
        }
        var descriptions: [String: String] = [:]
        if let entries = json.get("descriptions")?.objectValue {
            for (name, value) in entries {
                if let text = value.stringValue { descriptions[name] = text }
            }
        }
        let loaded = Keymap(browsers: browsers, commands: commands, descriptions: descriptions, path: path)
        if let stamp {
            cache.set(path: key, stamp: stamp, keymap: loaded)
        }
        return loaded
    }

    /// The command table for a bundle id: the `"*"` block, then the app's own
    /// scope, then the browser block (the later blocks win).
    public func table(bundleId: String?) -> [String: KeyCombo] {
        var table = commands["*"] ?? [:]
        guard let bundleId else { return table }
        for scope in [bundleId, browserScope(bundleId)] {
            guard let scope, let entries = commands[scope] else { continue }
            for (name, combo) in entries {
                table[name] = combo
            }
        }
        return table
    }

    /// The natural phrasing of a command, for the press route's scoring.
    public func description(of command: String) -> String? {
        descriptions[command]
    }

    /// The browser block a bundle id belongs to: an exact match, or a helper
    /// process under it (a live Safari reports
    /// `com.apple.Safari.SandboxBroker` and shares Safari's block).
    private func browserScope(_ bundleId: String) -> String? {
        if browsers.contains(bundleId) { return bundleId }
        for browser in browsers.sorted() where bundleId.hasPrefix(browser + ".") {
            return browser
        }
        return nil
    }

    /// The key combination for `command` in the frontmost app, or `nil` when
    /// the app has no entry (the cascade declines instead).
    public func combo(bundleId: String?, command: String) -> KeyCombo? {
        table(bundleId: bundleId)[command]
    }
}