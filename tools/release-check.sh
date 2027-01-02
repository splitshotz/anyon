#!/bin/bash
# release-check.sh [folder]: everything the development engine must pass before promote.sh, about 9 minutes. Writes the apps' pictures to apps.png in
#                            the folder: look at it, "draws" here only means that there is a picture with content and the app still runs.
cd "$(dirname "$0")/.."; . tools/testenv.sh; A=~/.local/share/anyon; O=$(realpath -m "${1:-$A/shots/release}"); mkdir -p "$O"; rm -f "$O"/*.{png,txt,log} "$O/again"
export ANYON_ENGINE=$A/engines/dev ANYON_HOME=$A/testhome; X=$A/testhome/prefixes; C=engine/src/external/cocotron/tests; G=engine/src/external/metal/test/guest

TRAY=" com.knollsoft.Rectangle " # no window, by design
export O SHADER="mslc could not|indium refused|Shader compilation error"
app() { # <seconds> <id> [args]
  local t=$1 n=$2 r k; shift 2; r=$(tools/shot.sh "$t" "$O/$n.png" target/release/anyon run "$n" "$@" 2>/dev/null | tr '\n' ' ')
  # a picture can look alive without its text or icons
  grep -aqE "$SHADER" "$O/$n.log" 2>/dev/null && { echo "FAIL $n: $(grep -aE "$SHADER" "$O/$n.log" | head -1 | cut -c1-300)"; return; }
  k=$(grep -oP '\d+(?= colours)' <<<"$r"); [[ $TRAY = *" $n "* ]] && k=40
  [ "${k:-0}" -ge 40 ] && grep -q 'still running' <<<"$r" && { echo "PASS $n"; return; }
  [ "$t" = 24 ] && echo "$n $*" >>"$O/again" || echo "FAIL $n: $r"
}
apps() {
  set -- "md.obsidian --no-sandbox" "com.microsoft.VSCode --no-sandbox" "org.whispersystems.signal-desktop --no-sandbox" dev.zed.Zed org.godotengine.godot org.love2d.love \
    sh.ppy.osu.lazer com.tdesktop.Telegram org.keepassxc.keepassxc org.audacityteam.audacity4 org.jkiss.dbeaver.core.product org.m0k.transmission com.colliderli.iina \
    com.knollsoft.Rectangle com.jordanbaird.Ice com.lwouis.alt-tab-macos com.sublimetext.4 com.libretro.dist.RetroArch org.localsend.localsendApp org.inkscape.Inkscape \
    com.googlecode.iterm2 org.mozilla.firefox
  while [ $# -gt 0 ]; do for a in "${@:1:4}"; do app 24 $a & done; wait; shift $(($# < 4 ? $# : 4)); done
  # what had no picture gets a second chance with more time: a busy PC is slow, a broken app stays broken
  [ -f "$O/again" ] && while read -r a; do app 55 $a </dev/null & done <"$O/again"; wait
}
guest_ctest() {
  if [[ ${1##*/} != audiotoolbox-auaudiounit-hardware.m ]]; then
    tools/ctest.sh "$1"
    return
  fi
  # This test needs real render callbacks. Use the engine's null sink, with
  # hardware discovery off. Only the private Pulse socket goes to the guest.
  (
    session=engine/src/libpipewire/tests/guest/session.sh
    dir=$(mktemp -d /tmp/anyon-audio.XXXXXXXX) || exit 1
    trap 'if [ -f "$dir/pids" ]; then bash "$session" stop "$dir"; fi; rm -rf "$dir"' EXIT
    env -i HOME="$dir" PATH="$PATH" DBUS_SYSTEM_BUS_ADDRESS=unix:path=/nonexistent \
      bash "$session" start "$dir" audio </dev/null || exit 1
    [ -S "$dir/pulse/native" ] || { echo "Missing private Pulse socket"; exit 1; }
    ANYON_ENV="PULSE_SERVER=unix:$dir/pulse/native" tools/ctest.sh "$1"
  )
}
guest() { # one line for each test program
  local j=0 t; for t in "$@"; do j=$((j+1)); (FW="-framework AppKit -framework AVFoundation -framework CoreServices -framework QuartzCore -framework OpenGL -framework Metal -framework IOSurface -framework AudioToolbox -framework CoreAudio -framework ApplicationServices -framework CoreText -framework CoreMedia -framework CoreVideo -framework VideoToolbox" DPREFIX=$X/rc$j HT=60 guest_ctest "$t" >"$O/$(basename "$t").txt" 2>&1
    grep -q '^== .* rc=0$' "$O/$(basename "$t").txt" && echo "PASS $(basename "$t")" || echo "FAIL $(basename "$t"): see $(basename "$t").txt") & [ $((j % 5)) = 0 ] && wait; done; wait
}
proxies() { # web requests, web views and Network's Swift interface go through the proxy that the program chose
  local b s N=engine/src/external/cfnetwork/tests L=engine/src/external/libnetwork/include
  for s in $N/nsurlsession-proxy.m engine/tests/src/webkit_proxy_configurations.m; do
    b=$(ANYON_LINK=$ANYON_ENGINE MBFLAGS="-I$L" tools/macbuild.sh $s -L $ANYON_ENGINE/libexec/darling/usr/lib -L $ANYON_ENGINE/libexec/darling/usr/lib/system -framework AppKit -framework WebKit -framework Foundation -framework CFNetwork -lnetwork 2>&1 | tail -1)
    DPREFIX=$X/rcp HT=150 timeout 200 python3 $N/nsurlsession-proxy-server.py tools/hid.sh tools/run.sh "$b" >"$O/$(basename $s).txt" 2>&1 && echo "PASS $(basename $s)" || echo "FAIL $(basename $s): see $(basename $s).txt"
  done
  s=network_proxy_configuration
  DPREFIX=$X/rcp HT=150 timeout 200 python3 $N/nsurlsession-proxy-server.py bash -c 'ANYON_ENV="HTTP_PORT=$1 SOCKS_PORT=$2" tools/swifttest.sh engine/src/external/swift/overlays/tests/network_proxy_configuration.swift' x >"$O/$s.txt" 2>&1
  grep -q "^PASS: $s" "$O/$s.txt" && echo "PASS $s" || echo "FAIL $s: see $s.txt"
}
javascript() {
  local s=webkit_javascript
  if DPREFIX=$X/rcjs HT=65 T=55 timeout 100 tools/swifttest.sh "engine/src/external/swift/overlays/tests/$s.swift" -lswift_Concurrency >"$O/$s.txt" 2>&1 &&
     grep -qx "PASS: $s" "$O/$s.txt"; then
    echo "PASS $s"
  else
    echo "FAIL $s: see $s.txt"
  fi
}
avfoundation_keys() {
  local s=avfoundation_player_item_keys
  if DPREFIX=$X/rcav HT=65 T=55 timeout 100 tools/swifttest.sh "engine/src/external/swift/overlays/tests/$s.swift" >"$O/$s.txt" 2>&1 &&
     grep -qx "PASS" "$O/$s.txt"; then
    echo "PASS $s"
  else
    echo "FAIL $s: see $s.txt"
  fi
}
camera() { # finds, configures and reads cameras that a PipeWire and a portal of the test's own offer (needs GStreamer)
  local b s=avcapture_configure_and_photo T=engine/src/libpipewire/tests/guest
  b=$(ANYON_LINK=$ANYON_ENGINE tools/macbuild.sh $T/$s.m -framework AVFoundation -framework CoreMedia -framework CoreVideo -framework Foundation 2>&1 | tail -1)
  DPREFIX=$X/rcv timeout 150 python3 $T/fake_camera.py bash -c 'T=100 ANYON_ENV="PIPEWIRE_RUNTIME_DIR=$PIPEWIRE_RUNTIME_DIR" ANYON_TEST_BUS=$DBUS_SESSION_BUS_ADDRESS tools/run.sh "$0"' "$b" >"$O/$s.txt" 2>&1
  grep -q "^PASS: $s" "$O/$s.txt" && echo "PASS $s" || echo "FAIL $s: see $s.txt"
}
swift_drag() {
  local src=engine/src/external/swift/overlays/tests log="$O/swift-drag.log"
  if tools/swifttest.sh --build-only "$src/swiftui_drag_session_live.swift" >"$log" 2>&1 &&
     DPREFIX=$X/rcw HT=110 tools/hid.sh bash "$src/swiftui_drag_session_live.sh" tools/run.sh "$HOME/.local/share/anyon/tests/swiftui_drag_session_live" >>"$log" 2>&1 &&
     grep -aq '^PASS:' "$log" && ! grep -aq '^FAIL' "$log"; then
    grep -a '^PASS:' "$log"
  else
    grep -a '^FAIL' "$log" || echo "FAIL drag (SwiftUI): see swift-drag.log"
  fi
}
shutdowns() { # every service ends when it is told to: a prefix closes at once, not after the 5 seconds that darling shutdown allows
  local r t b p n=0 log="$O/shutdown.log"; : >"$log"
  if ! b=$(ANYON_LINK=$ANYON_ENGINE tools/macbuild.sh engine/tests/src/secitem_dp_keychain.c -framework Security -framework CoreFoundation 2>>"$log"); then
    echo "FAIL shutdown: see shutdown.log"; return
  fi
  for r in 1 2 3 4 5 6; do
    [ "$(DPREFIX=$X/rcx tools/run.sh /bin/echo up 2>>"$log" | tail -1)" = up ] || { echo "$r: did not start" >>"$log"; continue; }
    if [ $r -gt 3 ]; then # with the user's own launchd and secd too, as an app that looks into the keychain leaves them
      DPREFIX=$X/rcx tools/run.sh "$b" gone >/dev/null 2>&1 # its result does not matter: this program has no entitlement for the keychain
      p=$(pgrep -f "^darlingserver $X/rcx " | head -1); p=$(pgrep -d, -P "${p:-0}"); p=$(pgrep -d, -P "${p:-0}")
      pgrep -P "${p:-0}" -f /usr/libexec/secd >/dev/null || { echo "$r: secd did not start" >>"$log"; continue; }
    fi
    sleep 1; t=$(date +%s%N)
    DARLING_ROOTLESS=1 DPREFIX=$X/rcx timeout 30 "$ANYON_ENGINE/bin/darling" shutdown >>"$log" 2>&1 || { echo "$r: failed" >>"$log"; continue; }
    t=$((($(date +%s%N)-t)/1000000)); echo "$r: $t ms" >>"$log"; [ $t -lt 2500 ] && n=$((n+1))
  done
  [ $n = 6 ] && echo "PASS shutdown" || echo "FAIL shutdown: $n of 6 in time, see shutdown.log"
}
answers() { # the daemon for devices answers while it looks at them: a prefix of its own, as only a new daemon looks at all
  local b s=answers-while-probing
  b=$(ANYON_LINK=$ANYON_ENGINE tools/macbuild.sh engine/src/external/iokitd/tests/$s.c -framework IOKit -framework CoreFoundation 2>&1 | tail -1)
  DARLING_ROOTLESS=1 DPREFIX=$X/rcio timeout 30 "$ANYON_ENGINE/bin/darling" shutdown >/dev/null 2>&1
  DPREFIX=$X/rcio T=30 tools/run.sh "$b" >"$O/$s.txt" 2>&1
  grep -aq "^PASS" "$O/$s.txt" && echo "PASS $s" || echo "FAIL $s: see $s.txt"
}
swiftui() {
  local log="$O/8-swiftui.txt"
  # An interrupted driver can leave only passing tests in the summary.
  if ! tools/swiftui.sh >"$log" || ! grep -q '^PASS ' "$log"; then
    grep -q '^FAIL' "$log" || echo "FAIL SwiftUI: suite did not finish or reported no results" >>"$log"
  fi
}
desktop() {
  local log="$O/desktop.log"
  if DPREFIX=$X/rcd timeout 100 tests/desktop/run.sh >"$log" 2>&1 &&
     grep -aq '^PASS ' "$log" && ! grep -aEq '^(FAIL|not ok)' "$log"; then
    grep -a '^PASS ' "$log"
  else
    grep -aE '^(FAIL|not ok)' "$log" || echo "FAIL desktop: see desktop.log"
  fi
}
quits() { # closing the last window ends an app as on the desktop, see the .sh
  local b log="$O/quit-output.txt"
  if ! b=$(ANYON_LINK=$ANYON_ENGINE tools/macbuild.sh "$C/appkit-terminate-after-last-window.m" -framework AppKit 2>"$O/quit-build.log"); then
    echo "FAIL quit: see quit-build.log"; return
  fi
  if ! printf '#!/bin/bash\nexec %q %q "$@"\n' "$PWD/tools/run.sh" "$b" >"$O/quit-fixture" || ! chmod +x "$O/quit-fixture"; then
    echo "FAIL quit: cannot prepare quit-fixture"; return
  fi
  # A timeout can leave several passing scenarios in the log before the driver finishes.
  if DPREFIX=$X/rcq HT=200 tools/hid.sh sh "$C/appkit-terminate-after-last-window.sh" "$O/quit-fixture" >"$log" 2>&1 &&
     grep -axq 'ALL PASS' "$log" && grep -aq '^PASS:' "$log" && ! grep -aEq '^(FAIL|not ok)' "$log"; then
    grep -aE '^(PASS|ok)' "$log"
  else
    grep -aE '^(FAIL|not ok)' "$log" || echo "FAIL quit: see quit-output.txt"
  fi
}
key_test() {
  # A display that never started produces no verdict. The summary counts only explicit failures.
  local name=$1 expected=$2 log="$O/keys-$1.log"; shift 2
  if HT=60 tools/hid.sh bash "$@" >"$log" 2>&1 &&
     grep -aFxq "$expected" "$log" && ! grep -aq '^FAIL' "$log"; then
    echo "PASS $name"
  else
    echo "FAIL $name: see keys-$name.log"
  fi
}
shortcuts() {
  local b m expected
  if ! b=$(ANYON_LINK=$ANYON_ENGINE tools/macbuild.sh "$C/appkit-control-acts-as-command.m" -framework AppKit 2>"$O/keys-build.log"); then
    echo "FAIL shortcuts: see keys-build.log"; return
  fi
  for m in paste late delegate off; do
    expected="PASS: control acts as command"
    [ "$m" = off ] && expected="PASS: control stays control"
    DPREFIX=$X/rcs$m key_test "shortcut-$m" "$expected" "$C/appkit-control-acts-as-command-x11.sh" tools/run.sh "$b" "$m" &
  done
  wait
}
clipboard() {
  local b
  if ! b=$(ANYON_LINK=$ANYON_ENGINE tools/macbuild.sh "$C/appkit-pasteboard-own-then-host.m" -framework AppKit 2>"$O/clipboard-build.log"); then
    echo "FAIL clipboard: see clipboard-build.log"; return
  fi
  DPREFIX=$X/rcc key_test clipboard PASS "$C/appkit-pasteboard-own-then-host-x11.sh" tools/run.sh "$b"
}
wayland() { # as a native Wayland client: against a compositor that has no linear buffers, and on Hyprland, both as on a desktop with an NVIDIA card
  local b m n r W=engine/src/external/cocotron/AppKit/Wayland.backend/tests; b=$(ANYON_LINK=$ANYON_ENGINE tools/macbuild.sh $C/appkit-wayland-release-after-done.m -framework AppKit 2>&1 | tail -1)
  for m in implicit-dmabuf reject-dmabuf; do
    DPREFIX=$X/rcw T=80 timeout 100 bash $C/appkit-wayland-release-after-done.sh "$b" "$PWD/tools/waylandrun.sh" "$O/wayland-$m-guest.log" $m >"$O/wayland-$m.txt" 2>&1 && echo "PASS wayland $m" || echo "FAIL wayland $m: see wayland-$m.txt"
  done
  # A surface that Metal drew again is shown with its new picture; it went wrong in most runs, not in all
  b=$(ANYON_LINK=$ANYON_ENGINE tools/macbuild.sh $C/quartzcore-layer-surface-gpu-redraw.m -framework QuartzCore -framework OpenGL -framework Metal -framework IOSurface -framework CoreGraphics -framework Foundation 2>&1 | tail -1)
  n=0; for r in 1 2 3 4 5 6; do DPREFIX=$X/rcw tools/hid.sh tools/run.sh "$b" 2>&1 | grep -aq '^PASS' && n=$((n+1)); done
  [ $n = 6 ] && echo "PASS redrawn surface" || echo "FAIL redrawn surface: $n of 6"
  # Dragging with a real pointer: within a program, on both kinds of display, and between SwiftUI views
  local v=$O/pointer x=wlr-virtual-pointer-unstable-v1; mkdir -p $v
  wayland-scanner client-header $C/$x.xml $v/$x-client-protocol.h && wayland-scanner private-code $C/$x.xml $v/$x.c &&
    cc -w -I$v -o $v/pointer $C/wayland-virtual-pointer.c $v/$x.c -lwayland-client -lm || echo "FAIL drag: no virtual pointer"
  b=$(ANYON_LINK=$ANYON_ENGINE tools/macbuild.sh $C/appkit-drag-local-operations.m -framework AppKit 2>&1 | tail -1)
  DPREFIX=$X/rcw HT=70 tools/hid.sh bash $C/appkit-drag-local-operations.sh tools/run.sh "$b" 2>&1 | grep -aE '^(PASS|FAIL)' | sed 's/$/ (X11)/' | grep . || echo "FAIL drag (X11)"
  VIRTUAL_POINTER=$v/pointer DPREFIX=$X/rcw tools/hyprshot.sh 16 "$v/drag.png" bash $C/appkit-drag-local-operations.sh tools/waylandrun.sh "$b" >/dev/null 2>&1
  grep -aE '^(PASS|FAIL)' "$v/drag.log" | sed 's/$/ (Hyprland)/' | grep . || echo "FAIL drag (Hyprland)"
  swift_drag
  b=$(ANYON_LINK=$ANYON_ENGINE tools/macbuild.sh $W/color-session-probe.m -framework AppKit 2>&1 | tail -1)
  for m in color output preferred preferred-failed; do
    ANYON_ENV="MallocScribble=1" DPREFIX=$X/rcw T=70 timeout 100 bash $W/wayland-color-session.sh $m "$PWD/tools/waylandrun.sh" "$b" >"$O/wayland-color-$m.txt" 2>&1 && echo "PASS wayland color $m" || echo "FAIL wayland color $m: see wayland-color-$m.txt"
  done
  b=$(ANYON_LINK=$ANYON_ENGINE tools/macbuild.sh $C/appkit-empty-layer-above-layer.m -framework AppKit -framework QuartzCore 2>&1 | tail -1)
  DPREFIX=$X/rcw tools/hyprshot.sh 10 "$O/hyprland-layers.png" tools/waylandrun.sh "$b" >/dev/null 2>&1
  r=$(convert "$O/hyprland-layers.png" -crop 1200x700+40+60 -format '%[fx:int(100*mean.g)] %[fx:int(100*mean.r)]' info: 2>/dev/null)
  [ "${r%% *}" -ge 95 ] 2>/dev/null && [ "${r#* }" -le 5 ] && echo "PASS hyprland layers" || echo "FAIL hyprland layers: green and red are $r of 100"
  b=$(ANYON_LINK=$ANYON_ENGINE tools/macbuild.sh $C/appkit-popup-before-parent-contents.m -framework AppKit -framework OpenGL 2>&1 | tail -1)
  DPREFIX=$X/rcw HYPR_FLOAT=1 tools/hyprshot.sh 10 "$O/hyprland-popup.png" tools/waylandrun.sh "$b" >/dev/null 2>&1
  r=$(convert "$O/hyprland-popup.png" -fill black +opaque '#0000ff' -format '%[fx:int(mean.b*w*h)]' info: 2>/dev/null)
  [ "$r" -ge 19000 ] 2>/dev/null && echo "PASS hyprland popup" || echo "FAIL hyprland popup: $r blue pixels of 20000"
  b=$(ANYON_LINK=$ANYON_ENGINE tools/macbuild.sh $C/appkit-menu-glass.m -framework AppKit -framework QuartzCore 2>&1 | tail -1)
  # The dark menu opens just after the stripes check and lasts 0.7 s.
  # Check its tint (0.42, 0.08, 0.08 in appkit-menu-glass.m) on screen too.
  if DPREFIX=$X/rcw HYPR_FLOAT=1 HYPR_SHOT_AFTER='ok: stripes cannot be told apart' tools/hyprshot.sh 14 "$O/hyprland-menus.png" tools/waylandrun.sh "$b" >/dev/null 2>&1 &&
     grep -aqx 'PASS' "$O/hyprland-menus.log" &&
     r=$(convert "$O/hyprland-menus.png" -alpha off -fuzz 5% -fill black +opaque '#6b1414' -fuzz 0 -fill white +opaque black -format '%[fx:int(mean*w*h)]' info: 2>/dev/null) &&
     [ "$r" -ge 1000 ]; then
    echo "PASS hyprland menus"
  else
    echo "FAIL hyprland menus: check hyprland-menus.log and the dark menu in hyprland-menus.png"
  fi
  # each app has a prefix and a hidden desktop of its own
  printf '%s\n' dev.zed.Zed com.microsoft.VSCode md.obsidian org.audacityteam.audacity4 org.love2d.love org.mozilla.firefox org.localsend.localsendApp com.googlecode.iterm2 |
    xargs -P 3 -I{} bash -c 'n=$1; r=$(tools/hyprshot.sh 28 "$O/hyprland-$n.png" target/release/anyon run "$n" 2>/dev/null | tr "\n" " ")
      grep -aqE "$SHADER" "$O/hyprland-$n.log" && r="a shader does not compile"
      [[ $r = *window*still\ running* ]] && echo "PASS hyprland $n" || echo "FAIL hyprland $n: $r"' _ {}
}
apps >"$O/1-apps.txt" & 
{ guest $C/appkit-{window-desktop-titlebar,rects-being-drawn,display-rect-in-context,borderless-frame-content-size,window-menu-strip-main,window-buttons-over-nested-layer,glass-effect-look,glass-effect-geometry,menuitem-separator-title,launch-open-request,command-line-documents,launch-url-event,window-saved-frame-menu-strip,appearance-frame-view,portal-file-chooser-mapping}.m \
    $C/appkit-push-button-bezel-height.m $C/appkit-button-aqua.m $C/appkit-popup-aqua.m $C/appkit-slider-aqua.m $C/appkit-segmented-aqua.m $C/appkit-tabview-aqua.m $C/appkit-dark-segmented-tabs.m $C/appkit-dark-bezels.m $C/appkit-rounded-*.m $C/appkit-switch-draws.m $C/appkit-stepper-aqua.m $C/appkit-colorwell-swatch-inset.m $C/appkit-small-controls-aqua.m $C/appkit-progress-aqua.m $C/appkit-progress-bar-fill.m $C/appkit-box-aqua.m $C/appkit-textfield-aqua.m $C/appkit-table-header-aqua.m $C/appkit-scroller-parts.m $C/appkit-combobox-cell.m \
    $C/appkit-{toolbar-controls-aqua,focus-ring,recessed-pulldown-aqua-controls,secure-text-field,segment-momentary-highlight}.m \
    $C/quartzcore-metal-first-present.m $C/quartzcore-metal-idle-plane-switch.m $C/quartzcore-metal-continuous-plane.m \
    $C/appkit-bitmapimagerep-cgimage-lifetime.m $C/appkit-textview-detach-timer.m $C/appkit-x11-hover-panel.m $C/appkit-window-fullscreen-{content,repeat}.m $C/nsopenglcontext-fullscreen-update.m $C/coredata-reset-frees-objects.m \
    $C/appkit-press-gesture-recognizer.m $C/appkit-pinch-gesture-recognizers.m $C/appkit-key-repeat-times.m $C/appkit-nib-owner-awakened-last.m $C/appkit-popup-item-image-width.m $C/appkit-selected-label-background.m $C/appkit-table-cell-view-laid-out-when-drawn.m $C/appkit-clear-window-layer-view-removed.m $C/appkit-touchbar-item-sources.m \
    $C/coretext-font-descriptor-attributes.m $C/appkit-nsfontmanager-font-names-with-traits.m $C/appkit-keyboard-setup-assistant.m $C/coregraphics-gray-gamma22-color.m $C/appkit-scroller-created-after-style.m $C/appkit-slider-constructor.m $C/appkit-event-characters-by-applying-modifiers.m $C/coregraphics-context-stroke-outline.c $C/quartzcore-animation-{frame-rate,transforms,values,timing-function}.m $C/quartzcore-{layer-mask,layer-shadow,shadow-reuse,keyframe-animation-render}.m $C/appkit-glass-content-layout.m $C/appkit-view-extended-range-gl-surface.m $C/quartzcore-renderer-{glass,glass-merge,backdrop-blur}.m $C/appkit-glass-effect-container.m $C/appkit-stack-view-hidden-detaches-by-default.m engine/tests/src/hiservices_ax_elements.c $C/appkit-desktop-text-keys.m $C/coregraphics-context-stroked-path.c $C/cgbitmapcontext-half-float.m $C/onyx2d-shading-clip-coverage.c $C/coregraphics-text-blend-modes.c $C/appkit-system-symbol-variants.m $C/appkit-image-unset-size.m $C/{appkit-popup-cell-perform-click,appkit-unknown-arguments-not-documents,appkit-command-line-documents,appkit-menu-font,appkit-menu-glass,appkit-menu-look,appkit-menu-dark,appkit-menu-colours,appkit-application-main-empty-nib-names,appkit-services-menu-updater,appkit-services-menu-plug,appkit-application-observes-voiceover,coregraphics-cgs-event-port}.m \
    engine/src/external/libkqueue/tests/signal-udata-specific.c engine/src/external/xnu/darling/tests/proc-dirty-tracking.c engine/src/external/libxpc/test/transactions.c engine/src/external/libxpc/test/transaction-exit-clean.c \
    engine/src/external/cfnetwork/tests/nsurlsession-protocol-classes.m engine/src/external/foundation/tests/{nstask-nil-current-directory,nsattributedstring-class-of-instance}.m engine/src/external/corefoundation/tests/cfarray-nscfarray-equal.m engine/src/external/libnetwork/tests/nw-websocket.m engine/src/external/cfnetwork/tests/nsurlsessiontask-progress.m engine/tests/src/{accelerate_blas_lapack.c,metrickit_payload_coding.m,videotoolbox_pixel_transfer.c,mach_calendar_clock.c,close_in_signal_handler.c,localauthenticationembeddedui_view.m,audiotoolbox-auaudiounit-hardware.m,fsevents_exclusion_paths.c,avfoundation_player_item_loaded_keys.m} \
    $G/iosurface_{gpu_write,pixel_formats,row_stride}.m $G/msl_{argument_buffers_tier2,array_members,barycentric,conversions,resource_arrays,stencil_output,texture_atomic}.m $G/{framebuffer_fetch,vertex_formats_packed,mtl_many_textures_fd_limit,compute_pipeline_descriptor_error}.m; } >"$O/2-tests.txt" &
{ desktop; timeout 200 bash engine/tests/src/dyld_weak_coalescing.sh >"$O/dyld.txt" 2>&1 && echo "PASS dyld_weak_coalescing" || echo "FAIL dyld_weak_coalescing"
  timeout 300 bash engine/tests/src/dyld_missing_imports.sh >"$O/dyld-missing.txt" 2>&1 && echo "PASS dyld_missing_imports" || echo "FAIL dyld_missing_imports"
  bash engine/src/external/xnu/darling/tests/run-fsgetpath-volumes-host.sh >"$O/fsgetpath-volumes-host.txt" 2>&1 && echo "PASS fsgetpath_volumes_host" || echo "FAIL fsgetpath_volumes_host"; } >"$O/3-desktop.txt" 2>&1 &
{ quits; shutdowns; proxies; javascript; avfoundation_keys; } >"$O/4-quit.txt" &
cargo test -q >"$O/5-manager.txt" 2>&1 && echo "PASS manager" >>"$O/5-manager.txt" || echo "FAIL manager" >>"$O/5-manager.txt" &
wait
swiftui
# these type and wait for answers, or measure the time between pictures, so not while the apps start
{ shortcuts; clipboard; camera; answers; } >"$O/6-keys.txt"
wayland >"$O/7-wayland.txt" # alone: these use the test apps' own data, which the first group had open
montage -label '%t' "$O"/*.png -tile 5x -geometry 380x240+4+4 -background gray80 "$O/apps.png" 2>/dev/null
grep -hE '^(FAIL|not ok)' "$O"/[1-8]-*.txt; echo "$(cat "$O"/[1-8]-*.txt | grep -cE '^(PASS|ok)') passed, $(cat "$O"/[1-8]-*.txt | grep -cE '^(FAIL|not ok)') failed; pictures: $O/apps.png"
! grep -qE '^(FAIL|not ok)' "$O"/[1-8]-*.txt
