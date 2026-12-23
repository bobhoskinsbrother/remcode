#!/usr/bin/env bash
# Runs the end-to-end suite: builds and starts the test host container,
# boots or reuses remcode's own AVD, starts the bench, runs integration_test,
# and tears down the resources it started.
#
#   scripts/e2e.sh                  on remcode-api35-phone
#   scripts/e2e.sh remcode-api31-phone
#   scripts/e2e.sh remcode-api35-phone integration_test/first_run_test.dart --plain-name smoke:
set -euo pipefail
cd "$(dirname "$0")/.."

avd="${1:-remcode-api35-phone}"
console_port=5580
serial="emulator-$console_port"
container=remcode-e2e-host
export PATH="$HOME/flutter/bin:$HOME/Android/Sdk/platform-tools:$HOME/Android/Sdk/emulator:$PATH"

case "$avd" in remcode-api35-phone|remcode-api31-phone) ;; *) echo "Unknown remcode AVD: $avd" >&2; exit 1 ;; esac
export DOCKER_CONTEXT=rootless
if ! docker info --format '{{.SecurityOptions}}' 2>/dev/null | grep -q rootless; then
    systemctl --user start docker
fi
docker info --format '{{.SecurityOptions}}' | grep -q rootless

exec 9>"${XDG_RUNTIME_DIR:-/tmp}/remcode-e2e.lock"
if ! flock -n 9; then
    echo "another end-to-end run is in progress; waiting for it to finish" >&2
    flock 9
fi
adb start-server 9>&- >/dev/null 2>&1

running=$(adb -s "$serial" emu avd name 2>/dev/null | head -1 | tr -d '\r' || true)
if [[ -n "$running" && "$running" != "$avd" ]]; then
    echo "Port $console_port is already in use by $running" >&2
    exit 1
fi
docker build -q -t remcode-e2e-host integration_test/server >/dev/null
docker run -d --name "$container" -p 127.0.0.1:2222:22 remcode-e2e-host >/dev/null

if [[ -z "$running" ]]; then
    systemd-run --user --scope --quiet -p MemoryMax=6G -p MemorySwapMax=1G \
        emulator -avd "$avd" -port "$console_port" -no-window -gpu swiftshader_indirect \
        -no-snapshot -no-audio -no-boot-anim >/tmp/remcode-emulator.log 2>&1 &
    emulator_pid=$!
fi

cleanup() {
    kill "${bench_pid:-}" 2>/dev/null || true
    adb -s "$serial" reverse --remove tcp:8787 >/dev/null 2>&1 || true
    adb -s "$serial" shell cmd connectivity airplane-mode disable >/dev/null 2>&1 || true
    if [[ -n "${emulator_pid:-}" ]]; then
        adb -s "$serial" emu kill >/dev/null 2>&1 || kill "$emulator_pid" 2>/dev/null || true
        wait "$emulator_pid" || true
    fi
    docker rm -f "$container" >/dev/null 2>&1 || true
}
trap cleanup EXIT

until [ "$(adb -s "$serial" shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = 1 ]; do
    if (( SECONDS > 180 )) || { [[ -n "${emulator_pid:-}" ]] && ! kill -0 "$emulator_pid" 2>/dev/null; }; then
        echo "the emulator exited before it booted:" >&2
        tail -20 /tmp/remcode-emulator.log >&2
        exit 1
    fi
    sleep 2
done
scripts/prepare-avd.sh "$serial"
adb -s "$serial" reverse tcp:8787 tcp:8787 >/dev/null

dart integration_test/bench/bench.dart "$serial" &
bench_pid=$!
sleep 2

kill -0 "$bench_pid"
flutter test --no-pub "${2:-integration_test}" -d "$serial" --reporter expanded "${@:3}"
scripts/check-backup.sh "$serial"
