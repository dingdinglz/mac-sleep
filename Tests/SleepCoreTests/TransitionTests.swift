import Foundation
import Testing

@testable import SleepCore

private let original = PowerSettings(
    sleepDisabled: false, screenSaverSeconds: 135,
    batteryMinutes: 7, adapterMinutes: 23)

// The controller serializes all calls. Tests inspect the fixture only after
// awaiting the controller, including after both concurrent requests return.
private final class Fixture: SystemAccess, RestoreStore, @unchecked Sendable {
    var live: PowerSettings = original
    var saved: RestorePoint?
    var changes: [Change] = []
    var reject: [Change] = []
    var ignore: Change?
    var failAfterApplying: Change?
    var failOnSave = false
    var dropBackup = false
    var failOnRead = false
    var authorized = true
    var authorizations = 0
    var lastScreenSaverDelay: Int? = 600
    var wroteWithoutBackup = false

    func authorize() throws {
        authorizations += 1
        authorized = true
    }

    func close() { authorized = false }

    func read() throws -> PowerSettings {
        if failOnRead { throw SleepError("read") }
        return live
    }

    func apply(_ change: Change) throws {
        if saved == nil { wroteWithoutBackup = true }
        changes.append(change)
        if reject.contains(change) { throw SleepError("拒绝写入") }
        if ignore == change { return }
        switch change {
        case .sleepDisabled(let on): live.sleepDisabled = on
        case .screenSaver(let seconds): live.screenSaverSeconds = seconds
        case .battery(let minutes): live.batteryMinutes = minutes
        case .adapter(let minutes): live.adapterMinutes = minutes
        }
        if change == failAfterApplying { throw SleepError("响应中断") }
    }

    func load() throws -> RestorePoint? { saved }
    func save(_ point: RestorePoint) throws {
        guard !failOnSave && saved == nil else { throw SleepError("save") }
        if !dropBackup { saved = point }
    }
    func clear() throws { saved = nil }
    func controller() -> SleepController { SleepController(system: self, store: self) }
}

struct TransitionTests {
    @Test func aMissingBackupAfterReportedSuccessBlocksAllWrites() async {
        let f = Fixture()
        f.dropBackup = true
        let app = f.controller()
        await #expect(throws: SleepError.self) { try await app.enable() }
        #expect(f.changes.isEmpty && f.live == original)
        f.live = original.awake
        await #expect(throws: SleepError.self) { try await app.restore(manual: original, expected: original.awake) }
        #expect(f.changes.isEmpty && f.live == original.awake)
    }

