# shellcheck shell=bash
# testenv.sh: sourced by the tools that start Mac programs for tests, so that these cannot touch the user's session or files: no sound, no
# message bus (no notifications, dialogs or links on the desktop), and Documents, Downloads and so on of the test's own.
T_HOME=~/.local/share/anyon/testfiles; export XDG_CONFIG_HOME=$T_HOME/config PULSE_SERVER=unix:/nonexistent DBUS_SESSION_BUS_ADDRESS=${ANYON_TEST_BUS:-unix:path=/nonexistent}
# CoreAudio can fall back to native PipeWire when the PulseAudio server is absent.
# Keep XDG_RUNTIME_DIR for the display, but never inherit a desktop audio socket.
unset PIPEWIRE_REMOTE
export PIPEWIRE_RUNTIME_DIR=/nonexistent
if [ ! -e "$XDG_CONFIG_HOME/user-dirs.dirs" ]; then
	mkdir -p "$XDG_CONFIG_HOME"
	for d in DESKTOP DOWNLOAD PUBLICSHARE DOCUMENTS MUSIC PICTURES VIDEOS; do mkdir -p "$T_HOME/$d"; echo "XDG_${d}_DIR=\"$T_HOME/$d\""; done >"$XDG_CONFIG_HOME/user-dirs.dirs"
fi
