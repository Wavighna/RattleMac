#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
out="${1:-$PWD/.build}"
mkdir -p "$out"
out=$(cd "$out" && pwd)
stage=$(mktemp -d "$out/stage.XXXXXX")
app="$stage/Rattle.app"
mkdir -p "$app/Contents/"{MacOS,Resources}
cp Info.plist "$app/Contents/"
cp Sources/Rattle/Resources/sleep_guard.js "$app/Contents/Resources/"
if [[ -f AppIcon.icns ]]; then cp AppIcon.icns "$app/Contents/Resources/"; fi
xcrun swiftc -O -whole-module-optimization -swift-version 5 -target "$(uname -m)-apple-macosx14.0" -parse-as-library Sources/Rattle/*.swift -o "$app/Contents/MacOS/Rattle"
codesign --force --sign - --options runtime --entitlements Rattle.entitlements "$app"
codesign --verify --strict "$app"
if [[ -d "$out/Rattle.app" ]]; then
    ditto "$app" "$out/Rattle.app"
    /usr/bin/trash "$stage"
else
    mv "$app" "$out/Rattle.app"
    rmdir "$stage"
fi
codesign --verify --strict "$out/Rattle.app"
echo "$out/Rattle.app"
