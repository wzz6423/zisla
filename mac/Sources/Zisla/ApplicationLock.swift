import AppKit
import Combine
import Foundation

enum ApplicationLockMethod: String, Codable, CaseIterable, Identifiable {
    case face, touchID, system

    var id: Self { self }
    var title: String {
        switch self {
        case .face: "人脸识别"
        case .touchID: "Touch ID"
        case .system: "系统验证"
        }
    }
}

struct LockedApplication: Codable, Equatable, Identifiable {
    let bundleIdentifier: String
    let url: URL
    let name: String
    var method: ApplicationLockMethod
    var id: String { bundleIdentifier }
}

@MainActor
final class ApplicationLockStore: ObservableObject {
    static let storageKey = "zisla-application-lock-v1"
    @Published private(set) var applications: [LockedApplication]
    @Published private(set) var error: String?
    private(set) var canEdit = true
    private let defaults: UserDefaults
    private let ownBundleIdentifier: String

    init(defaults: UserDefaults = .standard, ownBundleIdentifier: String = Bundle.main.bundleIdentifier ?? "dev.wzz.zisla") {
        self.defaults = defaults
        self.ownBundleIdentifier = ownBundleIdentifier
        if let data = defaults.data(forKey: Self.storageKey) {
            if let decoded = try? JSONDecoder().decode([LockedApplication].self, from: data),
               decoded.allSatisfy({ Self.isAllowed(bundleIdentifier: $0.bundleIdentifier, url: $0.url,
                                                   ownBundleIdentifier: ownBundleIdentifier) }),
               Set(decoded.map(\.id)).count == decoded.count {
                applications = decoded
            } else {
                applications = []
                canEdit = false
                error = "无法读取应用锁设置"
            }
        } else {
            applications = []
        }
    }

    static func isAllowed(bundleIdentifier: String, url: URL, ownBundleIdentifier: String) -> Bool {
        url.isFileURL && url.pathExtension.lowercased() == "app"
            && !bundleIdentifier.isEmpty && bundleIdentifier != ownBundleIdentifier
            && !["com.apple.finder", "com.apple.loginwindow", "com.apple.SecurityAgent", "com.apple.systemuiserver",
                 "dev.wzz.zisla", "dev.wzz.zisla.debug"].contains(bundleIdentifier)
    }

    func add(_ url: URL) {
        guard canEdit else { return }
        let url = url.standardizedFileURL.resolvingSymlinksInPath()
        guard let bundle = Bundle(url: url), let identifier = bundle.bundleIdentifier,
              bundle.object(forInfoDictionaryKey: "CFBundlePackageType") as? String == "APPL",
              bundle.object(forInfoDictionaryKey: "LSUIElement") as? Bool != true,
              bundle.object(forInfoDictionaryKey: "LSBackgroundOnly") as? Bool != true,
              Self.isAllowed(bundleIdentifier: identifier, url: url, ownBundleIdentifier: ownBundleIdentifier) else {
            error = "无法锁定此应用"
            return
        }
        guard !applications.contains(where: { $0.id == identifier }) else { return }
        let name = bundle.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String
            ?? bundle.object(forInfoDictionaryKey: "CFBundleName") as? String
            ?? url.deletingPathExtension().lastPathComponent
        applications.append(LockedApplication(bundleIdentifier: identifier, url: url, name: name, method: .system))
        save()
    }

    func setMethod(_ method: ApplicationLockMethod, for identifier: String) {
        guard canEdit, let index = applications.firstIndex(where: { $0.id == identifier }) else { return }
        applications[index].method = method
        save()
    }

    func remove(_ identifier: String) {
        guard canEdit else { return }
        applications.removeAll { $0.id == identifier }
        save()
    }

    private func save() {
        do {
            defaults.set(try JSONEncoder().encode(applications), forKey: Self.storageKey)
            error = nil
        } catch {
            self.error = "无法保存应用锁设置"
        }
    }
}

@MainActor
protocol ApplicationLockProcess: AnyObject {
    var processIdentifier: pid_t { get }
    var bundleIdentifier: String? { get }
    var bundleURL: URL? { get }
    var isRegular: Bool { get }
    var isTerminated: Bool { get }
    func hide() -> Bool
    func restore(activate: Bool)
}

extension NSRunningApplication: ApplicationLockProcess {
    var isRegular: Bool { activationPolicy == .regular }
    func restore(activate: Bool) {
        unhide()
        if activate { self.activate(options: []) }
    }
}

@MainActor
final class ApplicationLockController {
    let store: ApplicationLockStore
    let authentication: DeviceAuthenticationLock
    var onRequest: ((LockedApplication, @escaping () -> Void) -> Void)?
    var onDismiss: (() -> Void)?
    private var hidden: [pid_t: any ApplicationLockProcess] = [:]
    private var unlocked: Set<pid_t> = []
    private var pending: (id: UUID, application: LockedApplication, process: (any ApplicationLockProcess)?, success: () -> Void)?
    private let center: NotificationCenter
    private var observers: [NSObjectProtocol] = []
    private let frontmost: () -> (any ApplicationLockProcess)?

