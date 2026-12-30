# Verification notes

[简体中文](verification.md) · **English**

Tested on December 29, 2026, on an Apple silicon Mac running macOS 26.6.1 and Swift 6.3.3.

## English and Simplified Chinese in 1.1.0

- Launched an isolated menu bar app once in each language. Checked the localized app name and switched between English, Simplified Chinese and the system default in the timer editor. The selected menu item, tooltip and icon accessibility description tracked the change. The selected 7- and 15-minute timers stayed intact.
- Checked panel placement on the built-in and external displays in Normal Mode, Stay Awake, the backup view and after restoring.
- Checked all 103 entries in each translation table. Tests cover language matching, English fallback, saving and resetting a preference, singular and plural time units, and errors with an underlying cause. The administrator prompt is a separate AppleScript argument. The script compiled without requesting real administrator access. The localization checks made no power setting changes.
- Verified both `Localizable.strings` and `InfoPlist.strings` in the app and the extracted ZIP. The arm64 and x86_64 (Rosetta) versions produced identical `--diagnose` output in both languages. No physical Intel Mac was used.

## Checks you can run

| Command | Coverage |
| --- | --- |
| `swift test` and `swift test -c release` | 38 tests per configuration covering translations, menu bar layout, icon bounds, power settings, backup integrity, concurrent requests, failed writes, rollback and recovery after relaunch |
| `./Scripts/check-ui.sh` | Both languages in a separate debug app using in-memory settings. Requires a macOS desktop session. Exercises the menu bar, reopening the same process through LaunchServices, timer review, switching, backup inspection, restore on quit, and positioning on connected displays |
| `swift run MacSleep --render` | 14 light and dark previews per language, generated from the panel itself. Chinese previews go to `outputs/Previews`, English to `outputs/Previews/en`. The timer editor uses AppKit to render native menus |
| `./Scripts/verify.sh` | After `./Scripts/build.sh`, checks the ZIP checksum, app metadata, both architectures, code signature, executable, icon and language files. Runs read-only diagnostics on the extracted binary |
| `xcrun swift-format lint -r --strict Sources Tests Scripts Package.swift` | Swift formatting |

Run `swift run MacSleep --demo` to try the menu bar and timer editor with in-memory settings. Demo mode never requests administrator access. The release build excludes demos, interface checks and preview generation. These checks leave login items untouched. The app is signed locally and has no Apple notarization.

## Earlier hardware test

The Mac was already configured to stay awake and had no MacSleep backup. With the user’s consent, a separate test program ran the app’s `SleepController`, `MacSystem` and `AdminSession` with an isolated backup directory. It checked each change using `pmset` and the current user’s per-host screen saver preferences.

| Step | SleepDisabled | Screen saver (seconds) | Battery (minutes) | AC (minutes) |
| --- | ---: | ---: | ---: | ---: |
| Initial state | 1 | 0 | 0 | 0 |
| Confirm Normal Mode timers | 0 | 300 | 7 | 15 |
| Turn on Stay Awake | 1 | 0 | 0 | 0 |
| Restore from backup | 0 | 300 | 7 | 15 |
| Return to initial state | 1 | 0 | 0 | 0 |

One authorization session handled all 16 writes. The final `pmset -g custom` output matched the initial output exactly. `pmset -g` reported `SleepDisabled` as 1 and `defaults -currentHost read com.apple.screensaver idleTime` returned 0. The production backup directory contained no test records.

This test verified settings and recovery. It did not cover closing the lid, draining the battery or running overnight. Later checks of cross-process locking, backup verification and localization used isolated tests without repeating the privileged hardware test.

## Earlier interface checks

**Menu bar icons and timers in 1.0.2** — The original system symbols had alignment rectangles only 10.5 points high, leaving parts of the moon and sun outside the drawing area. The app now centers each symbol on a 20 × 20 point template. Tests at 1× and 2× check margins, ink bounds, template behavior and accessibility descriptions in all four states.

Both power profiles and the active settings reported 5 minutes while an already open Lock Screen pane still showed Never. Switching panes left the old values visible. Quitting and reopening System Settings showed 5 minutes for both timers, with the password requirement still set to Immediately. MacSleep suggests reopening System Settings when appropriate and never quits it for you.

**External displays in 1.0.1** — With a 1920 × 1080 display above the built-in display, a hidden menu bar in a full-screen Space could move the status item above the screen. The panel now anchors to the menu bar when opened and expands downward. The interface check simulates the hidden item on each connected display and checks that the same window stays on screen. The top and left edges must stay within one point of their original positions.

## Authorization and recovery

- The system [AppleScript command](https://developer.apple.com/library/archive/documentation/AppleScript/Conceptual/AppleScriptLangGuide/reference/ASLR_cmds.html) starts a session-scoped `zsh` process. It accepts only a sleep switch or decimal display timer values over a local Unix socket and runs fixed `/usr/bin/pmset` commands.
- The socket lives in a random directory with mode 0700. MacSleep checks that the peer’s effective user is root and removes the listener after connection. End of file shuts down the worker. A lost connection requires new authorization.
- MacSleep distinguishes an absent per-host `idleTime` key from an explicit zero, which means Never. It leaves password preferences alone.
- A Swift actor serializes transitions within a process. An exclusive file lock protects changes across processes. Backups use mode 0600, are synced to disk and published atomically, and must pass a read-back check. An invalid backup blocks new writes.
- The app reads `pmset -g` and `pmset -g custom` first, then checks power preferences for missing profiles. It stops if a battery is detected but its timer is unavailable.

## Optional checks

The following test previously passed with a 310-second idle interval. It uses real local processes and the session protocol with a recorder in place of the power command. It requires no administrator access.

```bash
MACSLEEP_CHECK_LONG_SESSION=1 swift test --filter privateSocketSessionUsesFixedCommandsAndExitsOnEOF
```

**The hardware test changes real power settings.** The standard build, test and verification commands never invoke it. Only use `Scripts/live-check.sh --confirm-round-trip` to repeat the hardware sequence above on a Mac with a battery, the same initial settings and no production backup. The test records the initial state in `.build/LiveCheck-*/before.json`, checks the final values and cleans up the temporary directory on success. Avoid other power management changes during this test.
