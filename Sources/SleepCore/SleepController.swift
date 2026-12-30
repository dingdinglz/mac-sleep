import Foundation

protocol SystemAccess: AnyObject {
    var authorized: Bool { get }
    var lastScreenSaverDelay: Int? { get }
    func authorize() throws
    func close()
    func read() throws -> PowerSettings
    func apply(_ change: Change) throws
}

/// Non-reentrant transitions. No suspension point exists between snapshot,
/// modification, verification and cleanup, even when the panel is dismissed.
package actor SleepController {
    private let system: SystemAccess
    private let store: RestoreStore
    private let verifyDelay: TimeInterval

    package init() {
        system = MacSystem()
        store = FileRestoreStore()
        verifyDelay = 0.18
    }

    init(system: sending SystemAccess, store: sending RestoreStore, verifyDelay: TimeInterval = 0) {
        self.system = system
        self.store = store
        self.verifyDelay = verifyDelay
    }

    package func inspect() throws -> Status {
        let live = try system.read()
        try live.validate()
        return status(live, restore: try store.load())
    }

    private func status(_ live: PowerSettings, restore: RestorePoint?) -> Status {
        Status(
            live: live, restore: restore, authorized: system.authorized,
            lastScreenSaverDelay: system.lastScreenSaverDelay)
    }

    package func authorize() throws -> Status {
        if !system.authorized { try system.authorize() }
        return try inspect()
    }

    package func close() { system.close() }

    package func enable() throws -> Status {
        try store.withExclusiveAccess { try enableLocked() }
    }

    private func enableLocked() throws -> Status {
        let before = try inspect()
        if before.mode == .awake || (before.mode == .unmanaged && before.live.isFullyAwake) { return before }
        guard before.restore == nil else {
            throw SleepError(.restoreFirst)
        }
        guard before.authorized else { throw SleepError(.authorizeFirst) }
        let target = before.live.awake
        let changes = try before.live.changes(to: target)
        let point = RestorePoint(before.live)
        try persist(point)
        do {
            for change in changes { try system.apply(change) }
            try verify(target)
        } catch let reason {
            // If a write reported failure after taking effect, undo it too.
            // Keep the backup if any part of the rollback is unverified.
            do {
                try restoreAndVerify(before.live)
                try store.clear()
            } catch {
                throw SleepError(.enableFailed, cause: reason)
            }
            throw SleepError(.enableRolledBack, cause: reason)
        }
        return status(target, restore: point)
    }

    /// The first switch out of pre-existing manual always-on mode requires
    /// a user-reviewed plan. A saved snapshot always takes precedence.
    package func restore(manual: PowerSettings? = nil, expected: PowerSettings? = nil) throws -> Status {
        try store.withExclusiveAccess { try restoreLocked(manual: manual, expected: expected) }
    }

    private func restoreLocked(manual: PowerSettings?, expected: PowerSettings?) throws -> Status {
        let before = try inspect()
        if let expected, before.live != expected {
            throw SleepError(.settingsChanged)
        }
        if before.mode == .normal { return before }
        guard before.authorized else { throw SleepError(.authorizeFirst) }
        let target: PowerSettings
        if let saved = before.restore {
            target = saved.settings
        } else {
            guard let manual, !manual.sleepDisabled, let expected, expected == before.live else {
                throw SleepError(.missingSettings)
            }
            _ = try before.live.changes(to: manual)
            target = manual
            try persist(RestorePoint(manual))
        }
        do {
            try restoreAndVerify(target)
        } catch {
            throw SleepError(.restoreIncomplete, cause: error)
        }
        try store.clear()
        return status(target, restore: nil)
    }

    private func persist(_ point: RestorePoint) throws {
        try store.save(point)
        guard try store.load() == point else {
            throw SleepError(.backupUnverified)
        }
    }

    private func restoreAndVerify(_ target: PowerSettings) throws {
        let current = try system.read()
        var firstError: Error?
        // A failure on one preference shouldn't prevent restoration of the rest.
        for change in try current.changes(to: target) {
            do { try system.apply(change) } catch { if firstError == nil { firstError = error } }
        }
        do { try verify(target) } catch { throw firstError ?? error }
    }

    private func verify(_ target: PowerSettings) throws {
        var failure: Error = SleepError(.settingsMismatch)
        for attempt in 0..<4 {
            if attempt > 0 && verifyDelay > 0 { Thread.sleep(forTimeInterval: verifyDelay) }
            do {
                if try system.read() == target { return }
            } catch {
                failure = error
            }
        }
        throw failure
    }
}
