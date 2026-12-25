#!/bin/sh
set -eu

cd "$(dirname "$0")/../.."
sdk=${ANDROID_HOME:-${ANDROID_SDK_ROOT:-}}
: "${sdk:?Set ANDROID_HOME or ANDROID_SDK_ROOT}"
: "${ANDROID_NDK_ROOT:?Set ANDROID_NDK_ROOT to the NDK r29 directory}"
tools="$sdk/build-tools/35.0.0"
mkdir -p demos/dist
out=demos/dist/Switchyard.apk
work=$(mktemp -d "$PWD/demos/dist/android.XXXXXXXX")
trap 'rm -rf "$work"' EXIT
lib=lib/arm64-v8a/libswitchyard.so
mkdir -p "$work/lib/arm64-v8a"

sh demos/native-object.sh android "$work/$lib"

"$tools/aapt2" link -I "$sdk/platforms/android-35/android.jar" \
    --manifest demos/android/AndroidManifest.xml -o "$work/base.apk"
(cd "$work" && zip -q -0 base.apk "$lib")
"$tools/zipalign" -P 16 4 "$work/base.apk" "$work/aligned.apk"

key="$HOME/.android/switchyard-debug.keystore"
if [ ! -f "$key" ]; then
    mkdir -p "$(dirname "$key")"
    keytool -genkeypair -keystore "$key" -storepass android -keypass android \
        -alias androiddebugkey -keyalg RSA -keysize 2048 -validity 10000 \
        -dname "CN=Android Debug,O=Android,C=US"
fi
"$tools/apksigner" sign --ks "$key" --ks-pass pass:android --key-pass pass:android \
    --v4-signing-enabled false --out "$out" "$work/aligned.apk"
"$tools/apksigner" verify "$out"
"$tools/zipalign" -c -P 16 4 "$out"
echo "Built $out"
