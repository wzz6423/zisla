import Foundation
import SkyfallL10n

// ---------------------------------------------------------------------------
// DownloadFooter — what the download step's footer button does and the line
// beside it. A pure value, so the one rule that matters is testable: the
// footer (always on screen) carries the step's action in every state, and a
// disabled button always says why.
// ---------------------------------------------------------------------------

struct DownloadFooter: Equatable {
    enum Action: Equatable {
        case download, resume, retry, pause, next

        var title: String { title() }

        func title(l10n: L10n = .english) -> String {
            switch self {
            case .download: return l10n.string("action.download", table: .onboarding)
            case .resume: return l10n.string("action.resume", table: .onboarding)
            case .retry: return l10n.string("action.retry", table: .onboarding)
            case .pause: return l10n.string("action.pause", table: .onboarding)
            case .next: return l10n.string("action.continue", table: .onboarding)
            }
        }
    }

    var action: Action
    var enabled: Bool
    var hint: String

    static func make(
        busy: Bool, checking: Bool, verified: Bool, paused: Bool,
        termsAccepted: Bool, failure: String?, remainingBytes: Int64,
        l10n: L10n = .english
    ) -> DownloadFooter {
        // Downloading: the footer shows the progress bar in place of a hint.
        if busy { return DownloadFooter(action: .pause, enabled: true, hint: "") }
        if verified {
            return DownloadFooter(
                action: .next, enabled: termsAccepted,
                hint: l10n.string(termsAccepted ? "download.verified" : "download.acceptToContinue", table: .onboarding)
            )
        }
        let action: Action = failure != nil ? .retry : (paused ? .resume : .download)
        if checking {
            return DownloadFooter(
                action: action, enabled: false, hint: l10n.string("download.checking", table: .onboarding)
            )
        }
        if !termsAccepted {
            return DownloadFooter(
                action: action, enabled: false, hint: l10n.string("download.acceptToDownload", table: .onboarding)
            )
        }
        if let failure {
            return DownloadFooter(action: action, enabled: true, hint: failure)
        }
        return DownloadFooter(
            action: action, enabled: true,
            hint: paused
                ? l10n.string("download.paused", table: .onboarding)
                : l10n.format("download.remaining", table: .onboarding, sizeLabel(remainingBytes, l10n: l10n))
        )
    }

    static func sizeLabel(_ bytes: Int64, l10n: L10n = .english) -> String {
        bytes >= 1_000_000_000
            ? l10n.format("size.gb", table: .onboarding, Double(bytes) / 1_000_000_000)
            : l10n.format("size.mb", table: .onboarding, Double(bytes) / 1_000_000)
    }
}
