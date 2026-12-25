#!/bin/sh
set -eu
cd "$(dirname "$0")/../.."
arch=$(uname -m)

case ${1:-} in
    macos)
        sdk=macosx
        target=$arch-apple-macosx13.0
        framework=AppKit
        ocaml=$(ocamlopt -where)
        app=demos/dist/Switchyard.app
        bundle=$app/Contents
        bin=$bundle/MacOS
        ;;
    ios)
        sdk=iphonesimulator
        target=$arch-apple-ios16.0-simulator
        framework=UIKit
        ocaml=$(ocamlfind -toolchain ios ocamlopt -where)
        app=demos/dist/Switchyard-iOS.app
        bundle=$app
        bin=$app
        ;;
    *) echo "usage: sh demos/apple/build.sh macos|ios" >&2; exit 2 ;;
esac

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
obj=$(cd "$tmp" && pwd)/switchyard.o
sh demos/native-object.sh "$1" "$obj"

xcrun --sdk "$sdk" clang -target "$target" -fobjc-arc \
    -isysroot "$(xcrun --sdk "$sdk" --show-sdk-path)" -I"$ocaml" \
    demos/apple/Switchyard.m "$obj" "$ocaml/libasmrun.a" -lm -lpthread \
    -framework "$framework" -framework Foundation -framework CoreGraphics \
    -framework CoreFoundation -o "$tmp/Switchyard"

rm -rf "$app"
mkdir -p "$bin"
mv "$tmp/Switchyard" "$bin/"
info=$bundle/Info.plist
cp demos/apple/Info.plist "$info"
if [ "$1" = ios ]; then
    plutil -insert MinimumOSVersion -string 16.0 "$info"
    plutil -insert CFBundleSupportedPlatforms -json '["iPhoneSimulator"]' "$info"
    plutil -insert UIDeviceFamily -json '[1,2]' "$info"
    plutil -insert UILaunchScreen -json '{}' "$info"
    plutil -insert UIApplicationSceneManifest -json '{
        "UIApplicationSupportsMultipleScenes": false,
        "UISceneConfigurations": {
            "UIWindowSceneSessionRoleApplication": [{
                "UISceneConfigurationName": "Switchyard",
                "UISceneDelegateClassName": "SceneDelegate"
            }]
        }
    }' "$info"
else
    plutil -insert LSMinimumSystemVersion -string 13.0 "$info"
    plutil -insert NSHighResolutionCapable -bool YES "$info"
fi
codesign --force --sign - "$app"
codesign --verify --strict "$app"
echo "Built $app"
