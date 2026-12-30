import Foundation
import SleepCore
import Testing

@testable import MacSleep

struct PanelLanguageTests {
    @Test func timerLabelsRespectUnitsAndPluralization() {
        let saver = TimerField.screenSaver
        #expect(saver.label(for: nil, in: .english) == "System Default")
        #expect(saver.label(for: 0, in: .english) == "Never")
        #expect(saver.label(for: 1, in: .english) == "1 second")
        #expect(saver.label(for: 135, in: .english) == "135 seconds")
        #expect(saver.label(for: 60, in: .english) == "1 minute")
        #expect(saver.label(for: 600, in: .english) == "10 minutes")
        #expect(saver.label(for: 3600, in: .english) == "1 hour")
        #expect(TimerField.battery.label(for: 90, in: .english) == "90 minutes")
        #expect(TimerField.adapter.label(for: 120, in: .english) == "2 hours")
        #expect(saver.label(for: nil, in: .simplifiedChinese) == "系统默认")
        #expect(saver.label(for: 0, in: .simplifiedChinese) == "永不")
        #expect(saver.label(for: 135, in: .simplifiedChinese) == "135秒")
        #expect(TimerField.battery.label(for: 7, in: .simplifiedChinese) == "7分钟")
        #expect(TimerField.adapter.label(for: 60, in: .simplifiedChinese) == "1小时")
    }

    @MainActor
    @Test func languagePersistsWithoutChangingTheReviewOrAuthorization() throws {
        let suite = "MacSleepTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let awake = PowerSettings(sleepDisabled: true, screenSaverSeconds: 0, batteryMinutes: 0, adapterMinutes: 0)
        let status = Status(live: awake, restore: nil, authorized: true)
        let model = PanelModel(initial: status, defaults: defaults)
        #expect(model.language == AppLanguage.system)
        model.mainAction()
        model.setTime(7, for: .battery)
        let draft = try #require(model.draft)
        for language in AppLanguage.allCases {
            model.selectLanguage(language)
            #expect(model.language == language)
            #expect(PanelModel(defaults: defaults).languageOverride == language)
            #expect(model.draft == draft && model.status == status && !model.isBusy)
        }
        model.selectLanguage(nil)
        #expect(model.language == AppLanguage.system)
        #expect(defaults.object(forKey: AppLanguage.preferenceKey) == nil)
        defaults.set("unknown", forKey: AppLanguage.preferenceKey)
        #expect(PanelModel(defaults: defaults).language == AppLanguage.system)
    }
}
