// Optional hardware verification. Intentionally outside SwiftPM's test targets.
// Build with SleepCore sources, then pass --confirm-round-trip. Only runs on a
// laptop already manually configured as fully awake with no MacSleep backup.
import Foundation

private final class Hardware: SystemAccess, @unchecked Sendable {
    // Accessed by one controller at a time. The outer harness only reads or
    // cleans up after awaiting completion of every controller operation.
    private let mac = MacSystem()
    private(set) var authorizations = 0
    private(set) var writes = 0
    var authorized: Bool { mac.authorized }
    var lastScreenSaverDelay: Int? { mac.lastScreenSaverDelay }
    func authorize() throws {
        authorizations += 1
        try mac.authorize()
    }
    func close() { mac.close() }
    func read() throws -> PowerSettings { try mac.read() }
    func apply(_ change: Change) throws {
        writes += 1
        try mac.apply(change)
    }
}

@main
struct LiveCheck {
    static func report(_ text: String) {
        FileHandle.standardOutput.write(Data((text + "\n").utf8))
    }

    static func main() async {
        guard CommandLine.arguments.dropFirst().elementsEqual(["--confirm-round-trip"]) else {
            report("Skipped. This is a manual hardware test, never run as part of swift test.")
            exit(2)
        }
        let mac = Hardware()
        let initial = PowerSettings(sleepDisabled: true, screenSaverSeconds: 0, batteryMinutes: 0, adapterMinutes: 0)
        let normal = PowerSettings(sleepDisabled: false, screenSaverSeconds: 300, batteryMinutes: 7, adapterMinutes: 15)
        let directory = URL(fileURLWithPath: ".build/LiveCheck-\(UUID().uuidString)", isDirectory: true)
        let store = FileRestoreStore(directory: directory)
        let controller = SleepController(system: mac, store: store, verifyDelay: 0.25)
        var success = false
        do {
            guard try FileRestoreStore().load() == nil, try mac.read() == initial else {
                throw SleepError("Initial settings or backup state did not match. The test did not start.")
            }
            try FileManager.default.createDirectory(
                at: directory, withIntermediateDirectories: true,
                attributes: [.posixPermissions: 0o700])
            try JSONEncoder().encode(initial).write(
                to: directory.appendingPathComponent("before.json"),
                options: .withoutOverwriting)
            report("Before saved at \(directory.path)/before.json")
            report("Waiting for the single macOS authorization…")
            let status = try await controller.authorize()
            guard status.authorized, status.live == initial else {
                throw SleepError("The expected state changed during authorization.")
            }
            report("Authorized. Applying test timers.")
            let first = try await controller.restore(manual: normal, expected: initial)
            guard first.live == normal, try mac.read() == normal else {
                throw SleepError("The first switch to Normal Mode failed.")
            }
            report("PASS  normal: sleep allowed / saver 300s / battery 7m / adapter 15m")
            let awake = try await controller.enable()
            guard awake.restore?.settings == normal, try store.load()?.settings == normal,
                try mac.read() == initial
            else { throw SleepError("Stay Awake settings or backup did not match.") }
            report("PASS  awake: sleep disabled / all three timers 0 / backup matches")
            let restored = try await controller.restore()
            guard restored.live == normal, try mac.read() == normal, try store.load() == nil else {
                throw SleepError("Normal Mode was not fully restored.")
            }
            report("PASS  restored: sleep allowed / saver 300s / battery 7m / adapter 15m")
            _ = try await controller.enable()
            guard try mac.read() == initial, mac.authorizations == 1 else {
                throw SleepError("Final settings or authorization count did not match.")
            }
            success = true
        } catch {
            report("Test failed: \(error.localizedDescription)")
        }
        if mac.writes > 0 {
            do {
                // Keep a failed transition from leaving a partial configuration.
                if try mac.read() != initial {
                    for change in try mac.read().changes(to: initial) {
                        do { try mac.apply(change) } catch { report("Cleanup error: \(error.localizedDescription)") }
                    }
                }
                guard try mac.read() == initial else { throw SleepError("Check the original values in before.json.") }
                report("PASS  verified original four values, sessions: \(mac.authorizations), writes: \(mac.writes)")
                try FileManager.default.removeItem(at: directory)
            } catch {
                success = false
                report("Cleanup could not be verified: \(error.localizedDescription) \(directory.path)")
            }
        } else {
            try? FileManager.default.removeItem(at: directory)
        }
        await controller.close()
        if !success { exit(1) }
    }
}
