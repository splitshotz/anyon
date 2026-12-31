#!/bin/bash
# hyprshot.sh <seconds> <out.png> <command...>: like shot.sh, but the program is a native Wayland client of a hidden Hyprland, as on a person's desktop
#                          (shot.sh and the rest go through X11). Prints the windows too. Needs Hyprland, KWin, grim and jq.
. "$(dirname "$(realpath "$0")")/testenv.sh"
A=~/.local/share/anyon; export ANYON_HOME=${ANYON_TEST_HOME:-$A/testhome} ANYON_ENGINE=${ANYON_ENGINE:-$A/engines/dev}
exec 9>$A/engine.lock; flock -s 9
s=$1; o=$(realpath -m "$2"); shift 2; rm -f "$o"; T=$(mktemp -d /tmp/hs.XXXXXX); mkdir -m 700 "$T/run"
cat >"$T/h.lua" <<'C'
hl.monitor({ output = "", mode = "1280x800@60", position = "0x0", scale = 1 })
hl.config({ xwayland = { enabled = false }, animations = { enabled = false }, misc = { disable_hyprland_logo = true, disable_splash_rendering = true },
  ecosystem = { no_update_news = true, no_donation_nag = true } })
C
# windows keep the size they ask for with HYPR_FLOAT=1; otherwise Hyprland tiles them, which resizes most as they open
[ -n "${HYPR_FLOAT:-}" ] && echo 'hl.window_rule({ name = "float", match = { class = ".*" }, float = true })' >>"$T/h.lua"
unset WAYLAND_DISPLAY DISPLAY HYPRLAND_INSTANCE_SIGNATURE; export XDG_RUNTIME_DIR=$T/run
# Hyprland needs a screen or a desktop to be a window of: a hidden KWin
wait_for() { for _ in $(seq 75); do [ -S "$T/run/$1" ] && return; sleep .2; done; echo "$1 did not start"; tail -5 "$T"/*.txt; exit 1; }
trap 'kill $p $h 2>/dev/null; wait $p $h 2>/dev/null; kill $k 2>/dev/null; wait $k 2>/dev/null; rm -rf "$T"' EXIT
kwin_wayland --virtual --no-lockscreen --no-global-shortcuts --width 1280 --height 800 --socket parent >"$T/kwin.txt" 2>&1 9>&- & k=$!
wait_for parent
WAYLAND_DISPLAY=parent Hyprland --config "$T/h.lua" >"$T/hyprland.txt" 2>&1 9>&- & h=$!
w=wayland-1; for _ in $(seq 75); do n=$(find "$T/run" -name 'wayland-?' | head -1); [ -n "$n" ] && w=${n##*/} && break; sleep .2; done; wait_for "$w"
sleep 1; HYPRLAND_INSTANCE_SIGNATURE=$(ls "$T/run/hypr" | head -1); export HYPRLAND_INSTANCE_SIGNATURE WAYLAND_DISPLAY=$w
env -u HYPRLAND_INSTANCE_SIGNATURE WAYLAND_DISPLAY="$T/run/$w" "$@" >"${o%.png}.log" 2>&1 9>&- & p=$!
# For a short-lived scene, capture just after a test milestone, but still give
# the program the full interval to finish its remaining assertions.
if [ -n "${HYPR_SHOT_AFTER:-}" ]; then
  sleep "$s" & timer=$!
  while kill -0 "$timer" 2>/dev/null && kill -0 "$p" 2>/dev/null; do
    if grep -aqFx -- "$HYPR_SHOT_AFTER" "${o%.png}.log"; then
      sleep .25
      timeout 10 grim "$o" || { wait "$timer"; exit 1; }
      break
    fi
    sleep .05
  done
  wait "$timer"
  [ -s "$o" ] || { echo "could not capture after $HYPR_SHOT_AFTER"; exit 1; }
else
  sleep "$s"; timeout 10 grim "$o"
fi
hyprctl clients -j | jq -r '.[]|"window \(.size[0])x\(.size[1]) \(.title)"'
[ -s "$o" ] && identify -format '%f %wx%h, %k colours\n' "$o" || echo "no picture"
kill -0 $p 2>/dev/null && echo "still running" || echo "exited"
