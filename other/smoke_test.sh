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

# Check that the faster decoding of 4K HEVC is turned on for such a video
here=$(cd "$(dirname "$0")" && pwd)
logs=~/Library/Logs/com.colliderli.iina
for key in fastHEVCDecoding enableAdvancedSettings enableLogging; do
  defaults write com.colliderli.iina $key -bool true
done
defaults write com.colliderli.iina fullScreenWhenOpen -bool false
"$app/Contents/MacOS/IINA" "$here/test_4k_hevc.mkv" > "$out/hevc.log" 2>&1 &
pid=$!
sleep 7
screencapture -x "$out/hevc.png"
# Show the setting. This needs a permission that only some build machines give.
osascript -e 'tell application "System Events" to keystroke "," using command down' -e 'delay 2' \
  -e 'tell application "System Events" to key code 125' -e 'tell application "System Events" to key code 125' -e 'delay 1' || true
screencapture -x "$out/preferences.png"
kill -0 $pid 2>/dev/null || { echo "hevc: EXITED"; status=1; }
kill -9 $pid 2>/dev/null; wait $pid 2>/dev/null
if ! grep -rh "Faster HEVC decoding for 3840x2160: skiploopfilter=all framedrop=decoder+vo" "$logs"; then
  echo "hevc: the faster decoding isn't on"; status=1
fi
find "$logs" -name 'mpv.log' -exec cp {} "$out/hevc-mpv.log" \;
exit $status
