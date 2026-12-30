import Darwin
import Foundation

public enum LiveActivitySocketClientResult: Equatable, Sendable {
    case response(LiveActivityResponse)
    case unavailable
    case failed(String)
}

/// Sends one bounded JSON request over the local Live Activity Unix domain socket.
public enum LiveActivitySocketClient {
    private static let maximumResponseBytes = 512 * 1024

    public static func send(
        _ request: LiveActivityRequest,
        socketURL: URL,
        timeoutSeconds: Int = 2
    ) -> LiveActivitySocketClientResult {
        do {
            try request.validate()
        } catch {
            return .failed("\(error)")
        }
        let encoded: Data
        do {
            var bytes = try JSONEncoder().encode(request)
            guard bytes.count <= LiveActivityPayload.maximumPayloadBytes else {
                return .failed(LiveActivityValidationError.payloadTooLarge.description)
            }
            bytes.append(0x0A)
            encoded = bytes
        } catch {
            return .failed("failed to encode request")
        }

        var info = stat()
        guard lstat(socketURL.path, &info) == 0 else {
            return errno == ENOENT ? .unavailable : .failed("cannot inspect socket (errno \(errno))")
        }
        guard (info.st_mode & S_IFMT) == S_IFSOCK else {
            return .failed("socket path is not a Unix domain socket")
        }
        guard info.st_uid == getuid() else {
            return .failed("socket is not owned by the current user")
        }
        guard var address = LiveActivityPaths.makeUnixAddress(path: socketURL.path) else {
            return .failed("socket path is too long")
        }

        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { return .failed("socket creation failed (errno \(errno))") }
        defer { close(fd) }

        var noSigPipe: Int32 = 1
        _ = setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &noSigPipe, socklen_t(MemoryLayout<Int32>.size))
        var timeout = timeval(tv_sec: max(1, timeoutSeconds), tv_usec: 0)
        _ = setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))
        _ = setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))

        let connectResult = withUnsafePointer(to: &address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                connect(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
        guard connectResult == 0 else {
            if errno == ECONNREFUSED || errno == ENOENT {
                return .unavailable
            }
            return .failed("socket connect failed (errno \(errno))")
        }

        guard writeAll(encoded, to: fd) else {
            return .failed("socket write failed")
        }
        _ = shutdown(fd, SHUT_WR)

        guard let responseData = readAll(from: fd, limit: maximumResponseBytes) else {
            return .failed("socket response invalid or exceeds limit")
        }
        do {
            let response = try LiveActivityResponse.makeDecoder().decode(LiveActivityResponse.self, from: responseData)
            return .response(response)
        } catch {
            return .failed("failed to decode server response")
        }
    }

    private static func writeAll(_ data: Data, to fd: Int32) -> Bool {
        data.withUnsafeBytes { raw in
            guard let base = raw.baseAddress else { return true }
            var sent = 0
            while sent < raw.count {
                let count = Darwin.write(fd, base.advanced(by: sent), raw.count - sent)
                if count < 0 {
                    if errno == EINTR { continue }
                    return false
                }
                if count == 0 { return false }
                sent += count
            }
            return true
        }
    }

    private static func readAll(from fd: Int32, limit: Int) -> Data? {
        var buffer = [UInt8](repeating: 0, count: 4096)
        var collected = Data()
        while true {
            let count = Darwin.read(fd, &buffer, buffer.count)
            if count < 0 {
                if errno == EINTR { continue }
                return nil
            }
            if count == 0 { break }
            if collected.count + count > limit { return nil }
            collected.append(contentsOf: buffer[0..<count])
        }
        return collected.isEmpty ? nil : collected
    }
}
