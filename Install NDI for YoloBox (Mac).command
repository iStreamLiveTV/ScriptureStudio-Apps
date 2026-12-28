#!/bin/bash
# Scripture Studio — NDI engine installer for Mac (by David M · iStream Live)
# Installs OBS Studio + the DistroAV NDI plugin (free) and sets up a hidden
# "Scripture Studio NDI" scene, so this Mac shows up as an NDI source.
DIR="$(cd "$(dirname "$0")" && pwd)"
clear
echo ""
echo "  ✦ Scripture Studio — NDI setup for YoloBox (Mac)"
echo "  ─────────────────────────────────────────────────"
echo ""
have_obs()      { [ -d "/Applications/OBS.app" ] || [ -d "$HOME/Applications/OBS.app" ]; }
have_distroav() { ls -d "/Library/Application Support/obs-studio/plugins/"{distroav,DistroAV,obs-ndi}.plugin "$HOME/Library/Application Support/obs-studio/plugins/"{distroav,DistroAV,obs-ndi}.plugin 2>/dev/null | grep -q .; }

if have_obs && have_distroav; then
  echo "  ✓ OBS Studio and the DistroAV NDI plugin are already installed."
else
  if command -v brew >/dev/null 2>&1; then
    echo "  Installing with Homebrew (it may ask for your Mac password)…"
    have_obs      || brew install --cask obs
    have_distroav || brew install --cask distroav
  else
    echo "  Two free programs are needed. Your browser will open both download pages:"
    echo "    1) OBS Studio   → download for macOS and install it"
    echo "    2) DistroAV     → download the macOS .pkg and install it"
    echo "                      (it also installs the NDI Runtime it needs)"
    open "https://obsproject.com/download"
    sleep 1
    open "https://github.com/DistroAV/DistroAV/releases/latest"
    echo ""
    read -r -p "  When both are installed, press Enter here to continue… " _
  fi
fi
echo ""
if ! have_obs; then echo "  ✗ OBS Studio was not found in Applications. Install it, then run this file again."; read -r -p "  Press Enter to close." _; exit 1; fi
have_distroav && echo "  ✓ DistroAV found." || echo "  ! DistroAV not found yet — install it before you start (NDI will not appear without it)."
echo ""
read -r -p "  NDI name the YoloBox will show [Scripture Studio]: " NN
[ -n "$NN" ] && printf '%s\n' "$NN" > "$DIR/ndi/ndi-name.txt"
NAME="$(/bin/bash "$DIR/ndi/write-obs-scene.sh")"
echo ""
echo "  ✓ OBS scene “Scripture Studio NDI” is ready (NDI name: $NAME)."
echo ""
echo "  Next time, just double-click:  Start Scripture Studio NDI (Mac).command"
echo "  (The first time OBS opens it may show a setup wizard — click Cancel.)"
echo ""
read -r -p "  Start it now? [Y/n] " GO
case "$GO" in n|N) exit 0;; esac
exec /bin/bash "$DIR/Start Scripture Studio NDI (Mac).command"
