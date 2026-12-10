import Foundation
import ZislaCore

/// Structured AI session activity detector.
public protocol AIActivityDetecting {
    func activeTasks() throws -> [AIProgressTask]
    func taskUpdates() throws -> [AIProgressTask]
    func taskUpdates(changedFileURLs: Set<URL>?) throws -> [AIProgressTask]
    var activityFileURLs: [URL] { get }
}

extension AIActivityDetecting {
    public func taskUpdates() throws -> [AIProgressTask] {
        try activeTasks()
    }

    public func taskUpdates(changedFileURLs: Set<URL>?) throws -> [AIProgressTask] {
        try taskUpdates()
    }

    public var activityFileURLs: [URL] { [] }
}

/// Extracts completed token usage from local session logs.
public protocol AIUsageDetecting {
    func usageSamples() throws -> [AIUsageSample]
    func usageDidPersist()
    func configureEnabledProviders(_ providers: Set<AIProvider>)
}

extension AIUsageDetecting {
    public func usageDidPersist() {}
    public func configureEnabledProviders(_ providers: Set<AIProvider>) {}
}

extension CodexSessionActivityDetector: AIActivityDetecting {}
