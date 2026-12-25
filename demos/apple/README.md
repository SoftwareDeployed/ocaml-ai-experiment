# Switchyard on macOS and iOS Simulator

## Run a downloaded build

Download the ZIP for your target from the [Switchyard release](https://github.com/SoftwareDeployed/ocaml-ai-experiment/releases/tag/switchyard-preview-076de88). The hosted builds target Apple Silicon. They are ad hoc signed development builds, not notarized releases or physical iPhone builds.

- **Mac:** extract `Switchyard-macOS.zip` and open `Switchyard.app`. For the older nested `macOS.zip`, unzip the outer file into a separate folder and extract the inner `macOS.zip` there.
- **iPhone Simulator:** extract `Switchyard-iOS-simulator.zip`. **Do not double-click `Switchyard-iOS.app` in Finder.** An Apple Silicon Mac and an iPhone simulator both use ARM64, but the app needs the simulator runtime. `DYLD_ROOT_PATH not set for simulator program` means macOS launched it directly.

### Start an iPhone when `open -a Simulator` fails

Open full Xcode and choose **Xcode → Open Developer Tool**:

- **Xcode 27:** choose [Device Hub](https://developer.apple.com/documentation/xcode/managing-your-simulated-and-physical-devices-in-device-hub), select an iPhone under Simulators, then click **Start**. If none appears, click **+**, choose an iPhone simulator, select a runtime and click **Create**.
- **Earlier Xcode:** choose **Simulator**, then **File → Open Simulator → iOS** and select an iPhone.

If iOS isn't available, [install a runtime](https://developer.apple.com/documentation/xcode/downloading-and-installing-additional-xcode-components) under **Xcode → Settings → Components**. If `xcode-select -p` prints `/Library/Developer/CommandLineTools`, select full Xcode under **Settings → Locations → Command Line Tools**.

With one iPhone running and the extracted app in Downloads, run:

```sh
xcrun simctl install booted "$HOME/Downloads/Switchyard-iOS.app"
xcrun simctl launch booted org.ocai.Switchyard
```

### Launch from the repository

From this repository, `sh demos/apple/simulator.sh --open` starts an available iPhone without needing an app or relying on name lookup. With multiple Xcodes, prefix the command with [`DEVELOPER_DIR="/Applications/Xcode-beta.app"`](https://developer.apple.com/documentation/xcode/configuring-command-line-tools-settings) to select one for this launch only.

To start Simulator **and** install Switchyard in one command, pass the ZIP or extracted `.app` instead. The launcher also accepts the older nested `iOS-simulator.zip`:

```sh
sh demos/apple/simulator.sh "$HOME/Downloads/Switchyard-iOS-simulator.zip"
```

## How it works

[Trip](../core/trip.ml) owns station selection, swapping and step-free routing. [Apple_screen](../core/apple_screen.ml) describes the controls, map geometry, active links and itinerary in OCaml. The [adapter](Switchyard.m) presents that description with AppKit pop-up buttons and a checkbox on macOS, or UIKit menus and a switch on iOS. Only the diagram is custom drawn. The `switchyard_window` callback creates independent OCaml state for each window. Apple builds don't link the software pixel renderer.

To build locally, use a Mac with Xcode selected and run these commands from the repository root. The binaries target the build Mac's architecture.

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

```sh
./ocai demo ios
sh demos/apple/simulator.sh
```

For the same control checks as CI, run `demos/dist/Switchyard.app/Contents/MacOS/Switchyard --smoke-test` or `sh demos/apple/simulator.sh demos/dist/Switchyard-iOS.app --smoke-test`. The app drives its controls, verifies the 12- and 14-minute trips, and exits.

Both builds invoke `demos/native-object.sh` to compile the OCaml object,
then link it with the matching `libasmrun.a` and the host. Rebuild after
editing OCaml sources and reinstall the simulator app before relaunching.
