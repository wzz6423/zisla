import SwiftUI
import ZislaCore
import ZislaKit

@MainActor
final class UpdateHistoryStore: ObservableObject {
    enum DownloadPhase: Equatable {
        case idle, downloading, extracting, ready
    }

    @Published private(set) var releases: [UpdateHistoryRelease]
    @Published private(set) var availableVersion: String?
    @Published private(set) var informationURL: URL?
    @Published private(set) var installedVersion: String?
    @Published private(set) var downloadFraction: Double?
    @Published private(set) var downloadPhase: DownloadPhase = .idle
    private(set) var downloadUpdate: (() -> Void)?
    private(set) var cancelDownload: (() -> Void)?
    private(set) var restartToUpdate: (() -> Void)?

    private var expectedBytes: UInt64 = 0
    private var receivedBytes: Double = 0

    init(releases: [UpdateHistoryRelease] = UpdateHistoryCatalog.load()) {
        self.releases = releases
    }

    func markAvailable(_ release: UpdateRelease, notes: UpdateReleaseNotes?, informationURL: URL? = nil) {
        availableVersion = merge(release, parsedNotes: notes.map { Self.notes(from: $0.markdown) } ?? [])
        self.informationURL = informationURL
        if installedVersion == availableVersion {
            availableVersion = nil
            self.informationURL = nil
        }
    }

    func markInstalled(_ release: UpdateRelease, notes: UpdateReleaseNotes?) {
        installedVersion = merge(release, parsedNotes: notes.map { Self.notes(from: $0.markdown) } ?? [])
        if availableVersion == installedVersion {
            availableVersion = nil
            informationURL = nil
        }
    }

    func setAvailableNotes(_ notes: UpdateReleaseNotes, for release: UpdateRelease) {
        merge(release, parsedNotes: Self.notes(from: notes.markdown))
    }

    func offerDownload(start: @escaping () -> Void) {
        resetDownload()
        downloadUpdate = start
    }

    func beginDownload(cancel: (() -> Void)? = nil) {
        resetDownload()
        cancelDownload = cancel
        downloadPhase = .downloading
    }

    func setExpectedLength(_ expectedLength: UInt64) {
        guard downloadPhase == .downloading else { return }
        expectedBytes = expectedLength
        downloadFraction = expectedLength > 0
            ? min(1, receivedBytes / Double(expectedLength))
            : nil
    }

    func receiveDownloaded(bytes: UInt64) {
        guard downloadPhase == .downloading else { return }
        receivedBytes += Double(bytes)
        guard expectedBytes > 0 else {
            downloadFraction = nil
            return
        }
        downloadFraction = min(1, receivedBytes / Double(expectedBytes))
    }

    func beginExtracting() {
        cancelDownload = nil
        downloadPhase = .extracting
        downloadFraction = 1
    }

    func markDownloadReady(restart: @escaping () -> Void) {
        cancelDownload = nil
        restartToUpdate = restart
        downloadPhase = .ready
        downloadFraction = 1
    }

    func resetDownload() {
        downloadUpdate = nil
        cancelDownload = nil
        restartToUpdate = nil
        expectedBytes = 0
        receivedBytes = 0
        downloadFraction = nil
        downloadPhase = .idle
    }

    func clearAvailable() {
        availableVersion = nil
        informationURL = nil
        resetDownload()
    }

    #if DEBUG
        func resetPreview() {
            releases.removeAll { $0.id == "0.0.0-debug" }
            clearAvailable()
        }
    #endif

    @discardableResult
    private func merge(_ release: UpdateRelease, parsedNotes: [String]) -> String {
        let incoming = UpdateHistoryRelease(
            version: release.version,
            date: "",
            baseNotes: parsedNotes,
            translations: [:]
        )
        if let index = releases.firstIndex(where: { $0.id == incoming.id }) {
            let existing = releases[index]
            if !parsedNotes.isEmpty {
                releases[index] = UpdateHistoryRelease(
                    version: existing.version,
                    date: existing.date,
                    baseNotes: parsedNotes,
                    translations: existing.translations
                )
            }
        } else {
            releases.insert(incoming, at: 0)
        }
        return incoming.id
    }

    static func notes(from markdown: String) -> [String] {
        let lines = markdown.split(separator: "\n").map {
            $0.trimmingCharacters(in: .whitespaces)
        }
        let bullets = lines.compactMap { line -> String? in
            guard line.hasPrefix("- "), line.count > 2 else { return nil }
            return plainText(String(line.dropFirst(2)))
        }
        if !bullets.isEmpty { return bullets }
        return lines.filter { !$0.isEmpty && !$0.hasPrefix("#") }.map(plainText)
    }

    private static func plainText(_ value: String) -> String {
        value
            .replacingOccurrences(of: "**", with: "")
            .replacingOccurrences(of: "`", with: "")
            .replacingOccurrences(
                of: #"\[([^\]]+)\]\([^)]+\)"#,
                with: "$1",
                options: .regularExpression
            )
            .trimmingCharacters(in: .whitespaces)
    }
}

