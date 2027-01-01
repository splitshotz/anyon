#!/bin/bash
# Check both inherited and rebuilt guest environments without starting an audio client.
set -eu
cd "$(dirname "$0")/../.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export HOME=$tmp ANYON_ENGINE=$tmp XDG_RUNTIME_DIR=$tmp/runtime
export PIPEWIRE_REMOTE="$tmp/desktop" PIPEWIRE_RUNTIME_DIR="$tmp/audio" PULSE_SERVER="unix:$tmp/pulse"
mkdir -p "$tmp/bin" "$XDG_RUNTIME_DIR"
cat >"$tmp/bin/darling" <<'CHECK'
#!/bin/bash
printf '%s %s %s\n' "${PULSE_SERVER-unset}" "${PIPEWIRE_RUNTIME_DIR-unset}" "${PIPEWIRE_REMOTE-unset}"
CHECK
chmod +x "$tmp/bin/darling"
bad=0
check() {
  if [[ $2 = "unix:/nonexistent $3 unset" ]]; then echo "PASS $1"
  else echo "FAIL $1: got $2"; bad=1; fi
}
check inherited "$(. tools/testenv.sh; "$tmp/bin/darling")" /nonexistent
check clean "$(ANYON_ENV='' tools/run.sh probe)" /nonexistent
check camera "$(ANYON_ENV="PIPEWIRE_RUNTIME_DIR=$tmp/camera" tools/run.sh probe)" "$tmp/camera"
exit "$bad"
