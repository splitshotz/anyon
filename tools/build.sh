#!/bin/bash
# build.sh [targets]: rebuild what changed and install it as engines/dev, with the private runtime libraries wired in
cd "$(dirname "$0")/.."; . tools/env.sh
exec 8>"$ANYON_HOME/build.lock"; flock 8   # one build at a time
D=$ANYON_HOME/engines/dev
export CMAKE_BUILD_PARALLEL_LEVEL=${WEBKIT_J:-10}   # WebKit is a build of its own beside this one, and its files take 1 GB of memory and more each
nice -n 15 ninja -C build -j${J:-20} "$@" > build.last.log 2>&1 || { echo BUILD FAILED; grep -E '^FAILED|error:|undefined symbol' build.last.log | cut -c1-260 | head -40; exit 1; }
tail -1 build.last.log | cut -c1-120
# staged, then swapped in whole: no half-installed engine, and no root-only step
S=$ANYON_HOME/stage; rm -rf "$S"; DESTDIR=$S cmake --install build > install.log 2>&1 || { tail -8 install.log | cut -c1-400; exit 1; }
for m in $S$D/libexec/darling/usr/libexec/darling/mldr $S$D/libexec/darling/bin/mldr; do [ -f $m ] && [ ! -L $m ] && patchelf --set-rpath $ANYON_HOME/runtime/1/lib $m; done
exec 9>"$ANYON_HOME/engine.lock"; flock 9   # wait for running tests, which hold it shared
# a server left over from a test keeps serving the old engine; the user's own apps are elsewhere and are left alone
pgrep -af "^darlingserver $ANYON_HOME/testhome/prefixes/" | while read -r _ _ p _; do DARLING_ROOTLESS=1 DPREFIX=$p timeout 10 $D/bin/darling shutdown >/dev/null 2>&1 9>&- 8>&-; done
mkdir -p "${D%/*}"; rm -rf "$D"; mv "$S$D" "$D" || { echo "INSTALL FAILED: the engine is still in $S$D"; exit 1; }
rm -rf "$S"
du -sh $D | cut -f1
