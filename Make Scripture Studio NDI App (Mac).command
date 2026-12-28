#!/bin/bash
# Builds "Scripture Studio NDI.app" on this Mac and puts it in Applications.
# Made by David M · iStream Live (istreamlive.net)
cd "$(dirname "$0")" || exit 1
DIR="$(pwd)"
SRC="$DIR/ndi-app"
OUT="$DIR/Scripture Studio NDI.app"

pause() { echo; read -r -p "Press Enter to close this window." _; }
echo
echo "  ✦ Making the Scripture Studio NDI app"
echo "  ─────────────────────────────────────────────"

# 1) Apple's free build tools (one time only)
if ! xcrun --find clang >/dev/null 2>&1; then
  echo "  Apple's free Command Line Tools are needed once to build the app."
  echo "  A window will open — click Install and wait until it finishes."
  xcode-select --install >/dev/null 2>&1
  echo
  echo "  When that install is done, double-click this file again."
  pause; exit 1
fi

# 2) Build
echo "  Building…"
rm -rf "$OUT"
mkdir -p "$OUT/Contents/MacOS" "$OUT/Contents/Resources/web"
BIN="$OUT/Contents/MacOS/Scripture Studio NDI"
FLAGS=(-fobjc-arc -O2 -mmacosx-version-min=11.0 "$SRC/ScriptureStudioNDI.m"
       -framework Cocoa -framework WebKit -framework Accelerate -o "$BIN")
if ! clang -arch x86_64 -arch arm64 "${FLAGS[@]}" 2>/tmp/ssndi-build.log; then
  # fall back to this Mac's own chip only
  if ! clang "${FLAGS[@]}" 2>>/tmp/ssndi-build.log; then
    echo "  ✗ Build failed. Send this to David M / Claude:"
    echo "  ─────────────────────────────────────────────"
    tail -40 /tmp/ssndi-build.log
    pause; exit 1
  fi
fi
cp "$SRC/Info.plist" "$OUT/Contents/Info.plist"
cp "$DIR/bridge.pl" "$DIR/Scripture-Studio.html" "$DIR/Scripture-Studio-Display.html" "$OUT/Contents/Resources/web/"

# App icon
ICONSET="$(mktemp -d)/AppIcon.iconset"; mkdir -p "$ICONSET"
for s in 16 32 128 256 512; do
  sips -z $s $s "$SRC/icon.png" --out "$ICONSET/icon_${s}x${s}.png" >/dev/null 2>&1
  sips -z $((s*2)) $((s*2)) "$SRC/icon.png" --out "$ICONSET/icon_${s}x${s}@2x.png" >/dev/null 2>&1
done
iconutil -c icns "$ICONSET" -o "$OUT/Contents/Resources/AppIcon.icns" 2>/dev/null

codesign --force --deep -s - "$OUT" >/dev/null 2>&1
echo "  ✓ App built"

# 3) Put it in Applications
if cp -R "$OUT" /Applications/ 2>/dev/null; then
  APP="/Applications/Scripture Studio NDI.app"
  rm -rf "$OUT"
  echo "  ✓ Installed in Applications"
else
  APP="$OUT"
  echo "  (Could not copy to Applications — the app is in this folder instead.)"
fi

# 4) NDI runtime (free, from NDI)
has_ndi() {
  ls /usr/local/lib/libndi*.dylib /opt/homebrew/lib/libndi*.dylib \
     "/Library/NDI SDK for Apple/lib/macOS/"libndi*.dylib \
     /Applications/NDI*.app/Contents/Frameworks/libndi*.dylib \
     /Applications/NDI*/*.app/Contents/Frameworks/libndi*.dylib >/dev/null 2>&1
}
if ! has_ndi; then
  echo
  echo "  The free NDI runtime is not installed yet."
  if command -v brew >/dev/null 2>&1; then
    echo "  Installing it with Homebrew (it may ask for your Mac password)…"
    brew install --cask libndi || true
  fi
  if ! has_ndi; then
    echo "  Opening ndi.video — download and install “NDI Tools” for Mac."
    open "https://ndi.video/tools/"
    echo "  When it's installed, press Enter here."
    read -r _
  fi
fi
has_ndi && echo "  ✓ NDI runtime found"

echo
echo "  All done! Opening Scripture Studio NDI…"
echo "  Next time just open it from Applications (or Launchpad)."
open "$APP"
pause
