import AppKit
import Combine
import Darwin
import Dispatch
import Foundation
import OSLog
import ZislaCore

public enum NowPlayingRepeatMode: Int, CaseIterable, Equatable, Sendable {
    case off = 1
    case one = 2
    case all = 3

    init?(mediaRemoteValue: Int?) {
        guard let mediaRemoteValue else { return nil }
        switch mediaRemoteValue {
        case 1: self = .off
        case 2: self = .one
        case 3: self = .all
        default: return nil
        }
    }

    public var next: Self {
        switch self {
        case .off: .all
        case .all: .one
        case .one: .off
        }
    }
}

public enum NowPlayingShuffleMode: Int, CaseIterable, Equatable, Sendable {
    case off = 1
    case items = 3

    init?(mediaRemoteValue: Int?) {
        guard let mediaRemoteValue else { return nil }
        switch mediaRemoteValue {
        case 1: self = .off
        case 2, 3: self = .items
        default: return nil
        }
    }

    public var isEnabled: Bool { self == .items }

    public var toggled: Self {
        self == .off ? .items : .off
    }
}

public enum NowPlayingPlaybackMode: String, CaseIterable, Equatable, Sendable {
    case sequential
    case repeatOne
    case random

    var mediaRemoteRepeatMode: Int {
        self == .repeatOne ? 2 : 1
    }

    var mediaRemoteShuffleMode: Int {
        self == .random ? 3 : 1
    }
}

public enum NowPlayingFavoriteControl: Equatable, Sendable {
    case like
    case wishList
}

struct MediaDuration {
    let seconds: Double
    let milliseconds: Int

    init?(_ seconds: Double?) {
        guard let seconds, seconds > 0,
              let milliseconds = Int(exactly: (seconds * 1_000).rounded()) else { return nil }
        self.seconds = seconds
        self.milliseconds = milliseconds
    }

    static func elapsedSeconds(_ seconds: Double?) -> Double? {
        seconds == 0 ? 0 : MediaDuration(seconds)?.seconds
    }
}

public struct NowPlayingSnapshot: Equatable, Sendable {
    public var title: String
    public var artist: String
    public var album: String?
    public var artworkData: Data?
    public var duration: Double?
    public var elapsedTime: Double?
    public var timestamp: Date?
    public var isPlaying: Bool
    public var isVideo: Bool
    public var sourceApplication: String?
    public var sourceBundleIdentifier: String?
    public var sourcePID: pid_t?
    public var sourceIconData: Data?
    public var supportsControls: Bool
    public var lyrics: SyncedLyrics?
    public var playbackMode: NowPlayingPlaybackMode?
    public var repeatMode: NowPlayingRepeatMode?
    public var shuffleMode: NowPlayingShuffleMode?
    public var playbackRate: Double?
    public var supportsPlaybackModeControl: Bool
    public var isFavorite: Bool?
    public var favoriteControl: NowPlayingFavoriteControl?
    /// Playback mode is approximate — filled in by app specialisation rather than reported precisely by MediaRemote,
    /// so the UI should show a cycle button rather than a precise selection menu.
    public var playbackModeIsApproximate: Bool

    public init(
        title: String,
        artist: String,
        album: String?,
        artworkData: Data?,
        duration: Double?,
        elapsedTime: Double?,
        timestamp: Date? = nil,
        isPlaying: Bool,
        isVideo: Bool = false,
        sourceApplication: String? = nil,
        sourceBundleIdentifier: String? = nil,
        sourcePID: pid_t? = nil,
        sourceIconData: Data? = nil,
        supportsControls: Bool = true,
        lyrics: SyncedLyrics? = nil,
        playbackMode: NowPlayingPlaybackMode? = nil,
        repeatMode: NowPlayingRepeatMode? = nil,
        shuffleMode: NowPlayingShuffleMode? = nil,
        playbackRate: Double? = nil,
        supportsPlaybackModeControl: Bool? = nil,
        isFavorite: Bool? = nil,
        favoriteControl: NowPlayingFavoriteControl? = nil,
        playbackModeIsApproximate: Bool = false
    ) {
        self.title = title
        self.artist = artist
        self.album = album
        self.artworkData = artworkData
        self.duration = duration
        self.elapsedTime = elapsedTime
        self.timestamp = timestamp
        self.isPlaying = isPlaying
        self.isVideo = isVideo
        self.sourceApplication = sourceApplication
        self.sourceBundleIdentifier = sourceBundleIdentifier
        self.sourcePID = sourcePID
        self.sourceIconData = sourceIconData
        self.supportsControls = supportsControls
        self.lyrics = lyrics
        self.playbackMode = playbackMode
        self.repeatMode = repeatMode
        self.shuffleMode = shuffleMode
        self.playbackRate = playbackRate
        self.supportsPlaybackModeControl = supportsPlaybackModeControl
            ?? (playbackMode != nil || repeatMode != nil || shuffleMode != nil)
        self.isFavorite = isFavorite
        self.favoriteControl = favoriteControl
        self.playbackModeIsApproximate = playbackModeIsApproximate
    }

    /// True only when time-synced lyrics need periodic updates during playback.
    public var hasActiveTimedLyrics: Bool {
        isPlaying && !(lyrics?.lines.isEmpty ?? true)
    }

    /// True when non-video media carries time-synced lyrics for detailed collapsed display.
    public var hasSyncedLyrics: Bool {
        !isVideo && !(lyrics?.lines.isEmpty ?? true)
    }

    /// True when controls are active and the item has finite positive duration and elapsed position.
    public var supportsSeek: Bool {
        guard supportsControls,
              let duration, duration.isFinite, duration > 0,
              let elapsedTime, elapsedTime.isFinite
        else { return false }
        return true
    }

    public func elapsedTime(at date: Date) -> Double? {
        guard let elapsedTime else { return nil }
        guard isPlaying, let timestamp else { return elapsedTime }
        let effectiveRate = playbackRate.flatMap { $0.isFinite && $0 > 0 ? $0 : nil } ?? 1
        let delta = max(0, date.timeIntervalSince(timestamp)) * effectiveRate
        guard let advanced = MediaDuration.elapsedSeconds(elapsedTime + delta) else { return nil }
        if let duration, duration > 0 {
            if playbackMode == .repeatOne, advanced >= duration {
                return advanced.truncatingRemainder(dividingBy: duration)
            }
            return min(advanced, duration)
        }
        return advanced
    }
}

@MainActor
public final class NowPlayingService: ObservableObject {
    private static let qqMusicLogger = Logger(subsystem: "dev.wzz.zisla", category: "MediaAppSpecialist")
    enum RemotePlaybackState: Equatable, Sendable {
        case unavailable
        case pending
        case playing
        case paused
    }

    private enum RemoteInfoState {
        case unavailable
        case pending
        case available
        case empty
    }

    private struct ControlIdentity: Equatable {
        var title: String
        var artist: String
        var duration: Double?
        var source: String?

        init(_ snapshot: NowPlayingSnapshot) {
            title = snapshot.title
            artist = snapshot.artist
            duration = MediaDuration(snapshot.duration)?.seconds
            source =
                snapshot.sourceBundleIdentifier.map { "bundle:\($0)" }
                    ?? snapshot.sourcePID.map { "pid:\($0)" }
        }
    }

    private struct PlaybackModeSourceIdentity: Equatable {
        var source: String?

        init(_ snapshot: NowPlayingSnapshot) {
            source =
                snapshot.sourcePID.map { "pid:\($0)" }
                    ?? snapshot.sourceBundleIdentifier.map { "bundle:\($0)" }
        }
    }

    struct ArtworkRefreshIdentity: Equatable {
        var title: String
        var artist: String
        var duration: Double?
        var sourceBundleIdentifier: String?
        var sourcePID: pid_t?

        init(_ snapshot: NowPlayingSnapshot) {
            title = LyricsService.normalized(snapshot.title)
            artist = LyricsService.normalized(snapshot.artist)
            duration = snapshot.duration
            sourceBundleIdentifier = snapshot.sourceBundleIdentifier
            sourcePID = snapshot.sourcePID
        }

        func matches(_ snapshot: NowPlayingSnapshot) -> Bool {
            guard title == LyricsService.normalized(snapshot.title),
                  artist == LyricsService.normalized(snapshot.artist),
                  Self.durationsMatch(duration, snapshot.duration)
            else { return false }
            return NowPlayingService.sourceIdentityMatches(
                expectedBundleIdentifier: sourceBundleIdentifier,
                expectedPID: sourcePID,
                actualBundleIdentifier: snapshot.sourceBundleIdentifier,
                actualPID: snapshot.sourcePID
            )
        }

        private static func durationsMatch(_ lhs: Double?, _ rhs: Double?) -> Bool {
            guard let lhs, let rhs, lhs > 0, rhs > 0 else { return true }
            return abs(lhs - rhs) <= 2
        }
    }

    private struct TimedControlOverride<Value: Equatable> {
        var identity: ControlIdentity
        var value: Value
        var expiresAt: Date
    }

    public enum Command: Int, Sendable {
        case play = 0
        case pause = 1
        case togglePlayPause = 2
        case next = 4
        case previous = 5
        case likeTrack = 21
        case addTrackToWishList = 107
        case removeTrackFromWishList = 108
    }

    typealias PrepareQQMusicPlaybackCommand = @MainActor (Command, pid_t?, String?) -> (@Sendable () -> Bool)?
    typealias FetchBundleNowPlayingInfo = @MainActor (
        String,
        @escaping @MainActor ([MediaRemoteAdapterPayload]) -> Void
    ) -> Bool
    typealias FetchArtworkNowPlayingInfo = @MainActor (
        @escaping @MainActor (MediaRemoteAdapterPayload?) -> Void
    ) -> Bool

    /// MediaRemote command ID for changing playback rate (`kMRChangePlaybackRate`).
    private static let changePlaybackRateCommandID = 19
    private static let playbackRateOptionKey = "kMRMediaRemoteOptionPlaybackRate"

    @Published public private(set) var snapshot: NowPlayingSnapshot?
    @Published public private(set) var isAvailable = false
    public var isCyclingPlaybackMode: Bool { specialistPlaybackModeCycleTask != nil }

    private typealias InfoCallback = @convention(block) (NSDictionary?) -> Void
    private typealias BoolCallback = @convention(block) (Bool) -> Void
    private typealias PIDCallback = @convention(block) (pid_t) -> Void
    private typealias GetInfoFunction = @convention(c) (DispatchQueue, InfoCallback) -> Void
    private typealias GetPlayingFunction = @convention(c) (DispatchQueue, BoolCallback) -> Void
    private typealias GetPIDFunction = @convention(c) (DispatchQueue, PIDCallback) -> Void
    private typealias RegisterFunction = @convention(c) (DispatchQueue) -> Void
    typealias SendCommandFunction = @convention(c) (Int, NSDictionary?) -> Bool
    typealias SetModeFunction = @convention(c) (Int) -> Void
    private typealias SetElapsedTimeFunction = @convention(c) (Double) -> Void

    private let audioMonitor = AudioPlaybackMonitor()
    private let iconCache: ApplicationIconDataCache
    private let loadLyrics: @Sendable (String, String, Double?, String?) async -> LyricsSearchResult
    private let adapterClient: MediaRemoteAdapterControlling
    private let specialist = MediaAppSpecialist.shared
    private let prepareQQMusicPlaybackCommand: PrepareQQMusicPlaybackCommand
    private let fetchBundleNowPlayingInfo: FetchBundleNowPlayingInfo?
    private let fetchArtworkNowPlayingInfo: FetchArtworkNowPlayingInfo?
    private let artworkRefreshSleep: @Sendable (Duration) async throws -> Void
    private let bundleMetadataRefreshInterval: Duration
    private let bundleMetadataEmptyInterval: Duration
    private let bundleMetadataSleep: @Sendable (Duration) async throws -> Void
    private var bundleFallbackTask: Task<Void, Never>?
    private var bundleFallbackGeneration: UInt64 = 0
    private var bundleFallbackBundleIdentifier: String?
    private var bundleFallbackProcessIdentifiers: [pid_t] = []
    private var bundleFallbackSource: AudioPlaybackSource?
    private var bundleFallbackSnapshot: NowPlayingSnapshot?
    private(set) var qqMusicPlaybackTask: Task<Void, Never>?
    private var qqMusicPlaybackGeneration: UInt64 = 0
    private var activeProfile: MediaAppProfile?
    private var framework: UnsafeMutableRawPointer?
    private var getInfo: GetInfoFunction?
    private var getPlaying: GetPlayingFunction?
    private var getPID: GetPIDFunction?
    private var registerNotifications: RegisterFunction?
    private var sendCommandFunction: SendCommandFunction?
    private var setRepeatModeFunction: SetModeFunction?
    private var setShuffleModeFunction: SetModeFunction?
    private var setElapsedTimeHandler: ((Double) -> Void)?
    private var observers: [NSObjectProtocol] = []
    private var remoteSnapshot: NowPlayingSnapshot?
    private var remotePlaybackState: RemotePlaybackState = .unavailable
    private var remoteInfoState: RemoteInfoState = .unavailable
    private var remotePID: pid_t?
    private var remotePIDPending = false
    private var refreshStartingPID: pid_t?
    private var refreshGeneration: UInt64 = 0
    private(set) var lyricsTask: Task<Void, Never>?
    private(set) var artworkRefreshTask: Task<Void, Never>?
    private var artworkRefreshIdentity: ArtworkRefreshIdentity?
    private var artworkRefreshGeneration: UInt64 = 0
    private var lyricsIdentity: LyricsTrackIdentity?
    public private(set) var resolvedLyrics: SyncedLyrics?
    /// Full artist name resolved from the lyrics API (MediaRemote usually returns only the first artist).
    private var resolvedArtist: String?
    private var playbackModeOverride: TimedControlOverride<NowPlayingPlaybackMode>?
    private var repeatModeOverride: TimedControlOverride<NowPlayingRepeatMode>?
    private var shuffleModeOverride: TimedControlOverride<NowPlayingShuffleMode>?
    private var playbackRateOverride: TimedControlOverride<Double>?
    private var playbackStateOverride: TimedControlOverride<Bool>?
    private var favoriteOverride: TimedControlOverride<Bool>?
    private var specialistPlaybackModeIdentity: PlaybackModeSourceIdentity?
    private var specialistPlaybackModeState: NowPlayingPlaybackMode?
    private var specialistFavoriteIdentity: ControlIdentity?
    private var specialistFavoriteState: Bool?
    private var playbackModeOverrideExpirationTask: Task<Void, Never>?
    private var playbackStateOverrideExpirationTask: Task<Void, Never>?
    private var favoriteOverrideExpirationTask: Task<Void, Never>?
    private var specialistPlaybackModeRefreshTask: Task<Void, Never>?
    private var specialistPlaybackModeCycleTask: Task<Void, Never>?
    private var specialistFavoriteRefreshTask: Task<Void, Never>?
    private var usesAdapter = false
    private var isRunning = false
    private var lifecycleGeneration: UInt64 = 0
    private var spectrumMonitoringEnabled = false
    private var spectrumVisualizationEnabled = false
    private var spectrumCancellable: AnyCancellable?
    private var systemAudioIsAudible = false
    private var playbackRefreshGeneration: UInt64 = 0
    private var adapterPlaybackMode: NowPlayingPlaybackMode?
    private var adapterPlaybackModeIdentity: ControlIdentity?
    private var playbackModeCommandGeneration: UInt64 = 0
    private var repeatModeCommandGeneration: UInt64 = 0
    private var shuffleModeCommandGeneration: UInt64 = 0
    private var playbackRateCommandGeneration: UInt64 = 0
    public private(set) var preferredSource: MediaSourcePreference = .automatic