    @Test func separateControllersRestoreFromDiskAndRefuseConflictingAccess() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let f = Fixture()
        let store = FileRestoreStore(directory: directory)
        let first = SleepController(system: f, store: store)
        _ = try await first.enable()
        let next = SleepController(system: f, store: FileRestoreStore(directory: directory))
        let reloaded = try await next.inspect()
        #expect(reloaded.restore?.settings == original)
        #expect(reloaded.mode == .awake)
        let held = open(directory.path, O_RDONLY | O_DIRECTORY)
        try #require(held >= 0)
        defer { Darwin.close(held) }
        let result = flock(held, LOCK_EX | LOCK_NB)
        try #require(result == 0, "flock errno \(errno)")
        await #expect(throws: SleepError.self) { try await next.restore() }
        #expect(f.live == original.awake)
        #expect(try store.load()?.settings == original)
        let unlock = flock(held, LOCK_UN)
        try #require(unlock == 0)
        _ = try await next.restore()
        #expect(f.live == original)
        #expect(try store.load() == nil)
    }

    @Test func roundTripKeepsDifferentTimesAndUsesOneAuthorization() async throws {
        let f = Fixture()
        f.authorized = false
        let app = f.controller()
        await #expect(throws: SleepError.self) { try await app.enable() }
        #expect(f.saved == nil && f.changes.isEmpty)
        _ = try await app.authorize()
        _ = try await app.authorize()
        let started = try await app.enable()
        #expect(started.mode == .awake)
        #expect(started.restore?.settings == original)
        #expect(f.live == original.awake)
        #expect(f.changes == [.sleepDisabled(true), .screenSaver(0), .battery(0), .adapter(0)])
        let again = try await app.enable()
        #expect(started == again)
        #expect(f.changes.count == 4)
        let finished = try await app.restore()
        #expect(finished.mode == .normal)
        #expect(f.live == original)
        #expect(f.changes.suffix(4) == [.sleepDisabled(false), .screenSaver(135), .battery(7), .adapter(23)])
        #expect(f.saved == nil)
        #expect(!f.wroteWithoutBackup)
        _ = try await app.enable()
        _ = try await app.restore()
        #expect(f.authorizations == 1)
        await app.close()
        #expect(!f.authorized)
    }

    @Test func restoreMissingSaverKeyAndNoBattery() async throws {
        let f = Fixture()
        f.live = PowerSettings(sleepDisabled: false, screenSaverSeconds: nil, batteryMinutes: nil, adapterMinutes: 0)
        let app = f.controller()
        _ = try await app.enable()
        #expect(f.changes == [.sleepDisabled(true), .screenSaver(0)])
        let restored = try await app.restore()
        #expect(restored.live.screenSaverSeconds == nil)
        #expect(restored.live.batteryMinutes == nil)
        #expect(f.changes.suffix(2) == [.sleepDisabled(false), .screenSaver(nil)])
    }

    @Test func repeatedConcurrentTogglesDoNotOverwriteTheFirstSnapshot() async throws {
        let f = Fixture()
        let app = f.controller()
        async let one = app.enable()
        async let two = app.enable()
        let results = try await (one, two)
        #expect(results.0 == results.1)
        #expect(f.saved?.settings == original)
        #expect(f.changes.count == 4)
        async let off1 = app.restore()
        async let off2 = app.restore()
        _ = try await (off1, off2)
        #expect(f.live == original)
        #expect(f.changes.count == 8)
    }

    @Test func noSystemMutationOnReadOrSaveFailure() async {
        let f = Fixture()
        let app = f.controller()
        f.failOnRead = true
        await #expect(throws: SleepError.self) { try await app.enable() }
        f.failOnRead = false
        f.failOnSave = true
        await #expect(throws: SleepError.self) { try await app.enable() }
        #expect(f.changes.isEmpty && f.saved == nil)
    }

    @Test func eachFailedWriteRollsBack() async {
        for failed in [Change.sleepDisabled(true), .screenSaver(0), .battery(0), .adapter(0)] {
            let f = Fixture()
            f.reject = [failed]
            await #expect(throws: SleepError.self) { try await f.controller().enable() }
            #expect(f.live == original && f.saved == nil)
        }
    }

    @Test func verifyEvenWhenCommandReportsSuccessOrFailureAfterWrite() async {
        let f = Fixture()
        let app = f.controller()
        f.ignore = .adapter(0)
        await #expect(throws: SleepError.self) { try await app.enable() }
        #expect(f.live == original && f.saved == nil)
        f.ignore = nil
        f.failAfterApplying = .battery(0)
        await #expect(throws: SleepError.self) { try await app.enable() }
        #expect(f.live == original && f.saved == nil)
    }

    @Test func interruptedRollbackIsRecoverableAfterRestart() async throws {
        let f = Fixture()
        f.reject = [.adapter(0), .battery(7)]
        await #expect(throws: SleepError.self) { try await f.controller().enable() }
        #expect(f.saved?.settings == original)
        #expect(!f.live.sleepDisabled && f.live.batteryMinutes == 0 && f.live.screenSaverSeconds == 135)
        let relaunched = f.controller()
        #expect(try await relaunched.inspect().mode == .interrupted)
        await #expect(throws: SleepError.self) { try await relaunched.enable() }
        f.reject = []
        _ = try await relaunched.restore()
        #expect(f.live == original && f.saved == nil)
    }

    @Test func partialRestoreKeepsBackupAndRestoresOtherFields() async throws {
        let f = Fixture()
        _ = try await f.controller().enable()
        f.reject = [.screenSaver(135)]
        let relaunched = f.controller()
        await #expect(throws: SleepError.self) { try await relaunched.restore() }
        #expect(f.live.screenSaverSeconds == 0)
        #expect(f.live.adapterMinutes == 23 && f.live.batteryMinutes == 7 && !f.live.sleepDisabled)
        #expect(f.saved?.settings == original)
        f.reject = []
        _ = try await relaunched.restore()
        #expect(f.live == original && f.saved == nil)
    }

    @Test func externallyEnabledSleepNeedsExplicitReviewedValues() async throws {
        let f = Fixture()
        f.live = original.awake
        let app = f.controller()
        let status = try await app.inspect()
        #expect(status.mode == .unmanaged)
        _ = try await app.enable()
        await #expect(throws: SleepError.self) { try await app.restore() }
        #expect(f.changes.isEmpty && f.saved == nil)
        let suggested = status.live.suggestedNormal(lastScreenSaverDelay: status.lastScreenSaverDelay)
        #expect(suggested.screenSaverSeconds == 600 && suggested.batteryMinutes == 5)
        #expect(suggested.adapterMinutes == 5 && !suggested.sleepDisabled)
        f.live.adapterMinutes = 12
        await #expect(throws: SleepError.self) { try await app.restore(manual: suggested, expected: status.live) }
        #expect(f.changes.isEmpty && f.saved == nil)
        f.live = status.live
        _ = try await app.restore(manual: original, expected: status.live)
        #expect(f.live == original && f.saved == nil)
    }

    @Test func systemDriftDoesNotReplaceTheBackup() async throws {
        let f = Fixture()
        let app = f.controller()
        _ = try await app.enable()
        f.live.batteryMinutes = 19
        #expect(try await app.inspect().mode == .interrupted)
        await #expect(throws: SleepError.self) { try await app.enable() }
        #expect(f.saved?.settings == original)
        _ = try await app.restore()
        #expect(f.live == original)
    }

    @Test func changingDeviceProfileStopsBeforeAnyWrite() async {
        let f = Fixture()
        f.saved = RestorePoint(original)
        f.live = original.awake
        f.live.batteryMinutes = nil
        await #expect(throws: SleepError.self) { try await f.controller().restore() }
        #expect(f.changes.isEmpty && f.saved?.settings == original)
    }
}
