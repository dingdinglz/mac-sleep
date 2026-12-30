#!/bin/bash
# Check the packaged and archived applications without starting the UI or
# requesting administrator privileges.
set -euo pipefail
cd "$(dirname "$0")/.."
version="$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' Resources/Info.plist)"
archive="MacSleep-$version-macOS.zip"
stage="$(mktemp -d "$PWD/.build/verify-archive.XXXXXXXX")"
trap 'rm -rf "$stage"' EXIT
(cd outputs && /usr/bin/shasum -a 256 -c "$archive.sha256")
/usr/bin/ditto -x -k "outputs/$archive" "$stage"
for app in "outputs/长明.app" "$stage/长明.app"; do
    contents="$app/Contents"
    /usr/bin/plutil -lint "$contents/Info.plist"
    [[ "$(/usr/libexec/PlistBuddy -c 'Print LSUIElement' "$contents/Info.plist")" == true ]]
    [[ -x "$contents/MacOS/MacSleep" && -s "$contents/Resources/AppIcon.icns" ]]
    if LC_ALL=C /usr/bin/grep -aFq "$PWD/" "$contents/MacOS/MacSleep"; then
        echo "Local build path in $app" >&2
        exit 1
    fi
    xcrun lipo "$contents/MacOS/MacSleep" -verify_arch arm64 x86_64
    /usr/bin/codesign --verify --all-architectures --deep --strict --verbose=2 "$app"
    cmp "$contents/Info.plist" Resources/Info.plist
    cmp "$contents/Resources/AppIcon.icns" Resources/AppIcon.icns
    for strings in Sources/SleepCore/Resources/{en,zh-Hans}.lproj/{Localizable,InfoPlist}.strings; do
        packaged="$contents/Resources/${strings#Sources/SleepCore/Resources/}"
        /usr/bin/plutil -lint "$packaged"
        cmp "$packaged" "$strings"
    done
done
cmp "outputs/长明.app/Contents/MacOS/MacSleep" "$stage/长明.app/Contents/MacOS/MacSleep"
"$stage/长明.app/Contents/MacOS/MacSleep" --diagnose
