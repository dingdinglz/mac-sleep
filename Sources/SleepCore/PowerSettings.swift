import Foundation

/// Physical settings. A missing ByHost key is different from an explicit 0.
/// A missing battery value means this Mac has no battery profile.
package struct PowerSettings: Codable, Equatable, Sendable {
    package var sleepDisabled: Bool
    package var screenSaverSeconds: Int?
    package var batteryMinutes: Int?
    package var adapterMinutes: Int

    package init(sleepDisabled: Bool, screenSaverSeconds: Int?, batteryMinutes: Int?, adapterMinutes: Int) {
        self.sleepDisabled = sleepDisabled
        self.screenSaverSeconds = screenSaverSeconds
        self.batteryMinutes = batteryMinutes
        self.adapterMinutes = adapterMinutes
    }

    private enum CodingKeys: CodingKey {
        case sleepDisabled, screenSaverSeconds, batteryMinutes, adapterMinutes
    }

    // Encode null explicitly. A truncated or incomplete backup must not look like
    // permission to delete the screen saver preference or skip battery restore.
    package func encode(to encoder: Encoder) throws {
        var fields = encoder.container(keyedBy: CodingKeys.self)
        try fields.encode(sleepDisabled, forKey: .sleepDisabled)
        try fields.encode(screenSaverSeconds, forKey: .screenSaverSeconds)
        try fields.encode(batteryMinutes, forKey: .batteryMinutes)
        try fields.encode(adapterMinutes, forKey: .adapterMinutes)
    }

    package init(from decoder: Decoder) throws {
        let fields = try decoder.container(keyedBy: CodingKeys.self)
        sleepDisabled = try fields.decode(Bool.self, forKey: .sleepDisabled)
        screenSaverSeconds = try fields.decode(Int?.self, forKey: .screenSaverSeconds)
        batteryMinutes = try fields.decode(Int?.self, forKey: .batteryMinutes)
        adapterMinutes = try fields.decode(Int.self, forKey: .adapterMinutes)
        try validate()
    }

    func validate() throws {
        guard (0...999_999_999).contains(adapterMinutes),
            (0...999_999_999).contains(batteryMinutes ?? 0),
            (0...Int(Int32.max)).contains(screenSaverSeconds ?? 0)
        else {
            throw SleepError("发现无效的时间设置，已停止操作。")
        }
    }

    package var awake: PowerSettings {
        PowerSettings(
            sleepDisabled: true, screenSaverSeconds: 0,
            batteryMinutes: batteryMinutes.map { _ in 0 }, adapterMinutes: 0)
    }

    package var normal: PowerSettings {
        var copy = self
        copy.sleepDisabled = false
        return copy
    }

    package var isFullyAwake: Bool { self == awake }

    /// Only offer this as an editable suggestion if the app has never seen
    /// the pre-existing normal settings. Never write it automatically.
    package func suggestedNormal(lastScreenSaverDelay: Int?) -> PowerSettings {
        var draft = normal
        if screenSaverSeconds == 0 {
            draft.screenSaverSeconds = lastScreenSaverDelay.flatMap { (1...86400).contains($0) ? $0 : nil } ?? 300
        }
        if batteryMinutes == 0 { draft.batteryMinutes = 5 }
        if adapterMinutes == 0 { draft.adapterMinutes = 5 }
        return draft
    }
}

package struct RestorePoint: Codable, Equatable, Sendable {
    let version: Int
    package let savedAt: Date
    package let settings: PowerSettings

    package init(_ settings: PowerSettings, savedAt: Date = Date()) {
        self.version = 1
        self.savedAt = savedAt
        self.settings = settings.normal
    }
}

package struct Status: Equatable, Sendable {
    package let live: PowerSettings
    package let restore: RestorePoint?
    package let authorized: Bool
    package let lastScreenSaverDelay: Int?

    package init(live: PowerSettings, restore: RestorePoint?, authorized: Bool, lastScreenSaverDelay: Int? = nil) {
        self.live = live
        self.restore = restore
        self.authorized = authorized
        self.lastScreenSaverDelay = lastScreenSaverDelay
    }

    package enum Mode: Equatable, Sendable {
        case normal, awake, unmanaged, interrupted
    }

    package var mode: Mode {
        if let restore {
            return live == restore.settings.awake ? .awake : .interrupted
        }
        return live.sleepDisabled ? .unmanaged : .normal
    }
}

package struct SleepError: LocalizedError, Sendable {
    package let errorDescription: String?
    package init(_ message: String) { errorDescription = message }
}

enum Change: Equatable, Sendable {
    case sleepDisabled(Bool)
    case screenSaver(Int?)
    case battery(Int)
    case adapter(Int)
}

extension PowerSettings {
    func changes(to other: PowerSettings) throws -> [Change] {
        try validate()
        try other.validate()
        guard (batteryMinutes == nil) == (other.batteryMinutes == nil) else {
            throw SleepError("电池配置与备份不一致，请刷新后重试。")
        }
        var changes: [Change] = []
        if sleepDisabled != other.sleepDisabled { changes.append(.sleepDisabled(other.sleepDisabled)) }
        if screenSaverSeconds != other.screenSaverSeconds { changes.append(.screenSaver(other.screenSaverSeconds)) }
        if let battery = other.batteryMinutes, battery != batteryMinutes { changes.append(.battery(battery)) }
        if adapterMinutes != other.adapterMinutes { changes.append(.adapter(other.adapterMinutes)) }
        return changes
    }
}
