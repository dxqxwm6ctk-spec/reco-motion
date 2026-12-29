#!/bin/bash
# Runs the app's preview player without the app on an iPhone simulator. macOS only.
set -euo pipefail
cd "$(dirname "$0")/../.."
W=$(mktemp -d)
cp store/design/media/* "$W/"
UDID=$(xcrun simctl list devices available -j | python3 -c 'import json,sys; print(next(d["udid"] for r,l in json.load(sys.stdin)["devices"].items() if "iOS" in r for d in l if d["name"].startswith("iPhone")))')
xcrun simctl boot "$UDID" || true
S=(xcrun -sdk iphonesimulator swiftc -target "$(uname -m)-apple-ios16.0-simulator" -swift-version 5)
"${S[@]}" -emit-library -emit-module -module-name Flutter -o "$W/libFlutter.dylib" -emit-module-path "$W/Flutter.swiftmodule" tool/export_cases/FlutterStub.swift
"${S[@]}" -O -whole-module-optimization -I "$W" -L "$W" -lFlutter -Xlinker -rpath -Xlinker "$W" -o "$W/preview_cases" \
  ios/Runner/VideoExporter.swift ios/Runner/VideoComposer.swift ios/Runner/PreviewPlayer.swift tool/preview_cases/variants.swift tool/preview_cases/main.swift 2>&1 | grep -E "error:" || true
test -x "$W/preview_cases"
# The same variants on the Mac itself, to tell the simulator's faults from ours.
mkdir "$W/mac"
swiftc -emit-library -emit-module -module-name Flutter -o "$W/mac/libFlutter.dylib" -emit-module-path "$W/mac/Flutter.swiftmodule" tool/export_cases/FlutterStub.swift
swiftc -I "$W/mac" -L "$W/mac" -lFlutter -Xlinker -rpath -Xlinker "$W/mac" -o "$W/mac/cases" \
  ios/Runner/VideoExporter.swift ios/Runner/VideoComposer.swift tool/preview_cases/variants.swift tool/preview_cases/main.swift 2>&1 | grep -E "error:" || true
echo '== on the Mac'
"$W/mac/cases" "$W"
echo '== on the simulator'
xcrun simctl bootstatus "$UDID" -b > /dev/null
xcrun simctl spawn "$UDID" "$W/preview_cases" "$W" &
P=$!
(sleep 150; echo 'Too slow, stopped'; top -l 2 -n 8 -o cpu -stats pid,command,cpu,mem | tail -n 9; kill $P) &
wait $P
