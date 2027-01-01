#!/bin/bash
# swifttest.sh [--build-only] <file.swift> [extra ld64 args]: build a Swift guest, normally run it on a hidden display
build_only=no
if [ "$1" = --build-only ]; then build_only=yes; shift; fi
A=~/.local/share/anyon; P=$(cd "$(dirname "$0")/.."; pwd); B=$P/build; R=${ANYON_ENGINE:-$A/engines/dev}/libexec/darling; F=$R/System/Library/Frameworks
SDK=$P/engine/Developer/Platforms/MacOSX.platform/Developer/SDKs/MacOSX.sdk; n=$(basename "$1" .swift); o=$A/tests/$n; s=$1; shift; mkdir -p $A/tests
flags="-Xcc -fmodule-map-file=$P/engine/src/external/swift/overlays/shims/overlay-shims.modulemap"; grep -qE '^(@testable |@_spi\([A-Za-z]+\) )?import (SwiftUI|WidgetKit|Charts)' "$s" && flags="$flags @$B/src/external/swift/openswiftui-test-flags.rsp"
grep -q '^@main' "$s" && flags="$flags -parse-as-library"
grep -q '^import WebKit' "$s" && flags="$flags -I $B/swift-overlay-modules/webkit/x86_64 -Xcc -fmodule-map-file=$P/engine/src/external/swift/overlays/WebKit/shims/module.modulemap"
$A/buildtools/swift/usr/bin/swiftc -c -target x86_64-apple-macosx26.0 -sdk $SDK -resource-dir $B/swift-resource -I $P/engine/src/external/swift/stdlib-modules -I $B/swift-overlay-modules/x86_64 \
 -module-cache-path $A/cache/swiftmods -Xcc -iframework -Xcc $SDK/System/Library/Frameworks/CoreServices.framework/Frameworks -swift-version 5 $flags -o $o.o "$s" 2>$o.log || { grep -a error: $o.log | head -20; exit 1; }
fw=; for m in $(grep -oE '^(@testable |@_spi\([A-Za-z]+\) )?import [A-Za-z]+' "$s" | awk '{print $NF}' | sort -u) Combine Symbols; do [ -e $F/$m.framework/Versions/A/$m ] && fw="$fw $F/$m.framework/Versions/A/$m"; done
for m in $(grep -oE '^import [A-Za-z]+' "$s" | awk '{print $NF}' | sort -u); do [ -e $R/usr/lib/swift/libswift$m.dylib ] && fw="$fw $R/usr/lib/swift/libswift$m.dylib"; done
$B/src/external/cctools-port/cctools/ld64/src/x86_64-apple-darwin20-ld -arch x86_64 -platform_version macos 26.0 26.0 -syslibroot $R -o $o $o.o -L $R/usr/lib -L $R/usr/lib/swift -F $F -lSystem -lobjc $fw "$@" -undefined dynamic_lookup 2>&1 | grep -av '^ld: warning'
# A quiet link leaves grep with no matches. Check ld before running a possibly stale binary.
rc=${PIPESTATUS[0]}; [ "$rc" = 0 ] || exit "$rc"
[ "$build_only" = yes ] && exit 0
exec $P/tools/hid.sh $P/tools/run.sh $o
