#!/bin/sh
# Emit a relocatable program for Apple/host or a complete Android shared library.
set -eu
cd "$(dirname "$0")"
case ${1:-} in
  android|ios|macos|host) target=$1 ;;
  *) echo 'Usage: sh demos/native-object.sh android|ios|macos|host /absolute/output' >&2; exit 2 ;;
esac
case $target:${2:-} in android:/*.so|host:/*.o|macos:/*.o|ios:/*.o) out=$2 ;; *) echo 'Expected absolute .so (Android) or .o path' >&2; exit 2 ;; esac
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cp core/network.ml* core/router.ml* core/trip.ml* core/surface.ml* core/switchyard.ml* \
  core/apple_screen.ml* native/entry.ml native/apple_entry.ml "$work/"
if [ "$target" = android ]; then cp android/host.c "$work/"; fi
cd "$work"
case $target in
  macos|host) set -- ocamlopt -output-obj ;;
  ios) set -- ocamlfind -toolchain ios ocamlopt -output-obj ;;
  android)
    # The Android cross-compiler has no partial linker. Use its shared-library
    # mode instead, with the runtime kept alive across activity recreation.
    ocamlfind -toolchain android ocamlopt -c host.c
    set -- ocamlfind -toolchain android ocamlopt -output-complete-obj host.o \
      -cclib -landroid -ccopt -Wl,-Bsymbolic,-z,defs,-z,nodelete,-z,max-page-size=16384 ;;
esac
set -- "$@" -o "$out" network.mli network.ml router.mli router.ml trip.mli trip.ml
if [ "$target" != android ]; then
    set -- "$@" apple_screen.mli apple_screen.ml apple_entry.ml
fi
if [ "$target" = host ] || [ "$target" = android ]; then
    set -- "$@" surface.mli surface.ml switchyard.mli switchyard.ml entry.ml
fi
"$@"
