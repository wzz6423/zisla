import CoreAudio
import Foundation

final class AudioPlaybackPropertyWorker: @unchecked Sendable {
    private struct Request {
        let session: UInt64
        let objects: Set<AudioObjectID>
        let listener: AudioObjectPropertyListenerBlock
    }

    private let queue = DispatchQueue(label: "dev.wzz.zisla.audio-playback.properties", qos: .utility)
    private let lock = NSLock()
    private let register: AudioPlaybackMonitor.WorkerPropertyRegistration
    private var request: Request?
    private var revision: UInt64 = 0
    private var isScheduled = false
    private var installed: [AudioObjectID: AudioObjectPropertyListenerBlock] = [:]
    private var installedSession: UInt64?

    init(register: @escaping AudioPlaybackMonitor.WorkerPropertyRegistration) {
        self.register = register
    }

    func update(session: UInt64, systemEnabled: Bool, objects: Set<AudioObjectID>, listener: @escaping AudioObjectPropertyListenerBlock) {
        let schedule = lock.withLock {
            request = Request(session: session, objects: systemEnabled ? objects.union([AudioObjectID(kAudioObjectSystemObject)]) : [],
                              listener: listener)
            revision &+= 1
            guard !isScheduled else { return false }
            isScheduled = true
            return true
        }
        if schedule { queue.async { self.drain() } }
    }

    private func drain() {
        guard #available(macOS 14.4, *) else { return }
        while true {
            let (target, version) = lock.withLock { (request!, revision) }
            reconcile(target, version: version)
            let pendingRemoval = installed.contains { object, _ in
                installedSession != target.session || !target.objects.contains(object)
            }
            let unchanged = lock.withLock {
                guard revision == version else { return false }
                if !pendingRemoval { isScheduled = false }
                return true
            }
            if unchanged {
                if pendingRemoval { queue.asyncAfter(deadline: .now() + 1) { self.drain() } }
                return
            }
        }
    }

    @available(macOS 14.4, *)
    private func reconcile(_ target: Request, version: UInt64) {
        for (object, listener) in installed where installedSession != target.session || !target.objects.contains(object) {
            let result = register(object, address(for: object), listener, false)
            if result == noErr || result == kAudioHardwareBadObjectError { installed[object] = nil }
        }
        guard installed.isEmpty || installedSession == target.session else { return }
        installedSession = target.session
        for object in target.objects.subtracting(installed.keys) {
            guard lock.withLock({ revision == version }) else { return }
            if register(object, address(for: object), target.listener, true) == noErr {
                installed[object] = target.listener
            }
        }
    }

    @available(macOS 14.4, *)
    private func address(for object: AudioObjectID) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(
            mSelector: object == AudioObjectID(kAudioObjectSystemObject) ? kAudioHardwarePropertyProcessObjectList : kAudioProcessPropertyIsRunningOutput,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
    }
}
