#!/bin/bash
# Fetch the yt-dlp build that IINA bundles to play web videos, under the name
# that IINA expects. This is the last "legacy" release, which runs on 10.9.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p deps/executable
curl -sSfL -o deps/executable/youtube-dl \
  https://github.com/yt-dlp/yt-dlp/releases/download/2025.08.11/yt-dlp_macos_legacy
echo "9a4d883a7aadb758d1fe3276cb9ddec0eec214eedc14224a850bf7be4496d731  deps/executable/youtube-dl" | shasum -a 256 -c -
chmod +x deps/executable/youtube-dl
