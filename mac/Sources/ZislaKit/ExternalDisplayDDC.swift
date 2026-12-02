// DDC framing and macOS transports adapted from MonitorControl (MIT).
// Upstream revision 7cfe64500d19cbbcbf82121a91c826f658a403bd. See Resources/ThirdPartyLicenses/MonitorControl-LICENSE.txt.
import CoreGraphics
import Foundation
import IOKit
#if arch(x86_64)
    import IOKit.i2c
#endif

public enum ExternalDisplayControl: UInt8, Hashable, Sendable {
    case brightness = 0x10
    case volume = 0x62
}

public struct ExternalDisplayLevels: Identifiable, Equatable, Sendable {
    public let displayID: CGDirectDisplayID
    public let transportID: UInt64
    public var levels: [ExternalDisplayControl: Double]

    public var id: UInt64 { transportID }
}

// I²C waits are serialized away from the AppKit run loop and system key tap.
public actor ExternalDisplayDDC {
    public init() {}

    public func probe(displayIDs: [CGDirectDisplayID], controls: [ExternalDisplayControl]) -> [ExternalDisplayLevels] {
        let endpoints = Self.endpoints(for: displayIDs)
        return displayIDs.compactMap { displayID in
            guard !Task.isCancelled else { return nil }
            for endpoint in endpoints where endpoint.displayID == displayID {
                var levels = [ExternalDisplayControl: Double]()
                for control in controls where !Task.isCancelled {
                    levels[control] = Self.read(control, exchange: endpoint.exchange)?.normalized
                }
                if !levels.isEmpty {
                    return ExternalDisplayLevels(displayID: displayID, transportID: endpoint.id, levels: levels)
                }
            }
            return nil
        }
    }

    public func set(_ level: Double, control: ExternalDisplayControl, for display: ExternalDisplayLevels) -> Double? {
        guard display.levels[control] != nil, !Task.isCancelled, CGDisplayIsActive(display.displayID) != 0,
              let endpoint = Self.endpoints(for: [display.displayID]).first(where: { $0.id == display.transportID })
        else { return nil }
        return Self.write(level, control: control, exchange: endpoint.exchange)
    }

    static func write(
        _ level: Double, control: ExternalDisplayControl, exchange: ([UInt8], Bool) -> [UInt8]?
    ) -> Double? {
        guard level.isFinite, (0...1).contains(level),
              let before = read(control, exchange: exchange), !Task.isCancelled else { return nil }
        let target = UInt16((level * Double(before.maximum)).rounded())
        if before.current == target { return before.normalized }
        let payload = [UInt8(0x03), control.rawValue, UInt8(target >> 8), UInt8(truncatingIfNeeded: target)]
        guard exchange(payload, false) != nil,
              let after = read(control, exchange: exchange), after.maximum == before.maximum,
              abs(Int(after.current) - Int(target)) <= 1 else { return nil }
        return after.normalized
    }

    private struct Endpoint {
        let displayID: CGDirectDisplayID
        let id: UInt64
        let exchange: (_ payload: [UInt8], _ expectsReply: Bool) -> [UInt8]?
    }

    struct Reading: Equatable {
        let current: UInt16
        let maximum: UInt16
        var normalized: Double { Double(current) / Double(maximum) }
    }

    private static func read(
        _ control: ExternalDisplayControl, exchange: ([UInt8], Bool) -> [UInt8]?
    ) -> Reading? {
        let payload = [UInt8(0x01), control.rawValue]
        guard let reply = exchange(payload, true) else { return nil }
        return reading(reply, control: control)
    }

    static func reading(_ reply: [UInt8], control: ExternalDisplayControl) -> Reading? {
        guard reply.count == 11, reply[0] == 0x6E, reply[1] == 0x88, reply[2] == 0x02,
              reply[3] == 0, reply[4] == control.rawValue,
              reply.reduce(UInt8(0x50), ^) == 0 else { return nil }
        let maximum = (UInt16(reply[6]) << 8) | UInt16(reply[7])
        let current = (UInt16(reply[8]) << 8) | UInt16(reply[9])
        guard maximum > 0, current <= maximum else { return nil }
        return Reading(current: current, maximum: maximum)
    }

    static func request(_ payload: [UInt8], includesSourceAddress: Bool) -> [UInt8] {
        let source = UInt8(0x51)
        let bytes = [UInt8(0x80 | payload.count)] + payload
        // IOAVService supplies the source byte. Its Get VCP path requires the checksum without it.
        let startingChecksum: UInt8 = includesSourceAddress || payload.count == 4 ? 0x6E ^ source : 0x6E
        let wireBytes = bytes + [bytes.reduce(startingChecksum, ^)]
        return includesSourceAddress ? [source] + wireBytes : wireBytes
    }

    struct Identity: Equatable {
        let vendor: UInt32
        let model: UInt32
        let serial: UInt32
        let location: String?

        init(displayID: CGDirectDisplayID, location: String?) {
            vendor = CGDisplayVendorNumber(displayID)
            model = CGDisplayModelNumber(displayID)
            serial = CGDisplaySerialNumber(displayID)
            self.location = location
        }

        init(vendor: UInt32, model: UInt32, serial: UInt32, location: String? = nil) {
            self.vendor = vendor
            self.model = model
            self.serial = serial
            self.location = location
        }

        func matches(_ other: Identity) -> Bool {
            if let location, !location.isEmpty, location == other.location { return true }
            return vendor != 0 && model != 0 && vendor == other.vendor && model == other.model && serial == other.serial
        }
    }

    // Both transports require a unique hardware identity before issuing DDC requests.
    static func uniqueMatches(displays: [CGDirectDisplayID: Identity], hardware: [UInt64: Identity]) -> [CGDirectDisplayID: UInt64] {
        var matches = [CGDirectDisplayID: UInt64]()
        for (displayID, display) in displays {
            let candidates = hardware.filter { display.matches($0.value) }
            let locationMatches = candidates.filter { display.location != nil && display.location == $0.value.location }
            let best = locationMatches.isEmpty ? candidates : locationMatches
            guard best.count == 1, let id = best.first?.key else { continue }
            matches[displayID] = id
        }
        let matchCounts = Dictionary(grouping: matches.values, by: { $0 }).mapValues(\.count)
        return matches.filter { matchCounts[$0.value] == 1 }
    }

    private static func endpoints(for displayIDs: [CGDirectDisplayID]) -> [Endpoint] {
        // Include all attached displays in the identity check even when writing to a single one.
        let externalIDs = onlineExternalDisplayIDs()
        guard externalIDs.contains(where: displayIDs.contains) else { return [] }
        #if arch(arm64)
            return appleSiliconEndpoints(for: externalIDs).filter { displayIDs.contains($0.displayID) }
        #elseif arch(x86_64)
            return intelEndpoints(for: externalIDs).filter { displayIDs.contains($0.displayID) }
        #else
            return []
        #endif
    }

    private static func onlineExternalDisplayIDs() -> [CGDirectDisplayID] {
        var count: UInt32 = 0
        guard CGGetOnlineDisplayList(0, nil, &count) == .success, count > 0 else { return [] }
        var displays = [CGDirectDisplayID](repeating: 0, count: Int(count))
        guard CGGetOnlineDisplayList(count, &displays, &count) == .success else { return [] }
        return displays.prefix(Int(count)).filter { CGDisplayIsBuiltin($0) == 0 && CGDisplayIsActive($0) != 0 }
    }

    private final class RegistryObject {
        let handle: io_object_t
        init(_ handle: io_object_t) { self.handle = handle }
        deinit { IOObjectRelease(handle) }

        var id: UInt64? {
            var id = UInt64()
            guard IORegistryEntryGetRegistryEntryID(handle, &id) == KERN_SUCCESS else { return nil }
            return id
        }

        func property<T>(_ name: String) -> T? {
            IORegistryEntryCreateCFProperty(handle, name as CFString, kCFAllocatorDefault, 0)?
                .takeRetainedValue() as? T
        }
    }

    #if arch(arm64)
        private typealias CreateAVService = @convention(c) (CFAllocator?, io_service_t) -> Unmanaged<CFTypeRef>?
        private typealias AVTransfer = @convention(c) (CFTypeRef, UInt32, UInt32, UnsafeMutableRawPointer, UInt32) -> IOReturn
        private typealias CoreDisplayInfo = @convention(c) (CGDirectDisplayID) -> Unmanaged<CFDictionary>?

        private static let ioKitHandle = dlopen("/System/Library/Frameworks/IOKit.framework/IOKit", RTLD_LAZY | RTLD_LOCAL)
            .map { UInt(bitPattern: $0) }

        private static func appleSiliconEndpoints(for displayIDs: [CGDirectDisplayID]) -> [Endpoint] {
            guard let ioKitHandle, let ioKit = UnsafeMutableRawPointer(bitPattern: ioKitHandle) else { return [] }
            guard let createSymbol = dlsym(ioKit, "IOAVServiceCreateWithService"),
                  let writeSymbol = dlsym(ioKit, "IOAVServiceWriteI2C"),
                  let readSymbol = dlsym(ioKit, "IOAVServiceReadI2C") else { return [] }
            let create = unsafeBitCast(createSymbol, to: CreateAVService.self)
            let write = unsafeBitCast(writeSymbol, to: AVTransfer.self)
            let read = unsafeBitCast(readSymbol, to: AVTransfer.self)
            let coreDisplay = dlopen("/System/Library/Frameworks/CoreDisplay.framework/CoreDisplay", RTLD_LAZY | RTLD_LOCAL)
            defer { if let coreDisplay { dlclose(coreDisplay) } }
            let displayInfo = coreDisplay.flatMap { dlsym($0, "CoreDisplay_DisplayCreateInfoDictionary") }
                .map { unsafeBitCast($0, to: CoreDisplayInfo.self) }
            let displays = Dictionary(uniqueKeysWithValues: displayIDs.map { displayID in
                let info = displayInfo?(displayID)?.takeRetainedValue() as? [String: Any]
                return (displayID, Identity(displayID: displayID, location: info?["IODisplayLocation"] as? String))
            })

            var iterator: io_iterator_t = 0
            guard IORegistryCreateIterator(kIOMainPortDefault, kIOServicePlane, IOOptionBits(kIORegistryIterateRecursively),
                                           &iterator) == KERN_SUCCESS else { return [] }
            defer { IOObjectRelease(iterator) }
            var hardware = [UInt64: (identity: Identity, service: RegistryObject)]()
            var framebuffer: Identity?
            while case let handle = IOIteratorNext(iterator), handle != IO_OBJECT_NULL {
                let entry = RegistryObject(handle)
                var name = [CChar](repeating: 0, count: MemoryLayout<io_name_t>.size)
                guard IORegistryEntryGetName(handle, &name) == KERN_SUCCESS else { continue }
                switch String(decoding: name.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self) {
                case "AppleCLCD2", "IOMobileFramebufferShim":
                    framebuffer = framebufferIdentity(entry)
                case "DCPAVServiceProxy":
                    guard (entry.property("Location") as String?) == "External", let framebuffer,
                          let id = entry.id else { continue }
                    hardware[id] = (framebuffer, entry)
                default: break
                }
            }
            return uniqueMatches(displays: displays, hardware: hardware.mapValues(\.identity)).compactMap { displayID, id in
                guard let handle = hardware[id]?.service.handle,
                      let service = create(kCFAllocatorDefault, handle)?.takeRetainedValue() else { return nil }
                return Endpoint(displayID: displayID, id: id) { payload, expectsReply in
                    var bytes = request(payload, includesSourceAddress: false)
                    for _ in 0..<2 {
                        usleep(10_000)
                        let sent = bytes.withUnsafeMutableBytes { buffer in
                            write(service, 0x37, 0x51, buffer.baseAddress!, UInt32(buffer.count))
                        }
                        guard sent == KERN_SUCCESS else { continue }
                        guard expectsReply else { return [] }
                        usleep(50_000)
                        var reply = [UInt8](repeating: 0, count: 11)
                        let received = reply.withUnsafeMutableBytes { buffer in
                            read(service, 0x37, 0, buffer.baseAddress!, UInt32(buffer.count))
                        }
                        if received == KERN_SUCCESS, reply.reduce(UInt8(0x50), ^) == 0 { return reply }
                    }
                    return nil
                }
            }
        }

        private static func framebufferIdentity(_ service: RegistryObject) -> Identity? {
            let edid: String = service.property("EDID UUID") ?? ""
            let product: [String: Any] = (service.property("DisplayAttributes") as [String: Any]?)?["ProductAttributes"]
                as? [String: Any] ?? [:]
            let prefix = Array(edid.prefix(8))
            let vendor = prefix.count == 8 ? UInt32(String(prefix.prefix(4)), radix: 16) ?? 0 : 0
            let model = prefix.count == 8 ? (UInt16(String(prefix.suffix(4)), radix: 16) ?? 0).byteSwapped : 0
            var path = [CChar](repeating: 0, count: MemoryLayout<io_string_t>.size)
            let location = IORegistryEntryGetPath(service.handle, kIOServicePlane, &path) == KERN_SUCCESS
                ? String(decoding: path.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self) : nil
            guard location != nil || (vendor != 0 && model != 0) else { return nil }
            return Identity(vendor: vendor, model: UInt32(model), serial: (product["SerialNumber"] as? NSNumber)?.uint32Value ?? 0,
                            location: location)
        }
    #endif

    #if arch(x86_64)
        private static func intelEndpoints(for displayIDs: [CGDirectDisplayID]) -> [Endpoint] {
            var iterator: io_iterator_t = 0
            guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOFramebuffer"), &iterator) == KERN_SUCCESS
            else { return [] }
            defer { IOObjectRelease(iterator) }
            let displays = Dictionary(uniqueKeysWithValues: displayIDs.map { ($0, Identity(displayID: $0, location: nil)) })
            var framebuffers = [UInt64: (identity: Identity, service: RegistryObject)]()
            while case let handle = IOIteratorNext(iterator), handle != IO_OBJECT_NULL {
                let entry = RegistryObject(handle)
                guard let id = entry.id,
                      let info = IODisplayCreateInfoDictionary(handle, IOOptionBits(kIODisplayOnlyPreferredName))
                          .takeRetainedValue() as? [String: Any],
                      let vendor = info[kDisplayVendorID] as? NSNumber, let model = info[kDisplayProductID] as? NSNumber else { continue }
                let identity = Identity(vendor: vendor.uint32Value, model: model.uint32Value,
                                        serial: (info[kDisplaySerialNumber] as? NSNumber)?.uint32Value ?? 0)
                framebuffers[id] = (identity, entry)
            }
            return uniqueMatches(displays: displays, hardware: framebuffers.mapValues(\.identity)).flatMap { displayID, id in
                guard let framebuffer = framebuffers[id]?.service.handle else { return [Endpoint]() }
                var count: IOItemCount = 0
                guard IOFBGetI2CInterfaceCount(framebuffer, &count) == KERN_SUCCESS else { return [] }
                return (0..<count).compactMap { bus in
                    var handle = io_service_t()
                    guard IOFBCopyI2CInterfaceForBus(framebuffer, bus, &handle) == KERN_SUCCESS else { return nil }
                    let interface = RegistryObject(handle)
                    guard let id = interface.id, let types: NSNumber = interface.property(kIOI2CTransactionTypesKey)
                    else { return nil }
                    let replyTypes = [kIOI2CDDCciReplyTransactionType, kIOI2CSimpleTransactionType]
                    guard let replyType = replyTypes.first(where: { types.uint64Value & (UInt64(1) << $0) != 0 })
                    else { return nil }
                    return Endpoint(displayID: displayID, id: id) { payload, expectsReply in
                        intelExchange(payload, expectsReply: expectsReply, interface: interface, replyType: IOOptionBits(replyType))
                    }
                }
            }
        }

        private static func intelExchange(
            _ payload: [UInt8], expectsReply: Bool, interface: RegistryObject, replyType: IOOptionBits
        ) -> [UInt8]? {
            var connection: IOI2CConnectRef?
            guard IOI2CInterfaceOpen(interface.handle, 0, &connection) == KERN_SUCCESS else { return nil }
            defer { IOI2CInterfaceClose(connection, 0) }
            var request = IOI2CRequest()
            request.sendAddress = 0x6E
            request.sendTransactionType = IOOptionBits(kIOI2CSimpleTransactionType)
            request.replyAddress = 0x6F
            request.replySubAddress = 0x51
            request.replyTransactionType = expectsReply ? replyType : IOOptionBits(kIOI2CNoTransactionType)
            request.minReplyDelay = 50_000_000
            let packet = Self.request(payload, includesSourceAddress: true)
            var reply = [UInt8](repeating: 0, count: expectsReply ? 11 : 0)
            usleep(10_000)
            let result = packet.withUnsafeBytes { send in
                reply.withUnsafeMutableBytes { receive in
                    request.sendBuffer = vm_address_t(bitPattern: send.baseAddress)
                    request.sendBytes = UInt32(send.count)
                    request.replyBuffer = vm_address_t(bitPattern: receive.baseAddress)
                    request.replyBytes = UInt32(receive.count)
                    return IOI2CSendRequest(connection, 0, &request)
                }
            }
            guard result == KERN_SUCCESS, request.result == KERN_SUCCESS else { return nil }
            return reply
        }
    #endif
}
