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

# Building for a separate input driver must not start a display.
export scenario=silent
: >ran
echo new >probe.swift
tools/swifttest.sh --build-only probe.swift >log 2>&1
if [[ -s ran ]] || ! cmp -s probe.swift "$a/tests/probe"; then echo "FAIL build only"; exit 1; fi
echo "PASS build only"

# Check the parallel runner independently of the compiler and hidden display.
cp "$root/tools/swiftui.sh" tools/
: >tools/testenv.sh
cat >tools/swifttest.sh <<'RUN'
#!/bin/bash
name=$(basename "$1" .swift)
case $name in
  *_silent) exit 0;;
  *_other) echo "PASS: ${name}_other"; exit 0;;
  *_mixed) echo "FAIL: one assertion";;
  *_twice) echo "PASS: $name";;
esac
echo "PASS: $name"
if [[ $name = *_crash ]]; then exit 13; fi
RUN
src=engine/src/external/swift/overlays/tests
mkdir -p "$src"
bad=0
check_group() {
  local name=$1 expected=$2 rc=0
  shift 2
  tools/swiftui.sh "$@" >results 2>&1 || rc=$?
  if [[ $expected = PASS && $rc = 0 ]] && grep -qx 'PASS swiftui_gui_normal' results; then
    echo "PASS group $name"
  elif [[ $expected = FAIL && $rc != 0 ]] && grep -q '^FAIL ' results; then
    echo "PASS group $name"
  else
    echo "FAIL group $name: status $rc"; cat results; bad=1
  fi
}
check_group empty FAIL
touch "$src/swiftui_gui_normal.swift"
check_group normal PASS
for scenario in silent other mixed twice crash; do
  check_group "$scenario" FAIL normal "$scenario"
done
exit "$bad"