struct UpdateHistorySection: View {
    @ObservedObject var store: UpdateHistoryStore
    let language: AppLanguage
    @State private var page = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var pageSize: Int { 3 }

    private var featuredRelease: UpdateHistoryRelease? {
        if let availableVersion = store.availableVersion,
           let release = store.releases.first(where: { $0.id == availableVersion }) {
            return release
        }
        if let installedVersion = store.installedVersion,
           let release = store.releases.first(where: { $0.id == installedVersion }) {
            return release
        }
        return nil
    }

    private var timelineReleases: [UpdateHistoryRelease] {
        guard let featuredRelease else { return store.releases }
        return store.releases.filter { $0.id != featuredRelease.id }
    }

    private var pageCount: Int {
        max(1, Int(ceil(Double(timelineReleases.count) / Double(pageSize))))
    }

    private var visibleReleases: [UpdateHistoryRelease] {
        let start = min(page, pageCount - 1) * pageSize
        return Array(timelineReleases.dropFirst(start).prefix(pageSize))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let featuredRelease {
                UpdateFeaturedReleaseCard(
                    release: featuredRelease,
                    language: language,
                    isNew: store.availableVersion == featuredRelease.id,
                    isInstalled: store.installedVersion == featuredRelease.id
                )
                .id(featuredRelease.id)
                .transition(
                    reduceMotion
                        ? .opacity
                        : .asymmetric(
                            insertion: .scale(scale: 0.94, anchor: .top).combined(with: .opacity),
                            removal: .opacity
                        )
                )
            }

            VStack(alignment: .leading, spacing: 16) {
                ForEach(visibleReleases) { release in
                    UpdateHistoryRow(
                        release: release,
                        language: language,
                        isNew: store.availableVersion == release.id,
                        isInstalled: store.installedVersion == release.id
                    )
                    .transition(
                        reduceMotion
                            ? .opacity
                            : .asymmetric(
                                insertion: .offset(x: 12).combined(with: .opacity),
                                removal: .offset(x: -8).combined(with: .opacity)
                            )
                    )
                }
            }
            .animation(reduceMotion ? nil : ZislaMotion.settingsPageSwitch, value: page)

            if pageCount > 1 {
                pager
            }
        }
        .animation(reduceMotion ? nil : ZislaMotion.selection, value: store.availableVersion)
        .animation(reduceMotion ? nil : ZislaMotion.selection, value: store.installedVersion)
        .onChange(of: pageCount) { _, count in
            page = min(page, max(0, count - 1))
        }
    }

    private var pager: some View {
        HStack(spacing: 10) {
            Spacer()
            IconButton(
                symbol: "chevron.left",
                help: AppLocalization.string("上一页", language: language),
                size: .compact
            ) {
                page = max(0, page - 1)
            }
            .disabled(page == 0)

            AppLocalizedFormatText("第 %ld 页，共 %ld 页", page + 1, pageCount)
                .font(.system(size: 9, weight: .medium, design: .monospaced))
                .foregroundStyle(.secondary)
                .contentTransition(.numericText())

            IconButton(
                symbol: "chevron.right",
                help: AppLocalization.string("下一页", language: language),
                size: .compact
            ) {
                page = min(pageCount - 1, page + 1)
            }
            .disabled(page >= pageCount - 1)
            Spacer()
        }
    }
}

struct UpdateFeaturedReleaseCard: View {
    let release: UpdateHistoryRelease
    let language: AppLanguage
    let isNew: Bool
    let isInstalled: Bool

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var notes: [String] {
        release.notes(for: language)
    }

    private var statusTitle: String {
        AppLocalization.string(isNew ? "新" : "已安装", language: language)
    }

