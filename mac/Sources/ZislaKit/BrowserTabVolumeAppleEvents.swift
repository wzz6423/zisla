import AppKit
import ApplicationServices
import Foundation

enum BrowserTabVolumeBrowser: String, CaseIterable, Sendable {
    case safari = "com.apple.Safari"
    case chrome = "com.google.Chrome"

    var runningApplication: NSRunningApplication? {
        NSRunningApplication.runningApplications(withBundleIdentifier: rawValue).first
    }
}

struct BrowserTabVolumePosition: Hashable, Sendable {
    let window: Int
    let tab: Int
}

struct BrowserTabVolumeLocatedReading: Equatable, Sendable {
    let position: BrowserTabVolumePosition
    let tab: BrowserTabVolumeReading
}

struct BrowserTabVolumeScan: Sendable {
    var readings: [BrowserTabVolumeLocatedReading] = []
    var timedOutPositions: Set<BrowserTabVolumePosition> = []
}

enum BrowserTabVolumeAppleEvents {
    private static let safariQueue = DispatchQueue(label: "dev.wzz.zisla.volume.safari", qos: .userInitiated)
    private static let chromeQueue = DispatchQueue(label: "dev.wzz.zisla.volume.chrome", qos: .userInitiated)

    private enum Failure: Error {
        case event(OSStatus)
        case invalidReply
    }

    static func scan(
        _ browser: BrowserTabVolumeBrowser, pid: pid_t, session: UUID, askPermission: Bool,
        changes: [BrowserTabVolumePosition: BrowserTabVolumeChange], release: Bool
    ) async -> Result<BrowserTabVolumeScan, BrowserTabVolumeConnectionFailure> {
        let queue = browser == .safari ? safariQueue : chromeQueue
        return await withCheckedContinuation { continuation in
            queue.async {
                guard NSRunningApplication(processIdentifier: pid)?.bundleIdentifier == browser.rawValue else {
                    continuation.resume(returning: .failure(.unavailable))
                    return
                }
                continuation.resume(returning: scan(
                    browser, target: NSAppleEventDescriptor(processIdentifier: pid), session: session,
                    askPermission: askPermission, changes: changes, release: release
                ))
            }
        }
    }

    private static func scan(
        _ browser: BrowserTabVolumeBrowser, target: NSAppleEventDescriptor, session: UUID, askPermission: Bool,
        changes: [BrowserTabVolumePosition: BrowserTabVolumeChange], release: Bool
    ) -> Result<BrowserTabVolumeScan, BrowserTabVolumeConnectionFailure> {
        let authorization = AEDeterminePermissionToAutomateTarget(
            target.aeDesc, typeWildCard, typeWildCard, askPermission
        )
        switch authorization {
        case noErr: break
        case OSStatus(errAEEventNotPermitted), OSStatus(errAEEventWouldRequireUserConsent):
            return .failure(.automationDenied)
        default: return .failure(.unavailable)
        }

        do {
            let windows = try objects(of: code("cwin"), in: .null(), target: target)
            let tabClass = browser == .safari ? code("bTab") : code("CrTb")
            var scan = BrowserTabVolumeScan()
            var sawBrowserTab = false
            var executedJavaScript = false
            for (windowIndex, window) in windows.enumerated() {
                for (tabIndex, tab) in try objects(of: tabClass, in: window, target: target).enumerated() {
                    sawBrowserTab = true
                    let position = BrowserTabVolumePosition(window: windowIndex, tab: tabIndex)
                    let change = changes[position]
                    let source = try BrowserTabVolumeJavaScript.source(
                        session: session, id: change?.id, volume: change?.volume, release: release
                    )
                    do {
                        let result = try evaluate(source, in: tab, browser: browser, target: target)
                        executedJavaScript = true
                        if let reading = result {
                            scan.readings.append(.init(position: position, tab: reading))
                        }
                    } catch Failure.event(let status) where status == OSStatus(errAEEventNotPermitted) {
                        return .failure(.automationDenied)
                    } catch Failure.event(let status) where status == OSStatus(errAETimeout) {
                        scan.timedOutPositions.insert(position)
                    } catch {
                        // Browser settings pages and tabs that close during a scan cannot run the probe.
                        continue
                    }
                }
            }
            if sawBrowserTab, !executedJavaScript, scan.timedOutPositions.isEmpty {
                return .failure(.javascriptUnavailable)
            }
            return .success(scan)
        } catch Failure.event(let status) where status == OSStatus(errAEEventNotPermitted) {
            return .failure(.automationDenied)
        } catch {
            return .failure(.unavailable)
        }
    }

