#!/bin/bash
# Runs an isolated app with in-memory settings. Requires a local Aqua session.
set -euo pipefail
cd "$(dirname "$0")/.."
xcrun swift build --product MacSleep -Xswiftc -DMACSLEEP_APP
stage="$(mktemp -d "$PWD/.build/visual-check.XXXXXXXX")"
trap 'rm -rf "$stage"' EXIT
app="$stage/长明演示.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp Resources/Info.plist "$app/Contents/"
cp Resources/AppIcon.icns "$app/Contents/Resources/"
cp -R Sources/SleepCore/Resources/*.lproj "$app/Contents/Resources/"
cp "$(xcrun swift build --show-bin-path)/MacSleep" "$app/Contents/MacOS/MacSleep"
/usr/bin/plutil -replace CFBundleIdentifier -string io.github.dingdinglz.MacSleep.InterfaceCheck "$app/Contents/Info.plist"
/usr/bin/plutil -replace CFBundleName -string 长明演示 "$app/Contents/Info.plist"
/usr/bin/codesign --force --sign - --timestamp=none "$app"
for language in en zh-Hans; do
    "$app/Contents/MacOS/MacSleep" --check-ui -AppleLanguages "($language)" -CheckLanguage "$language"
done
