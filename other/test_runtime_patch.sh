#!/bin/bash
# Build and run test_runtime_patch.swift against libmavericks.dylib.
# Usage: test_runtime_patch.sh path/to/libmavericks.dylib
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
lib=$(cd "$(dirname "$1")" && pwd)
out=$(mktemp -d)
# Importing the functions from an old deployment target gives them pointers that can be patched
xcrun swiftc -Onone -target x86_64-apple-macos10.13 -o "$out/test" "$here/test_runtime_patch.swift" \
  "$lib/libmavericks.dylib" -Xlinker -rpath -Xlinker "$lib"
IINA_TEST_RUNTIME_PATCH=1 "$out/test" "$lib/libmavericks.dylib"
