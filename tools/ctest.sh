#!/bin/bash
# ctest.sh <file.c|m>...: build small Mac tests with the frameworks their "// CFLAGS:" line names (or $FW) and run each on a hidden display
P=$(cd "$(dirname "$0")/.."; pwd); R=${ANYON_ENGINE:-$HOME/.local/share/anyon/engines/dev}/libexec/darling
for s in "$@"; do
 o=$(ANYON_LINK=${R%/libexec/darling} $P/tools/macbuild.sh "$s" -L $R/usr/lib -F $R/System/Library/PrivateFrameworks $(sed -n 's|^// CFLAGS:||p' "$s" | grep -oE -- '-framework [A-Za-z]+') $FW 2>&1); [ -x "${o##*$'\n'}" ] || { echo "BUILD $(basename $s): $o" | head -12; continue; }
 r=$($P/tools/hid.sh $P/tools/run.sh "${o##*$'\n'}" 2>&1); rc=$?; echo "== ${s##*/} rc=$rc"; echo "$r" | grep -a . | tail -${N:-15} | cut -c1-300
done
