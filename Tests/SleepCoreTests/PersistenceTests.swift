import Foundation
import Testing

@testable import SleepCore

struct PersistenceTests {
    @Test func lockExcludesAnotherStoreAndReleasesOnFailure() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let first = FileRestoreStore(directory: directory)
        let second = FileRestoreStore(directory: directory)
        try first.withExclusiveAccess { () -> Void in
            #expect(throws: SleepError.self) { try second.withExclusiveAccess {} }
        }
        #expect(throws: SleepError.self) {
            try first.withExclusiveAccess { throw SleepError("interrupted") }
        }
        let loaded = try second.withExclusiveAccess { try second.load() }
        #expect(loaded == nil)
    }

    @Test func saveAndRestoreMissingPreferenceAcrossInstances() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = FileRestoreStore(directory: directory)
        #expect(try store.load() == nil)
        let settings = PowerSettings(
            sleepDisabled: false, screenSaverSeconds: nil, batteryMinutes: nil, adapterMinutes: 37)
        let point = RestorePoint(settings)
        try store.save(point)
        let relaunched = FileRestoreStore(directory: directory)
        #expect(try relaunched.load() == point)
        #expect(throws: SleepError.self) { try relaunched.save(RestorePoint(settings.awake)) }
        #expect(try store.load() == point)
        let attributes = try FileManager.default.attributesOfItem(
            atPath: directory.appendingPathComponent("restore.json").path)
        #expect(attributes[.posixPermissions] as? Int == 0o600)
        try relaunched.clear()
        #expect(try store.load() == nil)
    }

    @Test func invalidBackupsAreNeverReplaced() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = FileRestoreStore(directory: directory)
        let file = directory.appendingPathComponent("restore.json")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let valid = PowerSettings(sleepDisabled: false, screenSaverSeconds: 300, batteryMinutes: 0, adapterMinutes: 3)
        for broken in [
            "{",
            #"{"version":1,"savedAt":1,"settings":{"sleepDisabled":false,"adapterMinutes":3}}"#,
            #"{"version":2,"savedAt":1,"settings":{"sleepDisabled":false,"screenSaverSeconds":1,"batteryMinutes":1,"adapterMinutes":3}}"#,
            #"{"version":1,"savedAt":1,"settings":{"sleepDisabled":false,"screenSaverSeconds":1,"batteryMinutes":-1,"adapterMinutes":3}}"#,
            #"{"version":1,"savedAt":1,"settings":{"sleepDisabled":true,"screenSaverSeconds":0,"batteryMinutes":5,"adapterMinutes":0}}"#,
        ] {
            try broken.write(to: file, atomically: true, encoding: .utf8)
            #expect(throws: SleepError.self) { try store.load() }
            #expect(throws: SleepError.self) { try store.save(RestorePoint(valid)) }
            #expect(try String(contentsOf: file, encoding: .utf8) == broken)
        }
    }
}
