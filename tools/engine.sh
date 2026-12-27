#!/bin/bash
# engine.sh get [part...]: download the engine's source into engine/ and apply patches/. All of it is several GB; a part is a name from
#                          patches/versions, such as mslc or cocotron, and is enough to work on that part's own tests.
# engine.sh export <task>-<name> [part...]: write your commits in engine/ that patches/ lacks to patches/queue/<task>-<name>/
# engine.sh sync:   after a git pull: bring engine/ to what patches/ holds now. Refuses if that would drop work that is not exported.
# engine.sh check:  patches/ gives exactly the committed source in engine/
# engine.sh save:   for maintainers, before a release: fold everything, the queue too, into the one patch of each part
# engine.sh adopt [commit]: for maintainers: take over Darling's newest state (or that commit) with the versions of its parts that belong to it.
#                          Where both sides changed the same lines it stops: resolve and commit there, then run it again without the commit.
# See "Engine changes" in CONTRIBUTING.md and "Taking over Darling's changes" in docs/MAINTAINING.md.
set -euo pipefail; cd "$(dirname "$0")/.."; P=${ANYON_PATCHES:-$PWD/patches}; E=${ANYON_SOURCE:-$PWD/engine}; Q=$P/queue
die() { echo "engine.sh: $*" >&2; exit 1; }
name() { [ "$1" = . ] && echo darling || basename "$1"; }
here() { [ -e "$E/$1/.git" ]; }
all() { while read -r path base url; do "$@" </dev/null; done <"$P/versions"; }
wanted() { local w; [ $# = 0 ] && return 0; for w; do [ "$w" = "$(name "$path")" ] && return 0; done; return 1; }
queue() { local d; for d in "$Q"/[0-9]*/; do [ -d "$d" ] && basename "$d"; done; return 0; }
hash() { cat "$Q/$1"/*.patch | sha256sum | cut -d' ' -f1; }
applied() { for q in $(queue); do echo "$q $(hash "$q")"; done >"$E/.anyon-queue"; }
g() { git -C "$E/$path" -c user.name=anyon -c user.email=anyon@localhost -c core.hooksPath=/dev/null "$@"; }

has() { g cat-file -e "$1^{commit}" 2>/dev/null; }
present_part() { here "$path" || die "this needs all parts; engine/$path is missing"; }
fetch() { has "$1" || g fetch -q --no-recurse-submodules "${@:2}" "$url" "$1" || die "cannot get $1 of $(name "$path")"; }
listed() { local p=$1; [ "$path" = . ] || p=$path/$1; grep -q "^$p " "$P/versions"; }
links() { g ls-tree -r "$1" | awk '$2=="commit"{print $3, $4}'; } # submodules: commit and path
# Submodules that we do not change follow Darling's. Fetches only what is missing.
submodules_part() {
  here "$path" || return 0; local c p; local -a old=()
  while read -r c p; do listed "$p" || [ "$(git -C "$E/$path/$p" rev-parse -q --verify HEAD 2>/dev/null)" = "$c" ] && [ -e "$E/$path/$p/.git" ] || listed "$p" || old+=("$p"); done < <(links HEAD)
  [ ${#old[@]} = 0 ] || { echo "$(name "$path"): ${#old[@]} submodules to update"; g submodule -q sync -- "${old[@]}"; g submodule -q update --init --recursive --depth 1 --jobs 8 -- "${old[@]}"; }
}

# The source of $path as patches/ describes it, without the queued change $1, as a git tree. Submodules that are parts of ours stay as they are.
tree() {
  local skip=${1:-} f n c p; n=$(name "$path"); export GIT_INDEX_FILE; GIT_INDEX_FILE=$(mktemp -u)
  fetch "$base" --depth 1; g read-tree "$base"
  for f in "$P/$n.patch" $([ "$path" = . ] && ls "$P"/vendor/*.patch 2>/dev/null) $(for q in $(queue); do [ "$q" = "$skip" ] || echo "$Q/$q/$n.patch"; done); do
    [ -s "$f" ] || continue
    g apply --cached --whitespace=nowarn "$f" || { rm -f "$GIT_INDEX_FILE"; die "${f#"$P"/} does not apply to $n"; }
  done
  links HEAD | while read -r c p; do ! listed "$p" || echo "160000 $c 0	$p"; done | g update-index --index-info
  g write-tree; rm -f "$GIT_INDEX_FILE"; unset GIT_INDEX_FILE
}
head_tree() { g rev-parse "HEAD^{tree}"; }
mark() { g update-ref refs/anyon/saved HEAD; }
advance() { # commit tree $1 on top and check it out
  [ "$1" = "$(head_tree)" ] || g merge -q --ff-only "$(g commit-tree "$1" -p HEAD -m "Sync with patches/")"; mark
}

get_part() {
  wanted "$@" || return 0
  here "$path" && die "engine/$path exists already"
  mkdir -p "$E/$path"; g init -q; g remote add origin "$url"; g fetch -q --depth 1 origin "$base"; g checkout -q -b anyon FETCH_HEAD
  local t; t=$(tree); advance "$t"; echo "ready: $(name "$path") in engine/$path"
}
patch_part() {
  [ "$(g rev-parse HEAD)" = "$base" ] || [ "$path" = . ] || die "$path is not at $base"
  [ "$path" = . ] || g checkout -q -b anyon; local t; t=$(tree); advance "$t"; echo "ready: $(name "$path")"
}
clean_part() { here "$path" || return 0; [ -z "$(g status --porcelain --untracked-files=no --ignore-submodules=all)" ] || die "engine/$path has changes that are not committed"; }
exported_part() {
  here "$path" || return 0
  g rev-parse -q --verify refs/anyon/saved >/dev/null || die "$(name "$path") was not made by this engine.sh: maintainers run save, others get it again"
  [ "$(head_tree)" = "$(g rev-parse 'refs/anyon/saved^{tree}')" ] || die "$(name "$path") has commits that are not in patches/: export them first"
}
sync_part() { here "$path" || return 0; local t; t=$(tree); [ "$t" = "$(head_tree)" ] || echo "updated: $(name "$path")"; advance "$t"; }
# A changed submodule that patches/versions does not list would be lost without a word.
strays() {
  local s; here . || return 0
  for s in $(git -C "$E" diff --raw --no-abbrev "$(sed -n 's/^\. \([0-9a-f]*\).*/\1/p' "$P/versions")" --ignore-submodules=dirty | awk '$2==160000{print $6}'); do
    grep -q "^$s " "$P/versions" || die "$s has commits but is not in patches/versions: add its path, the commit it started from and its address there"
  done
}
export_part() {
  wanted "${parts[@]}" && here "$path" || return 0
  local t o; t=$(tree "$new"); o=$Q/$new/$(name "$path").patch
  if [ "$t" = "$(head_tree)" ]; then rm -f "$o"; else mkdir -p "$Q/$new"; g diff --binary --full-index "$t" HEAD >"$o"; echo "$(grep -c '^+[^+]' "$o" || true) lines added: ${o#"$PWD"/}"; fi
}
save_part() {
  here "$path" || die "save needs all parts; engine/$path is missing"
  local n; n=$(name "$path")
  if [ "$path" = . ]; then
    g diff --binary --full-index --ignore-submodules "$base" HEAD -- . ':!src/external/clapack' >"$P/$n.patch"
    mkdir -p "$P/vendor"; g diff --binary --full-index "$base" HEAD -- src/external/clapack >"$P/vendor/clapack.patch"; [ -s "$P/vendor/clapack.patch" ] || rm "$P/vendor/clapack.patch"
  else g diff --binary --full-index --ignore-submodules "$base" HEAD >"$P/$n.patch"; fi
  mark
}
# The commit of $1 that belongs to commit $2 of Darling: what its parent has recorded for it, and so on upwards.
pin() {
  local want=$1 top=$2 path base url parent=. at c
  [ "$want" != . ] || { echo "$top"; return; }
  while read -r path base url; do case $want in "$path"/*) [ ${#path} -le ${#parent} ] || parent=$path;; esac; done <"$P/versions"
  at=$(pin "$parent" "$top"); path=$parent; url=$(awk -v p="$parent" '$1==p{print $3}' "$P/versions"); fetch "$at"
  c=$(g rev-parse -q --verify "$at:${want#"$parent"/}") || die "Darling has no $want any more"; echo "$c"
}
adopt_part() {
  local to c p f; to=$(pin "$path" "$target")
  # taken before Darling recorded it: do not go back
  if has "$to" && has "$base" && g merge-base --is-ancestor "$to" "$base"; then to=$base; fi
  echo "$path $to $url" >>"$E/.anyon-versions"; fetch "$to"
  if g rev-parse -q --verify MERGE_HEAD >/dev/null; then echo "NOT FINISHED: engine/$path: commit the merge"; bad=1; return 0; fi
  if ! g merge-base --is-ancestor "$to" HEAD; then
    g update-ref refs/anyon/before-adopt HEAD
    # A download without history does not know how the two are related.
    g merge-base --is-ancestor "$base" "$to" || ! g rev-parse --is-shallow-repository | grep -q true || g fetch -q --unshallow --no-recurse-submodules "$url" "$to"
    if ! g merge -q --no-ff --no-commit "$to" >/dev/null 2>&1; then g rev-parse -q --verify MERGE_HEAD >/dev/null || die "cannot merge $(name "$path")"; fi
    # Our own parts are merged by themselves: here only what is recorded for them, which is ours.
    while read -r c p; do ! listed "$p" || { g rm -q --cached --ignore-unmatch -- "$p" >/dev/null 2>&1 || true; g update-index --add --cacheinfo "160000,$c,$p"; }; done < <(links HEAD)
    f=$(g diff --name-only --diff-filter=U)
    if [ -n "$f" ]; then echo "CONFLICTS in engine/$path:"; echo "$f"; bad=1; return 0; fi
    g commit -q --no-verify -m "Take over Darling's changes"; echo "merged: $(name "$path")"
  fi
}
check_part() { here "$path" || return 0; local t; t=$(tree) || return 1; if [ "$t" = "$(head_tree)" ]; then echo "same: $(name "$path")"; else echo "DIFFERENT: $(name "$path")"; bad=1; fi; }

cmd=${1:-}; shift || true; bad=0
case $cmd in
get)
  if [ $# = 0 ]; then
    [ ! -e "$E" ] || die "engine/ exists already"
    read -r _ base url <"$P/versions"; path=.; mkdir -p "$E"; g init -q; g remote add origin "$url"; g fetch -q --depth 1 origin "$base"; g checkout -q -b anyon FETCH_HEAD
    g submodule update --init --recursive --depth 1 --jobs 8; all patch_part
  else
    for w; do found=; while read -r path base url; do [ "$w" != "$(name "$path")" ] || found=1; done <"$P/versions"; [ -n "$found" ] || die "no part is called $w: see patches/versions"; done
    all get_part "$@"
  fi; applied;;
export)
  new=${1:-}; [[ $new =~ ^[0-9]{4,}-[a-z0-9-]+$ ]] || die "name the change after its task, with at least four digits: 0123-short-name"; shift; parts=("$@")
  strays; all clean_part; mkdir -p "$Q"; all export_part; rmdir "$Q/$new" 2>/dev/null || true
  [ -d "$Q/$new" ] || { echo "nothing to export"; exit; }
  if [ ${#parts[@]} = 0 ]; then while read -r path base url; do if here "$path"; then mark; fi; done <"$P/versions"; applied; fi;;
sync) all clean_part; all exported_part; all sync_part; all submodules_part; applied;;
check) strays; all check_part; exit $bad;;
save)
  strays; all clean_part; touch "$E/.anyon-queue"
  for q in $(queue); do if grep -q "^$q " "$E/.anyon-queue"; then grep -qx "$q $(hash "$q")" "$E/.anyon-queue" || die "$q changed since the last sync"; fi; done
  all save_part; for q in $(queue); do if grep -q "^$q " "$E/.anyon-queue"; then rm -r "${Q:?}/$q"; echo "folded in: $q"; else echo "left in the queue, not in engine/ yet: $q"; fi; done
  applied; find "$P" -name "*.patch" -size +0 -exec wc -c {} +;;
adopt)
  all present_part
  if [ -s "$E/.anyon-adopt" ]; then [ $# = 0 ] || die "$(cat "$E/.anyon-adopt") is not finished yet"; target=$(cat "$E/.anyon-adopt")
  else
    [ -z "$(queue)" ] || die "fold the queue in first: save"; strays; all clean_part; all exported_part
    read -r path base url <"$P/versions"; target=${1:-$(git ls-remote "$url" HEAD | cut -f1)}; [[ $target =~ ^[0-9a-f]{40}$ ]] || die "give the whole commit"; echo "$target" >"$E/.anyon-adopt"
  fi
  : >"$E/.anyon-versions"; all adopt_part; [ $bad = 0 ] || { echo "resolve and commit these, then: tools/engine.sh adopt"; exit 1; }
  all clean_part; all submodules_part; mv "$E/.anyon-versions" "$P/versions"; all save_part; rm "$E/.anyon-adopt"; applied
  echo "patches/ is now for Darling $target. Build and run every check before this goes anywhere.";;
*) sed -n '2,11s/^# //p' "$0"; exit 2;;
esac
