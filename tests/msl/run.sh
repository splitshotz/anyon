#!/bin/bash
# run.sh <mslc>: compile the shader constructs real games use; every one is accepted by Apple's compiler (they come from shipped programs).
# Each once plainly and once with the options of the engine.
n=0; for f in "$(dirname "$0")"/*.metal; do for heap in "" --argument-buffers-tier2; do o=$("$1" --mask-grid-size $heap -o /dev/null "$f" 2>&1) && echo "ok    $(basename $f) $heap" || { n=$((n+1)); echo "FAIL  $(basename $f) $heap: $(echo "$o" | head -1 | sed 's/.*metal:/line /' | cut -c1-170)"; }; done; done; exit $n
