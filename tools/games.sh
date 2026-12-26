#!/bin/bash
# games.sh <folder for pictures> <app id>...: start apps from the test home, three at a time, and say what stopped each one
cd "$(dirname "$0")/.."; A=~/.local/share/anyon; o=$(realpath -m "$1"); shift; mkdir -p "$o"
export A o; printf '%s\n' "$@" | xargs -P 3 --process-slot-var=SLOT -I{} bash -c 'h=(a b c); r=$(ANYON_TEST_HOME=$A/testhome-new${h[$SLOT]} tools/shot.sh ${T:-32} "$o/{}.png" target/release/anyon run "{}" 2>&1 | tr "\n" " "); echo "{}: $r"
grep -aE "cannot be used|mslc could not|panicked|Terminating|terminate called|Symbol not found|Library not loaded" "$o/{}.log" | cut -c1-230 | sort | uniq -c | sort -rn | head -${N:-4}'
