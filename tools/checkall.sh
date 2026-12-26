#!/bin/bash
# checkall.sh [seconds]: start every installed test app on a hidden display, five at a time, and say what each one shows
cd "$(dirname "$0")/.."; O=~/.local/share/anyon/shots; B=target/release/anyon; s=${1:-20}
one(){ local n=$1 id=$2; shift 2; r=$(tools/shot.sh $s $O/$n.png $B run "$id" "$@" 2>/dev/null | tr '\n' ' ')
 why=$(grep -aoE "Symbol not found: \S+|Library not loaded: \S+|\S+\]: unrecognized selector|panicked at.*|crashed with signal [0-9]+|OpenGL lacks \S+|OpenGL runs on a different GPU" $O/$n.log | sort -u | head -2 | cut -c1-110 | tr '\n' ';'); printf '%-13s %-62s %s\n' "$n" "$r" "$why"; }
one obsidian md.obsidian --no-sandbox & one vscode com.microsoft.VSCode --no-sandbox & one zed zed & one audacity org.audacityteam.audacity4 & one love love & wait
one godot godot & one transmission transmission & one rectangle rectangle & one iina iina & one stats stats & wait
