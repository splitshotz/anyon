#!/bin/bash
# engine_sh.sh: does tools/engine.sh keep the changes of several people apart and never drop work? With two small stand-ins for the engine's parts.
set -u; H=$(cd "$(dirname "$0")/../.."; pwd); T=$(mktemp -d); trap 'rm -rf "$T"' EXIT; cd "$T"; bad=0
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t GIT_CONFIG_GLOBAL=/dev/null
ok() { if eval "$2"; then echo "PASS $1"; else echo "FAIL $1"; bad=1; fi; }
up() { git init -q -b main "$1"; seq 40 >"$1/$2"; git -C "$1" add .; git -C "$1" commit -qm base; }
up darling top.txt; up kit kit.txt; up lib lib.txt
pinned() { git -C darling update-index --add --cacheinfo "160000,$(git -C kit rev-parse HEAD),src/kit" --cacheinfo "160000,$(git -C lib rev-parse HEAD),src/lib"; git -C darling commit -qm "$1"; } # what Darling records for its parts
printf '[submodule "src/kit"]\n\tpath = src/kit\n\turl = file://%s/kit\n[submodule "src/lib"]\n\tpath = src/lib\n\turl = file://%s/lib\n' "$T" "$T" >darling/.gitmodules; git -C darling add .gitmodules; pinned pins
export GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=protocol.file.allow GIT_CONFIG_VALUE_0=always
mkdir -p A/patches B
printf '. %s file://%s\nsrc/kit %s file://%s\n' "$(git -C darling rev-parse HEAD)" "$T/darling" "$(git -C kit rev-parse HEAD)" "$T/kit" >A/patches/versions; : >A/patches/darling.patch; : >A/patches/kit.patch; cp -r A/patches B/
e() { local w=$1; shift; ANYON_PATCHES=$T/$w/patches ANYON_SOURCE=$T/$w/engine bash "$H/tools/engine.sh" "$@" 2>&1; }
edit() { sed -i "s/^$2\$/$3/" "$T/$1/engine/src/kit/kit.txt"; git -C "$T/$1/engine/src/kit" commit -qam "$3"; }
for w in A B; do o=$(e $w get darling kit) || echo "$o"; done
ok "a new engine is what patches/ says" 'e A check | grep -q "same: kit"'
edit A 5 ann; edit B 30 bob
ok "work that is not exported is noticed" '! e A check >/dev/null'
ok "sync refuses to drop it" 'e A sync | grep -q "export them first" && grep -q ann A/engine/src/kit/kit.txt'
e A export 0011-ann >/dev/null; e B export 0012-bob >/dev/null
ok "an export holds its own change only" 'grep -q "^+ann" A/patches/queue/0011-ann/kit.patch && [ ! -e A/patches/queue/0011-ann/darling.patch ]'
cp -r B/patches/queue/0012-bob A/patches/queue/
ok "sync brings in the other's change" 'e A sync >/dev/null && grep -q ann A/engine/src/kit/kit.txt && grep -q bob A/engine/src/kit/kit.txt && e A check >/dev/null'
edit A 6 ann2; e A export 0011-ann >/dev/null
ok "a second export replaces the first and leaves the other's change out" 'grep -q "^+ann2" A/patches/queue/0011-ann/kit.patch && grep -q "^+ann$" A/patches/queue/0011-ann/kit.patch && ! grep -q "^+bob" A/patches/queue/0011-ann/kit.patch'
echo loose >>A/engine/src/kit/kit.txt
ok "sync refuses with uncommitted changes" '! e A sync >/dev/null'; git -C A/engine/src/kit checkout -q .
cp -r A/patches/queue/0011-ann B/patches/queue/ # merged later: B's maintainer has not synced
ok "save folds in what the engine has and keeps the rest" 'e B save >/dev/null && [ ! -e B/patches/queue/0012-bob ] && [ -e B/patches/queue/0011-ann ] && grep -q "^+bob" B/patches/kit.patch && e B sync >/dev/null && e B check >/dev/null'
ok "and nothing is lost in the end" 'e B save >/dev/null && [ -z "$(ls B/patches/queue)" ] && grep -q "^+ann2" B/patches/kit.patch && grep -q "^+bob" B/patches/kit.patch && e B check >/dev/null'
mkdir -p B/patches/queue/0013-clash; sed 's/^+ann$/+else/' A/patches/queue/0011-ann/kit.patch >B/patches/queue/0013-clash/kit.patch
ok "a change that does not fit is refused, the engine stays" 'e B sync | grep -q "0013-clash/kit.patch does not apply" && grep -q ann2 B/engine/src/kit/kit.txt'
ok "a name without a task number is refused" '! e A export my-change >/dev/null'
rm -r B/patches/queue/0013-clash
theirs() { sed -i "s/^$2\$/$3/" "$1"; git -C "$(dirname "$1")" commit -qam "$3"; }
theirs kit/kit.txt 15 darling-kit; theirs darling/top.txt 9 darling-top; theirs lib/lib.txt 3 darling-lib; pinned "new pins"; theirs kit/kit.txt 20 not-pinned-yet
ok "Darling's changes come in, in the versions that belong together" 'e B adopt >/dev/null && grep -q darling-top B/engine/top.txt && grep -q darling-kit B/engine/src/kit/kit.txt && grep -q darling-lib B/engine/src/lib/lib.txt && ! grep -q not-pinned-yet B/engine/src/kit/kit.txt'
ok "ours stay, and patches/ holds only them" 'grep -q ann2 B/engine/src/kit/kit.txt && grep -q "^+bob" B/patches/kit.patch && ! grep -q "^+darling" B/patches/*.patch && e B check >/dev/null'
rm -r A/patches; cp -r B/patches A/
ok "others get both with sync" 'e A sync >/dev/null && grep -q darling-kit A/engine/src/kit/kit.txt && grep -q darling-lib A/engine/src/lib/lib.txt && grep -q bob A/engine/src/kit/kit.txt && e A check >/dev/null'
theirs kit/kit.txt 30 darling-same-line; pinned "a clash"; cp -r B/patches before
ok "a clash stops it and leaves patches/ alone" 'e B adopt | grep -q "^kit.txt" && diff -r before B/patches && e B adopt | grep -q "NOT FINISHED"'
sed -i '/^<<<<<<<\|^=======\|^>>>>>>>/d' B/engine/src/kit/kit.txt; git -C B/engine/src/kit commit -qam resolved
ok "and it goes on once that is resolved" 'e B adopt >/dev/null && grep -q darling-same-line B/engine/src/kit/kit.txt && grep -q "^+bob" B/patches/kit.patch && ! grep -q "^+darling" B/patches/kit.patch && e B check >/dev/null'
theirs kit/kit.txt 25 darling-newer; newer=$(git -C kit rev-parse HEAD); K=B/engine/src/kit # a maintainer takes a part before Darling has recorded it
git -C $K fetch -q "$PWD/kit" HEAD; git -C $K merge -q --no-edit FETCH_HEAD >/dev/null; sed -i "s/^\(src\/kit\) [0-9a-f]*/\1 $newer/" B/patches/versions; e B save >/dev/null
sed -i 's/^7$/darling-top-again/' darling/top.txt; git -C darling commit -qm again top.txt # still with the older version of the part
ok "a part that is ahead of what Darling has recorded stays there" 'e B adopt >/dev/null && grep -q darling-top-again B/engine/top.txt && grep -q "^src/kit $newer" B/patches/versions && ! grep -q "^+darling" B/patches/kit.patch && e B check >/dev/null'
exit $bad
