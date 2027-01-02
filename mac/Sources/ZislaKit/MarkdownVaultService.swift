import CryptoKit
import Darwin
import Foundation

public struct MarkdownVaultEntry: Codable, Equatable, Identifiable, Sendable {
    public let id: UUID
    public var displayName: String
    public var path: String
    public var bookmarkData: Data?
    public var isObsidianVault: Bool

    public init(
        id: UUID = UUID(),
        displayName: String,
        path: String,
        bookmarkData: Data? = nil,
        isObsidianVault: Bool = false
    ) {
        self.id = id
        self.displayName = displayName
        self.path = path
        self.bookmarkData = bookmarkData
        self.isObsidianVault = isObsidianVault
    }
}

public struct MarkdownVaultFileVersion: Codable, Equatable, Sendable {
    public let modifiedAtNanoseconds: Int64
    public let contentHash: String
    public let fileSize: Int64

    public var modifiedAt: Date {
        Date(timeIntervalSince1970: Double(modifiedAtNanoseconds) / 1_000_000_000)
    }

    public init(modifiedAtNanoseconds: Int64, contentHash: String, fileSize: Int64) {
        self.modifiedAtNanoseconds = modifiedAtNanoseconds
        self.contentHash = contentHash
        self.fileSize = fileSize
    }
}

public struct MarkdownVaultNoteSummary: Equatable, Identifiable, Sendable {
    public let id: String
    public let vaultID: UUID
    public let vaultName: String
    public let relativePath: String
    public let title: String
    public let tags: [String]
    public let wikilinks: [String]
    public let excerpt: String
    public let modifiedAt: Date
    public let fileSize: Int64

    public var fileName: String {
        (relativePath as NSString).lastPathComponent
    }

    public var fileStem: String {
        let name = fileName
        if name.lowercased().hasSuffix(".md") {
            return String(name.dropLast(3))
        }
        return name
    }

    public init(
        id: String,
        vaultID: UUID,
        vaultName: String,
        relativePath: String,
        title: String,
        tags: [String],
        wikilinks: [String],
        excerpt: String,
        modifiedAt: Date,
        fileSize: Int64
    ) {
        self.id = id
        self.vaultID = vaultID
        self.vaultName = vaultName
        self.relativePath = relativePath
        self.title = title
        self.tags = tags
        self.wikilinks = wikilinks
        self.excerpt = excerpt
        self.modifiedAt = modifiedAt
        self.fileSize = fileSize
    }
}

public struct MarkdownVaultScannedNote: Equatable, Sendable {
    public let summary: MarkdownVaultNoteSummary
    public let searchBody: String
    public let version: MarkdownVaultFileVersion
}

public struct MarkdownVaultDocument: Equatable, Sendable {
    public let summary: MarkdownVaultNoteSummary
    public let content: String
    public let body: String
    public let hasMalformedFrontmatter: Bool
    public let version: MarkdownVaultFileVersion
}

public struct MarkdownVaultParsedMetadata: Equatable, Sendable {
    public let title: String?
    public let tags: [String]
    public let wikilinks: [String]
    public let body: String
    public let hasMalformedFrontmatter: Bool
}

public struct MarkdownVaultHeading: Equatable, Identifiable, Sendable {
    public let id: String
    public let level: Int
    public let text: String
    public let lineIndex: Int

    public init(id: String, level: Int, text: String, lineIndex: Int) {
        self.id = id
        self.level = level
        self.text = text
        self.lineIndex = lineIndex
    }
}

public struct MarkdownVaultStats: Equatable, Sendable {
    public let wordCount: Int
    public let characterCount: Int
    public let lineCount: Int
    public let readingMinutes: Int

    public init(wordCount: Int, characterCount: Int, lineCount: Int, readingMinutes: Int) {
        self.wordCount = wordCount
        self.characterCount = characterCount
        self.lineCount = lineCount
        self.readingMinutes = readingMinutes
    }
}

public enum MarkdownVaultError: Error, Equatable, Sendable {
    case invalidVaultRoot
    case invalidPath
    case symlinkEscape
    case fileTooLarge
    case noteAlreadyExists
    case noteNotFound
    case conflict(current: MarkdownVaultFileVersion)
    case ioFailure(String)

    public var localizationKey: String {
        switch self {
        case .invalidVaultRoot:
            "无法访问笔记库文件夹。"
        case .invalidPath:
            "笔记路径无效或包含不支持的字符。"
        case .symlinkEscape:
            "已拒绝访问指向笔记库外部的符号链接。"
        case .fileTooLarge:
            "文件超过 2 MiB 大小限制。"
        case .noteAlreadyExists:
            "同名笔记已存在。"
        case .noteNotFound:
            "找不到该笔记。"
        case .conflict:
            "文件已在外部被修改，请先重新加载或确认覆盖保存。"
        case .ioFailure:
            "读写笔记文件失败。"
        }
    }
}

public struct MarkdownVaultService: Sendable {
    public static let maxNoteSizeBytes = 2 * 1024 * 1024
    public static let maxDirectoryDepth = 8
    public static let maxNoteCount = 2_000
    public static let maxFrontmatterBytes = 16 * 1024
    public static let maxSearchBodyScalars = 64 * 1024
    public static let maxInlineTagLength = 64
    public static let maxWikilinkLength = 256
    public static let skippedDirectories: Set<String> = [".git", ".obsidian", ".trash"]
    public static let defaultFrontmatterTemplate = """
    ---
    title: "{{title}}"
    date: {{date}}
    tags: []
    ---
    """

    private static let invalidFilenameCharacters = CharacterSet(charactersIn: "\\/:*?\"<>|\0")
        .union(.controlCharacters)

    public init() {}

    // MARK: - Vault Root & Detection

    /// Resolves the canonical filesystem path for a vault root directory.
    public func validateVaultRoot(_ url: URL) throws -> URL {
        guard url.isFileURL else { throw MarkdownVaultError.invalidVaultRoot }
        let rawPath = url.path(percentEncoded: false)
        guard !rawPath.isEmpty, !rawPath.contains("\0") else {
            throw MarkdownVaultError.invalidVaultRoot
        }
        guard let resolved = realpath(rawPath, nil) else {
            throw MarkdownVaultError.invalidVaultRoot
        }
        defer { free(resolved) }
        let canonical = String(cString: resolved)
        var info = stat()
        guard lstat(canonical, &info) == 0, (info.st_mode & S_IFMT) == S_IFDIR else {
            throw MarkdownVaultError.invalidVaultRoot
        }
        return URL(fileURLWithPath: canonical, isDirectory: true)
    }

