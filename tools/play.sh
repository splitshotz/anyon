#!/bin/bash
# play.sh <folder for pictures> <app id> <step>...: start an app on a hidden display and use it. Steps, in order:
#   wait:<seconds>  click:<x>,<y>  move:<x>,<y>  key:<name>  hold:<name>,<seconds>  type:<text>  shot:<name>
# The input goes to that display's own X server, never to the desktop. The home is ANYON_TEST_HOME, the engine ANYON_ENGINE.
cd "$(dirname "$0")/.."; A=~/.local/share/anyon; export ANYON_HOME=${ANYON_TEST_HOME:-$A/testhome} ANYON_ENGINE=${ANYON_ENGINE:-$A/engines/dev}
exec 9>$A/engine.lock; flock -s 9
o=$(realpath -m "$1"); id=$2; shift 2; mkdir -p "$o"; d=$(mktemp)
PULSE_SERVER=unix:/nonexistent gamescope --backend headless -W 1280 -H 800 -- sh -c 'echo "D=$DISPLAY G=$GAMESCOPE_WAYLAND_DISPLAY" >$0; unset WAYLAND_DISPLAY GAMESCOPE_WAYLAND_DISPLAY; exec "$@"' $d target/release/anyon run "$id" >"$o/log" 2>&1 9>&- & p=$!
for i in $(seq 50); do [ -s $d ] && break; sleep .1; done; . $d; rm $d
[ -n "$D" ] && [ "$D" != "$DISPLAY" ] || { echo "no display of its own"; kill $p; exit 1; }
x() { DISPLAY=$D xdotool "$@"; }
for s; do
	kill -0 $p 2>/dev/null || { echo "exited before $s"; break; }
	v=${s#*:}
	case $s in
	wait:*) sleep $v;;
	move:*) x mousemove ${v/,/ };;
	click:*) x mousemove ${v/,/ }; sleep .3; x mousedown 1; sleep .1; x mouseup 1;;
	key:*) x keydown $v; sleep .1; x keyup $v;;
	hold:*) x keydown ${v%,*}; sleep ${v#*,}; x keyup ${v%,*};;
	type:*) x type --delay 60 "$v";;
	shot:*) rm -f "$o/$v.png"; GAMESCOPE_WAYLAND_DISPLAY=$G timeout 5 gamescopectl screenshot "$o/$v.png" >/dev/null 2>&1; for i in $(seq 20); do [ -s "$o/$v.png" ] && break; sleep .2; done; sleep .4; identify -format '%f %wx%h, %k colours\n' "$o/$v.png" 2>/dev/null || echo "$v: no picture";;
	*) echo "unknown step $s";;
	esac
done
kill -0 $p 2>/dev/null && echo "still running" || echo exited; kill $p 2>/dev/null; wait $p 2>/dev/null
