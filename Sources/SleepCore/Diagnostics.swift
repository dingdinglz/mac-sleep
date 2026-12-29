import Foundation

extension SleepController {
    /// Inspect actual settings without creating any session or backup.
    package static func diagnostics() throws -> Data {
        let settings = try MacSystem().read()
        try settings.validate()
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(settings)
    }

    #if DEBUG
    package static func demonstration() -> SleepController {
        SleepController(system: DemoSystem(), store: DemoStore())
    }
    #endif
}

#if DEBUG
private final class DemoSystem: SystemAccess {
    var authorized = true
    var lastScreenSaverDelay: Int? = 300
    var settings = PowerSettings(sleepDisabled: true, screenSaverSeconds: 0, batteryMinutes: 0, adapterMinutes: 0)
    func authorize() throws { authorized = true }
    func close() { authorized = false }
    func read() throws -> PowerSettings { settings }
    func apply(_ change: Change) throws {
        switch change {
        case .sleepDisabled(let on): settings.sleepDisabled = on
        case .screenSaver(let seconds): settings.screenSaverSeconds = seconds
        case .battery(let minutes): settings.batteryMinutes = minutes
        case .adapter(let minutes): settings.adapterMinutes = minutes
        }
    }
}

private final class DemoStore: RestoreStore {
    private var saved: RestorePoint?
    func load() throws -> RestorePoint? { saved }
    func save(_ point: RestorePoint) throws { saved = point }
    func clear() throws { saved = nil }
}
#endif
