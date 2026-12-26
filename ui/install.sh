#!/bin/bash
# install.sh [--uninstall]: build Anyon and put it in ~/.local (or $PREFIX). Nothing is made the default program for any file:
# Anyon only becomes one of the choices under "Open with" for .dmg files. Uninstalling keeps your apps and their data.
set -euo pipefail
cd "$(dirname "$0")/.."
P=${PREFIX:-$HOME/.local}; S=$P/share
files=(bin/anyon bin/anyon-app share/applications/anyon.desktop share/mime/packages/anyon.xml share/icons/hicolor/scalable/apps/anyon.svg)
refresh() {
  if command -v update-desktop-database >/dev/null; then update-desktop-database -q "$S/applications" || true; fi
  if command -v update-mime-database >/dev/null; then update-mime-database "$S/mime" || true; fi
}
if [ "${1:-}" = --uninstall ]; then
  if [ -x "$P/bin/anyon" ]; then "$P/bin/anyon" menu --remove || true; fi
  for f in "${files[@]}"; do rm -f "$P/$f"; done; refresh; echo "Removed Anyon. Your apps are still in ~/.local/share/anyon."; exit
fi
cargo build --release
cmake -S ui -B ui/build -DCMAKE_BUILD_TYPE=Release >/dev/null
cmake --build ui/build --parallel "${CARGO_BUILD_JOBS:-$(nproc)}"
install -Dm755 target/release/anyon "$P/bin/anyon"
install -Dm755 ui/build/anyon-app "$P/bin/anyon-app"
install -Dm644 ui/anyon.svg "$S/icons/hicolor/scalable/apps/anyon.svg"
install -Dm644 ui/share/anyon-mime.xml "$S/mime/packages/anyon.xml"
mkdir -p "$S/applications"
# full path: menus do not always look in ~/.local/bin
sed "s|^Exec=anyon-app|Exec=\"$P/bin/anyon-app\"|" ui/share/anyon.desktop >"$S/applications/anyon.desktop"
refresh
"$P/bin/anyon" menu # the apps you already have
refresh
echo "Installed. Open \"Anyon\" from your app menu, or run $P/bin/anyon-app"
