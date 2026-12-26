#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
if [[ $# -gt 1 || ( $# -eq 1 && $1 != --ipa ) ]]; then
    echo '使い方: bash scripts/build-ios.sh [--ipa]' >&2
    exit 2
fi

xcodebuild -version
plutil -lint Config/Info.plist
swift test --package-path Packages/MopedCore
derived="$PWD/build/DerivedData"
options=(-project MopedMap.xcodeproj -scheme MopedMap -derivedDataPath "$derived")
xcodebuild "${options[@]}" -configuration Debug -destination 'generic/platform=iOS Simulator' \
    ONLY_ACTIVE_ARCH=NO CODE_SIGNING_ALLOWED=NO build

if [[ ${1:-} == --ipa ]]; then
    bash scripts/package-unsigned.sh
fi
