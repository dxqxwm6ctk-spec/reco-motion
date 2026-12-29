#!/bin/bash
# Builds the app with one integration test, runs it on an emulator and takes the screenshots it
# asks for. For a Linux build machine. TEST is engine, export or editor.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p shots media
export PATH="$ANDROID_HOME/platform-tools:$ANDROID_HOME/emulator:$ANDROID_HOME/cmdline-tools/latest/bin:$PATH"
sudo chmod 666 /dev/kvm
command -v ffmpeg > /dev/null || { sudo apt-get update -q; sudo apt-get install -yq ffmpeg > /dev/null; }

cp store/design/media/*.m4a media/
# Smaller, because the machine has no video chip and would only show how slow it is.
for f in store/design/media/scene*.mp4; do
  ffmpeg -v error -y -i "$f" -vf scale=540:960 -g 30 -c:v libx264 -pix_fmt yuv420p "media/$(basename "$f")"
done
ffmpeg -v error -y -f lavfi -i color=red:s=720x1280:r=30:d=3 -f lavfi -i sine=440:d=3 -c:v libx264 -pix_fmt yuv420p -c:a aac -shortest media/a.mp4
ffmpeg -v error -y -f lavfi -i color=blue:s=1280x720:r=30:d=3 -c:v libx264 -pix_fmt yuv420p media/b.mp4
ffmpeg -v error -y -f lavfi -i sine=880:d=10 -c:a aac media/m.m4a

D=/data/local/tmp/reco
ARGS="--dart-define=MEDIA_DIR=$D"
if [ "$TEST" = editor ]; then ARGS="$ARGS --dart-define=SHOTS=true"; fi
flutter pub get > /dev/null
flutter build apk --debug --target-platform android-x64 -t "integration_test/${TEST}_test.dart" $ARGS 2>&1 | tail -n 40

IMAGE="system-images;android-35;google_apis;x86_64"
# Stops here if the machine has not accepted the license of one of these.
sdkmanager "$IMAGE" emulator platform-tools < /dev/null | tail -n 15
# The two tools look in different folders unless they are told.
export ANDROID_AVD_HOME="$HOME/.android/avd"
mkdir -p "$ANDROID_AVD_HOME"
echo no | avdmanager create avd -n check -k "$IMAGE" -d pixel_5 --force
emulator -avd check -no-window -no-audio -no-boot-anim -no-snapshot -gpu swiftshader_indirect -memory 4096 -cores 4 > shots/emulator.log 2>&1 &
EMULATOR=$!
for _ in $(seq 150); do
  [ "$(timeout 10 adb shell getprop sys.boot_completed 2> /dev/null | tr -d '\r')" = 1 ] && break
  kill -0 $EMULATOR 2> /dev/null || { echo 'The emulator stopped'; tail -n 20 shots/emulator.log; exit 1; }
  sleep 2
done
[ "$(timeout 10 adb shell getprop sys.boot_completed | tr -d '\r')" = 1 ] || { echo 'The emulator did not start in time'; tail -n 20 shots/emulator.log; exit 1; }
adb shell mkdir -p $D
adb push media/. $D/ > /dev/null
adb shell chmod -R 777 $D
adb logcat -c || true
# The test installs the app itself, so the microphone can only be allowed after that.
(until adb shell pm grant com.alhasan.recomotion android.permission.RECORD_AUDIO > /dev/null 2>&1; do sleep 1; done) &

# The screenshots are taken from the lines the test prints.
set +e
timeout 1200 flutter test -r expanded "integration_test/${TEST}_test.dart" -d emulator-5554 $ARGS 2>&1 | while IFS= read -r line; do
  echo "$line"
  case "$line" in
    *"ENGINE FILE "*) adb exec-out run-as com.alhasan.recomotion cat "${line##*ENGINE FILE }" < /dev/null > shots/export.mp4 ;;
    *"SHOT "*) sleep 1; adb exec-out screencap -p < /dev/null > "shots/${line##*SHOT }.png" ;;
  esac
done | tee shots/test.log
RESULT=${PIPESTATUS[0]}
adb logcat -d > shots/logcat.txt
adb emu kill
set -e
if [ "$TEST" = engine ] && [ "$RESULT" = 0 ]; then bash tool/check_preview.sh shots; fi
exit "$RESULT"
