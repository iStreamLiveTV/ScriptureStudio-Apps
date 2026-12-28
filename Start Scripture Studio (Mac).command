#!/bin/bash
# Scripture Studio - by David M / iStream Live (istreamlive.net)
# Opens the control panel in Chrome or Edge as a clean app window.
DIR="$(cd "$(dirname "$0")" && pwd)"
URL="file://$(printf '%s' "$DIR" | sed 's/ /%20/g')/Scripture-Studio.html"
if [ -d "/Applications/Google Chrome.app" ] || [ -d "$HOME/Applications/Google Chrome.app" ]; then
  open -na "Google Chrome" --args --app="$URL" --window-size=1400,860
elif [ -d "/Applications/Microsoft Edge.app" ]; then
  open -na "Microsoft Edge" --args --app="$URL" --window-size=1400,860
else
  open "$DIR/Scripture-Studio.html"
fi
