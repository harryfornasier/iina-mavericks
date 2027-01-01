#!/bin/bash
# Last touches to a built app so that it can load on OS X 10.9.
# Usage: finish_app_for_mavericks.sh path/to/IINA.app
set -euo pipefail
app="$1/Contents"
frameworks=/System/Library/Frameworks

# Only used by async functions, which IINA doesn't call. It's built for a newer
# system, and the app links to it weakly, so it works without.
rm -f "$app/Frameworks/libswift_Concurrency.dylib"

# Apple has moved classes between Foundation and CoreFoundation. libmavericks
# re-exports both, so symbols are found wherever a system keeps them.
redirect() { # binary, framework, version
  install_name_tool -change "$frameworks/$2.framework/Versions/$3/$2" @rpath/libmavericks.dylib "$1"
}
for binary in "$app/MacOS/IINA" "$app/MacOS/iina-cli" "$app/Frameworks"/libswift*.dylib; do
  codesign --remove-signature "$binary" 2>/dev/null || true
  redirect "$binary" CoreFoundation A
  redirect "$binary" Foundation C
done
for binary in IINA iina-cli; do
  otool -L "$app/MacOS/$binary" | grep -q libmavericks
done
echo "Finished $1"
