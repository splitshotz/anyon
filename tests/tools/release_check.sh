#!/bin/bash
# Exercise the release script's verdicts without an engine or a display.
set -u
cd "$(dirname "$0")/../.." || exit 1
# Load just the functions. The top level starts the full suite and clears its output folder.
source <(sed -n '/^[a-z_]*() {/,/^}/p' tools/release-check.sh)
tmp=$(mktemp -d) || exit 1
trap 'rm -rf "$tmp"' EXIT
cd "$tmp" || exit 1
mkdir tools
export ANYON_ENGINE=$tmp X=$tmp C=$tmp O=$tmp
cat >tools/macbuild.sh <<'BUILD'
#!/bin/bash
echo /bin/true
[[ $scenario != build ]]
BUILD
cat >tools/hid.sh <<'RUN'
#!/bin/bash
case $scenario in
  timeout) exit 124;;
  silent) exit 0;;
  wrong) echo 'PASS: unrelated'; exit 0;;
  one) [[ $DPREFIX != */rcsdelegate ]] || exit 124;;
  mixed) echo 'FAIL: missing input';;
esac
case $DPREFIX in
  */rcq)
    echo 'PASS: first'
    [[ $scenario != partial ]] || exit 0
    echo 'PASS: second'
    echo 'ALL PASS';;
  */rcc) echo PASS;;
  */rcsoff) echo 'PASS: control stays control';;
  */rcspaste|*/rcslate|*/rcsdelegate) echo 'PASS: control acts as command';;
  *) exit 2;;
esac
[[ $scenario != crash ]]
RUN
chmod +x tools/*.sh
bad=0
check() {
  export scenario=$1
  { shortcuts; clipboard; } >results
  if [[ $(grep -c '^PASS' results) = "$2" && $(grep -c '^FAIL' results) = "$3" ]]; then
    echo "PASS $1"
  else
    echo "FAIL $1: expected $2 successes and $3 failures"; cat results; bad=1
  fi
}
check timeout 0 5
check silent 0 5
check wrong 0 5
check one 4 1
check crash 0 5
check mixed 0 5
check build 0 2
check normal 5 0
for scenario in timeout silent partial crash mixed build normal; do
  export scenario
  quits >results
  if [[ $scenario = normal ]]; then
    if [[ $(grep -c '^PASS:' results) = 2 ]] && ! grep -q '^FAIL' results; then echo "PASS quit $scenario"; continue; fi
  elif grep -q '^FAIL' results; then
    echo "PASS quit $scenario"; continue
  fi
  echo "FAIL quit $scenario"; cat results; bad=1
done
mkdir -p tests/desktop
cat >tests/desktop/run.sh <<'RUN'
#!/bin/bash
case $scenario in
  build) echo "compilation failed"; exit 1;;
  timeout) echo "PASS notifications"; exit 124;;
  silent) exit 0;;
  failure) echo "FAIL theme"; exit 1;;
  normal) echo "PASS notifications"; echo "PASS theme";;
esac
RUN
chmod +x tests/desktop/run.sh
for scenario in build timeout silent failure normal; do
  export scenario
  desktop >results
  if [[ $scenario = normal ]]; then
    if [[ $(grep -c '^PASS' results) = 2 ]] && ! grep -q '^FAIL' results; then echo "PASS desktop $scenario"; continue; fi
  elif [[ $(grep -c '^FAIL' results) = 1 ]]; then
    echo "PASS desktop $scenario"; continue
  fi
  echo "FAIL desktop $scenario"; cat results; bad=1
done
cat >tools/swiftui.sh <<'RUN'
#!/bin/bash
[[ $scenario != silent ]] || exit 0
echo 'PASS swiftui_gui_first'
case $scenario in
  timeout) exit 124;;
  failure) echo 'FAIL swiftui_gui_second'; exit 123;;
esac
RUN
chmod +x tools/swiftui.sh
for scenario in timeout silent failure normal; do
  export scenario
  swiftui
  if [[ $scenario = normal ]]; then
    if [[ $(cat 8-swiftui.txt) = 'PASS swiftui_gui_first' ]]; then echo "PASS swiftui $scenario"; continue; fi
  elif [[ $(grep -c '^FAIL' 8-swiftui.txt) = 1 ]]; then
    echo "PASS swiftui $scenario"; continue
  fi
  echo "FAIL swiftui $scenario"; cat 8-swiftui.txt; bad=1
done
cat >tools/swifttest.sh <<'BUILD'
#!/bin/bash
[[ $1 = --build-only && $scenario != build ]]
BUILD
cat >tools/hid.sh <<'RUN'
#!/bin/bash
touch started
echo "PASS: drag"
[[ $scenario != timeout ]]
RUN
chmod +x tools/swifttest.sh
for scenario in build timeout normal; do
  export scenario
  rm -f started
  swift_drag >results
  if [[ $scenario = normal ]] && grep -qx 'PASS: drag' results && [[ -f started ]]; then
    echo "PASS drag normal"
  elif [[ $scenario != normal ]] && grep -q '^FAIL' results && [[ $scenario != build || ! -f started ]]; then
    echo "PASS drag $scenario"
  else
    echo "FAIL drag $scenario"; cat results; bad=1
  fi
done
exit "$bad"
