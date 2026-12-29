import Darwin
import Foundation

/// A single-use Unix domain socket in a private, unpredictable directory.
/// The listener and its filesystem entry disappear immediately after setup.
final class PrivateListener {
    let path: String
    private var descriptor: Int32
    private var closed = false
    private static let unavailable = SleepError("无法建立本地授权通道，请重新打开长明。")

    init() throws {
        let directory = "/private/tmp/com.dingdinglz.MacSleep.\(UUID().uuidString)"
        path = directory + "/p"
        guard mkdir(directory, 0o700) == 0 else { throw Self.unavailable }
        descriptor = socket(AF_UNIX, SOCK_STREAM, 0)
        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        let size = MemoryLayout<sockaddr_un>.size
        address.sun_len = UInt8(size)
        let bytes = Array(path.utf8) + [0]
        guard descriptor >= 0, bytes.count <= MemoryLayout.size(ofValue: address.sun_path) else {
            close()
            throw Self.unavailable
        }
        withUnsafeMutableBytes(of: &address.sun_path) { buffer in
            buffer.copyBytes(from: bytes)
        }
        let bound = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                Darwin.bind(descriptor, $0, socklen_t(size))
            }
        }
        guard bound == 0, fcntl(descriptor, F_SETFD, FD_CLOEXEC) == 0,
            fcntl(descriptor, F_SETFL, O_NONBLOCK) == 0, listen(descriptor, 1) == 0
        else {
            close()
            throw Self.unavailable
        }
    }

    func acceptWorker(from process: Process, requiredUID: uid_t) throws -> LocalChannel {
        let deadline = ProcessInfo.processInfo.systemUptime + 120
        while process.isRunning && ProcessInfo.processInfo.systemUptime < deadline {
            var pending = pollfd(fd: descriptor, events: Int16(POLLIN), revents: 0)
            let count = poll(&pending, 1, 150)
            if count == 0 || (count < 0 && errno == EINTR) { continue }
            guard count > 0, pending.revents & Int16(POLLIN) != 0 else { throw Self.unavailable }
            let fd = accept(descriptor, nil, nil)
            if fd < 0 && (errno == EAGAIN || errno == EINTR) { continue }
            guard fd >= 0 else { throw Self.unavailable }
            var uid: uid_t = 0
            var gid: gid_t = 0
            guard getpeereid(fd, &uid, &gid) == 0, uid == requiredUID else {
                Darwin.close(fd)
                continue
            }
            return try LocalChannel(descriptor: fd)
        }
        if process.isRunning { throw SleepError("授权等待超时，请重新授权。") }
        throw SleepError("未获管理员授权。你仍可查看设置，稍后再授权。")
    }

    func close() {
        guard !closed else { return }
        closed = true
        if descriptor >= 0 { Darwin.close(descriptor) }
        descriptor = -1
        unlink(path)
        rmdir((path as NSString).deletingLastPathComponent)
    }

    deinit { close() }
}

final class LocalChannel {
    static let disconnected = SleepError("本次授权已断开，请重新授权。")
    private var descriptor: Int32
    var isOpen: Bool {
        guard descriptor >= 0 else { return false }
        var byte: UInt8 = 0
        let count = recv(descriptor, &byte, 1, MSG_PEEK | MSG_DONTWAIT)
        return count > 0 || (count < 0 && (errno == EAGAIN || errno == EINTR))
    }

    init(descriptor: Int32) throws {
        self.descriptor = descriptor
        var enabled: Int32 = 1
        guard fcntl(descriptor, F_SETFD, FD_CLOEXEC) == 0,
            fcntl(descriptor, F_SETFL, O_NONBLOCK) == 0,
            setsockopt(
                descriptor, SOL_SOCKET, SO_NOSIGPIPE, &enabled,
                socklen_t(MemoryLayout.size(ofValue: enabled))) == 0
        else {
            close()
            throw Self.disconnected
        }
    }

    func writeLine(_ message: String) throws {
        let data = Array((message + "\n").utf8)
        let count = data.withUnsafeBytes { send(descriptor, $0.baseAddress, $0.count, 0) }
        guard count == data.count else { throw Self.disconnected }
    }

    func readLine(timeout: Int32 = 8000) throws -> String {
        var response: [UInt8] = []
        while response.count < 32 {
            var pending = pollfd(fd: descriptor, events: Int16(POLLIN), revents: 0)
            let count = poll(&pending, 1, timeout)
            if count < 0 && errno == EINTR { continue }
            guard count > 0, pending.revents & Int16(POLLIN) != 0 else { throw Self.disconnected }
            var byte: UInt8 = 0
            guard recv(descriptor, &byte, 1, 0) == 1 else { throw Self.disconnected }
            if byte == 10 { return String(decoding: response, as: UTF8.self) }
            response.append(byte)
        }
        throw Self.disconnected
    }

    func close() {
        if descriptor >= 0 {
            shutdown(descriptor, SHUT_RDWR)
            Darwin.close(descriptor)
            descriptor = -1
        }
    }

    deinit { close() }
}
