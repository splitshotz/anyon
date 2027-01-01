#!/bin/bash
# mtltrace.sh <app id> <out dir> [seconds] [args]: run an app on a hidden display and record every Metal shader it compiles
. "$(dirname "$(realpath "$0")")/testenv.sh"
set -e; cd "$(dirname "$0")/.."; A=~/.local/share/anyon; R=$(ls -d $A/engines/2* | tail -1)/libexec/darling; SDK=$PWD/engine/Developer/Platforms/MacOSX.platform/Developer/SDKs/MacOSX.sdk; T=$A/tests/mtl_trace.dylib
clang -target x86_64-apple-macos11 -isysroot $SDK -w -O1 -fblocks -c tests/mtl_trace.m -o $T.o
ld64.lld -dylib -arch x86_64 -platform_version macos 11.0 26.0 -syslibroot $R -install_name $T -o $T $T.o -lSystem -lobjc -framework Foundation -framework CoreFoundation -framework Metal -adhoc_codesign 2>/dev/null
id=$1 o=$(realpath -m "$2") s=${3:-30}; shift 2; shift || true; mkdir -p "$o"; rm -f "$o"/log.txt; H=${ANYON_TEST_HOME:-$A/testhome}; V=/Volumes/SystemRoot
x=$(python3 -c 'import json,sys; a=json.load(open(sys.argv[1])); print(a["bundle"]+"/"+a["executable"])' "$H/apps/$id/app.json")
tools/shot.sh $s "$o/shot.png" sh -c 'exec env -i DISPLAY="$DISPLAY" "$@"' x DBUS_SESSION_BUS_ADDRESS=$DBUS_SESSION_BUS_ADDRESS XDG_CONFIG_HOME=$XDG_CONFIG_HOME PULSE_SERVER=$PULSE_SERVER PIPEWIRE_RUNTIME_DIR=$PIPEWIRE_RUNTIME_DIR HOME=$HOME PATH=$PATH USER=$USER XDG_RUNTIME_DIR=$XDG_RUNTIME_DIR DARLING_ROOTLESS=1 \
  "DPREFIX=$H/prefixes/$id" DYLD_INSERT_LIBRARIES=$V$T MTL_TRACE_DIR=$V$o $MTL_TRACE_ENV ${ANYON_ENGINE:-$A/engines/dev}/bin/darling exec "$H/apps/$id/$x" "$@"
grep -c ^OK "$o/log.txt"; grep ^FAIL "$o/log.txt" | cut -c1-300
