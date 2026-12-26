#!/bin/bash
# engine.sh get: download Darling at the version Anyon builds on, into engine/, and apply patches/ (several GB).
# engine.sh save: write the committed changes in engine/ back to patches/.
# engine.sh check: patches/ gives exactly the committed source in engine/.
set -e; cd "$(dirname "$0")/.."; P=$PWD/patches
file() { [ "$1" = . ] && echo darling || basename "$1"; }
case $1 in
get)
  [ -e engine ] && { echo "engine/ exists already"; exit 1; }
  read -r _ base <"$P/versions"; git init -q engine; cd engine; git remote add origin https://github.com/darlinghq/darling.git
  git fetch -q --depth 1 origin "$base"; git checkout -q -b anyon FETCH_HEAD; git submodule update --init --recursive --depth 1 --jobs 8
  while read -r path base; do
    [ "$(git -C "$path" rev-parse HEAD)" = "$base" ] || { echo "$path is not at $base"; exit 1; }
    [ "$path" = . ] || git -C "$path" checkout -q -b anyon; git -C "$path" apply --index "$P/$(file "$path").patch"; echo "patched $path"
  done <"$P/versions";;
save)
  while read -r path base; do git -C "engine/$path" diff --binary --full-index --ignore-submodules "$base" HEAD >"$P/$(file "$path").patch"; done <"$P/versions"; wc -c "$P"/*.patch;;
check)
  while read -r path base; do
    export GIT_INDEX_FILE=$(mktemp -u); git -C "engine/$path" read-tree "$base"; git -C "engine/$path" apply --cached "$P/$(file "$path").patch"
    git -C "engine/$path" diff --cached --quiet --ignore-submodules HEAD && echo "same: $path" || { echo "DIFFERENT: $path"; bad=1; }; rm -f "$GIT_INDEX_FILE"
  done <"$P/versions"; exit ${bad:-0};;
*) sed -n 2,4p "$0"; exit 2;;
esac