    private var bulletColor: Color {
        isNew ? Color(red: 0.16, green: 0.64, blue: 0.48) : Color(red: 0.30, green: 0.56, blue: 0.46)
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        VStack(alignment: .leading, spacing: 0) {
            ZStack(alignment: .topLeading) {
                FullBleedBrushstrokeHeader(
                    theme: isNew ? .updateRelease : .updateInstalled,
                    hoverInteractive: true,
                    revealsOnAppear: isNew
                )
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("v\(release.id)")
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .shadow(color: .black.opacity(0.24), radius: 3, y: 1)
                        .accessibilityValue(Text(verbatim: statusTitle))
                    Text(verbatim: statusTitle)
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2.5)
                        .background(.white.opacity(0.22), in: Capsule())
                        .overlay(Capsule().strokeBorder(.white.opacity(0.36), lineWidth: 0.6))
                    Spacer(minLength: 8)
                    if !release.date.isEmpty {
                        Text(release.date)
                            .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.90))
                            .shadow(color: .black.opacity(0.20), radius: 2, y: 1)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.top, 12)
                .padding(.bottom, 22)
                .settingsScrollTopRecede()
            }
            .frame(minHeight: 74)

            Group {
                if notes.isEmpty {
                    Link(destination: URL(string: "https://github.com/wzz6423/zisla/releases/tag/v\(release.id)")!) {
                        AppLocalizedText("查看发布页面")
                    }
                    .font(.system(size: 10.5))
                    .settingsScrollTopRecede()
                } else {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(Array(notes.enumerated()), id: \.offset) { _, note in
                            HStack(alignment: .firstTextBaseline, spacing: 7) {
                                Circle()
                                    .fill(bulletColor.opacity(colorScheme == .dark ? 0.90 : 0.80))
                                    .frame(width: 4, height: 4)
                                Text(note)
                                    .font(.system(size: 10.5))
                                    .foregroundStyle(.primary.opacity(0.90))
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .settingsScrollTopRecede()
                        }
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.top, 2)
            .padding(.bottom, 14)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(
            Color.primary.opacity(colorScheme == .dark ? 0.055 : 0.028),
            in: shape
        )
        .clipShape(shape)
        .overlay {
            shape.strokeBorder(
                LinearGradient(
                    colors: colorScheme == .dark
                        ? [.white.opacity(0.18), .white.opacity(0.06)]
                        : [.white.opacity(0.65), .black.opacity(0.08)],
                    startPoint: .top,
                    endPoint: .bottom
                ),
                lineWidth: 0.75
            )
        }
        .shadow(
            color: .black.opacity(colorScheme == .dark ? 0.22 : 0.06),
            radius: 8,
            y: 3
        )
        .animation(reduceMotion ? nil : ZislaMotion.settingsPageSwitch, value: isNew)
    }
}

private struct UpdateHistoryRow: View {
    let release: UpdateHistoryRelease
    let language: AppLanguage
    let isNew: Bool
    let isInstalled: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var nodeScale: CGFloat = 0.5
    @State private var sweep: CGFloat = -1

    private var notes: [String] {
        release.notes(for: language)
    }

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            VStack(spacing: 0) {
                node
                Rectangle()
                    .fill(Color.primary.opacity(0.10))
                    .frame(width: 1)
                    .frame(maxHeight: .infinity)
            }
            .frame(width: 16)

            VStack(alignment: .leading, spacing: 7) {
                HStack(spacing: 7) {
                    Text("v\(release.id)")
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .accessibilityValue(Text(verbatim: isNew
                                ? AppLocalization.string("新", language: language)
                                : (isInstalled ? AppLocalization.string("已安装", language: language) : "")))
                    Spacer(minLength: 4)
                    if !release.date.isEmpty {
                        Text(release.date)
                            .font(.system(size: 9, weight: .medium, design: .monospaced))
                            .foregroundStyle(.secondary)
                    }
                }
                .settingsScrollTopRecede()
                if notes.isEmpty {
                    Link(destination: URL(string: "https://github.com/wzz6423/zisla/releases/tag/v\(release.id)")!) {
                        AppLocalizedText("查看发布页面")
                    }
                    .font(.system(size: 10))
                    .settingsScrollTopRecede()
                } else {
                    VStack(alignment: .leading, spacing: 5) {
                        ForEach(Array(notes.enumerated()), id: \.offset) { _, note in
                            HStack(alignment: .firstTextBaseline, spacing: 6) {
                                Circle()
                                    .fill(Color.accentColor.opacity(0.72))
                                    .frame(width: 3, height: 3)
                                Text(note)
                                    .font(.system(size: 10.5))
                                    .foregroundStyle(.primary.opacity(0.88))
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .settingsScrollTopRecede()
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .overlay {
                if isNew && !reduceMotion {
                    LinearGradient(
                        colors: [.clear, Color.accentColor.opacity(0.16), .clear],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                    .scaleEffect(x: 0.45, anchor: .center)
                    .offset(x: sweep * 420)
                    .mask(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .allowsHitTesting(false)
                }
            }
        }
        .onAppear {
            guard !reduceMotion else {
                nodeScale = 1
                return
            }
            withAnimation(ZislaMotion.selection) { nodeScale = 1 }
            guard isNew else { return }
            withAnimation(.easeInOut(duration: 1.05).delay(0.12)) { sweep = 1 }
        }
    }

    private var node: some View {
        ZStack {
            if isNew {
                Circle()
                    .stroke(Color.accentColor.opacity(0.30), lineWidth: 1)
                    .frame(width: 16, height: 16)
                    .scaleEffect(nodeScale)
            }
            Circle()
                .fill(isNew ? Color.accentColor : (isInstalled ? Color.zislaSuccess : Color.primary.opacity(0.22)))
                .frame(width: 8, height: 8)
                .scaleEffect(nodeScale)
                .shadow(
                    color: isNew ? Color.accentColor.opacity(0.45) : .clear,
                    radius: 4
                )
        }
        .frame(width: 16, height: 16)
        .accessibilityHidden(true)
    }
}
