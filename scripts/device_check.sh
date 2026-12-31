#!/usr/bin/env bash
# Deterministic device check for التحكم: no model, no agent. Enables the accessibility service,
# launches the app, types one command, and photographs what actually happened.
set -uo pipefail
APK=${1:?apk path}
OUT=${2:-out}
mkdir -p "$OUT"

adb wait-for-device
adb shell settings put global window_animation_scale 0 || true

echo "== installed version =="
adb shell dumpsys package app.tahakom 2>/dev/null | grep -m1 versionName > "$OUT/00_version.txt" || true

echo "== install =="
adb install -r "$APK" || { echo "install failed"; exit 1; }

echo "== enable the accessibility service the way a user's toggle does =="
adb shell settings put secure enabled_accessibility_services app.tahakom/app.tahakom.AgentService
adb shell settings put secure accessibility_enabled 1
adb shell settings get secure enabled_accessibility_services > "$OUT/01_enabled_services.txt"
cat "$OUT/01_enabled_services.txt"

echo "== launch =="
adb shell am force-stop app.tahakom
adb shell monkey -p app.tahakom -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1
sleep 12
adb exec-out screencap -p > "$OUT/02_after_launch.png"
adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1
adb pull /sdcard/ui.xml "$OUT/03_ui.xml" >/dev/null 2>&1

BOX=$(python3 - "$OUT/03_ui.xml" <<'PY'
import re, sys
try:
    xml = open(sys.argv[1], encoding='utf-8').read()
except Exception:
    sys.exit(0)
for m in re.finditer(r'<node[^>]*class="android\.widget\.EditText"[^>]*bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', xml):
    x1, y1, x2, y2 = map(int, m.groups())
    print((x1 + x2) // 2, (y1 + y2) // 2)
    break
PY
)
echo "edit box centre: ${BOX:-not found}" | tee "$OUT/04_input_box.txt"

if [ -n "${BOX:-}" ]; then
  CX=$(echo "$BOX" | cut -d' ' -f1)
  CY=$(echo "$BOX" | cut -d' ' -f2)
  adb shell input tap "$CX" "$CY"
  sleep 2
  adb shell input text "open%s settings"
  sleep 2
  adb exec-out screencap -p > "$OUT/05_typed.png"
  adb shell input keyevent 66
fi

echo "== accessibility diagnostics right after launch =="
adb shell settings get secure enabled_accessibility_services > "$OUT/10_after_setting.txt" 2>&1 || true
adb shell dumpsys accessibility > "$OUT/11_accessibility.txt" 2>/dev/null || true
adb logcat -d -v time > "$OUT/12_full_logcat.txt" 2>/dev/null || true
grep -iE "accessibilityservice|enabledAccessibility|crash|FATAL|died|disable" "$OUT/12_full_logcat.txt" | tail -30 > "$OUT/13_diag.txt" || true

echo "== wait for the app to drive the phone =="
sleep 30
adb exec-out screencap -p > "$OUT/06_result.png"
adb shell dumpsys window 2>/dev/null | grep -E "mCurrentFocus|mFocusedApp" > "$OUT/07_focus.txt" || true
adb shell dumpsys activity activities 2>/dev/null | grep -m2 "topResumedActivity\|mResumedActivity" >> "$OUT/07_focus.txt" || true
cat "$OUT/07_focus.txt"

echo "== app logcat =="
PID=$(adb shell pidof app.tahakom 2>/dev/null | tr -d '\r')
if [ -n "${PID:-}" ]; then adb logcat -d --pid="$PID" > "$OUT/09_logcat_pid.txt" 2>/dev/null || true; fi
grep -i "controls:" "$OUT/09_logcat_pid.txt" 2>/dev/null | tail -5 || true

echo "== the app's own log =="
adb shell run-as app.tahakom cat files/phonedive.log 2>/dev/null | tail -120 > "$OUT/08_app_log.txt" || true
if [ ! -s "$OUT/08_app_log.txt" ]; then
  adb logcat -d -t 400 > "$OUT/08_logcat.txt" || true
fi
tail -40 "$OUT/08_app_log.txt" 2>/dev/null || true

echo "== done =="