    init(store: ApplicationLockStore, authentication: DeviceAuthenticationLock,
         center: NotificationCenter = NSWorkspace.shared.notificationCenter,
         frontmost: @escaping () -> (any ApplicationLockProcess)? = { NSWorkspace.shared.frontmostApplication }) {
        self.store = store
        self.authentication = authentication
        self.center = center
        self.frontmost = frontmost
    }

    func start() {
        guard observers.isEmpty else { return }
        for name in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didActivateApplicationNotification,
                     NSWorkspace.didDeactivateApplicationNotification, NSWorkspace.didTerminateApplicationNotification] {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] notification in
                guard let application = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return }
                MainActor.assumeIsolated {
                    if name == NSWorkspace.didDeactivateApplicationNotification {
                        self?.deactivated(application.processIdentifier)
                    } else if name == NSWorkspace.didTerminateApplicationNotification {
                        self?.terminated(application.processIdentifier)
                    } else {
                        self?.activated(application)
                    }
                }
            })
        }
        if let application = frontmost() { activated(application) }
    }

    func activated(_ process: any ApplicationLockProcess) {
        guard process.isRegular, !process.isTerminated, !unlocked.contains(process.processIdentifier),
              let rule = store.applications.first(where: { $0.id == process.bundleIdentifier }),
              process.bundleURL?.standardizedFileURL.resolvingSymlinksInPath() == rule.url else { return }
        if pending?.process?.processIdentifier == process.processIdentifier {
            _ = process.hide()
            onRequest?(rule, { [weak self] in self?.authenticatePending() })
            return
        }
        cancel()
        guard process.hide() else { return }
        hidden[process.processIdentifier] = process
        request(rule, process: process) { [weak self, weak process] in
            guard let self, let process, !process.isTerminated else { return }
            unlocked.insert(process.processIdentifier)
            hidden.removeValue(forKey: process.processIdentifier)
            process.restore(activate: true)
        }
    }

    func change(_ rule: LockedApplication, method: ApplicationLockMethod) {
        guard method != rule.method else { return }
        guard method != .touchID || authentication.isTouchIDAvailable else {
            authentication.reportUnavailableMethod()
            return
        }
        guard method != .face || authentication.hasFaceEnrollment else {
            authentication.reportUnavailableMethod()
            return
        }
        request(rule, process: nil) { [weak self] in
            guard let self else { return }
            guard method != .touchID || authentication.isTouchIDAvailable,
                  method != .face || authentication.hasFaceEnrollment else {
                authentication.reportUnavailableMethod()
                return
            }
            store.setMethod(method, for: rule.id)
            unlocked.removeAll()
        }
    }

    func remove(_ rule: LockedApplication) {
        request(rule, process: nil) { [weak self] in
            guard let self else { return }
            store.remove(rule.id)
            for (pid, process) in hidden where process.bundleIdentifier == rule.id {
                process.restore(activate: false)
                hidden.removeValue(forKey: pid)
            }
        }
    }

    private func request(_ rule: LockedApplication, process: (any ApplicationLockProcess)?, success: @escaping () -> Void) {
        cancel()
        guard store.applications.contains(rule) else { return }
        pending = (UUID(), rule, process, success)
        onRequest?(rule, { [weak self] in self?.authenticatePending() })
    }

    func authenticatePending() {
        guard let pending else { return }
        authentication.authenticateApplication(using: pending.application.method) { [weak self] in
            guard let self, self.pending?.id == pending.id,
                  store.applications.first(where: { $0.id == pending.application.id }) == pending.application else { return }
            self.pending = nil
            onDismiss?()
            pending.success()
        }
    }

    func cancel() {
        pending = nil
        authentication.cancel()
        onDismiss?()
    }

    func terminated(_ pid: pid_t) {
        if pending?.process?.processIdentifier == pid { cancel() }
        hidden.removeValue(forKey: pid)
        unlocked.remove(pid)
    }

    func deactivated(_ pid: pid_t) { unlocked.remove(pid) }

    func relock() {
        cancel()
        unlocked.removeAll()
        guard let process = frontmost(), process.isRegular, !process.isTerminated,
              store.applications.contains(where: { $0.id == process.bundleIdentifier && $0.url == process.bundleURL?.standardizedFileURL.resolvingSymlinksInPath() }),
              process.hide() else { return }
        hidden[process.processIdentifier] = process
    }

    func checkFrontmost() {
        if let process = frontmost() { activated(process) }
    }

    func stop() {
        observers.forEach(center.removeObserver)
        observers.removeAll()
        cancel()
        for process in hidden.values where !process.isTerminated { process.restore(activate: false) }
        hidden.removeAll()
        unlocked.removeAll()
    }
}
