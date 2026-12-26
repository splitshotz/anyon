#!/bin/bash
# batch.sh <seconds> <app[:arg]>...: shot.sh for several installed test apps, five at a time, with the first load error of each
cd "$(dirname "$0")/.."; O=~/.local/share/anyon/shots; s=$1; shift; i=0
one(){ local id=${1%%:*} arg=; [[ $1 == *:* ]] && arg=${1#*:}; r=$(tools/shot.sh $s $O/$id.png target/release/anyon run "$id" $arg 2>/dev/null | tr '\n' ' ')
 w=$(grep -aoE "Symbol not found: \S+|Library not loaded: \S+|\S+\]: unrecognized selector[^\"]{0,90}|reason: '.{0,140}|Fatal error:.{0,120}|panicked at.*|signal [0-9]+|SIG[A-Z]+" $O/$id.log | sort -u | head -3 | cut -c1-170 | tr '\n' ';'); printf '%-28s %-58s %s\n' "$id" "$r" "$w"; }
for a in "$@"; do one "$a" & i=$((i+1)); [ $((i%5)) = 0 ] && wait; done; wait
