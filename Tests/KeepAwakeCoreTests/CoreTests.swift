import Foundation
import Testing
@testable import KeepAwakeCore

@Test(arguments: [("45s", 45), ("30m", 1800), ("2h", 7200), ("1h30m", 5400), ("1h1m1s", 3661), ("90m", 5400), ("720h", 2_592_000)])
func validDurations(text: String, seconds: Int) throws {
    #expect(try parseDuration(text) == seconds)
}

@Test(arguments: ["", "0s", "90", "h", "2d", "-1h", "1.5h", "30m1h", "2h ", "2H", "721h", "99999999999999999999h"])
func invalidDurations(text: String) {
    #expect(throws: UsageError.self) { try parseDuration(text) }
}

@Test func arguments() throws {
    #expect(try parseArguments(["on", "--for", "2h", "--json"])
        == Invocation(request: Request(command: .on, seconds: 7200), json: true))
    #expect(try parseArguments(["--help"]) == nil)
    #expect(try parseArguments(["off", "-h"]) == nil)
}

@Test(arguments: [[], ["sleep"], ["on", "--for"], ["on", "--for", "x"], ["off", "--for", "1h"], ["status", "extra"]])
func badArguments(arguments: [String]) {
    #expect(throws: UsageError.self) { try parseArguments(arguments) }
}

@Test func requestRoundTrip() throws {
    let line = try encodeLine(Request(command: .on, seconds: 60))
    #expect(String(decoding: line, as: UTF8.self) == "{\"command\":\"on\",\"seconds\":60}\n")
    #expect(try Request.decode(line) == Request(command: .on, seconds: 60))
}

@Test(arguments: ["", "{}", "on", #"{"command":"sleep"}"#, #"{"command":"on","seconds":0}"#,
                  #"{"command":"on","seconds":2592001}"#, #"{"command":"off","seconds":5}"#])
func badRequests(json: String) {
    #expect(throws: (any Error).self) { try Request.decode(Data(json.utf8)) }
}

@Test func replyJSON() throws {
    let now = Date(timeIntervalSince1970: 0)
    let timed = try encodeLine(Reply(on: true, appRunning: true, expires: now + 60, now: now))
    #expect(String(decoding: timed, as: UTF8.self)
        == #"{"app_running":true,"expires_at":"1970-01-01T00:01:00Z","ok":true,"remaining_seconds":60,"state":"on"}"# + "\n")
    #expect(String(decoding: try encodeLine(Reply(error: "x")), as: UTF8.self) == #"{"error":"x","ok":false}"# + "\n")
}

@Test func socketCarriesALineAndIsPrivate() throws {
    let path = "/tmp/ka-test-\(getpid()).sock"
    let listener = try listenSocket(path: path)
    defer { close(listener); unlink(path) }
    let mode = try FileManager.default.attributesOfItem(atPath: path)[.posixPermissions] as? Int
    #expect(mode == 0o600)
    let client = try connectSocket(path: path)
    let server = accept(listener, nil, nil)
    defer { close(client); close(server) }
    try writeAll(Data("hello\n".utf8), to: client)
    #expect(try readLine(from: server) == Data("hello".utf8))
}
