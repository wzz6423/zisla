import Darwin
import Foundation
import Network
import SystemConfiguration

struct ShelfLANAddress: Sendable {
    let host: IPv4Address
    let mask: UInt32

    static func current() -> Self? {
        var interfaces: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&interfaces) == 0, let first = interfaces else { return nil }
        defer { freeifaddrs(first) }
        let state = SCDynamicStoreCopyValue(nil, "State:/Network/Global/IPv4" as CFString) as? [String: Any]
        let primary = state?["PrimaryInterface"] as? String
        var fallback: Self?
        for entry in sequence(first: first, next: { $0.pointee.ifa_next }) {
            let interface = entry.pointee
            let name = String(cString: interface.ifa_name)
            let flags = Int32(interface.ifa_flags)
            let required = IFF_UP | IFF_RUNNING | IFF_BROADCAST
            guard name.hasPrefix("en"), flags & required == required,
                  let address = interface.ifa_addr, address.pointee.sa_family == UInt8(AF_INET),
                  let netmask = interface.ifa_netmask, netmask.pointee.sa_family == UInt8(AF_INET) else { continue }
            var raw = address.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { $0.pointee.sin_addr.s_addr }
            let mask = netmask.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { $0.pointee.sin_addr.s_addr }
            guard mask != 0, let host = IPv4Address(withUnsafeBytes(of: &raw) { Data($0) }),
                  host.rawValue[0] != 0, host.rawValue[0] != 127, host.rawValue[0] < 224 else { continue }
            let candidate = Self(host: host, mask: mask)
            if name == primary { return candidate }
            fallback = fallback ?? candidate
        }
        return fallback
    }

    func contains(_ endpoint: NWEndpoint) -> Bool {
        guard case .hostPort(host: .ipv4(let peer), port: _) = endpoint else { return false }
        return (number(peer) & mask) == (number(host) & mask)
    }

    private func number(_ address: IPv4Address) -> UInt32 {
        address.rawValue.withUnsafeBytes { $0.loadUnaligned(as: UInt32.self) }
    }
}

struct ShelfLANTransferFile: Sendable {
    let handle: FileHandle
    let name: String
    let size: Int

    init(url: URL) throws {
        let descriptor = open(url.path, O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC)
        guard descriptor >= 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        var attributes = stat()
        guard fstat(descriptor, &attributes) == 0, attributes.st_mode & S_IFMT == S_IFREG,
              let size = Int(exactly: attributes.st_size), size >= 0 else {
            close(descriptor)
            throw CocoaError(.fileReadUnsupportedScheme)
        }
        handle = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
        name = url.lastPathComponent.precomposedStringWithCanonicalMapping
        self.size = size
    }
}

enum ShelfLANHTTP {
    static let headerLimit = 16 * 1024
    static let separator = Data([13, 10, 13, 10])

    enum Request: Equatable {
        case preview(headOnly: Bool), download, badRequest, notFound, methodNotAllowed
    }

    static func request(_ data: Data, headerEnd: Range<Data.Index>, route: String, authority: String) -> Request {
        guard headerEnd.upperBound == data.endIndex else { return .badRequest }
        let lines = String(decoding: data[..<headerEnd.lowerBound], as: UTF8.self).components(separatedBy: "\r\n")
        let parts = lines[0].split(separator: " ", omittingEmptySubsequences: false)
        guard parts.count == 3, parts[2] == "HTTP/1.1" else { return .badRequest }
        var host: String?
        var hasContentLength = false
        for line in lines.dropFirst() {
            guard let colon = line.firstIndex(of: ":") else { return .badRequest }
            let name = line[..<colon].lowercased()
            let value = line[line.index(after: colon)...].trimmingCharacters(in: CharacterSet(charactersIn: " \t"))
            guard !name.isEmpty, name.utf8.allSatisfy({
                (97...122).contains($0) || (48...57).contains($0) || "!#$%&'*+-.^`_|~".utf8.contains($0)
            }), value.utf8.allSatisfy({ $0 == 9 || ($0 >= 32 && $0 != 127) }) else { return .badRequest }
            switch name {
            case "host":
                guard host == nil else { return .badRequest }
                host = value
            case "content-length":
                guard !hasContentLength, value == "0" else { return .badRequest }
                hasContentLength = true
            case "transfer-encoding", "expect":
                return .badRequest
            default:
                break
            }
        }
        guard host == authority else { return .badRequest }
        guard parts[1] == route else { return .notFound }
        switch parts[0] {
        case "GET": return .preview(headOnly: false)
        case "HEAD": return .preview(headOnly: true)
        case "POST": return .download
        default: return .methodNotAllowed
        }
    }