    public var availablePlaybackRates: [BrowserPlaybackRate] {
        usesAdapter ? BrowserPlaybackRate.adapterSupportedCases : BrowserPlaybackRate.allCases
    }

    private let controlOverrideLifetime: TimeInterval = 2

    public convenience init() {
        let lyricsService = LyricsService()
        self.init(loadLyricsWithSource: { title, artist, duration, sourceBundleIdentifier in
            await lyricsService.lyrics(
                title: title,
                artist: artist,
                duration: duration,
                sourceBundleIdentifier: sourceBundleIdentifier
            )
        })
    }

    convenience init(
        loadLyrics: @escaping @Sendable (String, String, Double?) async -> LyricsSearchResult,
        initialRemoteSnapshot: NowPlayingSnapshot? = nil,
        initialRemotePID: pid_t? = nil,
        systemAudioIsAudible: Bool = false,
        iconCache: ApplicationIconDataCache = .shared,
        sendCommand: SendCommandFunction? = nil,
        setRepeatMode: SetModeFunction? = nil,
        setShuffleMode: SetModeFunction? = nil,
        adapterClient: MediaRemoteAdapterControlling = MediaRemoteAdapterClient(),
        usesAdapter: Bool = false,
        setElapsedTime: ((Double) -> Void)? = nil,
        prepareQQMusicPlaybackCommand: @escaping PrepareQQMusicPlaybackCommand = MediaAppSpecialist.shared.prepareQQMusicPlaybackCommand,
        fetchBundleNowPlayingInfo: FetchBundleNowPlayingInfo? = nil,
        fetchArtworkNowPlayingInfo: FetchArtworkNowPlayingInfo? = nil,
        artworkRefreshSleep: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) },
        bundleMetadataRefreshInterval: Duration = .seconds(3),
        bundleMetadataEmptyInterval: Duration = .seconds(10),
        bundleMetadataSleep: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }
    ) {
        self.init(
            loadLyricsWithSource: { title, artist, duration, _ in
                await loadLyrics(title, artist, duration)
            },
            initialRemoteSnapshot: initialRemoteSnapshot,
            initialRemotePID: initialRemotePID,
            systemAudioIsAudible: systemAudioIsAudible,
            iconCache: iconCache,
            sendCommand: sendCommand,
            setRepeatMode: setRepeatMode,
            setShuffleMode: setShuffleMode,
            adapterClient: adapterClient,
            usesAdapter: usesAdapter,
            setElapsedTime: setElapsedTime,
            prepareQQMusicPlaybackCommand: prepareQQMusicPlaybackCommand,
            fetchBundleNowPlayingInfo: fetchBundleNowPlayingInfo,
            fetchArtworkNowPlayingInfo: fetchArtworkNowPlayingInfo,
            artworkRefreshSleep: artworkRefreshSleep,
            bundleMetadataRefreshInterval: bundleMetadataRefreshInterval,
            bundleMetadataEmptyInterval: bundleMetadataEmptyInterval,
            bundleMetadataSleep: bundleMetadataSleep
        )
    }

    init(
        loadLyricsWithSource: @escaping @Sendable (String, String, Double?, String?) async -> LyricsSearchResult,
        initialRemoteSnapshot: NowPlayingSnapshot? = nil,
        initialRemotePID: pid_t? = nil,
        systemAudioIsAudible: Bool = false,
        iconCache: ApplicationIconDataCache = .shared,
        sendCommand: SendCommandFunction? = nil,
        setRepeatMode: SetModeFunction? = nil,
        setShuffleMode: SetModeFunction? = nil,
        adapterClient: MediaRemoteAdapterControlling = MediaRemoteAdapterClient(),
        usesAdapter: Bool = false,
        setElapsedTime: ((Double) -> Void)? = nil,
        prepareQQMusicPlaybackCommand: @escaping PrepareQQMusicPlaybackCommand = MediaAppSpecialist.shared.prepareQQMusicPlaybackCommand,
        fetchBundleNowPlayingInfo: FetchBundleNowPlayingInfo? = nil,
        fetchArtworkNowPlayingInfo: FetchArtworkNowPlayingInfo? = nil,
        artworkRefreshSleep: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) },
        bundleMetadataRefreshInterval: Duration = .seconds(3),
        bundleMetadataEmptyInterval: Duration = .seconds(10),
        bundleMetadataSleep: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }
    ) {
        loadLyrics = loadLyricsWithSource
        self.iconCache = iconCache
        self.adapterClient = adapterClient
        self.usesAdapter = usesAdapter
        sendCommandFunction = sendCommand
        setRepeatModeFunction = setRepeatMode
        setShuffleModeFunction = setShuffleMode
        setElapsedTimeHandler = setElapsedTime
        self.prepareQQMusicPlaybackCommand = prepareQQMusicPlaybackCommand
        self.fetchBundleNowPlayingInfo = fetchBundleNowPlayingInfo
        self.fetchArtworkNowPlayingInfo = fetchArtworkNowPlayingInfo
        self.artworkRefreshSleep = artworkRefreshSleep
        self.bundleMetadataRefreshInterval = bundleMetadataRefreshInterval
        self.bundleMetadataEmptyInterval = bundleMetadataEmptyInterval
        self.bundleMetadataSleep = bundleMetadataSleep
        remoteSnapshot = initialRemoteSnapshot
        remotePlaybackState = initialRemoteSnapshot.map { $0.isPlaying ? .playing : .paused } ?? .unavailable
        remotePID = initialRemotePID ?? initialRemoteSnapshot?.sourcePID
        self.systemAudioIsAudible = systemAudioIsAudible
    }

    public func setPreferredSource(_ preference: MediaSourcePreference) {
        guard preferredSource != preference else { return }
        preferredSource = preference
        qqMusicPlaybackGeneration &+= 1
        qqMusicPlaybackTask = nil
        playbackModeOverride = nil
        repeatModeOverride = nil
        shuffleModeOverride = nil
        playbackRateOverride = nil
        playbackStateOverride = nil
        favoriteOverride = nil
        specialistPlaybackModeIdentity = nil
        specialistPlaybackModeState = nil
        specialistFavoriteIdentity = nil
        specialistFavoriteState = nil
        playbackModeOverrideExpirationTask?.cancel()
        playbackModeOverrideExpirationTask = nil
        playbackStateOverrideExpirationTask?.cancel()
        playbackStateOverrideExpirationTask = nil
        favoriteOverrideExpirationTask?.cancel()
        favoriteOverrideExpirationTask = nil
        specialistPlaybackModeRefreshTask?.cancel()
        specialistPlaybackModeRefreshTask = nil
        specialistPlaybackModeCycleTask?.cancel()
        specialistPlaybackModeCycleTask = nil
        specialistFavoriteRefreshTask?.cancel()
        specialistFavoriteRefreshTask = nil
        adapterPlaybackMode = nil
        adapterPlaybackModeIdentity = nil
        activeProfile = nil
        resolveSnapshot()
    }

    public func start() {
        guard !isRunning else { return }
        lifecycleGeneration &+= 1
        let lifecycleGeneration = self.lifecycleGeneration
        isRunning = true
        if ProcessInfo.processInfo.environment["ZISLA_VISUAL_MEDIA_FIXTURE"] == "1" {
            let artwork = ProcessInfo.processInfo.environment["ZISLA_VISUAL_MEDIA_ARTWORK"]
                .flatMap { try? Data(contentsOf: URL(fileURLWithPath: $0)) }
            snapshot = NowPlayingSnapshot(
                title: "遇上你之前的我",
                artist: "Gareth.T",
                album: "遇上你之前的我",
                artworkData: artwork,
                duration: 215,
                elapsedTime: 73,
                timestamp: .now,
                isPlaying: true,
                supportsControls: true,
                lyrics: SyncedLyrics(lines: [
                    .init(time: 0, text: "从不想太多 就简单的"),
                    .init(time: 70, text: "总说无所谓的我"),
                    .init(time: 80, text: "何谓窝囊 漂泊"),
                ]),
                playbackMode: .repeatOne,
                isFavorite: true,
                favoriteControl: .wishList
            )
            isAvailable = true
            return
        }
        guard framework == nil, !usesAdapter else { return }
        let path = "/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote"
        if let handle = dlopen(path, RTLD_LAZY | RTLD_LOCAL) {
            framework = handle
            getInfo = loadSymbol("MRMediaRemoteGetNowPlayingInfo", from: handle)
            getPlaying = loadSymbol("MRMediaRemoteGetNowPlayingApplicationIsPlaying", from: handle)
            getPID = loadSymbol("MRMediaRemoteGetNowPlayingApplicationPID", from: handle)
            registerNotifications = loadSymbol(
                "MRMediaRemoteRegisterForNowPlayingNotifications",
                from: handle
            )
            sendCommandFunction = loadSymbol("MRMediaRemoteSendCommand", from: handle)
            setRepeatModeFunction = loadSymbol("MRMediaRemoteSetRepeatMode", from: handle)
            setShuffleModeFunction = loadSymbol("MRMediaRemoteSetShuffleMode", from: handle)
            if let function: SetElapsedTimeFunction = loadSymbol("MRMediaRemoteSetElapsedTime", from: handle) {
                setElapsedTimeHandler = { function($0) }
            }
            registerNotifications?(DispatchQueue.main)
            registerMediaRemoteObservers()
        }
        registerApplicationIconObserver()

        audioMonitor.onSourcesChanged = { [weak self] _ in
            guard let self,
                  self.isRunning,
                  self.lifecycleGeneration == lifecycleGeneration
            else { return }
            if !self.usesAdapter { self.refreshRemoteInfo() }
            self.resolveSnapshot()
        }
        usesAdapter = adapterClient.start(
            onEvent: { [weak self] event in
                guard let self,
                      self.isRunning,
                      self.usesAdapter,
                      self.lifecycleGeneration == lifecycleGeneration
                else { return }
                self.consumeAdapterPayload(event.payload)
            },
            onTermination: { [weak self] in
                guard let self,
                      self.isRunning,
                      self.lifecycleGeneration == lifecycleGeneration
                else { return }
                self.adapterDidTerminate()
            }
        )
        remotePlaybackState =
            usesAdapter
                ? .pending
                : (getPlaying == nil ? .unavailable : .pending)
        remoteInfoState = usesAdapter ? .pending : .unavailable
        remotePIDPending = usesAdapter ? false : getPID != nil
        audioMonitor.start()
        spectrumCancellable = AudioSpectrumService.shared.$isAudible
            .removeDuplicates()
            .sink { [weak self] audible in
                Task { @MainActor [weak self] in
                    guard let self,
                          self.isRunning,
                          self.lifecycleGeneration == lifecycleGeneration
                    else { return }
                    let wasAudible = self.systemAudioIsAudible
                    self.systemAudioIsAudible = audible
                    if audible { self.playbackRefreshGeneration &+= 1 }
                    self.audioMonitor.refresh()
                    if Self.shouldRefreshPlaybackAfterAudioChange(
                        wasAudible: wasAudible,
                        isAudible: audible,
                        snapshot: self.snapshot
                    ) {
                        self.refreshPlaybackAfterAudioStops()
                    }
                    self.resolveSnapshot()
                }
            }
        updateSpectrumMonitoring()
        isAvailable = usesAdapter || getInfo != nil || audioMonitor.isSupported
        if usesAdapter {
            audioMonitor.refresh()
            resolveSnapshot()
        } else {
            refresh()
        }
    }

    public func setSpectrumMonitoringEnabled(_ enabled: Bool) {
        guard spectrumMonitoringEnabled != enabled else { return }
        spectrumMonitoringEnabled = enabled
        updateSpectrumMonitoring()
    }

    public func setSpectrumVisualizationEnabled(_ enabled: Bool) {
        guard spectrumVisualizationEnabled != enabled else { return }
        spectrumVisualizationEnabled = enabled
        updateSpectrumMonitoring()
    }

    public func stop() {
        isRunning = false
        lifecycleGeneration &+= 1
        qqMusicPlaybackGeneration &+= 1
        qqMusicPlaybackTask = nil
        spectrumMonitoringEnabled = false
        spectrumVisualizationEnabled = false
        for observer in observers {
            NotificationCenter.default.removeObserver(observer)
        }
        observers.removeAll()
        iconCache.cancelPendingRetries()
        audioMonitor.onSourcesChanged = nil
        audioMonitor.stop()
        spectrumCancellable?.cancel()
        spectrumCancellable = nil
        systemAudioIsAudible = false
        refreshGeneration &+= 1
        playbackRefreshGeneration &+= 1
        AudioSpectrumService.shared.stop()
        usesAdapter = false
        adapterClient.stop()
        if let framework { dlclose(framework) }
        framework = nil
        getInfo = nil
        getPlaying = nil
        getPID = nil
        registerNotifications = nil
        sendCommandFunction = nil
        setRepeatModeFunction = nil
        setShuffleModeFunction = nil
        setElapsedTimeHandler = nil
        remoteSnapshot = nil
        remotePID = nil
        remotePlaybackState = .unavailable
        remoteInfoState = .unavailable
        remotePIDPending = false
        refreshStartingPID = nil
        clearLyrics()
        cancelBundleMetadataRefresh()
        artworkRefreshTask?.cancel()
        artworkRefreshTask = nil
        artworkRefreshIdentity = nil
        artworkRefreshGeneration &+= 1
        playbackModeOverride = nil
        repeatModeOverride = nil
        shuffleModeOverride = nil
        playbackRateOverride = nil
        playbackStateOverride = nil
        favoriteOverride = nil
        specialistPlaybackModeIdentity = nil
        specialistPlaybackModeState = nil
        specialistFavoriteIdentity = nil
        specialistFavoriteState = nil
        playbackModeOverrideExpirationTask?.cancel()
        playbackModeOverrideExpirationTask = nil
        playbackStateOverrideExpirationTask?.cancel()
        playbackStateOverrideExpirationTask = nil
        favoriteOverrideExpirationTask?.cancel()
        favoriteOverrideExpirationTask = nil
        specialistPlaybackModeRefreshTask?.cancel()
        specialistPlaybackModeRefreshTask = nil
        specialistPlaybackModeCycleTask?.cancel()
        specialistPlaybackModeCycleTask = nil
        specialistFavoriteRefreshTask?.cancel()
        specialistFavoriteRefreshTask = nil
        adapterPlaybackMode = nil
        adapterPlaybackModeIdentity = nil
        playbackModeCommandGeneration &+= 1
        activeProfile = nil
        snapshot = nil
        isAvailable = false
    }

    private func updateSpectrumMonitoring() {
        guard isRunning,
              ProcessInfo.processInfo.environment["ZISLA_VISUAL_MEDIA_FIXTURE"] != "1"
        else { return }
        AudioSpectrumService.shared.setVisualizationEnabled(spectrumVisualizationEnabled)
        if spectrumMonitoringEnabled {
            // Read-only process observation must find playback before the tap opens audio I/O.
            let hasActivePlayback = audioMonitor.isSupported
                ? !audioMonitor.sources.isEmpty
                : snapshot?.isPlaying == true
            AudioSpectrumService.shared.startMonitoring(hasActivePlayback: hasActivePlayback)
        } else {
            AudioSpectrumService.shared.stop()
        }
    }

    public func refresh() {
        guard isRunning else { return }
        audioMonitor.refresh()
        if !usesAdapter { refreshRemoteInfo() }
        resolveSnapshot()
    }

    public func currentMusicPlayer() -> NSRunningApplication? {
        let players = [MediaSourcePreference.qqMusic, .appleMusic, .spotify].flatMap { source in
            source.bundleIdentifiers.flatMap { NSRunningApplication.runningApplications(withBundleIdentifier: $0) }
        }
        let playing = players.filter { AudioPlaybackMonitor.isPlayingAudio(pid: $0.processIdentifier) }
        if playing.count == 1 { return playing[0] }
        return (playing.isEmpty ? players : playing).first {
            $0.processIdentifier == snapshot?.sourcePID && snapshot?.isVideo == false
        }
    }

    public func favoriteCurrentTrack(in app: NSRunningApplication, expected: NowPlayingSnapshot?) async throws -> Bool {
        if let expected, expected.sourcePID == app.processIdentifier {
            guard let snapshot, snapshot.sourcePID == expected.sourcePID,
                  ControlIdentity(snapshot) == ControlIdentity(expected) else { return false }
        }
        if MediaSourcePreference.appleMusic.matches(bundleIdentifier: app.bundleIdentifier) {
            return specialist.favoriteAppleMusicTrack()
        }
        guard MediaSourcePreference.qqMusic.matches(bundleIdentifier: app.bundleIdentifier),
              try await MediaAppSpecialist.favoriteQQMusicTrack(pid: app.processIdentifier) else { return false }
        if let snapshot, snapshot.sourcePID == app.processIdentifier {
            scheduleSpecialistFavoriteRefresh(for: snapshot)
        }
        return true
    }

    public func pauseMusic(in app: NSRunningApplication) async throws -> Bool {
        let pid = app.processIdentifier
        if MediaSourcePreference.qqMusic.matches(bundleIdentifier: app.bundleIdentifier) {
            let paused = await withTaskGroup(of: Bool.self) { group in
                group.addTask { MediaAppSpecialist.pressQQMusicMenuItem(pid: pid, labels: ["暂停"]) }
                return await group.next() ?? false
            }
            if !paused { return snapshot?.sourcePID == pid && snapshot?.isPlaying == false && !AudioPlaybackMonitor.isPlayingAudio(pid: pid) }
        } else if !specialist.sendScriptedPlaybackCommand(.pause, bundleIdentifier: app.bundleIdentifier) {
            return false
        }
        for _ in 0..<12 {
            try await Task.sleep(for: .milliseconds(100))
            guard !app.isTerminated else { return false }
            if !AudioPlaybackMonitor.isPlayingAudio(pid: pid) { return true }
        }
        return false
    }

    public func minimizeMusicPlayer(_ app: NSRunningApplication) async -> Bool {
        await MediaAppSpecialist.minimizePlayer(pid: app.processIdentifier)
    }

    public func playQQMusicDaily(in app: NSRunningApplication, eventTag: Int64) async throws -> Bool {
        let isValidPlayer = MediaSourcePreference.qqMusic.matches(bundleIdentifier: app.bundleIdentifier)
        let pid = app.processIdentifier
        return try await runQQMusicDailyLoop(
            isValidPlayer: isValidPlayer,
            isTerminated: { app.isTerminated },
            isReadyAndActive: { app.isFinishedLaunching },
            playback: {
                let track = self.snapshot.flatMap { $0.sourcePID == pid ? $0 : nil }
                return (track?.isPlaying == true || AudioPlaybackMonitor.isPlayingAudio(pid: pid), track)
            },
            step: { state in
                state = await withTaskGroup(of: MediaAppSpecialist.DailyMixState.self) { group in
                    group.addTask { [state] in
                        var updated = state
                        MediaAppSpecialist.stepQQMusicDailyMix(pid: pid, state: &updated, eventTag: eventTag)
                        return updated
                    }
                    return await group.next() ?? state
                }
            }
        )
    }

    public func playQQMusicFavorites(in app: NSRunningApplication, eventTag: Int64) async throws -> Bool {
        let isValidPlayer = MediaSourcePreference.qqMusic.matches(bundleIdentifier: app.bundleIdentifier)
        let pid = app.processIdentifier
        return try await runQQMusicDailyLoop(
            isValidPlayer: isValidPlayer,
            isTerminated: { app.isTerminated },
            isReadyAndActive: { app.isFinishedLaunching },
            playback: {
                let track = self.snapshot.flatMap { $0.sourcePID == pid ? $0 : nil }
                return (track?.isPlaying == true || AudioPlaybackMonitor.isPlayingAudio(pid: pid), track)
            },
            step: { state in
                state = await withTaskGroup(of: MediaAppSpecialist.DailyMixState.self) { group in
                    group.addTask { [state] in
                        var updated = state
                        await MediaAppSpecialist.stepQQMusicFavorites(pid: pid, state: &updated, eventTag: eventTag)
                        return updated
                    }
                    return await group.next() ?? state
                }
            }
        )
    }

    func runQQMusicDailyLoop(
        isValidPlayer: Bool,
        isTerminated: () -> Bool,
        isReadyAndActive: () -> Bool,
        playback: () -> (playing: Bool, track: NowPlayingSnapshot?),
        step: (inout MediaAppSpecialist.DailyMixState) async -> Void,
        now: () -> ContinuousClock.Instant = { .now },
        wallClock: () -> Date = { .now },
        sleep: (Duration) async throws -> Void = { try await Task.sleep(for: $0) },
        timeout: Duration = .seconds(15)
    ) async throws -> Bool {
        guard isValidPlayer else { return false }
        func effectiveElapsed(_ track: NowPlayingSnapshot?) -> TimeInterval? {
            track?.elapsedTime(at: wallClock()) ?? track?.elapsedTime
        }
        var state = MediaAppSpecialist.DailyMixState()
        let deadline = now() + timeout
        var wasPlaying = false
        var previousTrack: ControlIdentity?
        var previousElapsed: TimeInterval?
        var previousTimestamp: Date?
        while true {
            try Task.checkCancellation()
            guard !isTerminated() else { return false }
            let current = playback()
            // Audio from the old queue can continue even if the playlist ignores AXPress.
            if state.playPressCount == 0 {
                wasPlaying = current.playing
                previousTrack = current.track.map(ControlIdentity.init)
                previousElapsed = effectiveElapsed(current.track)
                previousTimestamp = current.track?.timestamp
            } else if !current.playing {
                wasPlaying = false
            } else if !wasPlaying {
                return true
            } else if let previousTrack, let track = current.track, previousTrack != ControlIdentity(track) {
                return true
            } else if let previousElapsed, let elapsed = effectiveElapsed(current.track),
                      previousElapsed >= 3, elapsed < previousElapsed - 2 {
                // Pressing play-all can restart the same track from the beginning.
                return true
            } else if let previousTimestamp,
                      let currentTimestamp = current.track?.timestamp,
                      currentTimestamp > previousTimestamp,
                      let rawElapsed = current.track?.elapsedTime,
                      rawElapsed <= 1.5 {
                // Restarting a track emits a fresh MediaRemote timestamp near zero elapsed time.
                return true
            }
            let time = now()
            guard time < deadline else {
                let readyAndActive = isReadyAndActive()
                Self.qqMusicLogger.notice(
                    "qqMusicLoop timeout playPressCount=\(state.playPressCount, privacy: .public) wasPlaying=\(wasPlaying, privacy: .public) readyAndActive=\(readyAndActive, privacy: .public)"
                )
                return false
            }
            if state.shouldScan(at: time), isReadyAndActive() {
                await step(&state)
            }
            try await sleep(.milliseconds(200))
        }
    }

    /// Launching an app does not transfer the system media keys to it. Address the player directly.
    public func playMusic(in app: NSRunningApplication) async throws -> Bool {
        guard let id = app.bundleIdentifier, !app.isTerminated else { return false }
        let pid = app.processIdentifier
        let deadline = ContinuousClock.now + .seconds(4)
        var sent = false
        repeat {
            try Task.checkCancellation()
            guard !app.isTerminated else { return false }
            if (snapshot?.sourcePID == pid && snapshot?.isPlaying == true)
                || AudioPlaybackMonitor.isPlayingAudio(pid: pid) { return true }
            if !sent, app.isFinishedLaunching {
                if MediaSourcePreference.qqMusic.matches(bundleIdentifier: id),
                   let labels = MediaAppSpecialist.qqMusicMenuLabels(for: .play) {
                    sent = await withTaskGroup(of: Bool.self) { group in
                        group.addTask { MediaAppSpecialist.pressQQMusicMenuItem(pid: pid, labels: labels) }
                        return await group.next() ?? false
                    }
                } else {
                    guard specialist.sendScriptedPlaybackCommand(.play, bundleIdentifier: id) else { return false }
                    sent = true
                }
            }
            try await Task.sleep(for: .milliseconds(150))
        } while ContinuousClock.now < deadline
        return false
    }

    /// QQ Music Accessibility waits on the player process, so success on that path means the command was queued.
    @discardableResult
    public func send(_ command: Command) -> Bool {
        guard let current = snapshot, current.supportsControls else { return false }
        if activeProfile?.prefersAccessibilityControls == true,
           let perform = prepareQQMusicPlaybackCommand(command, current.sourcePID, current.sourceBundleIdentifier) {
            let previous = qqMusicPlaybackTask
            let generation = qqMusicPlaybackGeneration
            qqMusicPlaybackTask = Task { [weak self] in
                await previous?.value
                guard let target = self?.snapshot, target.supportsControls,
                      self?.qqMusicPlaybackGeneration == generation,
                      !Self.sourceChanged(target, current) else { return }
                let sent = await withCheckedContinuation { continuation in
                    DispatchQueue.global(qos: .userInitiated).async {
                        continuation.resume(returning: perform())
                    }
                }
                guard let self, self.qqMusicPlaybackGeneration == generation,
                      let latest = self.snapshot, latest.supportsControls,
                      !Self.sourceChanged(latest, target),
                      ControlIdentity(latest) == ControlIdentity(target),
                      sent || self.sendRemoteCommand(command)
                else { return }
                self.applyPlaybackCommand(command, to: target)
            }
            return true
        }
        guard sendRemoteCommand(command)
            || (activeProfile?.supportsPlaybackControls == true
                && !usesAdapter
                && specialist.sendScriptedPlaybackCommand(command, bundleIdentifier: current.sourceBundleIdentifier))
        else { return false }
        applyPlaybackCommand(command, to: current)
        return true
    }

    private func sendRemoteCommand(_ command: Command) -> Bool {
        if usesAdapter, command.rawValue <= Command.previous.rawValue {
            return adapterClient.run(["send", "\(command.rawValue)"])
        }
        return sendCommandFunction?(command.rawValue, nil) == true
    }

    private func applyPlaybackCommand(_ command: Command, to current: NowPlayingSnapshot) {
        if let value = Self.optimisticPlaybackValue(after: command, current: current.isPlaying) {
            playbackRefreshGeneration &+= 1
            playbackStateOverride = TimedControlOverride(
                identity: ControlIdentity(current),
                value: value,
                expiresAt: .now.addingTimeInterval(controlOverrideLifetime)
            )
            schedulePlaybackStateOverrideExpiration()
            remotePlaybackState = value ? .playing : .paused
            if var remote = remoteSnapshot {
                remote.isPlaying = value
                remote.timestamp = .now
                remoteSnapshot = remote
            }
            resolveSnapshot()
        }
    }

    @discardableResult
    public func setPlaybackMode(_ mode: NowPlayingPlaybackMode) -> Bool {
        guard let current = snapshot, current.supportsControls else { return false }
        if usesAdapter {
            let commands = Self.playbackModeAdapterCommands(mode)
            playbackModeCommandGeneration &+= 1
            let generation = playbackModeCommandGeneration
            let enqueued = adapterClient.runSequence(commands) { [weak self] succeeded in
                guard let self,
                      self.playbackModeCommandGeneration == generation,
                      !succeeded
                else { return }
                self.adapterPlaybackMode = nil
                self.adapterPlaybackModeIdentity = nil
                self.playbackModeOverride = nil
                self.resolveSnapshot()
            }
            guard enqueued else { return false }
            adapterPlaybackMode = mode
            adapterPlaybackModeIdentity = ControlIdentity(current)
        } else if let setRepeatModeFunction, let setShuffleModeFunction {
            setRepeatModeFunction(mode.mediaRemoteRepeatMode)
            setShuffleModeFunction(mode.mediaRemoteShuffleMode)
        } else if specialist.setPlaybackMode(
            mode,
            pid: current.sourcePID,
            bundleIdentifier: current.sourceBundleIdentifier
        ) != true {
            return false
        }
        playbackModeOverride = TimedControlOverride(
            identity: ControlIdentity(current),
            value: mode,
            expiresAt: .now.addingTimeInterval(controlOverrideLifetime)
        )
        schedulePlaybackModeOverrideExpiration()
        resolveSnapshot()
        return true
    }

    @discardableResult
    public func setRepeatMode(_ mode: NowPlayingRepeatMode) -> Bool {
        guard let current = snapshot, current.supportsControls, current.repeatMode != nil else { return false }
        if usesAdapter {
            repeatModeCommandGeneration &+= 1
            let generation = repeatModeCommandGeneration
            let enqueued = adapterClient.runSequence([["repeat", "\(mode.rawValue)"]]) { [weak self] succeeded in
                guard let self, self.repeatModeCommandGeneration == generation, !succeeded else { return }
                self.repeatModeOverride = nil
                self.resolveSnapshot()
            }
            guard enqueued else { return false }
        } else if let setRepeatModeFunction {
            setRepeatModeFunction(mode.rawValue)
        } else {
            return false
        }
        repeatModeOverride = TimedControlOverride(
            identity: ControlIdentity(current),
            value: mode,
            expiresAt: .now.addingTimeInterval(controlOverrideLifetime)
        )
        schedulePlaybackModeOverrideExpiration()
        resolveSnapshot()
        return true
    }

    @discardableResult
    public func cycleRepeatMode() -> Bool {
        guard let repeatMode = snapshot?.repeatMode else { return false }
        return setRepeatMode(repeatMode.next)
    }

    @discardableResult
    public func setShuffleMode(_ mode: NowPlayingShuffleMode) -> Bool {
        guard let current = snapshot, current.supportsControls, current.shuffleMode != nil else { return false }
        if usesAdapter {
            shuffleModeCommandGeneration &+= 1
            let generation = shuffleModeCommandGeneration
            let enqueued = adapterClient.runSequence([["shuffle", "\(mode.rawValue)"]]) { [weak self] succeeded in
                guard let self, self.shuffleModeCommandGeneration == generation, !succeeded else { return }
                self.shuffleModeOverride = nil
                self.resolveSnapshot()
            }
            guard enqueued else { return false }
        } else if let setShuffleModeFunction {
            setShuffleModeFunction(mode.rawValue)
        } else {
            return false
        }
        shuffleModeOverride = TimedControlOverride(
            identity: ControlIdentity(current),
            value: mode,
            expiresAt: .now.addingTimeInterval(controlOverrideLifetime)
        )
        schedulePlaybackModeOverrideExpiration()
        resolveSnapshot()
        return true
    }

    @discardableResult
    public func toggleShuffle() -> Bool {
        guard let shuffleMode = snapshot?.shuffleMode else { return false }
        return setShuffleMode(shuffleMode.toggled)
    }

    @discardableResult
    public func setPlaybackRate(_ rate: Double) async -> Bool {
        guard let current = snapshot,
              current.supportsControls,
              BrowserPlaybackRateSupport.supportsPlaybackRateControl(
                  for: current.sourceBundleIdentifier,
                  isVideo: current.isVideo,
                  reportedRate: current.playbackRate
              ),
              let validated = BrowserPlaybackRateSupport.validatedRate(
                  rate,
                  allowedRates: availablePlaybackRates
              )
        else { return false }

        let expectedIdentity = ControlIdentity(current)
        playbackRateCommandGeneration &+= 1
        let generation = playbackRateCommandGeneration
        let applied: Bool
        if usesAdapter {
            let commandSucceeded = await runAdapterSequence([["speed", validated.adapterArgument]])
            guard let latest = snapshot, ControlIdentity(latest) == expectedIdentity else {
                return false
            }
            if playbackRateCommandGeneration != generation {
                return commandSucceeded
            }
            if commandSucceeded {
                let reportedPayload = await fetchAdapterNowPlayingInfo()
                guard let afterFetch = snapshot, ControlIdentity(afterFetch) == expectedIdentity else {
                    return false
                }
                if playbackRateCommandGeneration != generation {
                    return true
                }
                applied = reportedPayload?.playbackRate.flatMap {
                    BrowserPlaybackRateSupport.validatedRate($0, allowedRates: availablePlaybackRates)
                } == validated
            } else {
                applied = false
            }
        } else {
            let options: NSDictionary = [Self.playbackRateOptionKey: validated.rawValue]
            applied = sendCommandFunction?(Self.changePlaybackRateCommandID, options) == true
        }

        guard applied,
              let latest = snapshot,
              ControlIdentity(latest) == expectedIdentity
        else { return false }

        let now = Date.now
        if var remote = remoteSnapshot, ControlIdentity(remote) == expectedIdentity {
            remote.elapsedTime = latest.elapsedTime(at: now) ?? remote.elapsedTime
            remote.timestamp = now
            remote.playbackRate = validated.rawValue
            remoteSnapshot = remote
        }
        playbackRateOverride = TimedControlOverride(
            identity: expectedIdentity,
            value: validated.rawValue,
            expiresAt: now.addingTimeInterval(controlOverrideLifetime)
        )
        schedulePlaybackModeOverrideExpiration()
        resolveSnapshot()
        return true
    }

    private func runAdapterSequence(_ commands: [[String]]) async -> Bool {
        await withCheckedContinuation { continuation in
            let enqueued = adapterClient.runSequence(commands) { succeeded in
                continuation.resume(returning: succeeded)
            }
            if !enqueued {
                continuation.resume(returning: false)
            }
        }
    }

    private func fetchAdapterNowPlayingInfo() async -> MediaRemoteAdapterPayload? {
        await withCheckedContinuation { continuation in
            let enqueued = adapterClient.fetchNowPlayingInfo { payload in
                continuation.resume(returning: payload)
            }
            if !enqueued {
                continuation.resume(returning: nil)
            }
        }
    }

    /// Cycles to the next playback mode in sequence when the player does not report a precise mode.
    @discardableResult
    public func cyclePlaybackMode() -> Bool {
        guard let current = snapshot, current.supportsControls else { return false }
        if let profile = activeProfile,
           profile.prefersAccessibilityControls,
           profile.supportsPlaybackModeCycle {
            guard specialistPlaybackModeCycleTask == nil,
                  specialist.prepareQQMusicPlaybackModeCycle(
                      pid: current.sourcePID,
                      bundleIdentifier: current.sourceBundleIdentifier
                  )
            else { return false }

            let identity = PlaybackModeSourceIdentity(current)
            let pid = current.sourcePID
            let bundleIdentifier = current.sourceBundleIdentifier
            let currentMode = specialistPlaybackModeState
            specialistPlaybackModeCycleTask = Task { @MainActor [weak self] in
                let result = await Task.detached(priority: .userInitiated) {
                    MediaAppSpecialist.qqMusicPlaybackModeCycle(
                        pid: pid,
                        bundleIdentifier: bundleIdentifier,
                        currentMode: currentMode
                    )
                }.value
                guard let self else { return }
                self.specialistPlaybackModeCycleTask = nil
                guard self.isRunning,
                      self.specialistPlaybackModeIdentity == identity,
                      PlaybackModeSourceIdentity(self.snapshot ?? current) == identity
                else { return }
                guard let result else {
                    self.scheduleSpecialistPlaybackModeRefresh(for: current)
                    self.resolveSnapshot()
                    return
                }
                self.specialistPlaybackModeState = result.observedMode
                self.scheduleSpecialistPlaybackModeRefresh(
                    for: current,
                    expectedMode: result.targetMode
                )
                self.resolveSnapshot()
            }
            return true
        }
        guard let mode = current.playbackMode else { return false }
        return setPlaybackMode(Self.nextPlaybackMode(after: mode))
    }

    @discardableResult
    public func toggleFavorite() -> Bool {
        guard let current = snapshot, current.supportsControls,
              let control = current.favoriteControl
        else { return false }

        let command = Self.favoriteCommand(
            isFavorite: current.isFavorite == true,
            control: control
        )
        let sent =
            if let profile = activeProfile,
            profile.prefersAccessibilityControls,
            profile.supportsFavorite,
            specialist.toggleFavorite(
                pid: current.sourcePID,
                bundleIdentifier: current.sourceBundleIdentifier
            ) {
                true
            } else if usesAdapter {
                adapterClient.run(["send", "\(command.rawValue)"])
            } else if let direct = sendCommandFunction?(command.rawValue, nil), direct {
                direct
            } else if let profile = activeProfile, profile.supportsFavorite {
                specialist.toggleFavorite(
                    pid: current.sourcePID,
                    bundleIdentifier: current.sourceBundleIdentifier
                )
            } else {
                false
            }
        guard sent else { return false }
        favoriteOverride = TimedControlOverride(
            identity: ControlIdentity(current),
            value: current.isFavorite != true,
            expiresAt: .now.addingTimeInterval(controlOverrideLifetime)
        )
        if activeProfile?.supportsFavoriteStateRead == true {
            specialistFavoriteIdentity = ControlIdentity(current)
            specialistFavoriteState = current.isFavorite != true
            scheduleSpecialistFavoriteRefresh(
                for: current,
                expectedState: current.isFavorite != true
            )
        }
        scheduleFavoriteOverrideExpiration()
        resolveSnapshot()
        return true
    }

    @discardableResult
    public func seek(to seconds: Double) -> Bool {
        seek(to: seconds, at: .now)
    }

    @discardableResult
    public func seek(by seconds: Double, at date: Date = .now) -> Bool {
        guard let current = snapshot,
              let target = Self.relativeSeekTarget(
                  currentElapsed: current.elapsedTime(at: date),
                  delta: seconds,
                  duration: current.duration
              )
        else { return false }
        return seek(to: target, at: date)
    }

    private func seek(to seconds: Double, at date: Date) -> Bool {
        guard let current = snapshot,
              current.supportsControls,
              let duration = current.duration,
              let elapsedTime = Self.clampedSeekTime(seconds, duration: duration)
        else { return false }

        if usesAdapter {
            guard let microseconds = Self.adapterSeekMicroseconds(elapsedTime),
                  adapterClient.run(["seek", "\(microseconds)"]) else { return false }
        } else {
            guard let setElapsedTimeHandler else { return false }
            setElapsedTimeHandler(elapsedTime)
        }
        if var remote = remoteSnapshot {
            remote.elapsedTime = elapsedTime
            remote.timestamp = date
            remoteSnapshot = remote
        }
        resolveSnapshot()
        return true
    }

    @discardableResult
    public func openSourceApplication() -> Bool {
        guard let current = snapshot else { return false }
        let applications = NSWorkspace.shared.runningApplications
        guard
            let index = Self.sourceApplicationIndex(
                sourcePID: current.sourcePID,
                sourceBundleIdentifier: current.sourceBundleIdentifier,
                candidates: applications.map {
                    (pid: $0.processIdentifier, bundleIdentifier: $0.bundleIdentifier)
                }
            )
        else { return false }
        let application = applications[index]
        application.unhide()
        guard let applicationURL = application.bundleURL else {
            return application.activate(options: [.activateAllWindows])
        }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = true
        NSWorkspace.shared.openApplication(at: applicationURL, configuration: configuration)
        return true
    }

    nonisolated static func parse(
        _ dictionary: NSDictionary?,
        fallbackIsPlaying: Bool = false
    ) -> NowPlayingSnapshot? {
        guard let dictionary else { return nil }
        let title = text(dictionary["kMRMediaRemoteNowPlayingInfoTitle"])
        let album = text(dictionary["kMRMediaRemoteNowPlayingInfoAlbum"])
        let sourceBundleIdentifier =
            text(
                dictionary["kMRMediaRemoteNowPlayingInfoParentApplicationBundleIdentifier"]
            ) ?? text(dictionary["kMRMediaRemoteNowPlayingInfoApplicationBundleIdentifier"])
        let mediaType = text(dictionary["kMRMediaRemoteNowPlayingInfoMediaType"])
        let isVideo = isVideoMedia(
            mediaType: mediaType,
            isVideosApp: boolean(dictionary["kMRMediaRemoteNowPlayingInfoIsVideosApp"])
        )
        let artist =
            text(dictionary["kMRMediaRemoteNowPlayingInfoArtist"])
                ?? (isVideo ? nil : album)
        guard title != nil || artist != nil else { return nil }
        let rate = number(dictionary["kMRMediaRemoteNowPlayingInfoPlaybackRate"])
        let isInWishList = boolean(dictionary["kMRMediaRemoteNowPlayingInfoIsInWishList"])
        let isLiked = boolean(dictionary["kMRMediaRemoteNowPlayingInfoIsLiked"])
        let supportsWishList = boolean(
            dictionary["kMRMediaRemoteNowPlayingInfoSupportsWishlisting"]
        )
        let supportsLike = boolean(dictionary["kMRMediaRemoteNowPlayingInfoSupportsIsLiked"])
        let favoriteControl: NowPlayingFavoriteControl? =
            if isLiked != nil {
                .like
            } else if isInWishList != nil {
                .wishList
            } else if supportsWishList == true {
                .wishList
            } else if supportsLike == true {
                .like
            } else {
                nil
            }
        let isFavorite: Bool? =
            switch favoriteControl {
            case .wishList: isInWishList
            case .like: isLiked
            case nil: nil
            }
        let rawRepeatMode = integer(dictionary["kMRMediaRemoteNowPlayingInfoRepeatMode"])
        let rawShuffleMode = integer(dictionary["kMRMediaRemoteNowPlayingInfoShuffleMode"])
        return NowPlayingSnapshot(
            title: title ?? AppLocalization.text("未知媒体"),
            artist: artist ?? "",
            album: album,
            artworkData: dictionary["kMRMediaRemoteNowPlayingInfoArtworkData"] as? Data,
            duration: number(dictionary["kMRMediaRemoteNowPlayingInfoDuration"]),
            elapsedTime: number(dictionary["kMRMediaRemoteNowPlayingInfoElapsedTime"]),
            timestamp: dictionary["kMRMediaRemoteNowPlayingInfoTimestamp"] as? Date,
            isPlaying: rate.map { $0 > 0 } ?? fallbackIsPlaying,
            isVideo: isVideo,
            sourceBundleIdentifier: sourceBundleIdentifier,
            supportsControls: true,
            lyrics: SyncedLyrics.parse(
                dictionary["kMRMediaRemoteNowPlayingInfoLyrics"] as? String
            ),
            playbackMode: playbackMode(
                repeatMode: rawRepeatMode,
                shuffleMode: rawShuffleMode
            ),
            repeatMode: NowPlayingRepeatMode(mediaRemoteValue: rawRepeatMode),
            shuffleMode: NowPlayingShuffleMode(mediaRemoteValue: rawShuffleMode),
            playbackRate: rate.flatMap { $0.isFinite && $0 > 0 ? $0 : nil },
            isFavorite: isFavorite,
            favoriteControl: favoriteControl
        )
    }

    nonisolated static func parseAdapter(
        _ payload: MediaRemoteAdapterPayload,
        fallbackIsPlaying: Bool? = nil
    ) -> NowPlayingSnapshot? {
        let title = text(payload.title)
        let album = text(payload.album)
        let sourceBundleIdentifier =
            text(payload.parentApplicationBundleIdentifier)
                ?? text(payload.bundleIdentifier)
        let isVideo = isVideoMedia(
            mediaType: payload.mediaType,
            isVideosApp: payload.isVideosApp
        )
        let artist = text(payload.artist) ?? (isVideo ? nil : album)
        guard title != nil || artist != nil else { return nil }
        let favoriteControl: NowPlayingFavoriteControl? =
            if payload.isLiked != nil || payload.supportsIsLiked == true {
                .like
            } else if payload.isInWishList != nil
                || payload.supportsWishlisting == true {
                .wishList
            } else {
                nil
            }
        let isFavorite: Bool? =
            switch favoriteControl {
            case .wishList: payload.isInWishList
            case .like: payload.isLiked
            case nil: nil
            }
        let timestamp = payload.timestamp.flatMap {
            ISO8601DateFormatter().date(from: $0)
        }
        let isPlaying = payload.playing ?? payload.playbackRate.map { $0 > 0 } ?? fallbackIsPlaying ?? false
        return NowPlayingSnapshot(
            title: title ?? AppLocalization.text("未知媒体"),
            artist: artist ?? "",
            album: album,
            artworkData: payload.artworkData.flatMap {
                Data(base64Encoded: $0, options: .ignoreUnknownCharacters)
            },
            duration: payload.duration,
            elapsedTime: payload.elapsedTime,
            timestamp: timestamp,
            isPlaying: isPlaying,
            isVideo: isVideo,
            sourceBundleIdentifier: sourceBundleIdentifier,
            sourcePID: payload.processIdentifier,
            supportsControls: true,
            playbackMode: playbackMode(
                repeatMode: payload.repeatMode,
                shuffleMode: payload.shuffleMode
            ),
            repeatMode: NowPlayingRepeatMode(mediaRemoteValue: payload.repeatMode),
            shuffleMode: NowPlayingShuffleMode(mediaRemoteValue: payload.shuffleMode),
            playbackRate: payload.playbackRate.flatMap { $0.isFinite && $0 > 0 ? $0 : nil },
            isFavorite: isFavorite,
            favoriteControl: favoriteControl
        )
    }

    nonisolated static func mergingMetadata(
        _ update: NowPlayingSnapshot,
        previous: NowPlayingSnapshot?
    ) -> NowPlayingSnapshot {
        guard let previous,
              LyricsService.normalized(update.title) == LyricsService.normalized(previous.title),
              LyricsService.normalized(update.artist) == LyricsService.normalized(previous.artist),
              durationsIdentifySameTrack(update.duration, previous.duration)
        else { return update }

        var merged = update
        guard !sourceChanged(update, previous) else { return merged }
        merged.artworkData = update.artworkData ?? previous.artworkData
        merged.album = update.album ?? previous.album
        merged.sourceIconData = update.sourceIconData ?? previous.sourceIconData
        merged.isVideo = update.isVideo || previous.isVideo
        merged.sourceApplication = update.sourceApplication ?? previous.sourceApplication
        merged.sourceBundleIdentifier =
            update.sourceBundleIdentifier
                ?? previous.sourceBundleIdentifier
        merged.sourcePID = update.sourcePID ?? previous.sourcePID
        return merged
    }

    /// Only trusts the system MediaRemote media-type field; does not infer video identity from the app's identity.
    nonisolated static func isVideoMedia(
        mediaType: String?,
        isVideosApp: Bool? = nil
    ) -> Bool {
        if isVideosApp == true { return true }
        guard let mediaType else { return false }
        let normalized =
            mediaType
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .lowercased()
        guard !normalized.isEmpty else { return false }
        if normalized.contains("video") { return true }
        return false
    }

    nonisolated static func playbackMode(
        repeatMode: Int?,
        shuffleMode: Int?
    ) -> NowPlayingPlaybackMode? {
        if shuffleMode == 3 { return .random }
        if repeatMode == 2 { return .repeatOne }
        if repeatMode != nil || shuffleMode != nil { return .sequential }
        return nil
    }

    nonisolated static func resolvedAdapterPlaybackMode(
        incoming: NowPlayingPlaybackMode?,
        cached: NowPlayingPlaybackMode?,
        cachedIdentityMatches: Bool
    ) -> NowPlayingPlaybackMode? {
        incoming ?? (cachedIdentityMatches ? cached : nil)
    }

    nonisolated static func favoriteCommand(
        isFavorite: Bool,
        control: NowPlayingFavoriteControl
    ) -> Command {
        switch control {
        case .like:
            return .likeTrack
        case .wishList:
            return isFavorite ? .removeTrackFromWishList : .addTrackToWishList
        }
    }

    nonisolated static func favoriteStateConfirmsOverride(
        observed: Bool?,
        expected: Bool?
    ) -> Bool {
        guard let expected else { return true }
        return observed == expected
    }

    nonisolated static func optimisticPlaybackValue(
        after command: Command,
        current: Bool
    ) -> Bool? {
        switch command {
        case .play: true
        case .pause: false
        case .togglePlayPause: !current
        case .next, .previous, .likeTrack, .addTrackToWishList, .removeTrackFromWishList: nil
        }
    }

    nonisolated static func adapterSeekMicroseconds(_ elapsedTime: Double) -> Int64? {
        Int64(exactly: (elapsedTime * 1_000_000).rounded())
    }

    nonisolated static func clampedSeekTime(_ seconds: Double, duration: Double) -> Double? {
        guard seconds.isFinite, duration.isFinite, duration > 0 else { return nil }
        return min(max(seconds, 0), duration)
    }

    nonisolated static func relativeSeekTarget(
        currentElapsed: Double?,
        delta: Double,
        duration: Double?
    ) -> Double? {
        guard let currentElapsed, let duration,
              currentElapsed.isFinite, delta.isFinite, delta != 0
        else { return nil }
        return clampedSeekTime(currentElapsed + delta, duration: duration)
    }

    nonisolated static func nextPlaybackMode(
        after mode: NowPlayingPlaybackMode
    ) -> NowPlayingPlaybackMode {
        switch mode {
        case .sequential: .repeatOne
        case .repeatOne: .random
        case .random: .sequential
        }
    }

    nonisolated static func matchesPreferredSource(
        _ sourceBundleIdentifier: String?,
        preference: MediaSourcePreference
    ) -> Bool {
        preference.matches(bundleIdentifier: sourceBundleIdentifier)
    }

    nonisolated static func sourceApplicationIndex(
        sourcePID: pid_t?,
        sourceBundleIdentifier: String?,
        candidates: [(pid: pid_t, bundleIdentifier: String?)]
    ) -> Int? {
        if let sourcePID,
           let index = candidates.firstIndex(where: { $0.pid == sourcePID }) {
            return index
        }
        guard let sourceBundleIdentifier else { return nil }
        return candidates.firstIndex { $0.bundleIdentifier == sourceBundleIdentifier }
    }

    nonisolated static func preferredSource(
        from sources: [AudioPlaybackSource],
        remotePID: pid_t?,
        remoteBundleIdentifier: String? = nil
    ) -> AudioPlaybackSource? {
        if let remotePID,
           let matched = sources.first(where: { $0.processIdentifiers.contains(remotePID) }),
           sourceIdentityMatches(
               expectedBundleIdentifier: remoteBundleIdentifier,
               expectedPID: remotePID,
               actualBundleIdentifier: matched.bundleIdentifier,
               actualPID: remotePID
           ) {
            return matched
        }
        if let remoteBundleIdentifier,
           let matched = sources.first(where: { $0.bundleIdentifier == remoteBundleIdentifier }) {
            return matched
        }
        return nil
    }

    /// Core Audio is authoritative for the app that is currently emitting sound when it reports one unambiguous source.
    nonisolated static func audioSourceCorrectingRemoteAttribution(
        from sources: [AudioPlaybackSource],
        remotePID: pid_t?,
        remoteBundleIdentifier: String?
    ) -> AudioPlaybackSource? {
        guard sources.count == 1, let source = sources.first else { return nil }

        if let remoteBundleIdentifier, let sourceBundleIdentifier = source.bundleIdentifier {
            return remoteBundleIdentifier == sourceBundleIdentifier ? nil : source
        }
        if let remotePID {
            return source.processIdentifiers.contains(remotePID) ? nil : source
        }
        return nil
    }

    /// When MediaRemote is stuck on a paused session, select the active source from other audible Core Audio sources.
    nonisolated static func preferredAudioFallbackSource(
        from sources: [AudioPlaybackSource],
        remotePID: pid_t?,
        playbackState: RemotePlaybackState,
        remotePIDPending: Bool
    ) -> AudioPlaybackSource? {
        let allowed = sources.filter {
            audioFallbackIsAllowed(
                source: $0,
                remotePID: remotePID,
                playbackState: playbackState,
                remotePIDPending: remotePIDPending
            )
        }
        return allowed.first(where: \.isFrontmost) ?? allowed.first
    }

    nonisolated static func playbackModeAdapterCommands(
        _ mode: NowPlayingPlaybackMode
    ) -> [[String]] {
        switch mode {
        case .sequential: [["shuffle", "1"], ["repeat", "1"]]
        case .repeatOne: [["shuffle", "1"], ["repeat", "2"]]
        case .random: [["repeat", "1"], ["shuffle", "3"]]
        }
    }

    /// When the app has published a MediaRemote state, use it as the source of truth; fall back to Core Audio only when no remote metadata is available.
    nonisolated static func remotePlaybackIsActive(
        snapshot: NowPlayingSnapshot?,
        playbackState: RemotePlaybackState
    ) -> Bool {
        guard let snapshot else { return false }
        return switch playbackState {
        case .playing: true
        case .unavailable: snapshot.isPlaying
        case .pending, .paused: false
        }
    }

    nonisolated static func shouldRefreshPlaybackAfterAudioChange(
        wasAudible: Bool,
        isAudible: Bool,
        snapshot: NowPlayingSnapshot?
    ) -> Bool {
        wasAudible && !isAudible && snapshot?.isPlaying == true
    }

    nonisolated static func audioFallbackIsAllowed(
        source: AudioPlaybackSource,
        remotePID: pid_t?,
        playbackState: RemotePlaybackState,
        remotePIDPending: Bool
    ) -> Bool {
        switch playbackState {
        case .unavailable:
            return true
        case .pending:
            return false
        case .playing:
            return true
        case .paused:
            guard !remotePIDPending, let remotePID else { return false }
            return !source.processIdentifiers.contains(remotePID)
        }
    }

    nonisolated static func shouldRetainSnapshotAfterEmptyRemoteInfo(
        playbackState: RemotePlaybackState,
        previousPID: pid_t?,
        currentPID: pid_t?,
        activeProcessIdentifiers: Set<pid_t> = [],
        previousBundleIdentifier: String? = nil,
        activeBundleIdentifiers: Set<String> = []
    ) -> Bool {
        guard playbackState == .paused else { return false }
        if let previousPID,
           previousPID == currentPID || activeProcessIdentifiers.contains(previousPID) {
            return true
        }
        if let previousBundleIdentifier,
           activeBundleIdentifiers.contains(previousBundleIdentifier) {
            return true
        }
        return false
    }

    private func registerMediaRemoteObservers() {
        let names = [
            "kMRMediaRemoteNowPlayingInfoDidChangeNotification",
            "kMRMediaRemoteNowPlayingApplicationDidChangeNotification",
            "kMRMediaRemoteNowPlayingApplicationIsPlayingDidChangeNotification",
        ]
        observers = names.map { name in
            NotificationCenter.default.addObserver(
                forName: Notification.Name(name),
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor [weak self] in self?.refresh() }
            }
        }
    }

    func registerApplicationIconObserver(from sources: [AudioPlaybackSource]? = nil) {
        observers.append(NotificationCenter.default.addObserver(
            forName: ApplicationIconDataCache.didCacheIconNotification,
            object: iconCache,
            queue: .main
        ) { [weak self] notification in
            let cacheKey = notification.userInfo?["cacheKey"] as? String
            MainActor.assumeIsolated {
                guard let self, let current = self.snapshot, let cacheKey else { return }
                let currentSource = Self.preferredSource(
                    from: sources ?? self.audioMonitor.sources,
                    remotePID: current.sourcePID,
                    remoteBundleIdentifier: current.sourceBundleIdentifier
                )
                let expectedKey = current.sourceBundleIdentifier
                    ?? currentSource?.id
                    ?? current.sourcePID.map { "pid:\($0)" }
                guard cacheKey == expectedKey else { return }
                if sources == nil { self.audioMonitor.refresh() }
                self.resolveSnapshot(from: sources)
            }
        })
    }

    private func refreshRemoteInfo() {
        guard isRunning, !usesAdapter else { return }
        refreshGeneration &+= 1
        let generation = refreshGeneration
        refreshStartingPID = remotePID
        remotePlaybackState = getPlaying == nil ? .unavailable : .pending
        remoteInfoState = getInfo == nil ? .unavailable : .pending
        remotePIDPending = getPID != nil

        if let getInfo {
            let fallbackIsPlaying = remoteSnapshot?.isPlaying ?? false
            let callback: InfoCallback = { [weak self] dictionary in
                let value = Self.parse(
                    dictionary,
                    fallbackIsPlaying: fallbackIsPlaying
                )
                Task { @MainActor [weak self] in
                    guard let self,
                          self.isRunning,
                          self.refreshGeneration == generation
                    else { return }
                    self.remoteInfoState = value == nil ? .empty : .available
                    if let value {
                        self.remoteSnapshot = Self.mergingMetadata(
                            value,
                            previous: self.remoteSnapshot
                        )
                    }
                    self.reconcileEmptyRemoteInfo()
                    self.resolveSnapshot()
                }
            }
            getInfo(.main, callback)
        } else {
            remoteSnapshot = nil
        }

        if let getPlaying {
            let callback: BoolCallback = { [weak self] value in
                Task { @MainActor [weak self] in
                    guard let self,
                          self.isRunning,
                          self.refreshGeneration == generation
                    else { return }
                    self.remotePlaybackState = value ? .playing : .paused
                    self.reconcileEmptyRemoteInfo()
                    self.resolveSnapshot()
                }
            }
            getPlaying(.main, callback)
        }

        if let getPID {
            let callback: PIDCallback = { [weak self] value in
                Task { @MainActor [weak self] in
                    guard let self,
                          self.isRunning,
                          self.refreshGeneration == generation
                    else { return }
                    self.remotePID = value > 0 ? value : nil
                    self.remotePIDPending = false
                    self.reconcileEmptyRemoteInfo()
                    self.resolveSnapshot()
                }
            }
            getPID(.main, callback)
        }
    }

    func consumeAdapterPayload(
        _ payload: MediaRemoteAdapterPayload,
        from sources: [AudioPlaybackSource]? = nil
    ) {
        playbackRefreshGeneration &+= 1
        remotePIDPending = false
        let fallbackIsPlaying = remoteSnapshot?.isPlaying
            ?? (remotePlaybackState == .playing ? true : nil)
        guard let value = Self.parseAdapter(
            payload,
            fallbackIsPlaying: fallbackIsPlaying
        ) else {
            cancelArtworkRefresh()
            remoteInfoState = .empty
            if let isPlaying = payload.playing ?? payload.playbackRate.map({ $0 > 0 }) {
                remotePlaybackState = isPlaying ? .playing : .paused
                remotePID = payload.processIdentifier
            } else {
                remotePlaybackState = .unavailable
                remotePID = nil
            }
            remoteSnapshot = nil
            resolveSnapshot(from: sources)
            return
        }

        consumeAdapterSnapshot(value, from: sources)
    }

    private func consumeAdapterSnapshot(
        _ snapshot: NowPlayingSnapshot,
        from sources: [AudioPlaybackSource]? = nil
    ) {
        if sources == nil { audioMonitor.refresh() }
        var value = snapshot

        let identity = ControlIdentity(value)
        let resolvedPlaybackMode = Self.resolvedAdapterPlaybackMode(
            incoming: value.playbackMode,
            cached: adapterPlaybackMode,
            cachedIdentityMatches: adapterPlaybackModeIdentity == identity
        )
        if let playbackMode = value.playbackMode {
            adapterPlaybackMode = playbackMode
            adapterPlaybackModeIdentity = identity
        } else if let resolvedPlaybackMode {
            value.playbackMode = resolvedPlaybackMode
        } else {
            adapterPlaybackMode = nil
            adapterPlaybackModeIdentity = nil
        }
        remoteInfoState = .available
        remotePlaybackState = value.isPlaying ? .playing : .paused
        remotePID = value.sourcePID
        remoteSnapshot = Self.mergingMetadata(value, previous: remoteSnapshot)
        scheduleArtworkRefreshIfNeeded()
        resolveSnapshot(from: sources)
    }

    private func refreshPlaybackAfterAudioStops() {
        guard usesAdapter else {
            refreshRemoteInfo()
            return
        }

        playbackRefreshGeneration &+= 1
        let generation = playbackRefreshGeneration
        let lifecycleGeneration = self.lifecycleGeneration
        _ = adapterClient.fetchNowPlayingInfo { [weak self] payload in
            guard let self,
                  self.playbackRefreshGeneration == generation,
                  self.lifecycleGeneration == lifecycleGeneration,
                  self.isRunning,
                  self.usesAdapter
            else { return }
            self.consumePlaybackRefresh(payload)
        }
    }

    func consumePlaybackRefresh(
        _ payload: MediaRemoteAdapterPayload?,
        from sources: [AudioPlaybackSource]? = nil
    ) {
        guard !systemAudioIsAudible,
              snapshot?.isPlaying == true,
              let payload
        else { return }
        consumeAdapterPayload(payload, from: sources)
    }

    private func adapterDidTerminate() {
        guard usesAdapter else { return }
        playbackRefreshGeneration &+= 1
        cancelArtworkRefresh()
        cancelBundleMetadataRefresh()
        usesAdapter = false
        remotePlaybackState = getPlaying == nil ? .unavailable : .pending
        remoteInfoState = getInfo == nil ? .unavailable : .pending
        remotePIDPending = getPID != nil
        refreshRemoteInfo()
        resolveSnapshot()
    }

    private func scheduleArtworkRefreshIfNeeded() {
        guard usesAdapter,
              let remoteSnapshot,
              remoteSnapshot.artworkData == nil
        else {
            cancelArtworkRefresh()
            return
        }

        let identity = ArtworkRefreshIdentity(remoteSnapshot)
        guard artworkRefreshIdentity != identity else { return }
        let lifecycleGeneration = self.lifecycleGeneration
        let sleep = artworkRefreshSleep
        let allowsRefreshWithoutStart = fetchArtworkNowPlayingInfo != nil
        cancelArtworkRefresh()
        let refreshGeneration = artworkRefreshGeneration
        artworkRefreshIdentity = identity
        artworkRefreshTask = Task { @MainActor [weak self] in
            for delay in [Duration.milliseconds(250), .milliseconds(700), .seconds(1)] {
                do {
                    try await sleep(delay)
                } catch {
                    return
                }
                guard !Task.isCancelled, let self,
                      self.isRunning || allowsRefreshWithoutStart,
                      self.lifecycleGeneration == lifecycleGeneration,
                      self.artworkRefreshGeneration == refreshGeneration,
                      self.usesAdapter,
                      self.artworkRefreshIdentity == identity,
                      let current = self.remoteSnapshot,
                      current.artworkData == nil,
                      identity.matches(current)
                else { return }
                let payload = await self.performArtworkRefreshFetch()
                guard !Task.isCancelled,
                      self.isRunning || allowsRefreshWithoutStart,
                      self.lifecycleGeneration == lifecycleGeneration,
                      self.artworkRefreshGeneration == refreshGeneration,
                      self.usesAdapter,
                      self.artworkRefreshIdentity == identity
                else { return }
                self.consumeArtworkRefresh(
                    payload,
                    expectedIdentity: identity
                )
            }
            guard let self,
                  self.isRunning || allowsRefreshWithoutStart,
                  self.lifecycleGeneration == lifecycleGeneration,
                  self.artworkRefreshGeneration == refreshGeneration,
                  self.artworkRefreshIdentity == identity
            else { return }
            self.cancelArtworkRefresh()
        }
    }

    private func performArtworkRefreshFetch() async -> MediaRemoteAdapterPayload? {
        let fetcher: FetchArtworkNowPlayingInfo
        if let injected = fetchArtworkNowPlayingInfo {
            fetcher = injected
        } else {
            guard isRunning, usesAdapter else { return nil }
            fetcher = { [weak self] completion in
                guard let self, self.isRunning, self.usesAdapter else { return false }
                return self.adapterClient.fetchNowPlayingInfo(completion: completion)
            }
        }

        final class ContinuationGate: @unchecked Sendable {
            private let lock = NSLock()
            private var continuation: CheckedContinuation<MediaRemoteAdapterPayload?, Never>?
            private var isClosed = false

            func install(_ continuation: CheckedContinuation<MediaRemoteAdapterPayload?, Never>) {
                lock.lock()
                if isClosed {
                    lock.unlock()
                    continuation.resume(returning: nil)
                    return
                }
                self.continuation = continuation
                lock.unlock()
            }

            func resume(returning value: MediaRemoteAdapterPayload?) {
                lock.lock()
                isClosed = true
                let continuation = self.continuation
                self.continuation = nil
                lock.unlock()
                continuation?.resume(returning: value)
            }
        }

        let gate = ContinuationGate()
        return await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                gate.install(continuation)
                if Task.isCancelled {
                    gate.resume(returning: nil)
                    return
                }
                let started = fetcher { payload in
                    gate.resume(returning: payload)
                }
                if !started {
                    gate.resume(returning: nil)
                }
            }
        } onCancel: {
            gate.resume(returning: nil)
        }
    }

    private func cancelArtworkRefresh() {
        artworkRefreshGeneration &+= 1
        artworkRefreshTask?.cancel()
        artworkRefreshTask = nil
        artworkRefreshIdentity = nil
    }

    private func consumeArtworkRefresh(
        _ payload: MediaRemoteAdapterPayload?,
        expectedIdentity: ArtworkRefreshIdentity
    ) {
        guard let payload,
              let previous = remoteSnapshot,
              let update = Self.parseAdapter(payload, fallbackIsPlaying: previous.isPlaying),
              expectedIdentity.matches(update),
              expectedIdentity.matches(previous)
        else { return }
        remoteSnapshot = Self.mergingMetadata(update, previous: previous)
        scheduleArtworkRefreshIfNeeded()
        resolveSnapshot()
    }

    private func reconcileEmptyRemoteInfo() {
        guard remoteInfoState == .empty,
              remotePlaybackState != .pending,
              !remotePIDPending
        else { return }
        let activeProcessIdentifiers = Set(
            audioMonitor.sources.flatMap(\.processIdentifiers)
        )
        let activeBundleIdentifiers = Set(
            audioMonitor.sources.compactMap(\.bundleIdentifier)
        )
        guard
            Self.shouldRetainSnapshotAfterEmptyRemoteInfo(
                playbackState: remotePlaybackState,
                previousPID: refreshStartingPID ?? remoteSnapshot?.sourcePID,
                currentPID: remotePID,
                activeProcessIdentifiers: activeProcessIdentifiers,
                previousBundleIdentifier: remoteSnapshot?.sourceBundleIdentifier,
                activeBundleIdentifiers: activeBundleIdentifiers
            )
        else {
            remoteSnapshot = nil
            return
        }
    }

    func resolveSnapshot(from sources: [AudioPlaybackSource]? = nil) {
        defer { updateSpectrumMonitoring() }
        let sources = sources ?? audioMonitor.sources
        let remoteSource = Self.preferredSource(
            from: sources,
            remotePID: remotePID,
            remoteBundleIdentifier: remoteSnapshot?.sourceBundleIdentifier
        )
        let preferredSources = sources.filter {
            Self.matchesPreferredSource($0.bundleIdentifier, preference: preferredSource)
        }
        if var remote = remoteSnapshot {
            guard remotePlaybackState != .pending else {
                return
            }
            remote.isPlaying = Self.remotePlaybackIsActive(
                snapshot: remote,
                playbackState: remotePlaybackState
            )
            if Self.audioSourceCorrectingRemoteAttribution(
                from: sources,
                remotePID: remotePID,
                remoteBundleIdentifier: remote.sourceBundleIdentifier
            ) != nil {
                remoteSnapshot = nil
                activeProfile = nil
                publishSnapshot(resolvedAudioFallbackSnapshot(from: preferredSources))
                return
            } else {
                remote.sourceApplication = remote.sourceApplication ?? remoteSource?.applicationName
                remote.sourceBundleIdentifier =
                    remote.sourceBundleIdentifier
                        ?? remoteSource?.bundleIdentifier
                remote.sourcePID = remote.sourcePID ?? remotePID ?? remoteSource?.processIdentifiers.first
                remote.sourceIconData =
                    applicationIconData(
                        source: remoteSource,
                        bundleIdentifier: remote.sourceBundleIdentifier,
                        processIdentifier: remote.sourcePID
                    )
                    ?? remote.sourceIconData
            }
            guard Self.matchesPreferredSource(
                remote.sourceBundleIdentifier,
                preference: preferredSource
            ) else {
                activeProfile = nil
                publishSnapshot(resolvedAudioFallbackSnapshot(from: preferredSources))
                return
            }
            applySpecialization(to: &remote)
            applyControlOverrides(to: &remote)
            if !remote.isPlaying,
               systemAudioIsAudible,
               let activeSource = Self.preferredAudioFallbackSource(
                   from: preferredSources,
                   remotePID: remotePID,
                   playbackState: remotePlaybackState,
                   remotePIDPending: remotePIDPending
               ) {
                activeProfile = nil
                publishSnapshot(audioFallbackSnapshot(for: activeSource))
                return
            }
            if var stored = remoteSnapshot {
                stored.sourceApplication = remote.sourceApplication
                stored.sourceBundleIdentifier = remote.sourceBundleIdentifier
                stored.sourcePID = remote.sourcePID
                stored.sourceIconData = remote.sourceIconData
                stored.isVideo = remote.isVideo
                remoteSnapshot = stored
            }
            cancelBundleMetadataRefresh()
            publishSnapshot(remote)
            return
        }

        activeProfile = nil
        publishSnapshot(resolvedAudioFallbackSnapshot(from: preferredSources))
    }

    func publishSnapshot(_ value: NowPlayingSnapshot?) {
        guard var current = value, current.isPlaying else {
            clearLyrics()
            snapshot = nil
            iconCache.cancelPendingRetries()
            return
        }
        current.duration = MediaDuration(current.duration)?.seconds
        current.elapsedTime = MediaDuration.elapsedSeconds(current.elapsedTime)
        applyLyrics(to: &current)
        snapshot = current
    }

    private func resolvedAudioFallbackSnapshot(
        from sources: [AudioPlaybackSource]
    ) -> NowPlayingSnapshot? {
        guard systemAudioIsAudible,
              let source = Self.preferredAudioFallbackSource(
                  from: sources,
                  remotePID: remotePID,
                  playbackState: remotePlaybackState,
                  remotePIDPending: remotePIDPending
              )
        else {
            cancelBundleMetadataRefresh()
            return nil
        }
        return audioFallbackSnapshot(for: source)
    }

    private func applicationIconData(
        source: AudioPlaybackSource?,
        bundleIdentifier: String?,
        processIdentifier: pid_t?
    ) -> Data? {
        guard let cacheKey = bundleIdentifier ?? source?.id ?? processIdentifier.map({ "pid:\($0)" })
        else { return nil }
        return iconCache.data(
            forApplication: cacheKey,
            bundleIdentifier: bundleIdentifier,
            processIdentifier: processIdentifier
        ) ?? source?.iconData
    }

    private func audioFallbackSnapshot(
        for source: AudioPlaybackSource
    ) -> NowPlayingSnapshot {
        scheduleBundleMetadataRefreshIfNeeded(for: source)
        if let bundleIdentifier = source.bundleIdentifier,
           bundleFallbackBundleIdentifier == bundleIdentifier,
           var enriched = bundleFallbackSnapshot {
            enriched.isPlaying = true
            // Fallback sessions are not global Now Playing, so global MediaRemote controls would hit the wrong app.
            enriched.supportsControls = false
            enriched.sourceApplication = enriched.sourceApplication ?? source.applicationName
            enriched.sourceBundleIdentifier = enriched.sourceBundleIdentifier ?? source.bundleIdentifier
            enriched.sourcePID = enriched.sourcePID ?? source.processIdentifiers.first
            enriched.sourceIconData = applicationIconData(
                source: source,
                bundleIdentifier: enriched.sourceBundleIdentifier,
                processIdentifier: enriched.sourcePID
            ) ?? enriched.sourceIconData
            return enriched
        }
        // Core Audio can only confirm that the app is producing audio; do not fabricate a video identity from that alone.
        return NowPlayingSnapshot(
            title: source.applicationName,
            artist: AppLocalization.text("正在播放音频"),
            album: nil,
            artworkData: nil,
            duration: nil,
            elapsedTime: nil,
            isPlaying: true,
            isVideo: false,
            sourceApplication: source.applicationName,
            sourceBundleIdentifier: source.bundleIdentifier,
            sourcePID: source.processIdentifiers.first,
            sourceIconData: applicationIconData(
                source: source,
                bundleIdentifier: source.bundleIdentifier,
                processIdentifier: source.processIdentifiers.first
            ),
            supportsControls: false
        )
    }

    nonisolated static func selectBundleFallbackSnapshot(
        from payloads: [MediaRemoteAdapterPayload],
        for source: AudioPlaybackSource
    ) -> NowPlayingSnapshot? {
        let targetBundleIdentifier = text(source.bundleIdentifier)
        let pidSet = Set(source.processIdentifiers)
        var bestRank: (Int, Int, Int, Date)?
        var bestSnapshot: NowPlayingSnapshot?

        for payload in payloads {
            guard text(payload.title) != nil else { continue }
            if payload.playing == false { continue }
            if payload.playing == nil, let rate = payload.playbackRate, rate <= 0 { continue }
            guard var parsed = parseAdapter(payload, fallbackIsPlaying: true) else { continue }

            let isExplicitlyPlaying = payload.playing == true || (payload.playbackRate ?? 0) > 0
            let matchesPID = payload.processIdentifier.map { pidSet.contains($0) } == true
            let matchesBundle = targetBundleIdentifier.map { target in
                text(payload.bundleIdentifier) == target
                    || text(payload.parentApplicationBundleIdentifier) == target
            } == true
            let rank = (
                isExplicitlyPlaying ? 1 : 0,
                matchesPID ? 1 : 0,
                matchesBundle ? 1 : 0,
                parsed.timestamp ?? .distantPast
            )

            parsed.isPlaying = true
            parsed.supportsControls = false
            parsed.sourceApplication = parsed.sourceApplication ?? source.applicationName
            parsed.sourceBundleIdentifier = parsed.sourceBundleIdentifier ?? source.bundleIdentifier
            parsed.sourcePID = parsed.sourcePID ?? source.processIdentifiers.first

            if let currentBest = bestRank {
                guard rank > currentBest else { continue }
            }
            bestRank = rank
            bestSnapshot = parsed
        }

        return bestSnapshot
    }

    nonisolated static func bundleFallbackSnapshotChanged(
        previous: NowPlayingSnapshot?,
        next: NowPlayingSnapshot?
    ) -> Bool {
        guard let previous, let next else {
            return previous != nil || next != nil
        }
        if previous.title != next.title
            || previous.artist != next.artist
            || previous.album != next.album
            || previous.artworkData != next.artworkData
            || previous.duration != next.duration
            || previous.isVideo != next.isVideo
            || previous.sourceBundleIdentifier != next.sourceBundleIdentifier
            || previous.sourcePID != next.sourcePID {
            return true
        }
        switch (previous.elapsedTime, next.elapsedTime) {
        case (nil, nil):
            return false
        case (nil, _), (_, nil):
            return true
        case let (previousElapsed?, nextElapsed?):
            if let previousTimestamp = previous.timestamp,
               let nextTimestamp = next.timestamp {
                let referenceDate = max(previousTimestamp, nextTimestamp)
                let projectedPrevious = previous.elapsedTime(at: referenceDate) ?? previousElapsed
                let projectedNext = next.elapsedTime(at: referenceDate) ?? nextElapsed
                return abs(projectedNext - projectedPrevious) >= 2
            }
            return abs(nextElapsed - previousElapsed) >= 2
        }
    }

    private func scheduleBundleMetadataRefreshIfNeeded(for source: AudioPlaybackSource) {
        guard let bundleIdentifier = source.bundleIdentifier,
              MediaRemoteAdapterClient.bundleNowPlayingArguments(bundleIdentifier: bundleIdentifier) != nil,
              fetchBundleNowPlayingInfo != nil || (isRunning && usesAdapter)
        else {
            cancelBundleMetadataRefresh()
            return
        }

        if bundleFallbackBundleIdentifier == bundleIdentifier,
           bundleFallbackProcessIdentifiers == source.processIdentifiers,
           bundleFallbackTask != nil {
            bundleFallbackSource = source
            return
        }

        let switchedBundle = bundleFallbackBundleIdentifier != bundleIdentifier
        bundleFallbackGeneration &+= 1
        bundleFallbackTask?.cancel()
        bundleFallbackTask = nil
        if switchedBundle {
            bundleFallbackSnapshot = nil
        }
        bundleFallbackBundleIdentifier = bundleIdentifier
        bundleFallbackProcessIdentifiers = source.processIdentifiers
        bundleFallbackSource = source

        let expectedLifecycleGeneration = lifecycleGeneration
        let expectedFallbackGeneration = bundleFallbackGeneration
        bundleFallbackTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                guard let self,
                      self.lifecycleGeneration == expectedLifecycleGeneration,
                      self.bundleFallbackGeneration == expectedFallbackGeneration,
                      self.bundleFallbackBundleIdentifier == bundleIdentifier
                else { return }
                let payloads = await self.performBundleMetadataFetch(bundleIdentifier: bundleIdentifier)
                guard !Task.isCancelled,
                      self.lifecycleGeneration == expectedLifecycleGeneration,
                      self.bundleFallbackGeneration == expectedFallbackGeneration,
                      self.bundleFallbackBundleIdentifier == bundleIdentifier,
                      let activeSource = self.bundleFallbackSource
                else { return }
                let previous = self.bundleFallbackSnapshot
                let selected = Self.selectBundleFallbackSnapshot(from: payloads, for: activeSource)
                let next = selected.map { Self.mergingMetadata($0, previous: previous) }
                let changed = Self.bundleFallbackSnapshotChanged(previous: previous, next: next)
                self.bundleFallbackSnapshot = next
                if changed {
                    let sourcesOverride: [AudioPlaybackSource]? =
                        self.fetchBundleNowPlayingInfo != nil && self.audioMonitor.sources.isEmpty
                            ? [activeSource]
                            : nil
                    self.resolveSnapshot(from: sourcesOverride)
                }
                let interval = next == nil
                    ? self.bundleMetadataEmptyInterval
                    : self.bundleMetadataRefreshInterval
                do {
                    try await self.bundleMetadataSleep(interval)
                } catch {
                    return
                }
            }
        }
    }

    private func performBundleMetadataFetch(
        bundleIdentifier: String
    ) async -> [MediaRemoteAdapterPayload] {
        let fetcher: FetchBundleNowPlayingInfo
        if let injected = fetchBundleNowPlayingInfo {
            fetcher = injected
        } else {
            guard isRunning, usesAdapter else { return [] }
            fetcher = { [weak self] bundleID, completion in
                guard let self, self.isRunning, self.usesAdapter else { return false }
                return self.adapterClient.fetchNowPlayingInfo(
                    bundleIdentifier: bundleID,
                    completion: completion
                )
            }
        }

        final class ContinuationGate: @unchecked Sendable {
            private let lock = NSLock()
            private var continuation: CheckedContinuation<[MediaRemoteAdapterPayload], Never>?
            private var isClosed = false

            func install(_ continuation: CheckedContinuation<[MediaRemoteAdapterPayload], Never>) {
                lock.lock()
                if isClosed {
                    lock.unlock()
                    continuation.resume(returning: [])
                    return
                }
                self.continuation = continuation
                lock.unlock()
            }

            func resume(returning value: [MediaRemoteAdapterPayload]) {
                lock.lock()
                isClosed = true
                let continuation = self.continuation
                self.continuation = nil
                lock.unlock()
                continuation?.resume(returning: value)
            }
        }

        let gate = ContinuationGate()
        return await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                gate.install(continuation)
                if Task.isCancelled {
                    gate.resume(returning: [])
                    return
                }
                let started = fetcher(bundleIdentifier) { payloads in
                    gate.resume(returning: payloads)
                }
                if !started {
                    gate.resume(returning: [])
                }
            }
        } onCancel: {
            gate.resume(returning: [])
        }
    }

    private func cancelBundleMetadataRefresh() {
        bundleFallbackGeneration &+= 1
        bundleFallbackTask?.cancel()
        bundleFallbackTask = nil
        bundleFallbackBundleIdentifier = nil
        bundleFallbackProcessIdentifiers = []
        bundleFallbackSource = nil
        bundleFallbackSnapshot = nil
    }

    private func applyControlOverrides(to snapshot: inout NowPlayingSnapshot) {
        let identity = ControlIdentity(snapshot)
        let now = Date.now

        if let playbackStateOverride {
            if playbackStateOverride.identity != identity
                || playbackStateOverride.expiresAt <= now
                || snapshot.isPlaying == playbackStateOverride.value {
                self.playbackStateOverride = nil
                playbackStateOverrideExpirationTask?.cancel()
                playbackStateOverrideExpirationTask = nil
            } else {
                snapshot.isPlaying = playbackStateOverride.value
            }
        }
        if let playbackModeOverride {
            if playbackModeOverride.identity != identity
                || playbackModeOverride.expiresAt <= now
                || snapshot.playbackMode == playbackModeOverride.value {
                self.playbackModeOverride = nil
                playbackModeOverrideExpirationTask?.cancel()
                playbackModeOverrideExpirationTask = nil
            } else {
                snapshot.playbackMode = playbackModeOverride.value
            }
        }
        if let repeatModeOverride {
            if repeatModeOverride.identity != identity
                || repeatModeOverride.expiresAt <= now
                || snapshot.repeatMode == repeatModeOverride.value {
                self.repeatModeOverride = nil
            } else {
                snapshot.repeatMode = repeatModeOverride.value
            }
        }
        if let shuffleModeOverride {
            if shuffleModeOverride.identity != identity
                || shuffleModeOverride.expiresAt <= now
                || snapshot.shuffleMode == shuffleModeOverride.value {
                self.shuffleModeOverride = nil
            } else {
                snapshot.shuffleMode = shuffleModeOverride.value
            }
        }
        if let playbackRateOverride {
            if playbackRateOverride.identity != identity
                || playbackRateOverride.expiresAt <= now
                || snapshot.playbackRate == playbackRateOverride.value {
                self.playbackRateOverride = nil
            } else {
                snapshot.playbackRate = playbackRateOverride.value
            }
        }
        if let favoriteOverride {
            if favoriteOverride.identity != identity
                || favoriteOverride.expiresAt <= now
                || snapshot.isFavorite == favoriteOverride.value {
                self.favoriteOverride = nil
                favoriteOverrideExpirationTask?.cancel()
                favoriteOverrideExpirationTask = nil
            } else {
                snapshot.isFavorite = favoriteOverride.value
            }
        }
    }

    /// When MediaRemote does not report favorite/playback-mode capabilities,
    /// fill in the control-capability flags from the app specialisation profile so the UI can display the corresponding buttons.
    private func applySpecialization(to snapshot: inout NowPlayingSnapshot) {
        let profile = specialist.profile(for: snapshot.sourceBundleIdentifier)
        activeProfile = profile
        guard let profile else { return }

        if !profile.supportsFavorite {
            snapshot.favoriteControl = nil
            snapshot.isFavorite = nil
        } else {
            if profile.supportsFavoriteStateRead {
                let identity = ControlIdentity(snapshot)
                let hasActiveFavoriteOverride = favoriteOverride.map {
                    $0.identity == identity && $0.expiresAt > .now
                } == true
                if !hasActiveFavoriteOverride, specialistFavoriteIdentity != identity {
                    specialistFavoriteIdentity = identity
                    specialistFavoriteState = nil
                    scheduleSpecialistFavoriteRefresh(for: snapshot)
                }
                if !hasActiveFavoriteOverride, let specialistFavoriteState {
                    snapshot.favoriteControl = profile.favoriteControl
                    snapshot.isFavorite = specialistFavoriteState
                } else {
                    snapshot.favoriteControl = profile.favoriteControl
                }
            } else {
                snapshot.favoriteControl = profile.favoriteControl
            }
        }
        if profile.supportsPlaybackModeSet, snapshot.playbackMode == nil {
            snapshot.playbackMode = profile.defaultPlaybackMode
            snapshot.supportsPlaybackModeControl = true
        }
        if profile.supportsPlaybackModeCycle {
            let identity = PlaybackModeSourceIdentity(snapshot)
            if specialistPlaybackModeIdentity != identity {
                specialistPlaybackModeIdentity = identity
                specialistPlaybackModeState = nil
                scheduleSpecialistPlaybackModeRefresh(for: snapshot)
            }
            if let specialistPlaybackModeState {
                snapshot.playbackMode = specialistPlaybackModeState
            }
            snapshot.supportsPlaybackModeControl = true
            snapshot.playbackModeIsApproximate = true
        }
    }

    private func scheduleSpecialistPlaybackModeRefresh(
        for snapshot: NowPlayingSnapshot,
        expectedMode: NowPlayingPlaybackMode? = nil
    ) {
        specialistPlaybackModeRefreshTask?.cancel()
        let identity = PlaybackModeSourceIdentity(snapshot)
        let pid = snapshot.sourcePID
        let bundleIdentifier = snapshot.sourceBundleIdentifier
        specialistPlaybackModeRefreshTask = Task { @MainActor [weak self] in
            for delay in [
                Duration.milliseconds(150),
                .milliseconds(350),
                .milliseconds(700),
            ] {
                try? await Task.sleep(for: delay)
                guard !Task.isCancelled else { return }
                let observed = await Task.detached(priority: .userInitiated) {
                    MediaAppSpecialist.qqMusicPlaybackMode(
                        pid: pid,
                        bundleIdentifier: bundleIdentifier
                    )
                }.value
                guard !Task.isCancelled,
                      let self,
                      self.isRunning,
                      self.specialistPlaybackModeIdentity == identity,
                      PlaybackModeSourceIdentity(self.snapshot ?? snapshot) == identity,
                      self.activeProfile?.supportsPlaybackModeCycle == true
                else { return }
                guard let observed else { continue }
                if let expectedMode, observed != expectedMode {
                    self.specialistPlaybackModeState = observed
                    self.resolveSnapshot()
                    continue
                }
                self.specialistPlaybackModeState = observed
                self.resolveSnapshot()
                return
            }
            if !Task.isCancelled {
                self?.resolveSnapshot()
            }
        }
    }

    private func scheduleSpecialistFavoriteRefresh(
        for snapshot: NowPlayingSnapshot,
        expectedState: Bool? = nil
    ) {
        specialistFavoriteRefreshTask?.cancel()
        let identity = ControlIdentity(snapshot)
        let pid = snapshot.sourcePID
        let bundleIdentifier = snapshot.sourceBundleIdentifier
        specialistFavoriteRefreshTask = Task { @MainActor [weak self] in
            for delay in [
                Duration.milliseconds(120),
                .milliseconds(350),
                .milliseconds(700),
                .milliseconds(1_200),
            ] {
                try? await Task.sleep(for: delay)
                guard !Task.isCancelled else { return }
                let observed = await Task.detached(priority: .userInitiated) {
                    MediaAppSpecialist.qqMusicFavoriteState(
                        pid: pid,
                        bundleIdentifier: bundleIdentifier
                    )
                }.value
                guard !Task.isCancelled,
                      let self,
                      self.isRunning,
                      ControlIdentity(self.snapshot ?? snapshot) == identity,
                      self.activeProfile?.supportsFavoriteStateRead == true
                else { return }
                guard let observed else { continue }

                if let expectedState {
                    guard self.favoriteOverride.map({
                        $0.identity == identity && $0.expiresAt > .now && $0.value == expectedState
                    }) == true else { return }
                    guard Self.favoriteStateConfirmsOverride(observed: observed, expected: expectedState) else {
                        continue
                    }

                    self.specialistFavoriteState = observed
                    self.favoriteOverride = nil
                    self.favoriteOverrideExpirationTask?.cancel()
                    self.favoriteOverrideExpirationTask = nil
                    self.resolveSnapshot()
                    return
                }

                self.specialistFavoriteState = observed
                self.resolveSnapshot()
                return
            }
            if expectedState != nil {
                self?.resolveSnapshot()
            }
        }
    }

    private func schedulePlaybackModeOverrideExpiration() {
        playbackModeOverrideExpirationTask?.cancel()
        let lifetime = controlOverrideLifetime
        playbackModeOverrideExpirationTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(lifetime))
            guard !Task.isCancelled else { return }
            self?.resolveSnapshot()
        }
    }

    private func schedulePlaybackStateOverrideExpiration() {
        playbackStateOverrideExpirationTask?.cancel()
        let lifetime = controlOverrideLifetime
        playbackStateOverrideExpirationTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(lifetime))
            guard !Task.isCancelled else { return }
            self?.resolveSnapshot()
        }
    }

    private func scheduleFavoriteOverrideExpiration() {
        favoriteOverrideExpirationTask?.cancel()
        let lifetime = controlOverrideLifetime
        favoriteOverrideExpirationTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(lifetime))
            guard !Task.isCancelled else { return }
            self?.resolveSnapshot()
        }
    }

    private func clearLyrics() {
        lyricsTask?.cancel()
        lyricsTask = nil
        lyricsIdentity = nil
        resolvedLyrics = nil
        resolvedArtist = nil
    }

    func applyLyrics(to snapshot: inout NowPlayingSnapshot) {
        guard
            snapshot.supportsControls,
            let identity = LyricsTrackIdentity(
                title: snapshot.title,
                artist: snapshot.artist,
                duration: snapshot.duration
            )
        else {
            clearLyrics()
            snapshot.lyrics = nil
            return
        }

        if let embedded = snapshot.lyrics {
            lyricsTask?.cancel()
            lyricsTask = nil
            lyricsIdentity = identity
            resolvedLyrics = embedded
            resolvedArtist = nil
            return
        }

        if lyricsIdentity == identity {
            snapshot.lyrics = resolvedLyrics
            if let resolvedArtist, !resolvedArtist.isEmpty {
                snapshot.artist = resolvedArtist
            }
            return
        }

        lyricsTask?.cancel()
        lyricsIdentity = identity
        resolvedLyrics = nil
        resolvedArtist = nil
        let title = snapshot.title
        let artist = snapshot.artist
        let duration = snapshot.duration
        let sourceBundleIdentifier = snapshot.sourceBundleIdentifier
        lyricsTask = Task { [weak self, loadLyrics] in
            let result = await loadLyrics(title, artist, duration, sourceBundleIdentifier)
            guard !Task.isCancelled, let self, self.lyricsIdentity == identity else { return }
            self.resolvedLyrics = result.lyrics
            self.resolvedArtist = result.artistName
            self.lyricsTask = nil
            self.resolveSnapshot()
        }
    }

    nonisolated private static func number(_ value: Any?) -> Double? {
        (value as? NSNumber)?.doubleValue
    }

    nonisolated private static func integer(_ value: Any?) -> Int? {
        (value as? NSNumber)?.intValue
    }

    nonisolated private static func boolean(_ value: Any?) -> Bool? {
        (value as? NSNumber)?.boolValue
    }

    nonisolated private static func text(_ value: Any?) -> String? {
        guard let value = value as? String else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    nonisolated private static func durationsIdentifySameTrack(
        _ lhs: Double?,
        _ rhs: Double?
    ) -> Bool {
        guard let lhs, let rhs, lhs > 0, rhs > 0 else { return true }
        return abs(lhs - rhs) <= 2
    }

    nonisolated private static func sourceChanged(
        _ update: NowPlayingSnapshot,
        _ previous: NowPlayingSnapshot
    ) -> Bool {
        !sourceIdentityMatches(
            expectedBundleIdentifier: previous.sourceBundleIdentifier,
            expectedPID: previous.sourcePID,
            actualBundleIdentifier: update.sourceBundleIdentifier,
            actualPID: update.sourcePID
        )
    }

    nonisolated private static func sourceIdentityMatches(
        expectedBundleIdentifier: String?,
        expectedPID: pid_t?,
        actualBundleIdentifier: String?,
        actualPID: pid_t?
    ) -> Bool {
        let expectedHasIdentity = expectedBundleIdentifier != nil || expectedPID != nil
        let actualHasIdentity = actualBundleIdentifier != nil || actualPID != nil
        guard expectedHasIdentity == actualHasIdentity else { return false }
        guard expectedHasIdentity else { return true }
        if let expectedBundleIdentifier,
           let actualBundleIdentifier,
           expectedBundleIdentifier != actualBundleIdentifier {
            return false
        }
        if let expectedPID, let actualPID, expectedPID != actualPID {
            return false
        }
        return (expectedBundleIdentifier != nil && actualBundleIdentifier != nil)
            || (expectedPID != nil && actualPID != nil)
    }

    private func loadSymbol<T>(_ name: String, from handle: UnsafeMutableRawPointer) -> T? {
        guard let symbol = dlsym(handle, name) else { return nil }
        return unsafeBitCast(symbol, to: T.self)
    }
}
