#!/bin/bash
# waylandrun.sh <mac program> [args]: like run.sh, for the *-wayland.sh tests: the program gets the test compositor that they name in the environment
: "${WAYLAND_DISPLAY:?is the socket of a test compositor}"
case "$WAYLAND_DISPLAY:$XDG_RUNTIME_DIR" in *:/run/user/*) echo "that is the desktop, not a test compositor"; exit 2 ;; esac
export ANYON_ENV="$ANYON_ENV DARLING_APPKIT_BACKEND=wayland WAYLAND_DISPLAY=$WAYLAND_DISPLAY"; unset DISPLAY
exec "$(dirname "$(realpath "$0")")/run.sh" "$@"
