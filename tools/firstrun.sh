#!/bin/bash
# firstrun.sh <seconds> <folder> <app>...: install apps that getapps.py downloaded and start each for the first time as a person would: through the
#                            launcher, with no arguments or settings. Pictures, logs and first errors go to the folder. This measures coverage.
cd "$(dirname "$(realpath "$0")")/.." || exit 1; A=~/.local/share/anyon; export ANYON_TEST_HOME=$A/firstrun ANYON_HOME=$A/firstrun
s=$1; O=$(realpath -m "$2"); shift 2; mkdir -p "$O" "$ANYON_HOME"; ln -sfn $A/engines "$ANYON_HOME/engines"; B=$PWD/target/release/anyon
# the menu entries of test apps stay out of the person's menu
export XDG_DATA_HOME=$ANYON_HOME/desktop
one() {
  local t=$1 a id r why; a=$(find "$A/testapps/$t/x" -maxdepth 5 -name '*.app' -not -path '*.app/*' | head -1); [ -n "$a" ] || { echo "$t: not downloaded"; return; }
  chmod -R u+rwX "$a"; id=$(python3 -Ic 'import plistlib,sys;print(plistlib.load(open(sys.argv[1],"rb"))["CFBundleIdentifier"])' "$a/Contents/Info.plist")
  "$B" remove "$id" --data >/dev/null 2>&1; while :; do r=$("$B" install "$a" 2>&1) && break; [[ $r = *nother* ]] || { echo "$t: not installed: $r"; return; }; sleep 1; done
  r=$(tools/shot.sh "$s" "$O/$t.png" "$B" run "$id" 2>/dev/null | tr '\n' ' ')
  why=$(grep -ahoE "Symbol not found: \S+|Library not loaded: \S+|reason: '.{0,150}|panicked at.*|crashed with signal [0-9]+" "$O/$t.log" | sort -u | head -2 | cut -c1-170 | tr '\n' ';')
  printf '%-20s %-62s %s\n' "$t" "$r" "$why"
}
export -f one; export A O B s; printf '%s\n' "$@" | xargs -P "${J:-4}" -I{} bash -c 'one "$1"' _ {}
