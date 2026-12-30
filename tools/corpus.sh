#!/bin/bash
# corpus.sh <mslc> [folder]: compile every shader recorded from real programs; how many work, and what stops the others
# As the engine does it (newLibraryWithSource in MTLDevice.mm), but a file counts only if all of it compiles. FLAGS= replaces the option.
export f=${FLAGS---argument-buffers-tier2}; r=${CORPUS_RESULT:-/tmp/corpus.txt}; m=$(realpath "$1"); d=${2:-~/.local/share/anyon/metalcorpus}; export m
find "$d" -name '*.metal' -size +0 | sort | xargs -P 16 -I{} sh -c 't=$(mktemp); o=$(timeout 40 "$m" --mask-grid-size $f -V -o "$t" "$1" 2>&1) && echo "OK|$1" || echo "FAIL|$1|$(echo "$o" | grep -v "^mslc: wrote" | head -1 | sed "s/.*\.metal:[ 0-9:]*//")"; rm -f "$t"' x {} 2>/dev/null >"$r"
echo "$(grep -c '^OK' $r) of $(wc -l <$r) compile"
grep '^FAIL' $r | cut -d'|' -f3- | sed 's/"[^"]*"/"X"/g; s/[0-9]\+/N/g' | cut -c1-170 | sort | uniq -c | sort -rn | head -${N:-40}
