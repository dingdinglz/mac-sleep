import Foundation

package enum AppLanguage: String, CaseIterable, Sendable {
    case english = "en"
    case simplifiedChinese = "zh-Hans"

    package static let preferenceKey = "MacSleepLanguage"
    package static let system = preferred(from: Locale.preferredLanguages)

    package static func preferred(from languages: [String]) -> Self {
        let matches = Bundle.preferredLocalizations(from: allCases.map(\.rawValue), forPreferences: languages)
        return matches.first.flatMap(Self.init) ?? .english
    }

    package static func override(in defaults: UserDefaults) -> Self? {
        defaults.string(forKey: preferenceKey).flatMap(Self.init)
    }

    package static var current: Self { override(in: .standard) ?? system }

    package var locale: Locale {
        var components = Locale.Components(identifier: rawValue)
        components.region = Locale.current.region
        return Locale(components: components)
    }

    // Only swift run/test need the SwiftPM accessor and its absolute build
    // path. The packaged app and hardware check carry their own lproj files.
    private static let bundles: [Self: Bundle] = {
        #if SWIFT_PACKAGE && !MACSLEEP_APP
        let resources = Bundle.module
        #else
        let resources = Bundle.main
        #endif
        return Dictionary(
            uniqueKeysWithValues: allCases.compactMap { language in
                // SwiftPM lowercases lproj names, including the script in zh-Hans.
                guard
                    let name = resources.localizations.first(where: {
                        $0.caseInsensitiveCompare(language.rawValue) == .orderedSame
                    }),
                    let url = resources.url(forResource: name, withExtension: "lproj"),
                    let bundle = Bundle(url: url)
                else { return nil }
                return (language, bundle)
            })
    }()

    package subscript(_ key: Key) -> String {
        let bundle = Self.bundles[self] ?? Self.bundles[.english] ?? .main
        return bundle.localizedString(forKey: key.rawValue, value: nil, table: nil)
    }

    package func format(_ key: Key, _ value: String) -> String {
        String(format: self[key], locale: locale, value)
    }

    package func describe(_ error: any Error) -> String {
        (error as? SleepError)?.message(self) ?? error.localizedDescription
    }

    package enum Key: String, CaseIterable, Sendable {
        case appName, demoName, statusLabel, demoStatusLabel
        case menuOpen, menuLogin, menuLanguage, languageName, languageSystem, menuQuit, loginError, loginHelp
        case quitRestoreTitle, quitRestoreDetail, quitRestore, quitKeepTitle, quitKeepDetail, quitKeep, cancel, ok
        case modeNormal, modeAwake, modePartial, modeReview, modeInterrupted, modeReading, modeFailed, checkSettings
        case detailNormal, detailAwake, detailPartial, detailReview, detailInterrupted, detailReading, detailFailed
        case noteReview, noteUnmanaged, noteInterrupted, noteAwake, noteStale
        case refreshHelp, refreshLabel, currentSettings, normalTimers, normalBackup, showCurrent, showBackup, savedAt
        case screenSaver, displayBattery, displayAdapter, systemDefault, never
        case reading, authorizing, enabling, restoring, retry, authorize, enable, restore, review, recover
        case apply, applyHint, allNever, demoFooter, authorized, readOnly, authorizationHelp, quit, quitHelp
        case authorizationPrompt, timerOutOfRange, powerRejected, channelFailed, authorizationTimeout
        case authorizationDenied, disconnected, powerIncomplete, powerReadFailed, saverSyncFailed, saverUnsupported
        case saverManaged, saverSaveFailed, invalidTimer, batteryMismatch, backupOpenFailed, backupLockFailed
        case anotherInstance, backupInvalid, backupReadFailed, backupSaveFailed, backupClearFailed
        case restoreFirst, authorizeFirst, enableFailed, enableRolledBack, settingsChanged, missingSettings
        case restoreIncomplete, backupUnverified, settingsMismatch
    }
}

/// Defer translation until display, including the reason for a failed
/// transition. An error can still be visible when the user changes language.
package struct SleepError: LocalizedError, Sendable {
    fileprivate let message: @Sendable (AppLanguage) -> String

    init(_ key: AppLanguage.Key, cause: (any Error)? = nil) {
        message = { language in
            guard let cause else { return language[key] }
            return language[key] + "\n" + language.describe(cause)
        }
    }

    // Literal diagnostics from the test fixtures and developer tools.
    package init(_ text: String) { message = { _ in text } }

    package var errorDescription: String? { message(.current) }
}
