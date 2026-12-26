#!/bin/bash
# run.sh: do a Mac program's notifications and links reach the desktop, and does the desktop's theme reach it? The desktop is a stand-in on a message bus of its own.
P=$(cd "$(dirname "$0")/../.."; pwd); T=$P/tests/desktop; E=${ANYON_ENGINE:-$HOME/.local/share/anyon/engines/dev}
b=$(ANYON_LINK=$E "$P/tools/macbuild.sh" "$T/desktop.m" -framework AppKit -framework UserNotifications 2>&1 | tail -1); [ -x "$b" ] || { echo "$b"; exit 1; }
D=${DPREFIX:-$HOME/.local/share/anyon/testhome/prefixes/desk}; export DPREFIX=$D
[ -d "$D" ] && DARLING_ROOTLESS=1 timeout 10 "$E/bin/darling" shutdown >/dev/null 2>&1 # its services keep the bus they started with
o=$(dbus-run-session --config-file="$P/tools/testbus.conf" -- sh -c 'export ANYON_ENV="DBUS_SESSION_BUS_ADDRESS=$DBUS_SESSION_BUS_ADDRESS DARLING_DESKTOP_ENTRY=anyon-test DARLING_DESKTOP_ICON=/icon.png"; exec python3 "$@"' x "$T/fake_desktop.py" "$P/tools/hid.sh" "$P/tools/run.sh" "$b" 2>&1)
r=0; for w in 'Notify.*/icon.png.*Old kind.*desktop-entry.*anyon-test' 'Notify.*New kind' "image-path.*$D/.*anyon-desktop-test.png" 'OpenURI.*example.org/page' 'THEME at first light' 'THEME then dark' 'THEME last light'; do echo "$o" | grep -qE "^(DESKTOP.*)?$w" && echo "PASS $w" || { echo "FAIL $w"; r=1; }; done
[ $r = 0 ] || echo "$o" | tail -20; exit $r