    static func disposition(for filename: String) -> String {
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789.-_")
        let fallback = String(filename.unicodeScalars.map { allowed.contains($0) ? Character($0) : "_" })
        let encoded = filename.addingPercentEncoding(withAllowedCharacters: allowed) ?? fallback
        return "attachment; filename=\"\(fallback)\"; filename*=UTF-8''\(encoded)"
    }

    static func preview(filename: String, button: String, locale: String, rightToLeft: Bool) -> Data {
        func escape(_ text: String) -> String {
            text.replacingOccurrences(of: "&", with: "&amp;")
                .replacingOccurrences(of: "<", with: "&lt;")
                .replacingOccurrences(of: ">", with: "&gt;")
        }
        return Data("""
        <!doctype html>
        <html lang="\(locale)" dir="\(rightToLeft ? "rtl" : "ltr")">
        <meta charset="utf-8">
        <meta name="viewport" content="width=device-width, initial-scale=1">
        <title>\(escape(button)) · zisla</title>
        <style>
          body { font: 1rem system-ui, sans-serif; max-width: 34rem; margin: 12vh auto; padding: 0 1rem; }
          p { overflow-wrap: anywhere; }
          button { font: inherit; padding: .65em 1.25em; }
        </style>
        <main>
          <h1>\(escape(button))</h1>
          <p><bdi>\(escape(filename))</bdi></p>
          <form method="post"><button type="submit">\(escape(button))</button></form>
        </main>
        </html>
        """.utf8)
    }
}

// The listener, its connections and the file handle are confined to the same serial queue.
final class ShelfLANTransferServer: @unchecked Sendable {
    enum Event: Equatable, Sendable {
        case ready(URL, expiresAt: Date), expired, failed
    }

    private struct Client {
        let connection: NWConnection
        var downloading = false
    }

    private let queue = DispatchQueue(label: "dev.wzz.zisla.shelf-lan-transfer", qos: .userInitiated)
    private let listener: NWListener
    private let address: ShelfLANAddress
    private let file: ShelfLANTransferFile
    private let page: Data
    private let lifetime: TimeInterval
    private let route = "/" + UUID().uuidString.lowercased()
    private let report: @Sendable (Event) -> Void
    private var authority: String?
    private var deadline: ContinuousClock.Instant?
    private var expiry: Task<Void, Never>?
    private var clients: [ObjectIdentifier: Client] = [:]
    private var stopped = false

    init(address: ShelfLANAddress, file: ShelfLANTransferFile, page: Data, lifetime: TimeInterval,
         report: @escaping @Sendable (Event) -> Void) throws {
        self.address = address
        self.file = file
        self.page = page
        self.lifetime = lifetime
        self.report = report
        let parameters = NWParameters.tcp
        parameters.requiredLocalEndpoint = .hostPort(host: .ipv4(address.host), port: .any)
        listener = try NWListener(using: parameters)
    }

    func start() {
        queue.async { [self] in
            listener.stateUpdateHandler = { [weak self] state in self?.listenerChanged(state) }
            listener.newConnectionHandler = { [weak self] connection in
                guard let self else { connection.cancel(); return }
                accept(connection)
            }
            listener.start(queue: queue)
        }
    }

    func cancel() {
        queue.async { self.finish(nil) }
    }

    private func listenerChanged(_ state: NWListener.State) {
        guard !stopped else { return }
        switch state {
        case .ready:
            guard let port = listener.port else { finish(.failed); return }
            let authority = "\(address.host.debugDescription):\(port.rawValue)"
            if let originalAuthority = self.authority {
                if originalAuthority != authority { finish(.failed) }
                return
            }
            guard let url = URL(string: "http://\(authority)\(route)") else { finish(.failed); return }
            self.authority = authority
            let deadline = ContinuousClock.now.advanced(by: .seconds(lifetime))
            self.deadline = deadline
            let expiresAt = Date().addingTimeInterval(lifetime)
            expiry = Task { [weak self] in
                do { try await Task.sleep(until: deadline, clock: .continuous) }
                catch { return }
                self?.queue.async { [weak self] in self?.finish(.expired) }
            }
            report(.ready(url, expiresAt: expiresAt))
        case .waiting:
            // A published link can still work after the same endpoint returns.
            if authority == nil { finish(.failed) }
        case .failed:
            finish(.failed)
        default:
            break
        }
    }

    private func accept(_ connection: NWConnection) {
        guard !stopped, clients.count < 12, address.contains(connection.endpoint) else {
            connection.cancel()
            return
        }
        let id = ObjectIdentifier(connection)
        clients[id] = Client(connection: connection)
        connection.stateUpdateHandler = { [weak self, weak connection] state in
            guard let self, let connection, isTracked(connection) else { return }
            switch state {
            case .failed, .cancelled, .waiting:
                close(connection)
            default:
                break
            }
        }
        connection.start(queue: queue)
        receive(connection, buffer: Data())
        queue.asyncAfter(deadline: .now() + 10) { [weak self, weak connection] in
            guard let self, let connection, clients[id]?.downloading == false else { return }
            close(connection)
        }
    }

