#!/usr/bin/env bash
# Runs on the GitHub Actions runner while the emulator is already booted.
# The emulator-runner action hands this file to the emulator's shell, so it
# must stay a single command (no multi-line script input in the workflow).
set -euo pipefail

APK="${APK_PATH:-Sherkati-1.0.0.apk}"
PKG="${PACKAGE_NAME:-com.dianaec.companyboard}"
WAIT="${RENDER_WAIT_SECONDS:-25}"

start=$(date +%s)
stamp() { echo "$1_s=$(( $(date +%s) - start ))  utc=$(date -u +%FT%TZ)" | tee -a timings.txt; }

: > timings.txt
{
  echo "android_release=$(adb shell getprop ro.build.version.release | tr -d '\r')"
  echo "android_sdk=$(adb shell getprop ro.build.version.sdk | tr -d '\r')"
  echo "device_model=$(adb shell getprop ro.product.model | tr -d '\r')"
} | tee -a timings.txt
stamp emulator_ready

echo "== installing $APK"
adb install -r -t "$APK" 2>&1 | tail -3 | tee -a timings.txt
stamp apk_installed

echo "== launching $PKG"
adb shell monkey -p "$PKG" -c android.intent.category.LAUNCHER 1 2>&1 | tail -3 | tee -a timings.txt
stamp app_launched

sleep "$WAIT"
adb exec-out screencap -p > screenshot-1.png
stamp screenshot_1

sleep 15
adb exec-out screencap -p > screenshot-2.png
stamp screenshot_2

adb shell dumpsys window 2>/dev/null | grep -E 'mCurrentFocus|mFocusedApp' | head -4 | tee -a timings.txt || true
adb logcat -d > logcat.txt 2>/dev/null || true
ls -l screenshot-1.png screenshot-2.png | tee -a timings.txt
