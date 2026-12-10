#!/usr/bin/env bash
# Drives the live RENZO APK on the emulator: home -> Settings -> replay the
# first-run tour -> tour's location step -> "open location settings" button,
# screenshotting each step and the screen the button opens.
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
sleep 30

focus() { adb shell dumpsys window 2>/dev/null | grep -m1 mCurrentFocus | tee -a timings.txt; }
dump() { adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1 || true; adb shell cat /sdcard/ui.xml > "$1" 2>/dev/null || true; }

tap_text() {
  needle="$1"
  dump ui-tmp.xml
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
        if len(m)==4 and (int(m[2])-int(m[0]))>0:
            print((int(m[0])+int(m[2]))//2, (int(m[1])+int(m[3]))//2)
            break
PYEOF
)
  if [ -z "$xy" ]; then echo "NOT_FOUND: $needle" | tee -a timings.txt; return 1; fi
  echo "TAP: $needle at $xy" | tee -a timings.txt
  adb shell input tap $xy
  return 0
}

snap() { adb exec-out screencap -p > "shot-$1.png"; dump "ui-$1.xml"; focus; }

snap 01-home
tap_text "الإعدادات" || adb shell input tap 90 239
sleep 8
snap 02-settings

tap_text "إعادة الجولة التعريفية" || { adb shell input swipe 540 1900 540 1100 400; sleep 2; tap_text "إعادة الجولة التعريفية"; }
sleep 12
snap 03-tour

tap_text "حدد موقعي"
sleep 8
snap 04-gms
# Play services puts its own "turn on device location" dialog in front; dismiss it
# so the app's own error state and its settings button can render.
tap_text "No thanks" || true
sleep 6
snap 05-locerror
if ! tap_text "افتح إعدادات الموقع"; then
  adb shell input swipe 540 1800 540 1000 400
  sleep 2
  tap_text "افتح إعدادات الموقع" || true
fi
sleep 8
snap 06-opened
adb exec-out screencap -p > shot-06-settings.png
focus

adb logcat -d > logcat.txt 2>/dev/null || true
ls -l shot-*.png | tee -a timings.txt
