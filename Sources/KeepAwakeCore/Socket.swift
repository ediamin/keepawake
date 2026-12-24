import Foundation

public let supportDirectory = FileManager.default.homeDirectoryForCurrentUser
    .appendingPathComponent("Library/Application Support/KeepAwake").path
public let socketPath = supportDirectory + "/control.sock"

public func posixError(_ code: Int32 = errno) -> POSIXError {
    POSIXError(POSIXErrorCode(rawValue: code) ?? .EIO)
}

/// Opens a Unix socket and hands its address to `use`, which is bind or connect.
func openSocket(path: String, _ use: (Int32, UnsafePointer<sockaddr>, socklen_t) -> Int32) throws -> Int32 {
    var address = sockaddr_un()
    address.sun_family = sa_family_t(AF_UNIX)
    let bytes = Array(path.utf8)
    guard bytes.count < MemoryLayout.size(ofValue: address.sun_path) else { throw posixError(ENAMETOOLONG) }
    withUnsafeMutableBytes(of: &address.sun_path) { $0.copyBytes(from: bytes) }

    let fd = socket(AF_UNIX, SOCK_STREAM, 0)
    guard fd >= 0 else { throw posixError() }
    _ = fcntl(fd, F_SETFD, FD_CLOEXEC)
    let result = withUnsafePointer(to: &address) {
        $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
            use(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size))
        }
    }
    guard result == 0 else {
        let error = posixError()
        close(fd)
        throw error
    }
    return fd
}

/// Creates the listening socket. The caller must already hold the single-instance lock.
public func listenSocket(path: String = socketPath) throws -> Int32 {
    unlink(path)
    let fd = try openSocket(path: path, bind)
    guard chmod(path, 0o600) == 0, listen(fd, 16) == 0 else {
        let error = posixError()
        close(fd)
        throw error
    }
    return fd
}

public func connectSocket(path: String = socketPath) throws -> Int32 {
    try openSocket(path: path, connect)
}

public func setTimeout(_ fd: Int32, seconds: Int) {
    var value = timeval(tv_sec: seconds, tv_usec: 0)
    for option in [SO_RCVTIMEO, SO_SNDTIMEO] {
        setsockopt(fd, SOL_SOCKET, option, &value, socklen_t(MemoryLayout<timeval>.size))
    }
}

/// Reads one line of at most 4096 bytes, without its newline.
public func readLine(from fd: Int32) throws -> Data {
    var line = Data()
    var buffer = [UInt8](repeating: 0, count: 4096)
    while line.count <= 4096 {
        let count = read(fd, &buffer, buffer.count)
        if count < 0 && errno == EINTR { continue }
        guard count >= 0 else { throw posixError() }
        guard count > 0 else { throw posixError(ECONNRESET) }
        line.append(contentsOf: buffer[..<count])
        if let end = line.firstIndex(of: 0x0A) { return line[..<end] }
    }
    throw posixError(EMSGSIZE)
}

public func writeAll(_ data: Data, to fd: Int32) throws {
    var rest = [UInt8](data)[...]
    while !rest.isEmpty {
        let count = rest.withUnsafeBytes { write(fd, $0.baseAddress, $0.count) }
        if count < 0 && errno == EINTR { continue }
        guard count > 0 else { throw posixError() }
        rest = rest.dropFirst(count)
    }
}
