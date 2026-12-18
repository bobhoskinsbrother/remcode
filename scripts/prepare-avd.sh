#!/usr/bin/env bash
set -euo pipefail
serial="$1"
adb() { command adb -s "$serial" "$@"; }
adb emu avd name | tr -d '\r' | grep -Ex 'remcode-api(31|35)-phone' >/dev/null
locked() { adb shell dumpsys window | grep 'isKeyguardShowing=true' >/dev/null; }
enrolled() { adb shell dumpsys fingerprint | grep -E '"count":[1-9]' >/dev/null; }
pin() { adb shell input keyevent 8 8 8 8 66; }
adb shell input keyevent WAKEUP
for attempt in {1..15}; do
    if ! locked || adb shell dumpsys window | grep -E 'mCurrentFocus=.*(NotificationShade|Keyguard)' >/dev/null; then break; fi
    sleep 1
done
entries=0
for attempt in {1..10}; do
    if ! locked; then break; fi
    adb shell wm dismiss-keyguard
    sleep 2
    if adb exec-out uiautomator dump /dev/tty | grep -E 'id/(pinEntry|keyguard_pin_view|key1)"' >/dev/null && locked; then
        pin
        entries=$((entries + 1))
        if (( entries == 2 )); then break; fi
        sleep 6
    fi
done
for attempt in {1..15}; do
    if ! locked; then break; fi
    sleep 1
done
if locked; then
    echo 'Could not unlock test device' >&2
    exit 1
fi
adb shell input keyevent HOME
if enrolled; then exit 0; fi
if adb shell locksettings verify 2>&1 | grep -i 'no password'; then
    adb shell locksettings set-pin 1111
fi
adb shell am start -W -a android.settings.FINGERPRINT_ENROLL >/dev/null
for attempt in {1..18}; do
    sleep 1
    if enrolled; then adb shell input keyevent HOME; exit 0; fi
    screen=$(adb shell dumpsys window | grep 'mCurrentFocus=' || true)
    echo "$screen"
    case "$screen" in
        *ConfirmLock*|*ConfirmDevice*) pin ;;
        *FingerprintEnrollEnrolling*|*FingerprintEnrollFindSensor*)
            for touch in {1..10}; do
                adb emu finger touch 1 >/dev/null
                sleep 0.6
                adb emu finger remove >/dev/null
                if enrolled; then break; fi
            done ;;
        *settings*)
            button=$(adb exec-out uiautomator dump /dev/tty | python3 -c '
import re,sys,xml.etree.ElementTree as ET
xml = sys.stdin.read().split("</hierarchy>")[0]
if "<hierarchy" in xml:
    for node in ET.fromstring(xml+"</hierarchy>").iter("node"):
        label = node.get("text", "").lower()
        if label in ("more", "i agree", "agree", "next", "continue", "got it", "start", "yes, i’m in"):
            l,t,r,b = map(int,re.findall(r"\d+", node.get("bounds")))
            print((l+r)//2,(t+b)//2)
            break
')
            if [[ -n "$button" ]]; then adb shell input tap $button
            else adb shell input swipe 500 1500 500 400 400; fi ;;
    esac
done
echo 'Fingerprint enrollment failed' >&2
exit 1
