#!/bin/bash
# promote.sh: make the current development engine the one the user's apps use. Run tools/checkall.sh first.
A=~/.local/share/anyon; exec 9>$A/engine.lock; flock -s 9
if pgrep -f "^darlingserver $A/prefixes/" >/dev/null; then echo "An app is open; not touching its engine."; exit 1; fi
rm -rf $A/engines/stable.new; cp -a --reflink=auto $A/engines/dev $A/engines/stable.new && rm -rf $A/engines/stable && mv $A/engines/stable.new $A/engines/stable && echo promoted
