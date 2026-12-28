#!/bin/bash
# Scripture Studio — start everything for NDI (by David M · iStream Live)
# 1) the Bridge (local server) + the control panel in Chrome/Edge
# 2) OBS, hidden in the menu bar, sending "Scripture Studio" over NDI
DIR="$(cd "$(dirname "$0")" && pwd)"
cd "$DIR"
clear
NAME="$(/bin/bash "$DIR/ndi/write-obs-scene.sh")"
if [ -d "/Applications/OBS.app" ] || [ -d "$HOME/Applications/OBS.app" ]; then
  # OBS 32 dropped --disable-shutdown-check: clear its crash marker instead (only when no OBS is running)
  pgrep -x OBS >/dev/null 2>&1 || rm -rf "$HOME/Library/Application Support/obs-studio/.sentinel"
  ( sleep 2; open -n -a "OBS" --args --collection "Scripture Studio NDI" --scene "Scripture Studio NDI" \
      --minimize-to-tray --multi --disable-shutdown-check --disable-missing-files-check >/dev/null 2>&1 ) &
  echo "  ✦ NDI source “$NAME” is starting (OBS runs hidden in the menu bar)."
else
  echo "  ✗ OBS is not installed — run “Install NDI for YoloBox (Mac).command” first."
fi
echo "  On the YoloBox: add source → NDI → pick “$NAME”."
exec /usr/bin/perl "$DIR/bridge.pl" --open
