#if DEBUG
    import Foundation
    import ZislaCore
    import ZislaKit

    enum MotionPreview: String {
        case updates, onboarding, processing

        static let selected = ProcessInfo.processInfo.environment["ZISLA_DEBUG_MOTION"].flatMap(Self.init(rawValue:))

        @MainActor
        static func revealUpdate(in history: UpdateHistoryStore, language: AppLanguage) {
            let release = UpdateRelease(version: "0.0.0-debug", build: "0", tagName: "v0.0.0-debug")
            let sample = history.releases.first?.notes(for: language).first
                ?? AppLocalization.string("更新日志", language: language)
            history.markAvailable(
                release,
                notes: UpdateReleaseNotes(markdown: "- \(sample)", releaseURL: ZislaKitInfo.repositoryURL)
            )
        }

        @MainActor
        static func simulateDownload(
            in history: UpdateHistoryStore,
            cancel: @escaping () -> Void,
            restart: @escaping () -> Void,
            pause: @MainActor (Duration) async throws -> Void = { try await Task.sleep(for: $0) }
        ) async throws {
            history.beginDownload(cancel: cancel)
            history.setExpectedLength(100)
            do {
                for _ in 0..<100 {
                    try await pause(.milliseconds(50))
                    try Task.checkCancellation()
                    history.receiveDownloaded(bytes: 1)
                }
                history.beginExtracting()
                try await pause(.milliseconds(400))
                try Task.checkCancellation()
                history.markDownloadReady(restart: restart)
            } catch {
                history.resetDownload()
                throw error
            }
        }

        @MainActor
        static func onboardingPermissions() -> OnboardingPermissionCoordinator {
            var granted = Set<OnboardingPermissionID>()
            return OnboardingPermissionCoordinator(dependencies: .init(
                read: { id, reply in reply(granted.contains(id) ? .granted : .notDetermined) },
                request: { id, reply in
                    granted.insert(id)
                    reply(.success(.granted))
                },
                cancel: {},
                openSettings: { _ in false }
            ))
        }
    }
#endif
