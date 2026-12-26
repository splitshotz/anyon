#!/bin/bash
# b.sh: build.sh -k 0 with a short summary of what failed
cd "$(dirname "$0")/.."; tools/build.sh -k 0 "$@" >/dev/null 2>&1; rc=$?; echo "build rc $rc"
grep -E '^FAILED' build.last.log | cut -c1-200; grep -E 'error:|undefined symbol|Undefined' build.last.log | sort -u | cut -c1-300 | head -60; tail -1 build.last.log | cut -c1-200