    /// Detects an Obsidian vault without creating or modifying `.obsidian/`.
    public func detectObsidianVault(at rootURL: URL) -> Bool {
        guard let root = try? validateVaultRoot(rootURL) else { return false }
        let rootFD = open(root.path(percentEncoded: false), O_RDONLY | O_DIRECTORY | O_CLOEXEC)
        guard rootFD >= 0 else { return false }
        defer { close(rootFD) }
        var info = stat()
        guard fstatat(rootFD, ".obsidian", &info, AT_SYMLINK_NOFOLLOW) == 0 else {
            return false
        }
        return (info.st_mode & S_IFMT) == S_IFDIR
    }

    // MARK: - Path Validation

    /// Validates a vault-relative Markdown file path and rejects traversal or invalid characters.
    public func validateRelativeNotePath(_ relativePath: String) throws -> [String] {
        let components = try validateRelativeComponents(relativePath)
        guard let fileName = components.last,
              fileName.lowercased().hasSuffix(".md"),
              fileName.count > 3
        else {
            throw MarkdownVaultError.invalidPath
        }
        return components
    }

    /// Validates an optional vault-relative subfolder path.
    public func validateRelativeSubfolder(_ subfolder: String) throws -> [String] {
        let trimmed = subfolder.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        return try validateRelativeComponents(trimmed)
    }

    private func validateRelativeComponents(_ raw: String) throws -> [String] {
        guard !raw.isEmpty,
              !raw.hasPrefix("/"),
              !raw.hasPrefix("\\"),
              !raw.hasPrefix("~"),
              !raw.contains("\\"),
              !raw.contains("\0")
        else {
            throw MarkdownVaultError.invalidPath
        }
        let parts = raw.split(separator: "/", omittingEmptySubsequences: false).map(String.init)
        guard !parts.isEmpty, parts.count <= Self.maxDirectoryDepth + 1 else {
            throw MarkdownVaultError.invalidPath
        }
        for part in parts {
            guard !part.isEmpty,
                  part != ".",
                  part != "..",
                  part.rangeOfCharacter(from: Self.invalidFilenameCharacters) == nil
            else {
                throw MarkdownVaultError.invalidPath
            }
            if Self.skippedDirectories.contains(part) {
                throw MarkdownVaultError.invalidPath
            }
        }
        return parts
    }

