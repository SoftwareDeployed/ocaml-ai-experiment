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
case $app in
    *.zip|*.ZIP)
        [ -f "$app" ] || fail "Missing archive: $app"
        tmp=$(mktemp -d)
        trap 'rm -rf "$tmp"' EXIT
        trap 'exit 1' HUP INT TERM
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

# Block until the test exits. Capture the console here: simctl's --stdout
# option can return a PID without creating the requested file on the Mac.
console=--console
if [ -d "$hub" ]; then console=--console-pty; fi
output=$(xcrun simctl launch "$console" --terminate-running-process \
    "$udid" org.ocai.Switchyard --smoke-test) ||
    fail 'Could not launch the installed Switchyard smoke test.'
# The PTY may emit CRLF. A successful simctl exit alone does not prove that
# UIKit completed its checks, even if simctl printed a valid PID.
printf '%s\n' "$output" | awk '
    { sub(/\r$/, ""); print }
    /^org\.ocai\.Switchyard: [1-9][0-9]*$/ { pids++ }
    $0 == "Switchyard native controls passed" { passed = 1 }
    END { exit !(pids == 1 && passed) }' ||
    fail 'Expected one Switchyard PID and a successful UIKit controls check.'
