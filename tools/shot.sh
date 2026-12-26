#!/bin/bash
# shot.sh <seconds> <out.png> <command...>: run a command on a hidden gamescope display, then save the composited picture
# (reading X windows directly misses GPU-drawn child windows).
# always the development engine and the test home, never the apps and data the user has
. "$(dirname "$(realpath "$0")")/testenv.sh"
A=~/.local/share/anyon; export ANYON_HOME=${ANYON_TEST_HOME:-$A/testhome} ANYON_ENGINE=${ANYON_ENGINE:-$A/engines/dev}
exec 9>$A/engine.lock; flock -s 9
s=$1; o=$(realpath -m "$2"); shift 2; d=$(mktemp); rm -f "$o"
gamescope --backend headless -W 1280 -H 800 -- sh -c 'echo "D=$DISPLAY G=$GAMESCOPE_WAYLAND_DISPLAY" >$0; unset WAYLAND_DISPLAY GAMESCOPE_WAYLAND_DISPLAY; exec "$@"' $d "$@" >"${o%.png}.log" 2>&1 9>&- & p=$!
sleep $s; . $d; rm $d
# once our display is gone its name may belong to another test's, so only a live one is photographed
kill -0 $p 2>/dev/null && [ -n "$G" ] && GAMESCOPE_WAYLAND_DISPLAY=$G timeout 5 gamescopectl screenshot "$o" >/dev/null 2>&1; for i in 1 2 3 4 5 6; do [ -s "$o" ] && break; sleep .5; done; sleep .5
[ -s "$o" ] && identify -format '%f %wx%h, %k colours\n' "$o" || echo "no picture"
kill -0 $p 2>/dev/null && echo "still running" || echo "exited"; kill $p 2>/dev/null; wait $p 2>/dev/null
