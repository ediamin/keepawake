import Foundation
import KeepAwakeCore

let help = """
    Keep this Mac and its display awake.

    Usage:
      keepawake on [--for 2h] [--json]   Turn on. Without --for there is no time limit.
      keepawake off [--json]             Turn off.
      keepawake toggle [--json]          Switch between on and off.
      keepawake status [--json]          Show the state.
      keepawake --help                   Show this help.

    Durations look like 45s, 30m, 2h or 1h30m, from 1s to 720h.
    Running "on" again replaces the earlier time limit.
    on and toggle open the Keep Awake app if needed. off and status never open it.

    Exit codes:
      0  Done. The app confirmed it, or for off and status, the app is not running.
         status exits 0 for both on and off: read the output.
      1  The app reported an error.
      2  Wrong usage.
      3  The app could not be opened.
      4  The app could not be reached or did not confirm. A sandbox can cause this.
    """

let arguments = Array(CommandLine.arguments.dropFirst())
let wantsJSON = arguments.contains("--json")

func fail(_ code: Int32, _ message: String) -> Never {
    if wantsJSON, let data = try? encodeLine(Reply(error: message)) {
        FileHandle.standardOutput.write(data)
    } else {
        FileHandle.standardError.write(Data("keepawake: \(message)\n".utf8))
    }
    exit(code)
}

/// Returns nil when the app is not running. Other errors, such as a sandbox denial, are not "not running".
func connectToApp() -> Int32? {
    do {
        return try connectSocket()
    } catch let error as POSIXError where error.code == .ENOENT || error.code == .ECONNREFUSED {
        return nil
    } catch {
        fail(4, "cannot reach the Keep Awake app: \(error.localizedDescription)")
    }
}

func openApp() -> Int32 {
    var buffer = [CChar](repeating: 0, count: 4096)
    proc_pidpath(getpid(), &buffer, UInt32(buffer.count))
    // This binary lives in Keep Awake.app/Contents/Helpers/keepawake.
    let bundle = URL(fileURLWithPath: String(cString: buffer))
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    guard bundle.pathExtension == "app" else {
        fail(3, "this command is not inside Keep Awake.app; run scripts/install.sh")
    }
    let deadline = Date(timeIntervalSinceNow: 10)
    var opened = false
    while Date() < deadline {
        // macOS refuses to reopen an app for about a second after it ends (error -600), so retry.
        if !opened { opened = runOpen(bundle.path) }
        if let fd = connectToApp() { return fd }
        usleep(100_000)
    }
    fail(3, opened ? "the Keep Awake app did not start within 10 seconds" : "macOS could not open \(bundle.path)")
}

func runOpen(_ path: String) -> Bool {
    let open = Process()
    open.executableURL = URL(fileURLWithPath: "/usr/bin/open")
    open.arguments = ["-g", path]
    open.standardOutput = FileHandle.nullDevice
    open.standardError = FileHandle.nullDevice
    do { try open.run() } catch { fail(3, "cannot run /usr/bin/open: \(error.localizedDescription)") }
    open.waitUntilExit()
    return open.terminationStatus == 0
}

signal(SIGPIPE, SIG_IGN)

let invocation: Invocation
do {
    guard let parsed = try parseArguments(arguments) else {
        print(help)
        exit(0)
    }
    invocation = parsed
} catch {
    fail(2, "\(error). See keepawake --help")
}

let command = invocation.request.command
var connection = connectToApp()
if connection == nil && (command == .on || command == .toggle) { connection = openApp() }

let reply: Reply
if let fd = connection {
    do {
        setTimeout(fd, seconds: 5)
        try writeAll(encodeLine(invocation.request), to: fd)
        reply = try JSONDecoder().decode(Reply.self, from: readLine(from: fd))
    } catch {
        fail(4, "the Keep Awake app did not confirm: \(error.localizedDescription)")
    }
} else {
    reply = Reply(on: false, appRunning: false)
}

guard reply.ok, let state = reply.state else { fail(1, reply.error ?? "unknown error from the app") }
if invocation.json {
    if let data = try? encodeLine(reply) { FileHandle.standardOutput.write(data) }
} else if reply.appRunning == false {
    print("off (app not running)")
} else if let expires = reply.expiresAt, let remaining = reply.remainingSeconds {
    print("\(state) until \(expires) (\(remaining)s left)")
} else {
    print(state)
}
