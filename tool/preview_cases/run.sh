#!/bin/bash
# Runs the app's preview player without the app. macOS only.
#   run.sh mac         on the Mac itself, with layers, filters and transitions
#   run.sh simulator   on an iPhone simulator, which only shows the clips
set -euo pipefail
cd "$(dirname "$0")/../.."
W=$(mktemp -d)
cp store/design/media/* "$W/"
log() { echo "[$(date +%T)] $*"; }
# A player that waits for ever must not take the whole log with it.
limit() {
  local most=$1; shift
  "$@" & local p=$!
  (sleep "$most"; echo "Too slow, stopped after $most s"; kill -9 $p) 2> /dev/null & local w=$!
  local r=0; wait $p || r=$?
  pkill -P $w 2> /dev/null || true; kill $w 2> /dev/null || true
  return $r
}
SOURCES=(ios/Runner/VideoExporter.swift ios/Runner/VideoComposer.swift ios/Runner/PreviewPlayer.swift tool/preview_cases/variants.swift tool/preview_cases/main.swift)
if [ "$1" = simulator ]; then
  S=(xcrun -sdk iphonesimulator swiftc -target "$(uname -m)-apple-ios16.0-simulator")
else
  # An iPhone program that runs on a Mac (Catalyst).
  SDK=$(xcrun -sdk macosx --show-sdk-path)
  S=(xcrun -sdk macosx swiftc -target "$(uname -m)-apple-ios16.0-macabi" -Fsystem "$SDK/System/iOSSupport/System/Library/Frameworks" -I "$SDK/System/iOSSupport/usr/lib/swift" -L "$SDK/System/iOSSupport/usr/lib/swift")
fi
ls -d /Applications/Xcode* || true
xcrun simctl list runtimes || true
log compiling
"${S[@]}" -emit-library -emit-module -module-name Flutter -o "$W/libFlutter.dylib" -emit-module-path "$W/Flutter.swiftmodule" tool/export_cases/FlutterStub.swift
"${S[@]}" -suppress-warnings -I "$W" -L "$W" -lFlutter -Xlinker -rpath -Xlinker "$W" -o "$W/preview_cases" "${SOURCES[@]}"
if [ "$1" = simulator ]; then
  UDID=$(xcrun simctl list devices available -j | python3 -c 'import json,sys; print(next(d["udid"] for r,l in json.load(sys.stdin)["devices"].items() if "iOS" in r for d in l if d["name"].startswith("iPhone")))')
  log starting the simulator
  xcrun simctl boot "$UDID" || true
  limit 360 xcrun simctl bootstatus "$UDID" -b > /dev/null
  log running
  limit 170 xcrun simctl spawn "$UDID" "$W/preview_cases" "$W"
else
  log running
  limit 100 "$W/preview_cases" "$W"
fi
