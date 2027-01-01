#!/bin/bash
# crash.sh <app> [args]: run a test app off-screen with core dumps on, then print the crashing thread.
. "$(dirname "$(realpath "$0")")/testenv.sh"
A=~/.local/share/anyon; D=$(ls -d $A/engines/* | tail -1)/bin/darling; t=$1; shift
a=$(find $A/testapps/$t/x -maxdepth 5 -name '*.app' -not -path '*.app/*' | head -1)
n=$(python3 -c 'import plistlib,sys;print(plistlib.load(open(sys.argv[1],"rb"))["CFBundleExecutable"])' "$a/Contents/Info.plist")
s=$(date +%s); L=$A/runs/$t.crash.log
env -i HOME=$HOME USER=$USER PATH=$PATH LANG=$LANG XDG_RUNTIME_DIR=$XDG_RUNTIME_DIR DBUS_SESSION_BUS_ADDRESS=$DBUS_SESSION_BUS_ADDRESS XDG_CONFIG_HOME=$XDG_CONFIG_HOME PULSE_SERVER=$PULSE_SERVER PIPEWIRE_RUNTIME_DIR=$PIPEWIRE_RUNTIME_DIR DARLING_ROOTLESS=1 DPREFIX=$A/prefixes/t-$t $ANYON_ENV \
  timeout 40 gamescope --backend headless -W 1280 -H 800 -- sh -c 'unset WAYLAND_DISPLAY GAMESCOPE_WAYLAND_DISPLAY; D=$1; shift; timeout 25 $D shell /bin/bash -c "ulimit -c unlimited; ulimit -c; exec \"\$@\"" x "$@"; $D shutdown' x $D "/Volumes/SystemRoot$a/Contents/MacOS/$n" "$@" >$L 2>&1
sleep 3; coredumpctl list --no-pager --since @$s 2>/dev/null | grep mldr
pid=$(coredumpctl list --no-pager --since @$s 2>/dev/null | grep mldr | grep -E 'present|truncated' | tail -1 | awk '{print $5}')
[ -n "$pid" ] && coredumpctl dump $pid -o $A/runs/$t.core >/dev/null 2>&1 && ls -la $A/runs/$t.core
