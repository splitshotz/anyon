#!/bin/bash
set -eu
# A linker failure must never start the previous build of the same test.
root=$(cd "$(dirname "$0")/../.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export HOME=$tmp
cd "$tmp"
a="$HOME/.local/share/anyon"
ld=build/src/external/cctools-port/cctools/ld64/src/x86_64-apple-darwin20-ld
mkdir -p tools "$a/buildtools/swift/usr/bin" "$(dirname "$ld")"
cp "$root/tools/swifttest.sh" tools/
cat >"$a/buildtools/swift/usr/bin/swiftc" <<'CC'
#!/bin/bash
set -eu
while [[ $1 != -o ]]; do shift; done
cp probe.swift "$2"
CC
cat >"$ld" <<'LD'
#!/bin/bash
set -eu
while [[ $1 != -o ]]; do shift; done
case $scenario in
  fail) echo 'ld: missing input' >&2; exit 7;;
  warn) echo 'ld: warning: test' >&2;;
esac
cp "$3" "$2"
LD
cat >tools/hid.sh <<'HID'
#!/bin/bash
set -eu
cat "$2" >ran
HID
chmod +x "$a/buildtools/swift/usr/bin/swiftc" "$ld" tools/hid.sh
for scenario in silent warn fail; do
  export scenario
  echo "$scenario" >probe.swift
  : >ran
  rc=0
  tools/swifttest.sh probe.swift >log 2>&1 || rc=$?
  if [[ $scenario = fail ]]; then
    if [[ $rc != 7 || -s ran ]] || ! grep -q 'ld: missing input' log; then
      echo "FAIL link failure: status $rc, ran $(cat ran)"; cat log; exit 1
    fi
  elif [[ $rc != 0 ]] || ! cmp -s probe.swift ran; then
    echo "FAIL $scenario: status $rc"; cat log; exit 1
  fi
  echo "PASS link $scenario"
done
