#!/bin/bash
# setup.sh [--source-only]: everything for building the engine on a new PC: the compiler and libraries, private to ~/.local/share/anyon and
#                           pinned in setup.lock, then the source, then the configured build/. Run it again to go on where it stopped.
# On other distributions than Arch and its relatives, run it in the container: see Containerfile.
set -euo pipefail; cd "$(dirname "$0")/.."; . tools/env.sh
C=$ANYON_HOME/cache; B=$ANYON_HOME/buildtools; R=$ANYON_HOME/runtime/1; mkdir -p "$C" "$B/usr" "$B/swift" "$B/webkit" "$R/lib" "$R/pc" "$R/x"
say() { echo "== $*"; }

missing=$(for t in cmake ninja git gcc patchelf pkg-config python3 curl zstd flex bison; do command -v $t >/dev/null || echo "$t"; done
  python3 -c "import yaml" 2>/dev/null || echo python-yaml
  while read -r m; do pkg-config --exists "$m" || echo "$m"; done <tools/setup.modules)
[ -z "$missing" ] || { echo "Not installed: ${missing//$'\n'/ }"; echo "On Arch: sudo pacman -S --needed $(grep -v '^#' tools/setup.packages | tr '\n' ' ')"; exit 1; }
free=$(df --output=avail -BG . | tail -1 | tr -dc 0-9); [ "$free" -ge 45 ] || [ -e build/build.ninja ] || { echo "The source and the build need about 45 GB, here are $free free."; exit 1; }

file() { local n; n=$(basename "$1"); echo "$C/${n//%3A/_}"; }
fetch() { # <sha256> <address>
  local f; f=$(file "$2")
  [ -f "$f" ] && echo "$1  $f" | sha256sum -c --status && return
  curl -fL --retry 5 -C - -sS -o "$f.part" "$2" || return 1
  echo "$1  $f.part" | sha256sum -c --status || { rm "$f.part"; echo "$(basename "$f") is not the file setup.lock names" >&2; return 1; }
  mv "$f.part" "$f"
}
say "compiler and libraries (1.3 GB)"; jobs=()
while read -r sum _ url; do fetch "$sum" "$url" & jobs+=($!); done < <(grep -v '^#' tools/setup.lock | sort -u -k3,3)
for j in "${jobs[@]}"; do wait "$j"; done
stamp=$(sha256sum <tools/setup.lock)
if [ "$(cat "$B/.setup" 2>/dev/null)" != "$stamp" ]; then
  while read -r _ to url; do f=$(file "$url")
    case $to in
      tools) tar --zstd -xf "$f" -C "$B" usr;;
      webkit) tar --zstd -xf "$f" -C "$B/webkit" usr;;
      runtime) tar --zstd -xf "$f" -C "$R/x" usr;;
      swift) tar -xzf "$f" -C "$B/swift" --strip-components=1;;
    esac
  done < <(grep -v '^#' tools/setup.lock)
  # Swift is built for a system whose ncurses has other names
  for l in ncurses:ncursesw form:formw panel:panelw; do ln -sf "$(ldconfig -p | sed -n "s/.*lib${l#*:}\.so\.6 .*=> //p" | grep -v lib32 | head -1)" "$B/swift/usr/lib/swift/linux/lib${l%:*}.so.6"; done
  for t in gperf unifdef nasm; do ln -sf ../../webkit/usr/bin/$t "$B/usr/bin/$t"; done
  cp "$B"/webkit/usr/lib/ruby/gems/3.4.0/gems/getoptlong-*/lib/getoptlong.rb "$B/webkit/usr/lib/ruby/3.4.0/" # WebKit's scripts run without gems
  cat >"$B/usr/bin/ruby" <<'RUBY'
#!/bin/sh
# Arch's ruby, unpacked rather than installed: tell it where its library is
w=$(dirname "$(dirname "$(dirname "$(realpath "$0")")")")/webkit/usr; v=$w/lib/ruby/3.4.0; export LD_LIBRARY_PATH=$w/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH} RUBYLIB=$v:$v/x86_64-linux:$w/lib/ruby/site_ruby/3.4.0${RUBYLIB:+:$RUBYLIB}
exec $w/bin/ruby --disable-gems "$@"
RUBY
  chmod +x "$B/usr/bin/ruby"
  cp -a "$R"/x/usr/lib/lib{avcodec,avformat,avutil,swresample,swscale,jxl,jxl_threads,jxl_cms,x265,bluray}.so* "$R/lib/"
  cp -L "$R/x/usr/lib/libLLVM.so.21.1" "$R/lib/"
  for l in "$R"/lib/*.so*; do [ -L "$l" ] || patchelf --set-rpath "\$ORIGIN" "$l"; done
  for f in "$R"/x/usr/lib/pkgconfig/lib{av,sw}*.pc; do sed "s|/usr|$R/x/usr|g" "$f" >"$R/pc/$(basename "$f")"; done
  echo "$stamp" >"$B/.setup"
fi
lost=$(for f in "$B/usr/lib/llvm21/bin/clang" "$B/swift/usr/bin/swift-frontend" "$B/webkit/usr/bin/ruby" "$R"/lib/*.so*; do LD_LIBRARY_PATH=$LD_LIBRARY_PATH:$B/webkit/usr/lib ldd "$f" 2>/dev/null; done | awk '/not found/{print $1}' | sort -u)
[ -z "$lost" ] || { echo "The downloaded programs need libraries this system lacks: ${lost//$'\n'/ }"; echo "Use the container (Containerfile)."; exit 1; }

[ -e engine/.git ] && [ -e engine/.anyon-queue ] || { say "source (several GB)"; tools/engine.sh get; }
for d in $(git -C engine ls-files -s | awk '/^160000/{print "engine/"$4}'); do # large files that git-lfs keeps elsewhere
  [ -f "$d/.gitattributes" ] && grep -q filter=lfs "$d/.gitattributes" || continue
  git -C "$d" lfs install --local >/dev/null; git -C "$d" lfs pull
done
[ "${1:-}" = --source-only ] && exit
say "configuring"
F="-O2 -DNDEBUG -gline-tables-only"
cmake -S engine -B build -G Ninja -DCMAKE_BUILD_TYPE=RelWithDebInfo -DCMAKE_C_COMPILER=clang -DCMAKE_CXX_COMPILER=clang++ \
  -DCMAKE_{C,CXX,OBJC,OBJCXX}_FLAGS_RELWITHDEBINFO="$F" -DCMAKE_INSTALL_PREFIX="$ANYON_HOME/engines/dev" -DDARLING_ARCHS=x86_64 \
  "-DCOMPONENTS=stock;webkit" -DSWIFT_TOOLCHAIN="$B/swift" -DENABLE_METAL=ON -DLLVM_DIR="$B/usr/lib/llvm21/lib/cmake/llvm" >configure.log 2>&1 ||
  { grep -A6 'CMake Error' configure.log | head -30; exit 1; }
say "ready. Now: tools/build.sh   (the first time takes long; J=8 limits it to 8 jobs)"
