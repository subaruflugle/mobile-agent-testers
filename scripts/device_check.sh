#!/usr/bin/env bash
# Deterministic device check for التحكم: no model, no agent.
# It turns the accessibility service on the way a person does (through the Settings UI), launches the app,
# types one command, and photographs what actually happened.
set -uo pipefail
APK=${1:?apk path}
OUT=${2:-out}
mkdir -p "$OUT"

ui_dump() { # $1 = output file
  adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1
  adb pull /sdcard/ui.xml "$1" >/dev/null 2>&1
}

tap_text() { # $1 = python regex over text/content-desc, $2 = label for the log
  ui_dump "$OUT/tmp_ui.xml"
  local xy
  xy=$(python3 - "$OUT/tmp_ui.xml" "$1" <<'PY'
import re, sys
try:
    xml = open(sys.argv[1], encoding='utf-8').read()
except Exception:
    sys.exit(0)
pat = re.compile(sys.argv[2], re.I)
for m in re.finditer(r'<node[^>]*>', xml):
    tag = m.group(0)
    t = re.search(r'text="([^"]*)"', tag)
    d = re.search(r'content-desc="([^"]*)"', tag)
    label = ((t.group(1) if t else '') + ' ' + (d.group(1) if d else '')).strip()
    if label and pat.search(label):
        b = re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', tag)
        if b:
            x1, y1, x2, y2 = map(int, b.groups())
            if x2 > x1 and y2 > y1:
                print((x1 + x2) // 2, (y1 + y2) // 2)
                break
PY
)
  if [ -n "${xy:-}" ]; then
    echo "tap $2 at $xy" >> "$OUT/actions.txt"
    adb shell input tap $xy
    return 0
  fi
  echo "not found: $2" >> "$OUT/actions.txt"
  return 1
}

adb wait-for-device
adb shell settings put global window_animation_scale 0 || true

echo "== install =="
adb install -r "$APK" || { echo "install failed"; exit 1; }
adb shell dumpsys package app.tahakom 2>/dev/null | grep -m1 versionName > "$OUT/00_version.txt" || true
# grant the microphone so the last setup step is satisfied without a dialog
adb shell pm grant app.tahakom android.permission.RECORD_AUDIO 2>/dev/null || true

echo "== enable the service directly (no force-stop afterwards) =="
adb shell settings put secure enabled_accessibility_services app.tahakom/app.tahakom.AgentService
adb shell settings put secure accessibility_enabled 1
sleep 2
adb shell settings get secure enabled_accessibility_services > "$OUT/19_enabled_direct.txt" 2>&1 || true
cat "$OUT/19_enabled_direct.txt"

echo "== open the accessibility settings and switch التحكم on like a person =="
adb shell am start -a android.settings.ACCESSIBILITY_SETTINGS >/dev/null 2>&1
sleep 4
adb exec-out screencap -p > "$OUT/20_a11y_list.png"
# the app sits under "Downloaded apps", below the fold
for i in 1 2 3 4; do
  if tap_text 'التحكم|Tahakom' "app row (scroll $i)"; then break; fi
  adb shell input swipe 540 1800 540 700 300
  sleep 2
done
adb exec-out screencap -p > "$OUT/20b_a11y_scrolled.png"
sleep 3
adb exec-out screencap -p > "$OUT/21_a11y_detail.png"
# the switch on the detail page: a checkable node
ui_dump "$OUT/22_detail.xml"
SW=$(python3 - "$OUT/22_detail.xml" <<'PY'
import re, sys
try:
    xml = open(sys.argv[1], encoding='utf-8').read()
except Exception:
    sys.exit(0)
best = None
for m in re.finditer(r'<node[^>]*>', xml):
    tag = m.group(0)
    if 'checkable="true"' not in tag and 'class="android.widget.Switch"' not in tag:
        continue
    b = re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', tag)
    if not b:
        continue
    x1, y1, x2, y2 = map(int, b.groups())
    if x2 > x1 and y2 > y1:
        print((x1 + x2) // 2, (y1 + y2) // 2)
        break
PY
)
if [ -n "${SW:-}" ]; then
  echo "tap switch at $SW" >> "$OUT/actions.txt"
  adb shell input tap $SW
  sleep 2
  adb exec-out screencap -p > "$OUT/23_after_switch.png"
  # the confirmation dialog
  tap_text '^Allow$|^سماح$|^OK$' 'dialog allow' || true
  sleep 2
fi
adb shell settings get secure enabled_accessibility_services > "$OUT/24_enabled_after_ui.txt" 2>&1 || true
adb shell dumpsys accessibility > "$OUT/25_dumpsys.txt" 2>/dev/null || true
adb shell input keyevent 4 || true
sleep 1

echo "== launch the app =="
# NOTE: never force-stop here. Force-stopping a package makes Android disable its accessibility
# service, which is exactly what made this check report a dead service on every earlier run.
adb shell am start -W -n app.tahakom/app.tahakom.MainActivity >/dev/null 2>&1
sleep 14
adb exec-out screencap -p > "$OUT/30_app_after_launch.png"
ui_dump "$OUT/31_app_ui.xml"

BOX=$(python3 - "$OUT/31_app_ui.xml" <<'PY'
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
echo "edit box centre: ${BOX:-not found}" | tee "$OUT/32_input_box.txt"

if [ -n "${BOX:-}" ]; then
  adb shell input tap $BOX
  sleep 2
  adb shell input text "turn%son%sdark%smode"
  sleep 2
  adb exec-out screencap -p > "$OUT/33_typed.png"
  adb shell input keyevent 66
  sleep 2
  adb exec-out screencap -p > "$OUT/34_sent.png"
  # if Enter only added a line, press the send button
  ui_dump "$OUT/35_after_enter.xml"
  SEND=$(python3 - "$OUT/35_after_enter.xml" <<'PY2'
import re, sys
try: xml=open(sys.argv[1],encoding='utf-8').read()
except Exception: sys.exit(0)
for m in re.finditer(r'<node[^>]*>', xml):
    tag=m.group(0)
    d=re.search(r'content-desc="([^"]*)"', tag)
    if d and d.group(1).strip() in ('Run','تشغيل','Send','إرسال'):
        b=re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', tag)
        if b:
            x1,y1,x2,y2=map(int,b.groups()); print((x1+x2)//2,(y1+y2)//2); break
PY2
)
  if [ -n "${SEND:-}" ]; then echo "tap send at $SEND" >> "$OUT/actions.txt"; adb shell input tap $SEND; fi
fi

echo "== wait for the app to drive the phone =="
sleep 35
adb exec-out screencap -p > "$OUT/40_result.png"
adb shell dumpsys window 2>/dev/null | grep -E "mCurrentFocus|mFocusedApp" > "$OUT/41_focus.txt" || true
cat "$OUT/41_focus.txt"

PID=$(adb shell pidof app.tahakom 2>/dev/null | tr -d '\r')
if [ -n "${PID:-}" ]; then adb logcat -d --pid="$PID" > "$OUT/42_app_logcat.txt" 2>/dev/null || true; fi
grep -i "controls:\|service connected\|task \|turn \|skip:" "$OUT/42_app_logcat.txt" 2>/dev/null | tail -30 || true
adb shell run-as app.tahakom cat files/phonedive.log 2>/dev/null | tail -80 > "$OUT/43_app_file_log.txt" || true

echo "== done =="
