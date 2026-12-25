# Switchyard on macOS and iOS Simulator

OCaml draws the entire 360 × 600 RGBA frame and handles every interaction.
The AppKit/UIKit host copies the frame, centers it inside the safe area and
scales it without interpolation. Clicks and taps outside the image are ignored.
The first call to `switchyard_frame` uses `(-1, -1)`; subsequent calls use
pixel coordinates measured from the top left.

Use a Mac with Xcode selected and run these commands from the repository root.
Both builds use the Mac’s architecture and ad hoc signing for local use.

## macOS 13+

Create an OCaml switch, or activate an existing 5.4.1 switch:

```sh
opam switch create 5.4.1
eval "$(opam env)"
sh demos/apple/build.sh macos
open demos/dist/Switchyard.app
```

## iOS Simulator 16+

Install a simulator runtime in Xcode. In the same 5.4.1 switch, set up
[opam-cross-ios](https://github.com/ocaml-cross/opam-cross-ios) for the
simulator, not a physical device:

```sh
opam repository add ios https://github.com/ocaml-cross/opam-cross-ios.git
opam install conf-simulator-ios
case $(uname -m) in
    arm64)  ARCH=arm64 SUBARCH=arm64 ;;
    x86_64) ARCH=amd64 SUBARCH=x86_64 ;;
esac
ARCH=$ARCH SUBARCH=$SUBARCH PLATFORM=iPhoneSimulator VER=16.0 \
    SDK=$(xcrun --sdk iphonesimulator --show-sdk-version) opam install conf-ios
opam install ocaml-ios.5.4.1
ocamlfind -toolchain ios ocamlopt -version
```

Use a native shell on Apple Silicon. The `conf-ios` package records the target
and SDK at installation; use a separate switch for a different target.

Boot one iPhone or iPad in Simulator, then run:

```sh
sh demos/apple/build.sh ios
xcrun simctl install booted demos/dist/Switchyard-iOS.app
xcrun simctl launch booted org.ocai.Switchyard
```

Both builds invoke `demos/native-object.sh` to compile the OCaml object,
then link it with the matching `libasmrun.a` and the host. Rebuild after
editing OCaml sources and reinstall the simulator app before relaunching.
