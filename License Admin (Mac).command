#!/bin/bash
# Scripture Studio NDI Pro — License Admin (for David M only. Do NOT give this to customers.)
# Check a key, move a key to a buyer's new computer, disable a shared key, or send a test alert.
# Needs a Gumroad access token: Gumroad → Settings → Advanced → Applications →
# create an application (any name, redirect URL http://localhost) → "Generate access token".
cd "$(dirname "$0")" || exit 1
API="https://api.gumroad.com/v2/licenses"
TOKEN_FILE="$HOME/.scripture-studio-gumroad-token"
PRODUCT_ID=$(sed -n "s/.*productId: *'\([^']*\)'.*/\1/p" src/config.js | head -1)
NTFY_SERVER=$(sed -n "s/.*ntfyServer: *'\([^']*\)'.*/\1/p" src/config.js | head -1)
NTFY_TOPIC=$(sed -n "s/.*ntfyTopic: *'\([^']*\)'.*/\1/p" src/config.js | head -1)

field() { grep -o "\"$1\":[^,}]*" | head -1 | cut -d: -f2- | tr -d '"'; }
pause() { echo; read -r -p "Press Enter to continue." _; }

if [[ -z "$PRODUCT_ID" || "$PRODUCT_ID" == REPLACE_WITH* ]]; then
  echo "  Set your Gumroad product ID in src/config.js first."; pause; exit 1
fi
if [[ ! -s "$TOKEN_FILE" ]]; then
  echo "  Paste your Gumroad access token (saved only on this Mac):"
  read -r -s TOKEN; echo
  [[ -z "$TOKEN" ]] && exit 1
  umask 077; printf '%s' "$TOKEN" > "$TOKEN_FILE"
fi
TOKEN=$(cat "$TOKEN_FILE")

verify() { curl -s "$API/verify" -d "product_id=$PRODUCT_ID" -d "license_key=$1" -d "increment_uses_count=false"; }
put()    { curl -s -X PUT "$API/$1" -d "access_token=$TOKEN" -d "product_id=$PRODUCT_ID" -d "license_key=$2"; }

show() {
  local j; j=$(verify "$1")
  if [[ $(echo "$j" | field success) == "true" ]]; then
    echo "  ✓ Valid key"
    echo "    Buyer:       $(echo "$j" | field email)"
    echo "    Activations: $(echo "$j" | field uses)   (1 = in use on one computer, 0 = free to activate)"
    echo "    Refunded:    $(echo "$j" | field refunded)   Disputed: $(echo "$j" | field disputed)"
  else
    echo "  ✗ $(echo "$j" | field message)"
  fi
}

while true; do
  clear
  echo
  echo "  ✦ Scripture Studio NDI Pro — License Admin"
  echo "  ─────────────────────────────────────────────"
  echo "  1) Check a key"
  echo "  2) Move a key to a new computer (reset activations)"
  echo "  3) Disable a key (shared or abused)"
  echo "  4) Enable a key again"
  echo "  5) Send a test alert to my phone"
  echo "  6) Forget my saved Gumroad token"
  echo "  q) Quit"
  echo
  read -r -p "  Choose: " c
  case "$c" in
    1) read -r -p "  License key: " k; show "$k"; pause ;;
    2) read -r -p "  License key: " k
       u=$(verify "$k" | field uses)
       if [[ -z "$u" ]]; then echo "  ✗ Key not found."; pause; continue; fi
       echo "  Currently $u activation(s). Resetting to 0…"
       n=0
       while [[ "$u" =~ ^[0-9]+$ && "$u" -gt 0 && $n -lt 60 ]]; do
         r=$(put decrement_uses_count "$k")
         if [[ $(echo "$r" | field success) != "true" ]]; then echo "  ✗ $(echo "$r" | field message) (check your access token)"; break; fi
         u=$(echo "$r" | field uses); n=$((n+1))
       done
       [[ "$u" == "0" ]] && echo "  ✓ Done. The buyer can now activate on their new computer." \
         && echo "    (Their old computer keeps working until its license is removed; disable + re-enable the key to stop it too.)"
       pause ;;
    3) read -r -p "  License key to DISABLE: " k
       r=$(put disable "$k"); [[ $(echo "$r" | field success) == "true" ]] && echo "  ✓ Disabled. Every computer using it locks at its next check (within 7 days)." || echo "  ✗ $(echo "$r" | field message)"
       pause ;;
    4) read -r -p "  License key to enable: " k
       r=$(put enable "$k"); [[ $(echo "$r" | field success) == "true" ]] && echo "  ✓ Enabled." || echo "  ✗ $(echo "$r" | field message)"
       pause ;;
    5) if [[ -z "$NTFY_TOPIC" ]]; then echo "  Alerts are off (ntfyTopic is empty in src/config.js)."; else
         curl -s -H "Title: Test alert - Scripture Studio NDI Pro" -H "Tags: bell" -d "Alerts are working. Topic: $NTFY_TOPIC" "${NTFY_SERVER:-https://ntfy.sh}/$NTFY_TOPIC" >/dev/null \
           && echo "  ✓ Sent. It should appear in the ntfy app on your phone." || echo "  ✗ Could not send (internet?)"
       fi; pause ;;
    6) rm -f "$TOKEN_FILE"; echo "  Token removed."; pause; exit 0 ;;
    q|Q) exit 0 ;;
  esac
done
