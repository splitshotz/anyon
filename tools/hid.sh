#!/bin/bash
# hid.sh <command...>: run a command on a hidden gamescope display (no window appears) and return its output and status
. "$(dirname "$(realpath "$0")")/testenv.sh"
f=$(mktemp); timeout ${HT:-90} gamescope --backend headless -W 1280 -H 800 -- sh -c 'o=$0; unset WAYLAND_DISPLAY GAMESCOPE_WAYLAND_DISPLAY; "$@" >$o 2>&1; echo $? >$o.rc' $f "$@" >/dev/null 2>&1
cat $f; rc=$(cat $f.rc 2>/dev/null || echo 124); rm -f $f $f.rc; exit $rc
