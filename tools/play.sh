#!/bin/bash
# play.sh <folder for pictures> <app id> <step>...: start an app on a hidden display and use it, then end it. Steps, in order:
#   wait:<seconds>  click:<x>,<y>  move:<x>,<y>  key:<name>  hold:<name>,<seconds>  type:<text>  shot:<name>
#   open:<file or link>  (as the desktop does for an app that is open; one before all other steps is what the app is started with)
# play.sh -k <folder> <app id> <step>...: the same, but keep it running (15 minutes at most) for
# play.sh -c <folder> <step>...: more steps, and
# play.sh -q <folder>: the end.
# No message bus is there for the app, so nothing reaches the desktop, unless ANYON_TEST_BUS is the address of another one: only one made with
# dbus-run-session --config-file=tools/testbus.conf, see there.
# The input goes to that display's own X server, never to the desktop. The home is ANYON_TEST_HOME, the engine ANYON_ENGINE.
. "$(dirname "$(realpath "$0")")/testenv.sh"
trap "" PIPE # a reader that stops early must not leave the app running
cd "$(dirname "$0")/.."; A=~/.local/share/anyon; export ANYON_HOME=${ANYON_TEST_HOME:-$A/testhome} ANYON_ENGINE=${ANYON_ENGINE:-$A/engines/dev}
case $1 in -k|-c|-q) m=$1; shift;; *) m=;; esac
o=$(realpath -m "$1"); shift
end() { pkill -TERM -P $p 2>/dev/null; for i in $(seq 50); do kill -0 $p 2>/dev/null || break; sleep .1; done; rm -f "$o/session"; }
if [ "$m" = -c ] || [ "$m" = -q ]; then
	[ -s "$o/session" ] || { echo "nothing runs for $o"; exit 1; }
	. "$o/session"; grep -qz play-session "/proc/$p/cmdline" 2>/dev/null || { echo "it has exited"; rm -f "$o/session"; exit 1; }
	[ "$m" = -q ] && { end; exit; }
else
	id=$1; shift; ANYON_OPEN=(); case $1 in open:*) ANYON_OPEN=("${1#open:}"); shift;; esac; mkdir -p "$o"; d=$(mktemp)
	# The outer shell holds the engine lock as long as the app runs; the app's own processes do not get it.
	setsid bash -c 'exec 9>"$1"; flock -s 9; d=$2; shift 2
		timeout 900 gamescope --backend headless -W 1280 -H 800 -- sh -c '\''echo "D=$DISPLAY G=$GAMESCOPE_WAYLAND_DISPLAY" >$0; unset WAYLAND_DISPLAY GAMESCOPE_WAYLAND_DISPLAY; exec "$@"'\'' $d "$@" 9>&-; exit' play-session $A/engine.lock $d target/release/anyon run "$id" "${ANYON_OPEN[@]}" >"$o/log" 2>&1 & p=$!
	for i in $(seq 100); do [ -s $d ] && break; sleep .1; done; . $d; rm $d
	[ -n "$D" ] && [ "$D" != "$DISPLAY" ] || { echo "no display of its own"; end; exit 1; }
	echo "D=$D G=$G p=$p id=$id" >"$o/session"
fi
x() { DISPLAY=$D xdotool "$@"; }
for s; do
	kill -0 $p 2>/dev/null || { echo "exited before $s"; break; }
	v=${s#*:}
	case $s in
	wait:*) sleep $v;;
	move:*) x mousemove ${v/,/ };;
	click:*) x mousemove ${v/,/ }; sleep .3; x mousedown 1; sleep .1; x mouseup 1;;
	key:*) x keydown $v; sleep .1; x keyup $v;;
	open:*) timeout 40 target/release/anyon run --from-menu "$id" "$v" 9>&- || echo "open: failed ($?)";;
	hold:*) x keydown ${v%,*}; sleep ${v#*,}; x keyup ${v%,*};;
	type:*) x type --delay 60 "$v";;
	shot:*) rm -f "$o/$v.png"; GAMESCOPE_WAYLAND_DISPLAY=$G timeout 5 gamescopectl screenshot "$o/$v.png" >/dev/null 2>&1; for i in $(seq 20); do [ -s "$o/$v.png" ] && break; sleep .2; done; sleep .4; identify -format '%f %wx%h, %k colours\n' "$o/$v.png" 2>/dev/null || echo "$v: no picture";;
	*) echo "unknown step $s";;
	esac
done
kill -0 $p 2>/dev/null && echo "still running" || echo exited
[ -n "$m" ] || end
