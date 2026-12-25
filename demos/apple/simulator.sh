#!/bin/sh
set -eu

fail() { echo "$*" >&2; exit 1; }
[ "$#" -le 1 ] || { [ "$#" -eq 2 ] && [ "$2" = --smoke-test ]; } ||
    fail 'Usage: sh demos/apple/simulator.sh [Switchyard-iOS.app|artifact.zip] [--smoke-test]'
xcrun --find simctl >/dev/null 2>&1 || fail 'On macOS, install and open full Xcode, then select it in Xcode Settings > Locations > Command Line Tools. This build cannot run on a physical iPhone.'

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
[ -x "$app/Switchyard" ] || fail "Expected Switchyard-iOS.app in ${1:-$app}. Pass the iOS Simulator ZIP or build with ./ocai demo ios."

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
[ -n "$udid" ] || fail 'Install an iOS 16+ Simulator runtime in Xcode Settings > Components and create an iPhone in Window > Devices and Simulators.'

# -b boots only if needed and waits until the selected simulator is ready.
xcrun simctl bootstatus "$udid" -b
if [ "${CI:-}" != true ]; then open -a Simulator --args -CurrentDeviceUDID "$udid"; fi
xcrun simctl install "$udid" "$app" || fail 'Use an iOS Simulator build matching your Mac architecture, not a physical-device build.'
if [ "${2:-}" = --smoke-test ]; then
    xcrun simctl launch --console --terminate-running-process "$udid" org.ocai.Switchyard --smoke-test
else
    xcrun simctl launch --terminate-running-process "$udid" org.ocai.Switchyard
fi
