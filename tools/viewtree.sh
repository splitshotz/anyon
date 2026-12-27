#!/bin/bash
# viewtree.sh <folder> <app id>: start an app on a hidden display and print its windows, views and layers (tools/viewtree.m)
P=$(cd "$(dirname "$0")/.."; pwd); E=${ANYON_ENGINE:-$HOME/.local/share/anyon/engines/dev}
l=$(ANYON_LINK=$E "$P/tools/macbuild.sh" "$P/tools/viewtree.m" -dylib -framework AppKit -framework QuartzCore -framework IOSurface 2>&1 | grep -v warning: | tail -1); [ -f "$l" ] || { echo "$l"; exit 1; }
ANYON_INSERT_LIBRARY=/Volumes/SystemRoot$l "$P/tools/play.sh" "$1" "$2" wait:12 shot:tree
grep -a '^VT ' "$1/log" | cut -c4-
