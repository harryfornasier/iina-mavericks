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
# Two spellings: "macOS 10.10, *" and "macOS, introduced: 10.10"
sudo sed -i '' -E -e 's/macOS 10\.10([,)])/macOS 10.9\1/g' \
  -e 's/(macOS, introduced: )10\.10([,)])/\110.9\2/g' "$f"
# These really are missing on 10.9, so the compiler has to keep reporting them
sudo python3 - "$f" <<'PYTHON'
import re, sys
path = sys.argv[1]
names = (r"init\(resolvingAliasFileAt|func (checkPromisedItemIsReachable|promisedItemResourceValues)\b|"
         r"var (queryItems|generationIdentifier|documentIdentifier|addedToDirectoryDate|quarantineProperties|"
         r"ubiquitousItem(DownloadRequested|ContainerDisplayName|IsShared)):")
lines, found = [], []
for line in open(path):
    if "public" in line and re.search(names, line):
        found.append(line.strip()[:90])
        # Replace the label if there is one, else add it
        i = len(lines)
        while i > 0 and lines[i - 1].lstrip().startswith("@"):
            i -= 1
        for j in range(i, len(lines)):
            lines[j] = re.sub(r"(macOS(?:, introduced:)? )10\.9\b", r"\g<1>10.10", lines[j])
        if not any("macOS" in l for l in lines[i:]) and "macOS" not in line:
            lines.append(re.match(r"\s*", line)[0] + "@available(macOS 10.10, *)\n")
    lines.append(line)
print("Kept at 10.10:", *found, sep="\n  ")
if not any("resolvingAliasFileAt" in l for l in found):
    sys.exit("Didn't find URL(resolvingAliasFileAt:)")
open(path, "w").writelines(lines)
PYTHON
echo "Left at 10.10:"
grep -nE '10\.10([^0-9.]|$)' "$f" | sort -u -k2 | head -20 || true
grep -nE -A1 'init\(fileURLWithPath|public var path: ' "$f" | head -20 || true
