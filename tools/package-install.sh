#!/bin/bash
# install.sh [--uninstall | --file <anyon-….tar.xz>]: puts Anyon in your home folder, without sudo and without a compiler, and takes it away again.
# Nothing becomes the default program for any file. Uninstalling keeps your Mac apps and their data. Written by tools/package.sh for each release.
set -euo pipefail
VERSION=0
SHA256=
BASE=${ANYON_RELEASE:-https://github.com/splitshotz/anyon/releases/download/v$VERSION}
H=${ANYON_HOME:-$HOME/.local/share/anyon}; P=${PREFIX:-$HOME/.local}; APP=$P/lib/anyon; S=$P/share

say() { printf '%s\n' "$*"; }
die() { printf 'install.sh: %s\n' "$*" >&2; exit 1; }
refresh() {
  if command -v update-desktop-database >/dev/null; then update-desktop-database -q "$S/applications" || true; fi
  if command -v update-mime-database >/dev/null; then update-mime-database "$S/mime" >/dev/null 2>&1 || true; fi
}
running() { # is a Mac app or the window still open?
  local e
  for e in /proc/[0-9]*/exe; do case $(readlink "$e" 2>/dev/null) in "$H"/engines/release-*|"$APP"/*) return 0;; esac; done; return 1
}
uninstall() {
  [ -e "$APP/VERSION" ] || die "there is no Anyon from this installer in $APP"
  if running; then die "Anyon or a Mac app is open. Close it first."; fi
  "$APP/bin/anyon" menu --remove || true
  rm -f "$P/bin/anyon" "$P/bin/anyon-app" "$S/applications/anyon.desktop" "$S/mime/packages/anyon.xml" "$S/icons/hicolor/scalable/apps/anyon.svg"
  if [[ $(readlink "$H/engines/current" 2>/dev/null) == release-* ]]; then rm -f "$H/engines/current"; fi
  rm -rf "$APP" "$H"/engines/release-*; refresh
  say "Removed Anyon. Your Mac apps and their data are still in $H; delete that folder to remove them too."
}
check_system() {
  local g free t
  [ "$(uname -s) $(uname -m)" = "Linux x86_64" ] || die "Anyon needs Linux on a 64-bit Intel or AMD processor; this is $(uname -s) $(uname -m)"
  [ "$(id -u)" != 0 ] || die "run this as yourself, without sudo: Anyon belongs in your home folder"
  g=$(getconf GNU_LIBC_VERSION 2>/dev/null | cut -d' ' -f2) || true
  [ -n "$g" ] || die "this system does not use glibc (Alpine and Void with musl do not), and Anyon needs it"
  [ "$(printf '%s\n' 2.39 "$g" | sort -V | head -n 1)" = 2.39 ] || die "this system is too old: it has glibc $g and Anyon needs 2.39 (Ubuntu 24.04, Debian 13, Fedora 40, or newer)"
  for t in tar sha256sum; do command -v $t >/dev/null || die "the program $t is missing"; done
  command -v xz >/dev/null || python3 -c 'import lzma' 2>/dev/null || die "xz is missing: install the package xz or xz-utils with your software manager"
  mkdir -p "$H"; free=$(($(df -k --output=avail "$H" | tail -n 1) / 1024))
  [ "$free" -ge 2500 ] || die "not enough room: Anyon needs 2.5 GB in $H while it installs, and $free MB are free"
}
check_namespaces() { # says what to do, changes nothing
  if unshare --user --map-root-user --mount true 2>/dev/null; then return; fi
  say "" "Your system does not let programs make their own user namespaces, which Mac apps need here."
  if [ "$(cat /proc/sys/kernel/apparmor_restrict_unprivileged_userns 2>/dev/null)" = 1 ]; then
    say "On Ubuntu, this allows it for Anyon only (it needs your password, once):" "" \
      "  printf 'abi <abi/4.0>,\\ninclude <tunables/global>\\nprofile anyon $H/engines/*/bin/* flags=(unconfined) {\\n  userns,\\n}\\n' | sudo tee /etc/apparmor.d/anyon && sudo apparmor_parser -r /etc/apparmor.d/anyon"
  else
    say "Look for \"unprivileged user namespaces\" in the documentation of your distribution."
  fi
}
unxz_file() { if command -v xz >/dev/null; then xz -dc -- "$1"; else python3 -c 'import lzma, shutil, sys; shutil.copyfileobj(lzma.open(sys.argv[1]), sys.stdout.buffer)' "$1"; fi; }
install() {
  local file=${1:-} tmp old
  check_system
  if [ -d "$H/engines/dev" ] && [ -z "${ANYON_FORCE:-}" ]; then die "this PC builds Anyon from source ($H/engines/dev); ANYON_FORCE=1 installs the release over it"; fi
  if running; then die "Anyon or a Mac app is open. Close it first."; fi
  tmp=$H/install.tmp; rm -rf "$tmp"; mkdir -p "$tmp"; trap 'rm -rf "$H/install.tmp"' EXIT
  if [ -z "$file" ]; then
    [ -n "$SHA256" ] || die "this copy has no checksum: use the install.sh from the page of the release"
    file=$tmp/anyon.tar.xz; say "Downloading Anyon $VERSION…"
    local bar=(-sS); if [ -t 2 ]; then bar=(--progress-bar); fi
    if command -v curl >/dev/null; then curl -fL --retry 3 "${bar[@]}" -o "$file" "$BASE/anyon-$VERSION-x86_64.tar.xz"
    elif command -v wget >/dev/null; then wget -q --show-progress -O "$file" "$BASE/anyon-$VERSION-x86_64.tar.xz"
    else die "curl or wget is needed for the download"; fi
  fi
  if [ -n "$SHA256" ]; then
    echo "$SHA256  $file" | sha256sum -c --status || die "the file is damaged or not the one of this release: its checksum is wrong. Nothing was installed."
  fi
  say "Unpacking…"; unxz_file "$file" | tar -xf - -C "$tmp" --strip-components=1 --no-same-owner; rm -f "$tmp/anyon.tar.xz"
  [ -x "$tmp/engine/bin/darling" ] && [ -x "$tmp/app/bin/anyon-app" ] || die "the file is not a release of Anyon"
  mkdir -p "$H/engines" "$P/bin" "$P/lib" "$S/applications" "$S/mime/packages" "$S/icons/hicolor/scalable/apps"
  local e=release-$VERSION; rm -rf "$H/engines/$e"; mv "$tmp/engine" "$H/engines/$e"
  ln -sfn "$e" "$H/engines/current.new"; mv -Tf "$H/engines/current.new" "$H/engines/current"
  for old in "$H"/engines/release-*; do [ "$old" = "$H/engines/$e" ] || rm -rf "$old"; done
  rm -rf "$APP"; mv "$tmp/app" "$APP"; mv "$tmp/VERSION" "$tmp/licenses" "$tmp/install.sh" "$APP/"
  ln -sf ../lib/anyon/bin/anyon "$P/bin/anyon"; ln -sf ../lib/anyon/bin/anyon-app "$P/bin/anyon-app"
  cp "$APP/share/anyon.svg" "$S/icons/hicolor/scalable/apps/anyon.svg"; cp "$APP/share/anyon-mime.xml" "$S/mime/packages/anyon.xml"
  sed "s|^Exec=anyon-app|Exec=\"$APP/bin/anyon-app\"|" "$APP/share/anyon.desktop" >"$S/applications/anyon.desktop"
  refresh; "$APP/bin/anyon" menu >/dev/null || true; refresh
  say "" "Anyon $VERSION is installed. Open \"Anyon\" from your app menu, or run $P/bin/anyon-app" "To remove it: $APP/install.sh --uninstall"
  check_namespaces
}
case ${1:-} in
"") install;;
--file) [ -f "${2:-}" ] || die "--file needs the downloaded anyon-….tar.xz"; install "$2";;
--uninstall) uninstall;;
*) sed -n '2,3s/^# //p' "$0"; exit 2;;
esac
