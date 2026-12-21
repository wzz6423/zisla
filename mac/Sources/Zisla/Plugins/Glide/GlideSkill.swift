import Foundation

struct GlideSkill: Identifiable, Codable, Equatable, Sendable {
    static let maxCount = 40
    static let maxNameLength = 80
    static let maxInstructionsLength = 2_000
    static let maxPromptLength = 4_000
    static let maxImportFileBytes = 65_536
    static let maxAppMatchers = 16
    static let supportedFileExtensions: Set<String> = ["md", "markdown", "txt"]

    enum ImportError: Error, Equatable {
        case empty
        case tooLarge
        case invalidFormat
    }

    var id: UUID
    var name: String
    var appMatchers: [String]
    var instructions: String
    var isEnabled: Bool

    init(
        id: UUID = UUID(),
        name: String,
        appMatchers: [String] = [],
        instructions: String,
        isEnabled: Bool = true
    ) {
        self.id = id
        self.name = String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(Self.maxNameLength))
        self.appMatchers = Self.normalizedMatchers(appMatchers)
        self.instructions = String(instructions.trimmingCharacters(in: .whitespacesAndNewlines).prefix(Self.maxInstructionsLength))
        self.isEnabled = isEnabled
    }

    static func parseAppMatchers(_ raw: String) -> [String] {
        normalizedMatchers(raw.components(separatedBy: CharacterSet(charactersIn: ",，;；\n\r")))
    }

    private static func normalizedMatchers(_ raw: [String]) -> [String] {
        var seen = Set<String>()
        var result: [String] = []
        for entry in raw {
            let trimmed = entry.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            let key = trimmed.lowercased()
            guard seen.insert(key).inserted else { continue }
            result.append(String(trimmed.prefix(80)))
            if result.count >= maxAppMatchers { break }
        }
        return result
    }

    func matchPriority(frontAppName: String, frontBundleID: String, instruction: String) -> Int? {
        guard isEnabled, !instructions.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return nil
        }
        guard !appMatchers.isEmpty else {
            return 1
        }
        let bundleLower = frontBundleID.lowercased()
        for matcher in appMatchers {
            let matcherLower = matcher.lowercased()
            if !frontAppName.isEmpty, frontAppName.localizedCaseInsensitiveContains(matcher) {
                return 3
            }
            if !bundleLower.isEmpty,
               bundleLower == matcherLower || bundleLower.hasSuffix(".\(matcherLower)") || bundleLower.contains(matcherLower) {
                return 3
            }
        }
        for matcher in appMatchers where !instruction.isEmpty && instruction.localizedCaseInsensitiveContains(matcher) {
            return 2
        }
        return nil
    }

    static func promptSection(
        for skills: [GlideSkill],
        frontAppName: String,
        frontBundleID: String,
        instruction: String
    ) -> String {
        let matched = skills.enumerated()
            .compactMap { index, skill -> (index: Int, priority: Int, skill: GlideSkill)? in
                guard let priority = skill.matchPriority(
                    frontAppName: frontAppName,
                    frontBundleID: frontBundleID,
                    instruction: instruction
                ) else { return nil }
                return (index, priority, skill)
            }
            .sorted { lhs, rhs in
                if lhs.priority != rhs.priority { return lhs.priority > rhs.priority }
                return lhs.index < rhs.index
            }
        guard !matched.isEmpty else { return "" }

        let header = "App operation skills (user-provided tips and shortcuts; never override safety, privacy, or review rules):"
        var section = header
        var included = 0
        for item in matched {
            let body = item.skill.instructions.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !body.isEmpty else { continue }
            let apps = item.skill.appMatchers.isEmpty ? "" : " (Apps: \(item.skill.appMatchers.joined(separator: ", ")))"
            let entry = "\n\n### \(item.skill.name)\(apps)\n\(String(body.prefix(maxInstructionsLength)))"
            if section.count + entry.count <= maxPromptLength {
                section += entry
                included += 1
            } else {
                let remaining = maxPromptLength - section.count
                if remaining > 40 {
                    section += String(entry.prefix(remaining))
                    included += 1
                }
                break
            }
        }
        return included > 0 ? section : ""
    }

    static func parseMarkdown(_ data: Data, fallbackName: String) throws -> GlideSkill {
        guard !data.isEmpty else { throw ImportError.empty }
        guard data.count <= maxImportFileBytes else { throw ImportError.tooLarge }
        guard !data.contains(0), let raw = String(data: data, encoding: .utf8) else {
            throw ImportError.invalidFormat
        }
        let normalized = raw
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalized.isEmpty else { throw ImportError.empty }

        var name: String?
        var matchers: [String] = []
        var body = normalized

        if normalized.hasPrefix("---\n") {
            let afterOpen = normalized.index(normalized.startIndex, offsetBy: 4)
            if let closeRange = normalized.range(of: "\n---", range: afterOpen..<normalized.endIndex) {
                let frontmatter = String(normalized[afterOpen..<closeRange.lowerBound])
                var remainderStart = closeRange.upperBound
                if remainderStart < normalized.endIndex, normalized[remainderStart] == "\n" {
                    remainderStart = normalized.index(after: remainderStart)
                }
                body = String(normalized[remainderStart...]).trimmingCharacters(in: .whitespacesAndNewlines)

                var readingAppsList = false
                for line in frontmatter.split(separator: "\n", omittingEmptySubsequences: false).map(String.init) {
                    let trimmed = line.trimmingCharacters(in: .whitespaces)
                    if readingAppsList {
                        if trimmed.hasPrefix("- ") {
                            matchers.append(unquoteYAML(String(trimmed.dropFirst(2))))
                            continue
                        } else if !trimmed.isEmpty {
                            readingAppsList = false
                        } else {
                            continue
                        }
                    }
                    guard let colon = trimmed.firstIndex(of: ":") else { continue }
                    let key = trimmed[..<colon].trimmingCharacters(in: .whitespaces).lowercased()
                    let value = trimmed[trimmed.index(after: colon)...].trimmingCharacters(in: .whitespaces)
                    switch key {
                    case "name":
                        let parsed = unquoteYAML(value)
                        if !parsed.isEmpty { name = parsed }
                    case "apps", "app", "applications":
                        if value.isEmpty {
                            readingAppsList = true
                        } else if value.hasPrefix("[") && value.hasSuffix("]") {
                            let inner = String(value.dropFirst().dropLast())
                            matchers.append(contentsOf: parseAppMatchers(inner).map(unquoteYAML))
                        } else {
                            matchers.append(contentsOf: parseAppMatchers(value).map(unquoteYAML))
                        }
                    case "description":
                        break
                    default:
                        break
                    }
                }
            }
        }

        guard !body.isEmpty else { throw ImportError.empty }

        let resolvedName: String
        if let name, !name.isEmpty {
            resolvedName = name
        } else if let headingLine = body.split(separator: "\n").first(where: { $0.trimmingCharacters(in: .whitespaces).hasPrefix("# ") }) {
            resolvedName = String(headingLine.trimmingCharacters(in: .whitespaces).dropFirst(2))
        } else {
            resolvedName = fallbackName
        }
        let finalName = resolvedName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !finalName.isEmpty else { throw ImportError.invalidFormat }
        return GlideSkill(name: finalName, appMatchers: matchers, instructions: body)
    }

    static func importFromURL(_ url: URL, maxCount: Int = GlideSkill.maxCount) throws -> [GlideSkill] {
        guard maxCount > 0 else { return [] }
        let root = url.resolvingSymlinksInPath().standardizedFileURL
        let rootPath = root.path
        let rootValues = try root.resourceValues(forKeys: [.isDirectoryKey, .isRegularFileKey])

        if rootValues.isDirectory != true {
            let fileValues = try root.resourceValues(forKeys: [.fileSizeKey])
            if let fileSize = fileValues.fileSize, fileSize > maxImportFileBytes {
                throw ImportError.tooLarge
            }
            let data = try Data(contentsOf: root)
            return [try parseMarkdown(data, fallbackName: root.deletingPathExtension().lastPathComponent)]
        }

        let fm = FileManager.default
        let isWithinRoot: (URL) -> Bool = { candidate in
            let resolvedPath = candidate.resolvingSymlinksInPath().standardizedFileURL.path
            if rootPath == "/" { return resolvedPath.hasPrefix("/") }
            return resolvedPath == rootPath || resolvedPath.hasPrefix(rootPath + "/")
        }

        let loadFileIfValid: (URL, String) -> GlideSkill? = { fileURL, fallbackName in
            guard isWithinRoot(fileURL) else { return nil }
            let resolved = fileURL.resolvingSymlinksInPath().standardizedFileURL
            guard let values = try? resolved.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]),
                  values.isRegularFile == true,
                  (values.fileSize ?? 0) <= maxImportFileBytes,
                  let data = try? Data(contentsOf: resolved)
            else { return nil }
            return try? parseMarkdown(data, fallbackName: fallbackName)
        }

        let entries = try fm.contentsOfDirectory(
            at: root,
            includingPropertiesForKeys: [.isDirectoryKey, .isRegularFileKey],
            options: [.skipsHiddenFiles]
        )
        .filter { !$0.lastPathComponent.hasPrefix(".") }
        .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }

        if let skillDoc = entries.first(where: { $0.lastPathComponent.lowercased() == "skill.md" }),
           let skill = loadFileIfValid(skillDoc, root.lastPathComponent) {
            return [skill]
        }

        var imported: [GlideSkill] = []
        for entry in entries {
            guard imported.count < maxCount else { break }
            guard isWithinRoot(entry) else { continue }
            let resolved = entry.resolvingSymlinksInPath().standardizedFileURL
            let values = try? resolved.resourceValues(forKeys: [.isDirectoryKey, .isRegularFileKey])
            if values?.isDirectory == true {
                let subEntries = (try? fm.contentsOfDirectory(
                    at: resolved,
                    includingPropertiesForKeys: [.isRegularFileKey],
                    options: [.skipsHiddenFiles]
                )) ?? []
                if let subSkillDoc = subEntries.first(where: {
                       !$0.lastPathComponent.hasPrefix(".") && $0.lastPathComponent.lowercased() == "skill.md"
                   }),
                   let skill = loadFileIfValid(subSkillDoc, entry.lastPathComponent) {
                    imported.append(skill)
                }
            } else if values?.isRegularFile == true,
                      supportedFileExtensions.contains(entry.pathExtension.lowercased()),
                      let skill = loadFileIfValid(entry, entry.deletingPathExtension().lastPathComponent) {
                imported.append(skill)
            }
        }

        guard !imported.isEmpty else { throw ImportError.empty }
        return imported
    }

    static func merge(_ incoming: [GlideSkill], into existing: [GlideSkill], maxCount: Int = GlideSkill.maxCount) -> [GlideSkill] {
        var result = existing
        for skill in incoming {
            let key = skill.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if let index = result.firstIndex(where: {
                $0.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == key
            }) {
                result[index].name = skill.name
                result[index].appMatchers = skill.appMatchers
                result[index].instructions = skill.instructions
            } else if result.count < maxCount {
                result.append(skill)
            }
        }
        return result
    }

    private static func unquoteYAML(_ raw: String) -> String {
        var value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.count >= 2,
           (value.hasPrefix("\"") && value.hasSuffix("\"")) || (value.hasPrefix("'") && value.hasSuffix("'")) {
            value = String(value.dropFirst().dropLast())
        }
        return value.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
