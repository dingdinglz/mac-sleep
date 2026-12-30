# MacSleep · 长明

[简体中文](README.md) · **English**

Keep your Mac and display awake from the menu bar. MacSleep saves your screen saver delay and the separate display timers for battery and AC power. Switch back to Normal Mode to restore each value.

Requires macOS 14 or later. Runs on Apple silicon and Intel Macs.

<p align="center">
  <img width="345" src="Docs/en/normal.png" alt="Normal Mode with a 10-minute screen saver delay and display timers of 5 minutes on battery and 15 minutes when plugged in">
  <img width="345" src="Docs/en/awake.png" alt="Stay Awake with all three timers set to Never and a Show Backup button">
</p>

## Getting started

1. Open **MacSleep** (`长明.app`). Authorize it once in the macOS dialog to switch modes throughout this session. If you cancel, you can still view your settings and click **Authorize This Session** later.
2. Click the moon in the menu bar and choose **Keep Mac Awake**. When the icon changes to a sun, click **Show Backup** to check the saved timers.
3. Click **Restore Normal Mode** to allow system sleep and restore your timers. You can also double-click the app again to reopen the panel.
4. When quitting, choose **Restore and Quit** or **Quit Without Restoring**. The latter keeps the current settings in effect and saves the backup for your next session. Before uninstalling, restore Normal Mode and turn off **Open at Login** if you enabled it.

**Language** — MacSleep follows your preferred macOS languages by default. To switch from Chinese, right-click the menu bar icon and choose **语言 → English**. Under **Language**, choose **简体中文** for Simplified Chinese or **System Default** to follow macOS again. Changes take effect immediately and persist across launches. Switching languages keeps the current authorization active.

Right-click the icon to enable **Open at Login**, which is off by default. Press ⌘R to refresh the panel or ⌘Q to quit. MacSleep stays out of the Dock.

**While your Mac is awake** — Keeping the display on uses more power. Lock your Mac when you step away and restore Normal Mode before closing the lid. MacSleep leaves your lock screen password requirements unchanged. Power settings apply to the whole Mac. The screen saver setting applies only to the current user on this Mac.

## If the display timers still look wrong

Click the refresh button in the top-right corner and check **Current Settings**. If System Settings was already open when you switched modes, it may still show old values. Quit System Settings with ⌘Q, reopen it and check both timers under **Lock Screen**. Switching panes alone may leave the old values on screen.

If the timers are correct but the display stays on, a video player or presentation app may be preventing display sleep. Run `pmset -g` and check the value and any notes on the `displaysleep` line.

## If sleep was already disabled

<img align="right" width="228" src="Docs/en/review.png" alt="Review the three timers before returning to Normal Mode for the first time">

If system sleep was disabled before you first opened MacSleep, there’s no complete record of your previous settings. Click **Switch to Normal Mode…**, review each timer and choose **Apply and Switch**. Choose **Cancel** to leave everything as it is.

- MacSleep keeps existing nonzero values. If the screen saver is set to **Never**, it suggests the last delay recorded by macOS, or 5 minutes if none is available.
- For each display timer set to **Never**, the suggested delay is 5 minutes. You can change each timer independently or keep **Never**.
- These suggestions are for the first restore. Each time you turn on Stay Awake from Normal Mode, MacSleep saves the actual settings again.

<br clear="right">

## Build from source

Install Xcode with Swift 6 on macOS. Run these commands from the repository root. No third-party dependencies are required.

```bash
swift test
./Scripts/build.sh
./Scripts/verify.sh
open "outputs/长明.app"
```

The build produces `outputs/长明.app`, `outputs/MacSleep-1.1.0-macOS.zip` and a SHA-256 checksum file. The on-disk filename stays the same in both languages. Move the app into Applications before enabling **Open at Login**.

Local builds use an ad hoc signature and have no Developer ID signature or Apple notarization. Gatekeeper may flag a build downloaded from another Mac. Building from source on your own Mac avoids that download step.

To inspect the current values without requesting administrator access, run the following command.

```bash
"outputs/长明.app/Contents/MacOS/MacSleep" --diagnose
```

## What changes and how to recover

| Setting | Stay Awake | Restore Normal Mode |
| --- | --- | --- |
| System sleep | `pmset disablesleep 1` | `pmset disablesleep 0` |
| Screen saver | Set `idleTime` in `com.apple.screensaver` to 0 for the current user and host | Restore the previous delay in seconds, or remove the key if it was originally absent |
| Display on battery | `pmset -b displaysleep 0` | Restore the previous minutes. Skip this setting on Macs without a battery profile |
| Display on AC power | `pmset -c displaysleep 0` | Restore the previous minutes |

MacSleep writes only the values that need to change. The process authorized at launch runs the power commands. See Apple’s [pmset manual](https://github.com/apple-oss-distributions/PowerManagement/blob/main/pmset/pmset.1) and [preference synchronization API](https://developer.apple.com/documentation/corefoundation/cfpreferencessynchronize(_:_:_:)).

**Local backup** — MacSleep saves and verifies `~/Library/Application Support/MacSleep/restore.json` before changing any settings. It removes the backup only after reading back the restored values and verifying them. If enabling Stay Awake fails, MacSleep tries to undo the changes. If a rollback or restore is incomplete, keep the backup, reopen MacSleep and choose **Restore Normal Mode from Backup**. Restoring uses the saved values even if another app has changed these settings since.

**Administrator access** — The authorized process handles only the system sleep switch and display timers listed above. The macOS prompt may mention `osascript`. Look for “MacSleep needs permission for this session” in the prompt. MacSleep never reads or stores your password, edits `sudoers` or installs a persistent privileged service. If the connection closes or you quit, the next change requires fresh authorization.

See the [verification notes](Docs/verification.en.md) for implementation details, test coverage and ways to try the interface without changing power settings.
