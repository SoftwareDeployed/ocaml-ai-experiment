#!/bin/sh
# Exercise a renamed Xcode with spaces in its path and
# no Launch Services registration for the name "Simulator".
set -eu
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
xcode="$work/Xcode Test.app"
dev="$xcode/Contents/Developer"
mkdir -p "$dev/Applications/Simulator.app"
ln -s "$PWD/ocai" "$work/Switchyard"
export CI=false
xcrun() {
    case "$*" in
        '--find simctl') return 0 ;;
        'simctl list devices available')
            printf '%s\n' '-- iOS 18.0 --' '    iPhone 15 (COLD) (Shutdown)' '    iPhone 16 (READY) (Booted)' ;;
        'simctl bootstatus READY -b') echo boot ;;
        "simctl install READY $work") echo install ;;
        'simctl launch --terminate-running-process READY org.ocai.Switchyard') echo launch ;;
        'simctl launch --terminate-running-process --stdout='*)
            [ "$#" -eq 8 ] && [ "$6 $7 $8" = 'READY org.ocai.Switchyard --smoke-test' ] || exit 1
            out=${4#--stdout=}
            err=${5#--stderr=}
            [ "$out" != "$err" ] && [ ! -s "$out" ] || exit 1
            # A short-lived simulator app can exit before simctl returns its PID.
            echo 'org.ocai.Switchyard: 99999999'
            case ${result:-pass} in
                pass) echo 'Switchyard native controls passed' >"$out" ;;
                crash) echo 'App aborted' >"$err" ;;
                failed-launch) echo 'Switchyard native controls passed' >"$out"; return 1 ;;
            esac ;;
        *) echo "Unexpected xcrun: $*" >&2; exit 1 ;;
    esac
}
open() {
    if [ "$#" -eq 1 ] && [ "$1" = "$xcode/Contents/Applications/DeviceHub.app" ]; then
        echo hub
        return
    fi
    if [ "$#" -ne 4 ] || [ "$1" != "$dev/Applications/Simulator.app" ] ||
       [ "$2 $3 $4" != '--args -CurrentDeviceUDID READY' ]; then
        echo "Wrong Simulator launch: $*" >&2; exit 1
    fi
    echo open
}
run() (
    export DEVELOPER_DIR="$1"
    shift
    . ./demos/apple/simulator.sh
)
test "$(run "$dev" "$work")" = "$(printf 'boot\nopen\ninstall\nlaunch')"
test "$(CI=true run "$xcode" --open)" = "$(printf 'boot\nopen')"
test "$(run "$xcode" --open)" = "$(printf 'boot\nopen')"
test "$(CI=true run "$dev" "$work")" = "$(printf 'boot\ninstall\nlaunch')"
# Xcode 27 has Device Hub in Contents/Applications, not Simulator.app.
rmdir "$dev/Applications/Simulator.app"
mkdir -p "$xcode/Contents/Applications/DeviceHub.app"
test "$(run "$dev" --open)" = "$(printf 'boot\nhub')"
test "$(run "$xcode" "$work")" = "$(printf 'boot\nhub\ninstall\nlaunch')"
# Both fresh installs and relaunches must report a real, current pass marker.
marker='Switchyard native controls passed'
test "$(CI=true run "$dev" "$work" --smoke-test)" = "$(printf 'boot\ninstall\norg.ocai.Switchyard: 99999999\n%s' "$marker")"
test "$(CI=true run "$dev" --smoke-test)" = "$(printf 'boot\norg.ocai.Switchyard: 99999999\n%s' "$marker")"
if msg=$(CI=true result=crash run "$dev" --smoke-test 2>&1); then exit 1; fi
printf '%s' "$msg" | grep -q 'App aborted'
if CI=true result=failed-launch run "$dev" --smoke-test >/dev/null 2>&1; then exit 1; fi
if msg=$(run "$work/CommandLineTools" --open 2>&1); then exit 1; fi
printf '%s' "$msg" | grep -q 'full Xcode'
echo 'Verified Device Hub and Simulator paths, iPhone selection, launches and controls checks.'
