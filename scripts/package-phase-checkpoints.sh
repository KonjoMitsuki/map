#!/bin/bash
# Public CI only, app sources at the requested immutable checkpoints. No signing or uploading here.
set -euo pipefail
cd "$(dirname "$0")/.."
root=$PWD
phase=${1:?phase 0..4}
case "$phase" in
  0) sha=342f95e3c1b2743486170dd67adffb38b8222259897afff434c6f25164be4172 ;;
  1) sha=6183f5dc3e21046c1861fad3b5bf41e441f35450a702e96ebff5a46d803ddd33 ;;
  2) sha=6f200a7bdd8f554c22fcd726eebcee3f6fdf9961aaa16140691b144bb63c142d ;;
  3) sha=34a2a70dc7b879404332d2a3070e3b23b969162835d54d8fe514cacc70ba6f2d ;;
  4) sha=8440bb599e9540880a0a78028205378f466f502ccb34d21f4246446d34ccc35f ;;
  *) echo "Unknown phase"; exit 2 ;;
esac
[[ "$(git rev-parse "$sha^{commit}")" == "$sha" ]]
temp=$(mktemp -d "${RUNNER_TEMP:-/tmp}/moped-phases.XXXXXXXX")
checkout="$temp/source"
cleanup() { git -C "$root" worktree remove --force "$checkout" 2>/dev/null || true; }
trap cleanup EXIT
git worktree add --detach "$checkout" "$sha"
[[ "$(git -C "$checkout" rev-parse HEAD)" == "$sha" ]]
out="$root/build/phases/Phase$phase"
mkdir -p "$out"
(
  cd "$checkout"
  swift test --package-path Packages/MopedCore
  bash scripts/package-unsigned.sh
  product=build/DerivedData/Build/Products/Release-iphoneos/MopedMap.app
  [[ $(plutil -extract CFBundleIdentifier raw "$product/Info.plist") == org.example.MopedMap ]]
  [[ $(plutil -extract CFBundleShortVersionString raw "$product/Info.plist") == 0.0.0 ]]
  [[ $(plutil -extract CFBundleVersion raw "$product/Info.plist") == 1 ]]
  cp build/MopedMap-unsigned.ipa "$out/MopedMap-Phase$phase-${sha:0:7}-unsigned.ipa"
)
cd "$out"
shasum -a 256 "MopedMap-Phase$phase-${sha:0:7}-unsigned.ipa" > SHA256SUMS.txt
shasum -a 256 -c SHA256SUMS.txt
printf 'Phase %s\nSource commit: %s\nBundle ID: org.example.MopedMap\nVersion: 0.0.0 (1)\nTarget: iPhone arm64. Unsigned; device installation and re-signing unverified.\n' "$phase" "$sha" > SOURCE.txt
