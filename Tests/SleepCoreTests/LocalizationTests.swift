import Foundation
import Testing

@testable import SleepCore

struct LocalizationTests {
    @Test func followsPreferredLanguagesAndFallsBackToEnglish() {
        #expect(AppLanguage.preferred(from: ["en-GB", "zh-Hans"]) == .english)
        #expect(AppLanguage.preferred(from: ["zh-CN", "en"]) == .simplifiedChinese)
        #expect(AppLanguage.preferred(from: ["ja-JP", "zh-Hans-CN"]) == .simplifiedChinese)
        #expect(AppLanguage.preferred(from: ["fr-FR"]) == .english)
    }

    @Test(arguments: AppLanguage.allCases)
    func everyMessageIsTranslated(_ language: AppLanguage) {
        let formatKeys: Set<AppLanguage.Key> = [.statusLabel, .demoStatusLabel, .savedAt]
        for key in AppLanguage.Key.allCases {
            let text = language[key]
            #expect(!text.isEmpty && text != key.rawValue)
            #expect(text.components(separatedBy: "%@").count == (formatKeys.contains(key) ? 2 : 1))
            if language == .english {
                #expect(text.range(of: #"\p{Han}"#, options: .regularExpression) == nil)
            } else {
                #expect(text != AppLanguage.english[key])
            }
        }
        let name = language == .english ? "MacSleep" : "长明"
        #expect(language[.appName] == name)
        #expect(language[.authorizationPrompt].hasPrefix(name))
        #expect(language.format(.statusLabel, language[.modeNormal]) == "\(name) · \(language[.modeNormal])")
    }

    @Test func storedErrorsAndTheirCausesFollowLanguageChanges() {
        let error = SleepError(.restoreIncomplete, cause: LocalChannel.disconnected)
        #expect(
            AppLanguage.english.describe(error)
                == "Restore incomplete. MacSleep kept your backup.\nThe authorization session ended. Please authorize again."
        )
        #expect(AppLanguage.simplifiedChinese.describe(error) == "恢复未完成，备份已保留。\n本次授权已断开，请重新授权。")
        #expect(error.localizedDescription == AppLanguage.current.describe(error))
    }
}
