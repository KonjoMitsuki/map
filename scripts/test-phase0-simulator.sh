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
if [[ ${1:-} == files ]]; then test_scope=MopedMapUITests/PhaseTwoTests/testS02FilesExportAndReimportSameBackup; fi
if [[ ${1:-} == phase2 ]]; then test_scope=MopedMapUITests/PhaseTwoTests; fi
xcodebuild -project MopedMap.xcodeproj -scheme MopedMap -derivedDataPath "$derived" \
    -configuration Debug -destination "platform=iOS Simulator,id=$id" \
    -parallel-testing-enabled NO "-only-testing:$test_scope" \
    -resultBundlePath "$PWD/build/phase0.xcresult" CODE_SIGNING_ALLOWED=NO test


# ここで調べるのはこのジョブのクリーンなシミュレータの合成履歴のみ。時刻・位置や本文はログに出さない。
if [[ ${1:-} == mode || ${1:-} == phase2 ]]; then
    data=$(xcrun simctl get_app_container "$id" org.example.MopedMap data)
    python3 - "$data" <<'PYMODE'
import json, pathlib, plistlib, sqlite3, sys
root = pathlib.Path(sys.argv[1])
db = root / "Library/Application Support/MopedMap/journal.sqlite"
with sqlite3.connect(db.as_uri() + "?mode=ro", uri=True) as connection:
    assert connection.execute("SELECT count(*) FROM trips WHERE json_extract(body,'$.travelMode')='bicycle'").fetchone()[0] >= 1, "移動手段のSQLite保存を確認できない"
with (root / "Library/Preferences/org.example.MopedMap.plist").open("rb") as f:
    assert json.loads(plistlib.load(f)["mapSettings"])["travelFilter"] == "bicycle", "再起動後の表示フィルターが一致しない"
print("E04: 手動登録した履歴と地図フィルターの再起動後の保存を確認")
PYMODE
fi
