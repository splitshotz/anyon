#!/bin/bash
# guitest.sh <test name>...: run built Mac test programs (tools/macbuild.sh) that need a display, on a hidden one
. "$(dirname "$(realpath "$0")")/testenv.sh"
A=~/.local/share/anyon; l=$(mktemp)
timeout ${T:-60} gamescope --backend headless -W 1280 -H 800 -- sh -c 'unset WAYLAND_DISPLAY; for t in "$@"; do echo "== $t"; "$0" ~/.local/share/anyon/tests/$t 2>&1 | tail -${N:-6}; done' "$(cd "$(dirname "$0")"; pwd)/run.sh" "$@" >$l 2>/dev/null
sed -n '/^== /,$p' $l | grep -avE '^\[gamescope|^\(EE\)|xkbcomp|^>|Errors from' ; rm $l
