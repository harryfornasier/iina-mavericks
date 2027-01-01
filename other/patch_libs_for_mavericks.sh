#!/bin/bash
# Make the prebuilt libraries in deps/lib loadable on OS X 10.9.
# Run on a Mac, after download_libs.sh. Safe to run more than once.
set -euo pipefail
cd "$(dirname "$0")/.."
lib=deps/lib
frameworks=/System/Library/Frameworks

# 10.9 refuses a library whose compatibility version is lower than what the
# users of the original framework ask for (300 for Foundation).
clang -dynamiclib -arch x86_64 -mmacosx-version-min=10.9 \
  -install_name @rpath/libmavericks.dylib \
  -compatibility_version 1000 -current_version 1000 \
  -Wl,-reexport_framework,CoreText -Wl,-reexport_framework,CoreFoundation \
  -Wl,-reexport_framework,Foundation \
  -Wl,-reexport-lobjc -Wl,-reexport-lSystem \
  other/mavericks_compat.m -o "$lib/libmavericks.dylib"

# Every one of them has to be re-exported, or symbols go missing
count=$(otool -l "$lib/libmavericks.dylib" | grep -c LC_REEXPORT_DYLIB)
[[ $count == 5 ]] || { otool -L "$lib/libmavericks.dylib" >&2; echo "Expected 5 re-exports, got $count" >&2; exit 1; }

redirect() { # library, framework
  codesign --remove-signature "$lib/$1" 2>/dev/null || true
  install_name_tool -change "$frameworks/$2.framework/Versions/A/$2" @rpath/libmavericks.dylib "$lib/$1"
  otool -L "$lib/$1" | grep -q @rpath/libmavericks.dylib || { echo "Could not patch $1" >&2; exit 1; }
}
redirect libharfbuzz.0.dylib CoreText
redirect libavdevice.58.dylib CoreFoundation
# Looks for NSUserDefaults in CoreFoundation, where not all systems have it
redirect libmpv.1.dylib CoreFoundation
echo "Patched libraries for OS X 10.9"
