#!/bin/bash
# Fetch every engine submodule (shallow), retrying failures, a few at a time.
cd "$(dirname "$0")/../engine" || exit 1
for r in 1 2 3 4 5; do
  mapfile -t T < <(git submodule status | awk '/^-/{print $2}'); echo "round $r: ${#T[@]} left"; [ ${#T[@]} = 0 ] && break
  printf '%s\n' "${T[@]}" | xargs -P 6 -I{} sh -c 'timeout 600 git submodule update --init --depth 1 -- "{}" >/dev/null 2>&1 || echo "retry {}"'
done
for m in $(git submodule foreach --quiet 'test -f .gitmodules && echo $sm_path'); do (cd $m && echo "nested $m" && git submodule update --init --recursive --depth 1 2>&1 | grep -iE "fatal|error"); done
du -sh .
