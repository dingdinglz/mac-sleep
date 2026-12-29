import Foundation
import Testing

@testable import SleepCore

struct PowerReaderTests {
    let general =
        "System-wide power settings:\n SleepDisabled\t\t1\nCurrently in use:\n sleep 5 (sleep prevented by powerd)"
    let custom = """
        Battery Power:
         displaysleep   5
         sleep          7
        AC Power:
         sleep          6
         displaysleep   30
        UPS Power:
         displaysleep   11
        """

    @Test func separateTimersFromPMSet() throws {
        let result = try PowerReader.parse(general: general, custom: custom, preferences: [:], hasBattery: true)
        #expect(result == PowerReader.Profiles(sleepDisabled: true, battery: 5, adapter: 30))
    }

    @Test func restrictedOutputUsesOnlyMissingPreferences() throws {
        let prefs = ["Battery Power": ["Display Sleep Timer": 16], "AC Power": ["Display Sleep Timer": 7]]
        let result = try PowerReader.parse(
            general: "System-wide power settings:\n SleepDisabled 0\n",
            custom: "AC Power:\n displaysleep 0\n", preferences: prefs, hasBattery: true)
        #expect(result == PowerReader.Profiles(sleepDisabled: false, battery: 16, adapter: 0))
    }

    @Test func missingOptionalFlagIsOffOnAPristineMachine() throws {
        let output = "System-wide power settings:\nCurrently in use:\n displaysleep 10\n"
        let settings = try PowerReader.parse(
            general: output, custom: "AC Power:\n displaysleep 10\n",
            preferences: [:], hasBattery: false)
        #expect(settings == PowerReader.Profiles(sleepDisabled: false, battery: nil, adapter: 10))
    }

    @Test func invalidOrUnknownValuesDoNotBecomeNever() {
        for (summary, profiles, battery) in [
            ("", custom, true),
            ("SleepDisabled 2", custom, true),
            ("SleepDisabled 1", "AC Power:\n displaysleep -4", false),
            (general, "Battery Power:\n displaysleep 0\n", true),
            (general, "AC Power:\n displaysleep 7", true),
            (general, "Battery Power:\n sleep 3\nAC Power:\n displaysleep 1", false),
        ] {
            #expect(throws: SleepError.self) {
                try PowerReader.parse(general: summary, custom: profiles, preferences: [:], hasBattery: battery)
            }
        }
    }
}
