import Foundation

public enum Command: String, Codable {
    case on, off, toggle, status
}

/// One JSON line from the CLI to the app.
public struct Request: Codable, Equatable {
    public var command: Command
    public var seconds: Int?

    public init(command: Command, seconds: Int? = nil) {
        self.command = command
        self.seconds = seconds
    }

    public static func decode(_ data: Data) throws -> Request {
        let request = try JSONDecoder().decode(Request.self, from: data)
        if let seconds = request.seconds {
            guard request.command == .on else { throw UsageError("seconds is only valid with on") }
            guard durationRange.contains(seconds) else { throw UsageError(durationHelp) }
        }
        return request
    }
}

/// One JSON line from the app to the CLI. `keepawake --json` prints the same object.
public struct Reply: Codable, Equatable {
    public var ok: Bool
    public var state: String?
    public var appRunning: Bool?
    public var expiresAt: String?
    public var remainingSeconds: Int?
    public var error: String?

    enum CodingKeys: String, CodingKey {
        case ok, state, error
        case appRunning = "app_running"
        case expiresAt = "expires_at"
        case remainingSeconds = "remaining_seconds"
    }

    public init(on: Bool, appRunning: Bool, expires: Date? = nil, now: Date = Date()) {
        ok = true
        state = on ? "on" : "off"
        self.appRunning = appRunning
        if let expires {
            expiresAt = ISO8601DateFormatter().string(from: expires)
            remainingSeconds = max(0, Int(expires.timeIntervalSince(now).rounded(.up)))
        }
    }

    public init(error: String) {
        ok = false
        self.error = error
    }
}

public func encodeLine<T: Encodable>(_ value: T) throws -> Data {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
    return try encoder.encode(value) + Data([0x0A])
}

public struct UsageError: Error, CustomStringConvertible, Equatable {
    public let description: String
    public init(_ description: String) { self.description = description }
}

public let durationRange = 1...(720 * 3600)
let durationHelp = "duration must be like 45s, 30m, 2h or 1h30m, from 1s to 720h"

/// Parses 45s, 30m, 2h or 1h30m. Units are required, in the order h, m, s.
public func parseDuration(_ text: String) throws -> Int {
    guard let match = text.wholeMatch(of: #/(?:([0-9]{1,7})h)?(?:([0-9]{1,7})m)?(?:([0-9]{1,7})s)?/#) else {
        throw UsageError(durationHelp)
    }
    let parts = [(match.1, 3600), (match.2, 60), (match.3, 1)]
    let seconds = parts.reduce(0) { $0 + (Int($1.0 ?? "0") ?? 0) * $1.1 }
    guard durationRange.contains(seconds) else { throw UsageError(durationHelp) }
    return seconds
}

public struct Invocation: Equatable {
    public var request: Request
    public var json: Bool
}

/// Returns nil when help was asked for.
public func parseArguments(_ arguments: [String]) throws -> Invocation? {
    if arguments.contains("--help") || arguments.contains("-h") { return nil }
    guard let name = arguments.first else { throw UsageError("missing command: use on, off, toggle or status") }
    guard let command = Command(rawValue: name) else { throw UsageError("unknown command: \(name)") }
    var result = Invocation(request: Request(command: command), json: false)
    var rest = arguments.dropFirst()
    while let argument = rest.popFirst() {
        switch argument {
        case "--json":
            result.json = true
        case "--for" where command == .on:
            guard let value = rest.popFirst() else { throw UsageError("--for needs a duration, such as 2h") }
            result.request.seconds = try parseDuration(value)
        default:
            throw UsageError("unknown option for \(name): \(argument)")
        }
    }
    return result
}
