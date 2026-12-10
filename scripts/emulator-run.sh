#!/usr/bin/env bash
# Runs on the GitHub Actions runner while the emulator is already booted.
# The workflow calls it as a single command: bash scripts/emulator-run.sh
#
# Inputs (environment, all optional):
#   APK_PATH               APK committed in this repo          (Sherkati-1.0.0.apk)
#   APK_URL                https URL of an APK to download instead
#   PACKAGE_NAME           package to launch                   (com.dianaec.companyboard)
#   ACTIVITY_NAME          activity to launch, e.g. .MainActivity (empty = launcher activity)
#   RENDER_WAIT_SECONDS    wait after launch before frame 1     (45)
#   SHOT_COUNT             how many screenshots to take         (4)
#   SHOT_INTERVAL_SECONDS  seconds between screenshots          (10)
set -euo pipefail

APK_PATH="${APK_PATH:-Sherkati-1.0.0.apk}"
APK_URL="${APK_URL:-}"
PKG="${PACKAGE_NAME:-com.dianaec.companyboard}"
ACTIVITY="${ACTIVITY_NAME:-}"
WAIT="${RENDER_WAIT_SECONDS:-45}"
SHOTS="${SHOT_COUNT:-4}"
INTERVAL="${SHOT_INTERVAL_SECONDS:-10}"

start=$(date +%s)
stamp() { echo "$1_s=$(( $(date +%s) - start ))  utc=$(date -u +%FT%TZ)" | tee -a timings.txt; }
focus() { adb shell dumpsys window 2>/dev/null | grep -m1 mCurrentFocus | tr -d '\r'; }

: > timings.txt
{
  echo "android_release=$(adb shell getprop ro.build.version.release | tr -d '\r')"
  echo "android_sdk=$(adb shell getprop ro.build.version.sdk | tr -d '\r')"
  echo "device_model=$(adb shell getprop ro.product.model | tr -d '\r')"
} | tee -a timings.txt
stamp emulator_ready

# The AVD boots faster than its wifi comes up. Wait for real internet before
# launching, otherwise a WebView app opens straight into its offline screen.
adb shell svc wifi enable >/dev/null 2>&1 || true
echo "== waiting for emulator network"
for i in $(seq 1 45); do
  if adb shell ping -c 1 -W 1 8.8.8.8 >/dev/null 2>&1; then break; fi
  sleep 2
done
stamp network_up

# On a software-GPU runner the Pixel launcher goes unresponsive while the app
# renders and its "isn't responding" dialog lands on top of the screenshot.
# Disabling the launcher removes the overlay entirely; nothing here needs it.
adb shell pm disable-user --user 0 com.google.android.apps.nexuslauncher 2>&1 | tail -1 | tee -a timings.txt || true
adb shell am force-stop com.google.android.apps.nexuslauncher 2>&1 | tail -1 | tee -a timings.txt || true
stamp launcher_disabled

if [ -n "$APK_URL" ]; then
  echo "== downloading $APK_URL" | tee -a timings.txt
  curl -fsSL --retry 2 -o app-download.apk "$APK_URL"
  ls -l app-download.apk | tee -a timings.txt
  APK_PATH=app-download.apk
fi

echo "== installing $APK_PATH" | tee -a timings.txt
adb install -r -t "$APK_PATH" 2>&1 | tail -3 | tee -a timings.txt
stamp apk_installed

echo "== launching $PKG ${ACTIVITY:-(launcher activity)}" | tee -a timings.txt
if [ -n "$ACTIVITY" ]; then
  adb shell am start -W -n "$PKG/$ACTIVITY" 2>&1 | tail -4 | tee -a timings.txt
else
  adb shell monkey -p "$PKG" -c android.intent.category.LAUNCHER 1 2>&1 | tail -2 | tee -a timings.txt
fi
stamp app_launched

sleep "$WAIT"
stamp first_frame_wait_done

i=1
while [ "$i" -le "$SHOTS" ]; do
  n=$(printf '%02d' "$i")
  adb exec-out screencap -p > "shot-$n.png"
  echo "shot_$n at $(( $(date +%s) - start ))s  $(focus)" | tee -a timings.txt
  i=$((i + 1))
  sleep "$INTERVAL"
done
stamp shots_done

echo "== final focus: $(focus)" | tee -a timings.txt
adb logcat -d > logcat.txt 2>/dev/null || true
echo "--- chromium / network log lines ---" | tee -a timings.txt
grep -iE 'chromium|webview|net::|ERR_' logcat.txt 2>/dev/null | tail -15 | tee -a timings.txt || true
ls -l shot-*.png | tee -a timings.txt
