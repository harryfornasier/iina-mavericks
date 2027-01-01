#!/bin/bash
# Launch the app on the build machine and take screenshots. This shows whether
# it loads and plays at all. It can't show whether it works on OS X 10.9.
# Usage: smoke_test.sh path/to/IINA.app output-directory
set -uo pipefail
app="$1"; out="$2"; mkdir -p "$out"
video=$(find /System/Library/CoreServices -size +300k \( -name '*.mov' -o -name '*.mp4' -o -name '*.m4v' \) 2>/dev/null | head -1)
echo "Video: $video"
status=0
# Keep the controls visible for the screenshots
defaults write com.colliderli.iina controlBarAutoHideTimeout -float 60
for mode in normal mavericks fullscreen; do
  [[ $mode != normal ]] && export IINA_SYSTEM_TITLE_BAR=1
  [[ $mode == fullscreen ]] && defaults write com.colliderli.iina fullScreenWhenOpen -bool true
  "$app/Contents/MacOS/IINA" ${video:+"$video"} > "$out/$mode.log" 2>&1 &
  pid=$!
  for shot in 1 2; do
    sleep 7
    screencapture -x "$out/$mode-$shot.png" || true
  done
  if kill -0 $pid 2>/dev/null; then echo "$mode: running"; else echo "$mode: EXITED"; status=1; fi
  kill -9 $pid 2>/dev/null; wait $pid 2>/dev/null
  tail -25 "$out/$mode.log"
done
cp ~/Library/Logs/DiagnosticReports/*IINA* "$out/" 2>/dev/null
find ~/Library/Logs/com.colliderli.iina -name '*.log' -exec cp {} "$out/" \; 2>/dev/null
exit $status
