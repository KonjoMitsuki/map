#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
derived="$PWD/build/DerivedData"
app="$derived/Build/Products/Debug-iphonesimulator/MopedMap.app"
test -d "$app"
# このCIジョブ専用の既存シミュレータを使用。個人端末や既存データは消去しない。
id=$(xcrun simctl list devices available -j | python3 -c 'import json,sys
devices=json.load(sys.stdin)["devices"]
ids=[d["udid"] for runtime, ds in devices.items() if ".iOS-" in runtime for d in ds if d["isAvailable"] and d["name"].startswith("iPhone")]
if not ids: sys.exit("No available iPhone simulator")
print(ids[0])')
xcrun simctl bootstatus "$id" -b
xcrun simctl install "$id" "$app"
xcrun simctl privacy "$id" grant location org.example.MopedMap
xcrun simctl location "$id" set 0,0
test_scope=MopedMapUITests
if [[ ${1:-} == pan ]]; then test_scope=MopedMapUITests/PhaseOneTests/testM03M06ManualPanRestoresPinScreenPositionAfterRelaunch; fi
if [[ ${1:-} == mode ]]; then test_scope=MopedMapUITests/PhaseTwoTests/testE04ClassifyFinishedTripAndRestoreLayerFilter; fi
xcodebuild -project MopedMap.xcodeproj -scheme MopedMap -derivedDataPath "$derived" \
    -configuration Debug -destination "platform=iOS Simulator,id=$id" \
    -parallel-testing-enabled NO "-only-testing:$test_scope" \
    -resultBundlePath "$PWD/build/phase0.xcresult" CODE_SIGNING_ALLOWED=NO test
