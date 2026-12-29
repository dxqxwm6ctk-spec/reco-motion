#!/bin/bash
# Compares the screenshots of engine_test.dart with each other and with the exported video.
# The numbers are where the video is on the 1080 x 2340 screen of the emulator's Pixel 5.
#   tool/check_preview.sh shots
set -euo pipefail
cd "$1"
BAD=0
report() { # name, value, condition
  if awk "BEGIN { exit !($2 $3) }"; then echo "OK   $1: $2"; else echo "FAIL $1: $2, wanted $3"; BAD=1; fi
}
alike() { # two inputs, both already the size of the screenshot's video
  ffmpeg -hide_banner "${@:1:$(($# - 1))}" -lavfi "${!#}" -f null - 2>&1 | sed -n 's/.*All:\([0-9.]*\).*/\1/p' | tail -n 1
}
PART=crop=500:860:290:340

# The same moment has to look the same after scrubbing, an edit that was undone, and an export.
for n in scrubbed light after-export; do
  report "$n is like at-1.8" "$(alike -i at-1.8.png -i $n.png "[0]$PART[a];[1]$PART[b];[a][b]ssim")" '> 0.92'
done
# The export has to look like the preview.
for t in 1.0 1.8 4.0 5.5; do
  report "export at $t is like the preview" \
    "$(alike -i at-$t.png -ss $t -i export.mp4 "[0]$PART[a];[1]trim=end_frame=1,scale=568:1010,crop=500:860:34:66[b];[a][b]ssim")" '> 0.9'
done
# The edit makes the clip gray. This part of it has no layer on it.
GRAY=$(ffmpeg -hide_banner -i edited.png -vf "crop=140:200:660:1040,format=yuv444p,signalstats,metadata=print:file=-" -f null - 2> /dev/null | sed -n 's/.*SATAVG=//p')
report 'the edited clip is gray' "$GRAY" '< 4'
exit $BAD
