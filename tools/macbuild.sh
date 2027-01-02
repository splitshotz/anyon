#!/bin/bash
# macbuild.sh file.{c,m} [extra ld flags]: cross-build a small Mac program -> ~/.local/share/anyon/tests/<name>
# A "-Wl,-sdk_version,<n>" on the "// CFLAGS:" line of the file links it as a program of that SDK; otherwise it is one of macOS 26.
A=~/.local/share/anyon; P=$(cd "$(dirname "$0")/.."; pwd); R=${ANYON_LINK:-$(ls -d $A/engines/2* | tail -1)}/libexec/darling
SDK=$P/engine/Developer/Platforms/MacOSX.platform/Developer/SDKs/MacOSX.sdk; n=$(basename "$1"); o=$A/tests/${n%.*}; mkdir -p $A/tests; s=$1; shift
sdk=$(sed -n 's|^// CFLAGS:.*-Wl,-sdk_version,\([0-9.]*\).*|\1|p' "$s" | head -1)
clang -target x86_64-apple-macos11 -isysroot $SDK -D__DARWIN_ONLY_UNIX_CONFORMANCE=1 -w -O1 -fblocks -iframework $SDK/System/Library/PrivateFrameworks $MBFLAGS -c "$s" -o $o.o && ld64.lld -arch x86_64 -platform_version macos 11.0 ${sdk:-26.0} -syslibroot $R -o $o $o.o -lSystem -lobjc -framework Foundation -framework CoreFoundation "$@" -adhoc_codesign && echo $o
