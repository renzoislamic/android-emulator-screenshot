#!/usr/bin/env bash
# Drives the live RENZO APK on the emulator: first-run location step, then the
# "open location settings" button, then screenshots the screen it opens.
set -x
PKG=com.renzo.islamic
APK_URL=https://renzo-copy.pages.dev/Renzo.apk
: > timings.txt

adb shell svc wifi enable >/dev/null 2>&1 || true
for i in $(seq 1 45); do
  if adb shell ping -c 1 -W 1 8.8.8.8 >/dev/null 2>&1; then break; fi
  sleep 2
done
adb shell pm disable-user --user 0 com.google.android.apps.nexuslauncher >/dev/null 2>&1 || true
adb shell am force-stop com.google.android.apps.nexuslauncher >/dev/null 2>&1 || true

curl -fsSL --retry 2 -o app.apk "$APK_URL"
ls -l app.apk | tee -a timings.txt
adb install -r -t app.apk 2>&1 | tail -3 | tee -a timings.txt
adb shell pm grant $PKG android.permission.ACCESS_FINE_LOCATION 2>&1 | tee -a timings.txt || true
adb shell pm grant $PKG android.permission.ACCESS_COARSE_LOCATION 2>&1 | tee -a timings.txt || true
adb shell pm grant $PKG android.permission.POST_NOTIFICATIONS 2>&1 | tee -a timings.txt || true
adb shell settings put secure location_mode 0 2>&1 | tee -a timings.txt || true
adb shell am start -W -n $PKG/.MainActivity 2>&1 | tail -3 | tee -a timings.txt
sleep 35

adb exec-out screencap -p > shot-01-launch.png
adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1 || true
adb shell cat /sdcard/ui.xml > ui-01.xml 2>/dev/null || true
adb shell dumpsys window 2>/dev/null | grep -m1 mCurrentFocus | tee -a timings.txt

tap_text() {
  needle="$1"
  adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1 || true
  adb shell cat /sdcard/ui.xml > ui-tmp.xml 2>/dev/null || true
  xy=$(python3 - "$needle" <<'PYEOF'
import re,sys
import xml.etree.ElementTree as ET
needle=sys.argv[1]
try:
    root=ET.parse('ui-tmp.xml').getroot()
except Exception:
    sys.exit(0)
for n in root.iter('node'):
    txt=(n.get('text') or '')+' '+(n.get('content-desc') or '')
    if needle in txt:
        m=re.findall(r'-?\d+', n.get('bounds') or '')
        if len(m)==4:
            print((int(m[0])+int(m[2]))//2, (int(m[1])+int(m[3]))//2)
            break
PYEOF
)
  if [ -z "$xy" ]; then echo "NOT_FOUND: $needle" | tee -a timings.txt; return 1; fi
  echo "TAP: $needle at $xy" | tee -a timings.txt
  adb shell input tap $xy
  return 0
}

step() {
  n="$1"; label="$2"; pause="$3"
  echo "== step $n: $label" | tee -a timings.txt
  tap_text "$label" || true
  sleep "$pause"
  adb exec-out screencap -p > "shot-$n.png"
  adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1 || true
  adb shell cat /sdcard/ui.xml > "ui-$n.xml" 2>/dev/null || true
  adb shell dumpsys window 2>/dev/null | grep -m1 mCurrentFocus | tee -a timings.txt
}

step 02 "تخطي دلوقتي" 10
step 03 "مش دلوقتي" 8
step 04 "حدد موقعي" 22
step 05 "افتح إعدادات الموقع" 10
adb exec-out screencap -p > shot-06-settings.png
adb shell dumpsys window 2>/dev/null | grep -m1 mCurrentFocus | tee -a timings.txt
adb logcat -d > logcat.txt 2>/dev/null || true
ls -l shot-*.png | tee -a timings.txt
