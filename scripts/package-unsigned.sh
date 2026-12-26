#!/bin/bash
# CIの場合はシミュレータの試験を通過した後にのみ呼ぶ。
set -euo pipefail
cd "$(dirname "$0")/.."
derived="$PWD/build/DerivedData"
options=(-project MopedMap.xcodeproj -scheme MopedMap -derivedDataPath "$derived")
xcodebuild "${options[@]}" -configuration Release -destination 'generic/platform=iOS' \
    CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO build
app="$derived/Build/Products/Release-iphoneos/MopedMap.app"
test "$(plutil -extract DTPlatformName raw "$app/Info.plist")" = iphoneos
test "$(plutil -extract UIBackgroundModes.0 raw "$app/Info.plist")" = location
xcrun lipo "$app/MopedMap" -verify_arch arm64
stage=$(mktemp -d "$PWD/build/ipa.XXXXXXXX")
trap 'rm -rf "$stage"' EXIT
mkdir "$stage/Payload"
ditto "$app" "$stage/Payload/MopedMap.app"
ditto -c -k --norsrc --keepParent "$stage/Payload" "$stage/MopedMap-unsigned.ipa"
unzip -tq "$stage/MopedMap-unsigned.ipa"
unzip -Z1 "$stage/MopedMap-unsigned.ipa" | grep -Fx 'Payload/MopedMap.app/MopedMap'
mv "$stage/MopedMap-unsigned.ipa" build/
