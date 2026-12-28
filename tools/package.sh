#!/bin/bash
# package.sh [version]: pack the built engine (engines/dev), the manager and the window into a download that runs without a compiler:
#   ~/.local/share/anyon/package/out/anyon-<version>-x86_64.tar.xz, its install.sh, SHA256SUMS and the sources of the GPL libraries in it.
# Run it on the state you publish: a clean, pushed tree and an engine built from it. PACK_FAST=1 packs quickly and larger, for tests.
set -euo pipefail
cd "$(dirname "$0")/.."; . tools/env.sh
V=${1:-$(sed -n 's/^version = "\(.*\)"/\1/p' Cargo.toml | head -1)-test}
K=$ANYON_HOME/package; N=anyon-$V-x86_64; OUT=$K/out; J=${J:-$(nproc)}
mkdir -p "$K"/{dl,x,out}; rm -rf "$K/stage" "$OUT"/*
echo "== libraries"
fetch() { # <sha256> <set> <address>
  local f=$K/dl/${3##*/}
  echo "$1  $f" | sha256sum -c --status 2>/dev/null || { curl -sSfL --retry 3 -o "$f" "$3"; echo "$1  $f" | sha256sum -c --quiet; }
}
export K; export -f fetch
grep -v '^#' tools/package.lock | sort -u -t' ' -k3,3 | xargs -P8 -L1 bash -c 'fetch "$@"' _
L=$(sha256sum tools/package.lock | cut -c1-16)
if [ "$(cat "$K/x/lock" 2>/dev/null)" != "$L" ]; then
  rm -rf "$K/x"; mkdir -p "$K/x"
  while read -r _ set url; do
    f=$K/dl/${url##*/}; d=$K/x/$set; n=${f##*/}
    case $n in
    *.conda) n=${n%.conda}; n=${n//%21/!}; mkdir -p "$d/info/$n"; bsdtar -xOf "$f" "pkg-$n.tar.zst" | bsdtar -xf - -C "$d"; bsdtar -xOf "$f" "info-$n.tar.zst" | bsdtar -xf - -C "$d/info/$n";;
    *) mkdir -p "$d"; bsdtar -xf "$f" -C "$d";;
    esac
  done < <(grep -v '^#' tools/package.lock)
  echo "$L" >"$K/x/lock"
fi
F=$K/ffmpeg-$(grep -E "^[0-9a-f]+ (core|build|source) " tools/package.lock | sha256sum | cut -c1-16)
if [ ! -e "$F/lib/libavcodec.so" ]; then
  echo "== ffmpeg" # our own: the ready ones bring 40 libraries the engine never uses. Old glibc from the sysroot, so that it runs everywhere.
  rm -rf "$K/ffbuild"; mkdir "$K/ffbuild"; R=$K/x/build/x86_64-conda-linux-gnu/sysroot
  (cd "$K/ffbuild"; export PKG_CONFIG_PATH=$K/x/core/lib/pkgconfig:$K/x/build/lib/pkgconfig
  "$K"/x/source/ffmpeg-*/configure --prefix="$F" --cc="clang --sysroot=$R --gcc-install-dir=$(dirname "$(gcc -print-libgcc-file-name)")" \
    --pkg-config=pkgconf --pkg-config-flags=--define-prefix --extra-cflags="-I$(echo "$K"/x/build/amf-headers*) -I$K/x/core/include" --extra-ldflags="-L$K/x/core/lib -Wl,--allow-shlib-undefined" \
    --enable-shared --disable-static --disable-programs --disable-doc --disable-debug --disable-network --disable-avdevice --disable-avfilter --disable-autodetect \
    --enable-gpl --enable-version3 --enable-zlib --enable-libdav1d --enable-libx264 --enable-libx265 --enable-libvpl --enable-ffnvcodec --enable-nvenc --enable-amf >configure.log 2>&1 || { tail -n 12 configure.log; tail -n 12 ffbuild/config.log; exit 1; }
  make -j"$J" >make.log 2>&1 || { grep -m5 error: make.log; exit 1; }; make install >/dev/null)
  rm -rf "$K/ffbuild"
fi
echo "== manager and window"
cargo build --release --quiet
cmake -S ui -B "$K/window" -DCMAKE_BUILD_TYPE=Release -DOpenGL_GL_PREFERENCE=LEGACY -DCMAKE_PREFIX_PATH="$K/x/window" -DCMAKE_BUILD_RPATH="$K/x/window/lib" -DCMAKE_EXE_LINKER_FLAGS=-Wl,--allow-shlib-undefined >"$K/window.log" 2>&1 || { tail -20 "$K/window.log"; exit 1; }
cmake --build "$K/window" --parallel "$J" >>"$K/window.log" 2>&1 || { grep -m9 -E 'error|undefined' "$K/window.log"; exit 1; }
echo "== pack"
T=$K/stage/$N; mkdir -p "$T"; exec 9>"$ANYON_HOME/engine.lock"; flock -s 9
cp -a --reflink=auto "$ANYON_HOME/engines/dev" "$T/engine"; flock -u 9
python3 -I tools/package.py assemble "$T" "$K" "$F" "$PWD"
sed "s/^VERSION=.*/VERSION=$V/" tools/package-install.sh >"$T/install.sh"; chmod 755 "$T/install.sh"
{ echo "Anyon $V"; echo "source: https://github.com/splitshotz/anyon/tree/$(git rev-parse HEAD)"; echo "engine: $(git -C engine rev-parse HEAD)"; } >"$T/VERSION"
python3 -I tools/package.py neutral "$T" "$HOME"
python3 -I tools/package.py check "$T" "$HOME" "$(git config --global user.email || true)" "$(git config --global user.name || true)"
tar -C "$K/stage" --sort=name --owner=0 --group=0 --numeric-owner --mtime="@$(git log -1 --format=%ct)" -cf - "$N" | xz -T0 "$([ "${PACK_FAST:-}" ] && echo -1 || echo -9)" >"$OUT/$N.tar.xz"
sum=$(sha256sum "$OUT/$N.tar.xz" | cut -d' ' -f1)
sed "s/^SHA256=.*/SHA256=$sum/" "$T/install.sh" >"$OUT/install.sh"; chmod 755 "$OUT/install.sh"
bsdtar -cf "$OUT/anyon-$V-library-sources.tar" -C "$K/dl" $(awk '$2=="source"{sub(/.*\//,"",$3);print $3}' tools/package.lock)
(cd "$OUT"; sha256sum -- * >SHA256SUMS; ls -l | awk 'NR>1{printf "%.1f MB %s\n",$5/1e6,$9}')
du -sh "$T" | cut -f1
