#!/bin/bash
# run.sh <mslc>: compile the shader constructs real games use; every one is accepted by Apple's compiler (they come from shipped programs)
n=0; for f in "$(dirname "$0")"/*.metal; do o=$("$1" --mask-grid-size -o /dev/null "$f" 2>&1) && echo "ok    $(basename $f)" || { n=$((n+1)); echo "FAIL  $(basename $f): $(echo "$o" | head -1 | sed 's/.*metal:/line /' | cut -c1-170)"; }; done; exit $n
