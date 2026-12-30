<div align="center">
  <img src="Docs/icon.png" width="128" height="128" alt="MacSleep app icon">
  <h1>MacSleep</h1>
  <p>Keep your Mac running from the menu bar, even with the lid closed, then get your original timers back.</p>
  <p>
    <img src="https://img.shields.io/badge/macOS-14%2B-blue?style=flat-square" alt="macOS 14 or later">
    <img src="https://img.shields.io/badge/Swift-6-F05138?style=flat-square&logo=swift&logoColor=white" alt="Swift 6">
    <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-green?style=flat-square" alt="MIT license"></a>
  </p>
  <p><b>English</b> | <a href="README.zh-Hans.md">简体中文</a></p>
</div>

<p align="center">
  <img width="345" src="Docs/en/normal.png" alt="Normal Mode with a 10-minute screen saver delay and display timers of 5 minutes on battery and 15 minutes when plugged in">
  <img width="345" src="Docs/en/awake.png" alt="Stay Awake with all three timers set to Never and a Show Backup button">
</p>

MacSleep (长明) is a native menu bar app that turns off system sleep, the screen saver and display sleep in one click. Your Mac keeps working with the lid closed, so coding agents and other long jobs can carry on. MacSleep backs up your timers first, so switching back restores each one to its previous value.

## Use cases

- **Coding agents.** Leave Claude Code, Codex or another local agent working on a long task, close the lid and come back to the result.
- **Long-running jobs.** Let builds, test suites, downloads, model training and data processing finish without sleep interrupting them.
- **Remote access.** Keep your Mac reachable over SSH or screen sharing while it sits closed on your desk.
- **Always-on display.** Keep a dashboard, log or presentation visible with the lid open.

## Features

- **Works with the lid closed**, with no external display, keyboard or power adapter required.
- **One-click switching** between Normal Mode and Stay Awake.
- **Separate timers** for the screen saver, display on battery and display on AC power, each backed up and restored independently.
- **Verified backups** saved before any setting changes and kept until the restored values have been read back.
- **One authorization per session**, with no stored password and no privileged helper left behind.
- **English and Simplified Chinese**, switchable without a restart.
- **Native and self-contained**, built with SwiftUI and AppKit with no third-party dependencies.

## Installation

MacSleep requires macOS 14 or later and builds for both Apple silicon and Intel. There are no prebuilt downloads yet, so you'll need Xcode with Swift 6 to build it:

```bash
git clone https://github.com/dingdinglz/mac-sleep.git
cd mac-sleep
./Scripts/build.sh
open outputs
```

Move `长明.app` to your Applications folder and open it. In English, macOS shows the app as MacSleep.

Builds are signed locally and aren't notarized by Apple. Gatekeeper may block a copy that was downloaded from another Mac.

### Uninstall

Restore Normal Mode, turn off **Open at Login** if you enabled it, then quit MacSleep and move the app to the Trash.

## Usage

1. Open MacSleep and approve the macOS administrator prompt. If you cancel, you can still view your settings and authorize later.
2. Click the moon in the menu bar and choose **Keep Mac Awake**. The icon changes to a sun.
3. Click **Restore Normal Mode** to allow sleep again and restore your timers.

Right-click the icon for **Open at Login** and **Language**. In the panel, press ⌘R to refresh and ⌘Q to quit.

If you quit while your Mac is being kept awake, choose **Restore and Quit** to go back to normal, or **Quit Without Restoring** to stay awake. Your backup is kept for the next launch.

> [!WARNING]
> With Stay Awake on, closing the lid no longer puts your Mac to sleep. It keeps using power and producing heat. Leave it on a hard, ventilated surface, plug it in for long jobs, and restore Normal Mode before putting it in a bag. Lock your Mac when you step away.

## How it works

| Setting | Stay Awake | Restore Normal Mode |
| --- | --- | --- |
| System sleep | `pmset disablesleep 1` | `pmset disablesleep 0` |
| Screen saver | Set `idleTime` in `com.apple.screensaver` to 0 for the current user on this Mac | Restore the previous delay, or remove the key if it wasn't set |
| Display on battery | `pmset -b displaysleep 0` | Restore the previous delay. Skipped on Macs without a battery |
| Display on AC power | `pmset -c displaysleep 0` | Restore the previous delay |

**Backup.** Your settings are saved to `~/Library/Application Support/MacSleep/restore.json` and checked before anything changes. If turning on Stay Awake fails partway, MacSleep tries to undo the changes. If a restore is incomplete, the backup stays in place. Reopen MacSleep and choose **Restore Normal Mode from Backup**.

**Administrator access.** Changing power settings requires administrator rights. macOS shows the prompt, which may mention `osascript`, and MacSleep never sees your password. The authorized process accepts only the sleep switch and display timers above, and exits when you quit. MacSleep doesn't edit `sudoers` or install a background service.

The [verification notes](Docs/verification.en.md) cover the design, test results and known gaps in more detail.

## FAQ

### How is this different from `caffeinate`?

`caffeinate` asks macOS to stay awake while a process is running, but a MacBook normally still sleeps when you close the lid. MacSleep disables system sleep, which covers closing the lid too. It changes the power settings themselves, so they stay in effect until you restore them, even after you quit without restoring.

### Can I close the lid while a coding agent is running?

Yes. Choose **Keep Mac Awake**, check that the icon has changed to a sun, then close the lid. The agent keeps running as long as your Mac has power, and an agent that uses an online model also needs a working network connection. Restore Normal Mode when it's done.

### Why does System Settings still show the old timers?

System Settings can keep showing old values if it was open when you switched modes. Quit it with ⌘Q, reopen it and check **Lock Screen**. The refresh button in MacSleep always reads the current values.

### Why does my display stay on in Normal Mode?

A video player or presentation app may be preventing display sleep. Run `pmset -g` and look for a note on the `displaysleep` line.

### What if sleep was already disabled before I installed MacSleep?

<img align="right" width="228" src="Docs/en/review.png" alt="Reviewing the three timers before returning to Normal Mode for the first time">

MacSleep has no record of your earlier settings, so it asks you to review them once. Click **Switch to Normal Mode…**, adjust each timer and choose **Apply and Switch**.

Timers that aren't set to Never keep their values. For the others, MacSleep suggests 5 minutes, or the last screen saver delay macOS recorded if there is one. After this, MacSleep backs up your actual settings each time you turn on Stay Awake.

<br clear="right">

## Development

```bash
swift test                    # Run the unit tests
swift run MacSleep --demo     # Try the app without changing any settings
./Scripts/build.sh            # Build the universal app and ZIP in outputs/
./Scripts/verify.sh           # Check the packaged build
```

To print the current settings without administrator access, run `"outputs/长明.app/Contents/MacOS/MacSleep" --diagnose`.

## Contributing

Bug reports and pull requests are welcome. When [opening an issue](https://github.com/dingdinglz/mac-sleep/issues), please include your macOS version, Mac model and the `--diagnose` output. Before sending a pull request, run `swift test` and:

```bash
xcrun swift-format lint -r --strict Sources Tests Scripts Package.swift
```

## License

MacSleep is available under the [MIT License](LICENSE).
