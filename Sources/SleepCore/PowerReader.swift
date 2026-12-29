import CoreFoundation
import Foundation

struct PowerReader {
    struct Profiles: Equatable {
        let sleepDisabled: Bool
        let battery: Int?
        let adapter: Int
    }

    /// pmset may show only the connected adapter even when an internal
    /// battery exists. Use the on-disk preferences solely for missing keys.
    static func parse(
        general: String, custom: String, preferences: [String: Any],
        hasBattery: Bool
    ) throws -> Profiles {
        let unreadable = SleepError("无法完整读取电源配置。")
        var disabled: Bool?
        for line in general.split(whereSeparator: \.isNewline) {
            let fields = line.split(whereSeparator: \.isWhitespace)
            guard let name = fields.first, ["sleepdisabled", "disablesleep"].contains(name.lowercased()) else {
                continue
            }
            guard fields.count >= 2, fields[1] == "1" || fields[1] == "0" else { throw unreadable }
            disabled = fields[1] == "1"
        }
        if disabled == nil {
            let global = preferences["SystemPowerSettings"] as? [String: Any]
            if let number = global?["SleepDisabled"] as? NSNumber, number == 0 || number == 1 {
                disabled = number.boolValue
            } else if global?["SleepDisabled"] == nil && general.contains("System-wide power settings:")
                && general.contains("Currently in use:")
            {
                // pmset omits this optional flag before the first explicit write.
                disabled = false
            }
        }

        var source = ""
        var values: [String: Int] = [:]
        var batteryListed = false
        for raw in custom.split(whereSeparator: \.isNewline) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.hasSuffix(":") {
                source = String(line.dropLast())
                if source == "Battery Power" { batteryListed = true }
                continue
            }
            guard source == "Battery Power" || source == "AC Power" else { continue }
            let fields = line.split(whereSeparator: \.isWhitespace)
            if fields.first == "displaysleep" {
                guard fields.count >= 2, let value = Int(fields[1]), value >= 0 else { throw unreadable }
                values[source] = value
            }
        }
        func minutes(_ source: String) throws -> Int {
            if let value = values[source] { return value }
            let profile = preferences[source] as? [String: Any]
            guard let value = profile?["Display Sleep Timer"] as? NSNumber,
                let minutes = Int(value.stringValue), minutes >= 0
            else { throw unreadable }
            return minutes
        }
        guard let disabled else { throw unreadable }
        let needsBattery = batteryListed || hasBattery || preferences["Battery Power"] != nil
        return try Profiles(
            sleepDisabled: disabled,
            battery: needsBattery ? minutes("Battery Power") : nil,
            adapter: minutes("AC Power"))
    }

    static func read() throws -> Profiles {
        let general = try pmset(["-g"])
        let custom = try pmset(["-g", "custom"])
        let path = URL(fileURLWithPath: "/Library/Preferences/com.apple.PowerManagement.plist")
        var preferences: [String: Any] = [:]
        if let data = try? Data(contentsOf: path),
            let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
        {
            preferences = plist
        }
        let hasBattery = custom.contains("Battery Power:") || preferences["Battery Power"] != nil
        let batteryPresent = hasBattery ? true : try pmset(["-g", "batt"]).contains("InternalBattery")
        return try parse(general: general, custom: custom, preferences: preferences, hasBattery: batteryPresent)
    }

    private static func pmset(_ arguments: [String]) throws -> String {
        let process = Process()
        let output = Pipe()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/pmset")
        process.arguments = arguments
        process.environment = ["LC_ALL": "C", "PATH": "/usr/bin:/bin:/usr/sbin:/sbin"]
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        try process.run()
        let timeout = DispatchWorkItem { if process.isRunning { process.terminate() } }
        DispatchQueue.global().asyncAfter(deadline: .now() + 5, execute: timeout)
        defer { timeout.cancel() }
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0, let text = String(data: data, encoding: .utf8), !text.isEmpty else {
            throw SleepError("pmset 无法读取电源设置，请稍后刷新。")
        }
        return text
    }
}

struct ScreenSaver {
    private let domain = "com.apple.screensaver" as CFString
    private let user = kCFPreferencesCurrentUser
    private let host = kCFPreferencesCurrentHost
    private let key = "idleTime" as CFString

    var lastDelay: Int? {
        (CFPreferencesCopyValue("lastDelayTime" as CFString, domain, user, host) as? NSNumber)?.intValue
    }

    func read() throws -> Int? {
        guard CFPreferencesSynchronize(domain, user, host) else {
            throw SleepError("无法同步当前用户的屏幕保护程序设置。")
        }
        guard let raw = CFPreferencesCopyValue(key, domain, user, host) else { return nil }
        guard let number = raw as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID(),
            let value = Int(number.stringValue), value >= 0
        else {
            throw SleepError("屏幕保护程序的时间格式不受支持，未覆盖原设置。")
        }
        return value
    }

    func set(_ seconds: Int?) throws {
        guard !CFPreferencesAppValueIsForced(key, domain) else {
            throw SleepError("屏幕保护程序由管理配置控制，无法更改。")
        }
        let value = seconds.map { NSNumber(value: $0) }
        CFPreferencesSetValue(key, value, domain, user, host)
        guard CFPreferencesSynchronize(domain, user, host) else {
            throw SleepError("无法保存屏幕保护程序时间。")
        }
    }
}

final class MacSystem: SystemAccess {
    private let admin = AdminSession()
    private let saver = ScreenSaver()

    var authorized: Bool { admin.isConnected }
    var lastScreenSaverDelay: Int? { saver.lastDelay }
    func authorize() throws { try admin.connect() }
    func close() { admin.close() }

    func read() throws -> PowerSettings {
        let power = try PowerReader.read()
        return try PowerSettings(
            sleepDisabled: power.sleepDisabled, screenSaverSeconds: saver.read(),
            batteryMinutes: power.battery, adapterMinutes: power.adapter)
    }

    func apply(_ change: Change) throws {
        switch change {
        case .screenSaver(let seconds): try saver.set(seconds)
        case .sleepDisabled(let on): try admin.perform(.disableSleep(on))
        case .battery(let minutes): try admin.perform(.battery(minutes))
        case .adapter(let minutes): try admin.perform(.adapter(minutes))
        }
    }
}
