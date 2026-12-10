#!/usr/bin/env bash
# Runs on the GitHub Actions runner while the emulator is already booted.
# Invoked as a single command by the workflow: bash scripts/emulator-run.sh
set -euo pipefail

APK="${APK_PATH:-Sherkati-1.0.0.apk}"
PKG="${PACKAGE_NAME:-com.dianaec.companyboard}"
WAIT="${RENDER_WAIT_SECONDS:-45}"

start=$(date +%s)
stamp() { echo "$1_s=$(( $(date +%s) - start ))  utc=$(date -u +%FT%TZ)" | tee -a timings.txt; }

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

echo "== dns check"
adb shell ping -c 1 -W 3 company-board.diana-ec.workers.dev 2>&1 | head -3 | tee -a timings.txt || true

echo "== installing $APK"
adb install -r -t "$APK" 2>&1 | tail -3 | tee -a timings.txt
stamp apk_installed

echo "== launching $PKG"
adb shell monkey -p "$PKG" -c android.intent.category.LAUNCHER 1 2>&1 | tail -2 | tee -a timings.txt
stamp app_launched
sleep "$WAIT"
adb exec-out screencap -p > screenshot-1.png
stamp screenshot_1

# A WebView that lost its first load can sit on a blank surface. Relaunch now
# that the network is definitely up, so "slow first paint" is distinguishable
# from "the first load failed and never retried".
echo "== relaunching $PKG with the network up"
adb shell am force-stop "$PKG" 2>&1 | tail -1 | tee -a timings.txt
sleep 2
adb shell monkey -p "$PKG" -c android.intent.category.LAUNCHER 1 2>&1 | tail -2 | tee -a timings.txt
stamp app_relaunched
sleep "$WAIT"
adb exec-out screencap -p > screenshot-2.png
stamp screenshot_2

adb shell dumpsys window 2>/dev/null | grep -E 'mCurrentFocus|mFocusedApp' | head -4 | tee -a timings.txt || true
adb logcat -d > logcat.txt 2>/dev/null || true
echo "--- webview and network log lines ---" | tee -a timings.txt
grep -iE 'chromium|webview|diana|net::|ERR_' logcat.txt 2>/dev/null | tail -20 | tee -a timings.txt || true
ls -l screenshot-1.png screenshot-2.png | tee -a timings.txt
