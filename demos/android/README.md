# Switchyard on Android

The APK uses Android's built-in NativeActivity. OCaml renders the entire
360 × 600 RGBA frame. The C adapter presents it at the largest centered
3:5 size using nearest-neighbor sampling and maps taps back to frame pixels.

## Build

Install Android SDK platform 35, Build Tools 35.0.0, NDK r29, `zip` and
opam on x86-64 Linux or macOS. Put JDK 17 on PATH for signing only.
Set `ANDROID_HOME` to the SDK and `ANDROID_NDK_ROOT` to the r29 directory
**before** installing the cross-compiler.

Use a matching host and [opam-cross-android](https://github.com/ocaml-cross/opam-cross-android)
compiler. For a new switch:

```sh
opam switch create switchyard-android ocaml-base-compiler.5.4.1
eval "$(opam env --switch=switchyard-android --set-switch)"
opam repository add android https://github.com/ocaml-cross/opam-cross-android.git
ANDROID_API=26 opam install ocaml-android.5.4.1
```

From the repository root:

```sh
sh demos/android/build.sh
adb install -r demos/dist/Switchyard.apk
```

The APK targets arm64-v8a devices running Android 8.0 (API 26) or newer.
The build verifies alignment and the signature. It creates or reuses
`~/.android/switchyard-debug.keystore` for local testing, not distribution.
