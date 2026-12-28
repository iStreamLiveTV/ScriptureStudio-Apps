#!/bin/bash
# Scripture Studio Bridge — by David M · iStream Live (istreamlive.net)
# For Ecamm Live (and any app with a web/browser overlay) on Mac.
DIR="$(cd "$(dirname "$0")" && pwd)"
cd "$DIR"
clear
exec /usr/bin/perl "$DIR/bridge.pl" --open