    /// Converts a user-supplied note title into a safe `.md` filename.
    public func sanitizeNoteFilename(_ rawTitle: String) -> String? {
        var base = rawTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        if base.lowercased().hasSuffix(".md") {
            base = String(base.dropLast(3)).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        guard !base.isEmpty else { return nil }
        var replaced = ""
        replaced.reserveCapacity(base.count)
        for scalar in base.unicodeScalars {
            if Self.invalidFilenameCharacters.contains(scalar) {
                replaced.append("-")
            } else {
                replaced.append(Character(scalar))
            }
        }
        while replaced.contains("--") {
            replaced = replaced.replacingOccurrences(of: "--", with: "-")
        }
        let cleaned = replaced
            .trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: ".")))
        guard !cleaned.isEmpty, cleaned != ".", cleaned != ".." else { return nil }
        let limited = String(cleaned.prefix(120))
        return "\(limited).md"
    }

    public func renderNewNoteContent(
        title: String,
        frontmatterTemplate: String,
        now: Date = Date()
    ) -> String {
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let headingTitle = trimmedTitle.isEmpty ? "Untitled" : trimmedTitle
        let trimmedTemplate = frontmatterTemplate.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedTemplate.isEmpty else {
            return "# \(headingTitle)\n\n"
        }
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = .current
        formatter.dateFormat = "yyyy-MM-dd"
        let yamlTitle = headingTitle
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
        let rendered = trimmedTemplate
            .replacingOccurrences(of: "{{title}}", with: yamlTitle)
            .replacingOccurrences(of: "{{date}}", with: formatter.string(from: now))
        return "\(rendered)\n\n# \(headingTitle)\n\n"
    }

    // MARK: - Scanning & Reading

    public func scanVault(_ vault: MarkdownVaultEntry, rootURL: URL) throws -> [MarkdownVaultScannedNote] {
        let canonicalRoot = try validateVaultRoot(rootURL)
        let rootFD = open(canonicalRoot.path(percentEncoded: false), O_RDONLY | O_DIRECTORY | O_CLOEXEC)
        guard rootFD >= 0 else { throw mapErrno(errno) }
        defer { close(rootFD) }

        var results: [MarkdownVaultScannedNote] = []
        try walkDirectory(
            fd: rootFD,
            prefix: "",
            depth: 0,
            vault: vault,
            results: &results
        )
        results.sort { lhs, rhs in
            if lhs.summary.modifiedAt != rhs.summary.modifiedAt {
                return lhs.summary.modifiedAt > rhs.summary.modifiedAt
            }
            return lhs.summary.relativePath.localizedStandardCompare(rhs.summary.relativePath) == .orderedAscending
        }
        return results
    }

    private func walkDirectory(
        fd: Int32,
        prefix: String,
        depth: Int,
        vault: MarkdownVaultEntry,
        results: inout [MarkdownVaultScannedNote]
    ) throws {
        guard depth <= Self.maxDirectoryDepth, results.count < Self.maxNoteCount else { return }
        let duplicateFD = dup(fd)
        guard duplicateFD >= 0, let stream = fdopendir(duplicateFD) else {
            if duplicateFD >= 0 { close(duplicateFD) }
            return
        }
        defer { closedir(stream) }

        while results.count < Self.maxNoteCount, let entryPointer = readdir(stream) {
            let name = withUnsafePointer(to: entryPointer.pointee.d_name) { pointer in
                pointer.withMemoryRebound(to: CChar.self, capacity: Int(MAXNAMLEN) + 1) {
                    String(cString: $0)
                }
            }
            guard name != ".", name != "..", !Self.skippedDirectories.contains(name) else {
                continue
            }
            var info = stat()
            guard fstatat(fd, name, &info, AT_SYMLINK_NOFOLLOW) == 0 else {
                continue
            }
            let fileType = info.st_mode & S_IFMT
            // Never follow symlinks during scanning to prevent vault escapes and directory loops.
            guard fileType != S_IFLNK else { continue }

            let relativePath = prefix.isEmpty ? name : "\(prefix)/\(name)"
            if fileType == S_IFDIR {
                guard depth < Self.maxDirectoryDepth else { continue }
                let childFD = openat(fd, name, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
                guard childFD >= 0 else { continue }
                defer { close(childFD) }
                try walkDirectory(
                    fd: childFD,
                    prefix: relativePath,
                    depth: depth + 1,
                    vault: vault,
                    results: &results
                )
            } else if fileType == S_IFREG, name.lowercased().hasSuffix(".md") {
                guard info.st_size >= 0, info.st_size <= Int64(Self.maxNoteSizeBytes) else {
                    continue
                }
                guard let (data, fileInfo) = try? readRegularFile(in: fd, named: name),
                      let text = String(data: data, encoding: .utf8)
                else {
                    continue
                }
                let scanned = makeScannedNote(
                    vault: vault,
                    relativePath: relativePath,
                    content: text,
                    data: data,
                    info: fileInfo
                )
                results.append(scanned)
            }
        }
    }

    public func loadNote(
        vault: MarkdownVaultEntry,
        rootURL: URL,
        relativePath: String
    ) throws -> MarkdownVaultDocument {
        let components = try validateRelativeNotePath(relativePath)
        let canonicalRoot = try validateVaultRoot(rootURL)
        let parentComponents = Array(components.dropLast())
        let fileName = components[components.count - 1]
        let parentFD = try openDirectoryChain(
            rootPath: canonicalRoot.path(percentEncoded: false),
            components: parentComponents,
            createMissing: false
        )
        defer { close(parentFD) }

        let (data, info) = try readRegularFile(in: parentFD, named: fileName)
        guard let content = String(data: data, encoding: .utf8) else {
            throw MarkdownVaultError.ioFailure("Invalid UTF-8")
        }
        return makeDocument(
            vault: vault,
            relativePath: components.joined(separator: "/"),
            content: content,
            data: data,
            info: info
        )
    }

    // MARK: - Creating & Atomic Saving

    public func createNote(
        vault: MarkdownVaultEntry,
        rootURL: URL,
        title: String,
        subfolder: String = "",
        frontmatterTemplate: String = defaultFrontmatterTemplate,
        now: Date = Date()
    ) throws -> MarkdownVaultDocument {
        guard let fileName = sanitizeNoteFilename(title) else {
            throw MarkdownVaultError.invalidPath
        }
        let subfolderComponents = try validateRelativeSubfolder(subfolder)
        let canonicalRoot = try validateVaultRoot(rootURL)
        let parentFD = try openDirectoryChain(
            rootPath: canonicalRoot.path(percentEncoded: false),
            components: subfolderComponents,
            createMissing: true
        )
        defer { close(parentFD) }

        let content = renderNewNoteContent(
            title: title,
            frontmatterTemplate: frontmatterTemplate,
            now: now
        )
        let data = Data(content.utf8)
        guard data.count <= Self.maxNoteSizeBytes else {
            throw MarkdownVaultError.fileTooLarge
        }

        let fileFD = openat(parentFD, fileName, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC, 0o644)
        guard fileFD >= 0 else {
            let code = errno
            if code == EEXIST { throw MarkdownVaultError.noteAlreadyExists }
            throw mapErrno(code)
        }
        do {
            try writeAll(data: data, to: fileFD)
            fsync(fileFD)
            var info = stat()
            guard fstat(fileFD, &info) == 0 else {
                let code = errno
                close(fileFD)
                unlinkat(parentFD, fileName, 0)
                throw mapErrno(code)
            }
            close(fileFD)
            let relativePath = (subfolderComponents + [fileName]).joined(separator: "/")
            return makeDocument(
                vault: vault,
                relativePath: relativePath,
                content: content,
                data: data,
                info: info
            )
        } catch {
            close(fileFD)
            unlinkat(parentFD, fileName, 0)
            throw error
        }
    }

    public func createEmptyNote(
        vault: MarkdownVaultEntry,
        rootURL: URL,
        subfolder: String = "",
        baseName: String = "Untitled"
    ) throws -> MarkdownVaultDocument {
        guard let sanitized = sanitizeNoteFilename(baseName) else {
            throw MarkdownVaultError.invalidPath
        }
        let stem = String(sanitized.dropLast(3))
        let subfolderComponents = try validateRelativeSubfolder(subfolder)
        let canonicalRoot = try validateVaultRoot(rootURL)
        let parentFD = try openDirectoryChain(
            rootPath: canonicalRoot.path(percentEncoded: false),
            components: subfolderComponents,
            createMissing: true
        )
        defer { close(parentFD) }

        let emptyData = Data()
        for index in 1...10_000 {
            let fileName = index == 1 ? "\(stem).md" : "\(stem) \(index).md"
            let fileFD = openat(parentFD, fileName, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC, 0o644)
            if fileFD < 0 {
                let code = errno
                if code == EEXIST { continue }
                throw mapErrno(code)
            }
            guard fsync(fileFD) == 0 else {
                let code = errno
                close(fileFD)
                unlinkat(parentFD, fileName, 0)
                throw mapErrno(code)
            }
            var info = stat()
            guard fstat(fileFD, &info) == 0 else {
                let code = errno
                close(fileFD)
                unlinkat(parentFD, fileName, 0)
                throw mapErrno(code)
            }
            close(fileFD)
            let relativePath = (subfolderComponents + [fileName]).joined(separator: "/")
            return makeDocument(
                vault: vault,
                relativePath: relativePath,
                content: "",
                data: emptyData,
                info: info
            )
        }
        throw MarkdownVaultError.noteAlreadyExists
    }

    public func renameNote(
        vault: MarkdownVaultEntry,
        rootURL: URL,
        relativePath: String,
        newTitle: String
    ) throws -> MarkdownVaultDocument {
        let components = try validateRelativeNotePath(relativePath)
        guard let newFileName = sanitizeNoteFilename(newTitle) else {
            throw MarkdownVaultError.invalidPath
        }
        let parentComponents = Array(components.dropLast())
        let oldFileName = components[components.count - 1]
        let newComponents = parentComponents + [newFileName]
        let newRelativePath = newComponents.joined(separator: "/")
        _ = try validateRelativeNotePath(newRelativePath)

        let canonicalRoot = try validateVaultRoot(rootURL)
        let parentFD = try openDirectoryChain(
            rootPath: canonicalRoot.path(percentEncoded: false),
            components: parentComponents,
            createMissing: false
        )
        defer { close(parentFD) }

        let (data, oldInfo) = try readRegularFile(in: parentFD, named: oldFileName)
        guard let content = String(data: data, encoding: .utf8) else {
            throw MarkdownVaultError.ioFailure("Invalid UTF-8")
        }
        if oldFileName == newFileName {
            return makeDocument(
                vault: vault,
                relativePath: newRelativePath,
                content: content,
                data: data,
                info: oldInfo
            )
        }

        if renameatx_np(parentFD, oldFileName, parentFD, newFileName, UInt32(RENAME_EXCL)) != 0 {
            let code = errno
            // Allow case-only renames on case-insensitive APFS when both names resolve to the same inode.
            if code == EEXIST, oldFileName.lowercased() == newFileName.lowercased() {
                var targetInfo = stat()
                if fstatat(parentFD, newFileName, &targetInfo, AT_SYMLINK_NOFOLLOW) == 0,
                   targetInfo.st_dev == oldInfo.st_dev,
                   targetInfo.st_ino == oldInfo.st_ino {
                    guard renameat(parentFD, oldFileName, parentFD, newFileName) == 0 else {
                        throw mapErrno(errno)
                    }
                } else {
                    throw MarkdownVaultError.noteAlreadyExists
                }
            } else {
                throw mapErrno(code)
            }
        }

        let (updatedData, updatedInfo) = try readRegularFile(in: parentFD, named: newFileName)
        guard let updatedContent = String(data: updatedData, encoding: .utf8) else {
            throw MarkdownVaultError.ioFailure("Invalid UTF-8")
        }
        return makeDocument(
            vault: vault,
            relativePath: newRelativePath,
            content: updatedContent,
            data: updatedData,
            info: updatedInfo
        )
    }

    public func saveNote(
        vault: MarkdownVaultEntry,
        rootURL: URL,
        relativePath: String,
        content: String,
        expectedVersion: MarkdownVaultFileVersion?
    ) throws -> MarkdownVaultDocument {
        let components = try validateRelativeNotePath(relativePath)
        let data = Data(content.utf8)
        guard data.count <= Self.maxNoteSizeBytes else {
            throw MarkdownVaultError.fileTooLarge
        }
        let canonicalRoot = try validateVaultRoot(rootURL)
        let parentComponents = Array(components.dropLast())
        let fileName = components[components.count - 1]
        let parentFD = try openDirectoryChain(
            rootPath: canonicalRoot.path(percentEncoded: false),
            components: parentComponents,
            createMissing: false
        )
        defer { close(parentFD) }

        let (currentData, currentInfo) = try readRegularFile(in: parentFD, named: fileName)
        let currentVersion = makeVersion(data: currentData, info: currentInfo)
        if let expectedVersion,
           currentVersion.modifiedAtNanoseconds != expectedVersion.modifiedAtNanoseconds
           || currentVersion.contentHash != expectedVersion.contentHash {
            throw MarkdownVaultError.conflict(current: currentVersion)
        }

        let preservedMode = mode_t(currentInfo.st_mode & 0o777)
        let tempName = ".zisla-tmp-\(UUID().uuidString)"
        let tempFD = openat(parentFD, tempName, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC, 0o600)
        guard tempFD >= 0 else { throw mapErrno(errno) }

        do {
            try writeAll(data: data, to: tempFD)
            guard fchmod(tempFD, preservedMode) == 0 else { throw mapErrno(errno) }
            guard fsync(tempFD) == 0 else { throw mapErrno(errno) }
            close(tempFD)
        } catch {
            close(tempFD)
            unlinkat(parentFD, tempName, 0)
            throw error
        }

        // Re-check just before atomic rename to minimize the external-modification race window.
        if let expectedVersion {
            let (latestData, latestInfo) = try readRegularFile(in: parentFD, named: fileName)
            let latestVersion = makeVersion(data: latestData, info: latestInfo)
            if latestVersion.modifiedAtNanoseconds != expectedVersion.modifiedAtNanoseconds
                || latestVersion.contentHash != expectedVersion.contentHash {
                unlinkat(parentFD, tempName, 0)
                throw MarkdownVaultError.conflict(current: latestVersion)
            }
        }

        guard renameat(parentFD, tempName, parentFD, fileName) == 0 else {
            let code = errno
            unlinkat(parentFD, tempName, 0)
            throw mapErrno(code)
        }

        let (_, updatedInfo) = try readRegularFile(in: parentFD, named: fileName)
        return makeDocument(
            vault: vault,
            relativePath: components.joined(separator: "/"),
            content: content,
            data: data,
            info: updatedInfo
        )
    }

    // MARK: - Metadata Parsing

    public func frontmatterLineOffset(in content: String) -> Int {
        let normalized = normalizeLineEndings(content)
        return extractFrontmatter(from: normalized).bodyLineOffset
    }

    public func parseMetadata(from markdown: String) -> MarkdownVaultParsedMetadata {
        let normalized = normalizeLineEndings(markdown)
        let (frontmatterTitle, frontmatterTags, body, _, malformed) = extractFrontmatter(from: normalized)
        let strippedBody = stripCodeSpansAndFences(from: body)
        let inlineTags = extractInlineTags(from: strippedBody)
        let wikilinks = extractWikilinks(from: strippedBody)

        var mergedTags: [String] = []
        var seenTags: Set<String> = []
        for tag in frontmatterTags + inlineTags {
            let key = tag.lowercased()
            guard !key.isEmpty, seenTags.insert(key).inserted else { continue }
            mergedTags.append(key)
        }

        let resolvedTitle = frontmatterTitle?.trimmingCharacters(in: .whitespacesAndNewlines)
        return MarkdownVaultParsedMetadata(
            title: (resolvedTitle?.isEmpty == false) ? resolvedTitle : nil,
            tags: mergedTags,
            wikilinks: wikilinks,
            body: body,
            hasMalformedFrontmatter: malformed
        )
    }

    public func extractOutline(from content: String) -> [MarkdownVaultHeading] {
        let normalized = normalizeLineEndings(content)
        let extracted = extractFrontmatter(from: normalized)
        let lines = extracted.body.split(separator: "\n", omittingEmptySubsequences: false)
        var headings: [MarkdownVaultHeading] = []
        var activeFence: Character?
        var activeFenceCount = 0

        for (offset, rawLine) in lines.enumerated() {
            let line = String(rawLine)
            if updateFenceState(for: line, activeFence: &activeFence, activeFenceCount: &activeFenceCount) {
                continue
            }
            guard activeFence == nil else { continue }
            guard let parsed = parseATXHeading(line) else { continue }
            let cleanText = stripInlineMarkdown(parsed.text)
            guard !cleanText.isEmpty else { continue }
            headings.append(MarkdownVaultHeading(
                id: "folio-h-\(headings.count)",
                level: parsed.level,
                text: cleanText,
                lineIndex: extracted.bodyLineOffset + offset
            ))
        }
        return headings
    }

    public func toggleTaskListItem(atLine targetLine: Int, in content: String) -> String? {
        guard targetLine >= 0 else { return nil }
        let lineSlices = splitLinesPreservingEndings(content)
        guard targetLine < lineSlices.count else { return nil }

        let bodyStartLine = frontmatterLineOffset(in: content)
        guard targetLine >= bodyStartLine else { return nil }

        var activeFence: Character?
        var activeFenceCount = 0
        for index in bodyStartLine...targetLine {
            let lineText = String(content[lineSlices[index].textRange])
            let isFenceLine = updateFenceState(
                for: lineText,
                activeFence: &activeFence,
                activeFenceCount: &activeFenceCount
            )
            if index == targetLine, isFenceLine || activeFence != nil {
                return nil
            }
        }

        let targetSlice = lineSlices[targetLine]
        let lineText = String(content[targetSlice.textRange])
        guard let regex = try? NSRegularExpression(pattern: #"^([ \t]*[-*+][ \t]+\[)([ xX])(\](?:[ \t]|$))"#),
              let match = regex.firstMatch(in: lineText, range: NSRange(lineText.startIndex..., in: lineText)),
              let stateRange = Range(match.range(at: 2), in: lineText)
        else {
            return nil
        }

        let currentMark = lineText[stateRange]
        let replacement = (currentMark == " ") ? "x" : " "
        let utf16Offset = lineText.utf16.distance(from: lineText.startIndex, to: stateRange.lowerBound)
        let absoluteStart = content.utf16.index(targetSlice.textRange.lowerBound, offsetBy: utf16Offset)
        let absoluteEnd = content.utf16.index(absoluteStart, offsetBy: 1)

        var updated = content
        updated.replaceSubrange(absoluteStart..<absoluteEnd, with: replacement)
        return updated
    }

    public func plainText(from markdown: String) -> String {
        let normalized = normalizeLineEndings(markdown)
        let body = extractFrontmatter(from: normalized).body
        return plainTextLines(from: body)
            .joined(separator: "\n")
            .replacingOccurrences(of: #"\n{3,}"#, with: "\n\n", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public func documentStats(from markdown: String) -> MarkdownVaultStats {
        let normalized = normalizeLineEndings(markdown)
        let body = extractFrontmatter(from: normalized).body
        guard !body.isEmpty else {
            return MarkdownVaultStats(wordCount: 0, characterCount: 0, lineCount: 0, readingMinutes: 0)
        }
        var trimmedForLines = body
        if trimmedForLines.hasSuffix("\n") { trimmedForLines.removeLast() }
        let lineCount = trimmedForLines.isEmpty ? 0 : trimmedForLines.split(separator: "\n", omittingEmptySubsequences: false).count

        var charCount = 0
        for ch in body where ch != "\n" && ch != "\r" {
            charCount += 1
        }

        let plain = plainTextLines(from: body).joined(separator: " ")
        var words = 0
        var inWordRun = false
        for scalar in plain.unicodeScalars {
            if isCJKScalar(scalar) {
                if inWordRun {
                    words += 1
                    inWordRun = false
                }
                words += 1
            } else if CharacterSet.alphanumerics.contains(scalar) {
                inWordRun = true
            } else if inWordRun, (scalar == "'" || scalar == "-") {
                continue
            } else if inWordRun {
                words += 1
                inWordRun = false
            }
        }
        if inWordRun { words += 1 }
        let minutes = words == 0 ? 0 : max(1, (words + 199) / 200)
        return MarkdownVaultStats(
            wordCount: words,
            characterCount: charCount,
            lineCount: lineCount,
            readingMinutes: minutes
        )
    }

    private func extractFrontmatter(
        from content: String
    ) -> (title: String?, tags: [String], body: String, bodyLineOffset: Int, malformed: Bool) {
        var source = content
        if source.hasPrefix("\u{FEFF}") {
            source.removeFirst()
        }
        guard source.hasPrefix("---\n") else {
            return (nil, [], source, 0, false)
        }

        let afterOpen = source.index(source.startIndex, offsetBy: 4)
        let rest = source[afterOpen...]
        let closeRange = findFrontmatterClosingRange(in: rest)
        guard let closeRange else {
            return (nil, [], source, 0, true)
        }

        let yamlSlice = rest[..<closeRange.lowerBound]
        if yamlSlice.utf8.count > Self.maxFrontmatterBytes {
            return (nil, [], source, 0, true)
        }

        let bodyLineOffset = source[..<closeRange.upperBound].reduce(0) { $0 + ($1 == "\n" ? 1 : 0) }
        let body = String(rest[closeRange.upperBound...])
        let lines = yamlSlice.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)

        var title: String?
        var tags: [String] = []
        var malformed = false
        var activeListKey: String?

        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty || trimmed.hasPrefix("#") {
                continue
            }
            if let listKey = activeListKey {
                if trimmed.hasPrefix("- ") {
                    if listKey == "tags" || listKey == "tag" {
                        if let parsedItem = parseScalarValue(String(trimmed.dropFirst(2))) {
                            let tag = normalizeTag(parsedItem)
                            if !tag.isEmpty { tags.append(tag) }
                        } else {
                            malformed = true
                        }
                    }
                    continue
                } else {
                    activeListKey = nil
                }
            }

            guard let colon = line.firstIndex(of: ":") else {
                malformed = true
                continue
            }
            let key = line[..<colon].trimmingCharacters(in: .whitespaces).lowercased()
            let rawValue = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)

            switch key {
            case "title":
                if let parsed = parseScalarValue(rawValue) {
                    title = parsed
                } else if !rawValue.isEmpty {
                    malformed = true
                }
            case "tags", "tag":
                if rawValue.isEmpty {
                    activeListKey = key
                } else if rawValue.hasPrefix("[") {
                    if let items = parseInlineArray(rawValue) {
                        tags.append(contentsOf: items.map(normalizeTag).filter { !$0.isEmpty })
                    } else {
                        malformed = true
                    }
                } else if let parsed = parseScalarValue(rawValue) {
                    let parts = parsed.split(separator: ",").map { normalizeTag(String($0)) }
                    tags.append(contentsOf: parts.filter { !$0.isEmpty })
                } else {
                    malformed = true
                }
            default:
                if rawValue.isEmpty {
                    activeListKey = key
                }
            }
        }
        return (title, tags, body, bodyLineOffset, malformed)
    }

    private func findFrontmatterClosingRange(in rest: Substring) -> Range<String.Index>? {
        var lineStart = rest.startIndex
        var scannedBytes = 0
        while lineStart < rest.endIndex {
            let lineEnd = rest[lineStart...].firstIndex(of: "\n") ?? rest.endIndex
            let line = rest[lineStart..<lineEnd]
            if line == "---" || line == "..." {
                let bodyStart = lineEnd < rest.endIndex ? rest.index(after: lineEnd) : lineEnd
                return lineStart..<bodyStart
            }
            scannedBytes += line.utf8.count + 1
            if scannedBytes > Self.maxFrontmatterBytes {
                return nil
            }
            if lineEnd == rest.endIndex { break }
            lineStart = rest.index(after: lineEnd)
        }
        return nil
    }

    private func parseScalarValue(_ raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return nil }
        if trimmed.hasPrefix("\"") {
            guard trimmed.count >= 2, trimmed.hasSuffix("\"") else { return nil }
            let inner = String(trimmed.dropFirst().dropLast())
            return inner
                .replacingOccurrences(of: "\\\"", with: "\"")
                .replacingOccurrences(of: "\\\\", with: "\\")
        }
        if trimmed.hasPrefix("'") {
            guard trimmed.count >= 2, trimmed.hasSuffix("'") else { return nil }
            return String(trimmed.dropFirst().dropLast()).replacingOccurrences(of: "''", with: "'")
        }
        return trimmed
    }

    private func parseInlineArray(_ raw: String) -> [String]? {
        let trimmed = raw.trimmingCharacters(in: .whitespaces)
        guard trimmed.hasPrefix("["), trimmed.hasSuffix("]") else { return nil }
        let inner = String(trimmed.dropFirst().dropLast()).trimmingCharacters(in: .whitespaces)
        guard !inner.isEmpty else { return [] }
        var items: [String] = []
        var current = ""
        var quote: Character?
        for char in inner {
            if let activeQuote = quote {
                if char == activeQuote {
                    quote = nil
                } else {
                    current.append(char)
                }
            } else if char == "\"" || char == "'" {
                quote = char
            } else if char == "," {
                let token = current.trimmingCharacters(in: .whitespaces)
                if !token.isEmpty { items.append(token) }
                current = ""
            } else {
                current.append(char)
            }
        }
        if quote != nil { return nil }
        let tail = current.trimmingCharacters(in: .whitespaces)
        if !tail.isEmpty { items.append(tail) }
        return items
    }

    private func normalizeTag(_ raw: String) -> String {
        var tag = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        while tag.hasPrefix("#") {
            tag.removeFirst()
        }
        return String(tag.prefix(Self.maxInlineTagLength)).lowercased()
    }

    private func stripCodeSpansAndFences(from body: String) -> String {
        let lines = body.split(separator: "\n", omittingEmptySubsequences: false)
        var kept: [String] = []
        var activeFence: Character?
        var activeFenceCount = 0

        for line in lines {
            let trimmed = line.drop(while: { $0 == " " || $0 == "\t" })
            if let first = trimmed.first, first == "`" || first == "~" {
                let count = trimmed.prefix(while: { $0 == first }).count
                if let fence = activeFence {
                    if first == fence, count >= activeFenceCount {
                        let remainder = trimmed.dropFirst(count).trimmingCharacters(in: .whitespaces)
                        if remainder.isEmpty {
                            activeFence = nil
                            activeFenceCount = 0
                        }
                    }
                    continue
                } else if count >= 3 {
                    activeFence = first
                    activeFenceCount = count
                    continue
                }
            }
            if activeFence == nil {
                kept.append(stripInlineCode(in: String(line)))
            }
        }
        return kept.joined(separator: "\n")
    }

    private func stripInlineCode(in line: String) -> String {
        guard line.contains("`") else { return line }
        var output = ""
        var inCode = false
        for char in line {
            if char == "`" {
                inCode.toggle()
                output.append(" ")
            } else if !inCode {
                output.append(char)
            }
        }
        return output
    }

    private func extractInlineTags(from text: String) -> [String] {
        guard text.contains("#") else { return [] }
        let scalars = Array(text.unicodeScalars)
        var tags: [String] = []
        var seen: Set<String> = []
        var i = 0

        while i < scalars.count {
            if scalars[i] == "#" {
                let prevAllowed: Bool
                if i == 0 {
                    prevAllowed = true
                } else {
                    let prev = scalars[i - 1]
                    prevAllowed = !CharacterSet.alphanumerics.contains(prev)
                        && prev != "/" && prev != ":" && prev != "&" && prev != "#" && prev != "_"
                }
                if prevAllowed, i + 1 < scalars.count {
                    let start = i + 1
                    let first = scalars[start]
                    if isTagStartScalar(first) {
                        var end = start + 1
                        while end < scalars.count,
                              end - start < Self.maxInlineTagLength,
                              isTagBodyScalar(scalars[end]) {
                            end += 1
                        }
                        let raw = String(String.UnicodeScalarView(scalars[start..<end]))
                        let normalized = raw.lowercased()
                        if !raw.isEmpty, !isHexColorToken(normalized), seen.insert(normalized).inserted {
                            tags.append(normalized)
                        }
                        i = end
                        continue
                    }
                }
            }
            i += 1
        }
        return tags
    }

    private func isTagStartScalar(_ scalar: UnicodeScalar) -> Bool {
        CharacterSet.letters.contains(scalar) || scalar == "_"
    }

    private func isTagBodyScalar(_ scalar: UnicodeScalar) -> Bool {
        CharacterSet.alphanumerics.contains(scalar)
            || scalar == "_" || scalar == "-" || scalar == "/"
    }

    private func isHexColorToken(_ token: String) -> Bool {
        let count = token.count
        guard count == 3 || count == 4 || count == 6 || count == 8 else { return false }
        let hexDigits = CharacterSet(charactersIn: "0123456789abcdef")
        guard token.unicodeScalars.allSatisfy({ hexDigits.contains($0) }) else { return false }
        return count >= 6 || token.unicodeScalars.contains(where: { CharacterSet.decimalDigits.contains($0) })
    }

    private func extractWikilinks(from text: String) -> [String] {
        guard text.contains("[[") else { return [] }
        var links: [String] = []
        var seen: Set<String> = []
        var cursor = text.startIndex

        while let open = text.range(of: "[[", range: cursor..<text.endIndex) {
            let contentStart = open.upperBound
            let limit = text.index(contentStart, offsetBy: Self.maxWikilinkLength, limitedBy: text.endIndex) ?? text.endIndex
            guard let close = text.range(of: "]]", range: contentStart..<limit) else {
                cursor = contentStart
                continue
            }
            let inner = text[contentStart..<close.lowerBound]
            if inner.contains("\n") || inner.contains("[[") {
                cursor = contentStart
                continue
            }
            let rawTarget = inner
                .split(separator: "|", maxSplits: 1, omittingEmptySubsequences: false)[0]
                .split(separator: "#", maxSplits: 1, omittingEmptySubsequences: false)[0]
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if !rawTarget.isEmpty {
                let dedupeKey = rawTarget.lowercased()
                if seen.insert(dedupeKey).inserted {
                    links.append(rawTarget)
                }
            }
            cursor = close.upperBound
        }
        return links
    }

    // MARK: - Search

    public func search(
        query: String,
        notes: [MarkdownVaultNoteSummary],
        searchBodies: [String: String],
        locale: Locale = .current
    ) -> [MarkdownVaultNoteSummary] {
        let terms = query
            .split(whereSeparator: \.isWhitespace)
            .map { $0.hasPrefix("#") && $0.count > 1 ? String($0.dropFirst()) : String($0) }
        guard !terms.isEmpty else { return notes }
        let options: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive, .widthInsensitive]

        var ranked: [(note: MarkdownVaultNoteSummary, score: Int)] = []
        ranked.reserveCapacity(notes.count)

        for note in notes {
            let tagText = note.tags.joined(separator: " ")
            let bodyText = searchBodies[note.id] ?? note.excerpt
            var matchedAll = true
            var score = 0

            for term in terms {
                if note.title.range(of: term, options: options, locale: locale) != nil {
                    score += 4
                } else if note.relativePath.range(of: term, options: options, locale: locale) != nil {
                    score += 3
                } else if tagText.range(of: term, options: options, locale: locale) != nil {
                    score += 2
                } else if bodyText.range(of: term, options: options, locale: locale) != nil {
                    score += 1
                } else {
                    matchedAll = false
                    break
                }
            }
            if matchedAll {
                ranked.append((note, score))
            }
        }
        return ranked.sorted { lhs, rhs in
            if lhs.score != rhs.score { return lhs.score > rhs.score }
            if lhs.note.modifiedAt != rhs.note.modifiedAt { return lhs.note.modifiedAt > rhs.note.modifiedAt }
            return lhs.note.relativePath.localizedStandardCompare(rhs.note.relativePath) == .orderedAscending
        }.map(\.note)
    }

    // MARK: - Helpers & Low-level POSIX File Operations

    private func makeScannedNote(
        vault: MarkdownVaultEntry,
        relativePath: String,
        content: String,
        data: Data,
        info: stat
    ) -> MarkdownVaultScannedNote {
        let doc = makeDocument(vault: vault, relativePath: relativePath, content: content, data: data, info: info)
        let limitedBody = String(doc.body.unicodeScalars.prefix(Self.maxSearchBodyScalars))
        return MarkdownVaultScannedNote(summary: doc.summary, searchBody: limitedBody, version: doc.version)
    }

    private func makeDocument(
        vault: MarkdownVaultEntry,
        relativePath: String,
        content: String,
        data: Data,
        info: stat
    ) -> MarkdownVaultDocument {
        let fileName = (relativePath as NSString).lastPathComponent
        let fallbackTitle = fileName.lowercased().hasSuffix(".md") ? String(fileName.dropLast(3)) : fileName
        let metadata = parseMetadata(from: content)
        let version = makeVersion(data: data, info: info)
        let excerpt = buildExcerpt(from: metadata.body)
        let summary = MarkdownVaultNoteSummary(
            id: "\(vault.id.uuidString):\(relativePath)",
            vaultID: vault.id,
            vaultName: vault.displayName,
            relativePath: relativePath,
            title: metadata.title ?? fallbackTitle,
            tags: metadata.tags,
            wikilinks: metadata.wikilinks,
            excerpt: excerpt,
            modifiedAt: version.modifiedAt,
            fileSize: version.fileSize
        )
        return MarkdownVaultDocument(
            summary: summary,
            content: content,
            body: metadata.body,
            hasMalformedFrontmatter: metadata.hasMalformedFrontmatter,
            version: version
        )
    }

    private func makeVersion(data: Data, info: stat) -> MarkdownVaultFileVersion {
        let mtime = info.st_mtimespec
        let nanos = Int64(mtime.tv_sec) * 1_000_000_000 + Int64(mtime.tv_nsec)
        let hash = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        return MarkdownVaultFileVersion(modifiedAtNanoseconds: nanos, contentHash: hash, fileSize: Int64(info.st_size))
    }

    private func buildExcerpt(from body: String) -> String {
        let collapsed = plainTextLines(from: body)
            .joined(separator: " ")
            .split(whereSeparator: { $0.isWhitespace || $0.isNewline })
            .prefix(40)
            .joined(separator: " ")
        return String(collapsed.prefix(160))
    }

    private func plainTextLines(from body: String) -> [String] {
        let lines = body.split(separator: "\n", omittingEmptySubsequences: false)
        var output: [String] = []
        var activeFence: Character?
        var activeFenceCount = 0

        for rawLine in lines {
            let line = String(rawLine)
            if updateFenceState(for: line, activeFence: &activeFence, activeFenceCount: &activeFenceCount) {
                continue
            }
            if activeFence != nil {
                output.append(line)
                continue
            }
            var trimmed = line.trimmingCharacters(in: .whitespaces)
            if isHorizontalRuleLine(trimmed) {
                continue
            }
            while trimmed.hasPrefix(">") {
                trimmed.removeFirst()
                if trimmed.hasPrefix(" ") { trimmed.removeFirst() }
                trimmed = trimmed.trimmingCharacters(in: .whitespaces)
            }
            if let callout = trimmed.range(
                of: #"^\[!(?:NOTE|TIP|IMPORTANT|WARNING|CAUTION|INFO|QUOTE)\][+-]?[ \t]*"#,
                options: [.regularExpression, .caseInsensitive]
            ) {
                trimmed.removeSubrange(callout)
            }
            if let heading = parseATXHeading(trimmed) {
                trimmed = heading.text
            } else {
                trimmed = trimmed.replacingOccurrences(
                    of: #"^[-*+][ \t]+\[[ xX]\][ \t]*"#,
                    with: "",
                    options: .regularExpression
                )
                trimmed = trimmed.replacingOccurrences(
                    of: #"^(?:[-*+]|\d+[.)])[ \t]+"#,
                    with: "",
                    options: .regularExpression
                )
            }
            output.append(stripInlineMarkdown(trimmed))
        }
        return output
    }

    private func stripInlineMarkdown(_ text: String) -> String {
        var result = text
        // Images ![alt](url) -> alt, Obsidian embeds ![[target|alt]] -> alt/target.
        result = result.replacingOccurrences(
            of: #"!\[\[([^\]|]+)\|([^\]]+)\]\]"#,
            with: "$2",
            options: .regularExpression
        )
        result = result.replacingOccurrences(
            of: #"!\[\[([^\]]+)\]\]"#,
            with: "$1",
            options: .regularExpression
        )
        result = result.replacingOccurrences(
            of: #"!\[([^\]]*)\]\([^)]+\)"#,
            with: "$1",
            options: .regularExpression
        )
        // Standard links [text](url) -> text, Wikilinks [[target|alias]] -> alias/target.
        result = result.replacingOccurrences(
            of: #"\[([^\]]+)\]\([^)]+\)"#,
            with: "$1",
            options: .regularExpression
        )
        result = result.replacingOccurrences(
            of: #"\[\[([^\]|]+)\|([^\]]+)\]\]"#,
            with: "$2",
            options: .regularExpression
        )
        result = result.replacingOccurrences(
            of: #"\[\[([^\]]+)\]\]"#,
            with: "$1",
            options: .regularExpression
        )
        // Inline wrappers: bold, italic, strikethrough, highlight, inline code.
        for pattern in [
            #"\*\*([^*]+)\*\*"#,
            #"__([^_]+)__"#,
            #"~~([^~]+)~~"#,
            #"==([^=]+)=="#,
            #"`([^`]+)`"#,
            #"\*([^*]+)\*"#,
            #"(?<![\p{L}\p{N}])_([^_]+)_(?![\p{L}\p{N}])"#,
        ] {
            result = result.replacingOccurrences(of: pattern, with: "$1", options: .regularExpression)
        }
        return result.trimmingCharacters(in: .whitespaces)
    }

    private func parseATXHeading(_ line: String) -> (level: Int, text: String)? {
        guard let regex = try? NSRegularExpression(pattern: #"^ {0,3}(#{1,6})[ \t]+(.+?)(?:[ \t]+#+)?[ \t]*$"#),
              let match = regex.firstMatch(in: line, range: NSRange(line.startIndex..., in: line)),
              let hashRange = Range(match.range(at: 1), in: line),
              let textRange = Range(match.range(at: 2), in: line)
        else {
            return nil
        }
        return (line[hashRange].count, String(line[textRange]))
    }

    private func isHorizontalRuleLine(_ trimmed: String) -> Bool {
        guard trimmed.count >= 3 else { return false }
        let compact = trimmed.filter { $0 != " " && $0 != "\t" }
        guard compact.count >= 3, let marker = compact.first, marker == "-" || marker == "*" || marker == "_" else {
            return false
        }
        return compact.allSatisfy { $0 == marker }
    }

    private func updateFenceState(
        for line: String,
        activeFence: inout Character?,
        activeFenceCount: inout Int
    ) -> Bool {
        let trimmed = line.drop(while: { $0 == " " || $0 == "\t" })
        guard let first = trimmed.first, first == "`" || first == "~" else { return false }
        let count = trimmed.prefix(while: { $0 == first }).count
        if let fence = activeFence {
            if first == fence, count >= activeFenceCount {
                let remainder = trimmed.dropFirst(count).trimmingCharacters(in: .whitespaces)
                if remainder.isEmpty {
                    activeFence = nil
                    activeFenceCount = 0
                    return true
                }
            }
            return false
        }
        if count >= 3 {
            activeFence = first
            activeFenceCount = count
            return true
        }
        return false
    }

    private func splitLinesPreservingEndings(_ string: String) -> [(textRange: Range<String.Index>, fullRange: Range<String.Index>)] {
        var result: [(Range<String.Index>, Range<String.Index>)] = []
        var lineStart = string.startIndex
        var cursor = string.startIndex
        while cursor < string.endIndex {
            let char = string[cursor]
            if char == "\r\n" {
                let next = string.index(after: cursor)
                result.append((lineStart..<cursor, lineStart..<next))
                lineStart = next
                cursor = next
            } else if char == "\n" || char == "\r" {
                let next = string.index(after: cursor)
                result.append((lineStart..<cursor, lineStart..<next))
                lineStart = next
                cursor = next
            } else {
                cursor = string.index(after: cursor)
            }
        }
        result.append((lineStart..<string.endIndex, lineStart..<string.endIndex))
        return result
    }

    private func isCJKScalar(_ scalar: UnicodeScalar) -> Bool {
        let v = scalar.value
        return (0x3400...0x4DBF).contains(v)
            || (0x4E00...0x9FFF).contains(v)
            || (0x3040...0x30FF).contains(v)
            || (0xAC00...0xD7AF).contains(v)
            || (0xF900...0xFAFF).contains(v)
    }

    private func normalizeLineEndings(_ string: String) -> String {
        string
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
    }

    private func openDirectoryChain(
        rootPath: String,
        components: [String],
        createMissing: Bool
    ) throws -> Int32 {
        var currentFD = open(rootPath, O_RDONLY | O_DIRECTORY | O_CLOEXEC)
        guard currentFD >= 0 else { throw mapErrno(errno) }

        for component in components {
            var componentInfo = stat()
            // macOS openat returns ENOTDIR (rather than ELOOP) when O_DIRECTORY | O_NOFOLLOW hits a symlink.
            if fstatat(currentFD, component, &componentInfo, AT_SYMLINK_NOFOLLOW) == 0,
               (componentInfo.st_mode & S_IFMT) == S_IFLNK {
                close(currentFD)
                throw MarkdownVaultError.symlinkEscape
            }
            var nextFD = openat(currentFD, component, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
            if nextFD < 0, errno == ENOENT, createMissing {
                guard mkdirat(currentFD, component, 0o700) == 0 || errno == EEXIST else {
                    let code = errno
                    close(currentFD)
                    throw mapErrno(code)
                }
                nextFD = openat(currentFD, component, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
            }
            if nextFD < 0 {
                let code = errno
                close(currentFD)
                throw mapErrno(code)
            }
            close(currentFD)
            currentFD = nextFD
        }
        return currentFD
    }

    private func readRegularFile(in parentFD: Int32, named fileName: String) throws -> (Data, stat) {
        let fd = openat(parentFD, fileName, O_RDONLY | O_NOFOLLOW | O_CLOEXEC)
        guard fd >= 0 else { throw mapErrno(errno) }
        defer { close(fd) }

        var info = stat()
        guard fstat(fd, &info) == 0 else { throw mapErrno(errno) }
        guard (info.st_mode & S_IFMT) == S_IFREG else {
            throw MarkdownVaultError.invalidPath
        }
        guard info.st_size >= 0, info.st_size <= Int64(Self.maxNoteSizeBytes) else {
            throw MarkdownVaultError.fileTooLarge
        }

        let expectedSize = Int(info.st_size)
        var buffer = Data()
        buffer.reserveCapacity(min(expectedSize, Self.maxNoteSizeBytes))
        var chunk = [UInt8](repeating: 0, count: 16 * 1024)
        while true {
            let bytesRead = read(fd, &chunk, chunk.count)
            if bytesRead > 0 {
                if buffer.count + bytesRead > Self.maxNoteSizeBytes {
                    throw MarkdownVaultError.fileTooLarge
                }
                buffer.append(contentsOf: chunk[0..<bytesRead])
            } else if bytesRead == 0 {
                break
            } else if errno == EINTR {
                continue
            } else {
                throw mapErrno(errno)
            }
        }
        return (buffer, info)
    }

    private func writeAll(data: Data, to fd: Int32) throws {
        try data.withUnsafeBytes { rawBuffer in
            guard let base = rawBuffer.baseAddress?.assumingMemoryBound(to: UInt8.self) else { return }
            var remaining = rawBuffer.count
            var offset = 0
            while remaining > 0 {
                let written = write(fd, base.advanced(by: offset), remaining)
                if written > 0 {
                    offset += written
                    remaining -= written
                } else if written < 0, errno == EINTR {
                    continue
                } else {
                    throw mapErrno(errno)
                }
            }
        }
    }

    private func mapErrno(_ code: Int32) -> MarkdownVaultError {
        switch code {
        case ELOOP:
            .symlinkEscape
        case ENOENT:
            .noteNotFound
        case EEXIST:
            .noteAlreadyExists
        default:
            .ioFailure(String(cString: strerror(code)))
        }
    }
}
