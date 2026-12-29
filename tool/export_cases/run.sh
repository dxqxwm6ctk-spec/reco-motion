#!/bin/bash
# Compiles the app's exporter without Flutter and runs it on clips like an iPhone's. macOS only.
set -euo pipefail
cd "$(dirname "$0")/../.."
W=$(mktemp -d)
command -v ffmpeg > /dev/null || brew install ffmpeg
S="-f lavfi -i testsrc2=s=1920x1080:r=29.97:d=3.7 -f lavfi -i sine=440:r=48000:d=3.7"
ffmpeg -v error -y $S -c:v libx264 -pix_fmt yuv420p -c:a aac "$W/h264.mp4"
ffmpeg -v error -y $S -c:v libx265 -x265-params log-level=error -tag:v hvc1 -pix_fmt yuv420p -c:a aac "$W/hevc.mov"
ffmpeg -v error -y $S -c:v libx265 -tag:v hvc1 -pix_fmt yuv420p10le -color_primaries bt2020 -color_trc arib-std-b67 -colorspace bt2020nc \
  -x265-params log-level=error:colorprim=bt2020:transfer=arib-std-b67:colormatrix=bt2020nc -c:a aac "$W/flat.mov"
ffmpeg -v error -y -display_rotation 270 -i "$W/flat.mov" -c copy "$W/hdr.mov"
ffmpeg -v error -y -i "$W/hevc.mov" -t 2.9 -vn -c:a aac "$W/s.m4a"
ffmpeg -v error -y -i "$W/hevc.mov" -i "$W/s.m4a" -map 0:v -map 1:a -c copy "$W/shortsound.mov"
ffmpeg -v error -y -f lavfi -i sine=880:r=44100:d=30 "$W/music.mp3"
swiftc -emit-library -emit-module -module-name Flutter -o "$W/libFlutter.dylib" -emit-module-path "$W/Flutter.swiftmodule" tool/export_cases/FlutterStub.swift
swiftc -O -whole-module-optimization -I "$W" -L "$W" -lFlutter -Xlinker -rpath -Xlinker "$W" -o "$W/export_cases" ios/Runner/VideoExporter.swift ios/Runner/VideoComposer.swift tool/export_cases/main.swift
"$W/export_cases" "$W"
