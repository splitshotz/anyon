#!/bin/bash
# overlay.sh <name> <framework>...: engines/<name> = a copy of engines/dev with these frameworks and .dylib files from the build tree, whatever
# state the rest of the tree is in (someone else may be in the middle of an edit). Build them first with ninja.
# Use it with ANYON_ENGINE=~/.local/share/anyon/engines/<name> and a DPREFIX of its own.
set -e
A=~/.local/share/anyon; n=$1; shift; E=$A/engines/$n; B="$(cd "$(dirname "$0")/.."; pwd)/build"
case $n in ''|dev|stable|current|2*|*/*) echo "overlay.sh: pick another name"; exit 1;; esac
[ -e "$E" ] && [ ! -e "$E/.overlay" ] && { echo "$E was not made by overlay.sh"; exit 1; }
exec 9>$A/engine.lock; flock -s 9
P=$A/testhome/prefixes/$n; [ -d "$P" ] && DARLING_ROOTLESS=1 DPREFIX=$P timeout 10 "$E/bin/darling" shutdown >/dev/null 2>&1 9>&- || true
rm -rf "$E"; cp -a --reflink=auto $A/engines/dev "$E"; touch "$E/.overlay"
for f; do
	case $f in */*.backend) # a window-system plug-in, such as CoreGraphics/X11.backend
		fw=${f%/*}; k=${f#*/}; k=${k%.backend}
		src=$(find "$B/src" -type f -path "*/$fw/*" -name "$k" -not -path '*CMakeFiles*' | xargs -r file | grep Mach-O | cut -d: -f1)
		dst=$(find "$E/libexec/darling/System/Library/Frameworks/$fw.framework" -type f -path "*/$k.backend/*" -name "$k")
		[ "$(echo "$src" | wc -l)" = 1 ] && [ -n "$src" ] && [ "$(echo "$dst" | wc -l)" = 1 ] && [ -n "$dst" ] || { echo "$f: found built [$src], installed [$dst]"; exit 1; }
		cp "$src" "$dst"; echo "$f <- ${src#$B/}"; continue;;
	esac
	src=$(find "$B/src" -type f -name "$f" -size +4k -not -path '*CMakeFiles*' -not -path '*/WebKit/*' | xargs -r file | grep Mach-O | cut -d: -f1)
	case $f in
		*.dylib) dst=$(find "$E/libexec/darling" -type f -name "$f");;
		*) dst=$(find "$E/libexec/darling/System/Library" -type f -path "*/$f.framework/Versions/*/$f");;
	esac
	[ "$(echo "$src" | wc -l)" = 1 ] && [ -n "$src" ] && [ "$(echo "$dst" | wc -l)" = 1 ] && [ -n "$dst" ] || { echo "$f: found built [$src], installed [$dst]"; exit 1; }
	cp "$src" "$dst"; echo "$f <- ${src#$B/}"
done
