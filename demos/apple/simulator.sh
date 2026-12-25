#!/bin/sh
set -eu

fail() { echo "$*" >&2; exit 1; }
[ "$#" -le 1 ] || { [ "$#" -eq 2 ] && [ "$1" != --open ] && [ "$1" != --smoke-test ] && [ "$2" = --smoke-test ]; } ||
    fail 'Usage: sh demos/apple/simulator.sh --open | --smoke-test | [Switchyard-iOS.app|artifact.zip] [--smoke-test]'

# Resolve the app and simctl from the same Xcode, even if Launch Services
# doesn't know the name Simulator. Never change the system-wide selection.
if [ -z "${DEVELOPER_DIR:-}" ]; then
    DEVELOPER_DIR=$(xcode-select -p 2>/dev/null || :)
    if [ -z "$DEVELOPER_DIR" ] || [ "$DEVELOPER_DIR" = /Library/Developer/CommandLineTools ]; then
        DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
    fi
fi
DEVELOPER_DIR=${DEVELOPER_DIR%/}
case $DEVELOPER_DIR in *.app) DEVELOPER_DIR=$DEVELOPER_DIR/Contents/Developer ;; esac
export DEVELOPER_DIR
# Xcode 27 moved the simulator window into Device Hub.
hub="${DEVELOPER_DIR%/Developer}/Applications/DeviceHub.app"
simulator="$DEVELOPER_DIR/Applications/Simulator.app"
[ -d "$hub" ] || [ -d "$simulator" ] ||
    fail "No Device Hub or Simulator in $DEVELOPER_DIR. Install and open full Xcode or set DEVELOPER_DIR to your Xcode.app path."
xcrun --find simctl >/dev/null 2>&1 || fail 'Open Xcode and finish installing its developer tools, then retry.'

app=${1:-demos/dist/Switchyard-iOS.app}
case $app:${2:-} in
    *.zip:*|*.ZIP:*|--smoke-test:|*:--smoke-test)
        tmp=$(mktemp -d)
        trap 'rm -rf "$tmp"' EXIT
        trap 'exit 1' HUP INT TERM
        ;;
esac
case $app in
    *.zip|*.ZIP)
        [ -f "$app" ] || fail "Missing archive: $app"
        ditto -x -k "$app" "$tmp/outer"
        app=$tmp/outer/Switchyard-iOS.app
        # Older Actions downloads wrapped the signed app archive in another ZIP.
        if [ ! -d "$app" ] && [ -f "$tmp/outer/simulator.zip" ]; then
            ditto -x -k "$tmp/outer/simulator.zip" "$tmp/inner"
            app=$tmp/inner/Switchyard-iOS.app
        fi
        ;;
esac
[ "$app" = --open ] || [ "$app" = --smoke-test ] || [ -x "$app/Switchyard" ] ||
    fail "Expected Switchyard-iOS.app in ${1:-$app}. Pass the iOS Simulator ZIP or build with ./ocai demo ios."

devices=$(xcrun simctl list devices available)
udid=$(printf '%s\n' "$devices" | awk '
    /^-- / { ios = ($2 == "iOS" && $3 + 0 >= 16) }
    ios && $1 == "iPhone" && ($NF == "(Booted)" || $NF == "(Shutdown)") {
        id = $(NF-1)
        gsub(/[()]/, "", id)
        if (!chosen) chosen = id
        if ($NF == "(Booted)") { chosen = id; exit }
    }
    END { print chosen }')
[ -n "$udid" ] || fail 'Install an iOS 16+ Simulator runtime in Xcode Settings > Components and add an iPhone in Device Hub (+) or Window > Devices and Simulators.'

# -b boots only if needed and waits until the selected simulator is ready.
xcrun simctl bootstatus "$udid" -b
if [ "$app" = --open ] || [ "${CI:-}" != true ]; then
    if [ -d "$hub" ]; then
        open "$hub" || fail 'Try Xcode > Open Developer Tool > Device Hub.'
        echo "In Device Hub, select the running iPhone ($udid)." >&2
    else
        open "$simulator" --args -CurrentDeviceUDID "$udid" || fail 'Try Xcode > Open Developer Tool > Simulator.'
    fi
fi
if [ "$app" = --open ]; then exit 0; fi
# A bare --smoke-test exercises the installed copy, without reinstalling.
if [ "$app" != --smoke-test ]; then
    xcrun simctl install "$udid" "$app" || fail 'Use an iOS Simulator build matching your Mac architecture, not a physical-device build.'
    if [ "${2:-}" != --smoke-test ]; then
        xcrun simctl launch --terminate-running-process "$udid" org.ocai.Switchyard
        exit $?
    fi
fi

# The smoke test flushes stdout and exits immediately. Capture it from launch,
# not via a console attachment that can miss the output of a short-lived app.
launch=$(xcrun simctl launch --terminate-running-process \
    --stdout="$tmp/stdout" --stderr="$tmp/stderr" "$udid" org.ocai.Switchyard --smoke-test) ||
    fail 'Could not launch the installed Switchyard smoke test.'
printf '%s\n' "$launch"
pid=$(printf '%s\n' "$launch" | awk '$1 == "org.ocai.Switchyard:" && $2 ~ /^[1-9][0-9]*$/ {print $2}')
case $pid in ''|*[!0-9]*) fail 'Expected a single Switchyard PID from simctl.' ;; esac
remaining=90
while kill -0 "$pid" 2>/dev/null; do
    [ "$remaining" -gt 0 ] || fail "Switchyard smoke test did not exit (PID $pid)."
    remaining=$((remaining - 1))
    sleep 1
done
if [ -s "$tmp/stderr" ]; then cat "$tmp/stderr" >&2; fi
grep -Fx 'Switchyard native controls passed' "$tmp/stdout" ||
    fail "Switchyard exited without confirming the UIKit controls (PID $pid)."
