#!/bin/bash
# package-test.sh <system folder>...: installs, uses and removes the packed release (package/out) in clean systems, each an unpacked distribution
# that is only read, with Xvfb and the libraries of a desktop. The home folder is in memory and the network is off. $APP is a .zip or .dmg of a Mac
# app with a window (LÖVE is a good one); it is installed through the manager and started. Pictures and logs go to ~/.local/share/anyon/package/test.
cd "$(dirname "$0")/.."; . tools/env.sh; O=$ANYON_HOME/package/out; W=$ANYON_HOME/package/test; mkdir -p "$W"
cat >"$W/in.sh" <<'I'
set -u; cd ~; fail=0; ok() { if "${@:2}" >/tmp/o 2>&1; then echo "  ok   $1"; else echo "  FAIL $1 (rc=$?)"; tail -n "${LINES_SHOWN:-6}" /tmp/o | cut -c1-300 | sed 's/^/       /'; fail=1; fi; }
says() { "${@:2}" 2>&1 | grep -q -- "$1"; }
refused() { ! ANYON_RELEASE=file:///tmp/bad bash /tmp/out/install.sh && [ ! -e ~/.local/lib/anyon ]; }
. /etc/os-release; echo "$PRETTY_NAME, $(getconf GNU_LIBC_VERSION)"
f=$(echo /tmp/out/anyon-*-x86_64.tar.xz); mkdir /tmp/bad; head -c 1000000 "$f" >"/tmp/bad/${f##*/}"
ok "a damaged download is refused" refused; rm -r /tmp/bad
if ! command -v xz >/dev/null && ! command -v python3 >/dev/null; then
  ok "says that xz is missing" says "install the package xz" bash /tmp/out/install.sh
  mkdir /tmp/bin; printf '#!/bin/sh\nshift 2; exec /tmp/7zz x -so -txz -- "$1"\n' >/tmp/bin/xz; chmod +x /tmp/bin/xz; PATH=/tmp/bin:$PATH # a desktop has it, this bare image does not
fi
ok "install" env ANYON_RELEASE=file:///tmp/out bash /tmp/out/install.sh; [ $fail = 0 ] || exit 1
cp /tmp/o /tmp/install.log
ok "removal command on its own line" grep -Fx "To remove it: $HOME/.local/lib/anyon/install.sh --uninstall" /tmp/install.log
ok "menu entry" grep -q '^Exec="/home/tester/.local/lib/anyon/bin/anyon-app"' ~/.local/share/applications/anyon.desktop
ok "manager" ~/.local/bin/anyon list
E=~/.local/share/anyon/engines/current; export DPREFIX=$HOME/p DARLING_ROOTLESS=1
ok "Mac shell" says Darwin timeout 100 $E/bin/darling shell /usr/bin/uname
ok "Mac program" timeout 100 $E/bin/darling shell /Volumes/SystemRoot/tmp/prog/t; cat /tmp/o | cut -c1-250 | sed 's/^/       /'
timeout 20 $E/bin/darling shutdown >/dev/null 2>&1; unset DPREFIX
Xvfb :9 -screen 0 1024x768x24 -fbdir /tmp/pic >/dev/null 2>&1 & export DISPLAY=:9; sleep 1
if [ -e /tmp/app ]; then
  id=$(echo /tmp/app/*); ok "install a Mac app" ~/.local/bin/anyon install "$id"; id=$(~/.local/bin/anyon --json list | grep -oE '"id":"[^"]*"' | head -n 1 | cut -d'"' -f4)
  timeout 60 ~/.local/bin/anyon run "$id" >/tmp/a 2>&1 & sleep "${WAIT:-25}"; cp /tmp/pic/Xvfb_screen0 /tmp/shots/app.xwd
  ok "the app is still open" says "MacOS/" sh -c 'cat /proc/[0-9]*/cmdline | tr "\\0" "\\n"'; ok "stop the app" ~/.local/bin/anyon stop "$id"; wait $!; [ ! -s /tmp/a ] || head -n 5 /tmp/a | cut -c1-200 | sed 's/^/       /'
fi
ok "update, through a pipe" sh -c 'ANYON_RELEASE=file:///tmp/out bash </tmp/out/install.sh'; [ ! -e /tmp/app ] || ok "the app is still there" says "$id" ~/.local/bin/anyon --json list
ok "programs that unpack" says 7-Zip ~/.local/lib/anyon/tools/7z; ok "bsdtar" ~/.local/lib/anyon/tools/bsdtar --version
(sleep 5; cp /tmp/pic/Xvfb_screen0 /tmp/shots/window.xwd) & QT_QPA_PLATFORM=xcb timeout 7 ~/.local/bin/anyon-app >/tmp/w 2>&1; r=$?; ok "window stays open, no messages" test $r = 124 -a ! -s /tmp/w; head -n 8 /tmp/w | sed 's/^/       /'
for l in $(find ~/.local/lib/anyon ~/.local/share/anyon/engines -name '*.so*' -type f ! -path '*/qml/*') ~/.local/lib/anyon/bin/*; do ldd -r "$l" 2>&1 | grep -E 'not found|undefined' | sed "s|^|${l##*/}: |"; done | sort -u >/tmp/miss
echo "  libraries this bare system lacks: $(grep -oE '\S+ => not found' /tmp/miss | cut -d' ' -f1 | sort -u | tr '\n' ' ')"; ok "no function is missing in a library" says '^0$' grep -cE 'undefined|version .* not found' /tmp/miss; grep -E 'undefined|version .* not found' /tmp/miss | head -n 5
ok "uninstall" bash ~/.local/lib/anyon/install.sh --uninstall
clean_install() {
  # Retained prefixes can have unreadable overlay work directories. Skip the data tree and check engines separately.
  local left engines=$HOME/.local/share/anyon/engines
  left=$(find ~/.local -path "$HOME/.local/share/anyon" -prune -o \( -type f -o -type l \) ! -path '*/.cache/*' ! -name 'mimeinfo.cache' ! -path '*/share/mime/*' -print) || return 1
  [ -z "$left" ] || { echo "$left"; return 1; }
  if [ -e "$engines" ] || [ -L "$engines" ]; then
    left=$(find "$engines" -mindepth 1 -print) || return 1
    [ -d "$engines" ] && [ ! -L "$engines" ] && [ -z "$left" ]
  fi
}
ok "nothing left but the apps" clean_install
exit $fail
I
P=${PROG:-}; if [ -z "$P" ]; then P=$W/t; printf '#include <stdio.h>\nint main(void) { puts("a Mac program ran"); return 0; }\n' >"$W/t.c"; tools/macbuild.sh "$W/t.c" >/dev/null 2>&1; P=$(tools/macbuild.sh "$W/t.c" 2>/dev/null | tail -n 1); fi
rc=0; pids=()
for r in "$@"; do
  n=$(basename "${r%/root}"); D=(); for d in ${GPU:+/dev/dri /dev/nvidia0 /dev/nvidiactl /dev/nvidia-modeset /dev/nvidia-uvm}; do [ -e "$d" ] && D+=(--dev-bind "$d" "$d"); done
  mkdir -p "$W/$n"; echo "tester:x:1000:1000:Tester:/home/tester:/bin/bash" >"$W/passwd"; if [ -n "${APP:-}" ]; then D+=(--ro-bind "$APP" "/tmp/app/${APP##*/}"); fi
  bwrap --unshare-all --die-with-parent --new-session --uid 1000 --gid 1000 --clearenv --setenv HOME /home/tester --setenv PATH /usr/bin:/bin --setenv LANG C.UTF-8 --setenv XDG_RUNTIME_DIR /tmp/run \
    --ro-bind "$r" / --dev /dev --proc /proc --ro-bind "$W/passwd" /etc/passwd --tmpfs /tmp --dir /tmp/run --dir /tmp/pic --bind "$W/$n" /tmp/shots --tmpfs /home --dir /home/tester --ro-bind "$O" /tmp/out --ro-bind "$P" /tmp/prog/t --ro-bind "$ANYON_HOME/package/x/tools/bin/7zz" /tmp/7zz --ro-bind "$W/in.sh" /tmp/in.sh "${D[@]}" bash /tmp/in.sh >"$W/$n.log" 2>&1 & pids+=($!)
done
for p in "${pids[@]}"; do wait "$p" || rc=1; done
for r in "$@"; do cat "$W/$(basename "${r%/root}").log"; done; exit $rc
