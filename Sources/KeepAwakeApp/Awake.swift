import Foundation
import IOKit.pwr_mgt
import KeepAwakeCore

/// The single source of truth. Use on the main thread only.
final class Awake {
    private var assertions: [IOPMAssertionID] = []
    private var timer: DispatchSourceTimer?
    private(set) var expires: Date?
    var onChange: () -> Void = {}

    var isOn: Bool { !assertions.isEmpty }

    /// Turns on, or replaces the timer when already on. No seconds means no time limit.
    func turnOn(seconds: Int? = nil) throws {
        if !isOn {
            for type in [kIOPMAssertPreventUserIdleDisplaySleep, kIOPMAssertPreventUserIdleSystemSleep] {
                var id = IOPMAssertionID(0)
                let result = IOPMAssertionCreateWithName(
                    type as CFString, IOPMAssertionLevel(kIOPMAssertionLevelOn), "Keep Awake is on" as CFString, &id)
                guard result == kIOReturnSuccess else {
                    release()
                    throw UsageError("macOS refused the power assertion \(type) (error \(result))")
                }
                assertions.append(id)
            }
        }
        timer?.cancel()
        timer = nil
        expires = nil
        if let seconds {
            expires = Date(timeIntervalSinceNow: Double(seconds))
            // Wall clock, so time spent asleep with the lid closed still counts.
            let timer = DispatchSource.makeTimerSource(queue: .main)
            timer.schedule(wallDeadline: .now() + .seconds(seconds))
            timer.setEventHandler { [weak self] in self?.turnOff() }
            timer.resume()
            self.timer = timer
        }
        onChange()
    }

    func turnOff() {
        timer?.cancel()
        timer = nil
        expires = nil
        release()
        onChange()
    }

    private func release() {
        assertions.forEach { IOPMAssertionRelease($0) }
        assertions = []
    }

    func handle(_ request: Request) -> Reply {
        do {
            switch request.command {
            case .on: try turnOn(seconds: request.seconds)
            case .off: turnOff()
            case .toggle: if isOn { turnOff() } else { try turnOn() }
            case .status: break
            }
            return Reply(on: isOn, appRunning: true, expires: expires)
        } catch {
            return Reply(error: "\(error)")
        }
    }
}