    private static func evaluate(
        _ script: String, in tab: NSAppleEventDescriptor, browser: BrowserTabVolumeBrowser, target: NSAppleEventDescriptor
    ) throws -> BrowserTabVolumeReading? {
        let source = NSAppleEventDescriptor(string: script)
        let response = switch browser {
        case .safari:
            try send(code("sfri"), code("dojs"), to: target, direct: source, argument: (code("dcnm"), tab))
        case .chrome:
            try send(code("CrSu"), code("ExJa"), to: target, direct: tab, argument: (code("JvSc"), source))
        }
        guard let json = response.stringValue else { throw Failure.invalidReply }
        return try JSONDecoder().decode(BrowserTabVolumeReading?.self, from: Data(json.utf8))
    }

    static func allObjectsSpecifier(
        of objectClass: OSType, in container: NSAppleEventDescriptor
    ) throws -> NSAppleEventDescriptor {
        let specifier = NSAppleEventDescriptor.record()
        specifier.setDescriptor(NSAppleEventDescriptor(typeCode: objectClass), forKeyword: AEKeyword(keyAEDesiredClass))
        specifier.setDescriptor(container, forKeyword: AEKeyword(keyAEContainer))
        specifier.setDescriptor(
            NSAppleEventDescriptor(enumCode: OSType(formAbsolutePosition)), forKeyword: AEKeyword(keyAEKeyForm)
        )
        let ordinal = NSAppleEventDescriptor(enumCode: OSType(kAEAll))
        guard let all = NSAppleEventDescriptor(descriptorType: typeAbsoluteOrdinal, data: ordinal.data) else {
            throw Failure.invalidReply
        }
        specifier.setDescriptor(all, forKeyword: AEKeyword(keyAEKeyData))
        guard let object = specifier.coerce(toDescriptorType: typeObjectSpecifier) else { throw Failure.invalidReply }
        return object
    }

    private static func objects(
        of objectClass: OSType, in container: NSAppleEventDescriptor, target: NSAppleEventDescriptor
    ) throws -> [NSAppleEventDescriptor] {
        let object = try allObjectsSpecifier(of: objectClass, in: container)
        let list = try send(kAECoreSuite, kAEGetData, to: target, direct: object)
        guard list.descriptorType == typeAEList else { throw Failure.invalidReply }
        return (0..<list.numberOfItems).compactMap { list.atIndex($0 + 1) }
    }

    private static func send(
        _ suite: AEEventClass, _ action: AEEventID, to target: NSAppleEventDescriptor,
        direct: NSAppleEventDescriptor, argument: (AEKeyword, NSAppleEventDescriptor)? = nil
    ) throws -> NSAppleEventDescriptor {
        let event = NSAppleEventDescriptor(
            eventClass: suite, eventID: action, targetDescriptor: target,
            returnID: AEReturnID(kAutoGenerateReturnID), transactionID: AETransactionID(kAnyTransactionID)
        )
        event.setParam(direct, forKeyword: keyDirectObject)
        if let (keyword, value) = argument { event.setParam(value, forKeyword: keyword) }
        let reply: NSAppleEventDescriptor
        do {
            reply = try event.sendEvent(options: [.waitForReply, .neverInteract], timeout: 0.25)
        } catch let error as NSError {
            throw Failure.event(OSStatus(exactly: error.code) ?? OSStatus(errAEEventFailed))
        }
        if let status = reply.paramDescriptor(forKeyword: keyErrorNumber)?.int32Value, status != noErr {
            throw Failure.event(status)
        }
        guard let result = reply.paramDescriptor(forKeyword: keyDirectObject) else { throw Failure.invalidReply }
        return result
    }

    private static func code(_ value: String) -> OSType {
        value.utf8.reduce(0) { $0 << 8 | OSType($1) }
    }
}
