#!/bin/bash
# build.sh [targets]: rebuild what changed and install it as engines/dev, with the private runtime libraries wired in
cd "$(dirname "$0")/.."; . tools/env.sh; D=$ANYON_HOME/engines/dev
nice -n 15 ninja -C build -j${J:-20} "$@" > build.last.log 2>&1 || { echo BUILD FAILED; grep -E '^FAILED|error:|undefined symbol' build.last.log | cut -c1-260 | head -40; exit 1; }
tail -1 build.last.log | cut -c1-120
# staged, then swapped in whole: no half-installed engine, and no root-only step
S=$ANYON_HOME/stage; rm -rf "$S"; DESTDIR=$S cmake --install build > install.log 2>&1 || { tail -8 install.log | cut -c1-400; exit 1; }
rm -rf "$D"; mv "$S$D" "$D"; rm -rf "$S"
for m in $D/libexec/darling/usr/libexec/darling/mldr $D/libexec/darling/bin/mldr; do [ -f $m ] && [ ! -L $m ] && patchelf --set-rpath $ANYON_HOME/runtime/1/lib $m; done
du -sh $D | cut -f1
