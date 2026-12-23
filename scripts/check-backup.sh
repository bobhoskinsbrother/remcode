#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
export PATH="$HOME/Android/Sdk/platform-tools:$PATH"

serial="$1"
apk="${2:-build/app/outputs/flutter-apk/app-debug.apk}"
app=dev.remcode.remcode
adb() { command adb -s "$serial" "$@"; }
adb emu avd name | tr -d '\r' | grep -Ex 'remcode-api(31|35)-phone' >/dev/null

transport=$(adb shell bmgr list transports | tr -d '\r' | sed -n 's/^ *\* *//p')
was_enabled=false
if adb shell bmgr enabled | grep 'currently enabled' >/dev/null; then was_enabled=true; fi

restore() {
    adb shell settings delete secure backup_local_transport_parameters >/dev/null || true
    adb shell bmgr transport "$transport" >/dev/null || true
    adb shell bmgr enable "$was_enabled" >/dev/null || true
}
trap restore EXIT

adb install -r "$apk" >/dev/null
adb shell am start -n "$app/.MainActivity" >/dev/null
for attempt in {1..20}; do
    if adb shell dumpsys package "$app" | grep 'stopped=false' >/dev/null; then break; fi
    sleep 0.5
done
if ! adb shell dumpsys package "$app" | grep 'stopped=false' >/dev/null; then
    echo "$app never opened, and Android backs up no app that has not been opened" >&2
    exit 1
fi
adb shell "run-as $app sh -c 'mkdir -p files shared_prefs && echo kept > files/backup-probe && echo kept > shared_prefs/backup-probe.xml'"
adb shell bmgr enable true >/dev/null
adb shell bmgr transport com.android.localtransport/.LocalTransport >/dev/null

failed=0
back_up() {
    local name="$1" parameters="$2" proof="$3" outcome log copied
    adb shell settings put secure backup_local_transport_parameters "$parameters"
    adb logcat -c
    outcome=$(timeout 60 adb shell bmgr backupnow "$app" | tr -d '\r')
    log=$(adb logcat -d -s FullBackup_native PFTBT)
    copied=$(grep -F backup-probe <<<"$log" || true)
    if [[ -n "$copied" ]]; then
        echo "WhatThePhoneKeepsStaysOnThePhone: $name copied the app's files" >&2
        echo "$copied" >&2
        failed=1
    elif ! grep -F "$proof" <<<"$outcome$log" >/dev/null; then
        echo "WhatThePhoneKeepsStaysOnThePhone: $name proved nothing, Android never said '$proof'" >&2
        echo "$outcome" >&2
        failed=1
    else
        echo "WhatThePhoneKeepsStaysOnThePhone: $name copied nothing"
    fi
}
back_up 'cloud backup' 'is_encrypted=true' "Package $app with result: Backup is not allowed"
back_up 'move to a new phone' 'is_encrypted=true,is_device_transfer=true' "Initiating full-data transport backup of $app"
exit "$failed"
