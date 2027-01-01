#!/bin/bash
# For build machines with Xcode 16 or later. Their SDK labels the Swift API of
# Foundation as 10.10+, although the Swift libraries that get embedded for old
# systems support 10.9. Relabel it so that the compiler still reports APIs that
# are really missing. This edits the selected Xcode: use it on CI, or on a copy.
set -euo pipefail
sdk=$(xcrun --sdk macosx --show-sdk-path)
echo "SDK: $sdk"
grep -rlE 'macOS 10\.10[,)]' "$sdk/System/Library/Frameworks" "$sdk/usr/lib/swift" \
  --include='x86_64-apple-macos.swiftinterface' | while read -r file; do
  echo "$(grep -cE 'macOS 10\.10[,)]' "$file") ${file#"$sdk"/}"
done
f="$sdk/System/Library/Frameworks/Foundation.framework/Versions/C/Modules/Foundation.swiftmodule/x86_64-apple-macos.swiftinterface"
sudo sed -i '' -E 's/macOS 10\.10([,)])/macOS 10.9\1/g' "$f"
