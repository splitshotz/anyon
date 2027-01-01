#!/bin/bash
# swiftui.sh [name...]: Darling's and our SwiftUI programs (overlays/tests/swiftui_gui_<name>.swift, default: all), six at a time on hidden displays.
#                       One line each, the output is in ~/.local/share/anyon/shots/swiftui
cd "$(dirname "$0")/.."; . tools/testenv.sh; export ANYON_ENGINE=${ANYON_ENGINE:-$HOME/.local/share/anyon/engines/dev}
SRC=engine/src/external/swift/overlays/tests; O=~/.local/share/anyon/shots/swiftui; mkdir -p "$O"
if [ $# = 0 ]; then
  shopt -s nullglob
  for file in "$SRC"/swiftui_gui_*.swift; do
    name=${file##*/swiftui_gui_}
    set -- "$@" "${name%.swift}"
  done
  [ $# -gt 0 ] || { echo "FAIL SwiftUI: no tests found in $SRC"; exit 1; }
fi
one() { # <slot> <name>
  local n=swiftui_gui_$2
  if DPREFIX=$HOME/.local/share/anyon/testhome/prefixes/ui$1 HT=${HT:-100} tools/swifttest.sh "$SRC/$n.swift" >"$O/$n.txt" 2>&1 &&
     [ "$(grep -aFxc "PASS: $n" "$O/$n.txt")" = 1 ] && ! grep -aq '^FAIL' "$O/$n.txt"; then
    echo "PASS $n"
  else
    echo "FAIL $n: see $O/$n.txt"
    grep -a '^FAIL' "$O/$n.txt" | sed 's/^/     /' | head -5
    return 1
  fi
}
export -f one; export SRC O
printf '%s\0' "$@" | xargs -0 -n 1 -P 6 --process-slot-var=SLOT bash -c 'one "$SLOT" "$1"' _