    private func receive(_ connection: NWConnection, buffer: Data) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: ShelfLANHTTP.headerLimit - buffer.count) {
            [weak self, weak connection] data, _, complete, error in
            guard let self, let connection, isTracked(connection) else { return }
            guard error == nil else { close(connection); return }
            var bytes = buffer
            if let data { bytes.append(data) }
            if let end = bytes.range(of: ShelfLANHTTP.separator), let authority {
                handle(ShelfLANHTTP.request(bytes, headerEnd: end, route: route, authority: authority), on: connection)
            } else if bytes.count >= ShelfLANHTTP.headerLimit {
                respond("431 Request Header Fields Too Large", on: connection)
            } else if complete {
                respond("400 Bad Request", on: connection)
            } else {
                receive(connection, buffer: bytes)
            }
        }
    }

    private func handle(_ request: ShelfLANHTTP.Request, on connection: NWConnection) {
        if deadline.map({ ContinuousClock.now >= $0 }) == true {
            finish(.expired)
            return
        }
        switch request {
        case .badRequest: respond("400 Bad Request", on: connection)
        case .notFound: respond("404 Not Found", on: connection)
        case .methodNotAllowed: respond("405 Method Not Allowed", headers: "Allow: GET, HEAD, POST\r\n", on: connection)
        case .preview(let headOnly):
            respond("200 OK", body: page, sendBody: !headOnly,
                    headers: "Content-Type: text/html; charset=utf-8\r\n"
                        + "Content-Security-Policy: default-src 'none'; style-src 'unsafe-inline'; base-uri 'none'; form-action 'self'; frame-ancestors 'none'\r\n",
                    on: connection)
        case .download:
            clients[ObjectIdentifier(connection)]?.downloading = true
            let headers = "Content-Type: application/octet-stream\r\nContent-Disposition: "
                + ShelfLANHTTP.disposition(for: file.name) + "\r\nAccept-Ranges: none\r\n"
            sendDownload(responseHeader("200 OK", length: file.size, headers: headers), offset: 0, on: connection)
        }
    }

    private func sendDownload(_ chunk: Data, offset: Int, on connection: NWConnection) {
        let final = offset == file.size
        // Each TCP chunk must complete its context before the final context can drain.
        connection.send(content: chunk, contentContext: final ? .finalMessage : .defaultMessage,
                        isComplete: true, completion: .contentProcessed { [weak self, weak connection] error in
                            guard let self, let connection, isTracked(connection) else { return }
                            guard error == nil, !final else { close(connection); return }
                            if deadline.map({ ContinuousClock.now >= $0 }) == true { finish(.expired); return }
                            // Keep each download's position independent without reopening the selected inode.
                            var data = Data(count: min(file.size - offset, 256 * 1024))
                            let count = data.withUnsafeMutableBytes { buffer in
                                pread(file.handle.fileDescriptor, buffer.baseAddress, buffer.count, off_t(offset))
                            }
                            guard count > 0 else {
                                finish(.failed)
                                return
                            }
                            data.count = count
                            sendDownload(data, offset: offset + count, on: connection)
                        })
    }

    private func respond(_ status: String, body: Data = Data(), sendBody: Bool = true, headers: String = "",
                         on connection: NWConnection) {
        var data = responseHeader(status, length: body.count, headers: headers)
        if sendBody { data.append(body) }
        connection.send(content: data, contentContext: .finalMessage, isComplete: true,
                        completion: .contentProcessed { [weak self, weak connection] _ in
                            if let connection { self?.close(connection) }
                        })
    }

    private func responseHeader(_ status: String, length: Int, headers: String) -> Data {
        Data(("HTTP/1.1 \(status)\r\nContent-Length: \(length)\r\nConnection: close\r\n"
                + "Cache-Control: no-store\r\nReferrer-Policy: no-referrer\r\nX-Content-Type-Options: nosniff\r\n"
                + headers + "\r\n").utf8)
    }

    private func isTracked(_ connection: NWConnection) -> Bool {
        clients[ObjectIdentifier(connection)] != nil
    }

    private func close(_ connection: NWConnection) {
        clients.removeValue(forKey: ObjectIdentifier(connection))
        connection.cancel()
    }

    private func finish(_ event: Event?) {
        guard !stopped else { return }
        stopped = true
        listener.cancel()
        expiry?.cancel()
        expiry = nil
        clients.values.forEach { $0.connection.cancel() }
        clients.removeAll()
        try? file.handle.close()
        if let event { report(event) }
    }
}
