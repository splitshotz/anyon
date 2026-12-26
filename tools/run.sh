#!/bin/bash
# run.sh <mac program> [args]: run it in the shared test prefix with a minimal environment
A=~/.local/share/anyon; E=${ANYON_ENGINE:-$A/engines/dev}
exec 9>$A/engine.lock; flock -s 9
env -i HOME=$HOME PATH=$PATH USER=$USER LANG=$LANG DISPLAY=$DISPLAY XDG_RUNTIME_DIR=$XDG_RUNTIME_DIR DARLING_ROOTLESS=1 DPREFIX=${DPREFIX:-$A/testhome/prefixes/test} $ANYON_ENV timeout ${T:-40} $E/bin/darling exec "$@" 9>&-
