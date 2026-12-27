#!/bin/bash
# swiftui.sh [name...]: Darling's and our SwiftUI programs (overlays/tests/swiftui_gui_<name>.swift, default: all), six at a time on hidden displays.
#                       One line each, the output is in ~/.local/share/anyon/shots/swiftui
cd "$(dirname "$0")/.."; . tools/testenv.sh; export ANYON_ENGINE=${ANYON_ENGINE:-$HOME/.local/share/anyon/engines/dev}
SRC=engine/src/external/swift/overlays/tests; O=~/.local/share/anyon/shots/swiftui; mkdir -p "$O"
[ $# -gt 0 ] || set -- $(cd $SRC; ls swiftui_gui_*.swift | sed 's/^swiftui_gui_//; s/\.swift$//')
one() { # <slot> <name>
  local n=swiftui_gui_$2
  DPREFIX=$HOME/.local/share/anyon/testhome/prefixes/ui$1 HT=${HT:-100} tools/swifttest.sh $SRC/$n.swift >"$O/$n.txt" 2>&1
  [ "$(grep -ac "^PASS: $n" "$O/$n.txt")" = 1 ] && echo "PASS $n" || { echo "FAIL $n: see $O/$n.txt"; grep -a '^FAIL' "$O/$n.txt" | sed 's/^/     /' | head -5; }
}
export -f one; export SRC O
printf '%s\n' "$@" | xargs -P 6 --process-slot-var=SLOT -I{} bash -c 'one $SLOT {}'
