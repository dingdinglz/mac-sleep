#!/bin/bash
# Build a self-contained, ad-hoc signed macOS application. No network or
# developer account is needed. No system settings are touched by this script.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build outputs
stage="$(mktemp -d "$PWD/.build/package.XXXXXXXX")"
trap 'rm -rf "$stage"' EXIT
app="$stage/长明.app"
contents="$app/Contents"
version="$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' Resources/Info.plist)"
archive="MacSleep-$version-macOS.zip"
mkdir -p "$contents/MacOS" "$contents/Resources"
cp Resources/Info.plist "$contents/"
cp Resources/AppIcon.icns "$contents/Resources/"
cp -R Sources/SleepCore/Resources/*.lproj "$contents/Resources/"
/usr/bin/plutil -lint "$contents/Info.plist"

for arch in arm64 x86_64; do
    # Use the main bundle for translations and omit local paths from the debug map.
    xcrun swift build --product MacSleep -c release --arch "$arch" -Xswiftc -DMACSLEEP_APP -Xswiftc -gnone
    bin="$(xcrun swift build --show-bin-path -c release --arch "$arch")/MacSleep"
    cp "$bin" "$stage/MacSleep-$arch"
done
xcrun lipo -create "$stage/MacSleep-arm64" "$stage/MacSleep-x86_64" -output "$contents/MacOS/MacSleep"
xcrun lipo "$contents/MacOS/MacSleep" -verify_arch arm64 x86_64
/usr/bin/codesign --force --sign - --options runtime --timestamp=none "$app"
/usr/bin/codesign --verify --deep --strict --verbose=2 "$app"
/usr/bin/ditto -c -k --keepParent --norsrc "$app" "$stage/$archive"
if [[ -e outputs/长明.app ]]; then
    oldID="$(/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' outputs/长明.app/Contents/Info.plist)"
    [[ "$oldID" == "io.github.dingdinglz.MacSleep" && ! -L outputs/长明.app ]] || exit 1
    mv outputs/长明.app "$stage/previous.app"
fi
mv "$app" outputs/
mv "$stage/$archive" outputs/
(cd outputs && /usr/bin/shasum -a 256 "$archive" > "$archive.sha256")
echo "Built $PWD/outputs/长明.app"
echo "Archive $PWD/outputs/$archive"
